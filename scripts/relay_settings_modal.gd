class_name RelaySettingsModal
extends CanvasLayer

signal url_saved(new_url: String)
signal status_message(msg: String)

var _backdrop: ColorRect = null
var _panel: PanelContainer = null
var _url_input: LineEdit = null
var _conn_lbl: Label = null
var _error_lbl: Label = null
var _original_url: String = ""

func _ready() -> void:
	layer = 40
	visible = false
	_build_ui()

func _build_ui() -> void:
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 24

	var root := Control.new()
	root.name = "RelayModalRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = ui_theme
	add_child(root)

	_backdrop = ColorRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.03, 0.06, 0.72)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.gui_input.connect(_on_backdrop_input)
	root.add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(780, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.16, 0.97)
	sb.border_color = Color(0.42, 0.56, 0.78, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 18
	_panel.add_theme_stylebox_override("panel", sb)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 26)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	var title := Label.new()
	title.text = tr("Relay Server Settings")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	header.add_child(title)

	var close_x := Button.new()
	close_x.text = "X"
	close_x.custom_minimum_size = Vector2(52, 46)
	close_x.focus_mode = Control.FOCUS_NONE
	close_x.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_x.pressed.connect(close_modal)
	header.add_child(close_x)

	# Explanation box
	var info_panel := PanelContainer.new()
	var info_sb := StyleBoxFlat.new()
	info_sb.bg_color = Color(0.12, 0.16, 0.24, 0.88)
	info_sb.border_color = Color(0.26, 0.36, 0.50, 0.78)
	info_sb.set_border_width_all(1)
	info_sb.set_corner_radius_all(10)
	info_panel.add_theme_stylebox_override("panel", info_sb)
	vbox.add_child(info_panel)

	var info_margin := MarginContainer.new()
	info_margin.add_theme_constant_override("margin_left", 16)
	info_margin.add_theme_constant_override("margin_right", 16)
	info_margin.add_theme_constant_override("margin_top", 12)
	info_margin.add_theme_constant_override("margin_bottom", 12)
	info_panel.add_child(info_margin)

	var info_lbl := Label.new()
	info_lbl.text = tr("The relay server connects players over WebSocket so you can play online without port forwarding.\nLeave the default server if you just want to play with friends. Only change this if you host your own relay (wss://...).")
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	info_lbl.add_theme_font_size_override("font_size", 20)
	info_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94))
	info_margin.add_child(info_lbl)

	# Connection state line
	_conn_lbl = Label.new()
	_conn_lbl.add_theme_font_size_override("font_size", 20)
	_conn_lbl.add_theme_color_override("font_color", Color(0.68, 0.76, 0.88))
	_conn_lbl.clip_text = true
	_conn_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vbox.add_child(_conn_lbl)

	# URL input row
	var url_lbl := Label.new()
	url_lbl.text = tr("Server URL (WebSocket):")
	url_lbl.add_theme_font_size_override("font_size", 22)
	url_lbl.add_theme_color_override("font_color", Color(0.90, 0.93, 0.98))
	vbox.add_child(url_lbl)

	_url_input = LineEdit.new()
	_url_input.custom_minimum_size = Vector2(0, 62)
	_url_input.placeholder_text = UnoNetworkRelay.DEFAULT_SERVER_URL
	UiUtils.bind_mobile_web_prompt(
		_url_input,
		"Enter relay server URL (wss://...):",
		func(raw: String) -> void:
			var cleaned: String = raw.strip_edges()
			var norm: String = UnoNetworkRelay.normalize_server_url(cleaned)
			_url_input.text = norm if norm != "" else cleaned
	)
	vbox.add_child(_url_input)

	# Quick actions row
	var helper_row := HBoxContainer.new()
	helper_row.add_theme_constant_override("separation", 12)
	vbox.add_child(helper_row)

	var paste_btn := Button.new()
	paste_btn.text = tr("Paste URL")
	paste_btn.custom_minimum_size = Vector2(166, 54)
	paste_btn.focus_mode = Control.FOCUS_NONE
	paste_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	paste_btn.pressed.connect(_on_paste_pressed)
	helper_row.add_child(paste_btn)

	var default_btn := Button.new()
	default_btn.text = tr("Use Default")
	default_btn.custom_minimum_size = Vector2(180, 54)
	default_btn.focus_mode = Control.FOCUS_NONE
	default_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	default_btn.pressed.connect(_on_default_pressed)
	helper_row.add_child(default_btn)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	helper_row.add_child(spacer)

	# Inline feedback error
	_error_lbl = Label.new()
	_error_lbl.visible = false
	_error_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_error_lbl.add_theme_font_size_override("font_size", 19)
	_error_lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.36))
	vbox.add_child(_error_lbl)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	# Footer buttons
	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 14)
	vbox.add_child(footer)

	var cancel_btn := Button.new()
	cancel_btn.text = tr("Cancel")
	cancel_btn.custom_minimum_size = Vector2(160, 60)
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cancel_btn.pressed.connect(close_modal)
	footer.add_child(cancel_btn)

	var save_btn := Button.new()
	save_btn.text = tr("Save")
	save_btn.custom_minimum_size = Vector2(190, 60)
	save_btn.focus_mode = Control.FOCUS_NONE
	save_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var save_sb := StyleBoxFlat.new()
	save_sb.bg_color = Color(0.16, 0.34, 0.56, 0.96)
	save_sb.border_color = Color(0.45, 0.78, 1.0, 0.95)
	save_sb.set_border_width_all(2)
	save_sb.set_corner_radius_all(10)
	var save_hover: StyleBoxFlat = save_sb.duplicate() as StyleBoxFlat
	save_hover.bg_color = Color(0.22, 0.42, 0.68, 0.98)
	save_btn.add_theme_stylebox_override("normal", save_sb)
	save_btn.add_theme_stylebox_override("hover", save_hover)
	save_btn.add_theme_stylebox_override("pressed", save_hover)
	save_btn.pressed.connect(_on_save_pressed)
	footer.add_child(save_btn)

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_modal()

func open_with_url(current_url: String) -> void:
	_original_url = current_url.strip_edges()
	_url_input.text = _original_url if _original_url != "" else UnoNetworkRelay.DEFAULT_SERVER_URL
	_error_lbl.visible = false
	_error_lbl.text = ""
	if Network.connected and Network.connected_url != "":
		_conn_lbl.text = tr("Status: Connected to %s") % Network.connected_url
		_conn_lbl.add_theme_color_override("font_color", Color(0.50, 0.92, 0.64))
	else:
		_conn_lbl.text = tr("Status: Not connected (connects automatically on Create/Join)")
		_conn_lbl.add_theme_color_override("font_color", Color(0.72, 0.80, 0.90))
	visible = true

func close_modal() -> void:
	visible = false

func _on_backdrop_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_modal()

func _on_paste_pressed() -> void:
	var pasted: String = DisplayServer.clipboard_get().strip_edges()
	if pasted == "" and OS.has_feature("web"):
		var res: Variant = JavaScriptBridge.eval("window.prompt('Paste relay server URL (wss://...):', '')", true)
		if typeof(res) == TYPE_STRING:
			pasted = str(res).strip_edges()
	if pasted == "":
		_show_inline_error("Clipboard is empty. Type a URL or click Use Default.")
		return
	var normalized: String = UnoNetworkRelay.normalize_server_url(pasted)
	_url_input.text = normalized if normalized != "" else pasted
	_error_lbl.visible = false
	status_message.emit("Server URL pasted: %s" % _url_input.text)

func _on_default_pressed() -> void:
	_url_input.text = UnoNetworkRelay.DEFAULT_SERVER_URL
	_error_lbl.visible = false
	status_message.emit("Default relay server selected: %s" % UnoNetworkRelay.DEFAULT_SERVER_URL)

func _on_save_pressed() -> void:
	var raw_url: String = _url_input.text.strip_edges()
	if raw_url == "":
		_show_inline_error("Enter a relay URL or click Use Default.")
		return
	var normalized: String = UnoNetworkRelay.normalize_server_url(raw_url)
	var final_url: String = normalized if normalized != "" else raw_url
	_url_input.text = final_url
	close_modal()
	url_saved.emit(final_url)

func _show_inline_error(msg: String) -> void:
	_error_lbl.text = msg
	_error_lbl.visible = true
