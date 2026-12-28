class_name Team2v2Rules
extends RefCounted

const GHOST_MAX_HAND := 3

static func make_pile_dict(start_card: Card) -> Dictionary:
	var hist: Array = []
	if start_card != null:
		hist.append(Card.new(start_card.clr, start_card.weight, start_card.id, false, start_card.played_by))
	return {
		"current_card": start_card,
		"last_player_id": 0,
		"last_player_name": "",
		"penalty_target_id": 0,
		"pending_penalty_type": 0,
		"stacked_penalty_count": 0,
		"plus_two_taken": 0,
		"blocked": false,
		"blocked_for_team": 0,
		"card_history": hist
	}

static func record_pile_history(pile: Dictionary, card: Card) -> void:
	if card == null or pile.is_empty():
		return
	var hist: Array = pile.get("card_history", [])
	hist.append(Card.new(card.clr, card.weight, card.id, false, card.played_by))
	if hist.size() > GameEngine.MAX_CARD_HISTORY:
		hist = hist.slice(hist.size() - GameEngine.MAX_CARD_HISTORY)
	pile["card_history"] = hist

static func get_player_team(engine: GameEngine, pid: int) -> int:
	if engine == null:
		return 0
	var p: Dictionary = engine.find_player(pid)
	return int(p.get("team", 0)) if not p.is_empty() else 0

static func is_ghost(engine: GameEngine, pid: int) -> bool:
	return engine != null and bool(engine.ghost_players.get(pid, false))

static func get_teammate_id(engine: GameEngine, pid: int) -> int:
	if engine == null or (not engine.team_2v2_active and not engine.team_2v2_collapsed_to_1v1):
		return 0
	var my_team: int = get_player_team(engine, pid)
	if my_team != 1 and my_team != 2:
		return 0
	for raw_tid in engine.team_rosters.get(my_team, []):
		var tid: int = int(raw_tid)
		if tid != pid:
			var tp: Dictionary = engine.find_player(tid)
			if not tp.is_empty() and (int(tp.get("finished_rank", 0)) == 0 or engine.team_2v2_collapsed_to_1v1):
				return tid
	return 0

static func get_team_alive_players(engine: GameEngine, team_id: int, include_ghost: bool = false) -> Array:
	var out: Array = []
	for raw_pid in engine.team_rosters.get(team_id, []):
		var pid: int = int(raw_pid)
		var p: Dictionary = engine.find_player(pid)
		if p.is_empty() or int(p.get("finished_rank", 0)) > 0:
			continue
		if not include_ghost and is_ghost(engine, pid):
			continue
		out.append(pid)
	return out

static func _draw_start_number_card(engine: GameEngine) -> Card:
	var picked: Card = null
	for i in range(engine.deck.size() - 1, -1, -1):
		if engine.deck[i].weight <= 9:
			picked = engine.deck[i]
			engine.deck.remove_at(i)
			break
	if picked == null:
		picked = engine.draw_from_deck()
	engine.played_cards.append(picked)
	engine.record_history_card(picked)
	return picked

static func setup_match(engine: GameEngine, match_rng: RandomNumberGenerator) -> void:
	engine.team_2v2_active = true
	engine.team_2v2_collapsed_to_1v1 = false
	engine.team_rosters = { 1: [], 2: [] }
	engine.team_captain_idx = { 1: 0, 2: 0 }
	engine.team_turn_queue.clear()
	engine.team_turn_used_piles.clear()
	engine.team_selected_pile.clear()
	engine.team_swap_used_this_turn = false
	engine.ghost_players.clear()
	engine.team_active_pile_idx = 0

	# Partition players into Team 1 and Team 2
	for p in engine.players:
		var t: int = int(p.get("team", 0))
		var pid: int = int(p.get("id", 0))
		if t != 1 and t != 2:
			t = 1 if engine.team_rosters[1].size() <= engine.team_rosters[2].size() else 2
			p["team"] = t
		engine.team_rosters[t].append(pid)
		engine.team_selected_pile[pid] = 0

	# Ensure both teams have at least 1 player (fallback rebalance if malformed)
	if engine.team_rosters[1].is_empty() and engine.team_rosters[2].size() >= 2:
		var moved: int = int(engine.team_rosters[2].pop_back())
		engine.find_player(moved)["team"] = 1
		engine.team_rosters[1].append(moved)
	elif engine.team_rosters[2].is_empty() and engine.team_rosters[1].size() >= 2:
		var moved2: int = int(engine.team_rosters[1].pop_back())
		engine.find_player(moved2)["team"] = 2
		engine.team_rosters[2].append(moved2)

	# Create 2 starting discard piles
	var p0_card: Card = _draw_start_number_card(engine)
	var p1_card: Card = _draw_start_number_card(engine)
	engine.team_piles = [make_pile_dict(p0_card), make_pile_dict(p1_card)]
	engine.current_card = p0_card

	engine.team_turn_team = 1 if (match_rng.randi() % 2 == 0) else 2
	for tid in [1, 2]:
		var sz: int = engine.team_rosters[tid].size()
		engine.team_captain_idx[tid] = (match_rng.randi() % sz) if sz > 0 else 0

	begin_team_turn(engine, true)

static func _pile_has_active_penalty_for(pile: Dictionary, pid: int) -> bool:
	return (
		int(pile.get("pending_penalty_type", 0)) != 0
		and int(pile.get("penalty_target_id", 0)) == pid
	)

static func _clear_pile_penalty(pile: Dictionary) -> void:
	pile["penalty_target_id"] = 0
	pile["pending_penalty_type"] = 0
	pile["stacked_penalty_count"] = 0
	pile["plus_two_taken"] = 0

static func _cleanup_stale_pile_penalties(engine: GameEngine, team_id: int) -> void:
	var team_ids: Array = get_team_alive_players(engine, team_id, false)
	for i in range(engine.team_piles.size()):
		var pile: Dictionary = engine.team_piles[i]
		var target_id: int = int(pile.get("penalty_target_id", 0))
		if target_id == 0:
			continue
		var t_team: int = get_player_team(engine, target_id)
		if t_team == team_id and not (target_id in team_ids):
			_clear_pile_penalty(pile)

static func begin_team_turn(engine: GameEngine, is_match_start: bool = false) -> void:
	if not engine.team_2v2_active or engine.is_game_over:
		return
	engine.team_turn_used_piles.clear()
	engine.team_swap_used_this_turn = false
	engine.taken_from_table_this_turn = null
	engine._turn_took_from_market = false

	# Ensure current team has at least 1 alive non-ghost player
	var guard: int = 0
	while guard < 4:
		guard += 1
		var alive: Array = get_team_alive_players(engine, engine.team_turn_team, false)
		if alive.is_empty():
			engine.team_turn_team = 3 - engine.team_turn_team
			continue
		_cleanup_stale_pile_penalties(engine, engine.team_turn_team)

		# Both piles blocked -> auto-skip whole team without picking a pile!
		if (
			not is_match_start
			and engine.team_piles.size() >= 2
			and bool(engine.team_piles[0].get("blocked", false))
			and bool(engine.team_piles[1].get("blocked", false))
		):
			engine.team_piles[0]["blocked"] = false
			engine.team_piles[0]["blocked_for_team"] = 0
			engine.team_piles[1]["blocked"] = false
			engine.team_piles[1]["blocked_for_team"] = 0
			engine.log_event("Team %d skipped (double Block!)" % engine.team_turn_team)
			engine.team_turn_team = 3 - engine.team_turn_team
			continue
		break

	# Build ordered queue for this team (captain first; ghost included if active)
	var roster: Array = engine.team_rosters.get(engine.team_turn_team, [])
	var active_members: Array = []
	for raw_pid in roster:
		var pid: int = int(raw_pid)
		var p: Dictionary = engine.find_player(pid)
		if not p.is_empty() and int(p.get("finished_rank", 0)) == 0:
			active_members.append(pid)

	engine.team_turn_queue.clear()
	if active_members.size() == 2:
		var cap_idx: int = clampi(int(engine.team_captain_idx.get(engine.team_turn_team, 0)), 0, 1)
		var first_pid: int = int(active_members[cap_idx])
		var second_pid: int = int(active_members[1 - cap_idx])
		engine.team_turn_queue = [first_pid, second_pid]
	elif active_members.size() == 1:
		engine.team_turn_queue = [int(active_members[0])]

	_activate_front_of_queue(engine)

static func _set_turn_index_to_pid(engine: GameEngine, pid: int) -> void:
	for i in range(engine.players.size()):
		if int(engine.players[i].get("id", 0)) == pid:
			engine.turn_index = i
			return

static func _get_forced_pile_for_player(engine: GameEngine, pid: int) -> int:
	if engine.team_piles.size() < 2 or is_ghost(engine, pid):
		return -1
	if engine.team_turn_used_piles.size() == 1:
		return 1 - int(engine.team_turn_used_piles[0])
	# If this player owes a penalty on a pile, lock them onto it!
	for i in range(2):
		if _pile_has_active_penalty_for(engine.team_piles[i], pid):
			return i
	# If teammate (later in queue) owes a penalty on pile i, captain must take the OTHER pile (1 - i)!
	if engine.team_turn_queue.size() >= 2 and int(engine.team_turn_queue[0]) == pid:
		var mate_id: int = int(engine.team_turn_queue[1])
		if not is_ghost(engine, mate_id):
			for i in range(2):
				if _pile_has_active_penalty_for(engine.team_piles[i], mate_id):
					return 1 - i
	return -1

static func is_pile_locked_for_player(engine: GameEngine, pid: int) -> bool:
	return _get_forced_pile_for_player(engine, pid) >= 0

static func get_effective_pile_idx(engine: GameEngine, pid: int) -> int:
	if not engine.team_2v2_active or engine.team_piles.size() < 2:
		return 0
	var forced: int = _get_forced_pile_for_player(engine, pid)
	if forced >= 0:
		return forced
	return clampi(int(engine.team_selected_pile.get(pid, 0)), 0, 1)

static func sync_active_pile_view(engine: GameEngine) -> void:
	if not engine.team_2v2_active or engine.team_piles.size() < 2:
		return
	var cur: Dictionary = engine.get_current_player()
	var pid: int = int(cur.get("id", 0)) if not cur.is_empty() else 0
	var p_idx: int = get_effective_pile_idx(engine, pid)
	engine.team_active_pile_idx = p_idx
	var pile: Dictionary = engine.team_piles[p_idx]
	engine.current_card = pile.get("current_card", null)
	if not is_ghost(engine, pid) and _pile_has_active_penalty_for(pile, pid):
		engine.pending_penalty_type = int(pile.get("pending_penalty_type", 0))
		engine.stacked_penalty_count = int(pile.get("stacked_penalty_count", 0))
		engine.plus_two_taken_this_penalty = int(pile.get("plus_two_taken", 0))
	else:
		engine.pending_penalty_type = 0
		engine.stacked_penalty_count = 0
		engine.plus_two_taken_this_penalty = 0

static func _activate_front_of_queue(engine: GameEngine) -> void:
	var guard: int = 0
	while not engine.team_turn_queue.is_empty() and guard < 6:
		guard += 1
		var pid: int = int(engine.team_turn_queue[0])
		var p: Dictionary = engine.find_player(pid)
		if p.is_empty() or int(p.get("finished_rank", 0)) > 0:
			engine.team_turn_queue.pop_front()
			continue
		_set_turn_index_to_pid(engine, pid)
		sync_active_pile_view(engine)

		# Auto-skip when forced onto a blocked pile (e.g., 2nd player of team after captain played unblocked pile)
		if not is_ghost(engine, pid):
			var forced_idx: int = _get_forced_pile_for_player(engine, pid)
			if forced_idx >= 0 and bool(engine.team_piles[forced_idx].get("blocked", false)):
				# If player also owes a penalty on that exact pile, penalty resolves first (don't skip penalty!)
				if not _pile_has_active_penalty_for(engine.team_piles[forced_idx], pid):
					engine.team_piles[forced_idx]["blocked"] = false
					engine.team_piles[forced_idx]["blocked_for_team"] = 0
					engine.team_piles[forced_idx]["last_player_id"] = pid
					engine.team_piles[forced_idx]["last_player_name"] = str(p.get("name", "Player"))
					if not (forced_idx in engine.team_turn_used_piles):
						engine.team_turn_used_piles.append(forced_idx)
					engine.log_event("%s was skipped (Block)!" % str(p.get("name", "Player")))
					BlindTradeRules.tick_return_token_cooldown(engine, p)
					engine.team_turn_queue.pop_front()
					continue
		return

	# Queue exhausted -> expire ONLY blocks that were aimed at the team whose turn just ended!
	for i in range(engine.team_piles.size()):
		if bool(engine.team_piles[i].get("blocked", false)) and int(engine.team_piles[i].get("blocked_for_team", 0)) == engine.team_turn_team:
			engine.team_piles[i]["blocked"] = false
			engine.team_piles[i]["blocked_for_team"] = 0
	engine.team_turn_team = 3 - engine.team_turn_team
	begin_team_turn(engine, false)

static func select_pile(engine: GameEngine, player_id: int, pile_idx: int) -> Dictionary:
	if not engine.team_2v2_active or engine.is_game_over:
		return {"success": false, "reason": "Not in 2v2 mode"}
	var cur: Dictionary = engine.get_current_player()
	if cur.is_empty() or int(cur.get("id", 0)) != player_id:
		return {"success": false, "reason": "Not your turn"}
	if engine.opening_draft_active:
		return {"success": false, "reason": "Opening market swap in progress"}
	if is_ghost(engine, player_id):
		return {"success": false, "reason": "Ghost cannot choose a pile"}
	if pile_idx != 0 and pile_idx != 1:
		return {"success": false, "reason": "Invalid pile"}
	if is_pile_locked_for_player(engine, player_id):
		return {"success": false, "reason": "Pile is locked for this turn"}
	if engine.taken_from_table_this_turn != null or engine.plus_two_taken_this_penalty > 0:
		return {"success": false, "reason": "Cannot switch pile mid-turn"}
	if not engine.pending_trade.is_empty():
		return {"success": false, "reason": "Trade pending"}

	engine.team_selected_pile[player_id] = pile_idx
	sync_active_pile_view(engine)
	engine.notify_state_changed()
	return {"success": true, "pile_idx": pile_idx}

static func skip_blocked_pile(engine: GameEngine, player_id: int) -> Dictionary:
	if not engine.team_2v2_active or engine.is_game_over:
		return {"success": false, "reason": "Not in 2v2 mode"}
	var cur: Dictionary = engine.get_current_player()
	if cur.is_empty() or int(cur.get("id", 0)) != player_id:
		return {"success": false, "reason": "Not your turn"}
	if is_ghost(engine, player_id) or engine.opening_draft_active:
		return {"success": false, "reason": "Cannot skip right now"}
	if not engine.pending_trade.is_empty():
		return {"success": false, "reason": "Trade pending"}
	var p_idx: int = get_effective_pile_idx(engine, player_id)
	var pile: Dictionary = engine.team_piles[p_idx]
	if not bool(pile.get("blocked", false)):
		return {"success": false, "reason": "Selected pile is not blocked"}
	if _pile_has_active_penalty_for(pile, player_id):
		return {"success": false, "reason": "Must resolve penalty first"}
	if engine.taken_from_table_this_turn != null:
		return {"success": false, "reason": "Already drew a card"}

	pile["blocked"] = false
	pile["blocked_for_team"] = 0
	pile["last_player_id"] = player_id
	pile["last_player_name"] = str(cur.get("name", "Player"))
	if not (p_idx in engine.team_turn_used_piles):
		engine.team_turn_used_piles.append(p_idx)
	engine.log_event("%s skipped turn (Block)" % str(cur.get("name", "Player")))
	advance_sub_turn(engine)
	engine.notify_state_changed()
	return {"success": true}

static func can_swap_with_teammate(engine: GameEngine, player_id: int) -> bool:
	if engine == null or not engine.team_2v2_active or engine.is_game_over:
		return false
	if engine.opening_draft_active or engine.team_swap_used_this_turn:
		return false
	if is_ghost(engine, player_id):
		return false
	var cur: Dictionary = engine.get_current_player()
	if cur.is_empty() or int(cur.get("id", 0)) != player_id:
		return false
	if engine.taken_from_table_this_turn != null or engine.pending_penalty_type != 0 or not engine.pending_trade.is_empty() or not engine.pending_craft_choice.is_empty():
		return false
	var mate_id: int = get_teammate_id(engine, player_id)
	if mate_id == 0:
		return false
	var me: Dictionary = engine.find_player(player_id)
	var mate: Dictionary = engine.find_player(mate_id)
	if me.is_empty() or mate.is_empty():
		return false
	var me_ok: bool = false
	for c in me.get("hand", []):
		if not c.is_trade_locked:
			me_ok = true
			break
	if not me_ok:
		return false
	for c in mate.get("hand", []):
		if not c.is_trade_locked:
			return true
	return false

static func swap_with_teammate(engine: GameEngine, player_id: int, my_card_id: String, mate_card_id: String) -> Dictionary:
	if not can_swap_with_teammate(engine, player_id):
		return {"success": false, "reason": "Cannot swap with teammate right now"}
	var mate_id: int = get_teammate_id(engine, player_id)
	var me: Dictionary = engine.find_player(player_id)
	var mate: Dictionary = engine.find_player(mate_id)
	var my_card: Card = engine.get_card_by_id(player_id, my_card_id)
	var mate_card: Card = engine.get_card_by_id(mate_id, mate_card_id)
	if my_card == null or mate_card == null:
		return {"success": false, "reason": "Card not found"}
	if my_card.is_trade_locked or mate_card.is_trade_locked:
		return {"success": false, "reason": "Locked card cannot be swapped"}

	if mate_card.is_purple_craft() and not my_card.is_purple_craft() and DeckCraftRules.count_purple_in_hand(me) >= 3:
		return {"success": false, "reason": "Max 3 purple craft cards in hand"}

	var mate_is_ghost: bool = is_ghost(engine, mate_id)
	me["hand"].erase(my_card)
	mate["hand"].erase(mate_card)
	me["hand"].append(mate_card)

	if mate_is_ghost:
		my_card.is_trade_locked = false
		my_card.played_by = ""
		if my_card.is_supercard():
			# Crafted supercards vanish when handed to Ghost instead of entering the main deck
			engine.log_event("%s swapped a card with Ghost %s (supercard vanished)" % [str(me.get("name", "Player")), str(mate.get("name", "Ghost"))])
		elif my_card.is_purple_craft():
			# Purple craft cards return to craft discard, never the main deck
			engine.craft_discard.append(my_card)
			engine.log_event("%s swapped a card with Ghost %s" % [str(me.get("name", "Player")), str(mate.get("name", "Ghost"))])
		else:
			# Regular card goes to the bottom of the deck (prevents shrinking deck / depleting +4s!)
			engine.deck.push_front(my_card)
			engine.log_event("%s swapped a card with Ghost %s" % [str(me.get("name", "Player")), str(mate.get("name", "Ghost"))])
	else:
		mate["hand"].append(my_card)
		engine.log_event("%s swapped a card with teammate %s" % [str(me.get("name", "Player")), str(mate.get("name", "Teammate"))])

	engine.uno_called.erase(player_id)
	engine.uno_called.erase(mate_id)
	engine.team_swap_used_this_turn = true
	engine.notify_state_changed()
	return {"success": true}

static func ghost_draw_market_card(engine: GameEngine, player_id: int, table_index: int) -> Dictionary:
	var p: Dictionary = engine.find_player(player_id)
	if p.is_empty():
		return {"success": false, "reason": "Player not found"}
	if p.get("hand", []).size() >= GHOST_MAX_HAND:
		return {"success": false, "reason": "Ghost hand is full (max 3)"}

	if not engine.settings.enable_open_market:
		var drawn: Card = engine.draw_from_deck()
		p["hand"].append(drawn)
		engine.log_event("Ghost %s drew a card from deck" % str(p.get("name", "Ghost")))
		advance_sub_turn(engine)
		engine.notify_state_changed()
		return {"success": true, "card_taken": drawn.id}

	if table_index < 0 or table_index >= engine.table_cards.size():
		return {"success": false, "reason": "Invalid market index"}
	var taken: Card = engine.table_cards.pop_at(table_index)
	p["hand"].append(taken)
	engine.table_cards.insert(table_index, DeckCraftRules.draw_market_replacement(engine, true))
	engine.log_event("Ghost %s took %s from market" % [str(p.get("name", "Ghost")), engine.card_label(taken)])
	advance_sub_turn(engine)
	engine.notify_state_changed()
	return {"success": true, "card_taken": taken.id}

static func ghost_pass_turn(engine: GameEngine, player_id: int) -> Dictionary:
	var p: Dictionary = engine.find_player(player_id)
	if p.is_empty():
		return {"success": false, "reason": "Player not found"}
	engine.log_event("Ghost %s passed" % str(p.get("name", "Ghost")))
	advance_sub_turn(engine)
	engine.notify_state_changed()
	return {"success": true}

static func apply_play_to_active_pile(engine: GameEngine, p: Dictionary, card: Card, plus8_target_id: int = 0) -> int:
	var pid: int = int(p.get("id", 0))
	var p_idx: int = get_effective_pile_idx(engine, pid)
	var pile: Dictionary = engine.team_piles[p_idx]
	var prev_last_pid: int = int(pile.get("last_player_id", 0))

	pile["current_card"] = card
	pile["last_player_id"] = pid
	pile["last_player_name"] = str(p.get("name", ""))
	pile["blocked"] = false
	pile["blocked_for_team"] = 0
	record_pile_history(pile, card)

	if card.weight == CardCatalog.W_PLUS2:
		var stacked: int = (int(pile.get("stacked_penalty_count", 0)) + 2) if (engine.settings.enable_stacking and int(pile.get("pending_penalty_type", 0)) != 0) else 2
		pile["pending_penalty_type"] = CardCatalog.W_PLUS2
		pile["stacked_penalty_count"] = stacked
		pile["plus_two_taken"] = 0
		pile["penalty_target_id"] = prev_last_pid if (prev_last_pid > 0 and prev_last_pid != pid and not is_ghost(engine, prev_last_pid)) else 0
	elif card.weight == CardCatalog.W_PLUS4:
		var stacked4: int = (int(pile.get("stacked_penalty_count", 0)) + 4) if (engine.settings.enable_stacking and int(pile.get("pending_penalty_type", 0)) != 0) else 4
		pile["pending_penalty_type"] = CardCatalog.W_PLUS4
		pile["stacked_penalty_count"] = stacked4
		pile["plus_two_taken"] = 0
		pile["penalty_target_id"] = prev_last_pid if (prev_last_pid > 0 and prev_last_pid != pid and not is_ghost(engine, prev_last_pid)) else 0
	elif card.weight == CardCatalog.W_PLUS8:
		var stacked8: int = (int(pile.get("stacked_penalty_count", 0)) + 8) if (engine.settings.enable_stacking and int(pile.get("pending_penalty_type", 0)) != 0) else 8
		pile["pending_penalty_type"] = CardCatalog.W_PLUS8
		pile["stacked_penalty_count"] = stacked8
		pile["plus_two_taken"] = 0
		if plus8_target_id > 0 and plus8_target_id != pid and not is_ghost(engine, plus8_target_id):
			pile["penalty_target_id"] = plus8_target_id
		else:
			pile["penalty_target_id"] = prev_last_pid if (prev_last_pid > 0 and prev_last_pid != pid and not is_ghost(engine, prev_last_pid)) else 0
	else:
		_clear_pile_penalty(pile)

	if card.weight == CardCatalog.W_BLOCK:
		pile["blocked"] = true
		pile["blocked_for_team"] = 3 - get_player_team(engine, pid)
	elif card.weight == CardCatalog.W_REVERSE:
		# Flip captain / ghost-first order for both teams (solo 1-player side stays unaffected!)
		engine.team_captain_idx[1] = 1 - clampi(int(engine.team_captain_idx.get(1, 0)), 0, 1)
		engine.team_captain_idx[2] = 1 - clampi(int(engine.team_captain_idx.get(2, 0)), 0, 1)

	if not (p_idx in engine.team_turn_used_piles):
		engine.team_turn_used_piles.append(p_idx)
	engine.current_card = card
	engine.team_active_pile_idx = p_idx
	return p_idx

static func save_penalty_progress_to_active_pile(engine: GameEngine) -> void:
	if not engine.team_2v2_active or engine.team_piles.size() < 2:
		return
	var p_idx: int = clampi(engine.team_active_pile_idx, 0, 1)
	var pile: Dictionary = engine.team_piles[p_idx]
	pile["pending_penalty_type"] = engine.pending_penalty_type
	pile["stacked_penalty_count"] = engine.stacked_penalty_count
	pile["plus_two_taken"] = engine.plus_two_taken_this_penalty
	if engine.pending_penalty_type == 0:
		var cur: Dictionary = engine.get_current_player()
		if not cur.is_empty():
			pile["last_player_id"] = int(cur.get("id", 0))
			pile["last_player_name"] = str(cur.get("name", ""))
		pile["penalty_target_id"] = 0
		if not (p_idx in engine.team_turn_used_piles):
			engine.team_turn_used_piles.append(p_idx)

static func advance_sub_turn(engine: GameEngine) -> void:
	if not engine.team_2v2_active or engine.is_game_over:
		return
	engine._finish_current_player_turn_cleanup()
	if not engine.team_turn_queue.is_empty():
		engine.team_turn_queue.pop_front()
	engine.refill_table_cards()
	_activate_front_of_queue(engine)

static func handle_player_empty_hand(engine: GameEngine, player_dict: Dictionary, exit_pile_idx: int) -> void:
	var pid: int = int(player_dict.get("id", 0))
	var my_team: int = get_player_team(engine, pid)
	var opp_team: int = 3 - my_team

	if engine.is_first_out():
		finish_team_victory(engine, my_team)
		return

	# Check if my teammate is already a ghost (or I am the solo player in 1v2 challenge) -> my team WINS!
	var other_alive_on_my_team: Array = []
	for raw_tid in engine.team_rosters.get(my_team, []):
		var tid: int = int(raw_tid)
		if tid == pid:
			continue
		var tp: Dictionary = engine.find_player(tid)
		if not tp.is_empty() and int(tp.get("finished_rank", 0)) == 0 and not is_ghost(engine, tid):
			other_alive_on_my_team.append(tid)

	if other_alive_on_my_team.is_empty():
		finish_team_victory(engine, my_team)
		return

	# Did the opposing team ALREADY lose one player (i.e. 1v2 -> now transitioning to standard 1v1)?
	var opp_alive: Array = get_team_alive_players(engine, opp_team, false)
	if opp_alive.size() == 1 and get_team_alive_players(engine, opp_team, true).size() >= 1:
		# Collapse 1v2 -> standard 1v1!
		var opp_solo_pid: int = int(opp_alive[0])
		_collapse_to_1v1(engine, pid, my_team, opp_team, opp_solo_pid, exit_pile_idx)
		return

	# Otherwise (2v2 -> 1v2): exiting player becomes a Ghost!
	engine.ghost_players[pid] = true
	player_dict["hand"].clear()
	engine.uno_called.erase(pid)
	engine.log_event("%s emptied hand and became a Ghost! (max 3 market cards)" % str(player_dict.get("name", "Player")))

	# If they just finished inside their turn, continue cleanly via advance_sub_turn called by caller

static func _collapse_to_1v1(engine: GameEngine, exiting_pid: int, exiting_team: int, opp_team: int, opp_solo_pid: int, exit_pile_idx: int) -> void:
	var keep_pile_idx: int = 1 - clampi(exit_pile_idx, 0, 1)
	var drop_pile: Dictionary = engine.team_piles[clampi(exit_pile_idx, 0, 1)]
	var keep_pile: Dictionary = engine.team_piles[keep_pile_idx]

	# Apply penalty from disappearing pile ONLY if opponent owed it
	var pen_type: int = int(drop_pile.get("pending_penalty_type", 0))
	var pen_cnt: int = int(drop_pile.get("stacked_penalty_count", 0))
	var pen_tgt: int = int(drop_pile.get("penalty_target_id", 0))
	var opp_p: Dictionary = engine.find_player(opp_solo_pid)
	if pen_type != 0 and pen_cnt > 0 and pen_tgt == opp_solo_pid and not opp_p.is_empty():
		var allow_p4: bool = not (engine.settings.enable_plus4_balance and pen_type != CardCatalog.W_PLUS2)
		for _i in range(pen_cnt):
			opp_p["hand"].append(engine.draw_from_deck(allow_p4))
		engine.log_event("%s received +%d from closing pile!" % [str(opp_p.get("name", "Opponent")), pen_cnt])

	# Mark exiting player (#1) and opponent's ghost (#2) as finished so only the two alive players play 1v1
	var exit_p: Dictionary = engine.find_player(exiting_pid)
	if not exit_p.is_empty():
		DeckCraftRules.flush_player_craft_to_discard(engine, exiting_pid)
		DeckCraftRules.flush_player_purple_hand_to_discard(engine, exit_p)
		exit_p["finished_rank"] = 1
		if not (exiting_pid in engine.finished_players):
			engine.finished_players.append(exiting_pid)
	for raw_oid in engine.team_rosters.get(opp_team, []):
		var oid: int = int(raw_oid)
		if is_ghost(engine, oid):
			var gp: Dictionary = engine.find_player(oid)
			if not gp.is_empty():
				DeckCraftRules.flush_player_craft_to_discard(engine, oid)
				DeckCraftRules.flush_player_purple_hand_to_discard(engine, gp)
				gp["finished_rank"] = 2
				gp["hand"].clear()
				engine.ghost_players.erase(oid)
				if not (oid in engine.finished_players):
					engine.finished_players.append(oid)

	# Switch engine to standard 1v1 mode on the opposite pile
	engine.team_2v2_active = false
	engine.team_2v2_collapsed_to_1v1 = true
	engine.team_turn_queue.clear()
	engine.team_turn_used_piles.clear()
	engine.team_swap_used_this_turn = false
	engine.current_card = keep_pile.get("current_card", engine.current_card)
	if int(keep_pile.get("pending_penalty_type", 0)) != 0 and int(keep_pile.get("penalty_target_id", 0)) == opp_solo_pid:
		engine.pending_penalty_type = int(keep_pile.get("pending_penalty_type", 0))
		engine.stacked_penalty_count = int(keep_pile.get("stacked_penalty_count", 0))
		engine.plus_two_taken_this_penalty = int(keep_pile.get("plus_two_taken", 0))
	else:
		engine.pending_penalty_type = 0
		engine.stacked_penalty_count = 0
		engine.plus_two_taken_this_penalty = 0
	engine.taken_from_table_this_turn = null
	engine.team_piles.clear()

	# Next turn MUST go to the opposing solo player (not the exiting player's teammate!)
	_set_turn_index_to_pid(engine, opp_solo_pid)
	engine.refill_table_cards()
	engine.log_event("1v1 Showdown! %s moves first on the opposite pile." % str(opp_p.get("name", "Opponent")))

static func finish_team_victory(engine: GameEngine, winning_team: int) -> void:
	engine.finished_players.clear()
	engine.ghost_players.clear()
	var losers_team: int = 3 - winning_team
	for tid in [winning_team, losers_team]:
		var rank_val: int = 1 if tid == winning_team else 2
		for raw_pid in engine.team_rosters.get(tid, []):
			var pid: int = int(raw_pid)
			var p: Dictionary = engine.find_player(pid)
			if not p.is_empty():
				p["finished_rank"] = rank_val
				engine.finished_players.append(pid)
	engine.log_event("Team %d wins!" % winning_team)
	engine.is_game_over = true
	engine.emit_game_over()

static func finalize_collapsed_1v1(engine: GameEngine, showdown_winner_pid: int) -> void:
	# Finish order rule:
	# 1st exited (finished_players[0] = exiting player of 2-alive team during collapse)
	# Wait: opponent's Ghost finished BEFORE exiting player in actual play order!
	# So true order is: Ghost (1st), Exiting player (2nd), Showdown winner (3rd), Showdown loser (4th).
	# Therefore:
	# - If showdown winner shares team with Ghost (1, 3 vs 2, 4) -> Ghost's team WINS!
	# - If showdown winner shares team with Exiting player (1, 4 vs 2, 3) -> DRAW!
	var first_team: int = 0
	for raw_pid in engine.finished_players:
		var fp: Dictionary = engine.find_player(int(raw_pid))
		if not fp.is_empty():
			# In _collapse_to_1v1 we stored exiting player as rank 1 and ghost as rank 2,
			# so true #1 (who emptied hand first in the whole match) has finished_rank == 2!
			if int(fp.get("finished_rank", 0)) == 2:
				first_team = int(fp.get("team", 0))
				break
	var winner_team: int = get_player_team(engine, showdown_winner_pid)
	if first_team == 0:
		first_team = winner_team
	if winner_team == first_team:
		finish_team_victory(engine, first_team)
	else:
		# 1-4 vs 2-3 -> Draw!
		engine.finished_players.clear()
		engine.ghost_players.clear()
		for tid in [1, 2]:
			for raw_pid in engine.team_rosters.get(tid, []):
				var pid: int = int(raw_pid)
				var p: Dictionary = engine.find_player(pid)
				if not p.is_empty():
					p["finished_rank"] = 1
					engine.finished_players.append(pid)
		engine.log_event("Draw! Teams tied.")
		engine.is_game_over = true
		engine.emit_game_over()

static func check_active_match_winner(engine: GameEngine) -> void:
	if engine.is_game_over or not engine.team_2v2_active:
		return
	var t1: Array = get_team_alive_players(engine, 1, false)
	var t2: Array = get_team_alive_players(engine, 2, false)
	if t1.is_empty() and not t2.is_empty():
		finish_team_victory(engine, 2)
	elif t2.is_empty() and not t1.is_empty():
		finish_team_victory(engine, 1)

static func get_discard_keep_cards(engine: GameEngine) -> Array:
	var out: Array = []
	if engine.team_2v2_active:
		for pile in engine.team_piles:
			var c: Card = pile.get("current_card", null)
			if c != null:
				out.append(c)
	return out
