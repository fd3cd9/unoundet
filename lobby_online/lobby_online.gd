extends Node2D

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
var _game_over_triggered: bool = false
var _is_reconnecting: bool = false
var _reconnect_loop_active: bool = false
var _reconnect_attempts: int = 0
var _my_player_id: int = 0
var _direction_indicator: DirectionIndicator = null
var _last_played_card_id: String = ""
var _last_sound_turn_pid: int = -1
var _has_received_first_turn_state: bool = false
var _last_chat_event_text: String = ""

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

	var chat_widget := OnlineChatWidget.new()
	add_child(chat_widget)

	Network.connected_to_server.connect(_on_connected_to_server)
	Network.room_rejoined.connect(_on_room_rejoined)
	Network.host_promoted.connect(_on_host_promoted)
	Network.message_received.connect(_on_network_message)
	Network.peer_left.connect(_on_peer_left)
	Network.peer_disconnected.connect(_on_peer_disconnected)
	Network.peer_reconnected.connect(_on_peer_reconnected)
	Network.disconnected_from_server.connect(_on_disconnected)
	Network.error_received.connect(_on_network_error)
	Network.error_code_received.connect(_on_network_error_code)

	_my_player_id = Network.player_id

	engine = GameEngine.new(Network.room_settings)
	engine.state_changed.connect(_on_state_changed)
	engine.game_over.connect(_on_game_over)

	if not Network.connected:
		if Network.active_room_code != "":
			_start_auto_reconnect()
		else:
			status_label.text = "Not connected to relay server. Returning..."
			call_deferred("_return_to_online_menu")
		return

	if not Network.pending_game_state.is_empty() and not bool(Network.pending_game_state.get("is_game_over", false)):
		engine.apply_state_dict(Network.pending_game_state)
		Network.pending_game_state.clear()
		if Network.is_host():
			_broadcast_full_state()
	elif Network.is_host():
		var player_list: Array = []
		for p in Network.peers:
			player_list.append({
				"id": int(p["id"]),
				"name": str(p["name"]),
				"is_bot": false
			})
		engine.setup_game(player_list)
		_broadcast_full_state()
	else:
		status_label.text = "Syncing match state from host..."
		Network.broadcast_action("request_sync", {})

func _exit_tree() -> void:
	_is_reconnecting = false
	_reconnect_loop_active = false
	if Network.connected_to_server.is_connected(_on_connected_to_server):
		Network.connected_to_server.disconnect(_on_connected_to_server)
	if Network.room_rejoined.is_connected(_on_room_rejoined):
		Network.room_rejoined.disconnect(_on_room_rejoined)
	if Network.host_promoted.is_connected(_on_host_promoted):
		Network.host_promoted.disconnect(_on_host_promoted)
	if Network.message_received.is_connected(_on_network_message):
		Network.message_received.disconnect(_on_network_message)
	if Network.peer_left.is_connected(_on_peer_left):
		Network.peer_left.disconnect(_on_peer_left)
	if Network.peer_disconnected.is_connected(_on_peer_disconnected):
		Network.peer_disconnected.disconnect(_on_peer_disconnected)
	if Network.peer_reconnected.is_connected(_on_peer_reconnected):
		Network.peer_reconnected.disconnect(_on_peer_reconnected)
	if Network.disconnected_from_server.is_connected(_on_disconnected):
		Network.disconnected_from_server.disconnect(_on_disconnected)
	if Network.error_received.is_connected(_on_network_error):
		Network.error_received.disconnect(_on_network_error)
	if Network.error_code_received.is_connected(_on_network_error_code):
		Network.error_code_received.disconnect(_on_network_error_code)

func _return_to_online_menu() -> void:
	_is_reconnecting = false
	_reconnect_loop_active = false
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")

func _send_state_to_peer(target_pid: int) -> void:
	if not Network.is_host() or engine == null:
		return
	if target_pid == Network.player_id or target_pid <= 0:
		return
	var masked: Dictionary = engine.get_masked_state_for_player(target_pid)
	Network.broadcast_action_to(target_pid, "sync_state", masked)

func _broadcast_full_state() -> void:
	if not Network.is_host() or engine == null:
		return
	Network.send_host_snapshot(engine.get_state_dict())
	for p in Network.peers:
		var pid: int = int(p.get("id", 0))
		if pid != 0 and pid != Network.player_id and not bool(p.get("disconnected", false)):
			_send_state_to_peer(pid)

func _on_host_promoted(migrated_state: Dictionary) -> void:
	if engine != null and not migrated_state.is_empty():
		engine.apply_state_dict(migrated_state)
		status_label.text = "You are now the room host!"
		_broadcast_full_state()
		_refresh_ui()

func _on_network_message(data: Dictionary) -> void:
	var action: String = str(data.get("action", ""))
	var sender_id: int = int(data.get("sender_id", 0))
	var payload: Variant = data.get("payload", {})

	if Network.is_host():
		if action == "request_sync":
			_send_state_to_peer(sender_id)
			return
		if action == "player_action" and typeof(payload) == TYPE_DICTIONARY:
			_execute_action_on_host(sender_id, payload)
			return
	else:
		if action == "sync_state" and sender_id == Network.host_id and typeof(payload) == TYPE_DICTIONARY:
			if engine != null:
				var is_over: bool = bool(payload.get("is_game_over", false))
				if is_over:
					var has_finished_player: bool = false
					var p_list: Array = payload.get("players", [])
					for p_data in p_list:
						if int(p_data.get("finished_rank", 0)) > 0 or p_data.get("hand", []).is_empty():
							has_finished_player = true
							break
					if not has_finished_player:
						return
				engine.apply_state_dict(payload)
			return

func _execute_action_on_host(pid: int, payload: Dictionary) -> void:
	if engine == null:
		return
	var cmd: String = str(payload.get("cmd", ""))
	var res: Dictionary = {}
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
	if _is_reconnecting or not Network.connected:
		status_label.text = "Reconnecting... please wait."
		return
	if Network.is_host():
		_execute_action_on_host(Network.player_id, payload)
	else:
		Network.broadcast_action("player_action", payload)

func _on_peer_disconnected(pid: int, pname: String) -> void:
	if Network.is_host() and engine != null and not engine.is_game_over:
		if engine.cancel_pending_trade_for_player(pid):
			_broadcast_full_state()
	status_label.text = "%s lost connection (waiting up to 3m to reconnect)..." % pname
	_refresh_ui()

func _on_peer_reconnected(_pid: int, pname: String) -> void:
	status_label.text = "%s reconnected!" % pname
	if Network.is_host() and engine != null and not engine.is_game_over:
		_broadcast_full_state()
	_refresh_ui()

func _on_peer_left(pid: int) -> void:
	var left_name: String = "Player %d" % pid
	if engine != null:
		var lp: Dictionary = engine.find_player(pid)
		if not lp.is_empty():
			left_name = str(lp.get("name", left_name))
	status_label.text = "%s left the match." % left_name
	if Network.is_host() and engine != null and not engine.is_game_over:
		engine.handle_player_abandon(pid)
		_broadcast_full_state()
	_refresh_ui()

func _on_network_error(err_msg: String) -> void:
	if _is_reconnecting:
		status_label.text = "Reconnecting (%s)..." % err_msg
	else:
		status_label.text = "Network error: %s" % err_msg

func _on_network_error_code(err_code: String, err_msg: String) -> void:
	if err_code == "ROOM_NOT_FOUND" or err_code == "REJOIN_FAILED":
		_is_reconnecting = false
		_reconnect_loop_active = false
		Network.clear_active_match()
		status_label.text = "%s. Returning to menu..." % err_msg
		_return_to_online_menu()

func _on_disconnected() -> void:
	if _game_over_triggered or (engine != null and engine.is_game_over):
		return
	if Network.active_room_code == "":
		if Network.last_disconnect_reason == "":
			Network.last_disconnect_reason = "Connection lost during match."
		status_label.text = "%s Returning to menu..." % Network.last_disconnect_reason
		pass_button.disabled = true
		uno_button.disabled = true
		trade_button.disabled = true
		_return_to_online_menu()
		return
	_start_auto_reconnect()

func _start_auto_reconnect() -> void:
	_is_reconnecting = true
	_refresh_ui()
	if _reconnect_loop_active:
		return
	_reconnect_loop_active = true
	_reconnect_attempts = 0
	_run_reconnect_loop()

func _run_reconnect_loop() -> void:
	while is_inside_tree() and _is_reconnecting and not _game_over_triggered and Network.active_room_code != "":
		_reconnect_attempts += 1
		status_label.text = "Connection lost. Reconnecting to %s (attempt %d)..." % [Network.active_room_code, _reconnect_attempts]
		if not Network.connected and not Network.is_connecting:
			Network.connect_to_relay(Network.server_url)
		await get_tree().create_timer(3.0).timeout
	_reconnect_loop_active = false

func _on_connected_to_server() -> void:
	if _is_reconnecting and Network.active_room_code != "":
		status_label.text = "Connected. Rejoining room %s..." % Network.active_room_code
		Network.rejoin_room(Network.active_room_code, Network.my_nickname)

func _on_room_rejoined(code: String, started: bool) -> void:
	_is_reconnecting = false
	_reconnect_loop_active = false
	_reconnect_attempts = 0
	if Network.player_id != 0:
		_my_player_id = Network.player_id
	if not started:
		Network.clear_active_match()
		status_label.text = "Match in room %s already ended. Returning to room..." % code
		_return_to_online_menu()
		return
	if Network.is_host():
		if engine != null and not engine.players.is_empty():
			_broadcast_full_state()
		elif not Network.pending_game_state.is_empty() and not bool(Network.pending_game_state.get("is_game_over", false)):
			engine.apply_state_dict(Network.pending_game_state)
			Network.pending_game_state.clear()
			_broadcast_full_state()
	else:
		if not Network.pending_game_state.is_empty() and not bool(Network.pending_game_state.get("is_game_over", false)):
			engine.apply_state_dict(Network.pending_game_state)
			Network.pending_game_state.clear()
		Network.broadcast_action("request_sync", {})
	status_label.text = "Reconnected to room %s!" % code
	_refresh_ui()

func _on_state_changed() -> void:
	_refresh_ui()

func _on_game_over(results: Array) -> void:
	if _game_over_triggered:
		return
	_game_over_triggered = true
	_is_reconnecting = false
	_reconnect_loop_active = false
	Network.last_game_results = results
	Network.last_game_was_online = true
	if Network.is_host():
		Network.send_match_results(results)
	Network.record_match_results(results)
	Network.clear_active_match()
	if Network.is_host():
		Network.broadcast_action("return_to_lobby", {})
	await get_tree().create_timer(1.0).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://lobby_offline/game_end_offline.tscn")

func _create_card_visual(card: Card, min_size: Vector2, font_sz: int) -> Control:
	return CardVisualFactory.create_card_visual(card, min_size, font_sz)

func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _refresh_ui() -> void:
	if engine == null or engine.players.is_empty():
		return

	if Network.player_id != 0:
		_my_player_id = Network.player_id
	var my_id: int = _my_player_id
	var cur: Dictionary = engine.get_current_player()
	var my_turn: bool = (not cur.is_empty() and int(cur["id"]) == my_id and not engine.is_game_over and not _is_reconnecting and Network.connected)
	var me: Dictionary = engine.find_player(my_id)

	var cur_pid: int = int(cur.get("id", 0)) if not cur.is_empty() else 0
	if not engine.is_game_over and cur_pid > 0:
		if not _has_received_first_turn_state:
			_has_received_first_turn_state = true
			_last_sound_turn_pid = cur_pid
			if cur_pid == my_id and not _is_reconnecting:
				AppOverlay.play_turn_sound(true)
		elif cur_pid != _last_sound_turn_pid:
			_last_sound_turn_pid = cur_pid
			AppOverlay.play_turn_sound(cur_pid == my_id)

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
	if not _is_reconnecting:
		status_label.text = engine.last_event_text

	var ev_txt: String = engine.last_event_text.strip_edges()
	if ev_txt != "" and ev_txt != _last_chat_event_text:
		_last_chat_event_text = ev_txt
		if ev_txt == "Match started!" or ev_txt.contains("swapped a card") or ev_txt.contains("declined") or ev_txt.contains("Trade cancelled") or ev_txt.contains("called UNO!") or ev_txt.contains("forgot UNO!") or ev_txt.contains("finished #"):
			Network.append_system_chat(ev_txt)

	# Opponents ordered cyclically from local player (Bottom -> Top-Left -> Top-Right = Clockwise)
	_clear_children(opponents_box)
	var player_count: int = engine.players.size()
	var my_seat_idx: int = -1
	for idx in range(player_count):
		if int(engine.players[idx]["id"]) == my_id:
			my_seat_idx = idx
			break
	var start_offset: int = 1 if my_seat_idx >= 0 else 0
	for offset in range(start_offset, player_count):
		var seat_idx: int = (my_seat_idx + offset) % player_count if my_seat_idx >= 0 else offset
		var p: Dictionary = engine.players[seat_idx]
		if int(p["id"]) == my_id:
			continue
		var is_turn: bool = (not cur.is_empty() and int(cur["id"]) == int(p["id"]))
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
		var rank_str: String = " (#%d)" % int(p["finished_rank"]) if int(p["finished_rank"]) > 0 else ""
		var active_str: String = " [TURN]" if is_turn else ""
		var offline_str: String = " [Offline]" if Network.is_peer_disconnected(int(p["id"])) else ""
		var uno_str: String = " UNO!" if (p["hand"].size() == 1 and int(p["finished_rank"]) == 0) else ""
		lbl.text = "%s%s%s%s\nCards: %d%s" % [p["name"], active_str, offline_str, rank_str, p["hand"].size(), uno_str]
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

	_clear_children(history_container)
	var hist_end: int = engine.played_cards.size() - 2
	var hist_start: int = maxi(0, engine.played_cards.size() - 11)
	for i in range(hist_end, hist_start - 1, -1):
		var hc := _create_card_visual(engine.played_cards[i], Vector2(115, 161), 24)
		hc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		history_container.add_child(hc)
	scroll_history.scroll_horizontal = 0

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
			var can_play: bool = (not _is_reconnecting and Network.connected and bool(engine.can_play_card(my_id, c).get("can", false)))
			btn.disabled = not can_play
			btn.modulate = Color(1, 1, 1, 1) if can_play else Color(0.65, 0.65, 0.65, 0.9)
			btn.pressed.connect(_on_hand_card_clicked.bind(c.id))
			hand_container.add_child(btn)

	pass_button.visible = my_turn and engine.taken_from_table_this_turn != null and engine.pending_penalty_type == 0
	var show_uno: bool = (not me.is_empty() and int(me["finished_rank"]) == 0 and me["hand"].size() == 2 and my_turn and not engine.uno_called.get(my_id, false))
	uno_button.visible = show_uno
	trade_button.visible = my_turn and engine.taken_from_table_this_turn == null and engine.pending_penalty_type == 0 and engine.pending_trade.is_empty() and engine.can_offer_any_trade(my_id)

	if not my_turn:
		color_picker.visible = false
		_pending_wild_card_id = ""
		trade_offer_panel.visible = false

	if not _is_reconnecting and Network.connected and not engine.pending_trade.is_empty() and int(engine.pending_trade.get("to_id", 0)) == my_id:
		_show_incoming_trade_modal()
	else:
		incoming_trade_panel.visible = false

func _on_hand_card_clicked(card_id: String) -> void:
	if _is_reconnecting or not Network.connected:
		return
	var card := engine.get_card_by_id(_my_player_id, card_id)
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
	if _is_reconnecting or not Network.connected:
		return
	var my_id: int = _my_player_id
	var me: Dictionary = engine.find_player(my_id)
	if me.is_empty():
		return
	_selected_trade_target_id = 0
	_selected_trade_card_id = ""
	_clear_children(trade_offer_targets)
	_clear_children(trade_offer_cards)

	for p in engine.players:
		var pid: int = int(p["id"])
		if not engine.can_offer_trade_to(my_id, pid):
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
	_send_my_action({
		"cmd": "request_trade",
		"to_id": _selected_trade_target_id,
		"card_id": _selected_trade_card_id
	})

func _on_cancel_trade_offer_pressed() -> void:
	trade_offer_panel.visible = false

func _show_incoming_trade_modal() -> void:
	var my_id: int = _my_player_id
	var from_id: int = int(engine.pending_trade.get("from_id", 0))
	var sender: Dictionary = engine.find_player(from_id)
	var me: Dictionary = engine.find_player(my_id)
	if me.is_empty():
		incoming_trade_panel.visible = false
		return
	incoming_trade_title.text = "%s offers a Blind Trade! Pick a card to swap:" % sender.get("name", "Opponent")
	var prev_selected: String = _selected_incoming_card_id if incoming_trade_panel.visible else ""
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
	_is_reconnecting = false
	_reconnect_loop_active = false
	Network.leave_room()
	get_tree().change_scene_to_file("res://menu_online/OnlineMenu.tscn")
