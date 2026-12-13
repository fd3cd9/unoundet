class_name UnoBotAI
extends RefCounted

static func _pick_best_color(hand: Array) -> int:
	var counts := {1: 0, 2: 0, 3: 0, 4: 0}
	for c in hand:
		if c.clr in [1, 2, 3, 4]:
			counts[c.clr] += 1
	var best_clr := 1
	var best_count := -1
	for clr in [1, 2, 3, 4]:
		if counts[clr] > best_count:
			best_count = counts[clr]
			best_clr = clr
	if best_count <= 0:
		return randi() % 4 + 1
	return best_clr

static func _pick_best_color_stack(hand: Array) -> int:
	var counts := {1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
	for c in hand:
		if c.clr in [1, 2, 3, 4, 5]:
			counts[c.clr] += 1
	var best_clr := 1
	var best_count := -1
	for clr in [1, 2, 3, 4, 5]:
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
	for p in engine.players:
		var pid: int = int(p.get("id", 0))
		if pid == bot_id or int(p.get("finished_rank", 0)) > 0:
			continue
		var sz: int = p.get("hand", []).size()
		if sz < best_count:
			best_count = sz
			best_player = p
	return best_player

static func _play_chosen_card(engine: GameEngine, bot_id: int, bot_hand: Array, card: Card) -> void:
	if bot_hand.size() == 2 and card.weight != 16:
		engine.call_uno(bot_id)
	var chosen_color: int = 1
	if card.weight == 16:
		chosen_color = _pick_best_color_stack(_remaining_hand(bot_hand, card.id))
	elif card.weight in [12, 14, 17]:
		chosen_color = _pick_best_color(_remaining_hand(bot_hand, card.id))
	var target_id: int = 0
	if card.weight == 15 and bot_hand.size() > 1:
		var target_p: Dictionary = _pick_change_hands_target(engine, bot_id)
		target_id = int(target_p.get("id", 0))
	engine.play_card(bot_id, card.id, chosen_color, target_id)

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

	# 0. Complete pending Supercard craft choice if active
	if not engine.pending_craft_choice.is_empty():
		if int(engine.pending_craft_choice.get("player_id", 0)) == bot_id:
			var options: Array = engine.pending_craft_choice.get("options", [])
			var best_w: int = 15
			for w in [17, 16, 15]:
				if w in options:
					best_w = w
					break
			engine.choose_crafted_card(bot_id, best_w)
		return

	var bot_hand: Array = current["hand"]

	# 1. Handle active +2 penalty (counter with +2, +4, or +8)
	if engine.pending_penalty_type == 13:
		if engine.plus_two_taken_this_penalty == 0:
			for wanted_w in [13, 14, 17]:
				for c in bot_hand:
					if c.weight == wanted_w:
						_play_chosen_card(engine, bot_id, bot_hand, c)
						return
		if not engine.settings.enable_open_market:
			engine.draw_market_card(bot_id, 0)
			return
		var guard := 0
		while engine.pending_penalty_type == 13 and engine.table_cards.size() > 0 and guard < 20:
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

	# 2. Handle active +4 penalty (counter with +4 or +8)
	if engine.pending_penalty_type == 14:
		if engine.plus_two_taken_this_penalty == 0:
			for wanted_w in [14, 17]:
				for c in bot_hand:
					if c.weight == wanted_w:
						_play_chosen_card(engine, bot_id, bot_hand, c)
						return
		engine.draw_market_card(bot_id, 0)
		return

	# 3. Handle active +8 penalty (counter with +8 only)
	if engine.pending_penalty_type == 17:
		if engine.plus_two_taken_this_penalty == 0:
			for c in bot_hand:
				if c.weight == 17:
					_play_chosen_card(engine, bot_id, bot_hand, c)
					return
		engine.draw_market_card(bot_id, 0)
		return

	# 4. Try playing from hand (defer Change Hands if bot has fewer cards than opponents and has other plays)
	var fallback_change_card: Card = null
	for c in bot_hand:
		var check = engine.can_play_card(bot_id, c)
		if not check["can"]:
			continue
		if c.weight == 15 and bot_hand.size() > 1:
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

	# 5. Try playing directly from open market
	if engine.settings.enable_open_market:
		var bot_purple_cnt: int = GameEngine.count_purple_in_hand(current)
		for i in range(engine.table_cards.size()):
			var tc: Card = engine.table_cards[i]
			if tc.is_purple_craft() and bot_purple_cnt >= 3:
				continue
			var check = engine.can_play_card(bot_id, tc)
			if check["can"]:
				var take_res = engine.draw_market_card(bot_id, i)
				if take_res.get("success", false):
					_play_chosen_card(engine, bot_id, bot_hand, tc)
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
