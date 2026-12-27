class_name SpectatorBar
extends Control

signal enter_spectate_pressed()
signal exit_spectate_pressed()
signal prev_target_pressed()
signal next_target_pressed()

var _enter_btn: Button = null
var _bar_panel: PanelContainer = null
var _watching_lbl: Label = null
var _prev_btn: Button = null
var _next_btn: Button = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	z_index = 18

	_enter_btn = Button.new()
	_enter_btn.text = tr("Spectate Match")
	_enter_btn.offset_left = 780.0
	_enter_btn.offset_top = 835.0
	_enter_btn.offset_right = 1140.0
	_enter_btn.offset_bottom = 905.0
	_enter_btn.focus_mode = Control.FOCUS_NONE
	_enter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_enter_btn.add_theme_font_size_override("font_size", 26)
	var esb := StyleBoxFlat.new()
	esb.bg_color = Color(0.16, 0.12, 0.28, 0.96)
	esb.border_color = Color(0.72, 0.50, 1.0, 0.98)
	esb.set_border_width_all(3)
	esb.set_corner_radius_all(12)
	var esb_hov := esb.duplicate() as StyleBoxFlat
	esb_hov.bg_color = Color(0.24, 0.17, 0.40, 0.98)
	_enter_btn.add_theme_stylebox_override("normal", esb)
	_enter_btn.add_theme_stylebox_override("hover", esb_hov)
	_enter_btn.add_theme_stylebox_override("pressed", esb_hov)
	_enter_btn.add_theme_color_override("font_color", Color(0.95, 0.90, 1.0))
	_enter_btn.visible = false
	_enter_btn.pressed.connect(func() -> void: enter_spectate_pressed.emit())
	add_child(_enter_btn)

	_bar_panel = PanelContainer.new()
	_bar_panel.offset_left = 590.0
	_bar_panel.offset_top = 690.0
	_bar_panel.offset_right = 1330.0
	_bar_panel.offset_bottom = 746.0
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.12, 0.10, 0.20, 0.94)
	bsb.border_color = Color(0.68, 0.48, 0.96, 0.92)
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(10)
	_bar_panel.add_theme_stylebox_override("panel", bsb)
	_bar_panel.visible = false
	add_child(_bar_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_bar_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	margin.add_child(row)

	_prev_btn = Button.new()
	_prev_btn.text = "<"
	_prev_btn.custom_minimum_size = Vector2(46, 36)
	_prev_btn.focus_mode = Control.FOCUS_NONE
	_prev_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_prev_btn.add_theme_font_size_override("font_size", 20)
	_prev_btn.pressed.connect(func() -> void: prev_target_pressed.emit())
	row.add_child(_prev_btn)

	_watching_lbl = Label.new()
	_watching_lbl.text = "Watching: -"
	_watching_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_watching_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_watching_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_watching_lbl.clip_text = true
	_watching_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_watching_lbl.add_theme_font_size_override("font_size", 20)
	_watching_lbl.add_theme_color_override("font_color", Color(0.92, 0.84, 1.0))
	row.add_child(_watching_lbl)

	_next_btn = Button.new()
	_next_btn.text = ">"
	_next_btn.custom_minimum_size = Vector2(46, 36)
	_next_btn.focus_mode = Control.FOCUS_NONE
	_next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_next_btn.add_theme_font_size_override("font_size", 20)
	_next_btn.pressed.connect(func() -> void: next_target_pressed.emit())
	row.add_child(_next_btn)

	var hide_btn := Button.new()
	hide_btn.text = tr("Hide")
	hide_btn.custom_minimum_size = Vector2(82, 36)
	hide_btn.focus_mode = Control.FOCUS_NONE
	hide_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	hide_btn.add_theme_font_size_override("font_size", 18)
	hide_btn.pressed.connect(func() -> void: exit_spectate_pressed.emit())
	row.add_child(hide_btn)

func sync_state(
	can_spectate: bool,
	is_spectating: bool,
	target_name: String,
	card_count: int,
	active_count: int
) -> void:
	if not can_spectate:
		_enter_btn.visible = false
		_bar_panel.visible = false
		return
	if not is_spectating:
		_enter_btn.visible = true
		_bar_panel.visible = false
		return
	_enter_btn.visible = false
	_bar_panel.visible = true
	var can_cycle: bool = (active_count > 1)
	_prev_btn.disabled = not can_cycle
	_next_btn.disabled = not can_cycle
	if target_name == "":
		_watching_lbl.text = tr("Spectating — Waiting for active players...")
	else:
		_watching_lbl.text = tr("Watching: %s (%d cards)  •  Click panel to switch") % [target_name, card_count]
