class_name OpeningSwapBanner
extends PanelContainer

signal pass_draft_pressed()

var _title_lbl: Label = null
var _hint_lbl: Label = null
var _actions_row: HBoxContainer = null
var _pass_btn: Button = null

func _ready() -> void:
	visible = false
	z_index = 18
	offset_left = 560.0
	offset_top = 152.0
	offset_right = 1360.0
	offset_bottom = 264.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.14, 0.22, 0.94)
	sb.border_color = Color(0.38, 0.86, 1.0, 0.96)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 12
	add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 22)
	_title_lbl.add_theme_color_override("font_color", Color(0.62, 0.93, 1.0))
	vbox.add_child(_title_lbl)

	_hint_lbl = Label.new()
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.add_theme_font_size_override("font_size", 16)
	_hint_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
	vbox.add_child(_hint_lbl)

	_actions_row = HBoxContainer.new()
	_actions_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_actions_row.add_theme_constant_override("separation", 14)
	vbox.add_child(_actions_row)

	_pass_btn = Button.new()
	_pass_btn.text = tr("Keep Hand")
	_pass_btn.custom_minimum_size = Vector2(180, 38)
	_pass_btn.focus_mode = Control.FOCUS_NONE
	_pass_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_pass_btn.add_theme_font_size_override("font_size", 18)
	_pass_btn.pressed.connect(func() -> void: pass_draft_pressed.emit())
	_actions_row.add_child(_pass_btn)

func sync_state(
	active: bool,
	is_my_turn: bool,
	active_name: String,
	has_hand_sel: bool,
	has_market_sel: bool,
	remaining_count: int
) -> void:
	visible = active
	if not active:
		return
	if is_my_turn:
		_title_lbl.text = tr("Opening Market Swap — YOUR TURN (%d left)") % remaining_count
		if has_hand_sel and not has_market_sel:
			_hint_lbl.text = tr("Now pick 1 market card to swap immediately (no refill), or Keep Hand.")
		elif has_market_sel and not has_hand_sel:
			_hint_lbl.text = tr("Now pick 1 unlocked hand card to swap immediately (no refill), or Keep Hand.")
		else:
			_hint_lbl.text = tr("Pick 1 hand card + 1 market card to swap instantly (no refill), or Keep Hand.")
		_actions_row.visible = true
	else:
		_title_lbl.text = tr("Opening Market Swap — %s's turn (%d left)") % [active_name, remaining_count]
		_hint_lbl.text = tr("Players may swap 1 card with the market in reverse order before the match starts.")
		_actions_row.visible = false
