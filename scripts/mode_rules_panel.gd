class_name ModeRulesPanel
extends VBoxContainer

signal rules_changed()

var _settings: RoomSettings = RoomSettings.new()
var _editable: bool = true
var _read_only_hint: String = ""

var _mode_buttons: Dictionary = {}
var _team_buttons: Dictionary = {}
var _goal_buttons: Dictionary = {}
var _win_buttons: Dictionary = {}
var _target_buttons: Dictionary = {}
var _end_style_box: VBoxContainer
var _target_box: VBoxContainer
var _goal_desc_lbl: Label
var _win_desc_lbl: Label
var _mode_summary_lbl: Label
var _base_rules_box: VBoxContainer
var _optional_rules_box: VBoxContainer
var _rule_checks: Dictionary = {}
var _mode_hdr_lbl: Label
var _team_hdr_lbl: Label
var _goal_hdr_lbl: Label
var _win_hdr_lbl: Label
var _tgt_hdr_lbl: Label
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

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_refresh_static_headers()
		_rebuild_dynamic_sections()

func _refresh_static_headers() -> void:
	if _mode_hdr_lbl != null:
		_mode_hdr_lbl.text = tr("Game Mode:")
	if _team_hdr_lbl != null:
		_team_hdr_lbl.text = tr("Team Mode:")
	if _goal_hdr_lbl != null:
		_goal_hdr_lbl.text = tr("Win Goal:")
	if _win_hdr_lbl != null:
		_win_hdr_lbl.text = tr("Match Format:")
	if _tgt_hdr_lbl != null:
		_tgt_hdr_lbl.text = tr("Target Score:")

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
	_mode_hdr_lbl = Label.new()
	_mode_hdr_lbl.text = tr("Game Mode:")
	_mode_hdr_lbl.add_theme_font_size_override("font_size", 24)
	_mode_hdr_lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	add_child(_mode_hdr_lbl)

	var mode_row := GridContainer.new()
	mode_row.columns = 2
	mode_row.add_theme_constant_override("h_separation", 10)
	mode_row.add_theme_constant_override("v_separation", 10)
	add_child(mode_row)

	for mode_id in RoomSettings.MODE_ORDER:
		var m_def: Dictionary = RoomSettings.MODE_DEFS[mode_id]
		var btn := Button.new()
		btn.text = tr(str(m_def.get("name", mode_id)))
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

	# Team Mode selector (Free-for-All vs 2v2 Teams)
	_team_hdr_lbl = Label.new()
	_team_hdr_lbl.text = tr("Team Mode:")
	_team_hdr_lbl.add_theme_font_size_override("font_size", 23)
	_team_hdr_lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	add_child(_team_hdr_lbl)

	var team_row := HBoxContainer.new()
	team_row.add_theme_constant_override("separation", 8)
	add_child(team_row)

	for team_id in RoomSettings.TEAM_MODE_ORDER:
		var t_def: Dictionary = RoomSettings.TEAM_MODE_DEFS[team_id]
		var tbtn := Button.new()
		tbtn.text = tr(str(t_def.get("name", team_id)))
		tbtn.custom_minimum_size = Vector2(0, 46)
		tbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tbtn.focus_mode = Control.FOCUS_NONE
		tbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tbtn.add_theme_font_size_override("font_size", 20)
		tbtn.pressed.connect(_on_team_mode_pressed.bind(team_id))
		team_row.add_child(tbtn)
		_team_buttons[team_id] = tbtn

	# Step 1: Win Goal (Empty Hand vs Score Rush)
	_goal_hdr_lbl = Label.new()
	_goal_hdr_lbl.text = tr("Win Goal:")
	_goal_hdr_lbl.add_theme_font_size_override("font_size", 23)
	_goal_hdr_lbl.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	add_child(_goal_hdr_lbl)

	var goal_row := HBoxContainer.new()
	goal_row.add_theme_constant_override("separation", 8)
	add_child(goal_row)

	for goal_id in RoomSettings.GOAL_ORDER:
		var g_def: Dictionary = RoomSettings.GOAL_DEFS[goal_id]
		var gbtn := Button.new()
		gbtn.text = tr(str(g_def.get("short", goal_id)))
		gbtn.custom_minimum_size = Vector2(0, 48)
		gbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gbtn.focus_mode = Control.FOCUS_NONE
		gbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		gbtn.add_theme_font_size_override("font_size", 20)
		gbtn.pressed.connect(_on_win_goal_pressed.bind(goal_id))
		goal_row.add_child(gbtn)
		_goal_buttons[goal_id] = gbtn

	_goal_desc_lbl = Label.new()
	_goal_desc_lbl.add_theme_font_size_override("font_size", 17)
	_goal_desc_lbl.add_theme_color_override("font_color", Color(0.72, 0.84, 0.94))
	_goal_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	add_child(_goal_desc_lbl)

	# Step 2A: Match Format (visible only when Win Goal == Empty Hand)
	_end_style_box = VBoxContainer.new()
	_end_style_box.add_theme_constant_override("separation", 6)
	add_child(_end_style_box)

	_win_hdr_lbl = Label.new()
	_win_hdr_lbl.text = tr("Match Format:")
	_win_hdr_lbl.add_theme_font_size_override("font_size", 21)
	_win_hdr_lbl.add_theme_color_override("font_color", Color(0.75, 0.90, 1.0))
	_end_style_box.add_child(_win_hdr_lbl)

	var win_row := HBoxContainer.new()
	win_row.add_theme_constant_override("separation", 8)
	_end_style_box.add_child(win_row)

	for win_id in RoomSettings.END_STYLE_ORDER:
		var w_def: Dictionary = RoomSettings.WIN_CONDITION_DEFS[win_id]
		var wbtn := Button.new()
		wbtn.text = tr(str(w_def.get("short", win_id)))
		wbtn.custom_minimum_size = Vector2(0, 44)
		wbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wbtn.focus_mode = Control.FOCUS_NONE
		wbtn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		wbtn.add_theme_font_size_override("font_size", 19)
		wbtn.pressed.connect(_on_win_condition_pressed.bind(win_id))
		win_row.add_child(wbtn)
		_win_buttons[win_id] = wbtn

	_win_desc_lbl = Label.new()
	_win_desc_lbl.add_theme_font_size_override("font_size", 17)
	_win_desc_lbl.add_theme_color_override("font_color", Color(0.70, 0.80, 0.92))
	_win_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_end_style_box.add_child(_win_desc_lbl)

	# Score Rush Target Score selector (visible only in Score Rush)
	_target_box = VBoxContainer.new()
	_target_box.add_theme_constant_override("separation", 6)
	_target_box.visible = false
	add_child(_target_box)

	_tgt_hdr_lbl = Label.new()
	_tgt_hdr_lbl.text = tr("Target Score:")
	_tgt_hdr_lbl.add_theme_font_size_override("font_size", 21)
	_tgt_hdr_lbl.add_theme_color_override("font_color", Color(0.65, 0.92, 1.0))
	_target_box.add_child(_tgt_hdr_lbl)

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

	_base_rules_box = VBoxContainer.new()
	_base_rules_box.visible = false
	add_child(_base_rules_box)

	_optional_rules_box = VBoxContainer.new()
	_optional_rules_box.add_theme_constant_override("separation", 10)
	add_child(_optional_rules_box)

func sync_from_settings(settings: RoomSettings, editable: bool, read_only_hint: String = "") -> void:
	_settings = settings if settings != null else RoomSettings.new()
	_settings.enforce_mode_constraints()
	_editable = editable
	_read_only_hint = read_only_hint
	if is_node_ready():
		_rebuild_dynamic_sections()

func _clear_container(node: Node) -> void:
	UiUtils.clear_children(node)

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

	var is_2v2: bool = _settings.is_team_2v2()

	for mode_id in RoomSettings.MODE_ORDER:
		var btn: Button = _mode_buttons.get(mode_id)
		if btn == null:
			continue
		var m_name: String = tr(str(RoomSettings.MODE_DEFS[mode_id].get("name", mode_id)))
		var is_sel: bool = (mode_id == cur_mode)
		var mode_blocked: bool = (is_2v2 and mode_id == RoomSettings.MODE_SUPER_CRAFT)
		btn.text = ("* " + m_name) if is_sel else m_name
		_style_selector_button(btn, is_sel, _sb_mode_active, _sb_mode_inactive, Color(1.0, 0.92, 0.35))
		if mode_blocked:
			btn.disabled = true
			btn.mouse_default_cursor_shape = Control.CURSOR_ARROW
			btn.modulate = Color(0.55, 0.58, 0.65, 0.55)
		else:
			btn.modulate = Color.WHITE

	var summary_txt: String = tr(str(mode_def.get("summary", "")))
	if not _editable and _read_only_hint != "":
		summary_txt = "%s  [%s]" % [summary_txt, tr(_read_only_hint)]
	_mode_summary_lbl.text = summary_txt

	# Team Mode buttons (FFA vs 2v2 Teams)
	var cur_team: String = _settings.team_mode
	for team_id in RoomSettings.TEAM_MODE_ORDER:
		var tbtn: Button = _team_buttons.get(team_id)
		if tbtn == null:
			continue
		var t_name: String = tr(str(RoomSettings.TEAM_MODE_DEFS[team_id].get("name", team_id)))
		var is_tsel_mode: bool = (team_id == cur_team)
		tbtn.text = ("* " + t_name) if is_tsel_mode else t_name
		_style_selector_button(tbtn, is_tsel_mode, _sb_win_active, _sb_win_inactive, Color(0.45, 0.98, 0.72))

	# Step 1: Win Goal buttons (Empty Hand vs Score Rush)
	var cur_goal: String = _settings.get_win_goal()
	for goal_id in RoomSettings.GOAL_ORDER:
		var gbtn: Button = _goal_buttons.get(goal_id)
		if gbtn == null:
			continue
		var g_name: String = tr(str(RoomSettings.GOAL_DEFS[goal_id].get("short", goal_id)))
		var is_gsel: bool = (goal_id == cur_goal)
		var goal_blocked: bool = (is_2v2 and goal_id == RoomSettings.GOAL_SCORE)
		gbtn.text = ("* " + g_name) if is_gsel else g_name
		_style_selector_button(gbtn, is_gsel, _sb_win_active, _sb_win_inactive, Color(0.55, 0.94, 1.0))
		if goal_blocked:
			gbtn.disabled = true
			gbtn.mouse_default_cursor_shape = Control.CURSOR_ARROW
			gbtn.modulate = Color(0.55, 0.58, 0.65, 0.55)
		else:
			gbtn.modulate = Color.WHITE

	var goal_def: Dictionary = RoomSettings.GOAL_DEFS.get(cur_goal, {})
	_goal_desc_lbl.text = tr(str(goal_def.get("desc", "")))

	# Step 2: Match Format buttons (applies to BOTH Empty Hand and Score Rush!)
	var is_score_rush: bool = (cur_goal == RoomSettings.GOAL_SCORE)
	_end_style_box.visible = true
	var cur_fmt: String = _settings.get_match_format()
	for win_id in RoomSettings.END_STYLE_ORDER:
		var wbtn: Button = _win_buttons.get(win_id)
		if wbtn == null:
			continue
		var w_name: String = tr(str(RoomSettings.WIN_CONDITION_DEFS[win_id].get("short", win_id)))
		var is_wsel: bool = (win_id == cur_fmt)
		wbtn.text = ("* " + w_name) if is_wsel else w_name
		_style_selector_button(wbtn, is_wsel, _sb_win_active, _sb_win_inactive, Color(0.55, 0.94, 1.0))

	if is_score_rush:
		_win_desc_lbl.text = tr("Match ends when the first player hits the target score.") if cur_fmt == RoomSettings.WIN_FIRST_OUT else tr("Players finish as they hit the target score until 1 remains.")
	else:
		var win_def: Dictionary = RoomSettings.WIN_CONDITION_DEFS.get(cur_fmt, {})
		_win_desc_lbl.text = tr(str(win_def.get("desc", "")))

	# Step 3: Score Rush target score row (only when Score Rush)
	_target_box.visible = is_score_rush
	for tgt_val in _target_buttons.keys():
		var tbtn: Button = _target_buttons.get(tgt_val)
		if tbtn == null:
			continue
		var is_tsel: bool = (int(tgt_val) == _settings.score_rush_target)
		tbtn.text = (tr("%d pts") % int(tgt_val)) if is_tsel else str(tgt_val)
		_style_selector_button(tbtn, is_tsel, _sb_win_active, _sb_win_inactive, Color(0.55, 0.94, 1.0))

	# Grouped Rules by Category ("Global Match Rules" and "Card Rules")
	_clear_container(_base_rules_box)
	_clear_container(_optional_rules_box)
	_rule_checks.clear()

	var locked_rules: Array = _settings.get_locked_rules()
	var opt_rules: Array = _settings.get_optional_rules()

	for cat_id in RoomSettings.RULE_CATEGORY_ORDER:
		var cat_def: Dictionary = RoomSettings.RULE_CATEGORY_DEFS.get(cat_id, {})
		var accent: Color = cat_def.get("accent", Color(0.55, 0.78, 1.0))

		var cat_locked: Array = []
		for rk_var in locked_rules:
			var rk := str(rk_var)
			var rdef: Dictionary = RoomSettings.RULE_DEFS.get(rk, {})
			if str(rdef.get("category", RoomSettings.RULE_CATEGORY_GLOBAL)) == cat_id:
				cat_locked.append(rk)

		var cat_opt: Array = []
		for rk_var in opt_rules:
			var rk := str(rk_var)
			var rdef: Dictionary = RoomSettings.RULE_DEFS.get(rk, {})
			if str(rdef.get("category", RoomSettings.RULE_CATEGORY_GLOBAL)) == cat_id:
				cat_opt.append(rk)

		if cat_locked.is_empty() and cat_opt.is_empty():
			continue

		var cell_panel := PanelContainer.new()
		var cell_sb := StyleBoxFlat.new()
		cell_sb.bg_color = Color(0.10, 0.13, 0.18, 0.86)
		cell_sb.border_color = Color(accent.r, accent.g, accent.b, 0.45)
		cell_sb.set_border_width_all(2)
		cell_sb.set_corner_radius_all(10)
		cell_panel.add_theme_stylebox_override("panel", cell_sb)

		var cell_margin := MarginContainer.new()
		cell_margin.add_theme_constant_override("margin_left", 14)
		cell_margin.add_theme_constant_override("margin_top", 10)
		cell_margin.add_theme_constant_override("margin_right", 14)
		cell_margin.add_theme_constant_override("margin_bottom", 10)
		cell_panel.add_child(cell_margin)

		var cell_vbox := VBoxContainer.new()
		cell_vbox.add_theme_constant_override("separation", 6)
		cell_margin.add_child(cell_vbox)

		var cell_title := Label.new()
		cell_title.text = tr(str(cat_def.get("title", cat_id)))
		cell_title.add_theme_font_size_override("font_size", 21)
		cell_title.add_theme_color_override("font_color", accent)
		cell_vbox.add_child(cell_title)

		for rk in cat_locked:
			var rdef: Dictionary = RoomSettings.RULE_DEFS.get(rk, {})
			var lbl := Label.new()
			lbl.text = tr("[LOCKED ON] %s — %s") % [tr(str(rdef.get("title", rk))), tr(str(rdef.get("desc", "")))]
			lbl.add_theme_font_size_override("font_size", 17)
			lbl.add_theme_color_override("font_color", Color(0.68, 0.94, 0.76))
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
			cell_vbox.add_child(lbl)

		for rk in cat_opt:
			var rdef: Dictionary = RoomSettings.RULE_DEFS.get(rk, {})
			var item_box := VBoxContainer.new()
			item_box.add_theme_constant_override("separation", 1)

			var needs_market: bool = (rk == "enable_opening_swap" and not _settings.enable_open_market)
			var cb := CheckBox.new()
			cb.text = tr(str(rdef.get("title", rk)))
			cb.button_pressed = _settings.get_rule_value(rk)
			cb.disabled = (not _editable) or needs_market
			cb.focus_mode = Control.FOCUS_NONE
			cb.add_theme_font_size_override("font_size", 20)
			if needs_market:
				cb.modulate = Color(0.65, 0.68, 0.74, 0.75)
			cb.toggled.connect(_on_optional_rule_toggled.bind(rk))
			item_box.add_child(cb)
			_rule_checks[rk] = cb

			var desc_txt: String = tr(str(rdef.get("desc", "")))
			if needs_market:
				desc_txt += " " + tr("(requires Open Market)")
			if desc_txt != "":
				var desc_lbl := Label.new()
				desc_lbl.text = "    " + desc_txt
				desc_lbl.add_theme_font_size_override("font_size", 16)
				desc_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84))
				desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
				item_box.add_child(desc_lbl)

			cell_vbox.add_child(item_box)

		_optional_rules_box.add_child(cell_panel)

	_syncing_ui = false

func _on_mode_button_pressed(mode_id: String) -> void:
	if _syncing_ui or not _editable:
		return
	if _settings.is_team_2v2() and mode_id == RoomSettings.MODE_SUPER_CRAFT:
		return
	if _settings.game_mode == mode_id:
		return
	_settings.set_mode(mode_id)
	_rebuild_dynamic_sections()
	rules_changed.emit()

func _on_team_mode_pressed(team_id: String) -> void:
	if _syncing_ui or not _editable:
		return
	if _settings.team_mode == team_id:
		return
	_settings.set_team_mode(team_id)
	_settings.enforce_mode_constraints()
	_rebuild_dynamic_sections()
	rules_changed.emit()

func _on_win_goal_pressed(goal_id: String) -> void:
	if _syncing_ui or not _editable:
		return
	if _settings.is_team_2v2() and goal_id == RoomSettings.GOAL_SCORE:
		return
	if _settings.get_win_goal() == goal_id:
		return
	_settings.set_win_goal(goal_id)
	_rebuild_dynamic_sections()
	rules_changed.emit()

func _on_win_condition_pressed(win_id: String) -> void:
	if _syncing_ui or not _editable:
		return
	if _settings.get_match_format() == win_id:
		return
	_settings.set_match_format(win_id)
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
	if rule_key == "enable_open_market":
		_rebuild_dynamic_sections()
	rules_changed.emit()
