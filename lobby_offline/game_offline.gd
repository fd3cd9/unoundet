extends Node2D

const MY_PLAYER_ID := 1

@onready var opponents_box: HBoxContainer = $OpponentsBox
@onready var hand_container: HBoxContainer = $Containers/ScrollContainer/HandContainer
@onready var table_container: VBoxContainer = $Containers/TableContainer
@onready var scroll_history: ScrollContainer = $Containers/ScrollHistory
@onready var history_container: HBoxContainer = $Containers/ScrollHistory/HistoryContainer
@onready var current_card_panel: Panel = $CurrentCard
@onready var turn_panel: Panel = $Turn
@onready var turn_label: Label = $Turn/Turn_is
@onready var status_label: Label = $StatusLabel

@onready var pass_button: Button = $Buttons/PassButton
@onready var uno_button: Button = $Buttons/UnoButton
@onready var trade_button: Button = $Buttons/TradeButton
@onready var back_button: Button = $BackButton

@onready var color_picker: Control = $ColorPicker
@onready var trade_offer_panel: PanelContainer = $TradeOfferPanel
@onready var trade_offer_targets: HBoxContainer = $TradeOfferPanel/Margin/VBox/TargetsBox
@onready var trade_offer_cards: HBoxContainer = $TradeOfferPanel/Margin/VBox/CardsScroll/CardsBox

@onready var incoming_trade_panel: PanelContainer = $IncomingTradePanel
@onready var incoming_trade_title: Label = $IncomingTradePanel/Margin/VBox/TitleLabel
@onready var incoming_trade_cards: HBoxContainer = $IncomingTradePanel/Margin/VBox/CardsScroll/CardsBox

var engine: GameEngine
var _pending_wild_card_id: String = ""
var _selected_trade_target_id: int = 0
var _selected_trade_card_id: String = ""
var _selected_incoming_card_id: String = ""
var _bot_busy: bool = false
var _direction_indicator: DirectionIndicator = null
var _last_played_card_id: String = ""
var _last_sound_turn_pid: int = -1
var _has_received_first_turn_state: bool = false

func _ready() -> void:
	$ColorPicker/RedButton.pressed.connect(func(): _on_color_chosen(1))
	$ColorPicker/BlueButton.pressed.connect(func(): _on_color_chosen(2))
	$ColorPicker/GreenButton.pressed.connect(func(): _on_color_chosen(3))
	$ColorPicker/YellowButton.pressed.connect(func(): _on_color_chosen(4))
	pass_button.pressed.connect(_on_pass_pressed)
	uno_button.pressed.connect(_on_uno_pressed)
	trade_button.pressed.connect(_on_trade_pressed)
	back_button.pressed.connect(_on_back_pressed)

	color_picker.visible = false
	color_picker.z_index = 20
	trade_offer_panel.visible = false
	incoming_trade_panel.visible = false
	current_card_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())

	# Rotating Direction Flow Indicator around central card
	_direction_indicator = DirectionIndicator.new()
	_direction_indicator.name = "DirectionIndicator"
	_direction_indicator.custom_minimum_size = Vector2(484, 484)
	_direction_indicator.size = Vector2(484, 484)
	_direction_indicator.position = Vector2(800.0 + (314.0 - 484.0) * 0.5, 250.0 + (434.0 - 484.0) * 0.5)
	_direction_indicator.z_index = 0
	add_child(_direction_indicator)
	move_child(_direction_indicator, current_card_panel.get_index())

	engine = GameEngine.new(Network.room_settings)
	engine.state_changed.connect(_on_state_changed)
	engine.game_over.connect(_on_game_over)
	engine.trade_requested.connect(_on_trade_requested)

	var player_list := [{"id": MY_PLAYER_ID, "name": Network.my_nickname if Network.my_nickname != "" else "You", "is_bot": false}]
	var bot_count := clampi(Network.offline_bot_count, 1, 3)
	for i in range(1, bot_count + 1):
		player_list.append({"id": 100 + i, "name": "Bot %d" % i, "is_bot": true})

	engine.setup_game(player_list)

func _on_state_changed() -> void:
	_refresh_ui()
	_trigger_bot_if_needed()

func _trigger_bot_if_needed() -> void:
	if _bot_busy or engine == null or engine.is_game_over:
		return

	if not engine.pending_trade.is_empty():
		var target_id: int = int(engine.pending_trade.get("to_id", 0))
		var target := engine.find_player(target_id)
		if not target.is_empty() and target["is_bot"]:
			_bot_busy = true
			await UnoBotAI.handle_pending_trade(engine, target_id)
			_bot_busy = false
			_trigger_bot_if_needed()
		return

	var cur := engine.get_current_player()
	if not cur.is_empty() and cur["is_bot"]:
		_bot_busy = true
		await UnoBotAI.make_bot_move(engine, cur["id"])
		_bot_busy = false
		_trigger_bot_if_needed()

func _on_trade_requested(_from_id: int, _to_id: int) -> void:
	_refresh_ui()

func _on_game_over(results: Array) -> void:
	Network.last_game_results = results
	Network.last_game_was_online = false
	await get_tree().create_timer(0.8).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://lobby_offline/game_end_offline.tscn")

func _create_card_visual(card: Card, min_size: Vector2, font_sz: int) -> Control:
	return CardVisualFactory.create_card_visual(card, min_size, font_sz)

func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _refresh_ui() -> void:
	if engine == null:
		return

	var cur: Dictionary = engine.get_current_player()
	var my_turn: bool = (not cur.is_empty() and cur["id"] == MY_PLAYER_ID and not engine.is_game_over)
	var me: Dictionary = engine.find_player(MY_PLAYER_ID)

	var cur_pid: int = int(cur.get("id", 0)) if not cur.is_empty() else 0
	if not engine.is_game_over and cur_pid > 0:
		if not _has_received_first_turn_state:
			_has_received_first_turn_state = true
			_last_sound_turn_pid = cur_pid
			if cur_pid == MY_PLAYER_ID:
				AppOverlay.play_turn_sound(true)
		elif cur_pid != _last_sound_turn_pid:
			_last_sound_turn_pid = cur_pid
			AppOverlay.play_turn_sound(cur_pid == MY_PLAYER_ID)

	# Update rotating flow indicator
	if _direction_indicator != null:
		_direction_indicator.set_direction(engine.direction)

	# Turn & status header (HTML5-safe ASCII + glowing yellow Turn panel)
	var dir_txt: String = "CW >>" if engine.direction == 1 else "<< CCW"
	var pen_txt: String = ""
	if engine.pending_penalty_type == 13:
		pen_txt = "\nPenalty: +%d (%d/%d)" % [engine.stacked_penalty_count, engine.plus_two_taken_this_penalty, engine.stacked_penalty_count]
	elif engine.pending_penalty_type == 14:
		pen_txt = "\nPenalty: +%d" % engine.stacked_penalty_count

	var turn_sb := StyleBoxFlat.new()
	if my_turn:
		turn_sb.bg_color = Color(0.24, 0.21, 0.08, 0.95)
		turn_sb.border_color = Color(1.0, 0.85, 0.18, 1.0)
		turn_sb.set_border_width_all(5)
		turn_sb.set_corner_radius_all(12)
		turn_label.text = ">> YOUR TURN! <<\n(%s)%s" % [dir_txt, pen_txt]
		turn_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.2))
	else:
		turn_sb.bg_color = Color(0.12, 0.14, 0.18, 0.85)
		turn_sb.border_color = Color(0.25, 0.28, 0.35, 0.7)
		turn_sb.set_border_width_all(2)
		turn_sb.set_corner_radius_all(12)
		turn_label.text = "%s\n(%s)%s" % [cur.get("name", "-"), dir_txt, pen_txt]
		turn_label.add_theme_color_override("font_color", Color.WHITE)
	turn_panel.add_theme_stylebox_override("panel", turn_sb)
	status_label.text = engine.last_event_text

	# Opponents with active glowing border
	_clear_children(opponents_box)
	for p in engine.players:
		if p["id"] == MY_PLAYER_ID:
			continue
		var is_turn: bool = (not cur.is_empty() and cur["id"] == p["id"])
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(300, 120)

		var sb := StyleBoxFlat.new()
		if is_turn:
			sb.bg_color = Color(0.24, 0.21, 0.08, 0.95)
			sb.border_color = Color(1.0, 0.85, 0.18, 1.0)
			sb.set_border_width_all(5)
			sb.set_corner_radius_all(12)
		else:
			sb.bg_color = Color(0.12, 0.14, 0.18, 0.85)
			sb.border_color = Color(0.25, 0.28, 0.35, 0.7)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(12)
		panel.add_theme_stylebox_override("panel", sb)

		var lbl := Label.new()
		var rank_str: String = " (#%d)" % p["finished_rank"] if p["finished_rank"] > 0 else ""
		var active_str: String = " [TURN]" if is_turn else ""
		var uno_str: String = " UNO!" if (p["hand"].size() == 1 and p["finished_rank"] == 0) else ""
		lbl.text = "%s%s%s\nCards: %d%s" % [p["name"], active_str, rank_str, p["hand"].size(), uno_str]
		lbl.add_theme_font_size_override("font_size", 24)
		if is_turn:
			lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(lbl)
		opponents_box.add_child(panel)

	# Current card with physical slam/bounce animation when changed (300x420 = 5:7)
	_clear_children(current_card_panel)
	if engine.current_card != null:
		var is_new: bool = (engine.current_card.id != _last_played_card_id)
		_last_played_card_id = engine.current_card.id
		var cc := _create_card_visual(engine.current_card, Vector2(300, 420), 52)
		cc.set_anchors_preset(Control.PRESET_FULL_RECT)
		current_card_panel.add_child(cc)
		if is_new:
			cc.pivot_offset = Vector2(150, 210)
			cc.scale = Vector2(1.28, 1.28)
			cc.rotation = randf_range(-0.1, 0.1)
			cc.modulate = Color(1.3, 1.3, 1.3, 0.75)
			var tw := create_tween()
			tw.tween_property(cc, "scale", Vector2(1.0, 1.0), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(cc, "rotation", randf_range(-0.03, 0.03), 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(cc, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.2)

	# History (newest played card added on the left, pushing older cards to the right)
	_clear_children(history_container)
	var hist_end: int = engine.played_cards.size() - 2
	var hist_start: int = maxi(0, engine.played_cards.size() - 11)
	for i in range(hist_end, hist_start - 1, -1):
		var hc := _create_card_visual(engine.played_cards[i], Vector2(115, 161), 24)
		hc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		history_container.add_child(hc)
	scroll_history.scroll_horizontal = 0

	# Open Market or Draw Deck
	_clear_children(table_container)
	if engine.settings.enable_open_market:
		for i in range(engine.table_cards.size()):
			var tc: Card = engine.table_cards[i]
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(135, 189)
			btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			btn.flat = true
			btn.focus_mode = Control.FOCUS_NONE
			var sb_empty := StyleBoxEmpty.new()
			btn.add_theme_stylebox_override("normal", sb_empty)
			btn.add_theme_stylebox_override("hover", sb_empty)
			btn.add_theme_stylebox_override("pressed", sb_empty)
			btn.add_theme_stylebox_override("disabled", sb_empty)
			btn.add_theme_stylebox_override("focus", sb_empty)
			btn.add_theme_stylebox_override("hover_pressed", sb_empty)
			var card_vis := _create_card_visual(tc, Vector2(135, 189), 30)
			card_vis.set_anchors_preset(Control.PRESET_FULL_RECT)
			card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(card_vis)
			btn.disabled = not (my_turn and engine.pending_trade.is_empty() and (engine.taken_from_table_this_turn == null or engine.pending_penalty_type != 0))
			btn.pressed.connect(_on_market_clicked.bind(i))
			table_container.add_child(btn)
	else:
		var deck_btn := Button.new()
		deck_btn.custom_minimum_size = Vector2(150, 210)
		deck_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		deck_btn.add_theme_font_size_override("font_size", 26)
		deck_btn.text = "Draw\nDeck"
		deck_btn.disabled = not (my_turn and engine.pending_trade.is_empty() and (engine.taken_from_table_this_turn == null or engine.pending_penalty_type != 0))
		deck_btn.pressed.connect(_on_market_clicked.bind(0))
		table_container.add_child(deck_btn)

	# Hand
	_clear_children(hand_container)
	if not me.is_empty():
		for c in me["hand"]:
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(180, 252)
			btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			btn.flat = true
			btn.focus_mode = Control.FOCUS_NONE
			var sb_empty := StyleBoxEmpty.new()
			btn.add_theme_stylebox_override("normal", sb_empty)
			btn.add_theme_stylebox_override("hover", sb_empty)
			btn.add_theme_stylebox_override("pressed", sb_empty)
			btn.add_theme_stylebox_override("disabled", sb_empty)
			btn.add_theme_stylebox_override("focus", sb_empty)
			btn.add_theme_stylebox_override("hover_pressed", sb_empty)
			var card_vis := _create_card_visual(c, Vector2(180, 252), 38)
			card_vis.set_anchors_preset(Control.PRESET_FULL_RECT)
			card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(card_vis)
			var can_play: bool = bool(engine.can_play_card(MY_PLAYER_ID, c).get("can", false))
			btn.disabled = not can_play
			btn.modulate = Color(1, 1, 1, 1) if can_play else Color(0.65, 0.65, 0.65, 0.9)
			btn.pressed.connect(_on_hand_card_clicked.bind(c.id))
			hand_container.add_child(btn)

	# Action buttons
	pass_button.visible = my_turn and engine.taken_from_table_this_turn != null and engine.pending_penalty_type == 0
	var show_uno: bool = (not me.is_empty() and int(me["finished_rank"]) == 0 and me["hand"].size() == 2 and my_turn and not engine.uno_called.get(MY_PLAYER_ID, false))
	uno_button.visible = show_uno
	trade_button.visible = my_turn and engine.taken_from_table_this_turn == null and engine.pending_penalty_type == 0 and engine.pending_trade.is_empty() and engine.can_offer_any_trade(MY_PLAYER_ID)

	if not my_turn:
		color_picker.visible = false
		_pending_wild_card_id = ""
		trade_offer_panel.visible = false

	# Incoming Trade Modal
	if not engine.pending_trade.is_empty() and int(engine.pending_trade.get("to_id", 0)) == MY_PLAYER_ID:
		_show_incoming_trade_modal()
	else:
		incoming_trade_panel.visible = false

func _on_hand_card_clicked(card_id: String) -> void:
	var card := engine.get_card_by_id(MY_PLAYER_ID, card_id)
	if card == null:
		return
	if card.weight == 12 or card.weight == 14:
		_pending_wild_card_id = card_id
		color_picker.visible = true
		return
	var res := engine.play_card(MY_PLAYER_ID, card_id)
	if not res.get("success", false):
		status_label.text = str(res.get("reason", ""))

func _on_color_chosen(clr: int) -> void:
	color_picker.visible = false
	if _pending_wild_card_id != "":
		var cid := _pending_wild_card_id
		_pending_wild_card_id = ""
		var res := engine.play_card(MY_PLAYER_ID, cid, clr)
		if not res.get("success", false):
			status_label.text = str(res.get("reason", ""))

func _on_market_clicked(idx: int) -> void:
	var res := engine.draw_market_card(MY_PLAYER_ID, idx)
	if not res.get("success", false):
		status_label.text = str(res.get("reason", ""))

func _on_pass_pressed() -> void:
	var res := engine.pass_turn(MY_PLAYER_ID)
	if not res.get("success", false):
		status_label.text = str(res.get("reason", ""))

func _on_uno_pressed() -> void:
	engine.call_uno(MY_PLAYER_ID)

func _build_trade_card_button(c: Card, is_incoming: bool) -> Button:
	var cbtn := Button.new()
	cbtn.custom_minimum_size = Vector2(150, 202)
	cbtn.focus_mode = Control.FOCUS_NONE
	cbtn.mouse_filter = Control.MOUSE_FILTER_STOP
	cbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cbtn.set_meta("card_id", c.id)

	var cv := _create_card_visual(c, Vector2(130, 182), 26)
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.offset_left = 10
	cv.offset_top = 10
	cv.offset_right = -10
	cv.offset_bottom = -10
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cbtn.add_child(cv)

	if is_incoming:
		cbtn.pressed.connect(_on_incoming_trade_card_clicked.bind(c.id))
	else:
		cbtn.pressed.connect(_on_trade_offer_card_clicked.bind(c.id))
	return cbtn

func _apply_selection_style(btn: Button, selected: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.95, 0.78, 0.12, 1.0) if selected else Color(0.18, 0.2, 0.25, 1.0)
	sb.border_color = Color(1.0, 0.92, 0.35, 1.0) if selected else Color(0.35, 0.38, 0.45, 1.0)
	sb.set_border_width_all(5 if selected else 2)
	sb.set_corner_radius_all(10)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.modulate = Color(1.08, 1.08, 1.08, 1.0) if selected else Color(0.75, 0.75, 0.75, 0.92)

func _refresh_trade_offer_selection() -> void:
	for sibling in trade_offer_targets.get_children():
		if sibling is Button:
			var tid := int(sibling.get_meta("target_id", 0))
			_apply_selection_style(sibling, tid == _selected_trade_target_id)
	for sibling in trade_offer_cards.get_children():
		if sibling is Button:
			var cid := str(sibling.get_meta("card_id", ""))
			_apply_selection_style(sibling, cid == _selected_trade_card_id)

func _refresh_incoming_trade_selection() -> void:
	for sibling in incoming_trade_cards.get_children():
		if sibling is Button:
			var cid := str(sibling.get_meta("card_id", ""))
			_apply_selection_style(sibling, cid == _selected_incoming_card_id)

func _on_trade_target_clicked(target_id: int) -> void:
	_selected_trade_target_id = target_id
	_refresh_trade_offer_selection()

func _on_trade_offer_card_clicked(card_id: String) -> void:
	_selected_trade_card_id = card_id
	_refresh_trade_offer_selection()

func _on_incoming_trade_card_clicked(card_id: String) -> void:
	_selected_incoming_card_id = card_id
	_refresh_incoming_trade_selection()

func _on_trade_pressed() -> void:
	var me := engine.find_player(MY_PLAYER_ID)
	if me.is_empty():
		return
	_selected_trade_target_id = 0
	_selected_trade_card_id = ""
	_clear_children(trade_offer_targets)
	_clear_children(trade_offer_cards)

	for p in engine.players:
		var pid: int = int(p["id"])
		if not engine.can_offer_trade_to(MY_PLAYER_ID, pid):
			continue
		var tbtn := Button.new()
		tbtn.text = "%s (%d)" % [p["name"], p["hand"].size()]
		tbtn.custom_minimum_size = Vector2(200, 64)
		tbtn.add_theme_font_size_override("font_size", 24)
		tbtn.focus_mode = Control.FOCUS_NONE
		tbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tbtn.set_meta("target_id", pid)
		if _selected_trade_target_id == 0:
			_selected_trade_target_id = pid
		tbtn.pressed.connect(_on_trade_target_clicked.bind(pid))
		trade_offer_targets.add_child(tbtn)

	for c in me["hand"]:
		if c.is_trade_locked:
			continue
		if _selected_trade_card_id == "":
			_selected_trade_card_id = c.id
		trade_offer_cards.add_child(_build_trade_card_button(c, false))

	if _selected_trade_card_id == "":
		var empty_lbl := Label.new()
		empty_lbl.text = "No unlocked cards available to trade."
		trade_offer_cards.add_child(empty_lbl)

	_refresh_trade_offer_selection()
	trade_offer_panel.visible = true

func _on_send_trade_offer_pressed() -> void:
	trade_offer_panel.visible = false
	if _selected_trade_target_id == 0 or _selected_trade_card_id == "":
		status_label.text = "Select both an opponent and an unlocked card."
		return
	var res := engine.request_trade(MY_PLAYER_ID, _selected_trade_target_id, _selected_trade_card_id)
	if not res.get("success", false):
		status_label.text = str(res.get("reason", ""))

func _on_cancel_trade_offer_pressed() -> void:
	trade_offer_panel.visible = false

func _show_incoming_trade_modal() -> void:
	var from_id: int = int(engine.pending_trade.get("from_id", 0))
	var sender := engine.find_player(from_id)
	var me := engine.find_player(MY_PLAYER_ID)
	incoming_trade_title.text = "%s offers a Blind Trade! Pick a card to swap:" % sender.get("name", "Opponent")
	var prev_selected := _selected_incoming_card_id if incoming_trade_panel.visible else ""
	_clear_children(incoming_trade_cards)
	_selected_incoming_card_id = ""
	for c in me["hand"]:
		if c.is_trade_locked:
			continue
		if _selected_incoming_card_id == "" or c.id == prev_selected:
			_selected_incoming_card_id = c.id
		incoming_trade_cards.add_child(_build_trade_card_button(c, true))
	_refresh_incoming_trade_selection()
	incoming_trade_panel.visible = true

func _on_accept_trade_pressed() -> void:
	incoming_trade_panel.visible = false
	if _selected_incoming_card_id != "":
		engine.respond_trade(MY_PLAYER_ID, true, _selected_incoming_card_id)

func _on_decline_trade_pressed() -> void:
	incoming_trade_panel.visible = false
	engine.respond_trade(MY_PLAYER_ID, false)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://menu.tscn")
