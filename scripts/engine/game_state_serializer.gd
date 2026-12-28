class_name GameStateSerializer
extends RefCounted

static func _cards_to_dicts(cards: Array) -> Array:
	var out: Array = []
	for c in cards:
		out.append(c.to_dict())
	return out

static func _dicts_to_cards(raw_cards: Array) -> Array:
	var out: Array = []
	for c_dict in raw_cards:
		out.append(Card.from_dict(c_dict))
	return out

static func _serialize_int_map(raw_map: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw_map:
		out[str(k)] = int(raw_map[k])
	return out

static func _serialize_bool_map(raw_map: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw_map:
		out[str(k)] = bool(raw_map[k])
	return out

static func _serialize_array_map(raw_map: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw_map:
		out[str(k)] = raw_map[k]
	return out

static func _deserialize_int_map(raw_val: Variant, target: Dictionary) -> void:
	target.clear()
	if typeof(raw_val) == TYPE_DICTIONARY:
		for k in raw_val:
			target[int(k)] = int(raw_val[k])

static func _deserialize_bool_map(raw_val: Variant, target: Dictionary) -> void:
	target.clear()
	if typeof(raw_val) == TYPE_DICTIONARY:
		for k in raw_val:
			target[int(k)] = bool(raw_val[k])

static func _deserialize_int_array_map(raw_val: Variant, target: Dictionary) -> void:
	target.clear()
	if typeof(raw_val) == TYPE_DICTIONARY:
		for k in raw_val:
			var arr: Array = []
			for tid in raw_val[k]:
				arr.append(int(tid))
			target[int(k)] = arr

static func _serialize_team_piles(piles: Array) -> Array:
	var out: Array = []
	for pile in piles:
		var cc: Card = pile.get("current_card", null)
		var hist_out: Array = []
		var raw_hist: Array = pile.get("card_history", [])
		var h_start: int = maxi(0, raw_hist.size() - GameEngine.MAX_CARD_HISTORY)
		for i in range(h_start, raw_hist.size()):
			hist_out.append(raw_hist[i].to_dict())
		out.append({
			"current_card": cc.to_dict() if cc != null else null,
			"last_player_id": int(pile.get("last_player_id", 0)),
			"last_player_name": str(pile.get("last_player_name", "")),
			"penalty_target_id": int(pile.get("penalty_target_id", 0)),
			"pending_penalty_type": int(pile.get("pending_penalty_type", 0)),
			"stacked_penalty_count": int(pile.get("stacked_penalty_count", 0)),
			"plus_two_taken": int(pile.get("plus_two_taken", 0)),
			"blocked": bool(pile.get("blocked", false)),
			"blocked_for_team": int(pile.get("blocked_for_team", 0)),
			"card_history": hist_out
		})
	return out

static func _deserialize_team_piles(raw_piles: Variant) -> Array:
	var out: Array = []
	if typeof(raw_piles) != TYPE_ARRAY:
		return out
	for rp in raw_piles:
		if typeof(rp) != TYPE_DICTIONARY:
			continue
		var cc_raw = rp.get("current_card", null)
		out.append({
			"current_card": Card.from_dict(cc_raw) if cc_raw != null else null,
			"last_player_id": int(rp.get("last_player_id", 0)),
			"last_player_name": str(rp.get("last_player_name", "")),
			"penalty_target_id": int(rp.get("penalty_target_id", 0)),
			"pending_penalty_type": int(rp.get("pending_penalty_type", 0)),
			"stacked_penalty_count": int(rp.get("stacked_penalty_count", 0)),
			"plus_two_taken": int(rp.get("plus_two_taken", 0)),
			"blocked": bool(rp.get("blocked", false)),
			"blocked_for_team": int(rp.get("blocked_for_team", 0)),
			"card_history": _dicts_to_cards(rp.get("card_history", []))
		})
	return out

static func _build_state_dict(engine: GameEngine, target_player_id: int, full_host_state: bool, reveal_all_hands: bool = false) -> Dictionary:
	var is_team_game: bool = engine.team_2v2_active or engine.team_2v2_collapsed_to_1v1
	var target_team: int = engine.get_player_team(target_player_id) if (is_team_game and target_player_id > 0) else 0
	var players_data: Array = []
	for p in engine.players:
		var pid: int = int(p["id"])
		var p_team: int = int(p.get("team", 0))
		var hand_data: Array = []
		var is_teammate: bool = (is_team_game and target_team != 0 and p_team == target_team)
		if full_host_state or reveal_all_hands or pid == target_player_id or is_teammate:
			hand_data = _cards_to_dicts(p["hand"])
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
			"team": p_team,
			"hand": hand_data
		})

	var history_data: Array = []
	var start_idx: int = maxi(0, engine.card_history.size() - GameEngine.MAX_CARD_HISTORY)
	for i in range(start_idx, engine.card_history.size()):
		history_data.append(engine.card_history[i].to_dict())

	var craft_stacks_out: Dictionary = {}
	for k in engine.player_craft_stacks:
		craft_stacks_out[str(k)] = _cards_to_dicts(engine.player_craft_stacks[k])

	var taken_out: Variant = null
	if engine.taken_from_table_this_turn != null:
		if full_host_state or reveal_all_hands:
			taken_out = engine.taken_from_table_this_turn.to_dict()
		else:
			var cur: Dictionary = engine.get_current_player()
			var is_target_turn: bool = (not cur.is_empty() and int(cur.get("id", 0)) == target_player_id)
			if is_target_turn:
				taken_out = engine.taken_from_table_this_turn.to_dict()
			else:
				taken_out = { "id": "hidden", "clr": 0, "weight": 0, "is_trade_locked": false }

	var trade_out: Dictionary = {}
	if full_host_state:
		trade_out = engine.pending_trade
	elif not engine.pending_trade.is_empty():
		var kind_val: String = str(engine.pending_trade.get("card_from_kind", ""))
		var is_purple_val: bool = bool(engine.pending_trade.get("card_from_is_purple", false))
		if kind_val == "" or not engine.pending_trade.has("card_from_is_purple"):
			var offered_card := engine.get_card_by_id(
				int(engine.pending_trade.get("from_id", 0)),
				str(engine.pending_trade.get("card_from_id", ""))
			)
			if offered_card != null:
				kind_val = "number" if (offered_card.weight >= 0 and offered_card.weight <= 9) else "special"
				is_purple_val = offered_card.is_purple_craft()
			elif kind_val == "":
				kind_val = "number"
		trade_out = {
			"from_id": int(engine.pending_trade.get("from_id", 0)),
			"to_id": int(engine.pending_trade.get("to_id", 0)),
			"card_from_id": str(engine.pending_trade.get("card_from_id", "")) if int(engine.pending_trade.get("from_id", 0)) == target_player_id else "hidden",
			"card_from_kind": kind_val,
			"card_from_is_purple": is_purple_val,
			"status": str(engine.pending_trade.get("status", "PENDING"))
		}

	var last_trade_out: Dictionary = {}
	if not engine.last_completed_trade.is_empty():
		if full_host_state or int(engine.last_completed_trade.get("from_id", 0)) == target_player_id:
			last_trade_out = engine.last_completed_trade.duplicate(true)

	var craft_choice_out: Dictionary = {}
	if not engine.pending_craft_choice.is_empty():
		if full_host_state:
			craft_choice_out = engine.pending_craft_choice.duplicate(true)
		else:
			craft_choice_out = {
				"player_id": int(engine.pending_craft_choice.get("player_id", 0)),
				"sum": int(engine.pending_craft_choice.get("sum", 0)),
				"options": engine.pending_craft_choice.get("options", []).duplicate()
			}

	var out: Dictionary = {
		"settings": engine.settings.to_dict(),
		"players": players_data,
		"current_card": engine.current_card.to_dict() if engine.current_card != null else null,
		"table_cards": _cards_to_dicts(engine.table_cards),
		"recent_played_cards": history_data,
		"card_history": history_data,
		"turn_index": engine.turn_index,
		"direction": engine.direction,
		"pending_penalty_type": engine.pending_penalty_type,
		"stacked_penalty_count": engine.stacked_penalty_count,
		"plus_two_taken_this_penalty": engine.plus_two_taken_this_penalty,
		"taken_from_table_this_turn": taken_out,
		"_turn_took_from_market": engine._turn_took_from_market,
		"pending_trade": trade_out,
		"last_completed_trade": last_trade_out,
		"trade_tokens": _serialize_int_map(engine.trade_tokens),
		"trade_token_cooldowns": _serialize_int_map(engine.trade_token_cooldowns),
		"rejected_trades_this_turn": _serialize_array_map(engine.rejected_trades_this_turn),
		"completed_trades_this_turn": _serialize_array_map(engine.completed_trades_this_turn),
		"player_craft_stacks": craft_stacks_out,
		"market_draw_counter": engine.market_draw_counter,
		"pending_craft_choice": craft_choice_out,
		"scores": _serialize_int_map(engine.scores),
		"combo_steps": _serialize_int_map(engine.combo_steps),
		"domination_streaks": _serialize_int_map(engine.domination_streaks),
		"abandoned_players": _serialize_bool_map(engine.abandoned_players),
		"score_event_seq": engine.score_event_seq,
		"recent_score_events": engine.recent_score_events.duplicate(true),
		"opening_draft_active": engine.opening_draft_active,
		"opening_draft_queue": engine.opening_draft_queue.duplicate(),
		"team_2v2_active": engine.team_2v2_active,
		"team_2v2_collapsed_to_1v1": engine.team_2v2_collapsed_to_1v1,
		"team_piles": _serialize_team_piles(engine.team_piles),
		"team_turn_team": engine.team_turn_team,
		"team_turn_queue": engine.team_turn_queue.duplicate(),
		"team_turn_used_piles": engine.team_turn_used_piles.duplicate(),
		"team_captain_idx": _serialize_int_map(engine.team_captain_idx),
		"team_rosters": _serialize_array_map(engine.team_rosters),
		"team_selected_pile": _serialize_int_map(engine.team_selected_pile),
		"team_swap_used_this_turn": engine.team_swap_used_this_turn,
		"ghost_players": _serialize_bool_map(engine.ghost_players),
		"team_active_pile_idx": engine.team_active_pile_idx,
		"finished_players": engine.finished_players,
		"is_game_over": engine.is_game_over,
		"uno_called": _serialize_bool_map(engine.uno_called),
		"last_event_text": engine.last_event_text,
		"event_log": engine.event_log.duplicate() if full_host_state else engine.event_log.slice(maxi(0, engine.event_log.size() - 10))
	}

	if full_host_state:
		out["deck"] = _cards_to_dicts(engine.deck)
		out["played_cards"] = _cards_to_dicts(engine.played_cards)
		out["craft_deck"] = _cards_to_dicts(engine.craft_deck)
		out["craft_discard"] = _cards_to_dicts(engine.craft_discard)

	return out

static func get_state_dict(engine: GameEngine) -> Dictionary:
	return _build_state_dict(engine, -1, true)

static func get_masked_state_for_player(engine: GameEngine, target_player_id: int, reveal_all_hands: bool = false) -> Dictionary:
	return _build_state_dict(engine, target_player_id, false, reveal_all_hands)

static func apply_state_dict(engine: GameEngine, dict: Dictionary) -> void:
	var was_game_over: bool = engine.is_game_over
	var prev_trade: Dictionary = engine.pending_trade.duplicate()

	engine.settings = RoomSettings.from_dict(dict.get("settings", {}))
	engine.turn_index = int(dict.get("turn_index", 0))
	engine.direction = int(dict.get("direction", 1))
	engine.pending_penalty_type = int(dict.get("pending_penalty_type", 0))
	engine.stacked_penalty_count = int(dict.get("stacked_penalty_count", 0))
	engine.plus_two_taken_this_penalty = int(dict.get("plus_two_taken_this_penalty", 0))
	engine.market_draw_counter = int(dict.get("market_draw_counter", 0))
	engine._turn_took_from_market = bool(dict.get("_turn_took_from_market", false))
	engine.score_event_seq = int(dict.get("score_event_seq", 0))

	engine.recent_score_events.clear()
	for ev in dict.get("recent_score_events", []):
		if typeof(ev) == TYPE_DICTIONARY:
			engine.recent_score_events.append((ev as Dictionary).duplicate(true))

	engine.opening_draft_active = bool(dict.get("opening_draft_active", false))
	engine.opening_draft_queue.clear()
	for qpid in dict.get("opening_draft_queue", []):
		engine.opening_draft_queue.append(int(qpid))

	engine.team_2v2_active = bool(dict.get("team_2v2_active", false))
	engine.team_2v2_collapsed_to_1v1 = bool(dict.get("team_2v2_collapsed_to_1v1", false))
	engine.team_piles = _deserialize_team_piles(dict.get("team_piles", []))
	engine.team_turn_team = int(dict.get("team_turn_team", 1))
	engine.team_turn_queue.clear()
	for tqpid in dict.get("team_turn_queue", []):
		engine.team_turn_queue.append(int(tqpid))
	engine.team_turn_used_piles.clear()
	for tup in dict.get("team_turn_used_piles", []):
		engine.team_turn_used_piles.append(int(tup))
	_deserialize_int_map(dict.get("team_captain_idx", { "1": 0, "2": 0 }), engine.team_captain_idx)
	_deserialize_int_array_map(dict.get("team_rosters", { "1": [], "2": [] }), engine.team_rosters)
	_deserialize_int_map(dict.get("team_selected_pile", {}), engine.team_selected_pile)
	engine.team_swap_used_this_turn = bool(dict.get("team_swap_used_this_turn", false))
	_deserialize_bool_map(dict.get("ghost_players", {}), engine.ghost_players)
	engine.team_active_pile_idx = int(dict.get("team_active_pile_idx", 0))

	_deserialize_int_map(dict.get("scores", {}), engine.scores)
	_deserialize_int_map(dict.get("combo_steps", {}), engine.combo_steps)
	_deserialize_int_map(dict.get("domination_streaks", {}), engine.domination_streaks)
	_deserialize_bool_map(dict.get("abandoned_players", {}), engine.abandoned_players)
	_deserialize_int_map(dict.get("trade_tokens", {}), engine.trade_tokens)
	_deserialize_int_map(dict.get("trade_token_cooldowns", {}), engine.trade_token_cooldowns)
	_deserialize_int_array_map(dict.get("rejected_trades_this_turn", {}), engine.rejected_trades_this_turn)
	_deserialize_int_array_map(dict.get("completed_trades_this_turn", {}), engine.completed_trades_this_turn)
	_deserialize_bool_map(dict.get("uno_called", {}), engine.uno_called)

	engine.finished_players.clear()
	for pid in dict.get("finished_players", []):
		engine.finished_players.append(int(pid))

	engine.is_game_over = bool(dict.get("is_game_over", false))
	engine.last_event_text = str(dict.get("last_event_text", ""))

	engine.event_log.clear()
	for ev in dict.get("event_log", []):
		engine.event_log.append(str(ev))
	if engine.event_log.is_empty() and engine.last_event_text != "":
		engine.event_log.append(engine.last_event_text)

	var raw_last_trade = dict.get("last_completed_trade", {})
	if typeof(raw_last_trade) == TYPE_DICTIONARY and not raw_last_trade.is_empty():
		var cf_raw = raw_last_trade.get("card_from", {})
		var ct_raw = raw_last_trade.get("card_to", {})
		var cf_dict: Dictionary = (cf_raw as Dictionary).duplicate(true) if typeof(cf_raw) == TYPE_DICTIONARY else {}
		var ct_dict: Dictionary = (ct_raw as Dictionary).duplicate(true) if typeof(ct_raw) == TYPE_DICTIONARY else {}
		engine.last_completed_trade = {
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
		engine.last_completed_trade.clear()

	var raw_trade = dict.get("pending_trade", {})
	if typeof(raw_trade) == TYPE_DICTIONARY and not raw_trade.is_empty():
		engine.pending_trade = {
			"from_id": int(raw_trade.get("from_id", 0)),
			"to_id": int(raw_trade.get("to_id", 0)),
			"card_from_id": str(raw_trade.get("card_from_id", "")),
			"card_from_kind": str(raw_trade.get("card_from_kind", "number")),
			"card_from_is_purple": bool(raw_trade.get("card_from_is_purple", false)),
			"status": str(raw_trade.get("status", "PENDING"))
		}
	else:
		engine.pending_trade.clear()

	var raw_cc = dict.get("pending_craft_choice", {})
	if typeof(raw_cc) == TYPE_DICTIONARY and not raw_cc.is_empty():
		var opts_arr: Array = []
		for o in raw_cc.get("options", []):
			opts_arr.append(int(o))
		engine.pending_craft_choice = {
			"player_id": int(raw_cc.get("player_id", 0)),
			"sum": int(raw_cc.get("sum", 0)),
			"options": opts_arr
		}
	else:
		engine.pending_craft_choice.clear()

	engine.player_craft_stacks.clear()
	var raw_cs = dict.get("player_craft_stacks", {})
	if typeof(raw_cs) == TYPE_DICTIONARY:
		for k in raw_cs:
			engine.player_craft_stacks[int(k)] = _dicts_to_cards(raw_cs[k])

	engine.current_card = Card.from_dict(dict["current_card"]) if dict.get("current_card") != null else null
	engine.taken_from_table_this_turn = Card.from_dict(dict["taken_from_table_this_turn"]) if dict.get("taken_from_table_this_turn") != null else null

	engine.table_cards = _dicts_to_cards(dict.get("table_cards", []))
	engine.played_cards = _dicts_to_cards(dict.get("played_cards", dict.get("recent_played_cards", [])))
	engine.card_history = _dicts_to_cards(dict.get("card_history", dict.get("recent_played_cards", [])))

	if dict.has("deck"):
		engine.deck = _dicts_to_cards(dict.get("deck", []))
	if dict.has("craft_deck"):
		engine.craft_deck = _dicts_to_cards(dict.get("craft_deck", []))
	if dict.has("craft_discard"):
		engine.craft_discard = _dicts_to_cards(dict.get("craft_discard", []))

	engine.players.clear()
	for p_dict in dict.get("players", []):
		engine.players.append({
			"id": int(p_dict.get("id", 0)),
			"name": str(p_dict.get("name", "")),
			"is_bot": bool(p_dict.get("is_bot", false)),
			"finished_rank": int(p_dict.get("finished_rank", 0)),
			"team": int(p_dict.get("team", 0)),
			"hand": _dicts_to_cards(p_dict.get("hand", []))
		})

	engine.notify_state_changed()

	if prev_trade.is_empty() and not engine.pending_trade.is_empty():
		engine.trade_requested.emit(int(engine.pending_trade["from_id"]), int(engine.pending_trade["to_id"]))
	if not was_game_over and engine.is_game_over:
		engine.emit_game_over()
