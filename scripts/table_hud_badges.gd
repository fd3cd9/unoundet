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

static func create_score_leaderboard_panel() -> Dictionary:
	var panel := PanelContainer.new()
	panel.visible = false
	panel.offset_left = 1230.0
	panel.offset_top = 408.0
	panel.offset_right = 1496.0
	panel.offset_bottom = 556.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.z_index = 1

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.13, 0.20, 0.90)
	sb.border_color = Color(0.32, 0.78, 0.96, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 7)
	margin.add_theme_constant_override("margin_bottom", 7)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = TranslationServer.translate("Leaderboard")
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(0.58, 0.88, 1.0, 0.92))
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_lbl)

	var rows_box := VBoxContainer.new()
	rows_box.add_theme_constant_override("separation", 3)
	rows_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rows_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(rows_box)

	return {
		"panel": panel,
		"title_label": title_lbl,
		"rows_box": rows_box,
		"last_sig": ""
	}

static func update_score_leaderboard(
	refs: Dictionary,
	visible_flag: bool,
	engine: GameEngine,
	my_id: int
) -> void:
	if refs.is_empty():
		return
	var panel: PanelContainer = refs.get("panel")
	if panel == null:
		return
	panel.visible = visible_flag
	if not visible_flag or engine == null:
		return

	var title_lbl: Label = refs.get("title_label")
	var loc_title: String = TranslationServer.translate("Leaderboard")
	if title_lbl != null and title_lbl.text != loc_title:
		title_lbl.text = loc_title

	var rows_box: VBoxContainer = refs.get("rows_box")
	if rows_box == null:
		return

	var ordered: Array = engine.players.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var aid: int = int(a.get("id", 0))
		var bid: int = int(b.get("id", 0))
		var a_ab: bool = bool(engine.abandoned_players.get(aid, false))
		var b_ab: bool = bool(engine.abandoned_players.get(bid, false))
		if a_ab != b_ab:
			return not a_ab
		var a_fin: int = int(a.get("finished_rank", 0))
		var b_fin: int = int(b.get("finished_rank", 0))
		if not a_ab and not b_ab:
			if (a_fin > 0) != (b_fin > 0):
				return a_fin > 0
			if a_fin > 0 and b_fin > 0 and a_fin != b_fin:
				return a_fin < b_fin
		var sa: int = engine.get_player_score(aid)
		var sb: int = engine.get_player_score(bid)
		if sa != sb:
			return sa > sb
		var ha: int = a.get("hand", []).size()
		var hb: int = b.get("hand", []).size()
		if ha != hb:
			return ha < hb
		return aid < bid
	)

	var sig_parts := PackedStringArray([TranslationServer.get_locale()])
	for p in ordered:
		var pid: int = int(p.get("id", 0))
		sig_parts.append("%d:%s:%d:%d:%d" % [pid, str(p.get("name", "")), engine.get_player_score(pid), int(p.get("finished_rank", 0)), 1 if bool(engine.abandoned_players.get(pid, false)) else 0])
	var sig: String = "|".join(sig_parts)
	if str(refs.get("last_sig", "")) == sig:
		return
	refs["last_sig"] = sig

	UiUtils.clear_children(rows_box)

	var rank_colors := [
		Color(1.0, 0.86, 0.25), # #1 gold
		Color(0.84, 0.89, 0.96), # #2 silver
		Color(0.82, 0.62, 0.44), # #3 bronze
		Color(0.62, 0.70, 0.80)  # #4 muted
	]

	for i in range(ordered.size()):
		var p: Dictionary = ordered[i]
		var pid: int = int(p.get("id", 0))
		var pname: String = str(p.get("name", "Player"))
		var pscore: int = engine.get_player_score(pid)
		var is_me: bool = (pid == my_id)
		var is_ab: bool = bool(engine.abandoned_players.get(pid, false))
		var rcol: Color = rank_colors[mini(i, rank_colors.size() - 1)]

		var row_panel := PanelContainer.new()
		row_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rsb := StyleBoxFlat.new()
		if is_me:
			rsb.bg_color = Color(0.14, 0.30, 0.44, 0.85)
			rsb.border_color = Color(0.42, 0.86, 1.0, 0.78)
			rsb.set_border_width_all(1)
		else:
			rsb.bg_color = Color(0.05, 0.08, 0.14, 0.48)
		rsb.set_corner_radius_all(6)
		rsb.content_margin_left = 7.0
		rsb.content_margin_right = 7.0
		rsb.content_margin_top = 2.0
		rsb.content_margin_bottom = 2.0
		row_panel.add_theme_stylebox_override("panel", rsb)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_panel.add_child(row)

		var rank_lbl := Label.new()
		rank_lbl.text = "#%d" % (i + 1)
		rank_lbl.custom_minimum_size = Vector2(26, 0)
		rank_lbl.add_theme_font_size_override("font_size", 15)
		rank_lbl.add_theme_color_override("font_color", Color(0.55, 0.58, 0.65) if is_ab else rcol)
		rank_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(rank_lbl)

		var name_lbl := Label.new()
		name_lbl.text = pname
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.clip_text = true
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override("font_size", 15)
		if is_ab:
			name_lbl.add_theme_color_override("font_color", Color(0.55, 0.58, 0.65))
		elif is_me:
			name_lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.62))
		else:
			name_lbl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_lbl)

		var pts_lbl := Label.new()
		pts_lbl.text = str(pscore)
		pts_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pts_lbl.custom_minimum_size = Vector2(44, 0)
		pts_lbl.add_theme_font_size_override("font_size", 15)
		pts_lbl.add_theme_color_override("font_color", Color(0.55, 0.58, 0.65) if is_ab else (rcol if i == 0 else Color(0.62, 0.90, 1.0)))
		pts_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(pts_lbl)

		rows_box.add_child(row_panel)

static func create_center_penalty_badge(anchor_rect: Rect2) -> Dictionary:
	var badge := PanelContainer.new()
	badge.visible = false
	badge.z_index = 2
	var sz := Vector2(68.0, 68.0)
	badge.position = Vector2(anchor_rect.end.x - 44.0, anchor_rect.position.y - 22.0)
	badge.custom_minimum_size = sz
	badge.size = sz
	badge.pivot_offset = sz * 0.5
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.80, 0.08, 0.98)
	sb.border_color = Color(1.0, 0.96, 0.65, 1.0)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(34)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 8
	badge.add_theme_stylebox_override("panel", sb)

	var lbl := Label.new()
	lbl.text = ""
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", Color(0.10, 0.07, 0.02, 1.0))
	lbl.add_theme_color_override("font_outline_color", Color(1.0, 0.98, 0.85, 0.65))
	lbl.add_theme_constant_override("outline_size", 2)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(lbl)

	return { "panel": badge, "style": sb, "label": lbl }

static func update_center_penalty_badge(refs: Dictionary, visible_flag: bool, penalty_count: int, is_for_me: bool) -> void:
	if refs.is_empty():
		return
	var badge: PanelContainer = refs.get("panel")
	var sb: StyleBoxFlat = refs.get("style")
	var lbl: Label = refs.get("label")
	if badge == null or sb == null or lbl == null:
		return
	if not visible_flag or penalty_count <= 0:
		badge.visible = false
		badge.scale = Vector2.ONE
		return
	var txt: String = "+%d" % penalty_count
	lbl.text = txt
	lbl.add_theme_font_size_override("font_size", 26 if txt.length() <= 2 else (21 if txt.length() == 3 else 17))
	if is_for_me:
		sb.bg_color = Color(0.96, 0.80, 0.08, 0.98)
		sb.border_color = Color(1.0, 0.96, 0.65, 1.0)
		sb.set_border_width_all(4)
		lbl.add_theme_color_override("font_color", Color(0.10, 0.07, 0.02, 1.0))
		lbl.add_theme_color_override("font_outline_color", Color(1.0, 0.98, 0.85, 0.65))
		lbl.add_theme_constant_override("outline_size", 2)
	else:
		sb.bg_color = Color(0.90, 0.44, 0.06, 0.98)
		sb.border_color = Color(1.0, 0.88, 0.60, 1.0)
		sb.set_border_width_all(3)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.72))
		lbl.add_theme_constant_override("outline_size", 4)
		badge.scale = Vector2.ONE
	badge.visible = true


