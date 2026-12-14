extends Node2D

@onready var nickname_input: LineEdit = $Root/TopBar/NicknameLine
@onready var server_url_input: LineEdit = $Root/TopBar/ServerUrlLine
@onready var paste_server_btn: Button = get_node_or_null("Root/TopBar/PasteBtn")
@onready var default_server_btn: Button = get_node_or_null("Root/TopBar/DefaultServerBtn")
@onready var status_label: Label = $Root/StatusLabel

@onready var host_btn: Button = $Root/Columns/LeftCol/HostGame
@onready var room_code_output: LineEdit = $Root/Columns/LeftCol/RoomCodeRow/ServerIp
@onready var copy_link_btn: Button = $Root/Columns/LeftCol/RoomCodeRow/CopyLinkBtn
@onready var join_btn: Button = $Root/Columns/LeftCol/JoinGame
@onready var join_code_input: LineEdit = $Root/Columns/LeftCol/CodeLine

@onready var players_label: Label = $Root/Columns/CenterCol/ConnectedPlayers
@onready var start_btn: Button = $Root/Columns/CenterCol/StartGame

@onready var right_col: VBoxContainer = $Root/Columns/RightCol

var _pending_action: String = "" # "create" or "join"
var _pending_join_code: String = ""
var _mode_rules_panel: ModeRulesPanel
var _is_mobile_web: bool = false
var _last_prompt_msec: int = 0
var _bot_controls_row: HBoxContainer = null
var _bot_minus_btn: Button = null
var _bot_plus_btn: Button = null
var _bot_count_lbl: Label = null

func _ready() -> void:
	Network.pending_game_state.clear()
	Network.last_game_results.clear()

	Network.connected_to_server.connect(_on_connected_to_server)
	Network.disconnected_from_server.connect(_on_disconnected_from_server)
	Network.room_created.connect(_on_room_created)
	Network.room_joined.connect(_on_room_joined)
	Network.room_rejoined.connect(_on_room_rejoined)
	Network.peers_updated.connect(_on_peers_updated)
	Network.message_received.connect(_on_message_received)
	Network.error_received.connect(_on_error_received)
	Network.error_code_received.connect(_on_error_code_received)

	if OS.has_feature("web"):
		var mob: Variant = JavaScriptBridge.eval("/Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(navigator.userAgent)", true)
		_is_mobile_web = bool(mob)

	var top_bar: Node = get_node_or_null("Root/TopBar")
	if paste_server_btn == null and top_bar != null:
		paste_server_btn = Button.new()
		paste_server_btn.name = "PasteBtn"
		paste_server_btn.custom_minimum_size = Vector2(140, 74)
		paste_server_btn.text = "Paste"
		top_bar.add_child(paste_server_btn)
	if default_server_btn == null and top_bar != null:
		default_server_btn = Button.new()
		default_server_btn.name = "DefaultServerBtn"
		default_server_btn.custom_minimum_size = Vector2(166, 74)
		default_server_btn.text = "Default"
		top_bar.add_child(default_server_btn)

	nickname_input.text = Network.my_nickname
	server_url_input.text = Network.server_url
	nickname_input.text_changed.connect(_on_profile_inputs_changed)
	server_url_input.text_changed.connect(_on_profile_inputs_changed)
	nickname_input.focus_exited.connect(_save_profile_inputs)
	server_url_input.focus_exited.connect(_save_profile_inputs)
	if _is_mobile_web:
		nickname_input.gui_input.connect(_on_mobile_line_gui_input.bind(nickname_input, "Enter nickname:", false))
		server_url_input.gui_input.connect(_on_mobile_line_gui_input.bind(server_url_input, "Enter relay server URL (wss://...):", false))
		join_code_input.gui_input.connect(_on_mobile_line_gui_input.bind(join_code_input, "Enter 4-letter room code:", true))

	if paste_server_btn != null:
		paste_server_btn.pressed.connect(_on_paste_server_pressed)
	if default_server_btn != null:
		default_server_btn.pressed.connect(_on_default_server_pressed)
	room_code_output.text = Network.room_code
	copy_link_btn.disabled = (Network.room_code == "")
	start_btn.disabled = true

	_setup_bot_controls_ui()

	_mode_rules_panel = ModeRulesPanel.new()
	_mode_rules_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_rules_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mode_rules_panel.rules_changed.connect(_on_mode_rules_changed)
	var rules_scroll := ScrollContainer.new()
	rules_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rules_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rules_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rules_scroll.add_child(_mode_rules_panel)
	var mount: Node = get_node_or_null("Root/Columns/RightCol/ModeRulesMount")
	if mount != null:
		mount.add_child(rules_scroll)
	else:
		right_col.add_child(rules_scroll)

	_refresh_settings_ui()
	_refresh_players_ui()

	var chat_widget := OnlineChatWidget.new()
	add_child(chat_widget)

	if Network.last_disconnect_reason != "":
		status_label.text = Network.last_disconnect_reason
		Network.last_disconnect_reason = ""
	elif Network.connected:
		status_label.text = "Connected to %s" % Network.connected_url

	var invite_code: String = Network.initial_room_code_from_url
	Network.initial_room_code_from_url = ""

	if invite_code != "":
		join_code_input.text = invite_code
		if Network.active_room_code == invite_code and Network.active_match_started and not Network.connected:
			status_label.text = "Reconnecting to active match %s..." % invite_code
			_ensure_connected_and_run("rejoin", invite_code)
		else:
			if Network.active_room_code != invite_code:
				Network.clear_active_match()
			status_label.text = "Invite code detected: %s. Click Join Room to enter." % invite_code
	elif not Network.connected and Network.room_code == "" and Network.active_room_code != "" and Network.active_match_started:
		var saved_room: String = Network.active_room_code
		join_code_input.text = saved_room
		status_label.text = "Active match %s detected. Reconnecting..." % saved_room
		_ensure_connected_and_run("rejoin", saved_room)

func _exit_tree() -> void:
	if Network.connected_to_server.is_connected(_on_connected_to_server):
		Network.connected_to_server.disconnect(_on_connected_to_server)
	if Network.disconnected_from_server.is_connected(_on_disconnected_from_server):
		Network.disconnected_from_server.disconnect(_on_disconnected_from_server)
	if Network.room_created.is_connected(_on_room_created):
		Network.room_created.disconnect(_on_room_created)
	if Network.room_joined.is_connected(_on_room_joined):
		Network.room_joined.disconnect(_on_room_joined)
	if Network.room_rejoined.is_connected(_on_room_rejoined):
		Network.room_rejoined.disconnect(_on_room_rejoined)
	if Network.peers_updated.is_connected(_on_peers_updated):
		Network.peers_updated.disconnect(_on_peers_updated)
	if Network.message_received.is_connected(_on_message_received):
		Network.message_received.disconnect(_on_message_received)
	if Network.error_received.is_connected(_on_error_received):
		Network.error_received.disconnect(_on_error_received)
	if Network.error_code_received.is_connected(_on_error_code_received):
		Network.error_code_received.disconnect(_on_error_code_received)

func _setup_bot_controls_ui() -> void:
	var center_col: Node = get_node_or_null("Root/Columns/CenterCol")
	if center_col == null:
		return
	players_label.custom_minimum_size = Vector2(0, 356)

	_bot_controls_row = HBoxContainer.new()
	_bot_controls_row.add_theme_constant_override("separation", 12)
	_bot_controls_row.visible = false

	var bot_title := Label.new()
	bot_title.text = "Bots in Room:"
	bot_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_title.add_theme_font_size_override("font_size", 26)
	_bot_controls_row.add_child(bot_title)

	_bot_minus_btn = Button.new()
	_bot_minus_btn.text = "-"
	_bot_minus_btn.custom_minimum_size = Vector2(56, 50)
	_bot_minus_btn.focus_mode = Control.FOCUS_NONE
	_bot_minus_btn.add_theme_font_size_override("font_size", 28)
	_bot_minus_btn.pressed.connect(_on_bot_delta_pressed.bind(-1))
	_bot_controls_row.add_child(_bot_minus_btn)

	_bot_count_lbl = Label.new()
	_bot_count_lbl.text = "0"
	_bot_count_lbl.custom_minimum_size = Vector2(56, 0)
	_bot_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bot_count_lbl.add_theme_font_size_override("font_size", 28)
	_bot_controls_row.add_child(_bot_count_lbl)

	_bot_plus_btn = Button.new()
	_bot_plus_btn.text = "+"
	_bot_plus_btn.custom_minimum_size = Vector2(56, 50)
	_bot_plus_btn.focus_mode = Control.FOCUS_NONE
	_bot_plus_btn.add_theme_font_size_override("font_size", 28)
	_bot_plus_btn.pressed.connect(_on_bot_delta_pressed.bind(1))
	_bot_controls_row.add_child(_bot_plus_btn)

	center_col.add_child(_bot_controls_row)
	center_col.move_child(_bot_controls_row, start_btn.get_index())

func _on_bot_delta_pressed(delta: int) -> void:
	if not Network.is_host() or Network.room_code == "":
		return
	var max_bots: int = maxi(0, 4 - Network.peers.size())
	var next_bots: int = clampi(Network.room_settings.online_bot_count + delta, 0, max_bots)
	if next_bots == Network.room_settings.online_bot_count:
		return
	Network.room_settings.online_bot_count = next_bots
	_refresh_players_ui()
	_on_mode_rules_changed()

func _get_nickname() -> String:
	var nick: String = nickname_input.text.strip_edges()
	return nick if nick != "" else "Player"

func _on_profile_inputs_changed(_new_text: String) -> void:
	Network.my_nickname = _get_nickname()
	var raw_url: String = server_url_input.text.strip_edges()
	if raw_url != "":
		Network.server_url = raw_url

func _save_profile_inputs() -> void:
	Network.my_nickname = _get_nickname()
	var raw_url: String = server_url_input.text.strip_edges()
	if raw_url != "":
		Network.server_url = raw_url
	Network.save_config()

func _ensure_connected_and_run(action: String, code: String = "") -> void:
	_pending_action = action
	_pending_join_code = code
	_save_profile_inputs()
	var raw_url: String = server_url_input.text.strip_edges()
	if raw_url == "":
		_pending_action = ""
		status_label.text = "Enter relay server URL first or click Default (%s)." % UnoNetworkRelay.DEFAULT_SERVER_URL
		return
	var normalized_url: String = UnoNetworkRelay.normalize_server_url(raw_url)
	if Network.connected and Network.connected_url == normalized_url:
		_execute_pending_action()
	else:
		if normalized_url != raw_url:
			status_label.text = "Connecting via WebSocket to %s (from '%s')..." % [normalized_url, raw_url]
		else:
			status_label.text = "Connecting to %s..." % normalized_url
		Network.connect_to_relay(raw_url)

func _execute_pending_action() -> void:
	var act: String = _pending_action
	_pending_action = ""
	if act == "create":
		status_label.text = "Creating room on %s..." % Network.connected_url
		Network.create_room(_get_nickname())
	elif act == "join":
		status_label.text = "Joining room %s on %s..." % [_pending_join_code, Network.connected_url]
		Network.join_room(_pending_join_code, _get_nickname())
	elif act == "rejoin":
		status_label.text = "Rejoining active match %s..." % _pending_join_code
		Network.rejoin_room(_pending_join_code, _get_nickname())

func _on_connected_to_server() -> void:
	status_label.text = "Connected to %s" % Network.connected_url
	if _pending_action != "":
		_execute_pending_action()

func _on_disconnected_from_server() -> void:
	var reason: String = Network.last_disconnect_reason if Network.last_disconnect_reason != "" else "Disconnected from relay server."
	Network.last_disconnect_reason = ""
	status_label.text = reason
	_pending_action = ""
	room_code_output.text = ""
	copy_link_btn.disabled = true
	start_btn.disabled = true
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_room_created(code: String) -> void:
	Network.room_settings.online_bot_count = 0
	room_code_output.text = code
	copy_link_btn.disabled = false
	status_label.text = "Room %s created! Share code or link with friends." % code
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_room_joined(code: String) -> void:
	Network.room_settings.online_bot_count = 0
	room_code_output.text = code
	copy_link_btn.disabled = false
	if Network.assigned_room_name != "" and Network.assigned_room_name != _get_nickname():
		status_label.text = "Joined room %s as %s (duplicate nick). Waiting for host..." % [code, Network.assigned_room_name]
	else:
		status_label.text = "Joined room %s. Waiting for host to start..." % code
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_room_rejoined(code: String, started: bool) -> void:
	room_code_output.text = code
	copy_link_btn.disabled = false
	if started:
		Network.last_game_was_online = true
		get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")
		return
	status_label.text = "Rejoined room %s." % code
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_peers_updated(_peers: Array, _host_id: int) -> void:
	var max_bots: int = maxi(0, 4 - Network.peers.size())
	if Network.room_settings.online_bot_count > max_bots:
		Network.room_settings.online_bot_count = max_bots
	_refresh_players_ui()
	_refresh_settings_ui()
	if Network.is_host() and Network.room_code != "":
		Network.broadcast_action("room_settings", Network.room_settings.to_dict())

func _on_error_received(err_msg: String) -> void:
	status_label.text = "Error: %s" % err_msg

func _on_error_code_received(err_code: String, err_msg: String) -> void:
	if err_code == "ROOM_NOT_FOUND" or err_code == "REJOIN_FAILED":
		if _pending_action == "rejoin":
			_pending_action = ""
		status_label.text = "%s (session cleared)." % err_msg

func _on_message_received(data: Dictionary) -> void:
	var action: String = str(data.get("action", ""))
	var sender_id: int = int(data.get("sender_id", 0))
	if Network.host_id != 0 and sender_id != Network.host_id:
		return
	var payload: Variant = data.get("payload", {})
	if action == "room_settings" and typeof(payload) == TYPE_DICTIONARY:
		Network.room_settings = RoomSettings.from_dict(payload)
		_refresh_settings_ui()
		_refresh_players_ui()
	elif action == "start_game":
		Network.pending_game_state.clear()
		Network.last_game_results.clear()
		if typeof(payload) == TYPE_DICTIONARY:
			var p_dict: Dictionary = payload
			if p_dict.has("settings"):
				Network.room_settings = RoomSettings.from_dict(p_dict["settings"])
			if p_dict.has("initial_state") and typeof(p_dict["initial_state"]) == TYPE_DICTIONARY:
				var init_state: Dictionary = p_dict["initial_state"]
				if not bool(init_state.get("is_game_over", false)):
					Network.pending_game_state = init_state
		Network.last_game_was_online = true
		Network.set_active_match(Network.room_code, true)
		get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")

func _refresh_players_ui() -> void:
	for child in players_label.get_children():
		players_label.remove_child(child)
		child.queue_free()

	if Network.peers.is_empty():
		players_label.text = "No players in room yet"
		if _bot_controls_row != null:
			_bot_controls_row.visible = false
		start_btn.disabled = true
		return

	var max_bots: int = maxi(0, 4 - Network.peers.size())
	var bot_count: int = clampi(Network.room_settings.online_bot_count, 0, max_bots)
	Network.room_settings.online_bot_count = bot_count

	if _bot_controls_row != null:
		_bot_controls_row.visible = true
		_bot_count_lbl.text = str(bot_count)
		var can_edit_bots: bool = Network.is_host()
		_bot_minus_btn.disabled = (not can_edit_bots) or (bot_count <= 0)
		_bot_plus_btn.disabled = (not can_edit_bots) or (bot_count >= max_bots)

	players_label.text = ""
	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("separation", 12)
	players_label.add_child(vbox)

	for p in Network.peers:
		var pid: int = int(p["id"])
		var tag: String = " (Host)" if pid == Network.host_id else ""
		var you: String = " [You]" if pid == Network.player_id else ""
		var offline_tag: String = " [Offline]" if bool(p.get("disconnected", false)) else ""

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)

		var name_lbl := Label.new()
		name_lbl.text = "%s%s%s%s" % [p["name"], tag, you, offline_tag]
		name_lbl.add_theme_font_size_override("font_size", 30)
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_lbl)

		var trophy_icon := StatBadgeIcon.new(StatBadgeIcon.BadgeType.TROPHY, Vector2(30, 30))
		trophy_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(trophy_icon)

		var wins_lbl := Label.new()
		wins_lbl.text = str(Network.get_player_wins(pid))
		wins_lbl.add_theme_font_size_override("font_size", 30)
		wins_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
		row.add_child(wins_lbl)

		var cross_icon := StatBadgeIcon.new(StatBadgeIcon.BadgeType.LOSS_CROSS, Vector2(26, 26))
		cross_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(cross_icon)

		var losses_lbl := Label.new()
		losses_lbl.text = str(Network.get_player_losses(pid))
		losses_lbl.add_theme_font_size_override("font_size", 30)
		losses_lbl.add_theme_color_override("font_color", Color(0.98, 0.35, 0.35))
		row.add_child(losses_lbl)

		vbox.add_child(row)

	for b_idx in range(1, bot_count + 1):
		var bot_row := HBoxContainer.new()
		bot_row.add_theme_constant_override("separation", 10)
		var bot_lbl := Label.new()
		bot_lbl.text = "Bot %d [Bot]" % b_idx
		bot_lbl.add_theme_font_size_override("font_size", 28)
		bot_lbl.add_theme_color_override("font_color", Color(0.68, 0.84, 0.98))
		bot_row.add_child(bot_lbl)
		vbox.add_child(bot_row)

	var total_players: int = Network.peers.size() + bot_count
	start_btn.disabled = not (Network.is_host() and total_players >= 2 and total_players <= 4)

func _refresh_settings_ui() -> void:
	if _mode_rules_panel == null:
		return
	var can_edit: bool = (Network.room_code == "") or Network.is_host()
	var hint: String = "Host controls rules" if not can_edit else ""
	_mode_rules_panel.sync_from_settings(Network.room_settings, can_edit, hint)

func _on_mode_rules_changed() -> void:
	Network.save_config()
	if Network.is_host() and Network.room_code != "":
		Network.broadcast_action("room_settings", Network.room_settings.to_dict())

func _on_host_game_pressed() -> void:
	AppOverlay.request_web_fullscreen_if_mobile()
	_ensure_connected_and_run("create")

func _on_join_game_pressed() -> void:
	AppOverlay.request_web_fullscreen_if_mobile()
	var raw_code: String = join_code_input.text.strip_edges()
	if raw_code.contains("room="):
		var parts: PackedStringArray = raw_code.split("room=", true, 1)
		if parts.size() == 2:
			raw_code = parts[1].split("&", true, 1)[0]
	var code: String = raw_code.strip_edges().to_upper()
	join_code_input.text = code
	if code == "":
		status_label.text = "Enter a 4-character room code first."
		return
	_ensure_connected_and_run("join", code)

func _on_paste_server_pressed() -> void:
	var pasted: String = DisplayServer.clipboard_get().strip_edges()
	if pasted == "" and OS.has_feature("web"):
		var res: Variant = JavaScriptBridge.eval("window.prompt('Paste relay server URL (wss://...):', '')", true)
		if typeof(res) == TYPE_STRING:
			pasted = str(res).strip_edges()
	if pasted == "":
		status_label.text = "Clipboard is empty. Type URL or click Default."
		return
	var normalized: String = UnoNetworkRelay.normalize_server_url(pasted)
	server_url_input.text = normalized if normalized != "" else pasted
	_save_profile_inputs()
	status_label.text = "Server URL pasted: %s" % server_url_input.text

func _on_default_server_pressed() -> void:
	server_url_input.text = UnoNetworkRelay.DEFAULT_SERVER_URL
	_save_profile_inputs()
	status_label.text = "Default relay server selected: %s" % UnoNetworkRelay.DEFAULT_SERVER_URL

func _on_copy_link_pressed() -> void:
	var link: String = Network.get_invite_link()
	if link == "":
		status_label.text = "Create or join a room first."
		return
	var copied: bool = Network.copy_text_to_clipboard(link)
	if copied:
		status_label.text = "Invite copied: %s" % link
	else:
		status_label.text = "Copy from prompt or share code: %s" % Network.room_code

func _on_mobile_line_gui_input(event: InputEvent, line: LineEdit, prompt_title: String, uppercase_val: bool) -> void:
	if not _is_mobile_web:
		return
	if not (event is InputEventScreenTouch and event.pressed):
		return
	var now: int = Time.get_ticks_msec()
	if now - _last_prompt_msec < 450:
		return
	_last_prompt_msec = now
	line.accept_event()
	line.release_focus()
	var res: Variant = JavaScriptBridge.eval("window.prompt(%s, %s)" % [JSON.stringify(prompt_title), JSON.stringify(line.text)], true)
	if typeof(res) == TYPE_STRING:
		var cleaned: String = str(res).strip_edges()
		if uppercase_val:
			if cleaned.contains("room="):
				var parts: PackedStringArray = cleaned.split("room=", true, 1)
				if parts.size() == 2:
					cleaned = parts[1].split("&", true, 1)[0].strip_edges()
			cleaned = cleaned.to_upper()
		elif line == server_url_input and cleaned != "":
			var norm: String = UnoNetworkRelay.normalize_server_url(cleaned)
			if norm != "":
				cleaned = norm
		line.text = cleaned
		_on_profile_inputs_changed(cleaned)
		_save_profile_inputs()

func _on_back_pressed() -> void:
	_save_profile_inputs()
	Network.leave_room()
	get_tree().change_scene_to_file("res://menu.tscn")

func _on_start_game_pressed() -> void:
	AppOverlay.request_web_fullscreen_if_mobile()
	var max_bots: int = maxi(0, 4 - Network.peers.size())
	var bot_count: int = clampi(Network.room_settings.online_bot_count, 0, max_bots)
	Network.room_settings.online_bot_count = bot_count
	var total_players: int = Network.peers.size() + bot_count
	if not Network.is_host() or total_players < 2:
		status_label.text = "Need at least 2 players (or add a bot) to start."
		return
	Network.pending_game_state.clear()
	Network.last_game_results.clear()
	Network.last_game_was_online = true
	Network.broadcast_action("start_game", { "settings": Network.room_settings.to_dict() })
	get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")
