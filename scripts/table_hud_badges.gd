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
		lbl.text = "Purple: NEXT!"
		lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.30))
	else:
		lbl.text = "Purple in: %d" % turns_left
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
		lbl.text = "Return: 1/1"
		lbl.add_theme_color_override("font_color", Color(0.82, 0.94, 1.0))
	else:
		lbl.text = "Return: %dt" % maxi(1, cooldown)
		lbl.add_theme_color_override("font_color", Color(0.64, 0.70, 0.80))
