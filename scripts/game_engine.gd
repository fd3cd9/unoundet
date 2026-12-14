class_name GameEngine
extends RefCounted

signal state_changed()
signal trade_requested(from_id: int, to_id: int)
signal trade_resolved(from_id: int, to_id: int, accepted: bool)
signal game_over(results: Array) # Array of { id, name, rank, is_bot }
signal action_logged(message: String)

var settings: RoomSettings
var modifiers: Array = [] # List of RuleModifier instances

var players: Array = [] # Array of Dicts: { id: int, name: String, hand: Array[Card], finished_rank: int, is_bot: bool }
var deck: Array = [] # Array[Card]
var played_cards: Array = [] # Discard pile Array[Card]
var current_card: Card = null
var table_cards: Array = [] # 3 open market cards

var turn_index: int = 0
var direction: int = 1 # 1: clockwise, -1: counter-clockwise

var pending_penalty_type: int = 0 # 0: none, 13: +2, 14: +4, 17: +8
var stacked_penalty_count: int = 0
var plus_two_taken_this_penalty: int = 0

var taken_from_table_this_turn: Card = null
var pending_trade: Dictionary = {} # { from_id, to_id, card_from_id, status }
var rejected_trades_this_turn: Dictionary = {} # { from_id: [to_id] }
var completed_trades_this_turn: Dictionary = {} # { from_id: [to_id] }

# Super Craft Undete state
var craft_deck: Array = [] # 20 purple digit cards (0-9 x2)
var craft_discard: Array = [] # Discarded purple cards awaiting reshuffle
var player_craft_stacks: Dictionary = {} # player_id -> Array[Card] (up to 3)
var market_draw_counter: int = 0 # Every 5th market replacement spawns a purple card
var pending_craft_choice: Dictionary = {} # { player_id: int, sum: int, options: Array[int] }

var finished_players: Array = [] # Array of player_ids in finish order
var is_game_over: bool = false
var uno_called: Dictionary = {} # player_id -> bool
var last_event_text: String = ""
var event_log: Array = [] # Recent system event strings

# Blind Trade Return Token state
var trade_tokens: Dictionary = {} # player_id -> int (0 or 1)
var trade_token_cooldowns: Dictionary = {} # player_id -> int (0..5)
var _trade_token_spent_this_turn: Dictionary = {} # kept unused for compatibility
var last_completed_trade: Dictionary = {} # { from_id, to_id, to_name, card_from_id, card_to_id, card_from, card_to, returned }

# Score Rush state
var scores: Dictionary = {} # player_id -> int
var combo_steps: Dictionary = {} # player_id -> int (index into ScoreRushBalance combo tiers)
var domination_streaks: Dictionary = {} # player_id -> int (1v1 consecutive control cards)
var abandoned_players: Dictionary = {} # player_id -> bool
var _turn_took_from_market: bool = false
var score_event_seq: int = 0
var recent_score_events: Array = [] # Array of { seq, player_id, player_name, points, base_points, mult, domination, empty_hand, source }

func _init(room_settings: RoomSettings = null):
	if room_settings != null:
		settings = room_settings
	else:
		settings = RoomSettings.new()
	_load_modifiers_from_settings()

func is_score_rush() -> bool:
	return settings != null and settings.win_condition == RoomSettings.WIN_SCORE_RUSH

func is_first_out() -> bool:
	return settings != null and settings.win_condition == RoomSettings.WIN_FIRST_OUT

func get_player_score(pid: int) -> int:
	return int(scores.get(pid, 0))

func get_player_combo_step(pid: int) -> int:
	return clampi(int(combo_steps.get(pid, 0)), 0, ScoreRushBalance.get_max_combo_step())

func get_player_combo_multiplier(pid: int) -> float:
	return ScoreRushBalance.get_combo_multiplier_for_step(get_player_combo_step(pid))

func get_player_domination_streak(pid: int) -> int:
	return maxi(0, int(domination_streaks.get(pid, 0)))

func _load_modifiers_from_settings() -> void:
	modifiers.clear()
	for mod_id in settings.active_modifiers:
		var mod = RuleModifier.create_by_id(str(mod_id))
		if mod != null:
			modifiers.append(mod)

func register_modifier(mod: RuleModifier) -> void:
	modifiers.append(mod)

func _log_event(msg: String) -> void:
	last_event_text = msg
	if msg != "":
		event_log.append(msg)
		if event_log.size() > 20:
			event_log = event_log.slice(event_log.size() - 20)
	action_logged.emit(msg)

func setup_game(player_list: Array) -> void:
	players.clear()
	deck.clear()
	played_cards.clear()
	table_cards.clear()
	finished_players.clear()
	pending_trade.clear()
	rejected_trades_this_turn.clear()
	completed_trades_this_turn.clear()
	craft_deck.clear()
	craft_discard.clear()
	player_craft_stacks.clear()
	market_draw_counter = 0
	pending_craft_choice.clear()
	uno_called.clear()
	trade_tokens.clear()
	trade_token_cooldowns.clear()
	_trade_token_spent_this_turn.clear()
	last_completed_trade.clear()
	scores.clear()
	combo_steps.clear()
	domination_streaks.clear()
	abandoned_players.clear()
	_turn_took_from_market = false
	score_event_seq = 0
	recent_score_events.clear()
	event_log.clear()
	_load_modifiers_from_settings()

	turn_index = 0
	direction = 1
	pending_penalty_type = 0
	stacked_penalty_count = 0
	plus_two_taken_this_penalty = 0
	taken_from_table_this_turn = null
	is_game_over = false
	last_event_text = ""

	for p_info in player_list:
		var pid_val: int = int(p_info.get("id", 0))
		players.append({
			"id": pid_val,
			"name": str(p_info.get("name", "Player")),
			"hand": [],
			"finished_rank": 0,
			"is_bot": bool(p_info.get("is_bot", false))
		})
		player_craft_stacks[pid_val] = []
		trade_tokens[pid_val] = 1 if settings.enable_blind_trade else 0
		trade_token_cooldowns[pid_val] = 0
		scores[pid_val] = 0
		combo_steps[pid_val] = 0
		domination_streaks[pid_val] = 0

	var match_rng := RandomNumberGenerator.new()
	match_rng.randomize()
	randomize()
	turn_index = match_rng.randi() % players.size() if not players.is_empty() else 0
	direction = 1 if (match_rng.randi() % 2 == 0) else -1

	create_deck()
	_shuffle_array(deck)
	if settings.enable_super_craft:
		create_craft_deck()
		_shuffle_array(craft_deck)
	deal_initial_hands()
	spawn_table_cards()
	set_start_card()

	for mod in modifiers:
		mod.on_game_start(self)

	_log_event("Match started!")
	notify_state_changed()

func create_deck() -> void:
	deck.clear()
	for clr in range(1, 5):
		deck.append(Card.new(clr, 0))
		for _repeat in range(2):
			for num in range(1, 10):
				deck.append(Card.new(clr, num))
			deck.append(Card.new(clr, 10)) # Reverse
			deck.append(Card.new(clr, 11)) # Block
			deck.append(Card.new(clr, 13)) # +2
	for _i in range(4):
		deck.append(Card.new(0, 12)) # Wild
		deck.append(Card.new(0, 14)) # +4

func create_craft_deck() -> void:
	craft_deck.clear()
	for _repeat in range(2):
		for num in range(0, 10):
			craft_deck.append(Card.new(5, num))

static func count_purple_in_hand(player_dict: Dictionary) -> int:
	if player_dict.is_empty():
		return 0
	var cnt: int = 0
	for c in player_dict.get("hand", []):
		if c != null and c.is_purple_craft():
			cnt += 1
	return cnt

func _draw_purple_card() -> Card:
	if craft_deck.is_empty() and craft_discard.is_empty() and played_cards.size() > 1:
		for i in range(played_cards.size() - 2, -1, -1):
			if played_cards[i].clr == 5:
				var salvaged: Card = played_cards.pop_at(i)
				salvaged.is_trade_locked = false
				salvaged.played_by = ""
				craft_discard.append(salvaged)
	if craft_deck.is_empty() and not craft_discard.is_empty():
		for c in craft_discard:
			c.is_trade_locked = false
			c.played_by = ""
			craft_deck.append(c)
		craft_discard.clear()
		_shuffle_array(craft_deck)
	if craft_deck.is_empty():
		return null
	return craft_deck.pop_back()

static func _shuffle_array(arr: Array) -> void:
	var n: int = arr.size()
	if n <= 1:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(n - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		if i != j:
			var tmp = arr[i]
			arr[i] = arr[j]
			arr[j] = tmp

func _draw_market_replacement(allow_plus4: bool = true) -> Card:
	if settings.enable_super_craft:
		market_draw_counter += 1
		if market_draw_counter % 8 == 0:
			var pc: Card = _draw_purple_card()
			if pc != null:
				# Ensure at most 1 purple card in open market: discard any existing purple card on table
				for j in range(table_cards.size()):
					var existing: Card = table_cards[j]
					if existing != null and existing.is_purple_craft():
						existing.is_trade_locked = false
						existing.played_by = ""
						craft_discard.append(existing)
						table_cards[j] = draw_from_deck(allow_plus4)
				return pc
	return draw_from_deck(allow_plus4)

func _reshuffle_discard_into_deck() -> bool:
	if played_cards.size() <= 1:
		return false
	var top_card: Card = played_cards.pop_back()
	for c in played_cards:
		if c.clr == 5:
			c.is_trade_locked = false
			c.played_by = ""
			craft_discard.append(c)
			continue
		if c.is_supercard():
			continue
		if c.weight == 12 or c.weight == 14:
			c.clr = 0
		c.is_trade_locked = false
		c.played_by = ""
		deck.append(c)
	played_cards.clear()
	played_cards.append(top_card)
	if deck.is_empty():
		return false
	_shuffle_array(deck)
	return true

func draw_from_deck(allow_plus4: bool = true) -> Card:
	if allow_plus4:
		if deck.is_empty():
			if not _reshuffle_discard_into_deck():
				return Card.new(randi_range(1, 4), randi_range(0, 9))
		var drawn: Card = deck.pop_back()
		if drawn == null:
			drawn = Card.new(randi_range(1, 4), randi_range(0, 9))
		return drawn

	for i in range(deck.size() - 1, -1, -1):
		if deck[i].weight != 14:
			var picked: Card = deck[i]
			deck.remove_at(i)
			return picked

	if _reshuffle_discard_into_deck():
		for i in range(deck.size() - 1, -1, -1):
			if deck[i].weight != 14:
				var picked_after: Card = deck[i]
				deck.remove_at(i)
				return picked_after

	return Card.new(randi_range(1, 4), randi_range(0, 9))

func _deal_hand_to_player(p: Dictionary) -> void:
	if p.is_empty():
		return
	var allow_p4: bool = not settings.enable_plus4_balance
	var normal_count: int = 6 if settings.enable_super_craft else 7
	for _i in range(normal_count):
		p["hand"].append(draw_from_deck(allow_p4))
	if settings.enable_super_craft:
		var picked_purple: Card = null
		for idx in range(craft_deck.size() - 1, -1, -1):
			var w: int = craft_deck[idx].weight
			if w >= 3 and w <= 6:
				picked_purple = craft_deck[idx]
				craft_deck.remove_at(idx)
				break
		if picked_purple == null:
			picked_purple = _draw_purple_card()
		if picked_purple == null:
			picked_purple = Card.new(5, randi_range(3, 6))
		picked_purple.is_trade_locked = true
		p["hand"].append(picked_purple)
		_shuffle_array(craft_deck)
	if not allow_p4:
		_shuffle_array(deck)

func deal_initial_hands() -> void:
	var allow_p4: bool = not settings.enable_plus4_balance
	var normal_count: int = 6 if settings.enable_super_craft else 7
	for _i in range(normal_count):
		for p in players:
			p["hand"].append(draw_from_deck(allow_p4))
	if settings.enable_super_craft:
		for p in players:
			var picked_purple: Card = null
			for idx in range(craft_deck.size() - 1, -1, -1):
				var w: int = craft_deck[idx].weight
				if w >= 3 and w <= 6:
					picked_purple = craft_deck[idx]
					craft_deck.remove_at(idx)
					break
			if picked_purple == null:
				picked_purple = Card.new(5, randi_range(3, 6))
			picked_purple.is_trade_locked = true
			p["hand"].append(picked_purple)
		_shuffle_array(craft_deck)
	if not allow_p4:
		_shuffle_array(deck)

func spawn_table_cards() -> void:
	table_cards.clear()
	if not settings.enable_open_market:
		return
	var allow_p4: bool = not settings.enable_plus4_balance
	for _i in range(3):
		table_cards.append(draw_from_deck(allow_p4))

func set_start_card() -> void:
	current_card = null
	for i in range(deck.size() - 1, -1, -1):
		if deck[i].weight <= 9:
			current_card = deck[i]
			deck.remove_at(i)
			break
	if current_card == null:
		current_card = draw_from_deck()
	played_cards.append(current_card)

func get_active_players() -> Array:
	var active = []
	for p in players:
		if p["finished_rank"] == 0:
			active.append(p)
	return active

func get_current_player() -> Dictionary:
	if players.is_empty():
		return {}
	if turn_index < 0 or turn_index >= players.size():
		return {}
	return players[turn_index]

func find_player(player_id: int) -> Dictionary:
	for p in players:
		if p["id"] == player_id:
			return p
	return {}

static func _color_name(clr: int) -> String:
	match clr:
		1: return "Red"
		2: return "Blue"
		3: return "Green"
		4: return "Yellow"
		5: return "Purple"
		_: return "Wild"

static func card_label(card: Card) -> String:
	if card == null:
		return ""
	var col := _color_name(card.clr)
	var wei := ""
	match card.weight:
		0, 1, 2, 3, 4, 5, 6, 7, 8, 9:
			wei = str(card.weight)
		10:
			wei = "Reverse"
		11:
			wei = "Block"
		12:
			wei = "Wild"
		13:
			wei = "+2"
		14:
			wei = "+4"
		15:
			wei = "Change Hands"
		16:
			wei = "Color Stack"
		17:
			wei = "+8"
	if card.clr == 0:
		return wei
	return "%s %s" % [col, wei]

func can_play_card(player_id: int, card: Card) -> Dictionary:
	if is_game_over:
		return {"can": false, "reason": "Game is over"}
	var p = find_player(player_id)
	if p.is_empty() or p["finished_rank"] > 0:
		return {"can": false, "reason": "Player not active"}
	var cur = get_current_player()
	if cur.is_empty() or cur["id"] != player_id:
		return {"can": false, "reason": "Not your turn"}
	if not pending_trade.is_empty():
		return {"can": false, "reason": "Trade pending"}
	if not pending_craft_choice.is_empty():
		return {"can": false, "reason": "Supercard choice pending"}

	if pending_penalty_type == 13:
		if plus_two_taken_this_penalty == 0 and (card.weight == 13 or card.weight == 14 or card.weight == 17):
			return {"can": true, "reason": ""}
		return {"can": false, "reason": "Must play +2, +4, +8 or take penalty"}

	if pending_penalty_type == 14:
		if plus_two_taken_this_penalty == 0 and (card.weight == 14 or card.weight == 17):
			return {"can": true, "reason": ""}
		return {"can": false, "reason": "Must play +4, +8 or take penalty"}

	if pending_penalty_type == 17:
		if plus_two_taken_this_penalty == 0 and card.weight == 17:
			return {"can": true, "reason": ""}
		return {"can": false, "reason": "Must play +8 or take penalty"}

	if taken_from_table_this_turn != null:
		if card.id != taken_from_table_this_turn.id:
			return {"can": false, "reason": "Can only play card taken from market"}

	if card.is_purple_craft():
		if not settings.enable_super_craft:
			return {"can": false, "reason": "Super Craft disabled"}
		if current_card != null and current_card.weight >= 0 and current_card.weight <= 9 and card.weight == current_card.weight:
			return {"can": true, "reason": ""}
		return {"can": false, "reason": "Purple card must match table digit (0-9)"}

	if card.weight == 12 or card.weight == 14 or card.is_supercard():
		return {"can": true, "reason": ""}
	if current_card != null and card.clr == current_card.clr:
		return {"can": true, "reason": ""}
	if current_card != null and card.weight == current_card.weight:
		return {"can": true, "reason": ""}

	return {"can": false, "reason": "Card does not match color or value"}

func play_card(player_id: int, card_id: String, chosen_color: int = 0, target_player_id: int = 0) -> Dictionary:
	var card = get_card_by_id(player_id, card_id)
	if card == null:
		return {"success": false, "reason": "Card not found"}

	var check = can_play_card(player_id, card)
	if not check["can"]:
		return {"success": false, "reason": check["reason"]}

	var p = find_player(player_id)
	if card.weight == 15 and p["hand"].size() > 1:
		var target_chk: Dictionary = find_player(target_player_id)
		if target_player_id == player_id or target_chk.is_empty() or int(target_chk.get("finished_rank", 0)) > 0:
			return {"success": false, "reason": "Select a valid opponent"}

	var resolved_plus8_target_id: int = target_player_id
	if card.weight == 17:
		var eligible_opps: Array = []
		for op in players:
			if int(op.get("id", 0)) != player_id and int(op.get("finished_rank", 0)) == 0:
				eligible_opps.append(op)
		if eligible_opps.size() == 1 and resolved_plus8_target_id <= 0:
			resolved_plus8_target_id = int(eligible_opps[0].get("id", 0))
		if not eligible_opps.is_empty():
			var t8_chk: Dictionary = find_player(resolved_plus8_target_id)
			if resolved_plus8_target_id == player_id or t8_chk.is_empty() or int(t8_chk.get("finished_rank", 0)) > 0:
				return {"success": false, "reason": "Select a valid opponent"}

	var card_idx = -1
	for i in range(p["hand"].size()):
		if p["hand"][i].id == card_id:
			card_idx = i
			break

	if card_idx == -1:
		return {"success": false, "reason": "Card not found in hand"}

	card = p["hand"].pop_at(card_idx)

	for mod in modifiers:
		if not mod.on_before_action(self, player_id, "play_card", {"card": card, "color": chosen_color, "target_id": target_player_id}):
			p["hand"].insert(card_idx, card)
			return {"success": false, "reason": "Blocked by modifier"}

	# 1. Purple Craft card (goes to personal craft stack; center current_card stays unchanged)
	if card.is_purple_craft():
		taken_from_table_this_turn = null
		if p["hand"].size() == 1 and not uno_called.get(player_id, false):
			p["hand"].append(draw_from_deck(false))
			p["hand"].append(draw_from_deck(false))
			_log_event("%s forgot UNO! +2 cards" % p["name"])

		if not player_craft_stacks.has(player_id):
			player_craft_stacks[player_id] = []
		card.is_trade_locked = false
		card.played_by = str(p.get("name", ""))
		player_craft_stacks[player_id].append(card)

		for mod in modifiers:
			mod.on_card_played(self, player_id, card)

		_award_score_rush_play(player_id, card, "craft")
		if is_game_over:
			notify_state_changed()
			return {"success": true, "finished": true, "game_over": true}

		if p["hand"].is_empty():
			if not is_score_rush():
				_flush_player_craft_to_discard(player_id)
			handle_player_finish(p)
			if is_game_over:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": true}

		var cstack: Array = player_craft_stacks.get(player_id, [])
		if cstack.size() >= 3:
			var craft_sum: int = 0
			for cc in cstack:
				craft_sum += cc.weight
			var opts: Array = [15]
			if craft_sum >= 12:
				opts.append(16)
			if craft_sum >= 21:
				opts.append(17)
			pending_craft_choice = {
				"player_id": player_id,
				"sum": craft_sum,
				"options": opts
			}
			_log_event("%s filled Craft (%d) — choose a supercard!" % [p["name"], craft_sum])
			notify_state_changed()
			return {"success": true, "craft_choice": true}

		if int(p.get("finished_rank", 0)) > 0:
			advance_turn(1)
			notify_state_changed()
			return {"success": true, "finished": true}

		_log_event("%s crafted %s (%d/3)" % [p["name"], card_label(card), cstack.size()])
		advance_turn(1)
		notify_state_changed()
		return {"success": true}

	# 2. Color Stack supercard (weight 16)
	if card.weight == 16:
		var prev_clr: int = current_card.clr if (current_card != null and current_card.clr in [1, 2, 3, 4]) else 1
		var stack_clr: int = chosen_color if chosen_color in [1, 2, 3, 4, 5] else 1
		var matching_indices: Array = []
		for i in range(p["hand"].size()):
			var hc: Card = p["hand"][i]
			if hc.clr == stack_clr:
				matching_indices.append(i)

		var keep_idx: int = -1
		if matching_indices.size() == p["hand"].size() and matching_indices.size() > 0:
			# Anti-one-shot balance: leave 1 random card of that color if all remaining cards matched
			keep_idx = matching_indices[randi() % matching_indices.size()]

		var discarded_cards: Array = []
		for i in range(p["hand"].size() - 1, -1, -1):
			if i == keep_idx:
				continue
			if p["hand"][i].clr == stack_clr:
				var rem: Card = p["hand"].pop_at(i)
				rem.played_by = str(p.get("name", ""))
				discarded_cards.append(rem)

		for d_i in range(discarded_cards.size() - 1, -1, -1):
			played_cards.append(discarded_cards[d_i])

		# Choosing Purple (5) keeps the previous table color unchanged
		card.clr = prev_clr if stack_clr == 5 else stack_clr
		card.played_by = str(p.get("name", ""))
		current_card = card
		played_cards.append(card)
		taken_from_table_this_turn = null
		if stack_clr == 5:
			_log_event("%s played Color Stack (Purple, -%d; color stays %s)" % [p["name"], discarded_cards.size(), _color_name(card.clr)])
		else:
			_log_event("%s played Color Stack (%s, -%d)" % [p["name"], _color_name(stack_clr), discarded_cards.size()])

		for mod in modifiers:
			mod.on_card_played(self, player_id, card)

		_award_score_rush_play(player_id, card, "card", discarded_cards.size())
		if is_game_over:
			notify_state_changed()
			return {"success": true, "finished": true, "game_over": true}

		if p["hand"].is_empty():
			handle_player_finish(p)
			if is_game_over:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": true}
			advance_turn(1)
			notify_state_changed()
			return {"success": true, "finished": true}

		advance_turn(1)
		notify_state_changed()
		return {"success": true}

	# 3. Change Hands supercard (weight 15)
	if card.weight == 15:
		card.clr = current_card.clr if (current_card != null and current_card.clr in [1, 2, 3, 4]) else 1
		card.played_by = str(p.get("name", ""))
		current_card = card
		played_cards.append(card)
		taken_from_table_this_turn = null

		for mod in modifiers:
			mod.on_card_played(self, player_id, card)

		_award_score_rush_play(player_id, card, "card")
		if is_game_over:
			notify_state_changed()
			return {"success": true, "finished": true, "game_over": true}

		if p["hand"].is_empty():
			_log_event("%s played Change Hands (last card!)" % p["name"])
			handle_player_finish(p)
			if is_game_over:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": true}
			advance_turn(1)
			notify_state_changed()
			return {"success": true, "finished": true}

		var swap_target: Dictionary = find_player(target_player_id)
		var tmp_hand: Array = p["hand"]
		p["hand"] = swap_target["hand"]
		swap_target["hand"] = tmp_hand
		uno_called.erase(player_id)
		uno_called.erase(target_player_id)
		_log_event("%s swapped hands with %s!" % [p["name"], swap_target["name"]])
		advance_turn(1)
		notify_state_changed()
		return {"success": true}

	# 4. Standard cards + Wild + +4 + +8
	if card.weight == 12 or card.weight == 14 or card.weight == 17:
		card.clr = chosen_color if chosen_color in [1, 2, 3, 4] else 1

	current_card = card
	card.played_by = str(p.get("name", ""))
	played_cards.append(card)
	if card.weight == 17 and resolved_plus8_target_id > 0:
		var t8_player: Dictionary = find_player(resolved_plus8_target_id)
		var t8_name: String = str(t8_player.get("name", "")) if not t8_player.is_empty() else ""
		var new_pen_preview: int = (stacked_penalty_count + 8) if settings.enable_stacking else 8
		if t8_name != "":
			_log_event("%s played %s -> %s (+%d)" % [p["name"], card_label(card), t8_name, new_pen_preview])
		else:
			_log_event("%s played %s" % [p["name"], card_label(card)])
	else:
		_log_event("%s played %s" % [p["name"], card_label(card)])

	for mod in modifiers:
		mod.on_card_played(self, player_id, card)

	taken_from_table_this_turn = null

	if p["hand"].size() == 1 and not uno_called.get(player_id, false):
		p["hand"].append(draw_from_deck(false))
		p["hand"].append(draw_from_deck(false))
		_log_event("%s forgot UNO! +2 cards" % p["name"])

	var step_count := 1
	if card.weight == 13:
		pending_penalty_type = 13
		stacked_penalty_count = (stacked_penalty_count + 2) if settings.enable_stacking else 2
		plus_two_taken_this_penalty = 0
	elif card.weight == 14:
		pending_penalty_type = 14
		stacked_penalty_count = (stacked_penalty_count + 4) if settings.enable_stacking else 4
	elif card.weight == 17:
		pending_penalty_type = 17
		stacked_penalty_count = (stacked_penalty_count + 8) if settings.enable_stacking else 8
		plus_two_taken_this_penalty = 0
	elif card.weight == 10:
		# Reverse flips direction when 3+ active players remain; in 1v1 acts as a normal card (does not skip)
		if get_active_players().size() > 2:
			direction *= -1
	elif card.weight == 11:
		step_count = 2

	_award_score_rush_play(player_id, card, "card")
	if is_game_over:
		notify_state_changed()
		return {"success": true, "finished": true, "game_over": true}

	if p["hand"].is_empty():
		handle_player_finish(p)
		if is_game_over:
			notify_state_changed()
			return {"success": true, "finished": true, "game_over": true}
		if card.weight == 17 and resolved_plus8_target_id > 0:
			jump_turn_to_player(resolved_plus8_target_id)
		else:
			advance_turn(step_count)
		notify_state_changed()
		return {"success": true, "finished": true}

	if card.weight == 17 and resolved_plus8_target_id > 0:
		jump_turn_to_player(resolved_plus8_target_id)
	else:
		advance_turn(step_count)
	notify_state_changed()
	return {"success": true}

func choose_crafted_card(player_id: int, super_weight: int) -> Dictionary:
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	if pending_craft_choice.is_empty():
		return {"success": false, "reason": "No craft choice pending"}
	if int(pending_craft_choice.get("player_id", 0)) != player_id:
		return {"success": false, "reason": "Not your craft choice"}
	var options: Array = pending_craft_choice.get("options", [])
	if not (super_weight in options):
		return {"success": false, "reason": "Craft tier not unlocked"}

	var p: Dictionary = find_player(player_id)
	if p.is_empty():
		return {"success": false, "reason": "Player not found"}

	_flush_player_craft_to_discard(player_id)
	pending_craft_choice.clear()

	var super_card := Card.new(0, super_weight)
	p["hand"].append(super_card)
	uno_called.erase(player_id)
	_log_event("%s crafted %s!" % [p["name"], card_label(super_card)])
	advance_turn(1)
	notify_state_changed()
	return {"success": true, "card": super_card.id}

func _flush_player_craft_to_discard(player_id: int) -> void:
	if not player_craft_stacks.has(player_id):
		return
	var stack: Array = player_craft_stacks[player_id]
	for c in stack:
		c.is_trade_locked = false
		c.played_by = ""
		craft_discard.append(c)
	stack.clear()

func _flush_player_purple_hand_to_discard(player_dict: Dictionary) -> void:
	if player_dict.is_empty():
		return
	var hand: Array = player_dict.get("hand", [])
	for i in range(hand.size() - 1, -1, -1):
		var c: Card = hand[i]
		if c.is_purple_craft():
			hand.remove_at(i)
			c.is_trade_locked = false
			c.played_by = ""
			craft_discard.append(c)

func draw_market_card(player_id: int, table_index: int) -> Dictionary:
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	var cur = get_current_player()
	if cur.is_empty() or cur["id"] != player_id:
		return {"success": false, "reason": "Not your turn"}
	if not pending_trade.is_empty():
		return {"success": false, "reason": "Trade pending"}
	if not pending_craft_choice.is_empty():
		return {"success": false, "reason": "Supercard choice pending"}

	var p = find_player(player_id)
	if p.is_empty():
		return {"success": false, "reason": "Player not found"}

	# Fallback if open market is disabled in RoomSettings
	if not settings.enable_open_market:
		if pending_penalty_type == 13 or pending_penalty_type == 14 or pending_penalty_type == 17:
			_reset_combo_and_domination_on_draw(player_id, true)
			var allow_p4: bool = not (settings.enable_plus4_balance and (pending_penalty_type == 14 or pending_penalty_type == 17))
			var drawn_penalty = []
			for _i in range(stacked_penalty_count):
				var dc = draw_from_deck(allow_p4)
				p["hand"].append(dc)
				drawn_penalty.append(dc)
			for mod in modifiers:
				mod.on_card_drawn(self, player_id, drawn_penalty)
			_log_event("%s drew %d penalty cards" % [p["name"], stacked_penalty_count])
			pending_penalty_type = 0
			stacked_penalty_count = 0
			plus_two_taken_this_penalty = 0
			advance_turn(1)
			notify_state_changed()
			return {"success": true, "penalty_cleared": true}

		if taken_from_table_this_turn != null:
			return {"success": false, "reason": "Already drew a card this turn"}
		_reset_combo_and_domination_on_draw(player_id, false)
		var drawn_single: Card = draw_from_deck()
		p["hand"].append(drawn_single)
		taken_from_table_this_turn = drawn_single
		for mod in modifiers:
			mod.on_card_drawn(self, player_id, [drawn_single])
		_log_event("%s drew a card from deck" % p["name"])
		notify_state_changed()
		return {"success": true, "card_taken": drawn_single.id}

	if table_index < 0 or table_index >= table_cards.size():
		return {"success": false, "reason": "Invalid market index"}

	if pending_penalty_type == 13:
		if table_cards[table_index].is_purple_craft() and count_purple_in_hand(p) >= 3:
			return {"success": false, "reason": "Max 3 purple craft cards in hand"}
		_reset_combo_and_domination_on_draw(player_id, true)
		var card: Card = table_cards.pop_at(table_index)
		p["hand"].append(card)
		plus_two_taken_this_penalty += 1

		for mod in modifiers:
			mod.on_card_drawn(self, player_id, [card])

		if settings.instant_market_refill:
			table_cards.insert(table_index, _draw_market_replacement(true))
		elif table_cards.is_empty() and plus_two_taken_this_penalty < stacked_penalty_count:
			# Refill mid-penalty only if a stacked +2 emptied all 3 market cards
			refill_table_cards()

		if plus_two_taken_this_penalty >= stacked_penalty_count:
			var total_taken = stacked_penalty_count
			pending_penalty_type = 0
			stacked_penalty_count = 0
			plus_two_taken_this_penalty = 0
			if not settings.instant_market_refill:
				refill_table_cards()
			_log_event("%s took +%d penalty from market" % [p["name"], total_taken])
			advance_turn(1)
			notify_state_changed()
			return {"success": true, "penalty_cleared": true}
		else:
			notify_state_changed()
			return {"success": true, "penalty_cleared": false}

	if pending_penalty_type == 14 or pending_penalty_type == 17:
		_reset_combo_and_domination_on_draw(player_id, true)
		var pen_label := "Wild" if pending_penalty_type == 14 else "+8"
		var drawn = []
		var total_pen = stacked_penalty_count
		var purple_in_hand: int = count_purple_in_hand(p)
		var t_idx: int = table_cards.size() - 1
		while t_idx >= 0 and drawn.size() < total_pen:
			var cand: Card = table_cards[t_idx]
			if not cand.is_purple_craft() or purple_in_hand < 3:
				table_cards.pop_at(t_idx)
				p["hand"].append(cand)
				drawn.append(cand)
				if cand.is_purple_craft():
					purple_in_hand += 1
			t_idx -= 1
		var allow_p4: bool = not settings.enable_plus4_balance
		var extra_needed = max(0, total_pen - drawn.size())
		for _i in range(extra_needed):
			var c = draw_from_deck(allow_p4)
			p["hand"].append(c)
			drawn.append(c)

		for mod in modifiers:
			mod.on_card_drawn(self, player_id, drawn)

		pending_penalty_type = 0
		stacked_penalty_count = 0
		plus_two_taken_this_penalty = 0
		refill_table_cards(allow_p4)
		_log_event("%s took +%d %s penalty" % [p["name"], total_pen, pen_label])
		advance_turn(1)
		notify_state_changed()
		return {"success": true, "penalty_cleared": true}

	if taken_from_table_this_turn != null:
		return {"success": false, "reason": "Already took card from table"}

	var peek_card: Card = table_cards[table_index]
	if peek_card.is_purple_craft() and count_purple_in_hand(p) >= 3:
		return {"success": false, "reason": "Max 3 purple craft cards in hand"}

	_reset_combo_and_domination_on_draw(player_id, false)
	var taken_card: Card = table_cards.pop_at(table_index)
	p["hand"].append(taken_card)
	taken_from_table_this_turn = taken_card
	table_cards.insert(table_index, _draw_market_replacement(true))

	for mod in modifiers:
		mod.on_card_drawn(self, player_id, [taken_card])

	_log_event("%s took %s from market" % [p["name"], card_label(taken_card)])
	notify_state_changed()
	return {"success": true, "card_taken": taken_card.id}

func pass_turn(player_id: int) -> Dictionary:
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	var cur = get_current_player()
	if cur.is_empty() or cur["id"] != player_id:
		return {"success": false, "reason": "Not your turn"}
	if pending_penalty_type != 0:
		return {"success": false, "reason": "Must resolve penalty before passing"}
	if not pending_craft_choice.is_empty():
		return {"success": false, "reason": "Supercard choice pending"}
	if taken_from_table_this_turn == null:
		return {"success": false, "reason": "Must draw a card before passing"}

	_reset_combo_and_domination_on_draw(player_id, true)
	_log_event("%s passed" % cur["name"])
	taken_from_table_this_turn = null
	advance_turn(1)
	notify_state_changed()
	return {"success": true}

func request_trade(from_id: int, to_id: int, card_id: String) -> Dictionary:
	if not settings.enable_blind_trade:
		return {"success": false, "reason": "Trade rule disabled"}
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	var cur = get_current_player()
	if cur.is_empty() or cur["id"] != from_id:
		return {"success": false, "reason": "Not your turn"}
	if taken_from_table_this_turn != null or pending_penalty_type != 0 or not pending_craft_choice.is_empty():
		return {"success": false, "reason": "Cannot trade right now"}
	if not pending_trade.is_empty():
		return {"success": false, "reason": "Trade already pending"}

	var rejected_list: Array = rejected_trades_this_turn.get(from_id, [])
	if to_id in rejected_list:
		return {"success": false, "reason": "Target declined trade earlier this turn"}
	var completed_list: Array = completed_trades_this_turn.get(from_id, [])
	if to_id in completed_list:
		return {"success": false, "reason": "Already traded with this player this turn"}

	var sender = find_player(from_id)
	var target = find_player(to_id)
	if sender.is_empty() or target.is_empty():
		return {"success": false, "reason": "Player not found"}
	if from_id == to_id:
		return {"success": false, "reason": "Cannot trade with yourself"}
	if target["finished_rank"] > 0:
		return {"success": false, "reason": "Target player already finished"}

	var card_from = get_card_by_id(from_id, card_id)
	if card_from == null:
		return {"success": false, "reason": "Card not found"}
	if card_from.is_trade_locked:
		return {"success": false, "reason": "Card is trade locked"}

	var target_has_unlocked = false
	for c in target["hand"]:
		if not c.is_trade_locked:
			target_has_unlocked = true
			break
	if not target_has_unlocked:
		return {"success": false, "reason": "Target player has no tradeable cards"}

	last_completed_trade.clear()
	if card_from.is_purple_craft() and count_purple_in_hand(target) >= 3:
		if not rejected_trades_this_turn.has(from_id):
			rejected_trades_this_turn[from_id] = []
		if not rejected_trades_this_turn[from_id].has(to_id):
			rejected_trades_this_turn[from_id].append(to_id)
		_log_event("%s declined trade (max 3 purple cards in hand)" % target["name"])
		trade_resolved.emit(from_id, to_id, false)
		notify_state_changed()
		return {"success": true, "accepted": false, "declined": true}
	pending_trade = {
		"from_id": from_id,
		"to_id": to_id,
		"card_from_id": card_id,
		"card_from_kind": "number" if (card_from.weight >= 0 and card_from.weight <= 9) else "special",
		"card_from_is_purple": card_from.is_purple_craft(),
		"status": "PENDING"
	}

	for mod in modifiers:
		mod.on_trade_requested(self, from_id, to_id, card_from)

	_log_event("%s offered a blind trade to %s" % [sender["name"], target["name"]])
	trade_requested.emit(from_id, to_id)
	notify_state_changed()
	return {"success": true}

func can_offer_trade_to(from_id: int, to_id: int) -> bool:
	if to_id == from_id:
		return false
	var target: Dictionary = find_player(to_id)
	if target.is_empty() or int(target.get("finished_rank", 0)) > 0:
		return false
	var rejected: Array = rejected_trades_this_turn.get(from_id, [])
	if to_id in rejected:
		return false
	var completed: Array = completed_trades_this_turn.get(from_id, [])
	if to_id in completed:
		return false
	for c in target["hand"]:
		if not c.is_trade_locked:
			return true
	return false

func can_offer_any_trade(player_id: int) -> bool:
	if not settings.enable_blind_trade or is_game_over or not pending_craft_choice.is_empty():
		return false
	var me: Dictionary = find_player(player_id)
	if me.is_empty() or int(me.get("finished_rank", 0)) > 0:
		return false
	var me_has_unlocked: bool = false
	for c in me["hand"]:
		if not c.is_trade_locked:
			me_has_unlocked = true
			break
	if not me_has_unlocked:
		return false
	for p in players:
		var pid: int = int(p["id"])
		if can_offer_trade_to(player_id, pid):
			return true
	return false

func cancel_pending_trade_for_player(player_id: int) -> bool:
	if pending_trade.is_empty():
		return false
	var from_id: int = int(pending_trade.get("from_id", 0))
	var to_id: int = int(pending_trade.get("to_id", 0))
	if from_id != player_id and to_id != player_id:
		return false
	if not rejected_trades_this_turn.has(from_id):
		rejected_trades_this_turn[from_id] = []
	if not rejected_trades_this_turn[from_id].has(to_id):
		rejected_trades_this_turn[from_id].append(to_id)
	pending_trade.clear()
	_log_event("Trade cancelled (player unavailable)")
	trade_resolved.emit(from_id, to_id, false)
	notify_state_changed()
	return true

func respond_trade(to_id: int, accept: bool, card_id: String = "") -> Dictionary:
	if pending_trade.is_empty():
		return {"success": false, "reason": "No pending trade"}
	if int(pending_trade.get("to_id", 0)) != to_id:
		return {"success": false, "reason": "Not trade target"}

	var from_id = int(pending_trade.get("from_id", 0))
	var card_from_id = str(pending_trade.get("card_from_id", ""))
	var sender = find_player(from_id)
	var target = find_player(to_id)

	if not accept:
		if not rejected_trades_this_turn.has(from_id):
			rejected_trades_this_turn[from_id] = []
		rejected_trades_this_turn[from_id].append(to_id)

		pending_trade.clear()
		if not sender.is_empty() and not target.is_empty():
			_log_event("%s declined %s's trade" % [target["name"], sender["name"]])
		trade_resolved.emit(from_id, to_id, false)
		notify_state_changed()
		return {"success": true, "accepted": false}

	var card_from = get_card_by_id(from_id, card_from_id)
	var card_to = get_card_by_id(to_id, card_id)

	if card_from == null or card_to == null:
		pending_trade.clear()
		notify_state_changed()
		return {"success": false, "reason": "Cards not found"}
	if card_from.is_trade_locked or card_to.is_trade_locked:
		pending_trade.clear()
		notify_state_changed()
		return {"success": false, "reason": "One of the cards is trade locked"}

	var sender_new_purple: int = count_purple_in_hand(sender) - (1 if card_from.is_purple_craft() else 0) + (1 if card_to.is_purple_craft() else 0)
	var target_new_purple: int = count_purple_in_hand(target) - (1 if card_to.is_purple_craft() else 0) + (1 if card_from.is_purple_craft() else 0)
	if sender_new_purple > 3 or target_new_purple > 3:
		if not rejected_trades_this_turn.has(from_id):
			rejected_trades_this_turn[from_id] = []
		if not rejected_trades_this_turn[from_id].has(to_id):
			rejected_trades_this_turn[from_id].append(to_id)
		pending_trade.clear()
		_log_event("%s declined trade (max 3 purple cards in hand)" % target["name"])
		trade_resolved.emit(from_id, to_id, false)
		notify_state_changed()
		return {"success": true, "accepted": false, "declined": true}

	sender["hand"].erase(card_from)
	target["hand"].erase(card_to)

	card_from.is_trade_locked = true
	card_to.is_trade_locked = true

	sender["hand"].append(card_to)
	target["hand"].append(card_from)

	for mod in modifiers:
		mod.on_trade_completed(self, from_id, to_id, card_from, card_to)

	if not completed_trades_this_turn.has(from_id):
		completed_trades_this_turn[from_id] = []
	if not completed_trades_this_turn[from_id].has(to_id):
		completed_trades_this_turn[from_id].append(to_id)

	last_completed_trade = {
		"from_id": from_id,
		"to_id": to_id,
		"to_name": str(target.get("name", "")),
		"card_from_id": card_from.id,
		"card_to_id": card_to.id,
		"card_from": card_from.to_dict(),
		"card_to": card_to.to_dict(),
		"returned": false
	}

	var token_recharged: bool = false
	if settings.enable_blind_trade and int(trade_tokens.get(to_id, 0)) <= 0:
		trade_tokens[to_id] = 1
		trade_token_cooldowns[to_id] = 0
		_trade_token_spent_this_turn.erase(to_id)
		token_recharged = true

	pending_trade.clear()
	_log_event("%s and %s swapped a card" % [sender["name"], target["name"]])
	if token_recharged:
		_log_event("%s's Return token restored!" % target["name"])
	trade_resolved.emit(from_id, to_id, true)
	notify_state_changed()
	return {"success": true, "accepted": true}

func can_return_trade(player_id: int) -> bool:
	if not settings.enable_blind_trade or is_game_over:
		return false
	if last_completed_trade.is_empty():
		return false
	if bool(last_completed_trade.get("returned", false)):
		return false
	if int(last_completed_trade.get("from_id", 0)) != player_id:
		return false
	var cur: Dictionary = get_current_player()
	if cur.is_empty() or int(cur.get("id", 0)) != player_id:
		return false
	if taken_from_table_this_turn != null or pending_penalty_type != 0 or not pending_craft_choice.is_empty() or not pending_trade.is_empty():
		return false
	if int(trade_tokens.get(player_id, 0)) < 1:
		return false
	var to_id: int = int(last_completed_trade.get("to_id", 0))
	var sender: Dictionary = find_player(player_id)
	var target: Dictionary = find_player(to_id)
	if sender.is_empty() or target.is_empty() or int(target.get("finished_rank", 0)) > 0:
		return false
	var cf_id: String = str(last_completed_trade.get("card_from_id", ""))
	var ct_id: String = str(last_completed_trade.get("card_to_id", ""))
	if get_card_by_id(player_id, ct_id) == null:
		return false
	var target_hand: Array = target.get("hand", [])
	if target_hand.is_empty():
		return false
	if str(target_hand[0].id) == "hidden":
		return true
	return get_card_by_id(to_id, cf_id) != null

func return_trade(player_id: int) -> Dictionary:
	if not can_return_trade(player_id):
		return {"success": false, "reason": "Cannot return trade"}
	var to_id: int = int(last_completed_trade.get("to_id", 0))
	var cf_id: String = str(last_completed_trade.get("card_from_id", ""))
	var ct_id: String = str(last_completed_trade.get("card_to_id", ""))
	var sender: Dictionary = find_player(player_id)
	var target: Dictionary = find_player(to_id)
	var card_to: Card = get_card_by_id(player_id, ct_id)
	var card_from: Card = get_card_by_id(to_id, cf_id)
	if card_to == null or card_from == null:
		last_completed_trade.clear()
		notify_state_changed()
		return {"success": false, "reason": "Trade cards no longer in hands"}

	sender["hand"].erase(card_to)
	target["hand"].erase(card_from)

	# Return Trade does NOT apply trade ban
	card_from.is_trade_locked = false
	card_to.is_trade_locked = false

	sender["hand"].append(card_from)
	target["hand"].append(card_to)

	trade_tokens[player_id] = 0
	trade_token_cooldowns[player_id] = 5
	_trade_token_spent_this_turn.erase(player_id)
	last_completed_trade["returned"] = true

	_log_event("%s used Return Trade with %s!" % [sender["name"], target["name"]])
	notify_state_changed()
	return {"success": true}

func get_turns_until_next_purple() -> int:
	if not settings.enable_super_craft:
		return 0
	return 8 - (market_draw_counter % 8)

func call_uno(player_id: int) -> Dictionary:
	var p = find_player(player_id)
	if p.is_empty() or p["finished_rank"] > 0:
		return {"success": false, "reason": "Invalid player"}
	uno_called[player_id] = true
	_log_event("%s called UNO!" % p["name"])
	notify_state_changed()
	return {"success": true}

func _record_score_event(pid: int, pname: String, total_pts: int, base_pts: int, mult: float, dom_bonus: int, empty_bonus: int, source: String) -> void:
	score_event_seq += 1
	recent_score_events.append({
		"seq": score_event_seq,
		"player_id": pid,
		"player_name": pname,
		"points": total_pts,
		"base_points": base_pts,
		"mult": mult,
		"domination": dom_bonus,
		"empty_hand": empty_bonus,
		"source": source
	})
	if recent_score_events.size() > 12:
		recent_score_events = recent_score_events.slice(recent_score_events.size() - 12)

func _reset_combo_and_domination_on_draw(player_id: int, reset_domination: bool) -> void:
	_turn_took_from_market = true
	combo_steps[player_id] = 0
	if reset_domination:
		domination_streaks[player_id] = 0

func _award_score_rush_play(player_id: int, card: Card, source: String, extra_discarded_count: int = 0) -> bool:
	if not is_score_rush() or is_game_over or card == null:
		return false
	var p: Dictionary = find_player(player_id)
	if p.is_empty():
		return false

	var mult: float = 1.0 if _turn_took_from_market else get_player_combo_multiplier(player_id)
	var base_pts: int = ScoreRushBalance.get_card_base_points(card)
	if card.weight == 16 and extra_discarded_count > 0:
		base_pts += extra_discarded_count * ScoreRushBalance.get_color_stack_extra_per_card()
	var card_pts: int = roundi(float(base_pts) * mult)

	var dom_bonus: int = 0
	var is_duel: bool = (players.size() == 2 and get_active_players().size() == 2)
	if is_duel and ScoreRushBalance.is_domination_control_card(card):
		var next_streak: int = get_player_domination_streak(player_id) + 1
		domination_streaks[player_id] = next_streak
		dom_bonus = ScoreRushBalance.get_domination_bonus_for_streak(next_streak)
	else:
		domination_streaks[player_id] = 0

	if not _turn_took_from_market:
		combo_steps[player_id] = mini(ScoreRushBalance.get_max_combo_step(), get_player_combo_step(player_id) + 1)
	else:
		combo_steps[player_id] = 0

	var total_pts: int = card_pts + dom_bonus
	scores[player_id] = get_player_score(player_id) + total_pts
	_record_score_event(player_id, str(p.get("name", "")), total_pts, base_pts, mult, dom_bonus, 0, source)

	if dom_bonus > 0:
		_log_event("%s +%d pts (x%.1f, +%d Domination!)" % [p["name"], total_pts, mult, dom_bonus])

	if get_player_score(player_id) >= settings.score_rush_target:
		_finish_score_rush_match(player_id)
		return true
	return false

func _finish_score_rush_match(winner_pid: int) -> void:
	if is_game_over:
		return
	pending_trade.clear()
	last_completed_trade.clear()
	pending_craft_choice.clear()
	finished_players.clear()

	var ordered: Array = players.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aid: int = int(a.get("id", 0))
		var bid: int = int(b.get("id", 0))
		var a_ab: bool = bool(abandoned_players.get(aid, false))
		var b_ab: bool = bool(abandoned_players.get(bid, false))
		if a_ab != b_ab:
			return not a_ab
		if aid == winner_pid and bid != winner_pid:
			return true
		if bid == winner_pid and aid != winner_pid:
			return false
		var sa: int = get_player_score(aid)
		var sb: int = get_player_score(bid)
		if sa != sb:
			return sa > sb
		return a.get("hand", []).size() < b.get("hand", []).size()
	)

	for i in range(ordered.size()):
		var pl: Dictionary = ordered[i]
		var pid: int = int(pl.get("id", 0))
		_flush_player_craft_to_discard(pid)
		_flush_player_purple_hand_to_discard(pl)
		pl["finished_rank"] = i + 1
		finished_players.append(pid)

	var win_p: Dictionary = find_player(winner_pid)
	var win_name: String = str(win_p.get("name", "Player")) if not win_p.is_empty() else "Player"
	_log_event("%s reached %d pts and won Score Rush!" % [win_name, settings.score_rush_target])
	is_game_over = true
	emit_game_over()

func handle_player_finish(player_dict: Dictionary) -> void:
	if int(player_dict.get("finished_rank", 0)) > 0:
		return
	var pid: int = int(player_dict.get("id", 0))
	if not pending_trade.is_empty():
		var tf: int = int(pending_trade.get("from_id", 0))
		var tt: int = int(pending_trade.get("to_id", 0))
		if tf == pid or tt == pid:
			pending_trade.clear()
			trade_resolved.emit(tf, tt, false)
	if not last_completed_trade.is_empty():
		var ltf: int = int(last_completed_trade.get("from_id", 0))
		var ltt: int = int(last_completed_trade.get("to_id", 0))
		if ltf == pid or ltt == pid:
			last_completed_trade.clear()

	# Score Rush: Empty hand gives +100 flat bonus and deals a fresh starting hand (keeping combo) unless target reached
	if is_score_rush():
		var empty_bonus: int = ScoreRushBalance.get_empty_hand_bonus()
		scores[pid] = get_player_score(pid) + empty_bonus
		_record_score_event(pid, str(player_dict.get("name", "")), empty_bonus, 0, 1.0, 0, empty_bonus, "empty_hand")
		_log_event("%s emptied hand! +%d pts" % [player_dict["name"], empty_bonus])
		if get_player_score(pid) >= settings.score_rush_target:
			_finish_score_rush_match(pid)
			return
		uno_called.erase(pid)
		_deal_hand_to_player(player_dict)
		_log_event("%s drew a fresh hand!" % player_dict["name"])
		return

	if int(pending_craft_choice.get("player_id", 0)) == pid:
		pending_craft_choice.clear()
	_flush_player_craft_to_discard(pid)
	_flush_player_purple_hand_to_discard(player_dict)

	# First Out (traditional UNO): first player to empty hand wins immediately; all others lose
	if is_first_out():
		player_dict["finished_rank"] = 1
		finished_players.append(pid)
		_log_event("%s won First Out!" % player_dict["name"])
		for mod in modifiers:
			mod.on_player_finish(self, pid, 1)
		for other in players:
			var opid: int = int(other.get("id", 0))
			if opid != pid and int(other.get("finished_rank", 0)) == 0:
				_flush_player_craft_to_discard(opid)
				_flush_player_purple_hand_to_discard(other)
				other["finished_rank"] = 2
				finished_players.append(opid)
		is_game_over = true
		emit_game_over()
		return

	var rank: int = finished_players.size() + 1
	player_dict["finished_rank"] = rank
	finished_players.append(pid)
	_log_event("%s finished #%d!" % [player_dict["name"], rank])

	for mod in modifiers:
		mod.on_player_finish(self, pid, rank)

	var active: Array = get_active_players()
	if active.size() <= 1:
		if active.size() == 1:
			var last_player: Dictionary = active[0]
			var last_pid: int = int(last_player.get("id", 0))
			_flush_player_craft_to_discard(last_pid)
			_flush_player_purple_hand_to_discard(last_player)
			last_player["finished_rank"] = finished_players.size() + 1
			finished_players.append(last_player["id"])
		is_game_over = true
		emit_game_over()

func handle_player_abandon(player_id: int) -> void:
	cancel_pending_trade_for_player(player_id)
	if is_game_over:
		return
	var p: Dictionary = find_player(player_id)
	if p.is_empty() or int(p.get("finished_rank", 0)) > 0:
		return
	var cur: Dictionary = get_current_player()
	var was_current: bool = (not cur.is_empty() and int(cur.get("id", 0)) == player_id)

	if is_score_rush() or is_first_out():
		abandoned_players[player_id] = true
		_flush_player_craft_to_discard(player_id)
		_flush_player_purple_hand_to_discard(p)
		if int(pending_craft_choice.get("player_id", 0)) == player_id:
			pending_craft_choice.clear()
		p["finished_rank"] = 2 if is_first_out() else players.size()
		_log_event("%s left the match." % p["name"])
		var active_rem: Array = get_active_players()
		if active_rem.size() <= 1:
			if active_rem.size() == 1:
				var survivor: Dictionary = active_rem[0]
				var s_pid: int = int(survivor.get("id", 0))
				if is_score_rush():
					_finish_score_rush_match(s_pid)
				else:
					finished_players.clear()
					_flush_player_craft_to_discard(s_pid)
					_flush_player_purple_hand_to_discard(survivor)
					survivor["finished_rank"] = 1
					finished_players.append(s_pid)
					for other in players:
						var opid: int = int(other.get("id", 0))
						if opid != s_pid:
							other["finished_rank"] = 2
							finished_players.append(opid)
					is_game_over = true
					emit_game_over()
			else:
				is_game_over = true
				emit_game_over()
		elif was_current:
			pending_penalty_type = 0
			stacked_penalty_count = 0
			plus_two_taken_this_penalty = 0
			taken_from_table_this_turn = null
			refill_table_cards()
			advance_turn(1)
		notify_state_changed()
		return

	handle_player_finish(p)
	if not is_game_over and was_current:
		pending_penalty_type = 0
		stacked_penalty_count = 0
		plus_two_taken_this_penalty = 0
		taken_from_table_this_turn = null
		refill_table_cards()
		advance_turn(1)
	notify_state_changed()

func get_results() -> Array:
	var results = []
	for pid in finished_players:
		var p = find_player(int(pid))
		if not p.is_empty():
			results.append({
				"id": p["id"],
				"name": p["name"],
				"rank": p["finished_rank"],
				"score": get_player_score(int(p["id"])),
				"is_bot": p["is_bot"]
			})
	return results

func emit_game_over() -> void:
	game_over.emit(get_results())

func _finish_current_player_turn_cleanup() -> void:
	var current_p = get_current_player()
	if not current_p.is_empty():
		for mod in modifiers:
			mod.on_turn_end(self, current_p["id"])
		rejected_trades_this_turn.erase(current_p["id"])
		completed_trades_this_turn.erase(current_p["id"])
		uno_called.erase(current_p["id"])

	taken_from_table_this_turn = null
	_turn_took_from_market = false
	last_completed_trade.clear()

	if settings.enable_blind_trade and not current_p.is_empty() and int(current_p.get("finished_rank", 0)) == 0:
		var cur_pid: int = int(current_p.get("id", 0))
		_trade_token_spent_this_turn.erase(cur_pid)
		if int(trade_tokens.get(cur_pid, 0)) <= 0:
			var cd: int = int(trade_token_cooldowns.get(cur_pid, 0))
			if cd > 0:
				cd -= 1
				trade_token_cooldowns[cur_pid] = cd
			if cd <= 0:
				trade_tokens[cur_pid] = 1
				trade_token_cooldowns[cur_pid] = 0
				_log_event("%s's Return token restored!" % current_p["name"])

func advance_turn(steps: int = 1) -> void:
	if is_game_over:
		return
	var active = get_active_players()
	if active.is_empty():
		return

	_finish_current_player_turn_cleanup()

	var total_players = players.size()
	for _s in range(steps):
		for _attempt in range(total_players):
			turn_index = (turn_index + direction) % total_players
			if turn_index < 0:
				turn_index += total_players
			if players[turn_index]["finished_rank"] == 0:
				break

	var next_p = get_current_player()
	if not next_p.is_empty():
		for mod in modifiers:
			mod.on_turn_start(self, next_p["id"])

	if plus_two_taken_this_penalty == 0:
		refill_table_cards()

func jump_turn_to_player(target_player_id: int) -> void:
	if is_game_over:
		return
	var active = get_active_players()
	if active.is_empty():
		return

	_finish_current_player_turn_cleanup()

	var target_idx: int = -1
	for i in range(players.size()):
		if int(players[i].get("id", 0)) == target_player_id and int(players[i].get("finished_rank", 0)) == 0:
			target_idx = i
			break

	if target_idx >= 0:
		turn_index = target_idx
	else:
		var total_players = players.size()
		for _attempt in range(total_players):
			turn_index = (turn_index + direction) % total_players
			if turn_index < 0:
				turn_index += total_players
			if players[turn_index]["finished_rank"] == 0:
				break

	var next_p = get_current_player()
	if not next_p.is_empty():
		for mod in modifiers:
			mod.on_turn_start(self, next_p["id"])

	if plus_two_taken_this_penalty == 0:
		refill_table_cards()

func refill_table_cards(allow_plus4: bool = true) -> void:
	if not settings.enable_open_market:
		return
	while table_cards.size() < 3:
		table_cards.append(_draw_market_replacement(allow_plus4))

func get_card_by_id(player_id: int, card_id: String) -> Card:
	var p = find_player(player_id)
	if p.is_empty():
		return null
	for c in p["hand"]:
		if c.id == card_id:
			return c
	return null

func get_state_dict() -> Dictionary:
	var players_data: Array = []
	for p in players:
		var hand_data: Array = []
		for c in p["hand"]:
			hand_data.append(c.to_dict())
		players_data.append({
			"id": p["id"],
			"name": p["name"],
			"is_bot": p["is_bot"],
			"finished_rank": p["finished_rank"],
			"hand": hand_data
		})

	var table_data: Array = []
	for c in table_cards:
		table_data.append(c.to_dict())

	var full_played_data: Array = []
	for c in played_cards:
		full_played_data.append(c.to_dict())

	var history_data: Array = []
	var start_idx: int = maxi(0, played_cards.size() - 10)
	for i in range(start_idx, played_cards.size()):
		history_data.append(played_cards[i].to_dict())

	var rejected_out: Dictionary = {}
	for k in rejected_trades_this_turn:
		rejected_out[str(k)] = rejected_trades_this_turn[k]

	var completed_out: Dictionary = {}
	for k in completed_trades_this_turn:
		completed_out[str(k)] = completed_trades_this_turn[k]

	var uno_out: Dictionary = {}
	for k in uno_called:
		uno_out[str(k)] = uno_called[k]

	var deck_data: Array = []
	for c in deck:
		deck_data.append(c.to_dict())

	var craft_deck_data: Array = []
	for c in craft_deck:
		craft_deck_data.append(c.to_dict())

	var craft_discard_data: Array = []
	for c in craft_discard:
		craft_discard_data.append(c.to_dict())

	var craft_stacks_out: Dictionary = {}
	for k in player_craft_stacks:
		var arr_cs: Array = []
		for c in player_craft_stacks[k]:
			arr_cs.append(c.to_dict())
		craft_stacks_out[str(k)] = arr_cs

	var tokens_out: Dictionary = {}
	for k in trade_tokens:
		tokens_out[str(k)] = int(trade_tokens[k])

	var cooldowns_out: Dictionary = {}
	for k in trade_token_cooldowns:
		cooldowns_out[str(k)] = int(trade_token_cooldowns[k])

	var scores_out: Dictionary = {}
	for k in scores:
		scores_out[str(k)] = int(scores[k])

	var combo_out: Dictionary = {}
	for k in combo_steps:
		combo_out[str(k)] = int(combo_steps[k])

	var dom_out: Dictionary = {}
	for k in domination_streaks:
		dom_out[str(k)] = int(domination_streaks[k])

	var ab_out: Dictionary = {}
	for k in abandoned_players:
		ab_out[str(k)] = bool(abandoned_players[k])

	return {
		"settings": settings.to_dict(),
		"players": players_data,
		"deck": deck_data,
		"played_cards": full_played_data,
		"current_card": current_card.to_dict() if current_card != null else null,
		"table_cards": table_data,
		"recent_played_cards": history_data,
		"turn_index": turn_index,
		"direction": direction,
		"pending_penalty_type": pending_penalty_type,
		"stacked_penalty_count": stacked_penalty_count,
		"plus_two_taken_this_penalty": plus_two_taken_this_penalty,
		"taken_from_table_this_turn": taken_from_table_this_turn.to_dict() if taken_from_table_this_turn != null else null,
		"_turn_took_from_market": _turn_took_from_market,
		"pending_trade": pending_trade,
		"last_completed_trade": last_completed_trade.duplicate(true),
		"trade_tokens": tokens_out,
		"trade_token_cooldowns": cooldowns_out,
		"rejected_trades_this_turn": rejected_out,
		"completed_trades_this_turn": completed_out,
		"craft_deck": craft_deck_data,
		"craft_discard": craft_discard_data,
		"player_craft_stacks": craft_stacks_out,
		"market_draw_counter": market_draw_counter,
		"pending_craft_choice": pending_craft_choice.duplicate(true),
		"scores": scores_out,
		"combo_steps": combo_out,
		"domination_streaks": dom_out,
		"abandoned_players": ab_out,
		"score_event_seq": score_event_seq,
		"recent_score_events": recent_score_events.duplicate(true),
		"finished_players": finished_players,
		"is_game_over": is_game_over,
		"uno_called": uno_out,
		"last_event_text": last_event_text,
		"event_log": event_log.duplicate()
	}

func get_masked_state_for_player(target_player_id: int) -> Dictionary:
	var players_data: Array = []
	for p in players:
		var pid: int = int(p["id"])
		var hand_data: Array = []
		if pid == target_player_id:
			for c in p["hand"]:
				hand_data.append(c.to_dict())
		else:
			for c in p["hand"]:
				hand_data.append({
					"id": "hidden",
					"clr": 0,
					"weight": 0,
					"is_trade_locked": c.is_trade_locked
				})
		players_data.append({
			"id": pid,
			"name": p["name"],
			"is_bot": p["is_bot"],
			"finished_rank": p["finished_rank"],
			"hand": hand_data
		})

	var table_data: Array = []
	for c in table_cards:
		table_data.append(c.to_dict())

	var history_data: Array = []
	var start_idx: int = maxi(0, played_cards.size() - 10)
	for i in range(start_idx, played_cards.size()):
		history_data.append(played_cards[i].to_dict())

	var rejected_out: Dictionary = {}
	for k in rejected_trades_this_turn:
		rejected_out[str(k)] = rejected_trades_this_turn[k]

	var completed_out: Dictionary = {}
	for k in completed_trades_this_turn:
		completed_out[str(k)] = completed_trades_this_turn[k]

	var uno_out: Dictionary = {}
	for k in uno_called:
		uno_out[str(k)] = uno_called[k]

	var craft_stacks_out: Dictionary = {}
	for k in player_craft_stacks:
		var arr_cs: Array = []
		for c in player_craft_stacks[k]:
			arr_cs.append(c.to_dict())
		craft_stacks_out[str(k)] = arr_cs

	var cur: Dictionary = get_current_player()
	var is_target_turn: bool = (not cur.is_empty() and int(cur.get("id", 0)) == target_player_id)
	var masked_taken: Variant = null
	if taken_from_table_this_turn != null:
		if is_target_turn:
			masked_taken = taken_from_table_this_turn.to_dict()
		else:
			masked_taken = { "id": "hidden", "clr": 0, "weight": 0, "is_trade_locked": false }

	var masked_trade: Dictionary = {}
	if not pending_trade.is_empty():
		var kind_val: String = str(pending_trade.get("card_from_kind", ""))
		var is_purple_val: bool = bool(pending_trade.get("card_from_is_purple", false))
		if kind_val == "" or not pending_trade.has("card_from_is_purple"):
			var offered_card := get_card_by_id(int(pending_trade.get("from_id", 0)), str(pending_trade.get("card_from_id", "")))
			if offered_card != null:
				kind_val = "number" if (offered_card.weight >= 0 and offered_card.weight <= 9) else "special"
				is_purple_val = offered_card.is_purple_craft()
			elif kind_val == "":
				kind_val = "number"
		masked_trade = {
			"from_id": int(pending_trade.get("from_id", 0)),
			"to_id": int(pending_trade.get("to_id", 0)),
			"card_from_id": str(pending_trade.get("card_from_id", "")) if int(pending_trade.get("from_id", 0)) == target_player_id else "hidden",
			"card_from_kind": kind_val,
			"card_from_is_purple": is_purple_val,
			"status": str(pending_trade.get("status", "PENDING"))
		}

	var masked_last_trade: Dictionary = {}
	if not last_completed_trade.is_empty() and int(last_completed_trade.get("from_id", 0)) == target_player_id:
		masked_last_trade = last_completed_trade.duplicate(true)

	var tokens_out: Dictionary = {}
	for k in trade_tokens:
		tokens_out[str(k)] = int(trade_tokens[k])

	var cooldowns_out: Dictionary = {}
	for k in trade_token_cooldowns:
		cooldowns_out[str(k)] = int(trade_token_cooldowns[k])

	var scores_out: Dictionary = {}
	for k in scores:
		scores_out[str(k)] = int(scores[k])

	var combo_out: Dictionary = {}
	for k in combo_steps:
		combo_out[str(k)] = int(combo_steps[k])

	var dom_out: Dictionary = {}
	for k in domination_streaks:
		dom_out[str(k)] = int(domination_streaks[k])

	var ab_out: Dictionary = {}
	for k in abandoned_players:
		ab_out[str(k)] = bool(abandoned_players[k])

	var log_slice: Array = event_log.slice(maxi(0, event_log.size() - 10))

	var masked_craft_choice: Dictionary = {}
	if not pending_craft_choice.is_empty():
		masked_craft_choice = {
			"player_id": int(pending_craft_choice.get("player_id", 0)),
			"sum": int(pending_craft_choice.get("sum", 0)),
			"options": pending_craft_choice.get("options", []).duplicate()
		}

	return {
		"settings": settings.to_dict(),
		"players": players_data,
		"current_card": current_card.to_dict() if current_card != null else null,
		"table_cards": table_data,
		"recent_played_cards": history_data,
		"turn_index": turn_index,
		"direction": direction,
		"pending_penalty_type": pending_penalty_type,
		"stacked_penalty_count": stacked_penalty_count,
		"plus_two_taken_this_penalty": plus_two_taken_this_penalty,
		"taken_from_table_this_turn": masked_taken,
		"_turn_took_from_market": _turn_took_from_market,
		"pending_trade": masked_trade,
		"last_completed_trade": masked_last_trade,
		"trade_tokens": tokens_out,
		"trade_token_cooldowns": cooldowns_out,
		"rejected_trades_this_turn": rejected_out,
		"completed_trades_this_turn": completed_out,
		"player_craft_stacks": craft_stacks_out,
		"market_draw_counter": market_draw_counter,
		"pending_craft_choice": masked_craft_choice,
		"scores": scores_out,
		"combo_steps": combo_out,
		"domination_streaks": dom_out,
		"abandoned_players": ab_out,
		"score_event_seq": score_event_seq,
		"recent_score_events": recent_score_events.duplicate(true),
		"finished_players": finished_players,
		"is_game_over": is_game_over,
		"uno_called": uno_out,
		"last_event_text": last_event_text,
		"event_log": log_slice
	}

func apply_state_dict(dict: Dictionary) -> void:
	var was_game_over = is_game_over
	var prev_trade = pending_trade.duplicate()

	settings = RoomSettings.from_dict(dict.get("settings", {}))
	turn_index = int(dict.get("turn_index", 0))
	direction = int(dict.get("direction", 1))
	pending_penalty_type = int(dict.get("pending_penalty_type", 0))
	stacked_penalty_count = int(dict.get("stacked_penalty_count", 0))
	plus_two_taken_this_penalty = int(dict.get("plus_two_taken_this_penalty", 0))
	market_draw_counter = int(dict.get("market_draw_counter", 0))
	_turn_took_from_market = bool(dict.get("_turn_took_from_market", false))
	score_event_seq = int(dict.get("score_event_seq", 0))

	recent_score_events.clear()
	for ev in dict.get("recent_score_events", []):
		if typeof(ev) == TYPE_DICTIONARY:
			recent_score_events.append((ev as Dictionary).duplicate(true))

	scores.clear()
	var raw_scores = dict.get("scores", {})
	if typeof(raw_scores) == TYPE_DICTIONARY:
		for k in raw_scores:
			scores[int(k)] = int(raw_scores[k])

	combo_steps.clear()
	var raw_combos = dict.get("combo_steps", {})
	if typeof(raw_combos) == TYPE_DICTIONARY:
		for k in raw_combos:
			combo_steps[int(k)] = int(raw_combos[k])

	domination_streaks.clear()
	var raw_dom = dict.get("domination_streaks", {})
	if typeof(raw_dom) == TYPE_DICTIONARY:
		for k in raw_dom:
			domination_streaks[int(k)] = int(raw_dom[k])

	abandoned_players.clear()
	var raw_ab = dict.get("abandoned_players", {})
	if typeof(raw_ab) == TYPE_DICTIONARY:
		for k in raw_ab:
			abandoned_players[int(k)] = bool(raw_ab[k])

	finished_players.clear()
	for pid in dict.get("finished_players", []):
		finished_players.append(int(pid))

	is_game_over = bool(dict.get("is_game_over", false))
	last_event_text = str(dict.get("last_event_text", ""))

	event_log.clear()
	for ev in dict.get("event_log", []):
		event_log.append(str(ev))
	if event_log.is_empty() and last_event_text != "":
		event_log.append(last_event_text)

	trade_tokens.clear()
	var raw_tokens = dict.get("trade_tokens", {})
	if typeof(raw_tokens) == TYPE_DICTIONARY:
		for k in raw_tokens:
			trade_tokens[int(k)] = int(raw_tokens[k])

	trade_token_cooldowns.clear()
	var raw_cds = dict.get("trade_token_cooldowns", {})
	if typeof(raw_cds) == TYPE_DICTIONARY:
		for k in raw_cds:
			trade_token_cooldowns[int(k)] = int(raw_cds[k])

	var raw_last_trade = dict.get("last_completed_trade", {})
	if typeof(raw_last_trade) == TYPE_DICTIONARY and not raw_last_trade.is_empty():
		var cf_raw = raw_last_trade.get("card_from", {})
		var ct_raw = raw_last_trade.get("card_to", {})
		var cf_dict: Dictionary = (cf_raw as Dictionary).duplicate(true) if typeof(cf_raw) == TYPE_DICTIONARY else {}
		var ct_dict: Dictionary = (ct_raw as Dictionary).duplicate(true) if typeof(ct_raw) == TYPE_DICTIONARY else {}
		last_completed_trade = {
			"from_id": int(raw_last_trade.get("from_id", 0)),
			"to_id": int(raw_last_trade.get("to_id", 0)),
			"to_name": str(raw_last_trade.get("to_name", "")),
			"card_from_id": str(raw_last_trade.get("card_from_id", "")),
			"card_to_id": str(raw_last_trade.get("card_to_id", "")),
			"card_from": cf_dict,
			"card_to": ct_dict,
			"returned": bool(raw_last_trade.get("returned", false))
		}
	else:
		last_completed_trade.clear()

	var raw_trade = dict.get("pending_trade", {})
	if typeof(raw_trade) == TYPE_DICTIONARY and not raw_trade.is_empty():
		pending_trade = {
			"from_id": int(raw_trade.get("from_id", 0)),
			"to_id": int(raw_trade.get("to_id", 0)),
			"card_from_id": str(raw_trade.get("card_from_id", "")),
			"card_from_kind": str(raw_trade.get("card_from_kind", "number")),
			"card_from_is_purple": bool(raw_trade.get("card_from_is_purple", false)),
			"status": str(raw_trade.get("status", "PENDING"))
		}
	else:
		pending_trade.clear()

	var raw_cc = dict.get("pending_craft_choice", {})
	if typeof(raw_cc) == TYPE_DICTIONARY and not raw_cc.is_empty():
		var opts_arr: Array = []
		for o in raw_cc.get("options", []):
			opts_arr.append(int(o))
		pending_craft_choice = {
			"player_id": int(raw_cc.get("player_id", 0)),
			"sum": int(raw_cc.get("sum", 0)),
			"options": opts_arr
		}
	else:
		pending_craft_choice.clear()

	rejected_trades_this_turn.clear()
	var raw_rej = dict.get("rejected_trades_this_turn", {})
	if typeof(raw_rej) == TYPE_DICTIONARY:
		for k in raw_rej:
			var arr = []
			for tid in raw_rej[k]:
				arr.append(int(tid))
			rejected_trades_this_turn[int(k)] = arr

	completed_trades_this_turn.clear()
	var raw_comp = dict.get("completed_trades_this_turn", {})
	if typeof(raw_comp) == TYPE_DICTIONARY:
		for k in raw_comp:
			var arr_comp: Array = []
			for tid in raw_comp[k]:
				arr_comp.append(int(tid))
			completed_trades_this_turn[int(k)] = arr_comp

	player_craft_stacks.clear()
	var raw_cs = dict.get("player_craft_stacks", {})
	if typeof(raw_cs) == TYPE_DICTIONARY:
		for k in raw_cs:
			var cs_arr: Array = []
			for c_dict in raw_cs[k]:
				cs_arr.append(Card.from_dict(c_dict))
			player_craft_stacks[int(k)] = cs_arr

	uno_called.clear()
	var raw_uno = dict.get("uno_called", {})
	if typeof(raw_uno) == TYPE_DICTIONARY:
		for k in raw_uno:
			uno_called[int(k)] = bool(raw_uno[k])

	if dict.get("current_card") != null:
		current_card = Card.from_dict(dict["current_card"])
	else:
		current_card = null

	if dict.get("taken_from_table_this_turn") != null:
		taken_from_table_this_turn = Card.from_dict(dict["taken_from_table_this_turn"])
	else:
		taken_from_table_this_turn = null

	table_cards.clear()
	for c_dict in dict.get("table_cards", []):
		table_cards.append(Card.from_dict(c_dict))

	played_cards.clear()
	var raw_played: Array = dict.get("played_cards", dict.get("recent_played_cards", []))
	for c_dict in raw_played:
		played_cards.append(Card.from_dict(c_dict))

	if dict.has("deck"):
		deck.clear()
		for c_dict in dict.get("deck", []):
			deck.append(Card.from_dict(c_dict))

	if dict.has("craft_deck"):
		craft_deck.clear()
		for c_dict in dict.get("craft_deck", []):
			craft_deck.append(Card.from_dict(c_dict))

	if dict.has("craft_discard"):
		craft_discard.clear()
		for c_dict in dict.get("craft_discard", []):
			craft_discard.append(Card.from_dict(c_dict))

	players.clear()
	for p_dict in dict.get("players", []):
		var hand = []
		for c_dict in p_dict.get("hand", []):
			hand.append(Card.from_dict(c_dict))
		players.append({
			"id": int(p_dict.get("id", 0)),
			"name": str(p_dict.get("name", "")),
			"is_bot": bool(p_dict.get("is_bot", false)),
			"finished_rank": int(p_dict.get("finished_rank", 0)),
			"hand": hand
		})

	notify_state_changed()

	if prev_trade.is_empty() and not pending_trade.is_empty():
		trade_requested.emit(int(pending_trade["from_id"]), int(pending_trade["to_id"]))
	if not was_game_over and is_game_over:
		emit_game_over()

func notify_state_changed() -> void:
	state_changed.emit()
