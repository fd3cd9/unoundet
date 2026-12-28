class_name ScoreRushRules
extends RefCounted

static func record_score_event(
	engine: GameEngine,
	pid: int,
	pname: String,
	total_pts: int,
	base_pts: int,
	mult: float,
	dom_bonus: int,
	empty_bonus: int,
	source: String
) -> void:
	engine.score_event_seq += 1
	engine.recent_score_events.append({
		"seq": engine.score_event_seq,
		"player_id": pid,
		"player_name": pname,
		"points": total_pts,
		"base_points": base_pts,
		"mult": mult,
		"domination": dom_bonus,
		"empty_hand": empty_bonus,
		"source": source
	})
	if engine.recent_score_events.size() > 12:
		engine.recent_score_events = engine.recent_score_events.slice(engine.recent_score_events.size() - 12)

static func reset_combo_and_domination_on_draw(engine: GameEngine, player_id: int, reset_domination: bool) -> void:
	engine._turn_took_from_market = true
	if reset_domination:
		engine.combo_steps[player_id] = 0
		engine.domination_streaks[player_id] = 0

static func award_score_rush_play(
	engine: GameEngine,
	player_id: int,
	card: Card,
	source: String,
	extra_discarded_count: int = 0
) -> bool:
	if not engine.is_score_rush() or engine.is_game_over or card == null:
		return false
	var p: Dictionary = engine.find_player(player_id)
	if p.is_empty():
		return false

	var mult: float = engine.get_player_combo_multiplier(player_id)
	var base_pts: int = ScoreRushBalance.get_card_base_points(card)
	if card.weight == CardCatalog.W_COLOR_STACK and extra_discarded_count > 0:
		base_pts += extra_discarded_count * ScoreRushBalance.get_color_stack_extra_per_card()
	var card_pts: int = roundi(float(base_pts) * mult)

	var dom_bonus: int = 0
	var is_duel: bool = (engine.players.size() == 2 and engine.get_active_players().size() == 2)
	var counts_as_control: bool = ScoreRushBalance.is_domination_control_card(card)
	if counts_as_control and card.weight == CardCatalog.W_REVERSE and not (engine.settings != null and engine.settings.enable_reverse_as_block_1v1):
		counts_as_control = false
	if is_duel and counts_as_control:
		var next_streak: int = engine.get_player_domination_streak(player_id) + 1
		engine.domination_streaks[player_id] = next_streak
		dom_bonus = ScoreRushBalance.get_domination_bonus_for_streak(next_streak)
	else:
		engine.domination_streaks[player_id] = 0

	if not engine._turn_took_from_market:
		engine.combo_steps[player_id] = mini(ScoreRushBalance.get_max_combo_step(), engine.get_player_combo_step(player_id) + 1)

	var total_pts: int = card_pts + dom_bonus
	engine.scores[player_id] = engine.get_player_score(player_id) + total_pts
	record_score_event(engine, player_id, str(p.get("name", "")), total_pts, base_pts, mult, dom_bonus, 0, source)

	if dom_bonus > 0:
		engine.log_event("%s +%d pts (x%.1f, +%d Domination!)" % [p["name"], total_pts, mult, dom_bonus])

	if engine.get_player_score(player_id) >= engine.settings.score_rush_target:
		handle_player_reached_target(engine, player_id)
		return true
	return false

static func handle_player_reached_target(engine: GameEngine, player_id: int) -> void:
	if engine.is_game_over:
		return
	var p: Dictionary = engine.find_player(player_id)
	if p.is_empty() or int(p.get("finished_rank", 0)) > 0:
		return

	if engine.is_first_out():
		finish_score_rush_match(engine, player_id)
		return

	# Elimination format: this player finishes at next rank; remaining players keep playing.
	engine.cancel_pending_trade_for_player(player_id)
	if not engine.last_completed_trade.is_empty():
		var ltf: int = int(engine.last_completed_trade.get("from_id", 0))
		var ltt: int = int(engine.last_completed_trade.get("to_id", 0))
		if ltf == player_id or ltt == player_id:
			engine.last_completed_trade.clear()
	if int(engine.pending_craft_choice.get("player_id", 0)) == player_id:
		engine.pending_craft_choice.clear()
	DeckCraftRules.flush_player_craft_to_discard(engine, player_id)
	DeckCraftRules.flush_player_purple_hand_to_discard(engine, p)

	var rank: int = engine.finished_players.size() + 1
	p["finished_rank"] = rank
	engine.finished_players.append(player_id)
	engine.log_event("%s reached %d pts and finished #%d!" % [str(p.get("name", "Player")), engine.settings.score_rush_target, rank])

	var active: Array = engine.get_active_players()
	if active.size() <= 1:
		finalize_elimination_match(engine)

static func finalize_elimination_match(engine: GameEngine) -> void:
	if engine.is_game_over:
		return
	engine.pending_trade.clear()
	engine.last_completed_trade.clear()
	engine.pending_craft_choice.clear()

	# Place any remaining active players by score descending
	var active: Array = engine.get_active_players()
	active.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: int = engine.get_player_score(int(a.get("id", 0)))
		var sb: int = engine.get_player_score(int(b.get("id", 0)))
		if sa != sb:
			return sa > sb
		return a.get("hand", []).size() < b.get("hand", []).size()
	)
	for pl in active:
		var pid: int = int(pl.get("id", 0))
		DeckCraftRules.flush_player_craft_to_discard(engine, pid)
		DeckCraftRules.flush_player_purple_hand_to_discard(engine, pl)
		pl["finished_rank"] = engine.finished_players.size() + 1
		engine.finished_players.append(pid)

	# Append abandoned players last (preserving score order among them)
	var abandoned_list: Array = []
	for pl in engine.players:
		var pid: int = int(pl.get("id", 0))
		if not (pid in engine.finished_players):
			abandoned_list.append(pl)
	abandoned_list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return engine.get_player_score(int(a.get("id", 0))) > engine.get_player_score(int(b.get("id", 0)))
	)
	for pl in abandoned_list:
		var pid: int = int(pl.get("id", 0))
		pl["finished_rank"] = engine.finished_players.size() + 1
		engine.finished_players.append(pid)

	engine.is_game_over = true
	engine.emit_game_over()

static func finish_score_rush_match(engine: GameEngine, winner_pid: int) -> void:
	if engine.is_game_over:
		return
	engine.pending_trade.clear()
	engine.last_completed_trade.clear()
	engine.pending_craft_choice.clear()
	engine.finished_players.clear()

	var ordered: Array = engine.players.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aid: int = int(a.get("id", 0))
		var bid: int = int(b.get("id", 0))
		var a_ab: bool = bool(engine.abandoned_players.get(aid, false))
		var b_ab: bool = bool(engine.abandoned_players.get(bid, false))
		if a_ab != b_ab:
			return not a_ab
		if aid == winner_pid and bid != winner_pid:
			return true
		if bid == winner_pid and aid != winner_pid:
			return false
		var sa: int = engine.get_player_score(aid)
		var sb: int = engine.get_player_score(bid)
		if sa != sb:
			return sa > sb
		return a.get("hand", []).size() < b.get("hand", []).size()
	)

	for i in range(ordered.size()):
		var pl: Dictionary = ordered[i]
		var pid: int = int(pl.get("id", 0))
		DeckCraftRules.flush_player_craft_to_discard(engine, pid)
		DeckCraftRules.flush_player_purple_hand_to_discard(engine, pl)
		pl["finished_rank"] = i + 1
		engine.finished_players.append(pid)

	var win_p: Dictionary = engine.find_player(winner_pid)
	var win_name: String = str(win_p.get("name", "Player")) if not win_p.is_empty() else "Player"
	engine.log_event("%s reached %d pts and won Score Rush!" % [win_name, engine.settings.score_rush_target])
	engine.is_game_over = true
	engine.emit_game_over()

static func handle_empty_hand(engine: GameEngine, player_dict: Dictionary) -> void:
	var pid: int = int(player_dict.get("id", 0))
	var empty_bonus: int = ScoreRushBalance.get_empty_hand_bonus()
	engine.scores[pid] = engine.get_player_score(pid) + empty_bonus
	record_score_event(engine, pid, str(player_dict.get("name", "")), empty_bonus, 0, 1.0, 0, empty_bonus, "empty_hand")
	engine.log_event("%s emptied hand! +%d pts" % [player_dict["name"], empty_bonus])
	if engine.get_player_score(pid) >= engine.settings.score_rush_target:
		handle_player_reached_target(engine, pid)
		return
	engine.uno_called.erase(pid)
	DeckCraftRules.deal_hand_to_player(engine, player_dict)
	engine.log_event("%s drew a fresh hand!" % player_dict["name"])
