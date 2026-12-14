class_name ModeRulesPanel
extends VBoxContainer

signal rules_changed()

var _settings: RoomSettings = RoomSettings.new()
var _editable: bool = true
var _read_only_hint: String = ""

var _mode_buttons: Dictionary = {}
var _win_buttons: Dictionary = {}
var _target_buttons: Dictionary = {}
var _target_box: VBoxContainer
var _win_desc_lbl: Label
var _mode_summary_lbl: Label
var _base_rules_box: VBoxContainer
var _optional_rules_box: VBoxContainer
var _rule_checks: Dictionary = {}
var _syncing_ui: bool = false

var _sb_mode_active: StyleBoxFlat
var _sb_mode_inactive: StyleBoxFlat
var _sb_win_active: StyleBoxFlat
var _sb_win_inactive: StyleBoxFlat

func _ready() -> void:
	add_theme_constant_override("separation", 12)
	_init_styles()
	_build_skeleton()
	_rebuild_dynamic_sections()

func _init_styles() -> void:
	_sb_mode_active = StyleBoxFlat.new()
	_sb_mode_active.bg_color = Color(0.26, 0.22, 0.08, 0.96)
	_sb_mode_active.border_color = Color(1.0, 0.85, 0.20, 1.0)
	_sb_mode_active.set_border_width_all(3)
	_sb_mode_active.set_corner_radius_all(10)

	_sb_mode_inactive = StyleBoxFlat.new()
	_sb_mode_inactive.bg_color = Color(0.14, 0.16, 0.22, 0.86)
	_sb_mode_inactive.border_color = Color(0.32, 0.36, 0.45, 0.80)
	_sb_mode_inactive.set_border_width_all(2)
	_sb_mode_inactive.set_corner_radius_all(10)

	_sb_win_active = StyleBoxFlat.new()
	_sb_win_active.bg_color = Color(0.10, 0.26, 0.34, 0.96)
	_sb_win_active.border_color = Color(0.36, 0.86, 1.0, 1.0)
	_sb_win_active.set_border_width_all(3)
	_sb_win_active.set_corner_radius_all(9)

	_sb_win_inactive = StyleBoxFlat.new()
	_sb_win_inactive.bg_color = Color(0.13, 0.15, 0.20, 0.84)
	_sb_win_inactive.border_color = Color(0.30, 0.34, 0.43, 0.78)
	_sb_win_inactive.set_border_width_all(2)
	_sb_win_inactive.set_corner_radius_all(9)

func _build_skeleton() -> void:
	var mode_hdr := Label.new()
	mode_hdr.text = "Game Mode:"
	mode_hdr.add_theme_font_size_override("font_size", 24)
	mode_hdr.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	add_child(mode_hdr)

	var mode_row := GridContainer.new()
	mode_row.columns = 2
	mode_row.add_theme_constant_override("h_separation", 10)
	mode_row.add_theme_constant_override("v_separation", 10)
	add_child(mode_row)

	for mode_id in RoomSettings.MODE_ORDER:
		var m_def: Dictionary = RoomSettings.MODE_DEFS[mode_id]
		var btn := Button.new()
		btn.text = str(m_def.get("name", mode_id))
		btn.custom_minimum_size = Vector2(0, 50)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.add_theme_font_size_override("font_size", 21)
		btn.pressed.connect(_on_mode_button_pressed.bind(mode_id))
		mode_row.add_child(btn)
		_mode_buttons[mode_id] = btn

	_mode_summary_lbl = Label.new()
	_mode_summary_lbl.add_theme_font_size_override("font_size", 20)
	_mode_summary_lbl.add_theme_color_override("font_color", Color(0.76, 0.82, 0.92))
	_mode_summary_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(_mode_summary_lbl)

	# Win Condition / Mode Type selector (applies to all 3 modes)
	var win_hdr := Label.new()
	win_hdr.text = "Win Condition:"
	win_hdr.add_theme_font_size_override("font_size", 23)
	win_hdr.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	add_child(win_hdr)

	var win_row := HBoxContainer.new()
	win_row.add_theme_constant_override("separation", 8)
	add_child(win_row)

	for win_id in RoomSettings.WIN_CONDITION_ORDER:
		var w_def: Dictionary = RoomSettings.WIN_CONDITION_DEFS[win_id]
		var wbtn := Button.new()
		wbtn.text = str(w_def.get("short", win_id))
		wbtn.custom_minimum_size = Vector2(0, 46)
		wbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wbtn.focus_mode = Control.FOCUS_NONE
		wbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		wbtn.add_theme_font_size_override("font_size", 19)
		wbtn.pressed.connect(_on_win_condition_pressed.bind(win_id))
		win_row.add_child(wbtn)
		_win_buttons[win_id] = wbtn

	_win_desc_lbl = Label.new()
	_win_desc_lbl.add_theme_font_size_override("font_size", 18)
	_win_desc_lbl.add_theme_color_override("font_color", Color(0.72, 0.84, 0.94))
	_win_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(_win_desc_lbl)

	# Score Rush Target Score selector (visible only in Score Rush)
	_target_box = VBoxContainer.new()
	_target_box.add_theme_constant_override("separation", 6)
	_target_box.visible = false
	add_child(_target_box)

	var tgt_hdr := Label.new()
	tgt_hdr.text = "Target Score:"
	tgt_hdr.add_theme_font_size_override("font_size", 21)
	tgt_hdr.add_theme_color_override("font_color", Color(0.65, 0.92, 1.0))
	_target_box.add_child(tgt_hdr)

	var tgt_row := HBoxContainer.new()
	tgt_row.add_theme_constant_override("separation", 8)
	_target_box.add_child(tgt_row)

	for tgt_val in ScoreRushBalance.get_target_options():
		var tbtn := Button.new()
		tbtn.text = str(tgt_val)
		tbtn.custom_minimum_size = Vector2(0, 42)
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tbtn.focus_mode = Control.FOCUS_NONE
		tbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tbtn.add_theme_font_size_override("font_size", 20)
		tbtn.pressed.connect(_on_target_score_pressed.bind(tgt_val))
		tgt_row.add_child(tbtn)
		_target_buttons[tgt_val] = tbtn

	var base_panel := PanelContainer.new()
	var base_sb := StyleBoxFlat.new()
	base_sb.bg_color = Color(0.11, 0.14, 0.19, 0.82)
	base_sb.border_color = Color(0.24, 0.34, 0.30, 0.85)
	base_sb.set_border_width_all(2)
	base_sb.set_corner_radius_all(10)
	base_panel.add_theme_stylebox_override("panel", base_sb)
	add_child(base_panel)

	var base_margin := MarginContainer.new()
	base_margin.add_theme_constant_override("margin_left", 14)
	base_margin.add_theme_constant_override("margin_top", 10)
	base_margin.add_theme_constant_override("margin_right", 14)
	base_margin.add_theme_constant_override("margin_bottom", 10)
	base_panel.add_child(base_margin)

	_base_rules_box = VBoxContainer.new()
	_base_rules_box.add_theme_constant_override("separation", 6)
	base_margin.add_child(_base_rules_box)

	var opt_hdr := Label.new()
	opt_hdr.text = "Optional Rules (off by default):"
	opt_hdr.add_theme_font_size_override("font_size", 24)
	opt_hdr.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	add_child(opt_hdr)

	_optional_rules_box = VBoxContainer.new()
	_optional_rules_box.add_theme_constant_override("separation", 8)
	add_child(_optional_rules_box)

func sync_from_settings(settings: RoomSettings, editable: bool, read_only_hint: String = "") -> void:
	_settings = settings if settings != null else RoomSettings.new()
	_settings.enforce_mode_constraints()
	_editable = editable
	_read_only_hint = read_only_hint
	if is_node_ready():
		_rebuild_dynamic_sections()

func _clear_container(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func _style_selector_button(btn: Button, is_sel: bool, sb_active: StyleBoxFlat, sb_inactive: StyleBoxFlat, active_col: Color) -> void:
	btn.disabled = not _editable
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if _editable else Control.CURSOR_ARROW
	var sb: StyleBoxFlat = sb_active if is_sel else sb_inactive
	var fcol: Color = active_col if is_sel else Color(0.75, 0.79, 0.86)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("disabled", sb)
	btn.add_theme_color_override("font_color", fcol)
	btn.add_theme_color_override("font_hover_color", fcol)
	btn.add_theme_color_override("font_pressed_color", fcol)
	btn.add_theme_color_override("font_disabled_color", fcol)

func _rebuild_dynamic_sections() -> void:
	_syncing_ui = true
	var cur_mode: String = _settings.game_mode
	var mode_def: Dictionary = _settings.get_mode_def()

	for mode_id in RoomSettings.MODE_ORDER:
		var btn: Button = _mode_buttons.get(mode_id)
		if btn == null:
			continue
		var m_name: String = str(RoomSettings.MODE_DEFS[mode_id].get("name", mode_id))
		var is_sel: bool = (mode_id == cur_mode)
		btn.text = ("* " + m_name) if is_sel else m_name
		_style_selector_button(btn, is_sel, _sb_mode_active, _sb_mode_inactive, Color(1.0, 0.92, 0.35))

	var summary_txt: String = str(mode_def.get("summary", ""))
	if not _editable and _read_only_hint != "":
		summary_txt = "%s  [%s]" % [summary_txt, _read_only_hint]
	_mode_summary_lbl.text = summary_txt

	# Win condition buttons
	var cur_win: String = _settings.win_condition
	for win_id in RoomSettings.WIN_CONDITION_ORDER:
		var wbtn: Button = _win_buttons.get(win_id)
		if wbtn == null:
			continue
		var w_name: String = str(RoomSettings.WIN_CONDITION_DEFS[win_id].get("short", win_id))
		var is_wsel: bool = (win_id == cur_win)
		wbtn.text = ("* " + w_name) if is_wsel else w_name
		_style_selector_button(wbtn, is_wsel, _sb_win_active, _sb_win_inactive, Color(0.55, 0.94, 1.0))

	var win_def: Dictionary = RoomSettings.WIN_CONDITION_DEFS.get(cur_win, {})
	_win_desc_lbl.text = str(win_def.get("desc", ""))

	# Score Rush target score row
	var is_score_rush: bool = (cur_win == RoomSettings.WIN_SCORE_RUSH)
	_target_box.visible = is_score_rush
	for tgt_val in _target_buttons.keys():
		var tbtn: Button = _target_buttons.get(tgt_val)
		if tbtn == null:
			continue
		var is_tsel: bool = (int(tgt_val) == _settings.score_rush_target)
		tbtn.text = "%d pts" % int(tgt_val) if is_tsel else str(tgt_val)
		_style_selector_button(tbtn, is_tsel, _sb_win_active, _sb_win_inactive, Color(0.55, 0.94, 1.0))

	# Base (locked-on) rules
	_clear_container(_base_rules_box)
	var base_title := Label.new()
	base_title.text = "Base Rules (Always ON):"
	base_title.add_theme_font_size_override("font_size", 21)
	base_title.add_theme_color_override("font_color", Color(0.55, 0.92, 0.65))
	_base_rules_box.add_child(base_title)

	var locked_rules: Array = _settings.get_locked_rules()
	if locked_rules.is_empty():
		var none_lbl := Label.new()
		none_lbl.text = "Standard UNO rules (no locked modifiers)"
		none_lbl.add_theme_font_size_override("font_size", 20)
		none_lbl.add_theme_color_override("font_color", Color(0.72, 0.76, 0.84))
		_base_rules_box.add_child(none_lbl)
	else:
		for rk_var in locked_rules:
			var rk := str(rk_var)
			var rdef: Dictionary = RoomSettings.RULE_DEFS.get(rk, {})
			var lbl := Label.new()
			lbl.text = "[ON] %s — %s" % [str(rdef.get("title", rk)), str(rdef.get("desc", ""))]
			lbl.add_theme_font_size_override("font_size", 19)
			lbl.add_theme_color_override("font_color", Color(0.84, 0.96, 0.88))
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
			_base_rules_box.add_child(lbl)

	# Optional rules (CheckBoxes)
	_clear_container(_optional_rules_box)
	_rule_checks.clear()
	var opt_rules: Array = _settings.get_optional_rules()
	for rk_var in opt_rules:
		var rk := str(rk_var)
		var rdef: Dictionary = RoomSettings.RULE_DEFS.get(rk, {})
		var item_box := VBoxContainer.new()
		item_box.add_theme_constant_override("separation", 2)

		var cb := CheckBox.new()
		cb.text = str(rdef.get("title", rk))
		cb.button_pressed = _settings.get_rule_value(rk)
		cb.disabled = not _editable
		cb.focus_mode = Control.FOCUS_NONE
		cb.add_theme_font_size_override("font_size", 24)
		cb.toggled.connect(_on_optional_rule_toggled.bind(rk))
		item_box.add_child(cb)
		_rule_checks[rk] = cb

		var desc_txt: String = str(rdef.get("desc", ""))
		if desc_txt != "":
			var desc_lbl := Label.new()
			desc_lbl.text = "    " + desc_txt
			desc_lbl.add_theme_font_size_override("font_size", 18)
			desc_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84))
			desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
			item_box.add_child(desc_lbl)

		_optional_rules_box.add_child(item_box)

	_syncing_ui = false

func _on_mode_button_pressed(mode_id: String) -> void:
	if _syncing_ui or not _editable:
		return
	if _settings.game_mode == mode_id:
		return
	_settings.set_mode(mode_id)
	_rebuild_dynamic_sections()
	rules_changed.emit()

func _on_win_condition_pressed(win_id: String) -> void:
	if _syncing_ui or not _editable:
		return
	if _settings.win_condition == win_id:
		return
	_settings.set_win_condition(win_id)
	_rebuild_dynamic_sections()
	rules_changed.emit()

func _on_target_score_pressed(target_val: int) -> void:
	if _syncing_ui or not _editable:
		return
	if _settings.score_rush_target == target_val:
		return
	_settings.set_score_rush_target(target_val)
	_rebuild_dynamic_sections()
	rules_changed.emit()

func _on_optional_rule_toggled(pressed: bool, rule_key: String) -> void:
	if _syncing_ui or not _editable:
		return
	_settings.set_rule_value(rule_key, pressed)
	_settings.enforce_mode_constraints()
	rules_changed.emit()
