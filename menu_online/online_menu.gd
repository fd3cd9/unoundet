extends Node2D

@onready var nickname_input: LineEdit = $Root/TopBar/NicknameLine
@onready var relay_settings_btn: Button = $Root/TopBar/RelaySettingsBtn
@onready var status_label: Label = $Root/StatusBar/StatusMargin/StatusLabel

@onready var host_btn: Button = $Root/Columns/LeftCard/LeftMargin/LeftCol/HostGame
@onready var room_code_output: LineEdit = $Root/Columns/LeftCard/LeftMargin/LeftCol/RoomCodeRow/ServerIp
@onready var copy_link_btn: Button = $Root/Columns/LeftCard/LeftMargin/LeftCol/RoomCodeRow/CopyLinkBtn
@onready var join_btn: Button = $Root/Columns/LeftCard/LeftMargin/LeftCol/JoinGame
@onready var join_code_input: LineEdit = $Root/Columns/LeftCard/LeftMargin/LeftCol/CodeLine
@onready var relay_hint_label: Label = $Root/Columns/LeftCard/LeftMargin/LeftCol/RelayHintLabel

@onready var center_col: VBoxContainer = $Root/Columns/CenterCard/CenterMargin/CenterCol
@onready var players_label: Label = $Root/Columns/CenterCard/CenterMargin/CenterCol/PlayersBackdrop/PlayersMargin/ConnectedPlayers
@onready var start_btn: Button = $Root/Columns/CenterCard/CenterMargin/CenterCol/StartGame

@onready var right_col: VBoxContainer = $Root/Columns/RightCard/RightMargin/RightCol

var _pending_action: String = "" # "create" or "join"
var _pending_join_code: String = ""
var _mode_rules_panel: ModeRulesPanel
var _relay_modal: RelaySettingsModal
var _bot_controls_row: HBoxContainer = null
var _bot_minus_btn: Button = null
var _bot_plus_btn: Button = null
var _bot_count_lbl: Label = null

var _sb_player_row: StyleBoxFlat
var _sb_player_row_you: StyleBoxFlat
var _sb_player_row_bot: StyleBoxFlat
var _sb_team1_box: StyleBoxFlat
var _sb_team2_box: StyleBoxFlat
var _sb_team_unassigned_box: StyleBoxFlat

func _enter_active_match_scene() -> void:
	if is_inside_tree():
		get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")

func _ready() -> void:
	var already_in_started_match: bool = (
		Network.connected
		and Network.room_code != ""
		and Network.active_room_code == Network.room_code
		and Network.active_match_started
	)
	if already_in_started_match:
		Network.last_game_results.clear()
		Network.last_game_was_online = true
		call_deferred("_enter_active_match_scene")
		return

	Network.pending_game_state.clear()
	Network.last_game_results.clear()

	_init_row_styles()

	Network.connected_to_server.connect(_on_connected_to_server)
	Network.disconnected_from_server.connect(_on_disconnected_from_server)
	Network.room_created.connect(_on_room_created)
	Network.room_joined.connect(_on_room_joined)
	Network.room_rejoined.connect(_on_room_rejoined)
	Network.peers_updated.connect(_on_peers_updated)
	Network.message_received.connect(_on_message_received)
	Network.error_received.connect(_on_error_received)
	Network.error_code_received.connect(_on_error_code_received)

	nickname_input.text = Network.my_nickname
	nickname_input.text_changed.connect(_on_profile_inputs_changed)
	nickname_input.focus_exited.connect(_save_profile_inputs)
	UiUtils.bind_mobile_web_prompt(nickname_input, tr("Enter nickname:"), _apply_mobile_line_text.bind(nickname_input, false))
	UiUtils.bind_mobile_web_prompt(join_code_input, tr("Enter 4-letter room code:"), _apply_mobile_line_text.bind(join_code_input, true))

	_relay_modal = RelaySettingsModal.new()
	_relay_modal.url_saved.connect(_on_relay_url_saved)
	_relay_modal.status_message.connect(func(msg: String) -> void: status_label.text = msg)
	add_child(_relay_modal)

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
	var mount: Node = get_node_or_null("Root/Columns/RightCard/RightMargin/RightCol/ModeRulesMount")
	if mount != null:
		mount.add_child(rules_scroll)
	else:
		right_col.add_child(rules_scroll)

	_refresh_relay_hint()
	_refresh_settings_ui()
	_refresh_players_ui()

	var chat_widget := OnlineChatWidget.new()
	add_child(chat_widget)

	if Network.last_disconnect_reason != "":
		status_label.text = Network.last_disconnect_reason
		Network.last_disconnect_reason = ""
	elif Network.connected:
		status_label.text = tr("Connected to %s") % Network.connected_url

	var invite_code: String = Network.initial_room_code_from_url
	Network.initial_room_code_from_url = ""

	if invite_code != "":
		join_code_input.text = invite_code
		if Network.active_room_code == invite_code and Network.active_match_started and not Network.connected:
			status_label.text = tr("Reconnecting to active match %s...") % invite_code
			_ensure_connected_and_run("rejoin", invite_code)
		else:
			if Network.active_room_code != invite_code:
				Network.clear_active_match()
			status_label.text = tr("Invite code detected: %s. Click Join Room to enter.") % invite_code
	elif not Network.connected and Network.room_code == "" and Network.active_room_code != "" and Network.active_match_started:
		var saved_room: String = Network.active_room_code
		join_code_input.text = saved_room
		status_label.text = tr("Active match %s detected. Reconnecting...") % saved_room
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

func _init_row_styles() -> void:
	_sb_player_row = StyleBoxFlat.new()
	_sb_player_row.bg_color = Color(0.11, 0.14, 0.21, 0.92)
	_sb_player_row.border_color = Color(0.28, 0.35, 0.48, 0.72)
	_sb_player_row.set_border_width_all(2)
	_sb_player_row.set_corner_radius_all(10)

	_sb_player_row_you = StyleBoxFlat.new()
	_sb_player_row_you.bg_color = Color(0.18, 0.17, 0.10, 0.94)
	_sb_player_row_you.border_color = Color(0.95, 0.80, 0.22, 0.90)
	_sb_player_row_you.set_border_width_all(2)
	_sb_player_row_you.set_corner_radius_all(10)

	_sb_player_row_bot = StyleBoxFlat.new()
	_sb_player_row_bot.bg_color = Color(0.09, 0.14, 0.22, 0.86)
	_sb_player_row_bot.border_color = Color(0.30, 0.50, 0.72, 0.65)
	_sb_player_row_bot.set_border_width_all(2)
	_sb_player_row_bot.set_corner_radius_all(10)

	_sb_team1_box = StyleBoxFlat.new()
	_sb_team1_box.bg_color = Color(0.07, 0.15, 0.14, 0.82)
	_sb_team1_box.border_color = Color(0.26, 0.86, 0.68, 0.72)
	_sb_team1_box.set_border_width_all(2)
	_sb_team1_box.set_corner_radius_all(12)

	_sb_team2_box = StyleBoxFlat.new()
	_sb_team2_box.bg_color = Color(0.18, 0.11, 0.10, 0.82)
	_sb_team2_box.border_color = Color(0.95, 0.58, 0.30, 0.72)
	_sb_team2_box.set_border_width_all(2)
	_sb_team2_box.set_corner_radius_all(12)

	_sb_team_unassigned_box = StyleBoxFlat.new()
	_sb_team_unassigned_box.bg_color = Color(0.12, 0.13, 0.17, 0.78)
	_sb_team_unassigned_box.border_color = Color(0.45, 0.50, 0.60, 0.60)
	_sb_team_unassigned_box.set_border_width_all(2)
	_sb_team_unassigned_box.set_corner_radius_all(12)

func _setup_bot_controls_ui() -> void:
	if center_col == null:
		return

	_bot_controls_row = HBoxContainer.new()
	_bot_controls_row.add_theme_constant_override("separation", 12)
	_bot_controls_row.visible = false

	var bot_title := Label.new()
	bot_title.text = tr("Bots in Room:")
	bot_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_title.add_theme_font_size_override("font_size", 24)
	bot_title.add_theme_color_override("font_color", Color(0.86, 0.91, 0.98))
	_bot_controls_row.add_child(bot_title)

	_bot_minus_btn = Button.new()
	_bot_minus_btn.text = "-"
	_bot_minus_btn.custom_minimum_size = Vector2(54, 48)
	_bot_minus_btn.focus_mode = Control.FOCUS_NONE
	_bot_minus_btn.add_theme_font_size_override("font_size", 26)
	_bot_minus_btn.pressed.connect(_on_bot_delta_pressed.bind(-1))
	_bot_controls_row.add_child(_bot_minus_btn)

	_bot_count_lbl = Label.new()
	_bot_count_lbl.text = "0"
	_bot_count_lbl.custom_minimum_size = Vector2(48, 0)
	_bot_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bot_count_lbl.add_theme_font_size_override("font_size", 26)
	_bot_controls_row.add_child(_bot_count_lbl)

	_bot_plus_btn = Button.new()
	_bot_plus_btn.text = "+"
	_bot_plus_btn.custom_minimum_size = Vector2(54, 48)
	_bot_plus_btn.focus_mode = Control.FOCUS_NONE
	_bot_plus_btn.add_theme_font_size_override("font_size", 26)
	_bot_plus_btn.pressed.connect(_on_bot_delta_pressed.bind(1))
	_bot_controls_row.add_child(_bot_plus_btn)

	center_col.add_child(_bot_controls_row)
	center_col.move_child(_bot_controls_row, start_btn.get_index())

func _refresh_relay_hint() -> void:
	var url: String = Network.server_url.strip_edges()
	if url == "":
		url = UnoNetworkRelay.DEFAULT_SERVER_URL
	var short_host: String = url.replace("wss://", "").replace("ws://", "")
	if relay_hint_label != null:
		relay_hint_label.text = tr("Relay: %s") % short_host
		relay_hint_label.tooltip_text = url
	if relay_settings_btn != null:
		relay_settings_btn.tooltip_text = tr("Active relay: %s") % url

func _on_relay_settings_pressed() -> void:
	if _relay_modal != null:
		_relay_modal.open_with_url(Network.server_url)

func _on_relay_url_saved(new_url: String) -> void:
	Network.server_url = new_url
	Network.save_config()
	_refresh_relay_hint()
	status_label.text = tr("Relay server updated: %s") % new_url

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
	return nick if nick != "" else tr("Player")

func _on_profile_inputs_changed(_new_text: String) -> void:
	Network.my_nickname = _get_nickname()

func _save_profile_inputs() -> void:
	Network.my_nickname = _get_nickname()
	Network.save_config()

func _ensure_connected_and_run(action: String, code: String = "") -> void:
	_pending_action = action
	_pending_join_code = code
	_save_profile_inputs()
	var raw_url: String = Network.server_url.strip_edges()
	if raw_url == "":
		_pending_action = ""
		status_label.text = tr("Open Server Settings to enter a relay URL or use default.")
		return
	var normalized_url: String = UnoNetworkRelay.normalize_server_url(raw_url)
	if Network.connected and Network.connected_url == normalized_url:
		_execute_pending_action()
	else:
		if normalized_url != raw_url:
			status_label.text = tr("Connecting via WebSocket to %s (from '%s')...") % [normalized_url, raw_url]
		else:
			status_label.text = tr("Connecting to %s...") % normalized_url
		Network.connect_to_relay(raw_url)

func _execute_pending_action() -> void:
	var act: String = _pending_action
	_pending_action = ""
	if act == "create":
		status_label.text = tr("Creating room on %s...") % Network.connected_url
		Network.create_room(_get_nickname())
	elif act == "join":
		status_label.text = tr("Joining room %s on %s...") % [_pending_join_code, Network.connected_url]
		Network.join_room(_pending_join_code, _get_nickname())
	elif act == "rejoin":
		status_label.text = tr("Rejoining active match %s...") % _pending_join_code
		Network.rejoin_room(_pending_join_code, _get_nickname())

func _on_connected_to_server() -> void:
	status_label.text = tr("Connected to %s") % Network.connected_url
	_refresh_relay_hint()
	if _pending_action != "":
		_execute_pending_action()

func _on_disconnected_from_server() -> void:
	var reason: String = Network.last_disconnect_reason if Network.last_disconnect_reason != "" else tr("Disconnected from relay server.")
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
	Network.room_settings.online_team_assignments.clear()
	Network.room_settings.online_bots_team1 = 0
	Network.room_settings.online_bots_team2 = 0
	room_code_output.text = code
	copy_link_btn.disabled = false
	status_label.text = tr("Room %s created! Share code or link with friends.") % code
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_room_joined(code: String) -> void:
	Network.room_settings.online_bot_count = 0
	Network.room_settings.online_team_assignments.clear()
	Network.room_settings.online_bots_team1 = 0
	Network.room_settings.online_bots_team2 = 0
	room_code_output.text = code
	copy_link_btn.disabled = false
	if Network.assigned_room_name != "" and Network.assigned_room_name != _get_nickname():
		status_label.text = tr("Joined room %s as %s (duplicate nick). Waiting for host...") % [code, Network.assigned_room_name]
	else:
		status_label.text = tr("Joined room %s. Waiting for host to start...") % code
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_room_rejoined(code: String, started: bool) -> void:
	room_code_output.text = code
	copy_link_btn.disabled = false
	if started:
		Network.last_game_was_online = true
		get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")
		return
	status_label.text = tr("Rejoined room %s.") % code
	_refresh_settings_ui()
	_refresh_players_ui()

func _on_peers_updated(_peers: Array, _host_id: int) -> void:
	var max_bots: int = maxi(0, 4 - Network.peers.size())
	if Network.room_settings.online_bot_count > max_bots:
		Network.room_settings.online_bot_count = max_bots
	_clamp_2v2_assignments()
	_refresh_players_ui()
	_refresh_settings_ui()
	if Network.is_host() and Network.room_code != "":
		Network.broadcast_action("room_settings", Network.room_settings.to_dict())

func _on_error_received(err_msg: String) -> void:
	status_label.text = tr("Error: %s") % err_msg

func _on_error_code_received(err_code: String, err_msg: String) -> void:
	if err_code == "ROOM_NOT_FOUND" or err_code == "REJOIN_FAILED":
		if _pending_action == "rejoin":
			_pending_action = ""
		status_label.text = tr("%s (session cleared).") % err_msg

func _on_message_received(data: Dictionary) -> void:
	var action: String = str(data.get("action", ""))
	var sender_id: int = int(data.get("sender_id", 0))
	var payload: Variant = data.get("payload", {})
	if action == "set_team" and Network.is_host() and typeof(payload) == TYPE_DICTIONARY:
		_apply_player_team_on_host(sender_id, int(payload.get("team", 0)))
		return
	if Network.host_id != 0 and sender_id != Network.host_id:
		return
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
			if p_dict.has("team_map") and typeof(p_dict["team_map"]) == TYPE_DICTIONARY:
				Network.room_settings.online_team_assignments.clear()
				var raw_tm: Dictionary = p_dict["team_map"]
				for k in raw_tm:
					var tv: int = clampi(int(raw_tm[k]), 0, 2)
					if tv == 1 or tv == 2:
						Network.room_settings.online_team_assignments[str(k)] = tv
			if p_dict.has("initial_state") and typeof(p_dict["initial_state"]) == TYPE_DICTIONARY:
				var init_state: Dictionary = p_dict["initial_state"]
				if not bool(init_state.get("is_game_over", false)):
					Network.pending_game_state = init_state
		Network.local_is_team_2v2 = Network.room_settings.is_team_2v2()
		Network.last_game_was_online = true
		Network.set_active_match(Network.room_code, true)
		get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")

func _build_player_card(sb: StyleBoxFlat) -> Array:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", sb)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	card.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)
	return [card, row]

func _count_humans_in_team(team_id: int, exclude_pid: int = -1) -> int:
	var cnt: int = 0
	for p in Network.peers:
		var pid: int = int(p["id"])
		if pid == exclude_pid:
			continue
		if int(Network.room_settings.online_team_assignments.get(str(pid), 0)) == team_id:
			cnt += 1
	return cnt

func _get_team_bots(team_id: int) -> int:
	return Network.room_settings.online_bots_team1 if team_id == 1 else Network.room_settings.online_bots_team2

func _set_team_bots(team_id: int, val: int) -> void:
	var max_b: int = maxi(0, 2 - _count_humans_in_team(team_id))
	var clamped: int = clampi(val, 0, max_b)
	if team_id == 1:
		Network.room_settings.online_bots_team1 = clamped
	else:
		Network.room_settings.online_bots_team2 = clamped

func _clamp_2v2_assignments() -> void:
	var valid_ids: Dictionary = {}
	for p in Network.peers:
		valid_ids[str(int(p["id"]))] = true
	var to_remove: Array = []
	for k in Network.room_settings.online_team_assignments.keys():
		if not valid_ids.has(str(k)):
			to_remove.append(k)
	for k in to_remove:
		Network.room_settings.online_team_assignments.erase(k)
	var counts := { 1: 0, 2: 0 }
	for p in Network.peers:
		var key: String = str(int(p["id"]))
		var tid: int = int(Network.room_settings.online_team_assignments.get(key, 0))
		if tid == 1 or tid == 2:
			if int(counts[tid]) >= 2:
				Network.room_settings.online_team_assignments.erase(key)
			else:
				counts[tid] = int(counts[tid]) + 1
	Network.room_settings.online_bots_team1 = clampi(Network.room_settings.online_bots_team1, 0, maxi(0, 2 - int(counts[1])))
	Network.room_settings.online_bots_team2 = clampi(Network.room_settings.online_bots_team2, 0, maxi(0, 2 - int(counts[2])))

func _apply_player_team_on_host(pid: int, team_id: int) -> void:
	if not Network.is_host():
		return
	var found_peer: bool = false
	for p in Network.peers:
		if int(p["id"]) == pid:
			found_peer = true
			break
	if not found_peer or not (team_id in [0, 1, 2]):
		return
	var key: String = str(pid)
	if team_id == 0:
		Network.room_settings.online_team_assignments.erase(key)
	else:
		var other_humans: int = _count_humans_in_team(team_id, pid)
		if other_humans >= 2:
			return
		Network.room_settings.online_team_assignments[key] = team_id
		var cur_bots: int = _get_team_bots(team_id)
		if other_humans + 1 + cur_bots > 2:
			_set_team_bots(team_id, maxi(0, 2 - (other_humans + 1)))
	_refresh_players_ui()
	_on_mode_rules_changed()

func _on_join_team_pressed(team_id: int) -> void:
	if Network.room_code == "":
		return
	if Network.is_host():
		_apply_player_team_on_host(Network.player_id, team_id)
	else:
		Network.broadcast_action("set_team", { "team": team_id })

func _on_team_bot_delta_pressed(team_id: int, delta: int) -> void:
	if not Network.is_host() or Network.room_code == "":
		return
	var prev: int = _get_team_bots(team_id)
	_set_team_bots(team_id, prev + delta)
	if _get_team_bots(team_id) == prev:
		return
	_refresh_players_ui()
	_on_mode_rules_changed()

func _append_peer_card_to(container: VBoxContainer, p: Dictionary, font_sz: int = 26) -> void:
	var pid: int = int(p["id"])
	var is_you: bool = (pid == Network.player_id)
	var tag: String = " %s" % tr("(Host)") if pid == Network.host_id else ""
	var you: String = " %s" % tr("[You]") if is_you else ""
	var offline_tag: String = " %s" % tr("[Offline]") if bool(p.get("disconnected", false)) else ""
	var pair: Array = _build_player_card(_sb_player_row_you if is_you else _sb_player_row)
	var card: PanelContainer = pair[0]
	var row: HBoxContainer = pair[1]
	var name_lbl := Label.new()
	name_lbl.text = "%s%s%s%s" % [p["name"], tag, you, offline_tag]
	name_lbl.add_theme_font_size_override("font_size", font_sz)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.65) if is_you else Color(0.95, 0.97, 1.0))
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(name_lbl)
	UiUtils.append_wl_badges(row, Network.get_player_wins(pid), Network.get_player_losses(pid), Vector2(26, 26), Vector2(22, 22), font_sz - 2)
	container.add_child(card)

func _build_team_section(team_id: int, bot_offset: int) -> Dictionary:
	var humans: Array = []
	for p in Network.peers:
		if int(Network.room_settings.online_team_assignments.get(str(int(p["id"])), 0)) == team_id:
			humans.append(p)
	var bots: int = _get_team_bots(team_id)
	var total: int = humans.size() + bots
	var my_team: int = int(Network.room_settings.online_team_assignments.get(str(Network.player_id), 0))

	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", _sb_team1_box if team_id == 1 else _sb_team2_box)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	box.add_child(margin)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	margin.add_child(inner)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	inner.add_child(hdr)

	var title := Label.new()
	title.text = "%s (%d/2)" % [tr("Team 1") if team_id == 1 else tr("Team 2"), total]
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.42, 0.96, 0.78) if team_id == 1 else Color(1.0, 0.72, 0.42))
	hdr.add_child(title)

	if Network.is_host():
		var max_bots_t: int = maxi(0, 2 - humans.size())
		var m_btn := Button.new()
		m_btn.text = "- Bot"
		m_btn.custom_minimum_size = Vector2(68, 34)
		m_btn.focus_mode = Control.FOCUS_NONE
		m_btn.disabled = (bots <= 0)
		m_btn.add_theme_font_size_override("font_size", 16)
		m_btn.pressed.connect(_on_team_bot_delta_pressed.bind(team_id, -1))
		hdr.add_child(m_btn)

		var p_btn := Button.new()
		p_btn.text = "+ Bot"
		p_btn.custom_minimum_size = Vector2(68, 34)
		p_btn.focus_mode = Control.FOCUS_NONE
		p_btn.disabled = (bots >= max_bots_t)
		p_btn.add_theme_font_size_override("font_size", 16)
		p_btn.pressed.connect(_on_team_bot_delta_pressed.bind(team_id, 1))
		hdr.add_child(p_btn)

	var join_btn := Button.new()
	join_btn.text = tr("Join Team 1") if team_id == 1 else tr("Join Team 2")
	join_btn.custom_minimum_size = Vector2(118, 34)
	join_btn.focus_mode = Control.FOCUS_NONE
	join_btn.disabled = (my_team == team_id) or (humans.size() >= 2)
	join_btn.add_theme_font_size_override("font_size", 16)
	join_btn.pressed.connect(_on_join_team_pressed.bind(team_id))
	hdr.add_child(join_btn)

	for hp in humans:
		_append_peer_card_to(inner, hp, 22)

	for b_i in range(bots):
		var bpair: Array = _build_player_card(_sb_player_row_bot)
		var bcard: PanelContainer = bpair[0]
		var brow: HBoxContainer = bpair[1]
		var bot_lbl := Label.new()
		bot_lbl.text = tr("Bot %d [Bot]") % (bot_offset + b_i + 1)
		bot_lbl.add_theme_font_size_override("font_size", 21)
		bot_lbl.add_theme_color_override("font_color", Color(0.68, 0.84, 0.98))
		brow.add_child(bot_lbl)
		inner.add_child(bcard)

	return { "panel": box, "humans": humans.size(), "bots": bots, "total": total }

func _refresh_2v2_players_ui(vbox: VBoxContainer) -> void:
	_clamp_2v2_assignments()
	var t1: Dictionary = _build_team_section(1, 0)
	vbox.add_child(t1["panel"])
	var t2: Dictionary = _build_team_section(2, int(t1["bots"]))
	vbox.add_child(t2["panel"])

	var unassigned: Array = []
	for p in Network.peers:
		var t_val: int = int(Network.room_settings.online_team_assignments.get(str(int(p["id"])), 0))
		if t_val != 1 and t_val != 2:
			unassigned.append(p)

	if not unassigned.is_empty():
		var u_box := PanelContainer.new()
		u_box.add_theme_stylebox_override("panel", _sb_team_unassigned_box)
		var u_margin := MarginContainer.new()
		u_margin.add_theme_constant_override("margin_left", 12)
		u_margin.add_theme_constant_override("margin_right", 12)
		u_margin.add_theme_constant_override("margin_top", 8)
		u_margin.add_theme_constant_override("margin_bottom", 8)
		u_box.add_child(u_margin)
		var u_inner := VBoxContainer.new()
		u_inner.add_theme_constant_override("separation", 6)
		u_margin.add_child(u_inner)
		var u_hdr := Label.new()
		u_hdr.text = "%s (%d)" % [tr("Unassigned"), unassigned.size()]
		u_hdr.add_theme_font_size_override("font_size", 20)
		u_hdr.add_theme_color_override("font_color", Color(0.80, 0.84, 0.92))
		u_inner.add_child(u_hdr)
		for up in unassigned:
			_append_peer_card_to(u_inner, up, 21)
		vbox.add_child(u_box)

	var t1_total: int = int(t1["total"])
	var t2_total: int = int(t2["total"])
	var valid_start: bool = (t1_total >= 1 and t2_total >= 1 and t1_total <= 2 and t2_total <= 2 and unassigned.is_empty())
	if not valid_start:
		var hint_lbl := Label.new()
		hint_lbl.text = tr("Assign all players to teams to start (min 1 per team).")
		hint_lbl.add_theme_font_size_override("font_size", 17)
		hint_lbl.add_theme_color_override("font_color", Color(0.95, 0.82, 0.48))
		hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
		hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(hint_lbl)
	start_btn.disabled = not (Network.is_host() and valid_start)

func _refresh_players_ui() -> void:
	UiUtils.clear_children(players_label)

	if Network.peers.is_empty():
		players_label.text = tr("No players in room yet")
		if _bot_controls_row != null:
			_bot_controls_row.visible = false
		start_btn.disabled = true
		return

	if Network.room_settings.is_team_2v2():
		if _bot_controls_row != null:
			_bot_controls_row.visible = false
		players_label.text = ""
		var vbox_2v2 := VBoxContainer.new()
		vbox_2v2.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox_2v2.add_theme_constant_override("separation", 10)
		players_label.add_child(vbox_2v2)
		_refresh_2v2_players_ui(vbox_2v2)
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
		_append_peer_card_to(vbox, p, 26)

	for b_idx in range(1, bot_count + 1):
		var bpair: Array = _build_player_card(_sb_player_row_bot)
		var bcard: PanelContainer = bpair[0]
		var brow: HBoxContainer = bpair[1]
		var bot_lbl := Label.new()
		bot_lbl.text = tr("Bot %d [Bot]") % b_idx
		bot_lbl.add_theme_font_size_override("font_size", 25)
		bot_lbl.add_theme_color_override("font_color", Color(0.68, 0.84, 0.98))
		brow.add_child(bot_lbl)
		vbox.add_child(bcard)

	var total_players: int = Network.peers.size() + bot_count
	start_btn.disabled = not (Network.is_host() and total_players >= 2 and total_players <= 4)

func _refresh_settings_ui() -> void:
	if _mode_rules_panel == null:
		return
	var can_edit: bool = (Network.room_code == "") or Network.is_host()
	var hint: String = tr("Host controls rules") if not can_edit else ""
	_mode_rules_panel.sync_from_settings(Network.room_settings, can_edit, hint)

func _on_mode_rules_changed() -> void:
	Network.save_config()
	_refresh_players_ui()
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
		status_label.text = tr("Enter a 4-character room code first.")
		return
	_ensure_connected_and_run("join", code)

func _on_copy_link_pressed() -> void:
	var link: String = Network.get_invite_link()
	if link == "":
		status_label.text = tr("Create or join a room first.")
		return
	var copied: bool = Network.copy_text_to_clipboard(link)
	if copied:
		status_label.text = tr("Invite copied: %s") % link
	else:
		status_label.text = tr("Copy from prompt or share code: %s") % Network.room_code

func _apply_mobile_line_text(raw: String, line: LineEdit, uppercase_val: bool) -> void:
	var cleaned: String = raw.strip_edges()
	if uppercase_val:
		if cleaned.contains("room="):
			var parts: PackedStringArray = cleaned.split("room=", true, 1)
			if parts.size() == 2:
				cleaned = parts[1].split("&", true, 1)[0].strip_edges()
		cleaned = cleaned.to_upper()
	line.text = cleaned
	_on_profile_inputs_changed(cleaned)
	_save_profile_inputs()

func _on_back_pressed() -> void:
	_save_profile_inputs()
	Network.leave_room()
	get_tree().change_scene_to_file("res://menu.tscn")

func _on_start_game_pressed() -> void:
	AppOverlay.request_web_fullscreen_if_mobile()
	var start_payload: Dictionary = { "settings": Network.room_settings.to_dict() }
	if Network.room_settings.is_team_2v2():
		_clamp_2v2_assignments()
		var t1_h: int = _count_humans_in_team(1)
		var t2_h: int = _count_humans_in_team(2)
		var t1_total: int = t1_h + Network.room_settings.online_bots_team1
		var t2_total: int = t2_h + Network.room_settings.online_bots_team2
		var unassigned: int = Network.peers.size() - (t1_h + t2_h)
		if not Network.is_host() or t1_total < 1 or t2_total < 1 or t1_total > 2 or t2_total > 2 or unassigned > 0:
			status_label.text = tr("Assign all players to teams to start (min 1 per team).")
			return
		var team_map: Dictionary = {}
		for p in Network.peers:
			var pid_str: String = str(int(p["id"]))
			team_map[pid_str] = int(Network.room_settings.online_team_assignments.get(pid_str, 0))
		start_payload["team_map"] = team_map
		start_payload["settings"] = Network.room_settings.to_dict()
	else:
		var max_bots: int = maxi(0, 4 - Network.peers.size())
		var bot_count: int = clampi(Network.room_settings.online_bot_count, 0, max_bots)
		Network.room_settings.online_bot_count = bot_count
		var total_players: int = Network.peers.size() + bot_count
		if not Network.is_host() or total_players < 2:
			status_label.text = tr("Need at least 2 players (or add a bot) to start.")
			return
		start_payload["settings"] = Network.room_settings.to_dict()
	Network.pending_game_state.clear()
	Network.last_game_results.clear()
	Network.local_is_team_2v2 = Network.room_settings.is_team_2v2()
	Network.last_game_was_online = true
	Network.broadcast_action("start_game", start_payload)
	get_tree().change_scene_to_file("res://lobby_online/lobby_online.tscn")
