class_name OpeningDraftRules
extends RefCounted

static func init_opening_draft(engine: GameEngine) -> void:
	engine.opening_draft_active = false
	engine.opening_draft_queue.clear()
	if engine.settings == null:
		return
	if not engine.settings.enable_open_market or not engine.settings.enable_opening_swap:
		return
	var total: int = engine.players.size()
	if total < 2 or engine.table_cards.is_empty():
		return

	if engine.team_2v2_active:
		var starter_team: int = engine.team_turn_team
		var other_team: int = 3 - starter_team
		var other_roster: Array = engine.team_rosters.get(other_team, []).duplicate()
		var starter_roster: Array = engine.team_rosters.get(starter_team, []).duplicate()
		# Reverse order inside starter team so captain ends up picking last overall
		var s_cap: int = clampi(int(engine.team_captain_idx.get(starter_team, 0)), 0, maxi(0, starter_roster.size() - 1))
		var starter_ordered: Array = []
		if starter_roster.size() == 2:
			starter_ordered = [int(starter_roster[1 - s_cap]), int(starter_roster[s_cap])]
		elif starter_roster.size() == 1:
			starter_ordered = [int(starter_roster[0])]
		var o_cap: int = clampi(int(engine.team_captain_idx.get(other_team, 0)), 0, maxi(0, other_roster.size() - 1))
		var other_ordered: Array = []
		if other_roster.size() == 2:
			other_ordered = [int(other_roster[1 - o_cap]), int(other_roster[o_cap])]
		elif other_roster.size() == 1:
			other_ordered = [int(other_roster[0])]
		var max_len: int = maxi(other_ordered.size(), starter_ordered.size())
		for i in range(max_len):
			if i < other_ordered.size():
				engine.opening_draft_queue.append(int(other_ordered[i]))
			if i < starter_ordered.size():
				engine.opening_draft_queue.append(int(starter_ordered[i]))
	else:
		# Reverse turn order so late movers pick first, and the starter chooses last.
		for step in range(total - 1, -1, -1):
			var idx: int = (engine.turn_index + step * engine.direction) % total
			if idx < 0:
				idx += total
			engine.opening_draft_queue.append(int(engine.players[idx].get("id", 0)))

	engine.opening_draft_active = not engine.opening_draft_queue.is_empty()
	if engine.opening_draft_active:
		var first_draft_p: Dictionary = engine.find_player(get_active_draft_player_id(engine))
		var first_name: String = str(first_draft_p.get("name", "Player")) if not first_draft_p.is_empty() else "Player"
		engine.log_event("Opening Market Swap: %s picks first (reverse order)!" % first_name)

static func get_active_draft_player_id(engine: GameEngine) -> int:
	if engine == null or not engine.opening_draft_active or engine.opening_draft_queue.is_empty():
		return 0
	return int(engine.opening_draft_queue[0])

static func is_player_draft_turn(engine: GameEngine, player_id: int) -> bool:
	return engine != null and engine.opening_draft_active and get_active_draft_player_id(engine) == player_id

static func _advance_draft_queue(engine: GameEngine) -> void:
	if not engine.opening_draft_queue.is_empty():
		engine.opening_draft_queue.pop_front()
	while not engine.opening_draft_queue.is_empty():
		var next_id: int = int(engine.opening_draft_queue[0])
		var next_p: Dictionary = engine.find_player(next_id)
		if not next_p.is_empty() and int(next_p.get("finished_rank", 0)) == 0:
			break
		engine.opening_draft_queue.pop_front()
	if engine.opening_draft_queue.is_empty():
		engine.opening_draft_active = false
		var starter: Dictionary = engine.get_current_player()
		var s_name: String = str(starter.get("name", "Player")) if not starter.is_empty() else "Player"
		engine.log_event("Opening swap complete! %s starts the match." % s_name)

static func perform_swap(engine: GameEngine, player_id: int, hand_card_id: String, table_index: int) -> Dictionary:
	if engine.is_game_over:
		return { "success": false, "reason": "Game is over" }
	if not is_player_draft_turn(engine, player_id):
		return { "success": false, "reason": "Not your opening swap turn" }
	if table_index < 0 or table_index >= engine.table_cards.size():
		return { "success": false, "reason": "Invalid market slot" }
	var p: Dictionary = engine.find_player(player_id)
	if p.is_empty():
		return { "success": false, "reason": "Player not found" }

	var hand: Array = p["hand"]
	var hand_idx: int = -1
	for i in range(hand.size()):
		if hand[i].id == hand_card_id:
			hand_idx = i
			break
	if hand_idx == -1:
		return { "success": false, "reason": "Card not found in hand" }

	var hand_card: Card = hand[hand_idx]
	if hand_card.is_trade_locked:
		return { "success": false, "reason": "Locked card cannot be swapped" }

	var market_card: Card = engine.table_cards[table_index]
	if market_card.is_purple_craft() and GameEngine.count_purple_in_hand(p) >= 3 and not hand_card.is_purple_craft():
		return { "success": false, "reason": "Max 3 purple craft cards in hand" }

	# Direct swap with NO market refill from deck.
	hand[hand_idx] = market_card
	engine.table_cards[table_index] = hand_card
	engine.log_event("%s swapped a card with market!" % str(p.get("name", "Player")))
	_advance_draft_queue(engine)
	engine.notify_state_changed()
	return { "success": true }

static func pass_draft(engine: GameEngine, player_id: int) -> Dictionary:
	if engine.is_game_over:
		return { "success": false, "reason": "Game is over" }
	if not is_player_draft_turn(engine, player_id):
		return { "success": false, "reason": "Not your opening swap turn" }
	var p: Dictionary = engine.find_player(player_id)
	var pname: String = str(p.get("name", "Player")) if not p.is_empty() else "Player"
	engine.log_event("%s kept starting hand." % pname)
	_advance_draft_queue(engine)
	engine.notify_state_changed()
	return { "success": true }

static func remove_player_from_draft(engine: GameEngine, player_id: int) -> void:
	if not engine.opening_draft_active:
		return
	var was_front: bool = (get_active_draft_player_id(engine) == player_id)
	for i in range(engine.opening_draft_queue.size() - 1, -1, -1):
		if int(engine.opening_draft_queue[i]) == player_id:
			engine.opening_draft_queue.remove_at(i)
	if engine.opening_draft_queue.is_empty():
		engine.opening_draft_active = false
	elif was_front:
		var next_p: Dictionary = engine.find_player(get_active_draft_player_id(engine))
		if next_p.is_empty() or int(next_p.get("finished_rank", 0)) > 0:
			_advance_draft_queue(engine)
