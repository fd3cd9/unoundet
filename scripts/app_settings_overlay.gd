extends Node

signal card_tilt_setting_changed(enabled: bool)
signal supercard_palette_changed(palette_id: String)
signal locale_changed(locale_code: String)

var bg_path: String = AppearanceStore.DEFAULT_BG_PATH
var bg_color: Color = AppearanceStore.DEFAULT_BG_COLOR
var bg_brightness: float = AppearanceStore.DEFAULT_BRIGHTNESS
var bg_blur: float = AppearanceStore.DEFAULT_BLUR
var sfx_volume: float = AppearanceStore.DEFAULT_SFX_VOLUME
var card_tilt_enabled: bool = AppearanceStore.DEFAULT_CARD_TILT
var supercard_palette: String = AppearanceStore.DEFAULT_SUPERCARD_PALETTE
var locale_code: String = AppearanceStore.DEFAULT_LOCALE

var _sfx: SfxManager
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
var _super_palette_option: OptionButton
var _locale_option: OptionButton
var _card_gallery_modal: CardGalleryModal = null
var _i18n_bindings: Array = []

var _syncing_ui: bool = false
var _save_timer: Timer

func _ready() -> void:
	randomize()
	_load_settings()
	locale_code = LocaleManager.apply_locale(locale_code)
	_sfx = SfxManager.new()
	_sfx.name = "SfxManager"
	add_child(_sfx)
	_sfx.setup(sfx_volume)
	_build_background_layer()
	_build_settings_ui_layer()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.2
	_save_timer.timeout.connect(_save_settings_now)
	add_child(_save_timer)
	CardVisualFactory.set_supercard_palette(supercard_palette)
	_apply_background_settings()

func play_turn_sound(is_our_turn: bool) -> void:
	if _sfx != null:
		_sfx.play_turn_sound(is_our_turn)

func play_take_deck_sound() -> void:
	if _sfx != null:
		_sfx.play_take_deck_sound()

func play_ui_click_sound() -> void:
	if _sfx != null:
		_sfx.play_ui_click_sound()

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
	_modal_panel.offset_top = -486.0
	_modal_panel.offset_right = 440.0
	_modal_panel.offset_bottom = 486.0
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
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_bottom", 28)
	_modal_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var header := Label.new()
	_bind_i18n(header, "Visual & Sound Settings")
	header.add_theme_font_size_override("font_size", 36)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(header)

	# Language selector (dynamically populated from LocaleManager.SUPPORTED_LOCALES)
	var lang_row := HBoxContainer.new()
	lang_row.add_theme_constant_override("separation", 16)
	vbox.add_child(lang_row)

	var lang_lbl := Label.new()
	_bind_i18n(lang_lbl, "Language:")
	lang_lbl.custom_minimum_size = Vector2(260, 0)
	lang_row.add_child(lang_lbl)

	_locale_option = OptionButton.new()
	_locale_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_locale_option.custom_minimum_size = Vector2(0, 52)
	var locales: Array = LocaleManager.get_supported_locales()
	for i in range(locales.size()):
		var entry: Dictionary = locales[i]
		_locale_option.add_item(str(entry.get("label", entry.get("code", ""))), i)
		_locale_option.set_item_metadata(i, str(entry.get("code", "")))
	_locale_option.item_selected.connect(_on_locale_selected)
	lang_row.add_child(_locale_option)

	# Background selector
	var bg_row := HBoxContainer.new()
	bg_row.add_theme_constant_override("separation", 16)
	vbox.add_child(bg_row)

	var bg_lbl := Label.new()
	_bind_i18n(bg_lbl, "Background:")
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
	_bind_i18n(clr_lbl, "Background Color:")
	clr_lbl.custom_minimum_size = Vector2(260, 0)
	_bg_color_row.add_child(clr_lbl)

	_bg_color_btn = ColorPickerButton.new()
	_bg_color_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bg_color_btn.custom_minimum_size = Vector2(0, 52)
	_bg_color_btn.edit_alpha = false
	_bg_color_btn.color_changed.connect(_on_bg_color_changed)
	_bg_color_row.add_child(_bg_color_btn)

	# Sliders
	var br_res := _create_slider_row("Brightness (Dimming):", 0.10, 1.0, 0.01)
	vbox.add_child(br_res["row"])
	_brightness_slider = br_res["slider"]
	_brightness_val_lbl = br_res["val_label"]
	_brightness_slider.value_changed.connect(_on_brightness_changed)

	var bl_res := _create_slider_row("Background Blur:", 0.0, 24.0, 0.5)
	vbox.add_child(bl_res["row"])
	_blur_slider = bl_res["slider"]
	_blur_val_lbl = bl_res["val_label"]
	_blur_slider.value_changed.connect(_on_blur_changed)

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
	_bind_i18n(tilt_lbl, "Card 3D Tilt Animation:")
	tilt_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tilt_row.add_child(tilt_lbl)

	_tilt_toggle_btn = Button.new()
	_tilt_toggle_btn.custom_minimum_size = Vector2(210, 50)
	_tilt_toggle_btn.focus_mode = Control.FOCUS_NONE
	_tilt_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tilt_toggle_btn.pressed.connect(_on_card_tilt_toggled)
	tilt_row.add_child(_tilt_toggle_btn)

	# Supercard gradient palette selector
	var pal_row := HBoxContainer.new()
	pal_row.add_theme_constant_override("separation", 16)
	vbox.add_child(pal_row)

	var pal_lbl := Label.new()
	_bind_i18n(pal_lbl, "Supercard Gradient:")
	pal_lbl.custom_minimum_size = Vector2(260, 0)
	pal_row.add_child(pal_lbl)

	_super_palette_option = OptionButton.new()
	_super_palette_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_super_palette_option.custom_minimum_size = Vector2(0, 52)
	for i in range(CardVisualFactory.SUPERCARD_PALETTE_ORDER.size()):
		var pid: String = CardVisualFactory.SUPERCARD_PALETTE_ORDER[i]
		_super_palette_option.add_item(CardVisualFactory.get_supercard_palette_name(pid), i)
		_super_palette_option.set_item_metadata(i, pid)
	_super_palette_option.item_selected.connect(_on_super_palette_selected)
	pal_row.add_child(_super_palette_option)

	# Dev card preview gallery button row
	var dev_row := HBoxContainer.new()
	dev_row.add_theme_constant_override("separation", 16)
	vbox.add_child(dev_row)

	var dev_lbl := Label.new()
	_bind_i18n(dev_lbl, "Card Preview (Dev):")
	dev_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dev_row.add_child(dev_lbl)

	var gallery_btn := Button.new()
	_bind_i18n(gallery_btn, "Open Gallery")
	gallery_btn.custom_minimum_size = Vector2(210, 50)
	gallery_btn.focus_mode = Control.FOCUS_NONE
	gallery_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var g_sb := StyleBoxFlat.new()
	g_sb.bg_color = Color(0.20, 0.17, 0.08, 0.95)
	g_sb.border_color = Color(0.92, 0.76, 0.30, 0.92)
	g_sb.set_border_width_all(2)
	g_sb.set_corner_radius_all(10)
	var g_hov := g_sb.duplicate() as StyleBoxFlat
	g_hov.bg_color = Color(0.30, 0.25, 0.11, 0.98)
	gallery_btn.add_theme_stylebox_override("normal", g_sb)
	gallery_btn.add_theme_stylebox_override("hover", g_hov)
	gallery_btn.add_theme_stylebox_override("pressed", g_hov)
	gallery_btn.add_theme_color_override("font_color", Color(1.0, 0.92, 0.65))
	gallery_btn.pressed.connect(_on_open_card_gallery_pressed)
	dev_row.add_child(gallery_btn)

	# Bottom actions
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 16)
	actions.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(actions)

	var fs_btn := Button.new()
	_bind_i18n(fs_btn, "Fullscreen")
	fs_btn.custom_minimum_size = Vector2(170, 62)
	fs_btn.focus_mode = Control.FOCUS_NONE
	fs_btn.pressed.connect(_on_toggle_fullscreen_pressed)
	actions.add_child(fs_btn)

	var test_btn := Button.new()
	_bind_i18n(test_btn, "Test Sound")
	test_btn.custom_minimum_size = Vector2(170, 62)
	test_btn.focus_mode = Control.FOCUS_NONE
	test_btn.set_meta("skip_ui_click", true)
	test_btn.pressed.connect(func(): play_turn_sound(true))
	actions.add_child(test_btn)

	var reset_btn := Button.new()
	_bind_i18n(reset_btn, "Reset")
	reset_btn.custom_minimum_size = Vector2(130, 62)
	reset_btn.focus_mode = Control.FOCUS_NONE
	reset_btn.pressed.connect(_on_reset_pressed)
	actions.add_child(reset_btn)

	var close_btn := Button.new()
	_bind_i18n(close_btn, "Save & Close")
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
	if not UiUtils.is_mobile_web():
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
	_bind_i18n(lbl, title_txt)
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
	var files := AppearanceStore.scan_background_files()
	_bg_option.clear()
	_bg_option.add_item(tr("Solid Color"), 0)
	_bg_option.set_item_metadata(0, "")

	var idx: int = 1
	for fname in files:
		var full_path: String = AppearanceStore.BACKGROUNDS_DIR + "/" + fname
		var display_name: String = fname.get_basename().replace("_", " ")
		_bg_option.add_item(display_name, idx)
		_bg_option.set_item_metadata(idx, full_path)
		idx += 1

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
	if _locale_option != null:
		var loc_idx: int = 0
		for i in range(_locale_option.item_count):
			if str(_locale_option.get_item_metadata(i)) == locale_code:
				loc_idx = i
				break
		_locale_option.select(loc_idx)
	if _super_palette_option != null:
		var pal_idx: int = 0
		for i in range(_super_palette_option.item_count):
			if str(_super_palette_option.get_item_metadata(i)) == supercard_palette:
				pal_idx = i
				break
		_super_palette_option.select(pal_idx)
	_syncing_ui = false

func _update_value_labels() -> void:
	_brightness_val_lbl.text = "%d%%" % int(round(bg_brightness * 100.0))
	_blur_val_lbl.text = "%.1f px" % bg_blur
	_volume_val_lbl.text = "%d%%" % int(round(sfx_volume * 100.0))

func _update_tilt_toggle_visual() -> void:
	if _tilt_toggle_btn == null:
		return
	_tilt_toggle_btn.text = tr("Enabled") if card_tilt_enabled else tr("Disabled")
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
	if _sfx != null:
		_sfx.volume = sfx_volume
	_update_value_labels()
	_schedule_save()

func _on_card_tilt_toggled() -> void:
	if _syncing_ui:
		return
	card_tilt_enabled = not card_tilt_enabled
	_update_tilt_toggle_visual()
	card_tilt_setting_changed.emit(card_tilt_enabled)
	_save_settings_now()

func _on_open_card_gallery_pressed() -> void:
	if _card_gallery_modal == null:
		_card_gallery_modal = CardGalleryModal.new()
		_card_gallery_modal.name = "CardGalleryModal"
		add_child(_card_gallery_modal)
	_card_gallery_modal.open_modal()

func set_supercard_palette(palette_id: String) -> void:
	var chosen: String = palette_id if CardVisualFactory.SUPERCARD_PALETTES.has(palette_id) else AppearanceStore.DEFAULT_SUPERCARD_PALETTE
	if supercard_palette == chosen and CardVisualFactory.get_supercard_palette() == chosen:
		return
	supercard_palette = chosen
	CardVisualFactory.set_supercard_palette(supercard_palette)
	if _super_palette_option != null:
		var prev_sync: bool = _syncing_ui
		_syncing_ui = true
		for i in range(_super_palette_option.item_count):
			if str(_super_palette_option.get_item_metadata(i)) == supercard_palette:
				_super_palette_option.select(i)
				break
		_syncing_ui = prev_sync
	supercard_palette_changed.emit(supercard_palette)
	_save_settings_now()

func _bind_i18n(node: Control, key: String) -> void:
	node.set("text", tr(key))
	_i18n_bindings.append({ "node": node, "key": key })

func _refresh_localized_ui() -> void:
	for entry in _i18n_bindings:
		var n: Control = entry.get("node")
		if n != null and is_instance_valid(n):
			n.set("text", tr(str(entry.get("key", ""))))
	if _fullscreen_button != null:
		_fullscreen_button.tooltip_text = tr("Toggle Fullscreen")
	if _gear_button != null:
		_gear_button.tooltip_text = tr("Appearance & Sound Settings")
	if _bg_option != null and _bg_option.item_count > 0:
		_bg_option.set_item_text(0, tr("Solid Color"))
	_update_tilt_toggle_visual()

func set_locale_code(new_code: String) -> void:
	var norm: String = LocaleManager.apply_locale(new_code)
	locale_code = norm
	if _locale_option != null:
		var prev_sync: bool = _syncing_ui
		_syncing_ui = true
		for i in range(_locale_option.item_count):
			if str(_locale_option.get_item_metadata(i)) == locale_code:
				_locale_option.select(i)
				break
		_syncing_ui = prev_sync
	_refresh_localized_ui()
	locale_changed.emit(locale_code)
	_save_settings_now()

func _on_locale_selected(index: int) -> void:
	if _syncing_ui or _locale_option == null:
		return
	set_locale_code(str(_locale_option.get_item_metadata(index)))

func _on_super_palette_selected(index: int) -> void:
	if _syncing_ui or _super_palette_option == null:
		return
	set_supercard_palette(str(_super_palette_option.get_item_metadata(index)))

func _on_reset_pressed() -> void:
	bg_path = AppearanceStore.DEFAULT_BG_PATH
	bg_color = AppearanceStore.DEFAULT_BG_COLOR
	bg_brightness = AppearanceStore.DEFAULT_BRIGHTNESS
	bg_blur = AppearanceStore.DEFAULT_BLUR
	sfx_volume = AppearanceStore.DEFAULT_SFX_VOLUME
	if _sfx != null:
		_sfx.volume = sfx_volume
	card_tilt_enabled = AppearanceStore.DEFAULT_CARD_TILT
	supercard_palette = AppearanceStore.DEFAULT_SUPERCARD_PALETTE
	locale_code = LocaleManager.apply_locale(AppearanceStore.DEFAULT_LOCALE)
	CardVisualFactory.set_supercard_palette(supercard_palette)
	_refresh_localized_ui()
	card_tilt_setting_changed.emit(card_tilt_enabled)
	supercard_palette_changed.emit(supercard_palette)
	locale_changed.emit(locale_code)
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
	AppearanceStore.save_settings(bg_path, bg_color, bg_brightness, bg_blur, sfx_volume, card_tilt_enabled, supercard_palette, locale_code)

func _load_settings() -> void:
	var loaded := AppearanceStore.load_settings()
	bg_path = str(loaded["bg_path"])
	bg_color = loaded["bg_color"]
	bg_brightness = float(loaded["bg_brightness"])
	bg_blur = float(loaded["bg_blur"])
	sfx_volume = float(loaded["sfx_volume"])
	card_tilt_enabled = bool(loaded["card_tilt_enabled"])
	supercard_palette = str(loaded.get("supercard_palette", AppearanceStore.DEFAULT_SUPERCARD_PALETTE))
	locale_code = LocaleManager.normalize_locale(str(loaded.get("locale", LocaleManager.detect_initial_locale())))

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
		draw_line(Vector2(l, t + arm), Vector2(l, t), icon_color, sw, true)
		draw_line(Vector2(l, t), Vector2(l + arm, t), icon_color, sw, true)
		draw_line(Vector2(r - arm, t), Vector2(r, t), icon_color, sw, true)
		draw_line(Vector2(r, t), Vector2(r, t + arm), icon_color, sw, true)
		draw_line(Vector2(l, b - arm), Vector2(l, b), icon_color, sw, true)
		draw_line(Vector2(l, b), Vector2(l + arm, b), icon_color, sw, true)
		draw_line(Vector2(r - arm, b), Vector2(r, b), icon_color, sw, true)
		draw_line(Vector2(r, b), Vector2(r, b - arm), icon_color, sw, true)
