class_name HistoryDrawer
extends Control

const DRAWER_TOP := 244.0
const DRAWER_HEIGHT := 138.0
const EXPANDED_LEFT := 1452.0
const EXPANDED_WIDTH := 468.0
const COLLAPSED_VISIBLE_WIDTH := 89.0
const HANDLE_WIDTH := 38.0
const CLOSE_GRACE_SEC := 0.16

const DIM_MODULATE := Color(0.68, 0.72, 0.80, 0.72)
const FULL_MODULATE := Color(1.0, 1.0, 1.0, 1.0)

var _panel: PanelContainer = null
var _handle_btn: Button = null
var _chevron_icon: ChevronIcon = null
var _scroll_history: ScrollContainer = null
var _empty_placeholder: Panel = null

var _is_expanded: bool = false
var _pinned_open: bool = false
var _suppress_hover_until_exit: bool = false
var _slide_tween: Tween = null
var _hover_grace_timer: float = 0.0

class ChevronIcon extends Control:
	var flip: float = 0.0:
		set(v):
			flip = v
			queue_redraw()
	var stroke_color: Color = Color(0.86, 0.92, 1.0, 0.92):
		set(v):
			stroke_color = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var cx: float = size.x * 0.5
		var cy: float = size.y * 0.5
		var half_w: float = 8.0
		var half_h: float = 16.0
		# flip == 0 draws '<', flip == 1 draws '>'
		var dir: float = lerpf(1.0, -1.0, flip)
		var pts := PackedVector2Array([
			Vector2(cx + half_w * dir, cy - half_h),
			Vector2(cx - half_w * dir, cy),
			Vector2(cx + half_w * dir, cy + half_h)
		])
		draw_polyline(pts, stroke_color, 4.0, true)

static func wrap_scroll_history(parent_node: Node, scroll_hist: ScrollContainer) -> HistoryDrawer:
	var drawer := HistoryDrawer.new()
	drawer.name = "HistoryDrawer"
	parent_node.add_child(drawer)
	drawer._attach(scroll_hist)
	return drawer

func _init() -> void:
	position = Vector2(EXPANDED_LEFT, DRAWER_TOP)
	size = Vector2(EXPANDED_WIDTH, DRAWER_HEIGHT)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5

func _attach(scroll_hist: ScrollContainer) -> void:
	_scroll_history = scroll_hist

	_panel = PanelContainer.new()
	_panel.position = Vector2(EXPANDED_WIDTH - COLLAPSED_VISIBLE_WIDTH, 0.0)
	_panel.custom_minimum_size = Vector2(EXPANDED_WIDTH, DRAWER_HEIGHT)
	_panel.size = Vector2(EXPANDED_WIDTH, DRAWER_HEIGHT)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_apply_panel_style(false)
	add_child(_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	_panel.add_child(row)

	# Wide left handle strip with crisp '<' / '>' chevron
	_handle_btn = Button.new()
	_handle_btn.custom_minimum_size = Vector2(HANDLE_WIDTH, DRAWER_HEIGHT - 4.0)
	_handle_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_handle_btn.focus_mode = Control.FOCUS_NONE
	_handle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_handle_btn.tooltip_text = tr("Card History")
	_apply_handle_style(false)
	_handle_btn.pressed.connect(_on_handle_pressed)
	row.add_child(_handle_btn)

	_chevron_icon = ChevronIcon.new()
	_chevron_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_handle_btn.add_child(_chevron_icon)

	var content_clip := MarginContainer.new()
	content_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_clip.add_theme_constant_override("margin_left", 6)
	content_clip.add_theme_constant_override("margin_right", 8)
	content_clip.add_theme_constant_override("margin_top", 4)
	content_clip.add_theme_constant_override("margin_bottom", 4)
	content_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(content_clip)

	if _scroll_history != null:
		var old_parent := _scroll_history.get_parent()
		if old_parent != null:
			old_parent.remove_child(_scroll_history)
		_scroll_history.custom_minimum_size = Vector2(0, 126)
		_scroll_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_scroll_history.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_scroll_history.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll_history.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		_scroll_history.modulate = DIM_MODULATE
		_scroll_history.mouse_filter = Control.MOUSE_FILTER_PASS
		content_clip.add_child(_scroll_history)

	_empty_placeholder = Panel.new()
	_empty_placeholder.custom_minimum_size = Vector2(86, 120)
	_empty_placeholder.size = Vector2(86, 120)
	_empty_placeholder.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_empty_placeholder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_empty_placeholder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var esb := StyleBoxFlat.new()
	esb.bg_color = Color(0.14, 0.17, 0.24, 0.45)
	esb.border_color = Color(0.45, 0.54, 0.68, 0.55)
	esb.set_border_width_all(2)
	esb.set_corner_radius_all(10)
	_empty_placeholder.add_theme_stylebox_override("panel", esb)
	var elbl := Label.new()
	elbl.text = tr("History")
	elbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	elbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	elbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	elbl.add_theme_font_size_override("font_size", 14)
	elbl.add_theme_color_override("font_color", Color(0.66, 0.74, 0.86, 0.72))
	elbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_empty_placeholder.add_child(elbl)
	content_clip.add_child(_empty_placeholder)

	set_has_cards(false)
	set_process(true)

func set_has_cards(has_cards: bool) -> void:
	if _empty_placeholder != null:
		_empty_placeholder.visible = not has_cards
	if _scroll_history != null:
		_scroll_history.visible = has_cards

func _process(delta: float) -> void:
	if _panel == null or not is_visible_in_tree():
		return
	var mp: Vector2 = get_global_mouse_position()
	var active_rect: Rect2 = get_global_rect().intersection(_panel.get_global_rect())
	var hovered: bool = active_rect.has_point(mp)
	if not hovered:
		_suppress_hover_until_exit = false
	if hovered and not _suppress_hover_until_exit:
		_hover_grace_timer = CLOSE_GRACE_SEC
		if not _is_expanded:
			_set_expanded(true)
	elif not _pinned_open and _is_expanded:
		_hover_grace_timer -= delta
		if _hover_grace_timer <= 0.0:
			_set_expanded(false)

func _on_handle_pressed() -> void:
	if _is_expanded:
		_pinned_open = false
		_suppress_hover_until_exit = true
		_set_expanded(false)
	else:
		_pinned_open = true
		_suppress_hover_until_exit = false
		_set_expanded(true)

func _set_expanded(expand: bool) -> void:
	if _is_expanded == expand:
		return
	_is_expanded = expand
	_apply_panel_style(expand)
	_apply_handle_style(expand)

	if _scroll_history != null:
		_scroll_history.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if expand else ScrollContainer.SCROLL_MODE_SHOW_NEVER
		if not expand:
			_scroll_history.scroll_horizontal = 0

	var target_x: float = 0.0 if expand else (EXPANDED_WIDTH - COLLAPSED_VISIBLE_WIDTH)
	var target_mod: Color = FULL_MODULATE if expand else DIM_MODULATE
	var target_flip: float = 1.0 if expand else 0.0

	if _slide_tween != null and _slide_tween.is_valid():
		_slide_tween.kill()
	_slide_tween = create_tween()
	_slide_tween.set_parallel(true)
	_slide_tween.tween_property(_panel, "position:x", target_x, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if _scroll_history != null:
		_slide_tween.tween_property(_scroll_history, "modulate", target_mod, 0.18)
	if _chevron_icon != null:
		_slide_tween.tween_method(func(v: float) -> void: _chevron_icon.flip = v, _chevron_icon.flip, target_flip, 0.18)
		_chevron_icon.stroke_color = Color(0.96, 0.98, 1.0, 1.0) if expand else Color(0.84, 0.90, 1.0, 0.90)

func _apply_panel_style(expanded: bool) -> void:
	if _panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.11, 0.16, 0.92 if expanded else 0.80)
	sb.border_color = Color(0.46, 0.62, 0.86, 0.92 if expanded else 0.72)
	sb.border_width_left = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_width_right = 0
	sb.corner_radius_top_left = 12
	sb.corner_radius_bottom_left = 12
	sb.corner_radius_top_right = 0
	sb.corner_radius_bottom_right = 0
	_panel.add_theme_stylebox_override("panel", sb)

func _apply_handle_style(expanded: bool) -> void:
	if _handle_btn == null:
		return
	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = Color(0.16, 0.22, 0.34, 0.92 if expanded else 0.85)
	normal_sb.border_color = Color(0.36, 0.46, 0.62, 0.65)
	normal_sb.border_width_right = 1
	normal_sb.corner_radius_top_left = 10
	normal_sb.corner_radius_bottom_left = 10

	var hover_sb := StyleBoxFlat.new()
	hover_sb.bg_color = Color(0.22, 0.32, 0.48, 0.98)
	hover_sb.border_color = Color(0.55, 0.76, 1.0, 0.85)
	hover_sb.border_width_right = 1
	hover_sb.corner_radius_top_left = 10
	hover_sb.corner_radius_bottom_left = 10

	_handle_btn.add_theme_stylebox_override("normal", normal_sb)
	_handle_btn.add_theme_stylebox_override("hover", hover_sb)
	_handle_btn.add_theme_stylebox_override("pressed", hover_sb)
