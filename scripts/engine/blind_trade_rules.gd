class_name BlindTradeRules
extends RefCounted

static func can_offer_trade_to(engine: GameEngine, from_id: int, to_id: int) -> bool:
	if to_id == from_id:
		return false
	if engine.team_2v2_active:
		if engine.is_ghost_player(from_id) or engine.is_ghost_player(to_id):
			return false
		var from_team: int = engine.get_player_team(from_id)
		var to_team: int = engine.get_player_team(to_id)
		if from_team != 0 and from_team == to_team:
			return false
	var target: Dictionary = engine.find_player(to_id)
	if target.is_empty() or int(target.get("finished_rank", 0)) > 0:
		return false
	var rejected: Array = engine.rejected_trades_this_turn.get(from_id, [])
	if to_id in rejected:
		return false
	var completed: Array = engine.completed_trades_this_turn.get(from_id, [])
	if to_id in completed:
		return false
	for c in target["hand"]:
		if not c.is_trade_locked:
			return true
	return false

static func can_offer_any_trade(engine: GameEngine, player_id: int) -> bool:
	if not engine.settings.enable_blind_trade or engine.is_game_over or not engine.pending_craft_choice.is_empty():
		return false
	if engine.team_2v2_active and engine.is_ghost_player(player_id):
		return false
	var me: Dictionary = engine.find_player(player_id)
	if me.is_empty() or int(me.get("finished_rank", 0)) > 0:
		return false
	var me_has_unlocked: bool = false
	for c in me["hand"]:
		if not c.is_trade_locked:
			me_has_unlocked = true
			break
	if not me_has_unlocked:
		return false
	for p in engine.players:
		var pid: int = int(p["id"])
		if can_offer_trade_to(engine, player_id, pid):
			return true
	return false

static func _record_rejected_trade(engine: GameEngine, from_id: int, to_id: int) -> void:
	if not engine.rejected_trades_this_turn.has(from_id):
		engine.rejected_trades_this_turn[from_id] = []
	if not engine.rejected_trades_this_turn[from_id].has(to_id):
		engine.rejected_trades_this_turn[from_id].append(to_id)

static func request_trade(engine: GameEngine, from_id: int, to_id: int, card_id: String) -> Dictionary:
	if not engine.settings.enable_blind_trade:
		return {"success": false, "reason": "Trade rule disabled"}
	if engine.is_game_over:
		return {"success": false, "reason": "Game over"}
	var cur: Dictionary = engine.get_current_player()
	if cur.is_empty() or cur["id"] != from_id:
		return {"success": false, "reason": "Not your turn"}
	if engine.taken_from_table_this_turn != null or engine.pending_penalty_type != 0 or not engine.pending_craft_choice.is_empty():
		return {"success": false, "reason": "Cannot trade right now"}
	if not engine.pending_trade.is_empty():
		return {"success": false, "reason": "Trade already pending"}

	var rejected_list: Array = engine.rejected_trades_this_turn.get(from_id, [])
	if to_id in rejected_list:
		return {"success": false, "reason": "Target declined trade earlier this turn"}
	var completed_list: Array = engine.completed_trades_this_turn.get(from_id, [])
	if to_id in completed_list:
		return {"success": false, "reason": "Already traded with this player this turn"}

	var sender: Dictionary = engine.find_player(from_id)
	var target: Dictionary = engine.find_player(to_id)
	if sender.is_empty() or target.is_empty():
		return {"success": false, "reason": "Player not found"}
	if from_id == to_id:
		return {"success": false, "reason": "Cannot trade with yourself"}
	if engine.team_2v2_active:
		if engine.is_ghost_player(from_id) or engine.is_ghost_player(to_id):
			return {"success": false, "reason": "Ghosts cannot participate in blind trades"}
		var from_team: int = engine.get_player_team(from_id)
		var to_team: int = engine.get_player_team(to_id)
		if from_team != 0 and from_team == to_team:
			return {"success": false, "reason": "Use Swap with Teammate for your ally"}
	if target["finished_rank"] > 0:
		return {"success": false, "reason": "Target player already finished"}

	var card_from: Card = engine.get_card_by_id(from_id, card_id)
	if card_from == null:
		return {"success": false, "reason": "Card not found"}
	if card_from.is_trade_locked:
		return {"success": false, "reason": "Card is trade locked"}

	var target_has_unlocked: bool = false
	for c in target["hand"]:
		if not c.is_trade_locked:
			target_has_unlocked = true
			break
	if not target_has_unlocked:
		return {"success": false, "reason": "Target player has no tradeable cards"}

	engine.last_completed_trade.clear()
	if card_from.is_purple_craft() and DeckCraftRules.count_purple_in_hand(target) >= 3:
		_record_rejected_trade(engine, from_id, to_id)
		engine.log_event("%s declined trade (max 3 purple cards in hand)" % target["name"])
		engine.trade_resolved.emit(from_id, to_id, false)
		engine.notify_state_changed()
		return {"success": true, "accepted": false, "declined": true}

	engine.pending_trade = {
		"from_id": from_id,
		"to_id": to_id,
		"card_from_id": card_id,
		"card_from_kind": "number" if (card_from.weight >= 0 and card_from.weight <= 9) else "special",
		"card_from_is_purple": card_from.is_purple_craft(),
		"status": "PENDING"
	}

	engine.log_event("%s offered a blind trade to %s" % [sender["name"], target["name"]])
	engine.trade_requested.emit(from_id, to_id)
	engine.notify_state_changed()
	return {"success": true}

static func cancel_pending_trade_for_player(engine: GameEngine, player_id: int) -> bool:
	if engine.pending_trade.is_empty():
		return false
	var from_id: int = int(engine.pending_trade.get("from_id", 0))
	var to_id: int = int(engine.pending_trade.get("to_id", 0))
	if from_id != player_id and to_id != player_id:
		return false
	_record_rejected_trade(engine, from_id, to_id)
	engine.pending_trade.clear()
	engine.log_event("Trade cancelled (player unavailable)")
	engine.trade_resolved.emit(from_id, to_id, false)
	engine.notify_state_changed()
	return true

static func respond_trade(engine: GameEngine, to_id: int, accept: bool, card_id: String = "") -> Dictionary:
	if engine.pending_trade.is_empty():
		return {"success": false, "reason": "No pending trade"}
	if int(engine.pending_trade.get("to_id", 0)) != to_id:
		return {"success": false, "reason": "Not trade target"}

	var from_id: int = int(engine.pending_trade.get("from_id", 0))
	var card_from_id: String = str(engine.pending_trade.get("card_from_id", ""))
	var sender: Dictionary = engine.find_player(from_id)
	var target: Dictionary = engine.find_player(to_id)

	if not accept:
		_record_rejected_trade(engine, from_id, to_id)
		engine.pending_trade.clear()
		if not sender.is_empty() and not target.is_empty():
			engine.log_event("%s declined %s's trade" % [target["name"], sender["name"]])
		engine.trade_resolved.emit(from_id, to_id, false)
		engine.notify_state_changed()
		return {"success": true, "accepted": false}

	var card_from: Card = engine.get_card_by_id(from_id, card_from_id)
	var card_to: Card = engine.get_card_by_id(to_id, card_id)

	if card_from == null or card_to == null:
		engine.pending_trade.clear()
		engine.notify_state_changed()
		return {"success": false, "reason": "Cards not found"}
	if card_from.is_trade_locked or card_to.is_trade_locked:
		engine.pending_trade.clear()
		engine.notify_state_changed()
		return {"success": false, "reason": "One of the cards is trade locked"}

	var sender_new_purple: int = DeckCraftRules.count_purple_in_hand(sender) - (1 if card_from.is_purple_craft() else 0) + (1 if card_to.is_purple_craft() else 0)
	var target_new_purple: int = DeckCraftRules.count_purple_in_hand(target) - (1 if card_to.is_purple_craft() else 0) + (1 if card_from.is_purple_craft() else 0)
	if sender_new_purple > 3 or target_new_purple > 3:
		_record_rejected_trade(engine, from_id, to_id)
		engine.pending_trade.clear()
		engine.log_event("%s declined trade (max 3 purple cards in hand)" % target["name"])
		engine.trade_resolved.emit(from_id, to_id, false)
		engine.notify_state_changed()
		return {"success": true, "accepted": false, "declined": true}

	sender["hand"].erase(card_from)
	target["hand"].erase(card_to)

	card_from.is_trade_locked = true
	card_to.is_trade_locked = true

	sender["hand"].append(card_to)
	target["hand"].append(card_from)

	if not engine.completed_trades_this_turn.has(from_id):
		engine.completed_trades_this_turn[from_id] = []
	if not engine.completed_trades_this_turn[from_id].has(to_id):
		engine.completed_trades_this_turn[from_id].append(to_id)

	engine.last_completed_trade = {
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
	if engine.settings.enable_blind_trade and int(engine.trade_tokens.get(to_id, 0)) <= 0:
		engine.trade_tokens[to_id] = 1
		engine.trade_token_cooldowns[to_id] = 0
		engine._trade_token_spent_this_turn.erase(to_id)
		token_recharged = true

	engine.pending_trade.clear()
	engine.log_event("%s and %s swapped a card" % [sender["name"], target["name"]])
	if token_recharged:
		engine.log_event("%s's Return token restored!" % target["name"])
	engine.trade_resolved.emit(from_id, to_id, true)
	engine.notify_state_changed()
	return {"success": true, "accepted": true}

static func can_return_trade(engine: GameEngine, player_id: int) -> bool:
	if not engine.settings.enable_blind_trade or engine.is_game_over:
		return false
	if engine.last_completed_trade.is_empty():
		return false
	if bool(engine.last_completed_trade.get("returned", false)):
		return false
	if int(engine.last_completed_trade.get("from_id", 0)) != player_id:
		return false
	var cur: Dictionary = engine.get_current_player()
	if cur.is_empty() or int(cur.get("id", 0)) != player_id:
		return false
	if engine.taken_from_table_this_turn != null or engine.pending_penalty_type != 0 or not engine.pending_craft_choice.is_empty() or not engine.pending_trade.is_empty():
		return false
	if int(engine.trade_tokens.get(player_id, 0)) < 1:
		return false
	var to_id: int = int(engine.last_completed_trade.get("to_id", 0))
	var sender: Dictionary = engine.find_player(player_id)
	var target: Dictionary = engine.find_player(to_id)
	if sender.is_empty() or target.is_empty() or int(target.get("finished_rank", 0)) > 0:
		return false
	var cf_id: String = str(engine.last_completed_trade.get("card_from_id", ""))
	var ct_id: String = str(engine.last_completed_trade.get("card_to_id", ""))
	if engine.get_card_by_id(player_id, ct_id) == null:
		return false
	var target_hand: Array = target.get("hand", [])
	if target_hand.is_empty():
		return false
	if str(target_hand[0].id) == "hidden":
		return true
	return engine.get_card_by_id(to_id, cf_id) != null

static func return_trade(engine: GameEngine, player_id: int) -> Dictionary:
	if not can_return_trade(engine, player_id):
		return {"success": false, "reason": "Cannot return trade"}
	var to_id: int = int(engine.last_completed_trade.get("to_id", 0))
	var cf_id: String = str(engine.last_completed_trade.get("card_from_id", ""))
	var ct_id: String = str(engine.last_completed_trade.get("card_to_id", ""))
	var sender: Dictionary = engine.find_player(player_id)
	var target: Dictionary = engine.find_player(to_id)
	var card_to: Card = engine.get_card_by_id(player_id, ct_id)
	var card_from: Card = engine.get_card_by_id(to_id, cf_id)
	if card_to == null or card_from == null:
		engine.last_completed_trade.clear()
		engine.notify_state_changed()
		return {"success": false, "reason": "Trade cards no longer in hands"}

	sender["hand"].erase(card_to)
	target["hand"].erase(card_from)

	# Return Trade does NOT apply trade ban
	card_from.is_trade_locked = false
	card_to.is_trade_locked = false

	sender["hand"].append(card_from)
	target["hand"].append(card_to)

	engine.trade_tokens[player_id] = 0
	engine.trade_token_cooldowns[player_id] = 5
	engine._trade_token_spent_this_turn.erase(player_id)
	engine.last_completed_trade["returned"] = true

	engine.log_event("%s used Return Trade with %s!" % [sender["name"], target["name"]])
	engine.notify_state_changed()
	return {"success": true}

static func tick_return_token_cooldown(engine: GameEngine, current_p: Dictionary) -> void:
	if not engine.settings.enable_blind_trade or current_p.is_empty() or int(current_p.get("finished_rank", 0)) != 0:
		return
	var cur_pid: int = int(current_p.get("id", 0))
	engine._trade_token_spent_this_turn.erase(cur_pid)
	if int(engine.trade_tokens.get(cur_pid, 0)) <= 0:
		var cd: int = int(engine.trade_token_cooldowns.get(cur_pid, 0))
		if cd > 0:
			cd -= 1
			engine.trade_token_cooldowns[cur_pid] = cd
		if cd <= 0:
			engine.trade_tokens[cur_pid] = 1
			engine.trade_token_cooldowns[cur_pid] = 0
			engine.log_event("%s's Return token restored!" % current_p["name"])
