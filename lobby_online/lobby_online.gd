extends Node2D

@onready var opponents_box: HBoxContainer = $OpponentsBox
@onready var hand_scroll: ScrollContainer = $Containers/ScrollContainer
@onready var hand_container: HBoxContainer = $Containers/ScrollContainer/HandPad/HandContainer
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
@onready var return_trade_button: Button = $Buttons/ReturnTradeButton
@onready var back_button: Button = $BackButton

@onready var color_picker: GridContainer = $ColorPicker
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
var _mode_badge: Label = null
var _super_craft_ui: SuperCraftUi = null
var _purple_color_btn: Button = null
var _trade_preview: TradeMysteryPreview = null
var _hand_animator: HandAnimator = null
var _market_animator: MarketAnimator = null
var _empty_btn_sb: StyleBoxEmpty = StyleBoxEmpty.new()
var _bot_busy: bool = false
var _bot_broadcast_queued: bool = false
var _system_log_panel: SystemLogPanel = null
var _purple_counter_refs: Dictionary = {}
var _local_token_refs: Dictionary = {}
var _local_score_refs: Dictionary = {}
var _turn_pulse_tween: Tween = null
var _turn_pulse_active: bool = false
var _color_picker_ui: ColorPickerStyler = null
var _trade_result_panel: TradeResultPanel = null
var _last_score_event_seq: int = 0
var _score_fx_initialized: bool = false

func _ready() -> void:
	$ColorPicker/RedButton.pressed.connect(func(): _on_color_chosen(1))
	$ColorPicker/BlueButton.pressed.connect(func(): _on_color_chosen(2))
	$ColorPicker/GreenButton.pressed.connect(func(): _on_color_chosen(3))
	$ColorPicker/YellowButton.pressed.connect(func(): _on_color_chosen(4))

	_purple_color_btn = Button.new()
	_purple_color_btn.name = "PurpleButton"
	_purple_color_btn.text = "Purple"
	_purple_color_btn.custom_minimum_size = Vector2(166, 110)
	_purple_color_btn.focus_mode = Control.FOCUS_NONE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.36, 0.14, 0.62, 1.0)
	var psb_hover := StyleBoxFlat.new()
	psb_hover.bg_color = Color(0.45, 0.20, 0.74, 1.0)
	_purple_color_btn.add_theme_stylebox_override("normal", psb)
	_purple_color_btn.add_theme_stylebox_override("hover", psb_hover)
	_purple_color_btn.add_theme_stylebox_override("pressed", psb_hover)
	_purple_color_btn.visible = false
	_purple_color_btn.pressed.connect(func(): _on_color_chosen(5))
	color_picker.add_child(_purple_color_btn)

	pass_button.pressed.connect(_on_pass_pressed)
	uno_button.pressed.connect(_on_uno_pressed)
	trade_button.pressed.connect(_on_trade_pressed)
	return_trade_button.pressed.connect(_on_return_trade_pressed)
	back_button.pressed.connect(_on_back_pressed)
	return_trade_button.visible = false

	_color_picker_ui = ColorPickerStyler.wrap_color_picker(self, color_picker, _purple_color_btn)
	trade_offer_panel.visible = false
	incoming_trade_panel.visible = false
	_trade_preview = TradeMysteryPreview.attach_to_incoming_panel(incoming_trade_panel)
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

	_mode_badge = Label.new()
	_mode_badge.position = Vector2(30.0, 90.0)
	_mode_badge.size = Vector2(200.0, 48.0)
	_mode_badge.autowrap_mode = TextServer.AUTOWRAP_WORD
	_mode_badge.add_theme_font_size_override("font_size", 16)
	_mode_badge.add_theme_color_override("font_color", Color(0.86, 0.90, 0.96, 0.9))
	_mode_badge.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	_mode_badge.add_theme_constant_override("shadow_offset_x", 1)
	_mode_badge.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_mode_badge)

	_super_craft_ui = SuperCraftUi.new()
	_super_craft_ui.craft_chosen.connect(_on_craft_chosen)
	_super_craft_ui.change_hands_confirmed.connect(_on_change_hands_confirmed)
	_super_craft_ui.plus8_target_confirmed.connect(_on_plus8_target_confirmed)
	add_child(_super_craft_ui)

	_system_log_panel = SystemLogPanel.new()
	add_child(_system_log_panel)

	_purple_counter_refs = TableHudBadges.create_purple_counter_panel()
	add_child(_purple_counter_refs["panel"])

	_local_token_refs = TableHudBadges.create_local_token_pill()
	add_child(_local_token_refs["panel"])

	_local_score_refs = TableHudBadges.create_local_score_panel()
	add_child(_local_score_refs["panel"])

	_trade_result_panel = TradeResultPanel.new(hand_scroll)
	_trade_result_panel.return_trade_pressed.connect(_on_return_trade_pressed)
	add_child(_trade_result_panel)

	_hand_animator = HandAnimator.new(self, hand_scroll, 12)
	_market_animator = MarketAnimator.new(self, $Containers, table_container, 11)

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
			_trigger_bot_if_needed()
	elif Network.is_host():
		var player_list: Array = []
		var used_ids: Dictionary = {}
		var used_names: Dictionary = {}
		for p in Network.peers:
			var pid: int = int(p["id"])
			var pname: String = str(p["name"])
			used_ids[pid] = true
			used_names[pname.strip_edges().to_lower()] = true
			player_list.append({
				"id": pid,
				"name": pname,
				"is_bot": false
			})
		var max_bots: int = maxi(0, 4 - player_list.size())
		var bot_count: int = clampi(Network.room_settings.online_bot_count, 0, max_bots)
		var bot_num: int = 1
		for _i in range(bot_count):
			var bot_id: int = 100 + bot_num
			while used_ids.has(bot_id):
				bot_id += 1
			var bot_name: String = "Bot %d" % bot_num
			while used_names.has(bot_name.to_lower()):
				bot_num += 1
				bot_name = "Bot %d" % bot_num
			used_ids[bot_id] = true
			used_names[bot_name.to_lower()] = true
			player_list.append({
				"id": bot_id,
				"name": bot_name,
				"is_bot": true
			})
			bot_num += 1
		engine.setup_game(player_list)
		_broadcast_full_state()
		_trigger_bot_if_needed()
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
		_trigger_bot_if_needed()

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
			res = engine.play_card(pid, str(payload.get("card_id", "")), int(payload.get("chosen_color", 1)), int(payload.get("target_id", 0)))
		"choose_craft":
			res = engine.choose_crafted_card(pid, int(payload.get("super_weight", 0)))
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
		"return_trade":
			res = engine.return_trade(pid)
	if res.get("success", false):
		_broadcast_full_state()
		_trigger_bot_if_needed()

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
			_trigger_bot_if_needed()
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
		_trigger_bot_if_needed()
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
			_trigger_bot_if_needed()
		elif not Network.pending_game_state.is_empty() and not bool(Network.pending_game_state.get("is_game_over", false)):
			engine.apply_state_dict(Network.pending_game_state)
			Network.pending_game_state.clear()
			_broadcast_full_state()
			_trigger_bot_if_needed()
	else:
		if not Network.pending_game_state.is_empty() and not bool(Network.pending_game_state.get("is_game_over", false)):
			engine.apply_state_dict(Network.pending_game_state)
			Network.pending_game_state.clear()
		Network.broadcast_action("request_sync", {})
	status_label.text = "Reconnected to room %s!" % code
	_refresh_ui()

func _flush_bot_broadcast() -> void:
	_bot_broadcast_queued = false
	if Network.is_host() and Network.connected and not _is_reconnecting:
		_broadcast_full_state()

func _trigger_bot_if_needed() -> void:
	if _bot_busy or not Network.is_host() or not Network.connected or _is_reconnecting or _game_over_triggered:
		return
	if engine == null or engine.is_game_over or engine.players.is_empty():
		return

	if not engine.pending_trade.is_empty():
		var target_id: int = int(engine.pending_trade.get("to_id", 0))
		var target: Dictionary = engine.find_player(target_id)
		if not target.is_empty() and bool(target.get("is_bot", false)):
			_bot_busy = true
			await UnoBotAI.handle_pending_trade(engine, target_id)
			_bot_busy = false
			if is_inside_tree():
				_trigger_bot_if_needed()
		return

	var cur: Dictionary = engine.get_current_player()
	if not cur.is_empty() and bool(cur.get("is_bot", false)):
		_bot_busy = true
		await UnoBotAI.make_bot_move(engine, int(cur["id"]))
		_bot_busy = false
		if is_inside_tree():
			_trigger_bot_if_needed()

func _on_state_changed() -> void:
	_refresh_ui()
	if Network.is_host() and _bot_busy and not _bot_broadcast_queued:
		_bot_broadcast_queued = true
		call_deferred("_flush_bot_broadcast")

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

	if _mode_badge != null and engine.settings != null:
		_mode_badge.text = engine.settings.get_full_mode_badge().replace(" | ", "\n")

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

	# Turn & status header (glowing pulsing Turn panel without redundant direction text)
	var pen_txt: String = ""
	if engine.pending_penalty_type == 13:
		pen_txt = "\nPenalty: +%d (%d/%d)" % [engine.stacked_penalty_count, engine.plus_two_taken_this_penalty, engine.stacked_penalty_count]
	elif engine.pending_penalty_type == 14 or engine.pending_penalty_type == 17:
		pen_txt = "\nPenalty: +%d" % engine.stacked_penalty_count

	var turn_sb := StyleBoxFlat.new()
	if my_turn:
		turn_sb.bg_color = Color(0.24, 0.21, 0.08, 0.95)
		turn_sb.border_color = Color(1.0, 0.85, 0.18, 1.0)
		turn_sb.set_border_width_all(5)
		turn_sb.set_corner_radius_all(12)
		turn_label.text = ">> YOUR TURN! <<%s" % pen_txt
		turn_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.2))
	else:
		turn_sb.bg_color = Color(0.12, 0.14, 0.18, 0.85)
		turn_sb.border_color = Color(0.25, 0.28, 0.35, 0.7)
		turn_sb.set_border_width_all(2)
		turn_sb.set_corner_radius_all(12)
		turn_label.text = "%s%s" % [cur.get("name", "-"), pen_txt]
		turn_label.add_theme_color_override("font_color", Color.WHITE)
	turn_panel.add_theme_stylebox_override("panel", turn_sb)
	_update_turn_pulse(my_turn)
	if not _is_reconnecting:
		status_label.text = engine.last_event_text
	if _system_log_panel != null:
		_system_log_panel.update_events(engine.event_log)

	# Opponents ordered cyclically from local player (Bottom -> Top-Left -> Top-Right = Clockwise)
	_clear_children(opponents_box)
	var player_count: int = engine.players.size()
	var my_seat_idx: int = -1
	for idx in range(player_count):
		if int(engine.players[idx]["id"]) == my_id:
			my_seat_idx = idx
			break
	var start_offset: int = 1 if my_seat_idx >= 0 else 0
	var show_craft_info: bool = (engine.settings != null and engine.settings.enable_super_craft)
	var show_tokens: bool = (engine.settings != null and engine.settings.enable_blind_trade)
	var is_sr: bool = engine.is_score_rush()
	var sr_target: int = engine.settings.score_rush_target if engine.settings != null else 500
	for offset in range(start_offset, player_count):
		var seat_idx: int = (my_seat_idx + offset) % player_count if my_seat_idx >= 0 else offset
		var p: Dictionary = engine.players[seat_idx]
		if int(p["id"]) == my_id:
			continue
		var pid: int = int(p["id"])
		var is_turn: bool = (not cur.is_empty() and int(cur["id"]) == pid)
		var is_off: bool = Network.is_peer_disconnected(pid)
		var cs: Array = engine.player_craft_stacks.get(pid, []) if show_craft_info else []
		var has_tok: bool = int(engine.trade_tokens.get(pid, 0)) >= 1
		var tok_cd: int = int(engine.trade_token_cooldowns.get(pid, 0))
		var score_info: Dictionary = {}
		if is_sr:
			score_info = {
				"enabled": true,
				"score": engine.get_player_score(pid),
				"target": sr_target,
				"mult": engine.get_player_combo_multiplier(pid),
				"dom_streak": engine.get_player_domination_streak(pid) if engine.players.size() == 2 else 0
			}
		var panel := OpponentPanelFactory.create_opponent_panel(p, is_turn, is_off, show_craft_info, cs, show_tokens, has_tok, tok_cd, score_info)
		opponents_box.add_child(panel)

	var show_purple_counter: bool = (engine.settings != null and engine.settings.enable_super_craft and engine.settings.enable_open_market)
	TableHudBadges.update_purple_counter(_purple_counter_refs, show_purple_counter, engine.get_turns_until_next_purple())
	TableHudBadges.update_local_token_pill(
		_local_token_refs,
		show_tokens,
		int(engine.trade_tokens.get(my_id, 0)) >= 1,
		int(engine.trade_token_cooldowns.get(my_id, 0))
	)
	TableHudBadges.update_local_score_panel(
		_local_score_refs,
		is_sr,
		engine.get_player_score(my_id),
		sr_target,
		engine.get_player_combo_multiplier(my_id),
		engine.get_player_domination_streak(my_id) if engine.players.size() == 2 else 0
	)
	var fx_res: Dictionary = ScorePopupFx.spawn_popups_from_engine(
		self,
		engine,
		_last_score_event_seq,
		_score_fx_initialized,
		Vector2(957.0, 240.0),
		my_id
	)
	_last_score_event_seq = int(fx_res.get("seq", _last_score_event_seq))
	_score_fx_initialized = bool(fx_res.get("initialized", _score_fx_initialized))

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
		var hist_card: Card = engine.played_cards[i]
		var hc := _create_card_visual(hist_card, Vector2(86, 120), 19)
		hc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		CardVisualFactory.attach_played_by_badge(hc, hist_card.played_by)
		history_container.add_child(hc)
	scroll_history.scroll_horizontal = 0

	var market_anim_ctx: Dictionary = {}
	if _market_animator != null:
		market_anim_ctx = _market_animator.capture_before_rebuild(engine.table_cards, engine.settings.enable_open_market)
	_clear_children(table_container)
	var built_market_entries: Array = []
	var my_purple_count: int = GameEngine.count_purple_in_hand(me)
	if engine.settings.enable_open_market:
		for i in range(engine.table_cards.size()):
			var tc: Card = engine.table_cards[i]
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(135, 189)
			btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			btn.flat = true
			btn.focus_mode = Control.FOCUS_NONE
			btn.add_theme_stylebox_override("normal", _empty_btn_sb)
			btn.add_theme_stylebox_override("hover", _empty_btn_sb)
			btn.add_theme_stylebox_override("pressed", _empty_btn_sb)
			btn.add_theme_stylebox_override("disabled", _empty_btn_sb)
			btn.add_theme_stylebox_override("focus", _empty_btn_sb)
			btn.add_theme_stylebox_override("hover_pressed", _empty_btn_sb)
			var block_purple_take: bool = tc.is_purple_craft() and my_purple_count >= 3
			var can_take_slot: bool = (not block_purple_take) and my_turn and engine.pending_trade.is_empty() and engine.pending_craft_choice.is_empty() and (engine.taken_from_table_this_turn == null or engine.pending_penalty_type != 0)
			var card_vis := CardVisualFactory.create_interactive_card(tc, Vector2(135, 189), 30, btn, 1.08 if can_take_slot else 1.04, true)
			card_vis.set_anchors_preset(Control.PRESET_TOP_LEFT)
			card_vis.size = Vector2(135, 189)
			card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(card_vis)
			btn.disabled = not can_take_slot
			btn.modulate = Color(0.60, 0.60, 0.65, 0.80) if block_purple_take else Color(1, 1, 1, 1)
			btn.set_meta("skip_ui_click", true)
			btn.pressed.connect(_on_market_clicked.bind(i))
			table_container.add_child(btn)
			built_market_entries.append({ "id": tc.id, "card": tc, "btn": btn, "vis": card_vis })
		if _market_animator != null:
			_market_animator.apply_after_rebuild(built_market_entries, market_anim_ctx)
	else:
		var deck_btn := Button.new()
		deck_btn.custom_minimum_size = Vector2(150, 210)
		deck_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		deck_btn.add_theme_font_size_override("font_size", 26)
		deck_btn.text = "Draw\nDeck"
		deck_btn.disabled = not (my_turn and engine.pending_trade.is_empty() and engine.pending_craft_choice.is_empty() and (engine.taken_from_table_this_turn == null or engine.pending_penalty_type != 0))
		deck_btn.set_meta("skip_ui_click", true)
		deck_btn.pressed.connect(_on_market_clicked.bind(0))
		table_container.add_child(deck_btn)

	var my_hand: Array = me["hand"] if not me.is_empty() else []
	var hand_anim_ctx: Dictionary = {}
	if _hand_animator != null:
		hand_anim_ctx = _hand_animator.capture_before_rebuild(my_hand)
	_clear_children(hand_container)
	var built_hand_entries: Array = []
	if not me.is_empty():
		for c in my_hand:
			var btn := Button.new()
			btn.custom_minimum_size = Vector2(180, 252)
			btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			btn.flat = true
			btn.focus_mode = Control.FOCUS_NONE
			btn.add_theme_stylebox_override("normal", _empty_btn_sb)
			btn.add_theme_stylebox_override("hover", _empty_btn_sb)
			btn.add_theme_stylebox_override("pressed", _empty_btn_sb)
			btn.add_theme_stylebox_override("disabled", _empty_btn_sb)
			btn.add_theme_stylebox_override("focus", _empty_btn_sb)
			btn.add_theme_stylebox_override("hover_pressed", _empty_btn_sb)
			var can_play: bool = (not _is_reconnecting and Network.connected and bool(engine.can_play_card(my_id, c).get("can", false)))
			var card_vis := CardVisualFactory.create_interactive_card(c, Vector2(180, 252), 38, btn, 1.08 if can_play else 1.04, true)
			card_vis.set_anchors_preset(Control.PRESET_TOP_LEFT)
			card_vis.size = Vector2(180, 252)
			card_vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
			btn.add_child(card_vis)
			btn.disabled = not can_play
			btn.modulate = Color(1, 1, 1, 1) if can_play else Color(0.65, 0.65, 0.65, 0.9)
			btn.pressed.connect(_on_hand_card_clicked.bind(c.id))
			hand_container.add_child(btn)
			built_hand_entries.append({ "id": c.id, "card": c, "btn": btn, "vis": card_vis })
	if _hand_animator != null:
		_hand_animator.apply_after_rebuild(built_hand_entries, hand_anim_ctx)

	pass_button.visible = my_turn and engine.taken_from_table_this_turn != null and engine.pending_penalty_type == 0 and engine.pending_craft_choice.is_empty()
	var show_uno: bool = (not me.is_empty() and int(me["finished_rank"]) == 0 and me["hand"].size() == 2 and my_turn and engine.pending_craft_choice.is_empty() and not engine.uno_called.get(my_id, false))
	uno_button.visible = show_uno
	trade_button.visible = my_turn and engine.taken_from_table_this_turn == null and engine.pending_penalty_type == 0 and engine.pending_trade.is_empty() and engine.can_offer_any_trade(my_id)
	return_trade_button.visible = false

	if not my_turn or not engine.pending_craft_choice.is_empty():
		if _color_picker_ui != null:
			_color_picker_ui.close_picker(false)
		_pending_wild_card_id = ""
		trade_offer_panel.visible = false
		if _super_craft_ui != null:
			_super_craft_ui.close_change_hands()

	if not _is_reconnecting and Network.connected and not engine.pending_trade.is_empty() and int(engine.pending_trade.get("to_id", 0)) == my_id:
		_show_incoming_trade_modal()
	else:
		incoming_trade_panel.visible = false

	var can_act: bool = (not _is_reconnecting and Network.connected and not engine.is_game_over)
	if _super_craft_ui != null:
		_super_craft_ui.sync_state(engine, my_id, can_act)
	if _trade_result_panel != null:
		_trade_result_panel.sync_state(engine, my_id, can_act)

func _on_hand_card_clicked(card_id: String) -> void:
	if _is_reconnecting or not Network.connected:
		return
	var card := engine.get_card_by_id(_my_player_id, card_id)
	if card == null:
		return
	if card.weight in [12, 14, 16, 17]:
		if _super_craft_ui != null:
			_super_craft_ui.close_change_hands()
		_pending_wild_card_id = card_id
		if _color_picker_ui != null:
			_color_picker_ui.open_for_card(card)
		return
	if _color_picker_ui != null:
		_color_picker_ui.close_picker(false)
	_pending_wild_card_id = ""
	if card.weight == 15:
		var me: Dictionary = engine.find_player(_my_player_id)
		if me.is_empty() or me["hand"].size() <= 1:
			_send_my_action({ "cmd": "play_card", "card_id": card_id, "chosen_color": 1, "target_id": 0 })
		elif _super_craft_ui != null:
			_super_craft_ui.open_change_hands(engine, _my_player_id, card_id)
		return
	_send_my_action({ "cmd": "play_card", "card_id": card_id, "chosen_color": 1 })

func _on_craft_chosen(super_weight: int) -> void:
	_send_my_action({ "cmd": "choose_craft", "super_weight": super_weight })

func _get_active_opponents(my_id: int) -> Array:
	var res: Array = []
	if engine == null:
		return res
	for p in engine.players:
		if int(p.get("id", 0)) != my_id and int(p.get("finished_rank", 0)) == 0:
			res.append(p)
	return res

func _on_change_hands_confirmed(card_id: String, target_id: int) -> void:
	_send_my_action({ "cmd": "play_card", "card_id": card_id, "chosen_color": 1, "target_id": target_id })

func _on_plus8_target_confirmed(card_id: String, chosen_color: int, target_id: int) -> void:
	_send_my_action({ "cmd": "play_card", "card_id": card_id, "chosen_color": chosen_color, "target_id": target_id })

func _on_color_chosen(clr: int) -> void:
	if _color_picker_ui != null:
		_color_picker_ui.close_picker(true)
	if _pending_wild_card_id != "":
		var cid := _pending_wild_card_id
		_pending_wild_card_id = ""
		var card := engine.get_card_by_id(_my_player_id, cid)
		if card != null and card.weight == 17:
			var active_opps: Array = _get_active_opponents(_my_player_id)
			if active_opps.size() > 1 and _super_craft_ui != null:
				_super_craft_ui.open_plus8_target(engine, _my_player_id, cid, clr)
				return
			var auto_tid: int = int(active_opps[0].get("id", 0)) if active_opps.size() == 1 else 0
			_send_my_action({ "cmd": "play_card", "card_id": cid, "chosen_color": clr, "target_id": auto_tid })
			return
		_send_my_action({ "cmd": "play_card", "card_id": cid, "chosen_color": clr })

func _on_market_clicked(idx: int) -> void:
	if _is_reconnecting or not Network.connected:
		status_label.text = "Reconnecting... please wait."
		return
	if _color_picker_ui != null:
		_color_picker_ui.close_picker(false)
	_pending_wild_card_id = ""
	AppOverlay.play_take_deck_sound()
	_send_my_action({ "cmd": "draw_market", "table_index": idx })

func _on_pass_pressed() -> void:
	_send_my_action({ "cmd": "pass_turn" })

func _on_uno_pressed() -> void:
	_send_my_action({ "cmd": "call_uno" })

func _on_return_trade_pressed() -> void:
	_send_my_action({ "cmd": "return_trade" })

func _update_turn_pulse(is_my_turn: bool) -> void:
	if turn_panel == null:
		return
	turn_panel.pivot_offset = turn_panel.size * 0.5
	if is_my_turn:
		if _turn_pulse_active:
			return
		_turn_pulse_active = true
		if _turn_pulse_tween != null:
			_turn_pulse_tween.kill()
		turn_panel.scale = Vector2.ONE
		turn_panel.modulate = Color.WHITE
		_turn_pulse_tween = create_tween().set_loops()
		_turn_pulse_tween.tween_property(turn_panel, "scale", Vector2(1.07, 1.07), 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_turn_pulse_tween.parallel().tween_property(turn_panel, "modulate", Color(1.24, 1.15, 0.85, 1.0), 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_turn_pulse_tween.tween_property(turn_panel, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_turn_pulse_tween.parallel().tween_property(turn_panel, "modulate", Color.WHITE, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		if _turn_pulse_active or _turn_pulse_tween != null:
			_turn_pulse_active = false
			if _turn_pulse_tween != null:
				_turn_pulse_tween.kill()
				_turn_pulse_tween = null
			turn_panel.scale = Vector2.ONE
			turn_panel.modulate = Color.WHITE

func _build_trade_card_button(c: Card, is_incoming: bool) -> Button:
	var cbtn := Button.new()
	cbtn.custom_minimum_size = Vector2(150, 202)
	cbtn.focus_mode = Control.FOCUS_NONE
	cbtn.mouse_filter = Control.MOUSE_FILTER_STOP
	cbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cbtn.set_meta("card_id", c.id)

	var cv := CardVisualFactory.create_interactive_card(c, Vector2(130, 182), 26, cbtn, 1.05, true)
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
	if _color_picker_ui != null:
		_color_picker_ui.close_picker(false)
	_pending_wild_card_id = ""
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
	var card_kind: String = str(engine.pending_trade.get("card_from_kind", "number"))
	var is_purple: bool = bool(engine.pending_trade.get("card_from_is_purple", false))
	var kind_txt: String = "purple card" if is_purple else ("Special card" if card_kind == "special" else "Number card")
	incoming_trade_title.text = "%s offers you a %s! Pick a card to swap:" % [sender.get("name", "Opponent"), kind_txt]
	if _trade_preview != null:
		_trade_preview.set_incoming_title(str(sender.get("name", "Opponent")), card_kind, is_purple)
		_trade_preview.set_card_kind(card_kind, is_purple)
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
