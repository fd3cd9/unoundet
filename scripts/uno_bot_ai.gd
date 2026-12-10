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

	var unlocked := []
	for c in bot["hand"]:
		if not c.is_trade_locked:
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

	var bot_hand: Array = current["hand"]

	# 1. Handle active +2 penalty
	if engine.pending_penalty_type == 13:
		if engine.plus_two_taken_this_penalty == 0:
			for c in bot_hand:
				if c.weight == 13:
					if bot_hand.size() == 2:
						engine.call_uno(bot_id)
					engine.play_card(bot_id, c.id)
					return
		if not engine.settings.enable_open_market:
			engine.draw_market_card(bot_id, 0)
			return
		var guard := 0
		while engine.pending_penalty_type == 13 and engine.table_cards.size() > 0 and guard < 20:
			guard += 1
			var res = engine.draw_market_card(bot_id, 0)
			if res.get("penalty_cleared", false) or not res.get("success", false):
				break
		return

	# 2. Handle active +4 penalty
	if engine.pending_penalty_type == 14:
		if engine.plus_two_taken_this_penalty == 0:
			for c in bot_hand:
				if c.weight == 14:
					if bot_hand.size() == 2:
						engine.call_uno(bot_id)
					engine.play_card(bot_id, c.id, _pick_best_color(bot_hand))
					return
		engine.draw_market_card(bot_id, 0)
		return

	# 3. Try playing from hand
	for c in bot_hand:
		var check = engine.can_play_card(bot_id, c)
		if check["can"]:
			if bot_hand.size() == 2:
				engine.call_uno(bot_id)
			var chosen_color := 1
			if c.weight == 12 or c.weight == 14:
				var remaining := []
				for other in bot_hand:
					if other.id != c.id:
						remaining.append(other)
				chosen_color = _pick_best_color(remaining)
			engine.play_card(bot_id, c.id, chosen_color)
			return

	# 4. Try playing directly from open market
	if engine.settings.enable_open_market:
		for i in range(engine.table_cards.size()):
			var tc: Card = engine.table_cards[i]
			var check = engine.can_play_card(bot_id, tc)
			if check["can"]:
				var take_res = engine.draw_market_card(bot_id, i)
				if take_res.get("success", false):
					if bot_hand.size() == 2:
						engine.call_uno(bot_id)
					var chosen_color := 1
					if tc.weight == 12 or tc.weight == 14:
						chosen_color = _pick_best_color(bot_hand)
					engine.play_card(bot_id, tc.id, chosen_color)
					return

		# 5. No playable card: take first open market card and pass
		if engine.table_cards.size() > 0:
			var take_res = engine.draw_market_card(bot_id, 0)
			if take_res.get("success", false):
				engine.pass_turn(bot_id)
		return

	# Closed-deck fallback
	var take_deck = engine.draw_market_card(bot_id, 0)
	if take_deck.get("success", false) and engine.taken_from_table_this_turn != null:
		var drawn: Card = engine.taken_from_table_this_turn
		if engine.can_play_card(bot_id, drawn)["can"]:
			if bot_hand.size() == 2:
				engine.call_uno(bot_id)
			var clr := _pick_best_color(bot_hand) if (drawn.weight == 12 or drawn.weight == 14) else 1
			engine.play_card(bot_id, drawn.id, clr)
		else:
			engine.pass_turn(bot_id)
