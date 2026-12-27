class_name TableHudBadges
extends RefCounted

static func create_purple_counter_panel() -> Dictionary:
	var panel := PanelContainer.new()
	panel.visible = false
	panel.offset_left = 26.0
	panel.offset_top = 144.0
	panel.offset_right = 226.0
	panel.offset_bottom = 192.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.09, 0.28, 0.92)
	sb.border_color = Color(0.66, 0.42, 0.96, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(9)
	panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	var mini_card := Panel.new()
	mini_card.custom_minimum_size = Vector2(16, 22)
	mini_card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mini_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.42, 0.16, 0.72, 1.0)
	csb.border_color = Color(0.90, 0.74, 1.0, 0.95)
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(4)
	mini_card.add_theme_stylebox_override("panel", csb)
	hbox.add_child(mini_card)

	var lbl := Label.new()
	lbl.text = "Purple: 8"
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(0.94, 0.88, 1.0))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)

	return { "panel": panel, "label": lbl }

static func update_purple_counter(refs: Dictionary, visible_flag: bool, turns_left: int) -> void:
	if refs.is_empty():
		return
	var panel: PanelContainer = refs.get("panel")
	var lbl: Label = refs.get("label")
	if panel == null or lbl == null:
		return
	panel.visible = visible_flag
	if not visible_flag:
		return
	if turns_left <= 1:
		lbl.text = TranslationServer.translate("Purple: NEXT!")
		lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
	else:
		lbl.text = TranslationServer.translate("Purple in: %d") % turns_left
		lbl.add_theme_color_override("font_color", Color(0.94, 0.88, 1.0))

static func create_local_token_pill() -> Dictionary:
	var panel := PanelContainer.new()
	panel.visible = false
	panel.offset_left = 26.0
	panel.offset_top = 834.0
	panel.offset_right = 226.0
	panel.offset_bottom = 886.0
	panel.mouse_filter = Control.MOUSE_FILTER_PASS

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.13, 0.19, 0.88)
	sb.border_color = Color(0.32, 0.44, 0.62, 0.80)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	hbox.add_theme_constant_override("separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(hbox)

	var badge := TradeTokenBadge.new(true, 0, Vector2(28, 28))
	hbox.add_child(badge)

	var lbl := Label.new()
	lbl.text = "Return: 1/1"
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(0.86, 0.93, 1.0))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(lbl)

	return { "panel": panel, "badge": badge, "label": lbl }

static func update_local_token_pill(refs: Dictionary, visible_flag: bool, has_token: bool, cooldown: int) -> void:
	if refs.is_empty():
		return
	var panel: PanelContainer = refs.get("panel")
	var badge: TradeTokenBadge = refs.get("badge")
	var lbl: Label = refs.get("label")
	if panel == null or badge == null or lbl == null:
		return
	panel.visible = visible_flag
	if not visible_flag:
		return
	badge.set_token_state(has_token, cooldown)
	if has_token:
		lbl.text = TranslationServer.translate("Return: 1/1")
		lbl.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	else:
		lbl.text = TranslationServer.translate("Return: %dt") % maxi(1, cooldown)
		lbl.add_theme_color_override("font_color", Color(0.64, 0.70, 0.80))

static func create_local_score_panel() -> Dictionary:
	var panel := PanelContainer.new()
	panel.visible = false
	panel.offset_left = 1230.0
	panel.offset_top = 566.0
	panel.offset_right = 1496.0
	panel.offset_bottom = 724.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.13, 0.20, 0.92)
	sb.border_color = Color(0.32, 0.78, 0.96, 0.88)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 5)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = "SCORE RUSH"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(0.58, 0.88, 1.0, 0.92))
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_lbl)

	var score_lbl := Label.new()
	score_lbl.text = "0 / 500"
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.add_theme_font_size_override("font_size", 24)
	score_lbl.add_theme_color_override("font_color", Color.WHITE)
	score_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(score_lbl)

	var progress := ProgressBar.new()
	progress.custom_minimum_size = Vector2(0, 10)
	progress.show_percentage = false
	progress.min_value = 0.0
	progress.max_value = 500.0
	progress.value = 0.0
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pb_bg := StyleBoxFlat.new()
	pb_bg.bg_color = Color(0.05, 0.08, 0.13, 0.95)
	pb_bg.set_corner_radius_all(5)
	var pb_fill := StyleBoxFlat.new()
	pb_fill.bg_color = Color(0.28, 0.84, 1.0, 0.96)
	pb_fill.set_corner_radius_all(5)
	progress.add_theme_stylebox_override("background", pb_bg)
	progress.add_theme_stylebox_override("fill", pb_fill)
	vbox.add_child(progress)

	var combo_lbl := Label.new()
	combo_lbl.text = "Combo: x1.0"
	combo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combo_lbl.add_theme_font_size_override("font_size", 19)
	combo_lbl.add_theme_color_override("font_color", ScorePopupFx.combo_color_for_mult(1.0))
	combo_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(combo_lbl)

	var dom_lbl := Label.new()
	dom_lbl.visible = false
	dom_lbl.text = "Domination: x1"
	dom_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dom_lbl.add_theme_font_size_override("font_size", 14)
	dom_lbl.add_theme_color_override("font_color", Color(1.0, 0.68, 0.25))
	dom_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(dom_lbl)

	return {
		"panel": panel,
		"score_label": score_lbl,
		"progress": progress,
		"combo_label": combo_lbl,
		"dom_label": dom_lbl
	}

static func update_local_score_panel(
	refs: Dictionary,
	visible_flag: bool,
	score_val: int,
	target_val: int,
	mult_val: float,
	dom_streak: int
) -> void:
	if refs.is_empty():
		return
	var panel: PanelContainer = refs.get("panel")
	if panel == null:
		return
	panel.visible = visible_flag
	if not visible_flag:
		return
	var score_lbl: Label = refs.get("score_label")
	var progress: ProgressBar = refs.get("progress")
	var combo_lbl: Label = refs.get("combo_label")
	var dom_lbl: Label = refs.get("dom_label")
	var safe_target: int = maxi(1, target_val)
	if score_lbl != null:
		score_lbl.text = "%d / %d" % [score_val, safe_target]
	if progress != null:
		progress.max_value = float(safe_target)
		progress.value = clampf(float(score_val), 0.0, float(safe_target))
	if combo_lbl != null:
		combo_lbl.text = TranslationServer.translate("Combo: x%.1f") % mult_val
		combo_lbl.add_theme_color_override("font_color", ScorePopupFx.combo_color_for_mult(mult_val))
	if dom_lbl != null:
		dom_lbl.visible = (dom_streak >= 1)
		if dom_streak >= 1:
			var next_bonus: int = ScoreRushBalance.get_domination_bonus_for_streak(dom_streak + 1)
			dom_lbl.text = TranslationServer.translate("Dom: x%d (next +%d)") % [dom_streak, next_bonus]
