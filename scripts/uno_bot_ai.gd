class_name UnoBotAI
extends RefCounted

static func make_bot_move(engine: GameEngine, bot_id: int) -> void:
	var current = engine.get_current_player()
	if current.is_empty() or current["id"] != bot_id:
		return
	
	# Small delay simulation
	await Engine.get_main_loop().create_timer(1.0).timeout
	if engine.is_game_over:
		return
		
	var bot_hand = current["hand"]
	
	# 1. Handle active penalty
	if engine.pending_penalty_type == 13:
		# Try to stack +2 if stacking enabled
		if engine.settings.enable_stacking:
			for c in bot_hand:
				if c.weight == 13:
					engine.play_card(bot_id, c.id)
					return
		# Otherwise take penalty from market
		for i in range(engine.table_cards.size()):
			var res = engine.draw_market_card(bot_id, i)
			if res.get("penalty_cleared", false) or res.get("success", false):
				break
		return

	if engine.pending_penalty_type == 14:
		if engine.settings.enable_stacking:
			for c in bot_hand:
				if c.weight == 14:
					engine.play_card(bot_id, c.id, 1)
					return
		for i in range(engine.table_cards.size()):
			var res = engine.draw_market_card(bot_id, i)
			if res.get("penalty_cleared", false):
				break
		return

	# 2. Try playing from hand
	for c in bot_hand:
		var check = engine.can_play_card(bot_id, c)
		if check["can"]:
			var chosen_color = 1
			if c.weight == 12 or c.weight == 14:
				# Pick color of most common card in hand or red (1)
				chosen_color = randi() % 4 + 1
			engine.play_card(bot_id, c.id, chosen_color)
			return

	# 3. Try playing from table market
	for i in range(engine.table_cards.size()):
		var tc = engine.table_cards[i]
		var check = engine.can_play_card(bot_id, tc)
		if check["can"]:
			# First take the card into hand
			var take_res = engine.draw_market_card(bot_id, i)
			if take_res.get("success", false):
				# Immediately play it
				var chosen_color = 1
				if tc.weight == 12 or tc.weight == 14:
					chosen_color = randi() % 4 + 1
				engine.play_card(bot_id, tc.id, chosen_color)
				return

	# 4. If no playable card, take open market card (first slot)
	if engine.table_cards.size() > 0:
		engine.draw_market_card(bot_id, 0)
		engine.pass_turn(bot_id)
