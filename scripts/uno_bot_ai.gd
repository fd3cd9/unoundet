class_name UnoBotAI
extends RefCounted

static func _pick_best_color(hand: Array) -> int:
	var counts := {1: 0, 2: 0, 3: 0, 4: 0}
	for c in hand:
		if c.clr in CardCatalog.STANDARD_COLORS:
			counts[c.clr] += 1
	var best_clr := CardCatalog.CLR_RED
	var best_count := -1
	for clr in CardCatalog.STANDARD_COLORS:
		if counts[clr] > best_count:
			best_count = counts[clr]
			best_clr = clr
	if best_count <= 0:
		return randi() % 4 + 1
	return best_clr

static func _pick_best_color_stack(hand: Array) -> int:
	var counts := {1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
	for c in hand:
		if c.clr in CardCatalog.ALL_PLAYABLE_COLORS:
			counts[c.clr] += 1
	var best_clr := CardCatalog.CLR_RED
	var best_count := -1
	for clr in CardCatalog.ALL_PLAYABLE_COLORS:
		if counts[clr] > best_count:
			best_count = counts[clr]
			best_clr = clr
	if best_count <= 0:
		return randi() % 4 + 1
	return best_clr

static func _remaining_hand(hand: Array, exclude_id: String) -> Array:
	var rem: Array = []
	for other in hand:
		if other.id != exclude_id:
			rem.append(other)
	return rem

static func _pick_change_hands_target(engine: GameEngine, bot_id: int) -> Dictionary:
	var best_player: Dictionary = {}
	var best_count: int = 999999
	var my_team: int = engine.get_player_team(bot_id) if engine.team_2v2_active else 0
	for p in engine.players:
		var pid: int = int(p.get("id", 0))
		if pid == bot_id or int(p.get("finished_rank", 0)) > 0:
			continue
		if engine.team_2v2_active:
			if engine.is_ghost_player(pid):
				continue
			if my_team != 0 and int(p.get("team", 0)) == my_team:
				continue
		var sz: int = p.get("hand", []).size()
		if sz < best_count:
			best_count = sz
			best_player = p
	return best_player

static func _pick_card_drop_discards(hand: Array, drop_card_id: String) -> Array:
	var candidates: Array = _remaining_hand(hand, drop_card_id)
	var max_drop: int = mini(3, maxi(0, candidates.size() - 1))
	if max_drop <= 0:
		return []
	var best_clr: int = _pick_best_color(candidates)
	var scored: Array = []
	for c in candidates:
		var keep_score: int = 10 + c.weight
		if c.weight == CardCatalog.W_PLUS8:
			keep_score = 100
		elif c.weight == CardCatalog.W_PLUS4:
			keep_score = 80
		elif c.weight == CardCatalog.W_WILD:
			keep_score = 60
		elif c.weight == CardCatalog.W_PLUS2:
			keep_score = 45
		elif c.weight == CardCatalog.W_BLOCK or c.weight == CardCatalog.W_REVERSE:
			keep_score = 40
		elif c.is_purple_craft():
			keep_score = 5
		if c.clr == best_clr:
			keep_score += 18
		scored.append({ "id": c.id, "score": keep_score })
	scored.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["score"]) < int(b["score"])
	)
	var out: Array = []
	for i in range(max_drop):
		out.append(str(scored[i]["id"]))
	return out

static func _opening_card_value(c: Card, hand: Array, cur_card: Card) -> float:
	if c.weight == CardCatalog.W_PLUS4:
		return 100.0
	if c.weight == CardCatalog.W_WILD:
		return 85.0
	if c.weight == CardCatalog.W_PLUS2:
		return 75.0
	if c.weight == CardCatalog.W_BLOCK:
		return 65.0
	if c.weight == CardCatalog.W_REVERSE:
		return 48.0
	if c.is_purple_craft():
		if cur_card != null and cur_card.weight <= 9 and c.weight == cur_card.weight:
			return 55.0
		return 15.0
	if cur_card != null and (c.clr == cur_card.clr or c.weight == cur_card.weight):
		return 30.0
	var same_clr: int = 0
	for x in hand:
		if x.clr == c.clr:
			same_clr += 1
	return float(same_clr) * 6.0 + float(c.weight) * 0.3

static func handle_opening_draft_move(engine: GameEngine, bot_id: int) -> void:
	if engine == null or engine.is_game_over or not engine.is_opening_draft_turn(bot_id):
		return
	var delay := randf_range(0.65, 1.15)
	await Engine.get_main_loop().create_timer(delay).timeout
	if engine == null or engine.is_game_over or not engine.is_opening_draft_turn(bot_id):
		return
	var bot: Dictionary = engine.find_player(bot_id)
	if bot.is_empty():
		return
	var hand: Array = bot.get("hand", [])
	var best_ti: int = -1
	var best_mval: float = -1.0
	var bot_purple_cnt: int = GameEngine.count_purple_in_hand(bot)
	for ti in range(engine.table_cards.size()):
		var mc: Card = engine.table_cards[ti]
		if mc.is_purple_craft() and bot_purple_cnt >= 3:
			continue
		var v: float = _opening_card_value(mc, hand, engine.current_card)
		if v > best_mval:
			best_mval = v
			best_ti = ti

	if best_ti < 0:
		engine.pass_opening_draft(bot_id)
		return

	var worst_cid: String = ""
	var worst_hval: float = 99999.0
	for hc in hand:
		if hc.is_trade_locked:
			continue
		if engine.table_cards[best_ti].is_purple_craft() and bot_purple_cnt >= 3 and not hc.is_purple_craft():
			continue
		var hv: float = _opening_card_value(hc, hand, engine.current_card)
		if hv < worst_hval:
			worst_hval = hv
			worst_cid = hc.id

	if worst_cid != "" and best_mval > worst_hval + 2.0:
		engine.perform_opening_swap(bot_id, worst_cid, best_ti)
	else:
		engine.pass_opening_draft(bot_id)

static func _play_chosen_card(engine: GameEngine, bot_id: int, bot_hand: Array, card: Card) -> void:
	if bot_hand.size() == 2 and card.weight != CardCatalog.W_COLOR_STACK and card.weight != CardCatalog.W_CARD_DROP:
		engine.call_uno(bot_id)
	var chosen_color: int = CardCatalog.CLR_RED
	if card.weight == CardCatalog.W_COLOR_STACK:
		chosen_color = _pick_best_color_stack(_remaining_hand(bot_hand, card.id))
	elif CardCatalog.is_wild_color_choice(card.weight):
		chosen_color = _pick_best_color(_remaining_hand(bot_hand, card.id))
	var target_id: int = 0
	if card.weight == CardCatalog.W_CHANGE_HANDS and bot_hand.size() > 1:
		var target_p: Dictionary = _pick_change_hands_target(engine, bot_id)
		target_id = int(target_p.get("id", 0))
	elif card.weight == CardCatalog.W_PLUS8:
		var target_p8: Dictionary = _pick_change_hands_target(engine, bot_id)
		target_id = int(target_p8.get("id", 0))
	var discard_ids: Array = []
	if card.weight == CardCatalog.W_CARD_DROP:
		discard_ids = _pick_card_drop_discards(bot_hand, card.id)
	engine.play_card(bot_id, card.id, chosen_color, target_id, discard_ids)

static func handle_pending_trade(engine: GameEngine, bot_id: int) -> void:
	if engine == null or engine.is_game_over:
		return
	if engine.pending_trade.is_empty():
		return
	if int(engine.pending_trade.get("to_id", 0)) != bot_id:
		return

	await Engine.get_main_loop().create_timer(0.8).timeout
	if engine == null or engine.is_game_over or engine.pending_trade.is_empty():
		return
	if int(engine.pending_trade.get("to_id", 0)) != bot_id:
		return

	var bot = engine.find_player(bot_id)
	if bot.is_empty():
		return

	var from_id: int = int(engine.pending_trade.get("from_id", 0))
	var sender: Dictionary = engine.find_player(from_id)
	var offered_purple: bool = bool(engine.pending_trade.get("card_from_is_purple", false))
	var sender_purple_full: bool = (not sender.is_empty() and GameEngine.count_purple_in_hand(sender) >= 3 and not offered_purple)

	var unlocked := []
	for c in bot["hand"]:
		if c.is_trade_locked:
			continue
		if c.weight == CardCatalog.W_PLUS4:
			continue
		if sender_purple_full and c.is_purple_craft():
			continue
		unlocked.append(c)

	if unlocked.is_empty():
		engine.respond_trade(bot_id, false)
		return

	if randf() < 0.75:
		var chosen: Card = unlocked[randi() % unlocked.size()]
		engine.respond_trade(bot_id, true, chosen.id)
	else:
		engine.respond_trade(bot_id, false)

static func _get_next_active_player(engine: GameEngine, from_player_id: int) -> Dictionary:
	if engine == null or engine.players.is_empty():
		return {}
	var total: int = engine.players.size()
	var start_idx: int = -1
	for i in range(total):
		if int(engine.players[i].get("id", 0)) == from_player_id:
			start_idx = i
			break
	if start_idx < 0:
		return {}
	var idx: int = start_idx
	for _attempt in range(total):
		idx = (idx + engine.direction) % total
		if idx < 0:
			idx += total
		if idx == start_idx:
			break
		if int(engine.players[idx].get("finished_rank", 0)) == 0:
			return engine.players[idx]
	return {}

static func _should_hold_plus4(engine: GameEngine, bot_id: int, bot_hand: Array) -> bool:
	if bot_hand.size() <= 1:
		return false
	if engine.team_2v2_active:
		var my_team: int = engine.get_player_team(bot_id)
		for p in engine.players:
			var pid: int = int(p.get("id", 0))
			if int(p.get("finished_rank", 0)) > 0 or engine.is_ghost_player(pid):
				continue
			if int(p.get("team", 0)) != my_team and p.get("hand", []).size() == 1:
				return false
		return true
	var next_p: Dictionary = _get_next_active_player(engine, bot_id)
	if not next_p.is_empty() and next_p.get("hand", []).size() == 1:
		return false
	return true

static func _card_matches_pile_card(c: Card, top: Card) -> bool:
	if c == null or top == null:
		return false
	if CardCatalog.is_wild_free_play(c.weight):
		return true
	return c.clr == top.clr or c.weight == top.weight

static func _hand_has_match_for_pile(hand: Array, pile: Dictionary) -> bool:
	var top: Card = pile.get("current_card", null)
	for c in hand:
		if _card_matches_pile_card(c, top):
			return true
	return false

static func _handle_2v2_ghost_turn(engine: GameEngine, bot_id: int, current: Dictionary) -> void:
	var hand: Array = current.get("hand", [])
	# Play any matching purple craft card first
	if engine.settings != null and engine.settings.enable_super_craft:
		for c in hand:
			if c.is_purple_craft() and bool(engine.can_play_card(bot_id, c).get("can", false)):
				engine.play_card(bot_id, c.id, CardCatalog.CLR_RED, 0, [])
				return
	if hand.size() >= Team2v2Rules.GHOST_MAX_HAND:
		engine.pass_turn(bot_id)
		return
	if not engine.settings.enable_open_market:
		if hand.size() < 2:
			engine.draw_market_card(bot_id, 0)
		else:
			engine.pass_turn(bot_id)
		return
	var best_idx: int = -1
	var best_score: float = 0.0
	for i in range(engine.table_cards.size()):
		var tc: Card = engine.table_cards[i]
		var s: float = 0.0
		if tc.is_purple_craft() and engine.settings != null and engine.settings.enable_super_craft:
			s = 60.0
			for pile in engine.team_piles:
				var top_p: Card = pile.get("current_card", null)
				if top_p != null and top_p.weight <= 9 and tc.weight == top_p.weight:
					s = 90.0
		elif tc.weight == CardCatalog.W_PLUS4:
			s = 100.0
		elif tc.weight == CardCatalog.W_WILD:
			s = 85.0
		elif tc.weight == CardCatalog.W_PLUS2:
			s = 75.0
		elif tc.weight == CardCatalog.W_BLOCK or tc.weight == CardCatalog.W_REVERSE:
			s = 55.0
		else:
			for pile in engine.team_piles:
				if _card_matches_pile_card(tc, pile.get("current_card", null)):
					s = maxf(s, 45.0)
			if s <= 0.0 and hand.size() < 2:
				s = 20.0
		if s > best_score:
			best_score = s
			best_idx = i
	if best_idx >= 0 and (best_score >= 45.0 or hand.size() < 2):
		engine.draw_market_card(bot_id, best_idx)
	else:
		engine.pass_turn(bot_id)

static func _maybe_2v2_choose_pile(engine: GameEngine, bot_id: int, bot_hand: Array) -> void:
	if engine.team_piles.size() < 2 or engine.is_pile_locked_for_player(bot_id):
		return
	var mate_id: int = engine.get_teammate_id(bot_id)
	var mate_is_alive: bool = (mate_id > 0 and not engine.is_ghost_player(mate_id))
	var mate_hand: Array = []
	if mate_is_alive:
		var mate_p: Dictionary = engine.find_player(mate_id)
		mate_hand = mate_p.get("hand", [])

	var best_idx: int = engine.get_effective_pile_idx(bot_id)
	var best_score: int = -9999
	for idx in [0, 1]:
		var pile: Dictionary = engine.team_piles[idx]
		var other: Dictionary = engine.team_piles[1 - idx]
		var sc: int = 0
		if bool(pile.get("blocked", false)):
			sc -= 30
		if _hand_has_match_for_pile(bot_hand, pile):
			sc += 40
		if mate_is_alive:
			if bool(other.get("blocked", false)):
				sc -= 15
			if _hand_has_match_for_pile(mate_hand, other):
				sc += 25
		if sc > best_score:
			best_score = sc
			best_idx = idx
	if best_idx != engine.get_effective_pile_idx(bot_id):
		engine.select_pile(bot_id, best_idx)

static func _maybe_2v2_swap_teammate(engine: GameEngine, bot_id: int, bot_hand: Array) -> void:
	if not engine.can_swap_with_teammate(bot_id):
		return
	var p_idx: int = engine.get_effective_pile_idx(bot_id)
	if engine.team_piles.size() < 2:
		return
	var pile: Dictionary = engine.team_piles[p_idx]
	if bool(pile.get("blocked", false)):
		return
	if _hand_has_match_for_pile(bot_hand, pile):
		return
	var mate_id: int = engine.get_teammate_id(bot_id)
	var mate_p: Dictionary = engine.find_player(mate_id)
	if mate_p.is_empty():
		return
	var top: Card = pile.get("current_card", null)
	var bot_purple_cnt: int = GameEngine.count_purple_in_hand(engine.find_player(bot_id))
	var wanted_card: Card = null
	for mc in mate_p.get("hand", []):
		if not mc.is_trade_locked and _card_matches_pile_card(mc, top):
			if mc.is_purple_craft() and bot_purple_cnt >= 3:
				continue
			wanted_card = mc
			break
	if wanted_card == null:
		return
	var give_card: Card = null
	for my_c in bot_hand:
		if not my_c.is_trade_locked and not CardCatalog.is_wild_free_play(my_c.weight):
			if wanted_card.is_purple_craft() and bot_purple_cnt >= 3 and not my_c.is_purple_craft():
				continue
			give_card = my_c
			break
	if give_card == null:
		for my_c2 in bot_hand:
			if not my_c2.is_trade_locked:
				if wanted_card.is_purple_craft() and bot_purple_cnt >= 3 and not my_c2.is_purple_craft():
					continue
				give_card = my_c2
				break
	if give_card != null:
		engine.swap_with_teammate(bot_id, give_card.id, wanted_card.id)

static func make_bot_move(engine: GameEngine, bot_id: int) -> void:
	if engine == null or engine.is_game_over:
		return
	var current = engine.get_current_player()
	if current.is_empty() or current["id"] != bot_id:
		return

	# Natural pacing matching playtested bot_move() timing
	var delay := randf_range(1.2, 2.0)
	await Engine.get_main_loop().create_timer(delay).timeout
	if engine == null or engine.is_game_over:
		return

	current = engine.get_current_player()
	if current.is_empty() or current["id"] != bot_id:
		return
	if not engine.pending_trade.is_empty():
		return

	if engine.opening_draft_active:
		return

	# 0. Complete pending Supercard craft choice if active (including Ghost!)
	if not engine.pending_craft_choice.is_empty():
		if int(engine.pending_craft_choice.get("player_id", 0)) == bot_id:
			var options: Array = engine.pending_craft_choice.get("options", [])
			var best_w: int = CardCatalog.W_CHANGE_HANDS
			if CardCatalog.W_PLUS8 in options:
				best_w = CardCatalog.W_PLUS8
			elif CardCatalog.W_CARD_DROP in options and CardCatalog.W_COLOR_STACK in options:
				best_w = CardCatalog.W_CARD_DROP if randf() < 0.55 else CardCatalog.W_COLOR_STACK
			elif CardCatalog.W_CARD_DROP in options:
				best_w = CardCatalog.W_CARD_DROP
			elif CardCatalog.W_COLOR_STACK in options:
				best_w = CardCatalog.W_COLOR_STACK
			engine.choose_crafted_card(bot_id, best_w)
		return

	# 2v2 Ghost turn
	if engine.team_2v2_active and engine.is_ghost_player(bot_id):
		_handle_2v2_ghost_turn(engine, bot_id, current)
		return

	var bot_hand: Array = current["hand"]

	if engine.team_2v2_active:
		_maybe_2v2_choose_pile(engine, bot_id, bot_hand)
		Team2v2Rules.sync_active_pile_view(engine)
		if engine.pending_penalty_type == 0:
			var act_idx: int = engine.get_effective_pile_idx(bot_id)
			if engine.team_piles.size() >= 2 and bool(engine.team_piles[act_idx].get("blocked", false)):
				engine.skip_blocked_pile(bot_id)
				return
			_maybe_2v2_swap_teammate(engine, bot_id, bot_hand)
			bot_hand = current["hand"]

	var allow_escalation: bool = engine.settings == null or engine.settings.enable_penalty_escalation

	# 1. Handle active +2 penalty (counter with allowed penalty cards)
	if engine.pending_penalty_type == CardCatalog.W_PLUS2:
		if engine.plus_two_taken_this_penalty == 0:
			for wanted_w in [CardCatalog.W_PLUS2, CardCatalog.W_PLUS4, CardCatalog.W_PLUS8]:
				if not CardCatalog.can_counter_penalty(engine.pending_penalty_type, wanted_w, allow_escalation):
					continue
				for c in bot_hand:
					if c.weight == wanted_w:
						_play_chosen_card(engine, bot_id, bot_hand, c)
						return
		if not engine.settings.enable_open_market:
			engine.draw_market_card(bot_id, 0)
			return
		var guard := 0
		while engine.pending_penalty_type == CardCatalog.W_PLUS2 and engine.table_cards.size() > 0 and guard < 20:
			guard += 1
			var pen_purple_cnt: int = GameEngine.count_purple_in_hand(current)
			var pen_idx: int = -1
			for ti in range(engine.table_cards.size()):
				if not engine.table_cards[ti].is_purple_craft() or pen_purple_cnt < 3:
					pen_idx = ti
					break
			if pen_idx == -1:
				break
			var res = engine.draw_market_card(bot_id, pen_idx)
			if res.get("penalty_cleared", false) or not res.get("success", false):
				break
		return

	# 2. Handle active +4 penalty (counter with allowed penalty cards)
	if engine.pending_penalty_type == CardCatalog.W_PLUS4:
		if engine.plus_two_taken_this_penalty == 0:
			for wanted_w in [CardCatalog.W_PLUS4, CardCatalog.W_PLUS8]:
				if not CardCatalog.can_counter_penalty(engine.pending_penalty_type, wanted_w, allow_escalation):
					continue
				for c in bot_hand:
					if c.weight == wanted_w:
						_play_chosen_card(engine, bot_id, bot_hand, c)
						return
		engine.draw_market_card(bot_id, 0)
		return

	# 3. Handle active +8 penalty (counter with +8 only)
	if engine.pending_penalty_type == CardCatalog.W_PLUS8:
		if engine.plus_two_taken_this_penalty == 0:
			for c in bot_hand:
				if CardCatalog.can_counter_penalty(engine.pending_penalty_type, c.weight, allow_escalation):
					_play_chosen_card(engine, bot_id, bot_hand, c)
					return
		engine.draw_market_card(bot_id, 0)
		return

	# 4. Try playing from hand (save +4 for 1-card next player; defer Change Hands if bot has fewer cards)
	var fallback_change_card: Card = null
	var fallback_plus4_card: Card = null
	var hold_plus4: bool = _should_hold_plus4(engine, bot_id, bot_hand)
	for c in bot_hand:
		var check = engine.can_play_card(bot_id, c)
		if not check["can"]:
			continue
		if c.weight == CardCatalog.W_PLUS4 and hold_plus4:
			if fallback_plus4_card == null:
				fallback_plus4_card = c
			continue
		if c.weight == CardCatalog.W_CHANGE_HANDS and bot_hand.size() > 1:
			var best_target: Dictionary = _pick_change_hands_target(engine, bot_id)
			var opp_cards: int = best_target.get("hand", []).size()
			if best_target.is_empty() or opp_cards >= bot_hand.size():
				if fallback_change_card == null:
					fallback_change_card = c
				continue
		_play_chosen_card(engine, bot_id, bot_hand, c)
		return

	if fallback_change_card != null:
		_play_chosen_card(engine, bot_id, bot_hand, fallback_change_card)
		return
	if fallback_plus4_card != null and engine.is_score_rush():
		_play_chosen_card(engine, bot_id, bot_hand, fallback_plus4_card)
		return

	# 5. Try playing directly from open market (prefer non-+4 cards unless saving +4 condition is false)
	if engine.settings.enable_open_market:
		var bot_purple_cnt: int = GameEngine.count_purple_in_hand(current)
		var fallback_market_p4_idx: int = -1
		for i in range(engine.table_cards.size()):
			var tc: Card = engine.table_cards[i]
			if tc.is_purple_craft() and bot_purple_cnt >= 3:
				continue
			var check = engine.can_play_card(bot_id, tc)
			if check["can"]:
				if tc.weight == CardCatalog.W_PLUS4 and hold_plus4:
					if fallback_market_p4_idx == -1:
						fallback_market_p4_idx = i
					continue
				var take_res = engine.draw_market_card(bot_id, i)
				if take_res.get("success", false):
					_play_chosen_card(engine, bot_id, bot_hand, tc)
					return
		if fallback_market_p4_idx >= 0 and not hold_plus4:
			var tc_p4: Card = engine.table_cards[fallback_market_p4_idx]
			var take_res_p4 = engine.draw_market_card(bot_id, fallback_market_p4_idx)
			if take_res_p4.get("success", false):
				_play_chosen_card(engine, bot_id, bot_hand, tc_p4)
				return

		# 6. No playable card: take first eligible open market card and pass
		var fallback_idx: int = -1
		for i in range(engine.table_cards.size()):
			var tc2: Card = engine.table_cards[i]
			if tc2.is_purple_craft() and bot_purple_cnt >= 3:
				continue
			fallback_idx = i
			break
		if fallback_idx >= 0:
			var take_res = engine.draw_market_card(bot_id, fallback_idx)
			if take_res.get("success", false):
				engine.pass_turn(bot_id)
		return

	# Closed-deck fallback
	var take_deck = engine.draw_market_card(bot_id, 0)
	if take_deck.get("success", false) and engine.taken_from_table_this_turn != null:
		var drawn: Card = engine.taken_from_table_this_turn
		if engine.can_play_card(bot_id, drawn)["can"]:
			_play_chosen_card(engine, bot_id, bot_hand, drawn)
		else:
			engine.pass_turn(bot_id)
