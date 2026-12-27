class_name ColorPickerStyler
extends RefCounted

const REST_POS := Vector2(1152.0, 232.0)
const OFF_SCREEN_X := 1950.0

var _backdrop: PanelContainer = null
var _grid: GridContainer = null
var _purple_btn: Button = null
var _slide_tween: Tween = null
var _is_open: bool = false

static func wrap_color_picker(parent_node: Node, grid: GridContainer, purple_btn: Button) -> ColorPickerStyler:
	var inst := ColorPickerStyler.new()
	inst._setup(parent_node, grid, purple_btn)
	return inst

func _setup(parent_node: Node, grid: GridContainer, purple_btn: Button) -> void:
	_grid = grid
	_purple_btn = purple_btn

	_backdrop = PanelContainer.new()
	_backdrop.name = "ColorPickerPanel"
	_backdrop.visible = false
	_backdrop.z_index = 22
	_backdrop.position = REST_POS
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.15, 0.94)
	sb.border_color = Color(0.38, 0.45, 0.62, 0.90)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.60)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 5)
	_backdrop.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 16)
	_backdrop.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "Choose Color"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 24)
	hdr.add_theme_color_override("font_color", Color(0.90, 0.94, 1.0))
	hdr.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	hdr.add_theme_constant_override("shadow_offset_x", 1)
	hdr.add_theme_constant_override("shadow_offset_y", 2)
	vbox.add_child(hdr)

	if _grid != null:
		var old_parent := _grid.get_parent()
		if old_parent != null:
			old_parent.remove_child(_grid)
		_grid.visible = true
		_grid.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_grid.position = Vector2.ZERO
		_grid.add_theme_constant_override("h_separation", 14)
		_grid.add_theme_constant_override("v_separation", 14)
		vbox.add_child(_grid)

	parent_node.add_child(_backdrop)
	_style_all_buttons()

func _style_all_buttons() -> void:
	if _grid == null:
		return
	var palette := {
		"RedButton": CardCatalog.get_color(CardCatalog.CLR_RED),
		"BlueButton": CardCatalog.get_color(CardCatalog.CLR_BLUE),
		"GreenButton": CardCatalog.get_color(CardCatalog.CLR_GREEN),
		"YellowButton": CardCatalog.get_color(CardCatalog.CLR_YELLOW),
		"PurpleButton": CardCatalog.get_color(CardCatalog.CLR_PURPLE)
	}
	for child in _grid.get_children():
		if child is Button:
			var base_col: Color = palette.get(child.name, Color(0.25, 0.28, 0.35))
			_apply_square_style(child, base_col)

func _apply_square_style(btn: Button, base_col: Color) -> void:
	var sb_norm := StyleBoxFlat.new()
	sb_norm.bg_color = base_col
	sb_norm.border_color = Color(1.0, 1.0, 1.0, 0.55)
	sb_norm.set_border_width_all(3)
	sb_norm.set_corner_radius_all(12)
	sb_norm.shadow_color = Color(0.0, 0.0, 0.0, 0.38)
	sb_norm.shadow_size = 5
	sb_norm.shadow_offset = Vector2(0, 3)

	var sb_hover := StyleBoxFlat.new()
	sb_hover.bg_color = base_col.lightened(0.16)
	sb_hover.border_color = Color(1.0, 1.0, 1.0, 0.96)
	sb_hover.set_border_width_all(4)
	sb_hover.set_corner_radius_all(12)
	sb_hover.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb_hover.shadow_size = 6
	sb_hover.shadow_offset = Vector2(0, 3)

	var sb_press := StyleBoxFlat.new()
	sb_press.bg_color = base_col.darkened(0.10)
	sb_press.border_color = Color(1.0, 0.95, 0.72, 1.0)
	sb_press.set_border_width_all(4)
	sb_press.set_corner_radius_all(12)

	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", sb_norm)
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("pressed", sb_press)
	btn.add_theme_stylebox_override("hover_pressed", sb_press)
	btn.add_theme_font_size_override("font_size", 26)
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.82))
	btn.add_theme_constant_override("shadow_offset_x", 1)
	btn.add_theme_constant_override("shadow_offset_y", 2)

func open_for_card(card: Card) -> void:
	if _backdrop == null or _grid == null:
		return
	var allow_purple: bool = (card != null and card.weight == CardCatalog.W_COLOR_STACK)
	if _purple_btn != null:
		_purple_btn.visible = allow_purple
	var btn_sz := Vector2(152, 100) if allow_purple else Vector2(152, 152)
	for child in _grid.get_children():
		if child is Button:
			child.custom_minimum_size = btn_sz
	_backdrop.reset_size()

	_is_open = true
	_backdrop.visible = true
	if _slide_tween != null:
		_slide_tween.kill()
	_backdrop.position = Vector2(OFF_SCREEN_X, REST_POS.y)
	_backdrop.modulate = Color(1.0, 1.0, 1.0, 0.35)
	_slide_tween = _backdrop.create_tween()
	_slide_tween.tween_property(_backdrop, "position:x", REST_POS.x, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_slide_tween.parallel().tween_property(_backdrop, "modulate:a", 1.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func close_picker(animate: bool = true) -> void:
	if _backdrop == null:
		return
	if not _is_open and not _backdrop.visible:
		return
	_is_open = false
	if _slide_tween != null:
		_slide_tween.kill()
		_slide_tween = null
	if not animate:
		_backdrop.visible = false
		_backdrop.position = REST_POS
		_backdrop.modulate = Color.WHITE
		return
	_slide_tween = _backdrop.create_tween()
	_slide_tween.tween_property(_backdrop, "position:x", OFF_SCREEN_X, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_slide_tween.parallel().tween_property(_backdrop, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_slide_tween.finished.connect(func():
		if not _is_open and is_instance_valid(_backdrop):
			_backdrop.visible = false
			_backdrop.modulate = Color.WHITE
	)
