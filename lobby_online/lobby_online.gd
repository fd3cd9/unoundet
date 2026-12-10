extends Node2D

@onready var opponents_box: HBoxContainer = $OpponentsBox
@onready var hand_container: HBoxContainer = $Containers/ScrollContainer/HandContainer
@onready var table_container: VBoxContainer = $Containers/TableContainer
@onready var scroll_history: ScrollContainer = $Containers/ScrollHistory
@onready var history_container: HBoxContainer = $Containers/ScrollHistory/HistoryContainer
@onready var current_card_panel: Panel = $CurrentCard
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
var _game_over_triggered: bool = false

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
	trade_offer_panel.visible = false
	incoming_trade_panel.visible = false

	Network.message_received.connect(_on_network_message)
	Network.peer_left.connect(_on_peer_left)
	Network.disconnected_from_server.connect(_on_disconnected)
	Network.error_received.connect(_on_network_error)

	if not Network.connected:
		status_label.text = "Not connected to relay server. Returning..."
		call_deferred("_on_disconnected")
		return

	engine = GameEngine.new(Network.room_settings)
	engine.state_changed.connect(_on_state_changed)
	engine.game_over.connect(_on_game_over)

	if Network.is_host():
		var player_list := []
		for p in Network.peers:
			player_list.append({
				"id": int(p["id"]),
				"name": str(p["name"]),
				"is_bot": false
			})
		engine.setup_game(player_list)
		_broadcast_full_state()
	else:
		if not Network.pending_game_state.is_empty():
			engine.apply_state_dict(Network.pending_game_state)
			Network.pending_game_state.clear()
		else:
			status_label.text = "Syncing match state from host..."
			Network.broadcast_action("request_sync", {})

func _exit_tree() -> void:
	if Network.message_received.is_connected(_on_network_message):
		Network.message_received.disconnect(_on_network_message)
	if Network.peer_left.is_connected(_on_peer_left):
		Network.peer_left.disconnect(_on_peer_left)
	if Network.disconnected_from_server.is_connected(_on_disconnected):
		Network.disconnected_from_server.disconnect(_on_disconnected)
	if Network.error_received.is_connected(_on_network_error):
		Network.error_received.disconnect(_on_network_error)

func _broadcast_full_state() -> void:
	if Network.is_host() and engine != null:
		Network.broadcast_action("sync_state", engine.get_state_dict())

func _on_network_message(data: Dictionary) -> void:
	var action := str(data.get("action", ""))
	var sender_id := int(data.get("sender_id", 0))
	var payload = data.get("payload", {})

	if Network.is_host():
		if action == "request_sync":
			_broadcast_full_state()
			return
		if action == "player_action" and typeof(payload) == TYPE_DICTIONARY:
			_execute_action_on_host(sender_id, payload)
			return
	else:
		if action == "sync_state" and typeof(payload) == TYPE_DICTIONARY:
			engine.apply_state_dict(payload)
			return

func _execute_action_on_host(pid: int, payload: Dictionary) -> void:
	if engine == null:
		return
	var cmd := str(payload.get("cmd", ""))
	var res := {}
	match cmd:
		"play_card":
			res = engine.play_card(pid, str(payload.get("card_id", "")), int(payload.get("chosen_color", 1)))
		"draw_market":
			res = engine.draw_market_card(pid, int(payload.get("table_index", 0)))
		"pass_turn":
			res = engine.pass_turn(pid)
		"call_uno":
			res = engine.call_uno(pid)
		"request_trade":
			res = engine.request_trade(pid, int(payload.get("to_id", 0)), str(payload.get("card_id", "")))
		"respond_trade":
			res = engine.respond_trade(pid, bool(payload.get("accept", false)), str(payload.get("card_id", "")))
	if res.get("success", false):
		_broadcast_full_state()

func _send_my_action(payload: Dictionary) -> void:
	if Network.is_host():
		_execute_action_on_host(Network.player_id, payload)
	else:
		Network.broadcast_action("player_action", payload)

func _on_peer_left(pid: int) -> void:
	var left_name := "Player %d" % pid
	if engine != null:
		var lp := engine.find_player(pid)
		if not lp.is_empty():
			left_name = str(lp.get("name", left_name))
	status_label.text = "%s disconnected." % left_name
	if Network.is_host() and engine != null and not engine.is_game_over:
		var p := engine.find_player(pid)
		if not p.is_empty() and p["finished_rank"] == 0:
			engine.handle_player_finish(p)
			if engine.get_current_player().get("id", 0) == pid and not engine.is_game_over:
				engine.advance_turn(1)
			engine.notify_state_changed()
			_broadcast_full_state()

func _on_network_error(err_msg: String) -> void:
	status_label.text = "Network error: %s" % err_msg

func _on_disconnected() -> void:
	if Network.last_disconnect_reason == "":
		Network.last_disconnect_reason = "Connection lost during match."
	status_label.text = "%s Returning to menu..." % Network.last_disconnect_reason
	pass_button.disabled = true
	uno_button.disabled = true
	trade_button.disabled = true
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")

func _on_state_changed() -> void:
	_refresh_ui()

func _on_game_over(results: Array) -> void:
	if _game_over_triggered:
		return
	_game_over_triggered = true
	Network.last_game_results = results
	Network.last_game_was_online = true
	if Network.is_host():
		Network.broadcast_action("return_to_lobby", {})
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://lobby_offline/game_end_offline.tscn")

func _create_card_visual(card: Card, min_size: Vector2, font_sz: int) -> Control:
	var card_node := ColorRect.new()
	card_node.custom_minimum_size = min_size
	match card.clr:
		1: card_node.color = Color(0.75, 0.14, 0.14)
		2: card_node.color = Color(0.14, 0.32, 0.78)
		3: card_node.color = Color(0.11, 0.56, 0.25)
		4: card_node.color = Color(0.76, 0.62, 0.08)
		_: card_node.color = Color(0.18, 0.18, 0.22)

	var label := Label.new()
	var txt := ""
	match card.weight:
		0, 1, 2, 3, 4, 5, 6, 7, 8, 9:
			txt = str(card.weight)
		10: txt = "Reverse"
		11: txt = "Block"
		12: txt = "Wild"
		13: txt = "+2"
		14: txt = "+4"
	if card.is_trade_locked:
		txt += "\n[Lock]"
	label.text = txt
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.add_theme_font_size_override("font_size", font_sz)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_node.add_child(label)
	return card_node

func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _refresh_ui() -> void:
	if engine == null or engine.players.is_empty():
		return

	var my_id := Network.player_id
	var cur := engine.get_current_player()
	var my_turn: bool = (not cur.is_empty() and cur["id"] == my_id and not engine.is_game_over)
	var me := engine.find_player(my_id)

	var dir_txt := "CW" if engine.direction == 1 else "CCW"
	var pen_txt := ""
	if engine.pending_penalty_type == 13:
		pen_txt = "\nPenalty: +%d (%d/%d)" % [engine.stacked_penalty_count, engine.plus_two_taken_this_penalty, engine.stacked_penalty_count]
	elif engine.pending_penalty_type == 14:
		pen_txt = "\nPenalty: +%d" % engine.stacked_penalty_count
	turn_label.text = "%s\n(%s)%s" % [cur.get("name", "-"), dir_txt, pen_txt]
	status_label.text = engine.last_event_text

	_clear_children(opponents_box)
	for p in engine.players:
		if p["id"] == my_id:
			continue
		var panel := PanelContainer.new()
		panel.custom_minimum_size = Vector2(180, 72)
		var lbl := Label.new()
		var rank_str := " (#%d)" % p["finished_rank"] if p["finished_rank"] > 0 else ""
		var active_str := " [TURN]" if (not cur.is_empty() and cur["id"] == p["id"]) else ""
		var uno_str := " UNO!" if (p["hand"].size() == 1 and p["finished_rank"] == 0) else ""
		lbl.text = "%s%s%s\nCards: %d%s" % [p["name"], active_str, rank_str, p["hand"].size(), uno_str]
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		panel.add_child(lbl)
		opponents_box.add_child(panel)

	_clear_children(current_card_panel)
	if engine.current_card != null:
		var cc := _create_card_visual(engine.current_card, Vector2(170, 240), 30)
		cc.set_anchors_preset(Control.PRESET_FULL_RECT)
		current_card_panel.add_child(cc)

	_clear_children(history_container)
	var hist_end: int = engine.played_cards.size() - 2
	var hist_start: int = maxi(0, engine.played_cards.size() - 11)
	for i in range(hist_end, hist_start - 1, -1):
		var hc := _create_card_visual(engine.played_cards[i], Vector2(60, 96), 14)
		history_container.add_child(hc)
	scroll_history.scroll_horizontal = 0

	_clear_children(table_container)
	if engine.settings.enable_open_market:
		for i in range(engine.table_cards.size()):
			var tc: Card = engine.table_cards[i]
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(92, 112)
			var card_vis := _create_card_visual(tc, Vector2(80, 100), 18)
			card_vis.set_anchors_preset(Control.PRESET_FULL_RECT)
			card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(card_vis)
			btn.disabled = not (my_turn and engine.pending_trade.is_empty() and (engine.taken_from_table_this_turn == null or engine.pending_penalty_type != 0))
			btn.pressed.connect(_on_market_clicked.bind(i))
			table_container.add_child(btn)
	else:
		var deck_btn := Button.new()
		deck_btn.custom_minimum_size = Vector2(96, 130)
		deck_btn.text = "Draw\nDeck"
		deck_btn.disabled = not (my_turn and engine.pending_trade.is_empty() and (engine.taken_from_table_this_turn == null or engine.pending_penalty_type != 0))
		deck_btn.pressed.connect(_on_market_clicked.bind(0))
		table_container.add_child(deck_btn)

	_clear_children(hand_container)
	if not me.is_empty():
		for c in me["hand"]:
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(100, 156)
			var card_vis := _create_card_visual(c, Vector2(90, 144), 22)
			card_vis.set_anchors_preset(Control.PRESET_FULL_RECT)
			card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(card_vis)
			var can_play: bool = bool(engine.can_play_card(my_id, c).get("can", false))
			btn.disabled = not can_play
			btn.modulate = Color(1, 1, 1, 1) if can_play else Color(0.65, 0.65, 0.65, 0.9)
			btn.pressed.connect(_on_hand_card_clicked.bind(c.id))
			hand_container.add_child(btn)

	pass_button.visible = my_turn and engine.taken_from_table_this_turn != null and engine.pending_penalty_type == 0
	var show_uno: bool = (not me.is_empty() and me["finished_rank"] == 0 and me["hand"].size() == 2 and my_turn and not engine.uno_called.get(my_id, false))
	uno_button.visible = show_uno
	trade_button.visible = my_turn and engine.settings.enable_blind_trade and engine.taken_from_table_this_turn == null and engine.pending_penalty_type == 0 and engine.pending_trade.is_empty()

	if not engine.pending_trade.is_empty() and int(engine.pending_trade.get("to_id", 0)) == my_id:
		_show_incoming_trade_modal()
	else:
		incoming_trade_panel.visible = false

func _on_hand_card_clicked(card_id: String) -> void:
	var card := engine.get_card_by_id(Network.player_id, card_id)
	if card == null:
		return
	if card.weight == 12 or card.weight == 14:
		_pending_wild_card_id = card_id
		color_picker.visible = true
		return
	_send_my_action({ "cmd": "play_card", "card_id": card_id, "chosen_color": 1 })

func _on_color_chosen(clr: int) -> void:
	color_picker.visible = false
	if _pending_wild_card_id != "":
		var cid := _pending_wild_card_id
		_pending_wild_card_id = ""
		_send_my_action({ "cmd": "play_card", "card_id": cid, "chosen_color": clr })

func _on_market_clicked(idx: int) -> void:
	_send_my_action({ "cmd": "draw_market", "table_index": idx })

func _on_pass_pressed() -> void:
	_send_my_action({ "cmd": "pass_turn" })

func _on_uno_pressed() -> void:
	_send_my_action({ "cmd": "call_uno" })

func _build_trade_card_button(c: Card, is_incoming: bool) -> Button:
	var cbtn := Button.new()
	cbtn.custom_minimum_size = Vector2(88, 126)
	cbtn.focus_mode = Control.FOCUS_NONE
	cbtn.mouse_filter = Control.MOUSE_FILTER_STOP
	cbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cbtn.set_meta("card_id", c.id)

	var cv := _create_card_visual(c, Vector2(76, 114), 16)
	cv.set_anchors_preset(Control.PRESET_FULL_RECT)
	cv.offset_left = 6
	cv.offset_top = 6
	cv.offset_right = -6
	cv.offset_bottom = -6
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
	sb.set_border_width_all(3 if selected else 1)
	sb.set_corner_radius_all(6)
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
	var my_id := Network.player_id
	var me := engine.find_player(my_id)
	if me.is_empty():
		return
	_selected_trade_target_id = 0
	_selected_trade_card_id = ""
	_clear_children(trade_offer_targets)
	_clear_children(trade_offer_cards)

	var rejected: Array = engine.rejected_trades_this_turn.get(my_id, [])
	for p in engine.players:
		if p["id"] == my_id or p["finished_rank"] > 0 or p["id"] in rejected:
			continue
		var has_unlocked := false
		for c in p["hand"]:
			if not c.is_trade_locked:
				has_unlocked = true
				break
		if not has_unlocked:
			continue
		var tbtn := Button.new()
		tbtn.text = "%s (%d)" % [p["name"], p["hand"].size()]
		tbtn.custom_minimum_size = Vector2(120, 38)
		tbtn.focus_mode = Control.FOCUS_NONE
		tbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var pid := int(p["id"])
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
	_send_my_action({
		"cmd": "request_trade",
		"to_id": _selected_trade_target_id,
		"card_id": _selected_trade_card_id
	})

func _on_cancel_trade_offer_pressed() -> void:
	trade_offer_panel.visible = false

func _show_incoming_trade_modal() -> void:
	var my_id := Network.player_id
	var from_id := int(engine.pending_trade.get("from_id", 0))
	var sender := engine.find_player(from_id)
	var me := engine.find_player(my_id)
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
		_send_my_action({ "cmd": "respond_trade", "accept": true, "card_id": _selected_incoming_card_id })

func _on_decline_trade_pressed() -> void:
	incoming_trade_panel.visible = false
	_send_my_action({ "cmd": "respond_trade", "accept": false })

func _on_back_pressed() -> void:
	Network.leave_room()
	get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")
