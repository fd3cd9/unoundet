extends Node

const BACKGROUNDS_DIR := "res://assets/textures/backgrounds"
const SOUND_MOVE_PATH := "res://assets/sounds/move.ogg"
const SOUND_OUR_MOVE_PATH := "res://assets/sounds/our_move.ogg"
const SOUND_TAKE_DECK_PATH := "res://assets/sounds/takefromdeck.ogg"
const SOUND_UI_CLICK_PATH := "res://assets/sounds/uiclick.ogg"
const BG_EXTENSIONS := ["png", "jpg", "jpeg", "webp", "svg", "bmp"]
const SFX_POOL_SIZE := 6

const APPEARANCE_CONFIG_PATH := "user://uno_appearance.cfg"
const WEB_STORAGE_KEY := "uno_appearance_settings"

signal card_tilt_setting_changed(enabled: bool)

const DEFAULT_BG_PATH := ""
const DEFAULT_BG_COLOR := Color(0.18, 0.21, 0.26, 1.0)
const DEFAULT_BRIGHTNESS := 0.85
const DEFAULT_BLUR := 0.0
const DEFAULT_SFX_VOLUME := 0.8
const DEFAULT_CARD_TILT := true

var bg_path: String = DEFAULT_BG_PATH
var bg_color: Color = DEFAULT_BG_COLOR
var bg_brightness: float = DEFAULT_BRIGHTNESS
var bg_blur: float = DEFAULT_BLUR
var sfx_volume: float = DEFAULT_SFX_VOLUME
var card_tilt_enabled: bool = DEFAULT_CARD_TILT

var _bg_layer: CanvasLayer
var _bg_color_rect: ColorRect
var _bg_tex_rect: TextureRect
var _bg_shader_mat: ShaderMaterial

var _ui_layer: CanvasLayer
var _fullscreen_button: Button
var _gear_button: Button
var _modal_backdrop: ColorRect
var _modal_panel: PanelContainer
var _bg_option: OptionButton
var _bg_color_row: HBoxContainer
var _bg_color_btn: ColorPickerButton
var _brightness_slider: HSlider
var _brightness_val_lbl: Label
var _blur_slider: HSlider
var _blur_val_lbl: Label
var _volume_slider: HSlider
var _volume_val_lbl: Label
var _tilt_toggle_btn: Button

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_idx: int = 0
var _stream_move: AudioStream = null
var _stream_our_move: AudioStream = null
var _stream_take_deck: AudioStream = null
var _stream_ui_click: AudioStream = null
var _scanned_bg_files: Array[String] = []
var _syncing_ui: bool = false
var _save_timer: Timer

func _ready() -> void:
	randomize()
	_load_audio_streams()
	_load_settings()
	_build_background_layer()
	get_tree().node_added.connect(_on_tree_node_added)
	_build_settings_ui_layer()
	_wire_existing_buttons(get_tree().root)
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.2
	_save_timer.timeout.connect(_save_settings_now)
	add_child(_save_timer)
	_apply_background_settings()

func _load_audio_streams() -> void:
	if ResourceLoader.exists(SOUND_MOVE_PATH):
		_stream_move = load(SOUND_MOVE_PATH)
	if ResourceLoader.exists(SOUND_OUR_MOVE_PATH):
		_stream_our_move = load(SOUND_OUR_MOVE_PATH)
	if ResourceLoader.exists(SOUND_TAKE_DECK_PATH):
		_stream_take_deck = load(SOUND_TAKE_DECK_PATH)
	if ResourceLoader.exists(SOUND_UI_CLICK_PATH):
		_stream_ui_click = load(SOUND_UI_CLICK_PATH)
	for i in range(SFX_POOL_SIZE):
		var player := AudioStreamPlayer.new()
		player.name = "SfxPlayer_%d" % i
		add_child(player)
		_sfx_pool.append(player)

func _play_sfx(stream: AudioStream, pitch_min: float = 0.94, pitch_max: float = 1.06) -> void:
	if sfx_volume <= 0.005 or stream == null or _sfx_pool.is_empty():
		return
	var chosen: AudioStreamPlayer = null
	for p in _sfx_pool:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _sfx_pool[_sfx_pool_idx]
		_sfx_pool_idx = (_sfx_pool_idx + 1) % _sfx_pool.size()
	chosen.stream = stream
	chosen.volume_db = linear_to_db(clampf(sfx_volume, 0.001, 1.0))
	chosen.pitch_scale = randf_range(pitch_min, pitch_max)
	chosen.play()

func play_turn_sound(is_our_turn: bool) -> void:
	var stream: AudioStream = _stream_our_move if is_our_turn else _stream_move
	_play_sfx(stream, 0.95, 1.05)

func play_take_deck_sound() -> void:
	_play_sfx(_stream_take_deck, 0.93, 1.07)

func play_ui_click_sound() -> void:
	_play_sfx(_stream_ui_click, 0.93, 1.07)

func _on_tree_node_added(node: Node) -> void:
	if node is BaseButton:
		_wire_button_click(node)

func _wire_existing_buttons(root: Node) -> void:
	if root == null:
		return
	if root is BaseButton:
		_wire_button_click(root)
	for child in root.get_children():
		_wire_existing_buttons(child)

func _wire_button_click(btn: BaseButton) -> void:
	if btn == null or btn.has_meta("skip_ui_click") or btn.has_meta("_ui_click_wired"):
		return
	btn.set_meta("_ui_click_wired", true)
	btn.pressed.connect(play_ui_click_sound)

func _build_background_layer() -> void:
	_bg_layer = CanvasLayer.new()
	_bg_layer.name = "GlobalBackgroundLayer"
	_bg_layer.layer = -100
	add_child(_bg_layer)

	_bg_color_rect = ColorRect.new()
	_bg_color_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_color_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_layer.add_child(_bg_color_rect)

	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform float blur_radius : hint_range(0.0, 24.0) = 0.0;
uniform float brightness : hint_range(0.05, 1.0) = 0.85;

void fragment() {
	vec2 px = vec2(1.0 / 1920.0, 1.0 / 1080.0) * (blur_radius * 0.65);
	vec4 col = texture(TEXTURE, UV) * 0.20;
	col += texture(TEXTURE, clamp(UV + vec2( px.x,  0.0), vec2(0.0), vec2(1.0))) * 0.12;
	col += texture(TEXTURE, clamp(UV + vec2(-px.x,  0.0), vec2(0.0), vec2(1.0))) * 0.12;
	col += texture(TEXTURE, clamp(UV + vec2( 0.0,  px.y), vec2(0.0), vec2(1.0))) * 0.12;
	col += texture(TEXTURE, clamp(UV + vec2( 0.0, -px.y), vec2(0.0), vec2(1.0))) * 0.12;
	vec2 d = px * 1.414;
	col += texture(TEXTURE, clamp(UV + vec2( d.x,  d.y), vec2(0.0), vec2(1.0))) * 0.08;
	col += texture(TEXTURE, clamp(UV + vec2(-d.x,  d.y), vec2(0.0), vec2(1.0))) * 0.08;
	col += texture(TEXTURE, clamp(UV + vec2( d.x, -d.y), vec2(0.0), vec2(1.0))) * 0.08;
	col += texture(TEXTURE, clamp(UV + vec2(-d.x, -d.y), vec2(0.0), vec2(1.0))) * 0.08;
	col.rgb *= brightness;
	COLOR = col;
}
"""
	_bg_shader_mat = ShaderMaterial.new()
	_bg_shader_mat.shader = shader

	_bg_tex_rect = TextureRect.new()
	_bg_tex_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_layer.add_child(_bg_tex_rect)

func _build_settings_ui_layer() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "GlobalSettingsLayer"
	_ui_layer.layer = 100
	add_child(_ui_layer)

	var root_ctrl := Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 24
	root_ctrl.theme = ui_theme
	_ui_layer.add_child(root_ctrl)

	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = Color(0.14, 0.16, 0.22, 0.88)
	sb_norm.border_color = Color(0.42, 0.48, 0.60, 0.85)
	sb_norm.set_border_width_all(2)
	sb_norm.set_corner_radius_all(12)
	var sb_hov := StyleBoxFlat.new()
	sb_hov.bg_color = Color(0.22, 0.26, 0.34, 0.96)
	sb_hov.border_color = Color(0.95, 0.82, 0.22, 0.95)
	sb_hov.set_border_width_all(2)
	sb_hov.set_corner_radius_all(12)

	# Top-right Fullscreen Button (directly left of Gear button)
	_fullscreen_button = Button.new()
	_fullscreen_button.name = "GlobalFullscreenBtn"
	_fullscreen_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_fullscreen_button.offset_left = -156.0
	_fullscreen_button.offset_top = 20.0
	_fullscreen_button.offset_right = -92.0
	_fullscreen_button.offset_bottom = 84.0
	_fullscreen_button.focus_mode = Control.FOCUS_NONE
	_fullscreen_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_fullscreen_button.tooltip_text = "Toggle Fullscreen"
	_fullscreen_button.add_theme_stylebox_override("normal", sb_norm)
	_fullscreen_button.add_theme_stylebox_override("hover", sb_hov)
	_fullscreen_button.add_theme_stylebox_override("pressed", sb_hov)
	_fullscreen_button.pressed.connect(_on_toggle_fullscreen_pressed)

	var fs_icon := FullscreenCornerIcon.new(Vector2(34, 34))
	fs_icon.set_anchors_preset(Control.PRESET_CENTER)
	fs_icon.offset_left = -17.0
	fs_icon.offset_top = -17.0
	fs_icon.offset_right = 17.0
	fs_icon.offset_bottom = 17.0
	_fullscreen_button.add_child(fs_icon)
	root_ctrl.add_child(_fullscreen_button)

	# Top-right Gear Button
	_gear_button = Button.new()
	_gear_button.name = "GlobalSettingsGearBtn"
	_gear_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_gear_button.offset_left = -84.0
	_gear_button.offset_top = 20.0
	_gear_button.offset_right = -20.0
	_gear_button.offset_bottom = 84.0
	_gear_button.focus_mode = Control.FOCUS_NONE
	_gear_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_gear_button.tooltip_text = "Appearance & Sound Settings"
	_gear_button.add_theme_stylebox_override("normal", sb_norm)
	_gear_button.add_theme_stylebox_override("hover", sb_hov)
	_gear_button.add_theme_stylebox_override("pressed", sb_hov)
	_gear_button.pressed.connect(_toggle_settings_modal)

	var gear_icon := SettingsGearIcon.new(Vector2(38, 38))
	gear_icon.set_anchors_preset(Control.PRESET_CENTER)
	gear_icon.offset_left = -19.0
	gear_icon.offset_top = -19.0
	gear_icon.offset_right = 19.0
	gear_icon.offset_bottom = 19.0
	_gear_button.add_child(gear_icon)
	root_ctrl.add_child(_gear_button)

	# Modal Backdrop
	_modal_backdrop = ColorRect.new()
	_modal_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_backdrop.color = Color(0.0, 0.0, 0.0, 0.6)
	_modal_backdrop.visible = false
	_modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_modal_backdrop.gui_input.connect(_on_backdrop_gui_input)
	root_ctrl.add_child(_modal_backdrop)

	# Modal Panel
	_modal_panel = PanelContainer.new()
	_modal_panel.visible = false
	_modal_panel.set_anchors_preset(Control.PRESET_CENTER)
	_modal_panel.offset_left = -440.0
	_modal_panel.offset_top = -390.0
	_modal_panel.offset_right = 440.0
	_modal_panel.offset_bottom = 390.0
	_modal_panel.mouse_filter = Control.MOUSE_FILTER_STOP

	var panel_sb := StyleBoxFlat.new()
	panel_sb.bg_color = Color(0.11, 0.13, 0.18, 0.97)
	panel_sb.border_color = Color(0.36, 0.42, 0.54, 0.95)
	panel_sb.set_border_width_all(3)
	panel_sb.set_corner_radius_all(16)
	_modal_panel.add_theme_stylebox_override("panel", panel_sb)
	root_ctrl.add_child(_modal_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_bottom", 30)
	_modal_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 18)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "Visual & Sound Settings"
	header.add_theme_font_size_override("font_size", 36)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(header)

	# Background selector
	var bg_row := HBoxContainer.new()
	bg_row.add_theme_constant_override("separation", 16)
	vbox.add_child(bg_row)

	var bg_lbl := Label.new()
	bg_lbl.text = "Background:"
	bg_lbl.custom_minimum_size = Vector2(260, 0)
	bg_row.add_child(bg_lbl)

	_bg_option = OptionButton.new()
	_bg_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bg_option.custom_minimum_size = Vector2(0, 56)
	_bg_option.item_selected.connect(_on_bg_selected)
	bg_row.add_child(_bg_option)

	# Solid color picker row
	_bg_color_row = HBoxContainer.new()
	_bg_color_row.add_theme_constant_override("separation", 16)
	vbox.add_child(_bg_color_row)

	var clr_lbl := Label.new()
	clr_lbl.text = "Background Color:"
	clr_lbl.custom_minimum_size = Vector2(260, 0)
	_bg_color_row.add_child(clr_lbl)

	_bg_color_btn = ColorPickerButton.new()
	_bg_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bg_color_btn.custom_minimum_size = Vector2(0, 52)
	_bg_color_btn.edit_alpha = false
	_bg_color_btn.color_changed.connect(_on_bg_color_changed)
	_bg_color_row.add_child(_bg_color_btn)

	# Brightness / Darkening slider
	var br_res := _create_slider_row("Brightness (Dimming):", 0.10, 1.0, 0.01)
	vbox.add_child(br_res["row"])
	_brightness_slider = br_res["slider"]
	_brightness_val_lbl = br_res["val_label"]
	_brightness_slider.value_changed.connect(_on_brightness_changed)

	# Blur slider
	var bl_res := _create_slider_row("Background Blur:", 0.0, 24.0, 0.5)
	vbox.add_child(bl_res["row"])
	_blur_slider = bl_res["slider"]
	_blur_val_lbl = bl_res["val_label"]
	_blur_slider.value_changed.connect(_on_blur_changed)

	# Sound volume slider
	var vol_res := _create_slider_row("Turn Sound Volume:", 0.0, 1.0, 0.01)
	vbox.add_child(vol_res["row"])
	_volume_slider = vol_res["slider"]
	_volume_val_lbl = vol_res["val_label"]
	_volume_slider.value_changed.connect(_on_volume_changed)

	# Card 3D tilt toggle
	var tilt_row := HBoxContainer.new()
	tilt_row.add_theme_constant_override("separation", 16)
	vbox.add_child(tilt_row)

	var tilt_lbl := Label.new()
	tilt_lbl.text = "Card 3D Tilt Animation:"
	tilt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tilt_row.add_child(tilt_lbl)

	_tilt_toggle_btn = Button.new()
	_tilt_toggle_btn.custom_minimum_size = Vector2(210, 50)
	_tilt_toggle_btn.focus_mode = Control.FOCUS_NONE
	_tilt_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tilt_toggle_btn.pressed.connect(_on_card_tilt_toggled)
	tilt_row.add_child(_tilt_toggle_btn)

	# Bottom actions
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	actions.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(actions)

	var fs_btn := Button.new()
	fs_btn.text = "Fullscreen"
	fs_btn.custom_minimum_size = Vector2(170, 62)
	fs_btn.focus_mode = Control.FOCUS_NONE
	fs_btn.pressed.connect(_on_toggle_fullscreen_pressed)
	actions.add_child(fs_btn)

	var test_btn := Button.new()
	test_btn.text = "Test Sound"
	test_btn.custom_minimum_size = Vector2(170, 62)
	test_btn.focus_mode = Control.FOCUS_NONE
	test_btn.set_meta("skip_ui_click", true)
	test_btn.pressed.connect(func(): play_turn_sound(true))
	actions.add_child(test_btn)

	var reset_btn := Button.new()
	reset_btn.text = "Reset"
	reset_btn.custom_minimum_size = Vector2(130, 62)
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(_on_reset_pressed)
	actions.add_child(reset_btn)

	var close_btn := Button.new()
	close_btn.text = "Save & Close"
	close_btn.custom_minimum_size = Vector2(200, 62)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_close_settings_modal)
	actions.add_child(close_btn)

func _on_toggle_fullscreen_pressed() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		if OS.has_feature("web"):
			JavaScriptBridge.eval("try { if (document.fullscreenElement && document.exitFullscreen) document.exitFullscreen().catch(function(){}); if (screen.orientation && screen.orientation.unlock) screen.orientation.unlock(); setTimeout(function(){ window.dispatchEvent(new Event('resize')); }, 120); } catch (e) {}", true)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		if OS.has_feature("web"):
			JavaScriptBridge.eval("try { var el = document.documentElement; if (!document.fullscreenElement) { var fn = el.requestFullscreen || el.webkitRequestFullscreen; if (fn) { Promise.resolve(fn.call(el)).then(function(){ try { if (screen.orientation && screen.orientation.lock) screen.orientation.lock('landscape').catch(function(){}); } catch (e) {} }).catch(function(){}); } } else { if (screen.orientation && screen.orientation.lock) screen.orientation.lock('landscape').catch(function(){}); } setTimeout(function(){ window.dispatchEvent(new Event('resize')); }, 150); } catch (e) {}", true)

func request_web_fullscreen_if_mobile() -> void:
	if not OS.has_feature("web"):
		return
	var is_mob: Variant = JavaScriptBridge.eval("/Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(navigator.userAgent)", true)
	if not bool(is_mob):
		return
	var mode := DisplayServer.window_get_mode()
	if mode != DisplayServer.WINDOW_MODE_FULLSCREEN and mode != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	JavaScriptBridge.eval("try { var el = document.documentElement; if (!document.fullscreenElement) { var fn = el.requestFullscreen || el.webkitRequestFullscreen; if (fn) { Promise.resolve(fn.call(el)).then(function(){ try { if (screen.orientation && screen.orientation.lock) screen.orientation.lock('landscape').catch(function(){}); } catch (e) {} }).catch(function(){}); } } setTimeout(function(){ window.dispatchEvent(new Event('resize')); }, 150); } catch (e) {}", true)

func _create_slider_row(title_txt: String, min_v: float, max_v: float, step_v: float) -> Dictionary:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var top := HBoxContainer.new()
	row.add_child(top)

	var lbl := Label.new()
	lbl.text = title_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.custom_minimum_size = Vector2(96, 0)
	top.add_child(val_lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.custom_minimum_size = Vector2(0, 32)
	row.add_child(slider)

	return { "row": row, "slider": slider, "val_label": val_lbl }

func _on_backdrop_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_close_settings_modal()

func _toggle_settings_modal() -> void:
	if _modal_panel.visible:
		_close_settings_modal()
	else:
		_open_settings_modal()

func _open_settings_modal() -> void:
	_scan_backgrounds()
	_sync_ui_from_state()
	_modal_backdrop.visible = true
	_modal_panel.visible = true

func _close_settings_modal() -> void:
	_modal_backdrop.visible = false
	_modal_panel.visible = false
	_save_settings_now()

func _scan_backgrounds() -> void:
	_scanned_bg_files.clear()
	var seen: Dictionary = {}

	if ResourceLoader.has_method("list_directory"):
		var listed: Variant = ResourceLoader.call("list_directory", BACKGROUNDS_DIR)
		if typeof(listed) == TYPE_PACKED_STRING_ARRAY or typeof(listed) == TYPE_ARRAY:
			for raw_entry in listed:
				_try_add_bg_file(str(raw_entry).get_file(), seen)

	var dir := DirAccess.open(BACKGROUNDS_DIR)
	if dir != null:
		dir.list_dir_begin()
		var entry: String = dir.get_next()
		while entry != "":
			if not dir.current_is_dir() and not entry.begins_with("."):
				_try_add_bg_file(entry, seen)
			entry = dir.get_next()
		dir.list_dir_end()

	_scanned_bg_files.sort()

	_bg_option.clear()
	_bg_option.add_item("Solid Color", 0)
	_bg_option.set_item_metadata(0, "")

	var idx: int = 1
	for fname in _scanned_bg_files:
		var full_path: String = BACKGROUNDS_DIR + "/" + fname
		var display_name: String = fname.get_basename().replace("_", " ")
		_bg_option.add_item(display_name, idx)
		_bg_option.set_item_metadata(idx, full_path)
		idx += 1

func _try_add_bg_file(raw_name: String, seen: Dictionary) -> void:
	var clean_name: String = raw_name.strip_edges()
	if clean_name == "" or clean_name.begins_with("."):
		return
	if clean_name.ends_with(".import"):
		clean_name = clean_name.left(clean_name.length() - 7)
	elif clean_name.ends_with(".remap"):
		clean_name = clean_name.left(clean_name.length() - 6)
	var ext: String = clean_name.get_extension().to_lower()
	if not (ext in BG_EXTENSIONS):
		return
	var full_path: String = BACKGROUNDS_DIR + "/" + clean_name
	if seen.has(full_path):
		return
	if ResourceLoader.exists(full_path):
		seen[full_path] = true
		_scanned_bg_files.append(clean_name)

func _sync_ui_from_state() -> void:
	_syncing_ui = true
	var selected_idx: int = 0
	for i in range(_bg_option.item_count):
		if str(_bg_option.get_item_metadata(i)) == bg_path:
			selected_idx = i
			break
	if selected_idx == 0 and bg_path != "":
		bg_path = ""
	_bg_option.select(selected_idx)
	_bg_color_btn.color = bg_color
	_bg_color_row.visible = (bg_path == "")
	_brightness_slider.value = bg_brightness
	_blur_slider.value = bg_blur
	_volume_slider.value = sfx_volume
	_update_value_labels()
	_update_tilt_toggle_visual()
	_syncing_ui = false

func _update_value_labels() -> void:
	_brightness_val_lbl.text = "%d%%" % int(round(bg_brightness * 100.0))
	_blur_val_lbl.text = "%.1f px" % bg_blur
	_volume_val_lbl.text = "%d%%" % int(round(sfx_volume * 100.0))

func _update_tilt_toggle_visual() -> void:
	if _tilt_toggle_btn == null:
		return
	_tilt_toggle_btn.text = "Enabled" if card_tilt_enabled else "Disabled"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.44, 0.28, 0.96) if card_tilt_enabled else Color(0.20, 0.22, 0.28, 0.94)
	sb.border_color = Color(0.38, 0.85, 0.56, 0.95) if card_tilt_enabled else Color(0.45, 0.48, 0.58, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	var sb_hov := StyleBoxFlat.new()
	sb_hov.bg_color = sb.bg_color.lightened(0.12)
	sb_hov.border_color = sb.border_color.lightened(0.15)
	sb_hov.set_border_width_all(2)
	sb_hov.set_corner_radius_all(10)
	_tilt_toggle_btn.add_theme_stylebox_override("normal", sb)
	_tilt_toggle_btn.add_theme_stylebox_override("hover", sb_hov)
	_tilt_toggle_btn.add_theme_stylebox_override("pressed", sb_hov)
	_tilt_toggle_btn.add_theme_color_override("font_color", Color.WHITE)

func _on_bg_selected(index: int) -> void:
	if _syncing_ui:
		return
	bg_path = str(_bg_option.get_item_metadata(index))
	_bg_color_row.visible = (bg_path == "")
	_apply_background_settings()
	_save_settings_now()

func _on_bg_color_changed(clr: Color) -> void:
	if _syncing_ui:
		return
	bg_color = clr
	_apply_background_settings()
	_schedule_save()

func _on_brightness_changed(val: float) -> void:
	if _syncing_ui:
		return
	bg_brightness = clampf(val, 0.10, 1.0)
	_update_value_labels()
	_apply_background_settings()
	_schedule_save()

func _on_blur_changed(val: float) -> void:
	if _syncing_ui:
		return
	bg_blur = clampf(val, 0.0, 24.0)
	_update_value_labels()
	_apply_background_settings()
	_schedule_save()

func _on_volume_changed(val: float) -> void:
	if _syncing_ui:
		return
	sfx_volume = clampf(val, 0.0, 1.0)
	_update_value_labels()
	_schedule_save()

func _on_card_tilt_toggled() -> void:
	if _syncing_ui:
		return
	card_tilt_enabled = not card_tilt_enabled
	_update_tilt_toggle_visual()
	card_tilt_setting_changed.emit(card_tilt_enabled)
	_save_settings_now()

func _on_reset_pressed() -> void:
	bg_path = DEFAULT_BG_PATH
	bg_color = DEFAULT_BG_COLOR
	bg_brightness = DEFAULT_BRIGHTNESS
	bg_blur = DEFAULT_BLUR
	sfx_volume = DEFAULT_SFX_VOLUME
	card_tilt_enabled = DEFAULT_CARD_TILT
	card_tilt_setting_changed.emit(card_tilt_enabled)
	_apply_background_settings()
	_sync_ui_from_state()
	_save_settings_now()

func _apply_background_settings() -> void:
	if _bg_color_rect == null or _bg_tex_rect == null:
		return
	_bg_color_rect.color = Color(
		bg_color.r * bg_brightness,
		bg_color.g * bg_brightness,
		bg_color.b * bg_brightness,
		1.0
	)
	if bg_path != "" and ResourceLoader.exists(bg_path):
		var tex: Variant = load(bg_path)
		if tex is Texture2D:
			_bg_tex_rect.texture = tex
			_bg_tex_rect.visible = true
		else:
			_bg_tex_rect.texture = null
			_bg_tex_rect.visible = false
	else:
		_bg_tex_rect.texture = null
		_bg_tex_rect.visible = false

	if bg_blur > 0.05 and _bg_shader_mat != null:
		_bg_tex_rect.material = _bg_shader_mat
		_bg_tex_rect.modulate = Color.WHITE
		_bg_shader_mat.set_shader_parameter("blur_radius", bg_blur)
		_bg_shader_mat.set_shader_parameter("brightness", bg_brightness)
	else:
		_bg_tex_rect.material = null
		_bg_tex_rect.modulate = Color(bg_brightness, bg_brightness, bg_brightness, 1.0)

func _schedule_save() -> void:
	if _save_timer != null:
		_save_timer.start()

func _save_settings_now() -> void:
	var data: Dictionary = {
		"bg_path": bg_path,
		"bg_color": bg_color.to_html(false),
		"bg_brightness": bg_brightness,
		"bg_blur": bg_blur,
		"sfx_volume": sfx_volume,
		"card_tilt_enabled": card_tilt_enabled
	}
	if OS.has_feature("web"):
		JavaScriptBridge.eval(
			"try { window.localStorage.setItem(%s, %s); } catch (e) {}" % [
				JSON.stringify(WEB_STORAGE_KEY),
				JSON.stringify(JSON.stringify(data))
			],
			true
		)
	var cfg := ConfigFile.new()
	cfg.set_value("appearance", "bg_path", bg_path)
	cfg.set_value("appearance", "bg_color", bg_color.to_html(false))
	cfg.set_value("appearance", "bg_brightness", bg_brightness)
	cfg.set_value("appearance", "bg_blur", bg_blur)
	cfg.set_value("appearance", "card_tilt_enabled", card_tilt_enabled)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.save(APPEARANCE_CONFIG_PATH)

func _load_settings() -> void:
	var loaded_from_web: bool = false
	if OS.has_feature("web"):
		var raw_var: Variant = JavaScriptBridge.eval(
			"(function(){ try { return window.localStorage.getItem(%s) || ''; } catch (e) { return ''; } })()" % JSON.stringify(WEB_STORAGE_KEY),
			true
		)
		if typeof(raw_var) == TYPE_STRING and str(raw_var).strip_edges() != "":
			var parsed: Variant = JSON.parse_string(str(raw_var))
			if typeof(parsed) == TYPE_DICTIONARY:
				var d: Dictionary = parsed
				bg_path = str(d.get("bg_path", DEFAULT_BG_PATH))
				bg_color = Color.html(str(d.get("bg_color", DEFAULT_BG_COLOR.to_html(false))))
				bg_brightness = clampf(float(d.get("bg_brightness", DEFAULT_BRIGHTNESS)), 0.10, 1.0)
				bg_blur = clampf(float(d.get("bg_blur", DEFAULT_BLUR)), 0.0, 24.0)
				sfx_volume = clampf(float(d.get("sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0)
				card_tilt_enabled = bool(d.get("card_tilt_enabled", DEFAULT_CARD_TILT))
				loaded_from_web = true

	if not loaded_from_web:
		var cfg := ConfigFile.new()
		if cfg.load(APPEARANCE_CONFIG_PATH) == OK:
			bg_path = str(cfg.get_value("appearance", "bg_path", DEFAULT_BG_PATH))
			bg_color = Color.html(str(cfg.get_value("appearance", "bg_color", DEFAULT_BG_COLOR.to_html(false))))
			bg_brightness = clampf(float(cfg.get_value("appearance", "bg_brightness", DEFAULT_BRIGHTNESS)), 0.10, 1.0)
			bg_blur = clampf(float(cfg.get_value("appearance", "bg_blur", DEFAULT_BLUR)), 0.0, 24.0)
			card_tilt_enabled = bool(cfg.get_value("appearance", "card_tilt_enabled", DEFAULT_CARD_TILT))
			sfx_volume = clampf(float(cfg.get_value("audio", "sfx_volume", DEFAULT_SFX_VOLUME)), 0.0, 1.0)

	if bg_path != "" and not ResourceLoader.exists(bg_path):
		bg_path = DEFAULT_BG_PATH

class FullscreenCornerIcon:
	extends Control

	var icon_color: Color = Color(0.92, 0.94, 0.98, 1.0)

	func _init(p_size: Vector2 = Vector2(34, 34), p_color: Color = Color(0.92, 0.94, 0.98, 1.0)) -> void:
		custom_minimum_size = p_size
		size = p_size
		icon_color = p_color
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		var pad: float = minf(w, h) * 0.16
		var arm: float = minf(w, h) * 0.26
		var sw: float = maxf(2.6, minf(w, h) * 0.10)
		var l: float = pad
		var t: float = pad
		var r: float = w - pad
		var b: float = h - pad
		# Top-left
		draw_line(Vector2(l, t + arm), Vector2(l, t), icon_color, sw, true)
		draw_line(Vector2(l, t), Vector2(l + arm, t), icon_color, sw, true)
		# Top-right
		draw_line(Vector2(r - arm, t), Vector2(r, t), icon_color, sw, true)
		draw_line(Vector2(r, t), Vector2(r, t + arm), icon_color, sw, true)
		# Bottom-left
		draw_line(Vector2(l, b - arm), Vector2(l, b), icon_color, sw, true)
		draw_line(Vector2(l, b), Vector2(l + arm, b), icon_color, sw, true)
		# Bottom-right
		draw_line(Vector2(r - arm, b), Vector2(r, b), icon_color, sw, true)
		draw_line(Vector2(r, b), Vector2(r, b - arm), icon_color, sw, true)
