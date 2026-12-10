class_name GameEngine
extends RefCounted

signal state_changed()
signal trade_requested(from_id: int, to_id: int, card_from: Card)
signal trade_resolved(from_id: int, to_id: int, accepted: bool)
signal game_over(results: Array) # Array of { id, name, rank }

var settings: RoomSettings
var modifiers: Array = [] # List of RuleModifier instances

var players: Array = [] # Array of Dicts: { id: int, name: String, hand: Array[Card], finished_rank: int, is_bot: bool }
var deck: Array = [] # Array[Card]
var played_cards: Array = [] # Discard pile Array[Card]
var current_card: Card = null
var table_cards: Array = [] # 3 open market cards

var turn_index: int = 0
var direction: int = 1 # 1: clockwise, -1: counter-clockwise

var pending_penalty_type: int = 0 # 0: none, 13: +2, 14: +4
var stacked_penalty_count: int = 0
var plus_two_taken_this_penalty: int = 0

var taken_from_table_this_turn: Card = null
var pending_trade: Dictionary = {} # { from_id, to_id, card_from_id, status }
var rejected_trades_this_turn: Dictionary = {} # { from_id: [to_id] }

var finished_players: Array = [] # Array of player_ids in finish order
var is_game_over: bool = false
var uno_called: Dictionary = {} # player_id -> bool

func _init(room_settings: RoomSettings = null):
	if room_settings != null:
		settings = room_settings
	else:
		settings = RoomSettings.new()

func register_modifier(mod: RuleModifier) -> void:
	modifiers.append(mod)

func setup_game(player_list: Array) -> void:
	players.clear()
	deck.clear()
	played_cards.clear()
	table_cards.clear()
	finished_players.clear()
	pending_trade.clear()
	rejected_trades_this_turn.clear()
	uno_called.clear()
	
	turn_index = 0
	direction = 1
	pending_penalty_type = 0
	stacked_penalty_count = 0
	plus_two_taken_this_penalty = 0
	taken_from_table_this_turn = null
	is_game_over = false
	
	for p_info in player_list:
		players.append({
			"id": int(p_info.get("id", 0)),
			"name": str(p_info.get("name", "Player")),
			"hand": [],
			"finished_rank": 0,
			"is_bot": bool(p_info.get("is_bot", false))
		})
	
	create_deck()
	deck.shuffle()
	deal_initial_hands()
	spawn_table_cards()
	set_start_card()
	
	for mod in modifiers:
		mod.on_game_start(self)
		
	notify_state_changed()

func create_deck() -> void:
	deck.clear()
	for clr in range(1, 5):
		deck.append(Card.new(clr, 0))
		for _repeat in range(2):
			for num in range(1, 10):
				deck.append(Card.new(clr, num))
			deck.append(Card.new(clr, 10))
			deck.append(Card.new(clr, 11))
			deck.append(Card.new(clr, 13))
	for _i in range(4):
		deck.append(Card.new(0, 12))
		deck.append(Card.new(0, 14))

func draw_from_deck() -> Card:
	if deck.is_empty():
		if played_cards.size() > 1:
			var top_card = played_cards.pop_back()
			deck = played_cards.duplicate()
			played_cards.clear()
			played_cards.append(top_card)
			deck.shuffle()
		else:
			return Card.new(randi() % 4 + 1, randi() % 10)
	return deck.pop_back()

func deal_initial_hands() -> void:
	for _i in range(7):
		for p in players:
			p["hand"].append(draw_from_deck())

func spawn_table_cards() -> void:
	table_cards.clear()
	for _i in range(3):
		table_cards.append(draw_from_deck())

func set_start_card() -> void:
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
	return players[turn_index]

func find_player(player_id: int) -> Dictionary:
	for p in players:
		if p["id"] == player_id:
			return p
	return {}

func can_play_card(player_id: int, card: Card) -> Dictionary:
	if is_game_over:
		return {"can": false, "reason": "Game is over"}
	var p = find_player(player_id)
	if p.is_empty() or p["finished_rank"] > 0:
		return {"can": false, "reason": "Player not active"}
	if get_current_player()["id"] != player_id:
		return {"can": false, "reason": "Not your turn"}
	if not pending_trade.is_empty():
		return {"can": false, "reason": "Trade pending"}

	if pending_penalty_type == 13:
		if settings.enable_stacking and card.weight == 13:
			return {"can": true, "reason": ""}
		return {"can": false, "reason": "Must stack +2 or take penalty"}
	
	if pending_penalty_type == 14:
		if settings.enable_stacking and card.weight == 14:
			return {"can": true, "reason": ""}
		return {"can": false, "reason": "Must stack +4 or take penalty"}

	if taken_from_table_this_turn != null:
		if card.id != taken_from_table_this_turn.id:
			return {"can": false, "reason": "Can only play card taken from table"}

	if card.weight == 12 or card.weight == 14:
		return {"can": true, "reason": ""}
	if card.clr == current_card.clr:
		return {"can": true, "reason": ""}
	if card.weight == current_card.weight:
		return {"can": true, "reason": ""}

	return {"can": false, "reason": "Card does not match color or value"}

func play_card(player_id: int, card_id: String, chosen_color: int = 0) -> Dictionary:
	var card = get_card_by_id(player_id, card_id)
	if card == null:
		return {"success": false, "reason": "Card not found"}
		
	var check = can_play_card(player_id, card)
	if not check["can"]:
		return {"success": false, "reason": check["reason"]}
	
	var p = find_player(player_id)
	var card_idx = -1
	for i in range(p["hand"].size()):
		if p["hand"][i].id == card_id:
			card_idx = i
			break
	
	card = p["hand"].pop_at(card_idx)
	
	for mod in modifiers:
		if not mod.on_before_action(self, player_id, "play_card", {"card": card, "color": chosen_color}):
			p["hand"].insert(card_idx, card)
			return {"success": false, "reason": "Blocked by modifier"}
	
	if card.weight == 12 or card.weight == 14:
		card.clr = chosen_color if chosen_color in [1, 2, 3, 4] else 1
	
	current_card = card
	played_cards.append(card)
	
	for mod in modifiers:
		mod.on_card_played(self, player_id, card)
	
	taken_from_table_this_turn = null
	
	if p["hand"].size() == 1 and not uno_called.get(player_id, false):
		p["hand"].append(draw_from_deck())
		p["hand"].append(draw_from_deck())
	
	if p["hand"].is_empty():
		handle_player_finish(p)
		if is_game_over:
			notify_state_changed()
			return {"success": true, "finished": true, "game_over": true}
		advance_turn()
		notify_state_changed()
		return {"success": true, "finished": true}

	var skip_turn_advance = false
	if card.weight == 13:
		pending_penalty_type = 13
		stacked_penalty_count = (stacked_penalty_count + 2) if settings.enable_stacking else 2
	elif card.weight == 14:
		pending_penalty_type = 14
		stacked_penalty_count = (stacked_penalty_count + 4) if settings.enable_stacking else 4
	elif card.weight == 10:
		if get_active_players().size() > 2:
			direction *= -1
	elif card.weight == 11:

func draw_market_card(player_id: int, table_index: int) -> Dictionary:
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	if get_current_player()["id"] != player_id:
		return {"success": false, "reason": "Not your turn"}
	if not pending_trade.is_empty():
		return {"success": false, "reason": "Trade pending"}
	if table_index < 0 or table_index >= table_cards.size():
		return {"success": false, "reason": "Invalid market index"}
	
	var p = find_player(player_id)
	
	if pending_penalty_type == 13:
		var card = table_cards.pop_at(table_index)
		p["hand"].append(card)
		plus_two_taken_this_penalty += 1
		
		for mod in modifiers:
			mod.on_card_drawn(self, player_id, [card])
			
		if settings.instant_market_refill:
			table_cards.insert(table_index, draw_from_deck())
			
		if plus_two_taken_this_penalty >= stacked_penalty_count:
			pending_penalty_type = 0
			stacked_penalty_count = 0
			plus_two_taken_this_penalty = 0
			if not settings.instant_market_refill:
				refill_table_cards()
			advance_turn()
			notify_state_changed()
			return {"success": true, "penalty_cleared": true}
		else:
			notify_state_changed()
			return {"success": true, "penalty_cleared": false}

	if pending_penalty_type == 14:
		var drawn = []
		while not table_cards.is_empty():
			var c = table_cards.pop_back()
			p["hand"].append(c)
			drawn.append(c)
		var extra_needed = max(0, stacked_penalty_count - 3)
		for _i in range(extra_needed):
			var c = draw_from_deck()
			p["hand"].append(c)
			drawn.append(c)
			
		for mod in modifiers:
			mod.on_card_drawn(self, player_id, drawn)
			
		pending_penalty_type = 0
		stacked_penalty_count = 0
		refill_table_cards()
		advance_turn()
		notify_state_changed()
		return {"success": true, "penalty_cleared": true}

	if taken_from_table_this_turn != null:
		return {"success": false, "reason": "Already took card from table"}

	var taken_card: Card = table_cards[table_index]
	p["hand"].append(taken_card)
	taken_from_table_this_turn = taken_card
	table_cards[table_index] = draw_from_deck()
	
	for mod in modifiers:
		mod.on_card_drawn(self, player_id, [taken_card])
		
	notify_state_changed()
	return {"success": true, "card_taken": taken_card.id}

func pass_turn(player_id: int) -> Dictionary:
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	if get_current_player()["id"] != player_id:
		return {"success": false, "reason": "Not your turn"}
	if taken_from_table_this_turn == null and pending_penalty_type == 0:

func request_trade(from_id: int, to_id: int, card_id: String) -> Dictionary:
	if not settings.enable_blind_trade:
		return {"success": false, "reason": "Trade rule disabled"}
	if is_game_over:
		return {"success": false, "reason": "Game over"}
	if get_current_player()["id"] != from_id:
		return {"success": false, "reason": "Not your turn"}
	if taken_from_table_this_turn != null or pending_penalty_type != 0:
		return {"success": false, "reason": "Cannot trade after drawing or under penalty"}
	if not pending_trade.is_empty():
		return {"success": false, "reason": "Trade already pending"}
	
	var rejected_list = rejected_trades_this_turn.get(from_id, [])
	if to_id in rejected_list:
		return {"success": false, "reason": "Target declined trade earlier this turn"}

	var sender = find_player(from_id)
	var target = find_player(to_id)
	if sender.is_empty() or target.is_empty():
		return {"success": false, "reason": "Player not found"}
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

	pending_trade = {
		"from_id": from_id,
		"to_id": to_id,
		"card_from_id": card_id,
		"status": "PENDING"
	}
	
	for mod in modifiers:
		mod.on_trade_requested(self, from_id, to_id, card_from)
		
	trade_requested.emit(from_id, to_id, card_from)
	notify_state_changed()
	return {"success": true}

func respond_trade(to_id: int, accept: bool, card_id: String = "") -> Dictionary:
	if pending_trade.is_empty():
		return {"success": false, "reason": "No pending trade"}
	if pending_trade["to_id"] != to_id:
		return {"success": false, "reason": "Not trade target"}
	
	var from_id = pending_trade["from_id"]
	var card_from_id = pending_trade["card_from_id"]
	
	if not accept:
		if not rejected_trades_this_turn.has(from_id):
			rejected_trades_this_turn[from_id] = []
		rejected_trades_this_turn[from_id].append(to_id)
		
		pending_trade.clear()
		trade_resolved.emit(from_id, to_id, false)
		notify_state_changed()
		return {"success": true, "accepted": false}
	
	var sender = find_player(from_id)
	var target = find_player(to_id)
	var card_from = get_card_by_id(from_id, card_from_id)
	var card_to = get_card_by_id(to_id, card_id)
	
	if card_from == null or card_to == null:
		pending_trade.clear()
		return {"success": false, "reason": "Cards not found"}
	if card_from.is_trade_locked or card_to.is_trade_locked:
		pending_trade.clear()
		return {"success": false, "reason": "One of the cards is trade locked"}

	sender["hand"].erase(card_from)
	target["hand"].erase(card_to)
	
	card_from.is_trade_locked = true
	card_to.is_trade_locked = true
	
	sender["hand"].append(card_to)
	target["hand"].append(card_from)
	
	for mod in modifiers:
		mod.on_trade_completed(self, from_id, to_id, card_from, card_to)
		
	pending_trade.clear()
	trade_resolved.emit(from_id, to_id, true)
	notify_state_changed()
	return {"success": true, "accepted": true}

		return {"success": false, "reason": "Must draw a card before passing"}

func call_uno(player_id: int) -> Dictionary:
	var p = find_player(player_id)
	if p.is_empty() or p["finished_rank"] > 0:
		return {"success": false, "reason": "Invalid player"}
	uno_called[player_id] = true
	notify_state_changed()
	return {"success": true}

func handle_player_finish(player_dict: Dictionary) -> void:
	var rank = finished_players.size() + 1
	player_dict["finished_rank"] = rank
	finished_players.append(player_dict["id"])
	
	for mod in modifiers:
		mod.on_player_finish(self, player_dict["id"], rank)
		
	var active = get_active_players()
	if active.size() <= 1:
		if active.size() == 1:
			var last_player = active[0]
			last_player["finished_rank"] = finished_players.size() + 1
			finished_players.append(last_player["id"])
		is_game_over = true
		emit_game_over()

func emit_game_over() -> void:
	var results = []
	for pid in finished_players:
		var p = find_player(pid)
		results.append({
			"id": p["id"],
			"name": p["name"],
			"rank": p["finished_rank"]
		})
	game_over.emit(results)

func advance_turn(steps: int = 1) -> void:
	if is_game_over:
		return
	var active = get_active_players()
	if active.is_empty():
		return
	
	var current_p = get_current_player()
	if not current_p.is_empty():
		for mod in modifiers:
			mod.on_turn_end(self, current_p["id"])
		rejected_trades_this_turn.erase(current_p["id"])
	
	uno_called.erase(get_current_player().get("id", 0))
	taken_from_table_this_turn = null
	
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

func refill_table_cards() -> void:
	while table_cards.size() < 3:
		table_cards.append(draw_from_deck())

func get_card_by_id(player_id: int, card_id: String) -> Card:
	var p = find_player(player_id)
	if p.is_empty():
		return null
	for c in p["hand"]:
		if c.id == card_id:

func get_state_dict() -> Dictionary:
	var players_data = []
	for p in players:
		var hand_data = []
		for c in p["hand"]:
			hand_data.append(c.to_dict())
		players_data.append({
			"id": p["id"],
			"name": p["name"],
			"is_bot": p["is_bot"],
			"finished_rank": p["finished_rank"],
			"hand": hand_data
		})

	var table_data = []
	for c in table_cards:
		table_data.append(c.to_dict())

	return {
		"settings": settings.to_dict(),
		"players": players_data,
		"current_card": current_card.to_dict() if current_card != null else null,
		"table_cards": table_data,
		"turn_index": turn_index,
		"direction": direction,
		"pending_penalty_type": pending_penalty_type,
		"stacked_penalty_count": stacked_penalty_count,
		"plus_two_taken_this_penalty": plus_two_taken_this_penalty,
		"taken_from_table_this_turn": taken_from_table_this_turn.to_dict() if taken_from_table_this_turn != null else null,
		"pending_trade": pending_trade,
		"rejected_trades_this_turn": rejected_trades_this_turn,
		"finished_players": finished_players,
		"is_game_over": is_game_over
	}

func apply_state_dict(dict: Dictionary) -> void:
	settings = RoomSettings.from_dict(dict.get("settings", {}))
	turn_index = int(dict.get("turn_index", 0))
	direction = int(dict.get("direction", 1))
	pending_penalty_type = int(dict.get("pending_penalty_type", 0))
	stacked_penalty_count = int(dict.get("stacked_penalty_count", 0))
	plus_two_taken_this_penalty = int(dict.get("plus_two_taken_this_penalty", 0))
	finished_players = dict.get("finished_players", []).duplicate()
	is_game_over = bool(dict.get("is_game_over", false))
	pending_trade = dict.get("pending_trade", {}).duplicate()
	rejected_trades_this_turn = dict.get("rejected_trades_this_turn", {}).duplicate()
	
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

			return c
	return null

func notify_state_changed() -> void:
	state_changed.emit()

	
	taken_from_table_this_turn = null
	advance_turn()
	notify_state_changed()
	return {"success": true}

		advance_turn(2)
		skip_turn_advance = true

	if not skip_turn_advance:
		advance_turn(1)
		
	notify_state_changed()
	return {"success": true}
