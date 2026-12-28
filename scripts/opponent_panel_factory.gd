class_name OpponentPanelFactory
extends RefCounted

class HandStripControl:
	extends Control

	var card_count: int = 0
	var is_uno: bool = false
	var is_finished: bool = false
	var _sb_normal: StyleBoxFlat
	var _sb_uno: StyleBoxFlat

	func _init(p_count: int, p_uno: bool, p_finished: bool, sb_normal: StyleBoxFlat, sb_uno: StyleBoxFlat) -> void:
		card_count = maxi(0, p_count)
		is_uno = p_uno
		is_finished = p_finished
		_sb_normal = sb_normal
		_sb_uno = sb_uno
		custom_minimum_size = Vector2(288, 26)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		if is_finished or card_count <= 0:
			return

		var card_w: float = 15.0
		var card_h: float = 23.0
		var max_w: float = maxf(card_w, size.x - 8.0)
		var y_pos: float = (size.y - card_h) * 0.5

		var max_icons: int = 24
		var draw_count: int = mini(card_count, max_icons)
		var overflow: int = card_count - draw_count

		var font: Font = ThemeDB.fallback_font
		var font_sz: int = 16
		var overflow_txt: String = "+%d" % overflow if overflow > 0 else ""
		var overflow_w: float = (font.get_string_size(overflow_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x + 6.0) if overflow > 0 else 0.0

		var uno_txt: String = TranslationServer.translate("UNO!")
		var uno_w: float = (font.get_string_size(uno_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz).x + 8.0) if is_uno else 0.0

		var cards_area_w: float = max_w - overflow_w - uno_w
		var default_step: float = card_w + 4.0
		var step: float = default_step
		if draw_count > 1:
			step = minf(default_step, (cards_area_w - card_w) / float(draw_count - 1))
			step = maxf(6.0, step)

		var cards_span: float = card_w + float(draw_count - 1) * step
		var total_w: float = cards_span + overflow_w + uno_w
		var start_x: float = maxf(4.0, (size.x - total_w) * 0.5)

		var sb: StyleBoxFlat = _sb_uno if is_uno else _sb_normal
		for i in range(draw_count):
			var r := Rect2(start_x + float(i) * step, y_pos, card_w, card_h)
			draw_style_box(sb, r)

		var right_x: float = start_x + cards_span + 6.0
		if overflow > 0:
			var asc: float = font.get_ascent(font_sz)
			var text_y: float = (size.y + asc) * 0.5 - 2.0
			draw_string(font, Vector2(right_x, text_y), overflow_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(0.90, 0.94, 1.0, 0.95))
		elif is_uno:
			var asc: float = font.get_ascent(font_sz)
			var text_y: float = (size.y + asc) * 0.5 - 2.0
			draw_string(font, Vector2(right_x, text_y), uno_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_sz, Color(1.0, 0.88, 0.24, 1.0))

static var _sb_card: StyleBoxFlat = null
static var _sb_card_uno: StyleBoxFlat = null
static var _sb_craft_empty: StyleBoxFlat = null
static var _sb_craft_filled: StyleBoxFlat = null

static func _ensure_styles() -> void:
	if _sb_card == null:
		_sb_card = StyleBoxFlat.new()
		_sb_card.bg_color = Color(0.20, 0.25, 0.37, 0.96)
		_sb_card.border_color = Color(0.84, 0.89, 0.98, 0.92)
		_sb_card.set_border_width_all(2)
		_sb_card.set_corner_radius_all(4)
	if _sb_card_uno == null:
		_sb_card_uno = StyleBoxFlat.new()
		_sb_card_uno.bg_color = Color(0.46, 0.34, 0.08, 0.98)
		_sb_card_uno.border_color = Color(1.0, 0.86, 0.22, 1.0)
		_sb_card_uno.set_border_width_all(2)
		_sb_card_uno.set_corner_radius_all(4)
	if _sb_craft_empty == null:
		_sb_craft_empty = StyleBoxFlat.new()
		_sb_craft_empty.draw_center = false
		_sb_craft_empty.border_color = Color(0.62, 0.44, 0.86, 0.55)
		_sb_craft_empty.set_border_width_all(2)
		_sb_craft_empty.set_corner_radius_all(5)
	if _sb_craft_filled == null:
		_sb_craft_filled = StyleBoxFlat.new()
		_sb_craft_filled.bg_color = Color(0.38, 0.14, 0.64, 0.98)
		_sb_craft_filled.border_color = Color(0.88, 0.72, 1.0, 0.98)
		_sb_craft_filled.set_border_width_all(2)
		_sb_craft_filled.set_corner_radius_all(5)

static func create_opponent_panel(
	p: Dictionary,
	is_turn: bool,
	is_offline_peer: bool,
	show_craft_info: bool,
	craft_stack: Array,
	show_trade_token: bool = false,
	has_trade_token: bool = true,
	token_cooldown: int = 0,
	score_info: Dictionary = {},
	is_watched: bool = false,
	team_badge: String = "",
	is_teammate: bool = false,
	is_ghost: bool = false
) -> PanelContainer:
	_ensure_styles()

	var show_score: bool = bool(score_info.get("enabled", false))
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(316, 134 if (show_score and show_craft_info) else 128)
	panel.set_meta("player_id", int(p.get("id", 0)))

	var sb := StyleBoxFlat.new()
	if is_turn:
		sb.bg_color = Color(0.24, 0.21, 0.08, 0.95)
		sb.border_color = Color(0.76, 0.52, 1.0, 1.0) if is_watched else (Color(0.32, 0.94, 0.76, 1.0) if is_teammate else Color(1.0, 0.85, 0.18, 1.0))
		sb.set_border_width_all(5)
		sb.set_corner_radius_all(12)
	elif is_watched:
		sb.bg_color = Color(0.18, 0.13, 0.26, 0.94)
		sb.border_color = Color(0.74, 0.50, 1.0, 0.98)
		sb.set_border_width_all(4)
		sb.set_corner_radius_all(12)
	elif is_ghost:
		sb.bg_color = Color(0.15, 0.12, 0.24, 0.82)
		sb.border_color = Color(0.62, 0.48, 0.96, 0.80)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(12)
	elif is_teammate:
		sb.bg_color = Color(0.08, 0.17, 0.16, 0.88)
		sb.border_color = Color(0.28, 0.82, 0.68, 0.85)
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(12)
	else:
		sb.bg_color = Color(0.12, 0.14, 0.18, 0.85)
		sb.border_color = Color(0.25, 0.28, 0.35, 0.7)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(12)
	panel.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 6 if show_score else 8)
	margin.add_theme_constant_override("margin_bottom", 6 if show_score else 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4 if show_score else 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)

	var finished_rank: int = int(p.get("finished_rank", 0))
	var rank_str: String = " (#%d)" % finished_rank if finished_rank > 0 else ""
	var bot_str: String = " " + TranslationServer.translate("[Bot]") if bool(p.get("is_bot", false)) else ""
	var active_str: String = " " + TranslationServer.translate("[TURN]") if is_turn else ""
	var offline_str: String = " " + TranslationServer.translate("[Offline]") if is_offline_peer else ""

	var header_row := HBoxContainer.new()
	header_row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_row.add_theme_constant_override("separation", 8)
	header_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(header_row)

	var name_lbl := Label.new()
	var badge_str: String = (" " + team_badge) if team_badge != "" else ""
	name_lbl.text = "%s%s%s%s%s%s" % [str(p.get("name", "Player")), badge_str, bot_str, active_str, offline_str, rank_str]
	name_lbl.add_theme_font_size_override("font_size", 20 if (show_craft_info or show_score) else 23)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.6) if is_turn else (Color(0.84, 0.76, 1.0) if is_ghost else (Color(0.45, 0.95, 0.80) if is_teammate else Color.WHITE)))
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_lbl.clip_text = true
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header_row.add_child(name_lbl)

	if show_trade_token and finished_rank <= 0:
		var t_badge := TradeTokenBadge.new(has_trade_token, token_cooldown, Vector2(24, 24))
		header_row.add_child(t_badge)

	if show_score:
		var score_val: int = int(score_info.get("score", 0))
		var target_val: int = maxi(1, int(score_info.get("target", 500)))
		var mult_val: float = float(score_info.get("mult", 1.0))
		var dom_streak: int = int(score_info.get("dom_streak", 0))

		var score_row := HBoxContainer.new()
		score_row.alignment = BoxContainer.ALIGNMENT_CENTER
		score_row.add_theme_constant_override("separation", 8)
		score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(score_row)

		var sc_lbl := Label.new()
		sc_lbl.text = TranslationServer.translate("%d / %d pts") % [score_val, target_val]
		sc_lbl.add_theme_font_size_override("font_size", 18)
		sc_lbl.add_theme_color_override("font_color", Color(0.78, 0.94, 1.0))
		sc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		score_row.add_child(sc_lbl)

		var combo_lbl := Label.new()
		combo_lbl.text = "x%.1f" % mult_val
		combo_lbl.add_theme_font_size_override("font_size", 18)
		combo_lbl.add_theme_color_override("font_color", ScorePopupFx.combo_color_for_mult(mult_val))
		combo_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		score_row.add_child(combo_lbl)

		if dom_streak >= 1:
			var dom_lbl := Label.new()
			dom_lbl.text = TranslationServer.translate("DOM x%d") % dom_streak
			dom_lbl.add_theme_font_size_override("font_size", 15)
			dom_lbl.add_theme_color_override("font_color", Color(1.0, 0.65, 0.25))
			dom_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			score_row.add_child(dom_lbl)

	if finished_rank > 0:
		var fin_lbl := Label.new()
		fin_lbl.text = TranslationServer.translate("Finished #%d") % finished_rank
		fin_lbl.add_theme_font_size_override("font_size", 20)
		fin_lbl.add_theme_color_override("font_color", Color(0.75, 0.85, 0.96, 0.9))
		fin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fin_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(fin_lbl)
		return panel

	var hand_size: int = p.get("hand", []).size()
	var hand_strip := HandStripControl.new(hand_size, hand_size == 1, false, _sb_card, _sb_card_uno)
	hand_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(hand_strip)

	if show_craft_info:
		var craft_row := HBoxContainer.new()
		craft_row.alignment = BoxContainer.ALIGNMENT_CENTER
		craft_row.add_theme_constant_override("separation", 8)
		craft_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(craft_row)

		var csum: int = 0
		for slot_idx in range(3):
			var slot := PanelContainer.new()
			slot.custom_minimum_size = Vector2(22, 26) if show_score else Vector2(24, 30)
			slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if slot_idx < craft_stack.size():
				var cc: Card = craft_stack[slot_idx]
				csum += int(cc.weight)
				slot.add_theme_stylebox_override("panel", _sb_craft_filled)
				var digit_lbl := Label.new()
				digit_lbl.text = str(cc.weight)
				digit_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				digit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				digit_lbl.add_theme_font_size_override("font_size", 16 if show_score else 17)
				digit_lbl.add_theme_color_override("font_color", Color.WHITE)
				digit_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
				digit_lbl.add_theme_constant_override("shadow_offset_x", 1)
				digit_lbl.add_theme_constant_override("shadow_offset_y", 1)
				digit_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
				slot.add_child(digit_lbl)
			else:
				slot.add_theme_stylebox_override("panel", _sb_craft_empty)
			craft_row.add_child(slot)

		if csum > 0:
			var sum_lbl := Label.new()
			sum_lbl.text = "(%d)" % csum
			sum_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			sum_lbl.add_theme_font_size_override("font_size", 17 if show_score else 18)
			sum_lbl.add_theme_color_override("font_color", Color(0.88, 0.78, 1.0, 0.95))
			sum_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			craft_row.add_child(sum_lbl)

	return panel
