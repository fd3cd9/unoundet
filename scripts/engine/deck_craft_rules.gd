class_name DeckCraftRules
extends RefCounted

static func create_deck(engine: GameEngine) -> void:
	engine.deck.clear()
	for clr in CardCatalog.STANDARD_COLORS:
		engine.deck.append(Card.new(clr, 0))
		for _repeat in range(2):
			for num in range(1, 10):
				engine.deck.append(Card.new(clr, num))
			engine.deck.append(Card.new(clr, CardCatalog.W_REVERSE))
			engine.deck.append(Card.new(clr, CardCatalog.W_BLOCK))
			engine.deck.append(Card.new(clr, CardCatalog.W_PLUS2))
	for _i in range(4):
		engine.deck.append(Card.new(CardCatalog.CLR_WILD, CardCatalog.W_WILD))
		engine.deck.append(Card.new(CardCatalog.CLR_WILD, CardCatalog.W_PLUS4))

static func create_craft_deck(engine: GameEngine) -> void:
	engine.craft_deck.clear()
	for _repeat in range(2):
		for num in range(0, 10):
			engine.craft_deck.append(Card.new(CardCatalog.CLR_PURPLE, num))

static func shuffle_array(arr: Array) -> void:
	var n: int = arr.size()
	if n <= 1:
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for i in range(n - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		if i != j:
			var tmp = arr[i]
			arr[i] = arr[j]
			arr[j] = tmp

static func count_purple_in_hand(player_dict: Dictionary) -> int:
	if player_dict.is_empty():
		return 0
	var cnt: int = 0
	for c in player_dict.get("hand", []):
		if c != null and c.is_purple_craft():
			cnt += 1
	return cnt

static func draw_purple_card(engine: GameEngine) -> Card:
	if engine.craft_deck.is_empty() and engine.craft_discard.is_empty() and engine.played_cards.size() > 1:
		for i in range(engine.played_cards.size() - 2, -1, -1):
			if engine.played_cards[i].clr == CardCatalog.CLR_PURPLE:
				var salvaged: Card = engine.played_cards.pop_at(i)
				salvaged.is_trade_locked = false
				salvaged.played_by = ""
				engine.craft_discard.append(salvaged)
	if engine.craft_deck.is_empty() and not engine.craft_discard.is_empty():
		for c in engine.craft_discard:
			c.is_trade_locked = false
			c.played_by = ""
			engine.craft_deck.append(c)
		engine.craft_discard.clear()
		shuffle_array(engine.craft_deck)
	if engine.craft_deck.is_empty():
		return null
	return engine.craft_deck.pop_back()

static func draw_market_replacement(engine: GameEngine, allow_plus4: bool = true) -> Card:
	if engine.settings.enable_super_craft:
		engine.market_draw_counter += 1
		if engine.market_draw_counter % 8 == 0:
			var pc: Card = draw_purple_card(engine)
			if pc != null:
				# Ensure at most 1 purple card in open market: discard any existing purple card on table
				for j in range(engine.table_cards.size()):
					var existing: Card = engine.table_cards[j]
					if existing != null and existing.is_purple_craft():
						existing.is_trade_locked = false
						existing.played_by = ""
						engine.craft_discard.append(existing)
						engine.table_cards[j] = draw_from_deck(engine, allow_plus4)
				return pc
	return draw_from_deck(engine, allow_plus4)

static func reshuffle_discard_into_deck(engine: GameEngine) -> bool:
	var keep_cards: Array = []
	if engine.team_2v2_active:
		keep_cards = Team2v2Rules.get_discard_keep_cards(engine)
		if engine.played_cards.size() <= keep_cards.size():
			return false
	else:
		if engine.played_cards.size() <= 1:
			return false
		keep_cards = [engine.played_cards.back()]

	var keep_ids: Dictionary = {}
	for kc in keep_cards:
		if kc != null:
			keep_ids[kc.id] = true

	var kept_out: Array = []
	for c in engine.played_cards:
		if keep_ids.has(c.id):
			kept_out.append(c)
			continue
		if c.clr == CardCatalog.CLR_PURPLE:
			c.is_trade_locked = false
			c.played_by = ""
			engine.craft_discard.append(c)
			continue
		if c.is_supercard():
			continue
		if c.weight == CardCatalog.W_WILD or c.weight == CardCatalog.W_PLUS4:
			c.clr = CardCatalog.CLR_WILD
		c.is_trade_locked = false
		c.played_by = ""
		engine.deck.append(c)
	engine.played_cards.clear()
	for kc in kept_out:
		engine.played_cards.append(kc)
	if engine.deck.is_empty():
		return false
	shuffle_array(engine.deck)
	return true

static func draw_from_deck(engine: GameEngine, allow_plus4: bool = true) -> Card:
	if allow_plus4:
		if engine.deck.is_empty():
			if not reshuffle_discard_into_deck(engine):
				return Card.new(randi_range(CardCatalog.CLR_RED, CardCatalog.CLR_YELLOW), randi_range(0, 9))
		var drawn: Card = engine.deck.pop_back()
		if drawn == null:
			drawn = Card.new(randi_range(CardCatalog.CLR_RED, CardCatalog.CLR_YELLOW), randi_range(0, 9))
		return drawn

	for i in range(engine.deck.size() - 1, -1, -1):
		if engine.deck[i].weight != CardCatalog.W_PLUS4:
			var picked: Card = engine.deck[i]
			engine.deck.remove_at(i)
			return picked

	if reshuffle_discard_into_deck(engine):
		for i in range(engine.deck.size() - 1, -1, -1):
			if engine.deck[i].weight != CardCatalog.W_PLUS4:
				var picked_after: Card = engine.deck[i]
				engine.deck.remove_at(i)
				return picked_after

	return Card.new(randi_range(CardCatalog.CLR_RED, CardCatalog.CLR_YELLOW), randi_range(0, 9))

static func _pick_initial_purple_card(engine: GameEngine, allow_draw_fallback: bool) -> Card:
	var picked_purple: Card = null
	for idx in range(engine.craft_deck.size() - 1, -1, -1):
		var w: int = engine.craft_deck[idx].weight
		if w >= 3 and w <= 6:
			picked_purple = engine.craft_deck[idx]
			engine.craft_deck.remove_at(idx)
			break
	if picked_purple == null and allow_draw_fallback:
		picked_purple = draw_purple_card(engine)
	if picked_purple == null:
		picked_purple = Card.new(CardCatalog.CLR_PURPLE, randi_range(3, 6))
	picked_purple.is_trade_locked = true
	return picked_purple

static func deal_hand_to_player(engine: GameEngine, p: Dictionary) -> void:
	if p.is_empty():
		return
	var allow_p4: bool = not engine.settings.enable_plus4_balance
	var normal_count: int = 6 if engine.settings.enable_super_craft else 7
	for _i in range(normal_count):
		p["hand"].append(draw_from_deck(engine, allow_p4))
	if engine.settings.enable_super_craft:
		p["hand"].append(_pick_initial_purple_card(engine, true))
		shuffle_array(engine.craft_deck)
	if not allow_p4:
		shuffle_array(engine.deck)

static func deal_initial_hands(engine: GameEngine) -> void:
	var allow_p4: bool = not engine.settings.enable_plus4_balance
	var normal_count: int = 6 if engine.settings.enable_super_craft else 7
	for _i in range(normal_count):
		for p in engine.players:
			p["hand"].append(draw_from_deck(engine, allow_p4))
	if engine.settings.enable_super_craft:
		for p in engine.players:
			p["hand"].append(_pick_initial_purple_card(engine, false))
		shuffle_array(engine.craft_deck)
	if not allow_p4:
		shuffle_array(engine.deck)

static func spawn_table_cards(engine: GameEngine) -> void:
	engine.table_cards.clear()
	if not engine.settings.enable_open_market:
		return
	var allow_p4: bool = not engine.settings.enable_plus4_balance
	for _i in range(3):
		engine.table_cards.append(draw_from_deck(engine, allow_p4))

static func refill_table_cards(engine: GameEngine, allow_plus4: bool = true) -> void:
	if not engine.settings.enable_open_market:
		return
	while engine.table_cards.size() < 3:
		engine.table_cards.append(draw_market_replacement(engine, allow_plus4))

static func set_start_card(engine: GameEngine) -> void:
	engine.current_card = null
	for i in range(engine.deck.size() - 1, -1, -1):
		if engine.deck[i].weight <= 9:
			engine.current_card = engine.deck[i]
			engine.deck.remove_at(i)
			break
	if engine.current_card == null:
		engine.current_card = draw_from_deck(engine)
	engine.played_cards.append(engine.current_card)
	engine.record_history_card(engine.current_card)

static func flush_player_craft_to_discard(engine: GameEngine, player_id: int) -> void:
	if not engine.player_craft_stacks.has(player_id):
		return
	var stack: Array = engine.player_craft_stacks[player_id]
	for c in stack:
		c.is_trade_locked = false
		c.played_by = ""
		engine.craft_discard.append(c)
	stack.clear()

static func flush_player_purple_hand_to_discard(engine: GameEngine, player_dict: Dictionary) -> void:
	if player_dict.is_empty():
		return
	var hand: Array = player_dict.get("hand", [])
	for i in range(hand.size() - 1, -1, -1):
		var c: Card = hand[i]
		if c.is_purple_craft():
			hand.remove_at(i)
			c.is_trade_locked = false
			c.played_by = ""
			engine.craft_discard.append(c)

static func choose_crafted_card(engine: GameEngine, player_id: int, super_weight: int) -> Dictionary:
	if engine.is_game_over:
		return {"success": false, "reason": "Game over"}
	if engine.pending_craft_choice.is_empty():
		return {"success": false, "reason": "No craft choice pending"}
	if int(engine.pending_craft_choice.get("player_id", 0)) != player_id:
		return {"success": false, "reason": "Not your craft choice"}
	var options: Array = engine.pending_craft_choice.get("options", [])
	var is_opt_unlocked: bool = false
	for opt in options:
		if int(opt) == super_weight:
			is_opt_unlocked = true
			break
	if not is_opt_unlocked:
		return {"success": false, "reason": "Craft tier not unlocked"}

	var p: Dictionary = engine.find_player(player_id)
	if p.is_empty():
		return {"success": false, "reason": "Player not found"}

	flush_player_craft_to_discard(engine, player_id)
	engine.pending_craft_choice.clear()

	var super_card := Card.new(CardCatalog.CLR_WILD, super_weight)
	p["hand"].append(super_card)
	engine.uno_called.erase(player_id)
	engine.log_event("%s crafted %s!" % [p["name"], CardCatalog.get_card_label(super_card)])
	engine.advance_turn(1)
	engine.notify_state_changed()
	return {"success": true, "card": super_card.id}

static func get_turns_until_next_purple(engine: GameEngine) -> int:
	if not engine.settings.enable_super_craft:
		return 0
	return 8 - (engine.market_draw_counter % 8)
