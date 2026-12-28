class_name OnlineChatWidget
extends CanvasLayer

var _root_ctrl: Control
var _toggle_btn: Button
var _panel: PanelContainer
var _history_label: RichTextLabel
var _input_line: LineEdit
var _send_btn: Button
var _title_lbl: Label
var _chan_btn: Button
var _last_spec_mode: bool = false
var _last_team_mode: bool = false
var _last_chan: String = "team"

var _sb_toggle_normal: StyleBoxFlat
var _sb_toggle_unread: StyleBoxFlat
var _sb_toggle_open: StyleBoxFlat

func _ready() -> void:
	layer = 20

	var ui_theme := Theme.new()
	ui_theme.default_font_size = 22

	_root_ctrl = Control.new()
	_root_ctrl.name = "ChatRoot"
	_root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_ctrl.theme = ui_theme
	add_child(_root_ctrl)

	_init_styles()
	_build_ui()

	Network.chat_message_received.connect(_on_chat_message_received)
	Network.peers_updated.connect(_on_peers_updated)
	Network.room_created.connect(_on_room_changed)
	Network.room_joined.connect(_on_room_changed)
	Network.room_rejoined.connect(_on_room_rejoined)
	Network.disconnected_from_server.connect(_on_disconnected)
	AppOverlay.locale_changed.connect(_on_locale_changed)

	_sync_panel_visibility(Network.chat_is_open)
	_refresh_history()
	_refresh_input_enabled()
	_refresh_toggle_button()
	set_process(true)

func _exit_tree() -> void:
	if Network.chat_message_received.is_connected(_on_chat_message_received):
		Network.chat_message_received.disconnect(_on_chat_message_received)
	if Network.peers_updated.is_connected(_on_peers_updated):
		Network.peers_updated.disconnect(_on_peers_updated)
	if Network.room_created.is_connected(_on_room_changed):
		Network.room_created.disconnect(_on_room_changed)
	if Network.room_joined.is_connected(_on_room_changed):
		Network.room_joined.disconnect(_on_room_changed)
	if Network.room_rejoined.is_connected(_on_room_rejoined):
		Network.room_rejoined.disconnect(_on_room_rejoined)
	if Network.disconnected_from_server.is_connected(_on_disconnected):
		Network.disconnected_from_server.disconnect(_on_disconnected)
	if AppOverlay.locale_changed.is_connected(_on_locale_changed):
		AppOverlay.locale_changed.disconnect(_on_locale_changed)

func _init_styles() -> void:
	_sb_toggle_normal = StyleBoxFlat.new()
	_sb_toggle_normal.bg_color = Color(0.12, 0.15, 0.21, 0.90)
	_sb_toggle_normal.border_color = Color(0.38, 0.44, 0.56, 0.85)
	_sb_toggle_normal.set_border_width_all(2)
	_sb_toggle_normal.set_corner_radius_all(12)

	_sb_toggle_unread = StyleBoxFlat.new()
	_sb_toggle_unread.bg_color = Color(0.28, 0.21, 0.06, 0.96)
	_sb_toggle_unread.border_color = Color(1.0, 0.84, 0.18, 1.0)
	_sb_toggle_unread.set_border_width_all(4)
	_sb_toggle_unread.set_corner_radius_all(12)

	_sb_toggle_open = StyleBoxFlat.new()
	_sb_toggle_open.bg_color = Color(0.18, 0.24, 0.34, 0.95)
	_sb_toggle_open.border_color = Color(0.55, 0.72, 0.95, 0.95)
	_sb_toggle_open.set_border_width_all(2)
	_sb_toggle_open.set_corner_radius_all(12)

func _build_ui() -> void:
	# Compact toggle button at bottom-left corner
	_toggle_btn = Button.new()
	_toggle_btn.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_toggle_btn.offset_left = 20.0
	_toggle_btn.offset_top = -84.0
	_toggle_btn.offset_right = 236.0
	_toggle_btn.offset_bottom = -20.0
	_toggle_btn.focus_mode = Control.FOCUS_NONE
	_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_toggle_btn.add_theme_font_size_override("font_size", 24)
	_toggle_btn.pressed.connect(_on_toggle_pressed)
	_root_ctrl.add_child(_toggle_btn)

	# Compact collapsible chat panel above toggle button
	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_panel.offset_left = 20.0
	_panel.offset_top = -492.0
	_panel.offset_right = 540.0
	_panel.offset_bottom = -96.0
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.09, 0.11, 0.16, 0.94)
	panel_sb.border_color = Color(0.35, 0.42, 0.55, 0.90)
	panel_sb.set_border_width_all(2)
	panel_sb.set_corner_radius_all(14)
	_panel.add_theme_stylebox_override("panel", panel_sb)
	_root_ctrl.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_bottom", 12)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	# Mini header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	vbox.add_child(header)

	_title_lbl = Label.new()
	_title_lbl.text = "Room Chat"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 24)
	_title_lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	header.add_child(_title_lbl)

	_chan_btn = Button.new()
	_chan_btn.text = tr("TEAM")
	_chan_btn.custom_minimum_size = Vector2(90, 38)
	_chan_btn.focus_mode = Control.FOCUS_NONE
	_chan_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_chan_btn.add_theme_font_size_override("font_size", 18)
	_chan_btn.visible = false
	_chan_btn.pressed.connect(_on_chan_toggle_pressed)
	header.add_child(_chan_btn)

	var close_btn := Button.new()
	close_btn.text = "X"
	close_btn.custom_minimum_size = Vector2(44, 38)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_btn.pressed.connect(_on_toggle_pressed)
	header.add_child(close_btn)

	# History RichTextLabel (max 15 messages, auto-scroll)
	_history_label = RichTextLabel.new()
	_history_label.bbcode_enabled = true
	_history_label.scroll_following = true
	_history_label.fit_content = false
	_history_label.selection_enabled = false
	_history_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_history_label.add_theme_font_size_override("normal_font_size", 22)
	_history_label.add_theme_font_size_override("bold_font_size", 22)
	_history_label.add_theme_font_size_override("italics_font_size", 21)
	_history_label.add_theme_color_override("default_color", Color(0.95, 0.96, 0.98))
	vbox.add_child(_history_label)

	# Input bar
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 8)
	vbox.add_child(input_row)

	_input_line = LineEdit.new()
	_input_line.max_length = 100
	_input_line.custom_minimum_size = Vector2(0, 52)
	_input_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_input_line.placeholder_text = "Type message..."
	_input_line.text_submitted.connect(_on_text_submitted)
	UiUtils.bind_mobile_web_prompt(_input_line, "Enter chat message (max 100 chars):", func(raw: String) -> void:
		var cleaned: String = raw.strip_edges().left(100)
		_input_line.text = cleaned
		if cleaned != "":
			_try_send(cleaned)
	)
	input_row.add_child(_input_line)

	_send_btn = Button.new()
	_send_btn.text = "Send"
	_send_btn.custom_minimum_size = Vector2(106, 52)
	_send_btn.focus_mode = Control.FOCUS_NONE
	_send_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_send_btn.pressed.connect(_on_send_pressed)
	input_row.add_child(_send_btn)

func _process(_delta: float) -> void:
	if not _panel.visible:
		return
	var in_room: bool = Network.connected and Network.room_code != ""
	var want_disabled: bool = false
	var want_text: String = tr("Send")
	if not in_room:
		want_disabled = true
	else:
		var rem_ms: int = Network.get_chat_cooldown_remaining_msec()
		if rem_ms > 0:
			want_disabled = true
			want_text = "%.1fs" % (float(rem_ms) / 1000.0)
	if _last_spec_mode != Network.local_is_spectator_chat or _last_team_mode != Network.local_is_team_2v2 or _last_chan != Network.local_chat_channel:
		_refresh_input_enabled()
	if _send_btn.disabled != want_disabled:
		_send_btn.disabled = want_disabled
	if _send_btn.text != want_text:
		_send_btn.text = want_text

func _on_chan_toggle_pressed() -> void:
	Network.local_chat_channel = "all" if Network.local_chat_channel == "team" else "team"
	_refresh_input_enabled()

func _on_toggle_pressed() -> void:
	_sync_panel_visibility(not _panel.visible)

func _sync_panel_visibility(open_state: bool) -> void:
	Network.chat_is_open = open_state
	_panel.visible = open_state
	if open_state:
		Network.mark_chat_read()
		call_deferred("_scroll_to_bottom")
	_refresh_toggle_button()

func _refresh_toggle_button() -> void:
	if _panel.visible:
		_toggle_btn.text = tr("Chat [-]")
		_toggle_btn.add_theme_stylebox_override("normal", _sb_toggle_open)
		_toggle_btn.add_theme_stylebox_override("hover", _sb_toggle_open)
		_toggle_btn.add_theme_stylebox_override("pressed", _sb_toggle_open)
		_toggle_btn.add_theme_color_override("font_color", Color.WHITE)
	elif Network.chat_unread_count > 0:
		_toggle_btn.text = tr("Chat (%d)") % Network.chat_unread_count
		if Network.chat_has_unread_player_msg:
			_toggle_btn.add_theme_stylebox_override("normal", _sb_toggle_unread)
			_toggle_btn.add_theme_stylebox_override("hover", _sb_toggle_unread)
			_toggle_btn.add_theme_stylebox_override("pressed", _sb_toggle_unread)
			_toggle_btn.add_theme_color_override("font_color", Color(1.0, 0.90, 0.25))
		else:
			_toggle_btn.add_theme_stylebox_override("normal", _sb_toggle_normal)
			_toggle_btn.add_theme_stylebox_override("hover", _sb_toggle_normal)
			_toggle_btn.add_theme_stylebox_override("pressed", _sb_toggle_normal)
			_toggle_btn.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	else:
		_toggle_btn.text = tr("Chat")
		_toggle_btn.add_theme_stylebox_override("normal", _sb_toggle_normal)
		_toggle_btn.add_theme_stylebox_override("hover", _sb_toggle_normal)
		_toggle_btn.add_theme_stylebox_override("pressed", _sb_toggle_normal)
		_toggle_btn.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))

func _refresh_input_enabled() -> void:
	var in_room: bool = Network.connected and Network.room_code != ""
	var is_spec: bool = in_room and Network.local_is_spectator_chat
	var show_team_toggle: bool = in_room and Network.local_is_team_2v2 and not is_spec
	_last_spec_mode = Network.local_is_spectator_chat
	_last_team_mode = Network.local_is_team_2v2
	_last_chan = Network.local_chat_channel
	_input_line.editable = in_room
	if _chan_btn != null:
		_chan_btn.visible = show_team_toggle
		if show_team_toggle:
			var is_team_ch: bool = (Network.local_chat_channel == "team")
			_chan_btn.text = tr("TEAM") if is_team_ch else tr("ALL")
			var csb := StyleBoxFlat.new()
			csb.bg_color = Color(0.08, 0.34, 0.28, 0.96) if is_team_ch else Color(0.18, 0.24, 0.34, 0.96)
			csb.border_color = Color(0.30, 0.90, 0.72, 0.96) if is_team_ch else Color(0.50, 0.64, 0.86, 0.90)
			csb.set_border_width_all(2)
			csb.set_corner_radius_all(8)
			_chan_btn.add_theme_stylebox_override("normal", csb)
			_chan_btn.add_theme_stylebox_override("hover", csb)
			_chan_btn.add_theme_stylebox_override("pressed", csb)
			_chan_btn.add_theme_color_override("font_color", Color(0.45, 0.98, 0.82) if is_team_ch else Color(0.88, 0.92, 0.98))
	if not in_room:
		_input_line.placeholder_text = tr("Join a room to chat...")
	elif is_spec:
		_input_line.placeholder_text = tr("Message spectators only...")
	elif show_team_toggle and Network.local_chat_channel == "team":
		_input_line.placeholder_text = tr("Message teammate only...")
	else:
		_input_line.placeholder_text = tr("Type message...")
	if _title_lbl != null:
		if is_spec:
			_title_lbl.text = tr("Room Chat [Spectators]")
			_title_lbl.add_theme_color_override("font_color", Color(0.82, 0.68, 1.0))
		elif show_team_toggle and Network.local_chat_channel == "team":
			_title_lbl.text = tr("Room Chat [TEAM]")
			_title_lbl.add_theme_color_override("font_color", Color(0.38, 0.95, 0.78))
		else:
			_title_lbl.text = tr("Room Chat")
			_title_lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))

func _escape_bbcode(raw: String) -> String:
	return raw.replace("[", "[lb]")

func _refresh_history() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for entry in Network.chat_history:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var is_sys: bool = bool(entry.get("is_system", false))
		var is_spec: bool = bool(entry.get("is_spectator", false))
		var is_team: bool = bool(entry.get("is_team", false))
		var msg_txt: String = _escape_bbcode(str(entry.get("text", "")))
		if is_sys:
			lines.append("[color=#94a3b8][i]* %s[/i][/color]" % msg_txt)
		else:
			var sid: int = int(entry.get("sender_id", 0))
			var sname: String = _escape_bbcode(str(entry.get("sender_name", "Player")))
			var name_hex: String = "#facc15" if sid == Network.player_id else ("#c084fc" if is_spec else ("#34d399" if is_team else "#60a5fa"))
			var tag: String = "[color=#c084fc][b][SPEC][/b][/color] " if is_spec else ("[color=#34d399][b][TEAM][/b][/color] " if is_team else "")
			lines.append("%s[color=%s][b]%s:[/b][/color] %s" % [tag, name_hex, sname, msg_txt])
	_history_label.text = "\n".join(lines)
	call_deferred("_scroll_to_bottom")

func _scroll_to_bottom() -> void:
	if _history_label != null and _history_label.is_inside_tree():
		var lc: int = _history_label.get_line_count()
		if lc > 0:
			_history_label.scroll_to_line(lc - 1)
		var vscroll := _history_label.get_v_scroll_bar()
		if vscroll != null:
			vscroll.value = vscroll.max_value

func _try_send(raw_text: String) -> void:
	if Network.send_chat_message(raw_text):
		_input_line.text = ""

func _on_text_submitted(new_text: String) -> void:
	_try_send(new_text)

func _on_send_pressed() -> void:
	_try_send(_input_line.text)

func _on_chat_message_received(_sender_id: int, _sender_name: String, _text: String, _is_system: bool) -> void:
	_refresh_history()
	_refresh_toggle_button()

func _on_peers_updated(_peers: Array, _host_id: int) -> void:
	_refresh_input_enabled()

func _on_room_changed(_code: String) -> void:
	_refresh_history()
	_refresh_input_enabled()
	_refresh_toggle_button()

func _on_room_rejoined(_code: String, _started: bool) -> void:
	_refresh_history()
	_refresh_input_enabled()
	_refresh_toggle_button()

func _on_disconnected() -> void:
	_refresh_input_enabled()
	_refresh_toggle_button()

func _on_locale_changed(_code: String) -> void:
	_refresh_input_enabled()
	_refresh_toggle_button()
	if _send_btn != null and Network.get_chat_cooldown_remaining_msec() <= 0:
		_send_btn.text = tr("Send")
