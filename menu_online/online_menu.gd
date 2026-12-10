extends Node2D

@onready var nickname_input: LineEdit = $Root/TopBar/NicknameLine
@onready var server_url_input: LineEdit = $Root/TopBar/ServerUrlLine
@onready var paste_server_btn: Button = $Root/TopBar/PasteBtn
@onready var default_server_btn: Button = $Root/TopBar/DefaultServerBtn
@onready var status_label: Label = $Root/StatusLabel

@onready var host_btn: Button = $Root/Columns/LeftCol/HostGame
@onready var room_code_output: LineEdit = $Root/Columns/LeftCol/RoomCodeRow/ServerIp
@onready var copy_link_btn: Button = $Root/Columns/LeftCol/RoomCodeRow/CopyLinkBtn
@onready var join_btn: Button = $Root/Columns/LeftCol/JoinGame
@onready var join_code_input: LineEdit = $Root/Columns/LeftCol/CodeLine

@onready var players_label: Label = $Root/Columns/CenterCol/ConnectedPlayers
@onready var start_btn: Button = $Root/Columns/CenterCol/StartGame

@onready var open_market_cb: CheckBox = $Root/Columns/RightCol/OpenMarketCheck
@onready var instant_refill_cb: CheckBox = $Root/Columns/RightCol/InstantRefillCheck
@onready var blind_trade_cb: CheckBox = $Root/Columns/RightCol/BlindTradeCheck
@onready var stacking_cb: CheckBox = $Root/Columns/RightCol/StackingCheck

var _pending_action: String = "" # "create" or "join"
var _pending_join_code: String = ""
var _syncing_settings_ui: bool = false
var _is_mobile_web: bool = false
var _last_prompt_msec: int = 0

func _ready() -> void:
	Network.connected_to_server.connect(_on_connected_to_server)
	Network.disconnected_from_server.connect(_on_disconnected_from_server)
	Network.room_created.connect(_on_room_created)
	Network.room_joined.connect(_on_room_joined)
	Network.peers_updated.connect(_on_peers_updated)
	Network.message_received.connect(_on_message_received)
	Network.error_received.connect(_on_error_received)

	if OS.has_feature("web"):
		var mob = JavaScriptBridge.eval("/Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(navigator.userAgent)", true)
		_is_mobile_web = bool(mob) or DisplayServer.is_touchscreen_available()

	nickname_input.text = Network.my_nickname
	server_url_input.text = Network.server_url
	nickname_input.text_changed.connect(_on_profile_inputs_changed)
	server_url_input.text_changed.connect(_on_profile_inputs_changed)
	nickname_input.focus_exited.connect(_save_profile_inputs)
	server_url_input.focus_exited.connect(_save_profile_inputs)
	nickname_input.gui_input.connect(_on_mobile_line_gui_input.bind(nickname_input, "Enter nickname:", false))
	server_url_input.gui_input.connect(_on_mobile_line_gui_input.bind(server_url_input, "Enter relay server URL (wss://...):", false))
	join_code_input.gui_input.connect(_on_mobile_line_gui_input.bind(join_code_input, "Enter 4-letter room code:", true))

	paste_server_btn.pressed.connect(_on_paste_server_pressed)
	default_server_btn.pressed.connect(_on_default_server_pressed)
	room_code_output.text = Network.room_code
	copy_link_btn.disabled = (Network.room_code == "")
	start_btn.disabled = true
	_refresh_settings_ui()
	_refresh_players_ui()

	if Network.last_disconnect_reason != "":
		status_label.text = Network.last_disconnect_reason
		Network.last_disconnect_reason = ""
	elif Network.connected:
		status_label.text = "Connected to %s" % Network.connected_url

	if Network.initial_room_code_from_url != "":
		join_code_input.text = Network.initial_room_code_from_url
		Network.initial_room_code_from_url = ""
		status_label.text = "Invite code detected: %s. Click Join to enter." % join_code_input.text

func _exit_tree() -> void:
	if Network.connected_to_server.is_connected(_on_connected_to_server):
		Network.connected_to_server.disconnect(_on_connected_to_server)
	if Network.disconnected_from_server.is_connected(_on_disconnected_from_server):
		Network.disconnected_from_server.disconnect(_on_disconnected_from_server)
	if Network.room_created.is_connected(_on_room_created):
		Network.room_created.disconnect(_on_room_created)
	if Network.room_joined.is_connected(_on_room_joined):
		Network.room_joined.disconnect(_on_room_joined)
	if Network.peers_updated.is_connected(_on_peers_updated):
		Network.peers_updated.disconnect(_on_peers_updated)
	if Network.message_received.is_connected(_on_message_received):
		Network.message_received.disconnect(_on_message_received)
	if Network.error_received.is_connected(_on_error_received):
		Network.error_received.disconnect(_on_error_received)

func _get_nickname() -> String:
	var nick := nickname_input.text.strip_edges()
	return nick if nick != "" else "Player"

func _on_profile_inputs_changed(_new_text: String) -> void:
	Network.my_nickname = _get_nickname()
	var raw_url := server_url_input.text.strip_edges()
	if raw_url != "":
		Network.server_url = raw_url

func _save_profile_inputs() -> void:
	Network.my_nickname = _get_nickname()
	var raw_url := server_url_input.text.strip_edges()
	if raw_url != "":
		Network.server_url = raw_url
	Network.save_config()

func _ensure_connected_and_run(action: String, code: String = "") -> void:
	_pending_action = action
	_pending_join_code = code
	_save_profile_inputs()
	var raw_url := server_url_input.text.strip_edges()
	if raw_url == "":
		_pending_action = ""
		status_label.text = "Enter relay server URL first or click Default (%s)." % UnoNetworkRelay.DEFAULT_SERVER_URL
		return
	var normalized_url := UnoNetworkRelay.normalize_server_url(raw_url)
	if Network.connected and Network.connected_url == normalized_url:
		_execute_pending_action()
	else:
		if normalized_url != raw_url:
			status_label.text = "Connecting via WebSocket to %s (from '%s')..." % [normalized_url, raw_url]
		else:
			status_label.text = "Connecting to %s..." % normalized_url
		Network.connect_to_relay(raw_url)

func _execute_pending_action() -> void:
	var act := _pending_action
	_pending_action = ""
	if act == "create":
		status_label.text = "Creating room on %s..." % Network.connected_url
		Network.create_room(_get_nickname())
	elif act == "join":
		status_label.text = "Joining room %s on %s..." % [_pending_join_code, Network.connected_url]
		Network.join_room(_pending_join_code, _get_nickname())

func _on_connected_to_server() -> void:
	status_label.text = "Connected to %s" % Network.connected_url
	if _pending_action != "":
		_execute_pending_action()

func _on_disconnected_from_server() -> void:
	var reason := Network.last_disconnect_reason if Network.last_disconnect_reason != "" else "Disconnected from relay server."
	Network.last_disconnect_reason = ""
	status_label.text = reason
	_pending_action = ""
	room_code_output.text = ""
	copy_link_btn.disabled = true
	start_btn.disabled = true
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_room_created(code: String) -> void:
	room_code_output.text = code
	copy_link_btn.disabled = false
	status_label.text = "Room %s created! Share code or link with friends." % code
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_room_joined(code: String) -> void:
	room_code_output.text = code
	copy_link_btn.disabled = false
	status_label.text = "Joined room %s. Waiting for host to start..." % code
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_peers_updated(_peers: Array, _host_id: int) -> void:
	_refresh_players_ui()
	_refresh_settings_ui()
	if Network.is_host() and Network.room_code != "":
		Network.broadcast_action("room_settings", Network.room_settings.to_dict())

func _on_error_received(err_msg: String) -> void:
	status_label.text = "Error: %s" % err_msg

func _on_message_received(data: Dictionary) -> void:
	var action := str(data.get("action", ""))
	var payload = data.get("payload", {})
	if action == "room_settings" and typeof(payload) == TYPE_DICTIONARY:
		Network.room_settings = RoomSettings.from_dict(payload)
		_refresh_settings_ui()
	elif action == "start_game":
		if typeof(payload) == TYPE_DICTIONARY and payload.has("settings"):
			Network.room_settings = RoomSettings.from_dict(payload["settings"])
		if typeof(payload) == TYPE_DICTIONARY and payload.has("initial_state"):
			Network.pending_game_state = payload["initial_state"]
		Network.last_game_was_online = true
		get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")

func _refresh_players_ui() -> void:
	if Network.peers.is_empty():
		players_label.text = "No players in room yet"
		start_btn.disabled = true
		return
	var lines := []
	for p in Network.peers:
		var tag := " (Host)" if p["id"] == Network.host_id else ""
		var you := " [You]" if p["id"] == Network.player_id else ""
		lines.append("%s%s%s" % [p["name"], tag, you])
	players_label.text = "\n".join(lines)
	start_btn.disabled = not (Network.is_host() and Network.peers.size() >= 2)

func _refresh_settings_ui() -> void:
	_syncing_settings_ui = true
	var rs := Network.room_settings
	open_market_cb.button_pressed = rs.enable_open_market
	instant_refill_cb.button_pressed = rs.instant_market_refill
	blind_trade_cb.button_pressed = rs.enable_blind_trade
	stacking_cb.button_pressed = rs.enable_stacking

	var can_edit := (Network.room_code == "") or Network.is_host()
	open_market_cb.disabled = not can_edit
	instant_refill_cb.disabled = not can_edit
	blind_trade_cb.disabled = not can_edit
	stacking_cb.disabled = not can_edit
	_syncing_settings_ui = false

func _on_setting_toggled(_pressed: bool) -> void:
	if _syncing_settings_ui:
		return
	var rs := Network.room_settings
	rs.enable_open_market = open_market_cb.button_pressed
	rs.instant_market_refill = instant_refill_cb.button_pressed
	rs.enable_blind_trade = blind_trade_cb.button_pressed
	rs.enable_stacking = stacking_cb.button_pressed
	if Network.is_host() and Network.room_code != "":
		Network.broadcast_action("room_settings", rs.to_dict())

func _on_host_game_pressed() -> void:
	_ensure_connected_and_run("create")

func _on_join_game_pressed() -> void:
	var raw_code := join_code_input.text.strip_edges()
	if raw_code.contains("room="):
		var parts := raw_code.split("room=", true, 1)
		if parts.size() == 2:
			raw_code = parts[1].split("&", true, 1)[0]
	var code := raw_code.strip_edges().to_upper()
	join_code_input.text = code
	if code == "":
		status_label.text = "Enter a 4-character room code first."
		return
	_ensure_connected_and_run("join", code)

func _on_paste_server_pressed() -> void:
	var pasted := DisplayServer.clipboard_get().strip_edges()
	if pasted == "" and OS.has_feature("web"):
		var res = JavaScriptBridge.eval("window.prompt('Paste relay server URL (wss://...):', '')", true)
		if typeof(res) == TYPE_STRING:
			pasted = res.strip_edges()
	if pasted == "":
		status_label.text = "Clipboard is empty. Type URL or click Default."
		return
	var normalized := UnoNetworkRelay.normalize_server_url(pasted)
	server_url_input.text = normalized if normalized != "" else pasted
	_save_profile_inputs()
	status_label.text = "Server URL pasted: %s" % server_url_input.text

func _on_default_server_pressed() -> void:
	server_url_input.text = UnoNetworkRelay.DEFAULT_SERVER_URL
	_save_profile_inputs()
	status_label.text = "Default relay server selected: %s" % UnoNetworkRelay.DEFAULT_SERVER_URL

func _on_copy_link_pressed() -> void:
	var link := Network.get_invite_link()
	if link == "":
		status_label.text = "Create or join a room first."
		return
	var copied := Network.copy_text_to_clipboard(link)
	if copied:
		status_label.text = "Invite copied: %s" % link
	else:
		status_label.text = "Copy from prompt or share code: %s" % Network.room_code

func _on_mobile_line_gui_input(event: InputEvent, line: LineEdit, prompt_title: String, uppercase_val: bool) -> void:
	if not _is_mobile_web:
		return
	var tapped := false
	if event is InputEventScreenTouch and event.pressed:
		tapped = true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tapped = true
	if not tapped:
		return
	var now := Time.get_ticks_msec()
	if now - _last_prompt_msec < 450:
		return
	_last_prompt_msec = now
	line.accept_event()
	line.release_focus()
	var res = JavaScriptBridge.eval("window.prompt(%s, %s)" % [JSON.stringify(prompt_title), JSON.stringify(line.text)], true)
	if typeof(res) == TYPE_STRING:
		var cleaned := res.strip_edges()
		if uppercase_val:
			if cleaned.contains("room="):
				var parts := cleaned.split("room=", true, 1)
				if parts.size() == 2:
					cleaned = parts[1].split("&", true, 1)[0].strip_edges()
			cleaned = cleaned.to_upper()
		elif line == server_url_input and cleaned != "":
			var norm := UnoNetworkRelay.normalize_server_url(cleaned)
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
	if not Network.is_host() or Network.peers.size() < 2:
		status_label.text = "Need at least 2 players in the room to start."
		return
	Network.last_game_was_online = true
	Network.broadcast_action("start_game", { "settings": Network.room_settings.to_dict() })
	get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")
