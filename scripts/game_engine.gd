class_name GameEngine
extends RefCounted

signal state_changed()
signal trade_requested(from_id: int, to_id: int)
signal trade_resolved(from_id: int, to_id: int, accepted: bool)
signal game_over(results: Array) # Array of { id, name, rank, is_bot }
signal action_logged(message: String)

var settings: RoomSettings

var players: Array = [] # Array of Dicts: { id: int, name: String, hand: Array[Card], finished_rank: int, is_bot: bool }
const MAX_CARD_HISTORY := 12

var deck: Array = [] # Array[Card]
var played_cards: Array = [] # Discard pile Array[Card]
var card_history: Array = [] # Copies of recently played cards (preserved across reshuffles)
var current_card: Card = null
var table_cards: Array = [] # 3 open market cards

var turn_index: int = 0
var direction: int = 1 # 1: clockwise, -1: counter-clockwise

var pending_penalty_type: int = 0 # 0: none, W_PLUS2: +2, W_PLUS4: +4, W_PLUS8: +8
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
var market_draw_counter: int = 0 # Every 8th market replacement spawns a purple card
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

# Pre-match Opening Market Swap state
var opening_draft_active: bool = false
var opening_draft_queue: Array = [] # Array[int] player ids in reverse turn order, starter last

# 2v2 Team Mode state
var team_2v2_active: bool = false
var team_2v2_collapsed_to_1v1: bool = false
var team_piles: Array = [] # Array of 2 pile Dictionaries (L=0, R=1)
var team_turn_team: int = 1 # 1 or 2
var team_turn_queue: Array = [] # Remaining player_ids for current team's turn
var team_turn_used_piles: Array = [] # Pile indices already played/skipped this team turn
var team_captain_idx: Dictionary = { 1: 0, 2: 0 } # team_id -> 0 or 1
var team_rosters: Dictionary = { 1: [], 2: [] } # team_id -> Array[int]
var team_selected_pile: Dictionary = {} # player_id -> 0 or 1 (remembered selection)
var team_swap_used_this_turn: bool = false
var ghost_players: Dictionary = {} # player_id -> bool
var team_active_pile_idx: int = 0

func _init(room_settings: RoomSettings = null):
	if room_settings != null:
		settings = room_settings
	else:
		settings = RoomSettings.new()

func is_score_rush() -> bool:
	return settings != null and settings.is_score_rush()

func is_first_out() -> bool:
	return settings != null and settings.is_first_out()

func is_team_2v2() -> bool:
	return team_2v2_active

func get_player_team(pid: int) -> int:
	return Team2v2Rules.get_player_team(self, pid)

func is_ghost_player(pid: int) -> bool:
	return Team2v2Rules.is_ghost(self, pid)

func get_teammate_id(pid: int) -> int:
	return Team2v2Rules.get_teammate_id(self, pid)

func is_pile_locked_for_player(pid: int) -> bool:
	return Team2v2Rules.is_pile_locked_for_player(self, pid)

func get_effective_pile_idx(pid: int) -> int:
	return Team2v2Rules.get_effective_pile_idx(self, pid)

func select_pile(player_id: int, pile_idx: int) -> Dictionary:
	return Team2v2Rules.select_pile(self, player_id, pile_idx)

func skip_blocked_pile(player_id: int) -> Dictionary:
	return Team2v2Rules.skip_blocked_pile(self, player_id)

func is_active_pile_blocked_for_player(player_id: int) -> bool:
	if not team_2v2_active or team_piles.size() < 2 or is_ghost_player(player_id):
		return false
	var p_idx: int = get_effective_pile_idx(player_id)
	var pile: Dictionary = team_piles[p_idx]
	if not bool(pile.get("blocked", false)):
		return false
	var pen_tgt: int = int(pile.get("penalty_target_id", 0))
	var pen_type: int = int(pile.get("pending_penalty_type", 0))
	if pen_type != 0 and pen_tgt == player_id:
		return false
	return true

func can_swap_with_teammate(player_id: int) -> bool:
	return Team2v2Rules.can_swap_with_teammate(self, player_id)

func swap_with_teammate(player_id: int, my_card_id: String, mate_card_id: String) -> Dictionary:
	return Team2v2Rules.swap_with_teammate(self, player_id, my_card_id, mate_card_id)

func convert_player_to_bot(player_id: int) -> bool:
	var p: Dictionary = find_player(player_id)
	if p.is_empty():
		return false
	p["is_bot"] = true
	log_event("%s left — replaced by a bot." % str(p.get("name", "Player")))
	notify_state_changed()
	return true

func get_player_score(pid: int) -> int:
	return int(scores.get(pid, 0))

func get_player_combo_step(pid: int) -> int:
	return clampi(int(combo_steps.get(pid, 0)), 0, ScoreRushBalance.get_max_combo_step())

func get_player_combo_multiplier(pid: int) -> float:
	return ScoreRushBalance.get_combo_multiplier_for_step(get_player_combo_step(pid))

func get_player_domination_streak(pid: int) -> int:
	return maxi(0, int(domination_streaks.get(pid, 0)))

func log_event(msg: String) -> void:
	last_event_text = msg
	if msg != "":
		event_log.append(msg)
		if event_log.size() > 20:
			event_log = event_log.slice(event_log.size() - 20)
	action_logged.emit(msg)

func record_history_card(card: Card) -> void:
	if card == null:
		return
	card_history.append(Card.new(card.clr, card.weight, card.id, false, card.played_by))
	if card_history.size() > MAX_CARD_HISTORY:
		card_history = card_history.slice(card_history.size() - MAX_CARD_HISTORY)

func setup_game(player_list: Array) -> void:
	players.clear()
	deck.clear()
	played_cards.clear()
	card_history.clear()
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
	opening_draft_active = false
	opening_draft_queue.clear()
	team_2v2_active = false
	team_2v2_collapsed_to_1v1 = false
	team_piles.clear()
	team_turn_team = 1
	team_turn_queue.clear()
	team_turn_used_piles.clear()
	team_captain_idx = { 1: 0, 2: 0 }
	team_rosters = { 1: [], 2: [] }
	team_selected_pile.clear()
	team_swap_used_this_turn = false
	ghost_players.clear()
	team_active_pile_idx = 0
	event_log.clear()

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
			"is_bot": bool(p_info.get("is_bot", false)),
			"team": int(p_info.get("team", 0))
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
	DeckCraftRules.shuffle_array(deck)
	if settings.enable_super_craft:
		create_craft_deck()
		DeckCraftRules.shuffle_array(craft_deck)
	deal_initial_hands()
	spawn_table_cards()
	if settings.is_team_2v2():
		Team2v2Rules.setup_match(self, match_rng)
	else:
		set_start_card()
	OpeningDraftRules.init_opening_draft(self)

	if not opening_draft_active:
		log_event("Match started!")
	notify_state_changed()

func is_opening_draft_turn(player_id: int) -> bool:
	return OpeningDraftRules.is_player_draft_turn(self, player_id)

func get_active_opening_draft_player_id() -> int:
	return OpeningDraftRules.get_active_draft_player_id(self)

func perform_opening_swap(player_id: int, hand_card_id: String, table_index: int) -> Dictionary:
	return OpeningDraftRules.perform_swap(self, player_id, hand_card_id, table_index)

func pass_opening_draft(player_id: int) -> Dictionary:
	return OpeningDraftRules.pass_draft(self, player_id)

func create_deck() -> void:
	DeckCraftRules.create_deck(self)

func create_craft_deck() -> void:
	DeckCraftRules.create_craft_deck(self)

static func count_purple_in_hand(player_dict: Dictionary) -> int:
	return DeckCraftRules.count_purple_in_hand(player_dict)

func draw_from_deck(allow_plus4: bool = true) -> Card:
	return DeckCraftRules.draw_from_deck(self, allow_plus4)

func deal_initial_hands() -> void:
	DeckCraftRules.deal_initial_hands(self)

func spawn_table_cards() -> void:
	DeckCraftRules.spawn_table_cards(self)

func set_start_card() -> void:
	DeckCraftRules.set_start_card(self)

func refill_table_cards(allow_plus4: bool = true) -> void:
	DeckCraftRules.refill_table_cards(self, allow_plus4)

func get_turns_until_next_purple() -> int:
	return DeckCraftRules.get_turns_until_next_purple(self)

func choose_crafted_card(player_id: int, super_weight: int) -> Dictionary:
	return DeckCraftRules.choose_crafted_card(self, player_id, super_weight)

func get_active_players() -> Array:
	var active: Array = []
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

static func card_label(card: Card) -> String:
	return CardCatalog.get_card_label(card)

func can_play_card(player_id: int, card: Card) -> Dictionary:
	if is_game_over:
		return {"can": false, "reason": "Game is over"}
	var p = find_player(player_id)
	if p.is_empty() or p["finished_rank"] > 0:
		return {"can": false, "reason": "Player not active"}
	var cur = get_current_player()
	if cur.is_empty() or cur["id"] != player_id:
		return {"can": false, "reason": "Not your turn"}
	if opening_draft_active:
		return {"can": false, "reason": "Opening market swap in progress"}
	if not pending_trade.is_empty():
		return {"can": false, "reason": "Trade pending"}
	if not pending_craft_choice.is_empty():
		return {"can": false, "reason": "Supercard choice pending"}
	if team_2v2_active:
		if is_ghost_player(player_id):
			if not settings.enable_super_craft:
				return {"can": false, "reason": "Ghost cannot play cards"}
			if not card.is_purple_craft():
				return {"can": false, "reason": "Ghost can only craft purple cards"}
			if taken_from_table_this_turn != null:
				return {"can": false, "reason": "Already drew a card this turn"}
			for pile in team_piles:
				var top_c: Card = pile.get("current_card", null)
				if top_c != null and top_c.weight >= 0 and top_c.weight <= 9 and card.weight == top_c.weight:
					return {"can": true, "reason": ""}
			return {"can": false, "reason": "Purple card must match a table digit (0-9)"}
		Team2v2Rules.sync_active_pile_view(self)
		if is_active_pile_blocked_for_player(player_id):
			return {"can": false, "reason": "Pile is blocked — press Pass to skip"}

	if pending_penalty_type != 0:
		var allow_escalation: bool = settings == null or settings.enable_penalty_escalation
		if plus_two_taken_this_penalty == 0 and CardCatalog.can_counter_penalty(pending_penalty_type, card.weight, allow_escalation):
			return {"can": true, "reason": ""}
		match pending_penalty_type:
			CardCatalog.W_PLUS2:
				return {"can": false, "reason": "Must play +2, +4, +8 or take penalty" if allow_escalation else "Must play +2 or take penalty"}
			CardCatalog.W_PLUS4:
				return {"can": false, "reason": "Must play +4, +8 or take penalty" if allow_escalation else "Must play +4 or take penalty"}
			_:
				return {"can": false, "reason": "Must play +8 or take penalty"}

	if taken_from_table_this_turn != null and card.id != taken_from_table_this_turn.id:
		return {"can": false, "reason": "Can only play card taken from market"}

	if card.is_purple_craft():
		if not settings.enable_super_craft:
			return {"can": false, "reason": "Super Craft disabled"}
		if current_card != null and current_card.weight >= 0 and current_card.weight <= 9 and card.weight == current_card.weight:
			return {"can": true, "reason": ""}
		return {"can": false, "reason": "Purple card must match table digit (0-9)"}

	if CardCatalog.is_wild_free_play(card.weight):
		return {"can": true, "reason": ""}
	if current_card != null and (card.clr == current_card.clr or card.weight == current_card.weight):
		return {"can": true, "reason": ""}

	return {"can": false, "reason": "Card does not match color or value"}

func _apply_forgot_uno_penalty(p: Dictionary, player_id: int) -> void:
	if p["hand"].size() == 1 and not uno_called.get(player_id, false):
		p["hand"].append(draw_from_deck(false))
		p["hand"].append(draw_from_deck(false))
		log_event("%s forgot UNO! +2 cards" % p["name"])

func play_card(player_id: int, card_id: String, chosen_color: int = 0, target_player_id: int = 0, discard_ids: Array = []) -> Dictionary:
	var card: Card = get_card_by_id(player_id, card_id)
	if card == null:
		return {"success": false, "reason": "Card not found"}

	var check := can_play_card(player_id, card)
	if not check["can"]:
		return {"success": false, "reason": check["reason"]}

	var p: Dictionary = find_player(player_id)
	var my_team_chk: int = get_player_team(player_id) if team_2v2_active else 0
	if card.weight == CardCatalog.W_CHANGE_HANDS and p["hand"].size() > 1:
		var target_chk: Dictionary = find_player(target_player_id)
		if target_player_id == player_id or target_chk.is_empty() or int(target_chk.get("finished_rank", 0)) > 0:
			return {"success": false, "reason": "Select a valid opponent"}
		if team_2v2_active and (is_ghost_player(target_player_id) or (my_team_chk != 0 and int(target_chk.get("team", 0)) == my_team_chk)):
			return {"success": false, "reason": "Select a valid opponent"}

	var resolved_plus8_target_id: int = target_player_id
	if card.weight == CardCatalog.W_PLUS8:
		var eligible_opps: Array = []
		for op in players:
			var opid: int = int(op.get("id", 0))
			if opid == player_id or int(op.get("finished_rank", 0)) > 0:
				continue
			if team_2v2_active and (is_ghost_player(opid) or (my_team_chk != 0 and int(op.get("team", 0)) == my_team_chk)):
				continue
			eligible_opps.append(op)
		if eligible_opps.size() == 1 and resolved_plus8_target_id <= 0:
			resolved_plus8_target_id = int(eligible_opps[0].get("id", 0))
		if not eligible_opps.is_empty():
			var t8_chk: Dictionary = find_player(resolved_plus8_target_id)
			if resolved_plus8_target_id == player_id or t8_chk.is_empty() or int(t8_chk.get("finished_rank", 0)) > 0:
				return {"success": false, "reason": "Select a valid opponent"}
			if team_2v2_active and (is_ghost_player(resolved_plus8_target_id) or (my_team_chk != 0 and int(t8_chk.get("team", 0)) == my_team_chk)):
				return {"success": false, "reason": "Select a valid opponent"}

	var card_idx: int = -1
	for i in range(p["hand"].size()):
		if p["hand"][i].id == card_id:
			card_idx = i
			break
	if card_idx == -1:
		return {"success": false, "reason": "Card not found in hand"}

	card = p["hand"].pop_at(card_idx)

	if card.is_purple_craft():
		return _play_purple_craft_card(p, player_id, card)
	if card.weight == CardCatalog.W_COLOR_STACK:
		return _play_color_stack_card(p, player_id, card, chosen_color)
	if card.weight == CardCatalog.W_CARD_DROP:
		return _play_card_drop_card(p, player_id, card, discard_ids)
	if card.weight == CardCatalog.W_CHANGE_HANDS:
		return _play_change_hands_card(p, player_id, card, target_player_id)
	return _play_standard_or_wild_card(p, player_id, card, chosen_color, resolved_plus8_target_id)

func _play_purple_craft_card(p: Dictionary, player_id: int, card: Card) -> Dictionary:
	taken_from_table_this_turn = null
	var is_2v2_ghost: bool = team_2v2_active and is_ghost_player(player_id)
	if not is_2v2_ghost:
		_apply_forgot_uno_penalty(p, player_id)

	if not player_craft_stacks.has(player_id):
		player_craft_stacks[player_id] = []
	card.is_trade_locked = false
	card.played_by = str(p.get("name", ""))
	player_craft_stacks[player_id].append(card)

	var sr_finished: bool = ScoreRushRules.award_score_rush_play(self, player_id, card, "craft")
	if is_game_over:
		notify_state_changed()
		return {"success": true, "finished": true, "game_over": true}
	if sr_finished:
		advance_turn(1)
		notify_state_changed()
		return {"success": true, "finished": true}

	if p["hand"].is_empty():
		if team_2v2_active:
			if not is_2v2_ghost:
				# Keep player's incomplete (or ready-to-pick) craft slots when entering Ghost state!
				Team2v2Rules.handle_player_empty_hand(self, p, clampi(team_active_pile_idx, 0, 1))
			if is_game_over or not team_2v2_active:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": is_game_over}
		else:
			if not is_score_rush():
				DeckCraftRules.flush_player_craft_to_discard(self, player_id)
			handle_player_finish(p)
			if is_game_over:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": true}

	var cstack: Array = player_craft_stacks.get(player_id, [])
	if cstack.size() >= 3:
		var craft_sum: int = 0
		for cc in cstack:
			craft_sum += cc.weight
		pending_craft_choice = {
			"player_id": player_id,
			"sum": craft_sum,
			"options": CardCatalog.get_unlocked_craft_weights(craft_sum)
		}
		log_event("%s filled Craft (%d) — choose a supercard!" % [p["name"], craft_sum])
		notify_state_changed()
		return {"success": true, "craft_choice": true}

	if int(p.get("finished_rank", 0)) > 0:
		advance_turn(1)
		notify_state_changed()
		return {"success": true, "finished": true}

	log_event("%s crafted %s (%d/3)" % [p["name"], card_label(card), cstack.size()])
	advance_turn(1)
	notify_state_changed()
	return {"success": true}

func _play_color_stack_card(p: Dictionary, player_id: int, card: Card, chosen_color: int) -> Dictionary:
	var prev_clr: int = current_card.clr if (current_card != null and CardCatalog.is_standard_color(current_card.clr)) else CardCatalog.CLR_RED
	var stack_clr: int = chosen_color if chosen_color in CardCatalog.ALL_PLAYABLE_COLORS else CardCatalog.CLR_RED
	var matching_indices: Array = []
	for i in range(p["hand"].size()):
		if p["hand"][i].clr == stack_clr:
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
		record_history_card(discarded_cards[d_i])

	# Choosing Purple (5) keeps the previous table color unchanged
	card.clr = prev_clr if stack_clr == CardCatalog.CLR_PURPLE else stack_clr
	card.played_by = str(p.get("name", ""))
	played_cards.append(card)
	record_history_card(card)
	taken_from_table_this_turn = null
	if team_2v2_active:
		var cs_pile_idx: int = Team2v2Rules.apply_play_to_active_pile(self, p, card)
		var cs_pile_lbl: String = "L" if cs_pile_idx == 0 else "R"
		if stack_clr == CardCatalog.CLR_PURPLE:
			log_event("%s played Color Stack (Purple, -%d; color stays %s) [%s]" % [p["name"], discarded_cards.size(), CardCatalog.get_color_name(card.clr), cs_pile_lbl])
		else:
			log_event("%s played Color Stack (%s, -%d) [%s]" % [p["name"], CardCatalog.get_color_name(stack_clr), discarded_cards.size(), cs_pile_lbl])
		if p["hand"].is_empty():
			Team2v2Rules.handle_player_empty_hand(self, p, cs_pile_idx)
			if is_game_over or not team_2v2_active:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": is_game_over}
			Team2v2Rules.advance_sub_turn(self)
			notify_state_changed()
			return {"success": true, "finished": true}
		Team2v2Rules.advance_sub_turn(self)
		notify_state_changed()
		return {"success": true}

	current_card = card
	if stack_clr == CardCatalog.CLR_PURPLE:
		log_event("%s played Color Stack (Purple, -%d; color stays %s)" % [p["name"], discarded_cards.size(), CardCatalog.get_color_name(card.clr)])
	else:
		log_event("%s played Color Stack (%s, -%d)" % [p["name"], CardCatalog.get_color_name(stack_clr), discarded_cards.size()])

	var sr_finished: bool = ScoreRushRules.award_score_rush_play(self, player_id, card, "card", discarded_cards.size())
	if is_game_over:
		notify_state_changed()
		return {"success": true, "finished": true, "game_over": true}
	if sr_finished:
		advance_turn(1)
		notify_state_changed()
		return {"success": true, "finished": true}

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

func _play_card_drop_card(p: Dictionary, player_id: int, card: Card, discard_ids: Array) -> Dictionary:
	var prev_clr: int = current_card.clr if (current_card != null and CardCatalog.is_standard_color(current_card.clr)) else CardCatalog.CLR_RED
	var rem_size: int = p["hand"].size()
	# Anti-one-shot balance matching Color Stack: always leave at least 1 card in hand if hand was non-empty.
	var max_discard: int = mini(3, maxi(0, rem_size - 1))

	var discarded_cards: Array = []
	var seen_ids: Dictionary = {}
	for raw_id in discard_ids:
		if discarded_cards.size() >= max_discard:
			break
		var did: String = str(raw_id)
		if did == "" or seen_ids.has(did):
			continue
		seen_ids[did] = true
		for i in range(p["hand"].size() - 1, -1, -1):
			if p["hand"][i].id == did:
				var rem: Card = p["hand"].pop_at(i)
				rem.played_by = str(p.get("name", ""))
				discarded_cards.append(rem)
				break

	for d_i in range(discarded_cards.size() - 1, -1, -1):
		played_cards.append(discarded_cards[d_i])
		record_history_card(discarded_cards[d_i])

	# Color stays unchanged (no color picker).
	card.clr = prev_clr
	card.played_by = str(p.get("name", ""))
	played_cards.append(card)
	record_history_card(card)
	taken_from_table_this_turn = null
	if team_2v2_active:
		var cd_pile_idx: int = Team2v2Rules.apply_play_to_active_pile(self, p, card)
		var cd_pile_lbl: String = "L" if cd_pile_idx == 0 else "R"
		log_event("%s played Card Drop (-%d; color stays %s) [%s]" % [p["name"], discarded_cards.size(), CardCatalog.get_color_name(card.clr), cd_pile_lbl])
		if p["hand"].is_empty():
			Team2v2Rules.handle_player_empty_hand(self, p, cd_pile_idx)
			if is_game_over or not team_2v2_active:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": is_game_over}
			Team2v2Rules.advance_sub_turn(self)
			notify_state_changed()
			return {"success": true, "finished": true}
		Team2v2Rules.advance_sub_turn(self)
		notify_state_changed()
		return {"success": true}

	current_card = card
	log_event("%s played Card Drop (-%d; color stays %s)" % [p["name"], discarded_cards.size(), CardCatalog.get_color_name(card.clr)])

	var sr_finished: bool = ScoreRushRules.award_score_rush_play(self, player_id, card, "card", discarded_cards.size())
	if is_game_over:
		notify_state_changed()
		return {"success": true, "finished": true, "game_over": true}
	if sr_finished:
		advance_turn(1)
		notify_state_changed()
		return {"success": true, "finished": true}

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

func _play_change_hands_card(p: Dictionary, player_id: int, card: Card, target_player_id: int) -> Dictionary:
	card.clr = current_card.clr if (current_card != null and CardCatalog.is_standard_color(current_card.clr)) else CardCatalog.CLR_RED
	card.played_by = str(p.get("name", ""))
	played_cards.append(card)
	record_history_card(card)
	taken_from_table_this_turn = null
	if team_2v2_active:
		var ch_pile_idx: int = Team2v2Rules.apply_play_to_active_pile(self, p, card)
		var ch_pile_lbl: String = "L" if ch_pile_idx == 0 else "R"
		if p["hand"].is_empty():
			log_event("%s played Change Hands (last card!) [%s]" % [p["name"], ch_pile_lbl])
			Team2v2Rules.handle_player_empty_hand(self, p, ch_pile_idx)
			if is_game_over or not team_2v2_active:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": is_game_over}
			Team2v2Rules.advance_sub_turn(self)
			notify_state_changed()
			return {"success": true, "finished": true}
		var ch_target: Dictionary = find_player(target_player_id)
		var ch_tmp: Array = p["hand"]
		p["hand"] = ch_target["hand"]
		ch_target["hand"] = ch_tmp
		uno_called.erase(player_id)
		uno_called.erase(target_player_id)
		log_event("%s swapped hands with %s! [%s]" % [p["name"], ch_target["name"], ch_pile_lbl])
		Team2v2Rules.advance_sub_turn(self)
		notify_state_changed()
		return {"success": true}

	current_card = card

	var sr_finished: bool = ScoreRushRules.award_score_rush_play(self, player_id, card, "card")
	if is_game_over:
		notify_state_changed()
		return {"success": true, "finished": true, "game_over": true}
	if sr_finished:
		advance_turn(1)
		notify_state_changed()
		return {"success": true, "finished": true}

	if p["hand"].is_empty():
		log_event("%s played Change Hands (last card!)" % p["name"])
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
	log_event("%s swapped hands with %s!" % [p["name"], swap_target["name"]])
	advance_turn(1)
	notify_state_changed()
	return {"success": true}

func _play_standard_or_wild_card(p: Dictionary, player_id: int, card: Card, chosen_color: int, resolved_plus8_target_id: int) -> Dictionary:
	if CardCatalog.is_wild_color_choice(card.weight):
		card.clr = chosen_color if CardCatalog.is_standard_color(chosen_color) else CardCatalog.CLR_RED

	card.played_by = str(p.get("name", ""))
	played_cards.append(card)
	record_history_card(card)

	if team_2v2_active:
		var exit_pile_idx: int = Team2v2Rules.apply_play_to_active_pile(self, p, card, resolved_plus8_target_id)
		var pile_label: String = "L" if exit_pile_idx == 0 else "R"
		if card.weight == CardCatalog.W_PLUS8 and resolved_plus8_target_id > 0:
			var t8_p2: Dictionary = find_player(resolved_plus8_target_id)
			var t8_name2: String = str(t8_p2.get("name", "")) if not t8_p2.is_empty() else ""
			var pen_preview2: int = int(team_piles[exit_pile_idx].get("stacked_penalty_count", 8))
			if t8_name2 != "":
				log_event("%s played %s -> %s (+%d) [%s]" % [p["name"], card_label(card), t8_name2, pen_preview2, pile_label])
			else:
				log_event("%s played %s [%s]" % [p["name"], card_label(card), pile_label])
		elif card.weight == CardCatalog.W_REVERSE:
			log_event("%s played %s [%s] (order flipped!)" % [p["name"], card_label(card), pile_label])
		else:
			log_event("%s played %s [%s]" % [p["name"], card_label(card), pile_label])
		taken_from_table_this_turn = null
		_apply_forgot_uno_penalty(p, player_id)
		if p["hand"].is_empty():
			Team2v2Rules.handle_player_empty_hand(self, p, exit_pile_idx)
			if is_game_over or not team_2v2_active:
				notify_state_changed()
				return {"success": true, "finished": true, "game_over": is_game_over}
			Team2v2Rules.advance_sub_turn(self)
			notify_state_changed()
			return {"success": true, "finished": true}
		Team2v2Rules.advance_sub_turn(self)
		notify_state_changed()
		return {"success": true}

	current_card = card
	if card.weight == CardCatalog.W_PLUS8 and resolved_plus8_target_id > 0:
		var t8_player: Dictionary = find_player(resolved_plus8_target_id)
		var t8_name: String = str(t8_player.get("name", "")) if not t8_player.is_empty() else ""
		var new_pen_preview: int = (stacked_penalty_count + 8) if settings.enable_stacking else 8
		if t8_name != "":
			log_event("%s played %s -> %s (+%d)" % [p["name"], card_label(card), t8_name, new_pen_preview])
		else:
			log_event("%s played %s" % [p["name"], card_label(card)])
	else:
		log_event("%s played %s" % [p["name"], card_label(card)])

	taken_from_table_this_turn = null
	_apply_forgot_uno_penalty(p, player_id)

	var step_count := 1
	if card.weight == CardCatalog.W_PLUS2:
		pending_penalty_type = CardCatalog.W_PLUS2
		stacked_penalty_count = (stacked_penalty_count + 2) if settings.enable_stacking else 2
		plus_two_taken_this_penalty = 0
	elif card.weight == CardCatalog.W_PLUS4:
		pending_penalty_type = CardCatalog.W_PLUS4
		stacked_penalty_count = (stacked_penalty_count + 4) if settings.enable_stacking else 4
	elif card.weight == CardCatalog.W_PLUS8:
		pending_penalty_type = CardCatalog.W_PLUS8
		stacked_penalty_count = (stacked_penalty_count + 8) if settings.enable_stacking else 8
		plus_two_taken_this_penalty = 0
	elif card.weight == CardCatalog.W_REVERSE:
		if get_active_players().size() > 2:
			direction *= -1
		elif settings != null and settings.enable_reverse_as_block_1v1:
			step_count = 2
	elif card.weight == CardCatalog.W_BLOCK:
		step_count = 2

	var sr_finished: bool = ScoreRushRules.award_score_rush_play(self, player_id, card, "card")
	if is_game_over:
		notify_state_changed()
		return {"success": true, "finished": true, "game_over": true}
	if sr_finished:
		if card.weight == CardCatalog.W_PLUS8 and resolved_plus8_target_id > 0:
			jump_turn_to_player(resolved_plus8_target_id)
		else:
			advance_turn(step_count)
		notify_state_changed()
		return {"success": true, "finished": true}

	if p["hand"].is_empty():
		handle_player_finish(p)
		if is_game_over:
			notify_state_changed()
			return {"success": true, "finished": true, "game_over": true}
		if card.weight == CardCatalog.W_PLUS8 and resolved_plus8_target_id > 0:
			jump_turn_to_player(resolved_plus8_target_id)
		else:
			advance_turn(step_count)
		notify_state_changed()
		return {"success": true, "finished": true}

	if card.weight == CardCatalog.W_PLUS8 and resolved_plus8_target_id > 0:
		jump_turn_to_player(resolved_plus8_target_id)
	else:
		advance_turn(step_count)
	notify_state_changed()
	return {"success": true}

func draw_market_card(player_id: int, table_index: int) -> Dictionary:
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	var cur := get_current_player()
	if cur.is_empty() or cur["id"] != player_id:
		return {"success": false, "reason": "Not your turn"}
	if opening_draft_active:
		return {"success": false, "reason": "Opening market swap in progress"}
	if not pending_trade.is_empty():
		return {"success": false, "reason": "Trade pending"}
	if not pending_craft_choice.is_empty():
		return {"success": false, "reason": "Supercard choice pending"}

	var p := find_player(player_id)
	if p.is_empty():
		return {"success": false, "reason": "Player not found"}

	if team_2v2_active:
		if is_ghost_player(player_id):
			return Team2v2Rules.ghost_draw_market_card(self, player_id, table_index)
		Team2v2Rules.sync_active_pile_view(self)
		if is_active_pile_blocked_for_player(player_id):
			return {"success": false, "reason": "Pile is blocked — press Pass to skip"}

	if not settings.enable_open_market:
		if CardCatalog.is_penalty_weight(pending_penalty_type):
			ScoreRushRules.reset_combo_and_domination_on_draw(self, player_id, true)
			var allow_p4: bool = not (settings.enable_plus4_balance and pending_penalty_type != CardCatalog.W_PLUS2)
			for _i in range(stacked_penalty_count):
				p["hand"].append(draw_from_deck(allow_p4))
			log_event("%s drew %d penalty cards" % [p["name"], stacked_penalty_count])
			pending_penalty_type = 0
			stacked_penalty_count = 0
			plus_two_taken_this_penalty = 0
			if team_2v2_active:
				Team2v2Rules.save_penalty_progress_to_active_pile(self)
				Team2v2Rules.advance_sub_turn(self)
			else:
				advance_turn(1)
			notify_state_changed()
			return {"success": true, "penalty_cleared": true}

		if taken_from_table_this_turn != null:
			return {"success": false, "reason": "Already drew a card this turn"}
		ScoreRushRules.reset_combo_and_domination_on_draw(self, player_id, false)
		var drawn_single: Card = draw_from_deck()
		p["hand"].append(drawn_single)
		taken_from_table_this_turn = drawn_single
		log_event("%s drew a card from deck" % p["name"])
		notify_state_changed()
		return {"success": true, "card_taken": drawn_single.id}

	if table_index < 0 or table_index >= table_cards.size():
		return {"success": false, "reason": "Invalid market index"}

	if pending_penalty_type == CardCatalog.W_PLUS2:
		if table_cards[table_index].is_purple_craft() and count_purple_in_hand(p) >= 3:
			return {"success": false, "reason": "Max 3 purple craft cards in hand"}
		ScoreRushRules.reset_combo_and_domination_on_draw(self, player_id, true)
		var card: Card = table_cards.pop_at(table_index)
		p["hand"].append(card)
		plus_two_taken_this_penalty += 1

		if settings.instant_market_refill:
			table_cards.insert(table_index, DeckCraftRules.draw_market_replacement(self, true))
		elif table_cards.is_empty() and plus_two_taken_this_penalty < stacked_penalty_count:
			refill_table_cards()

		if plus_two_taken_this_penalty >= stacked_penalty_count:
			var total_taken: int = stacked_penalty_count
			pending_penalty_type = 0
			stacked_penalty_count = 0
			plus_two_taken_this_penalty = 0
			if team_2v2_active:
				Team2v2Rules.save_penalty_progress_to_active_pile(self)
			if not settings.instant_market_refill:
				refill_table_cards()
			log_event("%s took +%d penalty from market" % [p["name"], total_taken])
			if team_2v2_active:
				Team2v2Rules.advance_sub_turn(self)
			else:
				advance_turn(1)
			notify_state_changed()
			return {"success": true, "penalty_cleared": true}
		if team_2v2_active:
			Team2v2Rules.save_penalty_progress_to_active_pile(self)
		notify_state_changed()
		return {"success": true, "penalty_cleared": false}

	if pending_penalty_type == CardCatalog.W_PLUS4 or pending_penalty_type == CardCatalog.W_PLUS8:
		ScoreRushRules.reset_combo_and_domination_on_draw(self, player_id, true)
		var pen_label := "Wild" if pending_penalty_type == CardCatalog.W_PLUS4 else "+8"
		var drawn_count: int = 0
		var total_pen: int = stacked_penalty_count
		var purple_in_hand: int = count_purple_in_hand(p)
		var t_idx: int = table_cards.size() - 1
		while t_idx >= 0 and drawn_count < total_pen:
			var cand: Card = table_cards[t_idx]
			if not cand.is_purple_craft() or purple_in_hand < 3:
				table_cards.pop_at(t_idx)
				p["hand"].append(cand)
				drawn_count += 1
				if cand.is_purple_craft():
					purple_in_hand += 1
			t_idx -= 1
		var allow_p4: bool = not settings.enable_plus4_balance
		for _i in range(maxi(0, total_pen - drawn_count)):
			p["hand"].append(draw_from_deck(allow_p4))

		pending_penalty_type = 0
		stacked_penalty_count = 0
		plus_two_taken_this_penalty = 0
		if team_2v2_active:
			Team2v2Rules.save_penalty_progress_to_active_pile(self)
		refill_table_cards(allow_p4)
		log_event("%s took +%d %s penalty" % [p["name"], total_pen, pen_label])
		if team_2v2_active:
			Team2v2Rules.advance_sub_turn(self)
		else:
			advance_turn(1)
		notify_state_changed()
		return {"success": true, "penalty_cleared": true}

	if taken_from_table_this_turn != null:
		return {"success": false, "reason": "Already took card from table"}

	var peek_card: Card = table_cards[table_index]
	if peek_card.is_purple_craft() and count_purple_in_hand(p) >= 3:
		return {"success": false, "reason": "Max 3 purple craft cards in hand"}

	ScoreRushRules.reset_combo_and_domination_on_draw(self, player_id, false)
	var taken_card: Card = table_cards.pop_at(table_index)
	p["hand"].append(taken_card)
	taken_from_table_this_turn = taken_card
	table_cards.insert(table_index, DeckCraftRules.draw_market_replacement(self, true))

	log_event("%s took %s from market" % [p["name"], card_label(taken_card)])
	notify_state_changed()
	return {"success": true, "card_taken": taken_card.id}

func pass_turn(player_id: int) -> Dictionary:
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	var cur := get_current_player()
	if cur.is_empty() or cur["id"] != player_id:
		return {"success": false, "reason": "Not your turn"}
	if opening_draft_active:
		return {"success": false, "reason": "Opening market swap in progress"}
	if team_2v2_active and is_ghost_player(player_id):
		return Team2v2Rules.ghost_pass_turn(self, player_id)
	if team_2v2_active:
		Team2v2Rules.sync_active_pile_view(self)
		if taken_from_table_this_turn == null and is_active_pile_blocked_for_player(player_id):
			return Team2v2Rules.skip_blocked_pile(self, player_id)
	if pending_penalty_type != 0:
		return {"success": false, "reason": "Must resolve penalty before passing"}
	if not pending_craft_choice.is_empty():
		return {"success": false, "reason": "Supercard choice pending"}
	if taken_from_table_this_turn == null:
		return {"success": false, "reason": "Must draw a card before passing"}

	ScoreRushRules.reset_combo_and_domination_on_draw(self, player_id, true)
	log_event("%s passed" % cur["name"])
	taken_from_table_this_turn = null
	if team_2v2_active:
		var pass_pidx: int = clampi(team_active_pile_idx, 0, 1)
		if pass_pidx < team_piles.size():
			team_piles[pass_pidx]["last_player_id"] = player_id
			team_piles[pass_pidx]["last_player_name"] = str(cur.get("name", ""))
		if not (pass_pidx in team_turn_used_piles):
			team_turn_used_piles.append(pass_pidx)
		Team2v2Rules.advance_sub_turn(self)
	else:
		advance_turn(1)
	notify_state_changed()
	return {"success": true}

func request_trade(from_id: int, to_id: int, card_id: String) -> Dictionary:
	return BlindTradeRules.request_trade(self, from_id, to_id, card_id)

func can_offer_trade_to(from_id: int, to_id: int) -> bool:
	return BlindTradeRules.can_offer_trade_to(self, from_id, to_id)

func can_offer_any_trade(player_id: int) -> bool:
	return BlindTradeRules.can_offer_any_trade(self, player_id)

func cancel_pending_trade_for_player(player_id: int) -> bool:
	return BlindTradeRules.cancel_pending_trade_for_player(self, player_id)

func respond_trade(to_id: int, accept: bool, card_id: String = "") -> Dictionary:
	return BlindTradeRules.respond_trade(self, to_id, accept, card_id)

func can_return_trade(player_id: int) -> bool:
	return BlindTradeRules.can_return_trade(self, player_id)

func return_trade(player_id: int) -> Dictionary:
	return BlindTradeRules.return_trade(self, player_id)

func call_uno(player_id: int) -> Dictionary:
	var p = find_player(player_id)
	if p.is_empty() or p["finished_rank"] > 0:
		return {"success": false, "reason": "Invalid player"}
	uno_called[player_id] = true
	log_event("%s called UNO!" % p["name"])
	notify_state_changed()
	return {"success": true}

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

	if is_score_rush():
		ScoreRushRules.handle_empty_hand(self, player_dict)
		return

	if team_2v2_collapsed_to_1v1:
		Team2v2Rules.finalize_collapsed_1v1(self, pid)
		return

	if int(pending_craft_choice.get("player_id", 0)) == pid:
		pending_craft_choice.clear()
	DeckCraftRules.flush_player_craft_to_discard(self, pid)
	DeckCraftRules.flush_player_purple_hand_to_discard(self, player_dict)

	if is_first_out():
		player_dict["finished_rank"] = 1
		finished_players.append(pid)
		log_event("%s won First Out!" % player_dict["name"])
		for other in players:
			var opid: int = int(other.get("id", 0))
			if opid != pid and int(other.get("finished_rank", 0)) == 0:
				DeckCraftRules.flush_player_craft_to_discard(self, opid)
				DeckCraftRules.flush_player_purple_hand_to_discard(self, other)
				other["finished_rank"] = 2
				finished_players.append(opid)
		is_game_over = true
		emit_game_over()
		return

	var rank: int = finished_players.size() + 1
	player_dict["finished_rank"] = rank
	finished_players.append(pid)
	log_event("%s finished #%d!" % [player_dict["name"], rank])

	var active: Array = get_active_players()
	if active.size() <= 1:
		if active.size() == 1:
			var last_player: Dictionary = active[0]
			var last_pid: int = int(last_player.get("id", 0))
			DeckCraftRules.flush_player_craft_to_discard(self, last_pid)
			DeckCraftRules.flush_player_purple_hand_to_discard(self, last_player)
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
	if team_2v2_active:
		convert_player_to_bot(player_id)
		return
	var cur: Dictionary = get_current_player()
	var was_current: bool = (not cur.is_empty() and int(cur.get("id", 0)) == player_id)

	if is_score_rush() or is_first_out():
		abandoned_players[player_id] = true
		OpeningDraftRules.remove_player_from_draft(self, player_id)
		DeckCraftRules.flush_player_craft_to_discard(self, player_id)
		DeckCraftRules.flush_player_purple_hand_to_discard(self, p)
		if int(pending_craft_choice.get("player_id", 0)) == player_id:
			pending_craft_choice.clear()
		p["finished_rank"] = 2 if is_first_out() else players.size()
		log_event("%s left the match." % p["name"])
		var active_rem: Array = get_active_players()
		if active_rem.size() <= 1:
			if active_rem.size() == 1:
				var survivor: Dictionary = active_rem[0]
				var s_pid: int = int(survivor.get("id", 0))
				if is_score_rush():
					if is_first_out():
						ScoreRushRules.finish_score_rush_match(self, s_pid)
					else:
						ScoreRushRules.finalize_elimination_match(self)
				else:
					finished_players.clear()
					DeckCraftRules.flush_player_craft_to_discard(self, s_pid)
					DeckCraftRules.flush_player_purple_hand_to_discard(self, survivor)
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
				if is_score_rush() and not is_first_out():
					ScoreRushRules.finalize_elimination_match(self)
				else:
					is_game_over = true
					emit_game_over()
		elif was_current:
			_clear_turn_penalties_and_advance()
		notify_state_changed()
		return

	handle_player_finish(p)
	if not is_game_over and was_current:
		_clear_turn_penalties_and_advance()
	notify_state_changed()

func _clear_turn_penalties_and_advance() -> void:
	pending_penalty_type = 0
	stacked_penalty_count = 0
	plus_two_taken_this_penalty = 0
	taken_from_table_this_turn = null
	refill_table_cards()
	advance_turn(1)

func get_results() -> Array:
	var results: Array = []
	for pid in finished_players:
		var p = find_player(int(pid))
		if not p.is_empty():
			results.append({
				"id": p["id"],
				"name": p["name"],
				"rank": p["finished_rank"],
				"score": get_player_score(int(p["id"])),
				"is_bot": p["is_bot"],
				"team": int(p.get("team", 0))
			})
	return results

func emit_game_over() -> void:
	game_over.emit(get_results())

func _finish_current_player_turn_cleanup() -> void:
	var current_p := get_current_player()
	if not current_p.is_empty():
		rejected_trades_this_turn.erase(current_p["id"])
		completed_trades_this_turn.erase(current_p["id"])
		uno_called.erase(current_p["id"])

	taken_from_table_this_turn = null
	_turn_took_from_market = false
	last_completed_trade.clear()
	BlindTradeRules.tick_return_token_cooldown(self, current_p)

func _advance_turn_index_steps(steps: int) -> void:
	var total_players: int = players.size()
	for _s in range(steps):
		for _attempt in range(total_players):
			turn_index = (turn_index + direction) % total_players
			if turn_index < 0:
				turn_index += total_players
			if players[turn_index]["finished_rank"] == 0:
				break

func advance_turn(steps: int = 1) -> void:
	if is_game_over or get_active_players().is_empty():
		return
	if team_2v2_active:
		Team2v2Rules.advance_sub_turn(self)
		return
	_finish_current_player_turn_cleanup()
	_advance_turn_index_steps(steps)
	if plus_two_taken_this_penalty == 0:
		refill_table_cards()

func jump_turn_to_player(target_player_id: int) -> void:
	if is_game_over or get_active_players().is_empty():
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
		_advance_turn_index_steps(1)

	if plus_two_taken_this_penalty == 0:
		refill_table_cards()

func get_card_by_id(player_id: int, card_id: String) -> Card:
	var p = find_player(player_id)
	if p.is_empty():
		return null
	for c in p["hand"]:
		if c.id == card_id:
			return c
	return null

func get_state_dict() -> Dictionary:
	return GameStateSerializer.get_state_dict(self)

func get_masked_state_for_player(target_player_id: int, reveal_all_hands: bool = false) -> Dictionary:
	return GameStateSerializer.get_masked_state_for_player(self, target_player_id, reveal_all_hands)

func apply_state_dict(dict: Dictionary) -> void:
	GameStateSerializer.apply_state_dict(self, dict)

func notify_state_changed() -> void:
	state_changed.emit()
