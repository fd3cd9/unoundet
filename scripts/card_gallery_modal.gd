class_name CardGalleryModal
extends CanvasLayer

const CARD_SIZE := Vector2(142, 199)
const CARD_FONT_SZ := 30

var _selected_color: int = CardCatalog.CLR_RED
var _color_buttons: Dictionary = {}
var _palette_buttons: Dictionary = {}
var _colored_grid: GridContainer = null
var _tilt_btn: Button = null

func _ready() -> void:
	layer = 110
	visible = false
	_build_ui()
	if not AppOverlay.card_tilt_setting_changed.is_connected(_on_tilt_setting_changed):
		AppOverlay.card_tilt_setting_changed.connect(_on_tilt_setting_changed)
	if not AppOverlay.supercard_palette_changed.is_connected(_on_super_palette_changed):
		AppOverlay.supercard_palette_changed.connect(_on_super_palette_changed)

func _exit_tree() -> void:
	if AppOverlay.card_tilt_setting_changed.is_connected(_on_tilt_setting_changed):
		AppOverlay.card_tilt_setting_changed.disconnect(_on_tilt_setting_changed)
	if AppOverlay.supercard_palette_changed.is_connected(_on_super_palette_changed):
		AppOverlay.supercard_palette_changed.disconnect(_on_super_palette_changed)

func _build_ui() -> void:
	var ui_theme := Theme.new()
	ui_theme.default_font_size = 22

	var root := Control.new()
	root.name = "CardGalleryRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.theme = ui_theme
	add_child(root)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.05, 0.80)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	backdrop.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			close_modal()
	)
	root.add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(1780, 960)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.15, 0.98)
	sb.border_color = Color(0.36, 0.44, 0.60, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(18)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.60)
	sb.shadow_size = 20
	panel.add_theme_stylebox_override("panel", sb)
	center.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	vbox.add_child(header)

	var title := Label.new()
	title.text = tr("Card Preview Gallery (Dev)")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0))
	header.add_child(title)

	_tilt_btn = Button.new()
	_tilt_btn.custom_minimum_size = Vector2(210, 48)
	_tilt_btn.focus_mode = Control.FOCUS_NONE
	_tilt_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_tilt_btn.pressed.connect(func() -> void:
		AppOverlay._on_card_tilt_toggled()
	)
	header.add_child(_tilt_btn)

	var close_btn := Button.new()
	close_btn.text = tr("Close")
	close_btn.custom_minimum_size = Vector2(126, 48)
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_btn.pressed.connect(close_modal)
	header.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	# Two-column content: Left = colored cards w/ color switcher; Right = Wilds, Supercards & Gold preview
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 26)
	vbox.add_child(body)

	# Left Section
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 1.55
	left_col.add_theme_constant_override("separation", 14)
	body.add_child(left_col)

	var left_top := HBoxContainer.new()
	left_top.add_theme_constant_override("separation", 12)
	left_col.add_child(left_top)

	var left_lbl := Label.new()
	left_lbl.text = tr("Colored Cards:")
	left_lbl.add_theme_font_size_override("font_size", 24)
	left_lbl.add_theme_color_override("font_color", Color(0.86, 0.91, 0.98))
	left_top.add_child(left_lbl)

	var colors_row := HBoxContainer.new()
	colors_row.add_theme_constant_override("separation", 10)
	left_top.add_child(colors_row)

	for clr_id in CardCatalog.ALL_PLAYABLE_COLORS:
		var cbtn := Button.new()
		cbtn.text = tr(CardCatalog.get_color_name(clr_id))
		cbtn.custom_minimum_size = Vector2(118, 44)
		cbtn.focus_mode = Control.FOCUS_NONE
		cbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cbtn.pressed.connect(_on_color_selected.bind(clr_id))
		colors_row.add_child(cbtn)
		_color_buttons[clr_id] = cbtn

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(left_scroll)

	var left_pad := MarginContainer.new()
	left_pad.add_theme_constant_override("margin_left", 16)
	left_pad.add_theme_constant_override("margin_right", 16)
	left_pad.add_theme_constant_override("margin_top", 14)
	left_pad.add_theme_constant_override("margin_bottom", 14)
	left_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.add_child(left_pad)

	_colored_grid = GridContainer.new()
	_colored_grid.columns = 5
	_colored_grid.add_theme_constant_override("h_separation", 24)
	_colored_grid.add_theme_constant_override("v_separation", 20)
	left_pad.add_child(_colored_grid)

	body.add_child(VSeparator.new())

	# Right Section (Always visible: Wilds, Supercards, and Preview-only Gold Sheet card)
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.size_flags_stretch_ratio = 1.0
	right_col.add_theme_constant_override("separation", 14)
	body.add_child(right_col)

	var wild_lbl := Label.new()
	wild_lbl.text = tr("Wild & Super Cards")
	wild_lbl.add_theme_font_size_override("font_size", 24)
	wild_lbl.add_theme_color_override("font_color", Color(0.86, 0.91, 0.98))
	right_col.add_child(wild_lbl)

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(right_scroll)

	var right_pad := MarginContainer.new()
	right_pad.add_theme_constant_override("margin_left", 14)
	right_pad.add_theme_constant_override("margin_right", 14)
	right_pad.add_theme_constant_override("margin_top", 14)
	right_pad.add_theme_constant_override("margin_bottom", 14)
	right_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.add_child(right_pad)

	var right_stack := VBoxContainer.new()
	right_stack.add_theme_constant_override("separation", 20)
	right_pad.add_child(right_stack)

	var specials_grid := GridContainer.new()
	specials_grid.columns = 3
	specials_grid.add_theme_constant_override("h_separation", 22)
	specials_grid.add_theme_constant_override("v_separation", 18)
	right_stack.add_child(specials_grid)

	var special_weights: Array[int] = CardCatalog.get_wild_and_super_weights()
	for w in special_weights:
		var card := Card.new(CardCatalog.CLR_WILD, w, "preview_special_%d" % w)
		specials_grid.add_child(_wrap_card_slot(
			CardVisualFactory.create_interactive_card(card, CARD_SIZE, CARD_FONT_SZ, null, 1.09, true),
			CardCatalog.get_weight_name(w)
		))

	var pal_lbl := Label.new()
	pal_lbl.text = tr("Supercard Gradient Palette:")
	pal_lbl.add_theme_font_size_override("font_size", 18)
	pal_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94))
	right_stack.add_child(pal_lbl)

	var pal_grid := GridContainer.new()
	pal_grid.columns = 3
	pal_grid.add_theme_constant_override("h_separation", 8)
	pal_grid.add_theme_constant_override("v_separation", 8)
	right_stack.add_child(pal_grid)

	for pid in CardVisualFactory.SUPERCARD_PALETTE_ORDER:
		var pbtn := Button.new()
		pbtn.text = CardVisualFactory.get_supercard_palette_name(pid)
		pbtn.custom_minimum_size = Vector2(0, 40)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.focus_mode = Control.FOCUS_NONE
		pbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pbtn.add_theme_font_size_override("font_size", 17)
		pbtn.pressed.connect(AppOverlay.set_supercard_palette.bind(pid))
		pal_grid.add_child(pbtn)
		_palette_buttons[pid] = pbtn

	right_stack.add_child(HSeparator.new())

	var metal_hdr := Label.new()
	metal_hdr.text = tr("Blank Metal Sheets (Preview Only)")
	metal_hdr.add_theme_font_size_override("font_size", 21)
	metal_hdr.add_theme_color_override("font_color", Color(0.95, 0.88, 0.62))
	right_stack.add_child(metal_hdr)

	var metal_row := HBoxContainer.new()
	metal_row.add_theme_constant_override("separation", 24)
	right_stack.add_child(metal_row)

	var gold_card := GoldSheetCardPreview.new(CARD_SIZE, 1.09, "gold")
	metal_row.add_child(_wrap_card_slot(gold_card, tr("Polished Gold")))

	var silver_card := GoldSheetCardPreview.new(CARD_SIZE, 1.09, "silver")
	metal_row.add_child(_wrap_card_slot(silver_card, tr("Polished Silver")))

	var metal_note := Label.new()
	metal_note.text = tr("Smooth polished metal sheets without frames or labels, with beveled edges and sweeping studio sheen.\nNot used in gameplay.")
	metal_note.autowrap_mode = TextServer.AUTOWRAP_WORD
	metal_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	metal_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	metal_note.add_theme_font_size_override("font_size", 17)
	metal_note.add_theme_color_override("font_color", Color(0.76, 0.80, 0.88))
	metal_row.add_child(metal_note)

	_refresh_tilt_btn()
	_refresh_color_buttons()
	_refresh_palette_buttons()
	_rebuild_colored_cards()

func _wrap_card_slot(card_ctrl: Control, caption: String) -> VBoxContainer:
	var slot := VBoxContainer.new()
	slot.add_theme_constant_override("separation", 8)
	slot.add_child(card_ctrl)

	var lbl := Label.new()
	lbl.text = caption
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 17)
	lbl.add_theme_color_override("font_color", Color(0.78, 0.84, 0.94))
	slot.add_child(lbl)
	return slot

func _rebuild_colored_cards() -> void:
	if _colored_grid == null:
		return
	UiUtils.clear_children(_colored_grid)
	var weights: Array[int] = CardCatalog.get_colored_weights()
	for w in weights:
		var card := Card.new(_selected_color, w, "preview_%d_%d" % [_selected_color, w])
		var card_ctrl := CardVisualFactory.create_interactive_card(card, CARD_SIZE, CARD_FONT_SZ, null, 1.09, true)
		_colored_grid.add_child(_wrap_card_slot(card_ctrl, CardCatalog.get_weight_name(w)))

func _refresh_color_buttons() -> void:
	for clr_id in _color_buttons.keys():
		var btn: Button = _color_buttons[clr_id]
		var is_sel: bool = (int(clr_id) == _selected_color)
		var base_col: Color = CardCatalog.get_color(int(clr_id))
		var sb := StyleBoxFlat.new()
		sb.bg_color = base_col if is_sel else base_col.darkened(0.45)
		sb.border_color = Color(1.0, 0.95, 0.72, 1.0) if is_sel else base_col.lightened(0.22)
		sb.set_border_width_all(4 if is_sel else 2)
		sb.set_corner_radius_all(8)
		var sb_hov := sb.duplicate() as StyleBoxFlat
		sb_hov.bg_color = base_col.lightened(0.12)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb_hov)
		btn.add_theme_stylebox_override("pressed", sb_hov)
		btn.add_theme_color_override("font_color", Color.WHITE)

func _on_color_selected(clr_id: int) -> void:
	if _selected_color == clr_id:
		return
	_selected_color = clr_id
	_refresh_color_buttons()
	_rebuild_colored_cards()

func _refresh_tilt_btn() -> void:
	if _tilt_btn == null:
		return
	var on: bool = AppOverlay.card_tilt_enabled
	_tilt_btn.text = tr("3D Tilt: ON") if on else tr("3D Tilt: OFF")
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.42, 0.26, 0.96) if on else Color(0.20, 0.22, 0.28, 0.94)
	sb.border_color = Color(0.38, 0.85, 0.56, 0.95) if on else Color(0.45, 0.48, 0.58, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	_tilt_btn.add_theme_stylebox_override("normal", sb)
	_tilt_btn.add_theme_stylebox_override("hover", sb)
	_tilt_btn.add_theme_stylebox_override("pressed", sb)

func _refresh_palette_buttons() -> void:
	var active_id: String = CardVisualFactory.get_supercard_palette()
	for pid in _palette_buttons.keys():
		var btn: Button = _palette_buttons[pid]
		var is_sel: bool = (str(pid) == active_id)
		var cols: Array = CardVisualFactory.SUPERCARD_PALETTES.get(pid, {}).get("colors", [])
		var accent: Color = cols[0] if not cols.is_empty() else Color(0.28, 0.14, 0.48)
		var edge: Color = cols[1].lightened(0.32) if cols.size() > 1 else Color(0.65, 0.78, 1.0)
		var sb := StyleBoxFlat.new()
		sb.bg_color = accent.lightened(0.12) if is_sel else Color(0.13, 0.15, 0.21, 0.90)
		sb.border_color = Color(1.0, 0.95, 0.74, 1.0) if is_sel else edge.darkened(0.15)
		sb.set_border_width_all(3 if is_sel else 2)
		sb.set_corner_radius_all(8)
		var sb_hov := sb.duplicate() as StyleBoxFlat
		sb_hov.bg_color = accent.lightened(0.20)
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb_hov)
		btn.add_theme_stylebox_override("pressed", sb_hov)
		btn.add_theme_color_override("font_color", Color.WHITE if is_sel else Color(0.84, 0.88, 0.96))

func _on_super_palette_changed(_palette_id: String) -> void:
	_refresh_palette_buttons()

func _on_tilt_setting_changed(_enabled: bool) -> void:
	_refresh_tilt_btn()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close_modal()

func open_modal() -> void:
	_refresh_tilt_btn()
	_refresh_color_buttons()
	_refresh_palette_buttons()
	_rebuild_colored_cards()
	visible = true

func close_modal() -> void:
	visible = false
