class_name Team2v2BoardUi
extends Control

signal pile_clicked(pile_idx: int)
signal skip_blocked_pressed()
signal swap_toggle_pressed()
signal teammate_card_clicked(card_id: String)

const PILE_SIZE := Vector2(210, 294)
const MATE_CARD_SIZE := Vector2(68, 96)

class BlockStampIcon:
	extends Control

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = maxf(4.0, minf(size.x, size.y) * 0.44)
		var sw: float = maxf(2.5, r * 0.28)
		draw_arc(c, r, 0.0, TAU, 36, Color.WHITE, sw, true)
		var d: float = r * 0.7071
		draw_line(c + Vector2(-d, d), c + Vector2(d, -d), Color.WHITE, sw, true)

class DashedRectPanel:
	extends Control

	var stroke_color: Color = Color(0.55, 0.90, 1.0, 0.92)
	var stroke_width: float = 4.0
	var dash_len: float = 14.0
	var gap_len: float = 10.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var r := Rect2(Vector2(2, 2), size - Vector2(4, 4))
		_draw_dashed_segment(Vector2(r.position.x, r.position.y), Vector2(r.end.x, r.position.y))
		_draw_dashed_segment(Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.end.y))
		_draw_dashed_segment(Vector2(r.end.x, r.end.y), Vector2(r.position.x, r.end.y))
		_draw_dashed_segment(Vector2(r.position.x, r.end.y), Vector2(r.position.x, r.position.y))

	func _draw_dashed_segment(from_p: Vector2, to_p: Vector2) -> void:
		var dir: Vector2 = to_p - from_p
		var total_len: float = dir.length()
		if total_len <= 0.01:
			return
		var u: Vector2 = dir / total_len
		var pos: float = 0.0
		var step: float = dash_len + gap_len
		while pos < total_len:
			var seg_end: float = minf(pos + dash_len, total_len)
			draw_line(from_p + u * pos, from_p + u * seg_end, stroke_color, stroke_width, true)
			pos += step

var _piles_row: HBoxContainer
var _pile_slots: Array = [] # [{ col, btn, card_holder, header_lbl, footer_lbl, badge_lbl, block_badge, penalty_badge, penalty_badge_lbl, penalty_badge_sb, sel_ring, dash_ring, last_card_id }]
var _mate_panel: PanelContainer
var _mate_panel_sb: StyleBoxFlat
var _mate_title_lbl: Label
var _mate_tags_lbl: Label
var _mate_status_row: HBoxContainer
var _mate_uno_lbl: Label
var _mate_token_holder: Control
var _mate_cards_box: HBoxContainer
var _mate_craft_box: PanelContainer
var _mate_craft_lbl: Label
var _mate_craft_slots: HBoxContainer
var _swap_btn: Button
var _ghost_banner: PanelContainer
var _ghost_lbl: Label

var _sb_swap_active: StyleBoxFlat
var _sb_swap_hover: StyleBoxFlat
var _sb_swap_cancel: StyleBoxFlat
var _sb_swap_cancel_hover: StyleBoxFlat
var _sb_swap_disabled: StyleBoxFlat

var _blink_time: float = 0.0
var _captain_blink_idx: int = -1
var _my_penalty_pulse_idxs: Array[int] = []
var _empty_btn_sb := StyleBoxEmpty.new()

func _init() -> void:
	name = "Team2v2BoardUi"
	position = Vector2.ZERO
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

	_init_swap_styles()
	_build_dual_piles()
	_build_teammate_bar()
	_build_ghost_banner()
	set_process(true)

func _init_swap_styles() -> void:
	_sb_swap_active = StyleBoxFlat.new()
	_sb_swap_active.bg_color = Color(0.08, 0.48, 0.38, 1.0)
	_sb_swap_active.border_color = Color(0.38, 1.0, 0.80, 1.0)
	_sb_swap_active.set_border_width_all(3)
	_sb_swap_active.set_corner_radius_all(9)

	_sb_swap_hover = StyleBoxFlat.new()
	_sb_swap_hover.bg_color = Color(0.12, 0.60, 0.47, 1.0)
	_sb_swap_hover.border_color = Color(0.62, 1.0, 0.88, 1.0)
	_sb_swap_hover.set_border_width_all(3)
	_sb_swap_hover.set_corner_radius_all(9)

	_sb_swap_cancel = StyleBoxFlat.new()
	_sb_swap_cancel.bg_color = Color(0.58, 0.36, 0.06, 1.0)
	_sb_swap_cancel.border_color = Color(1.0, 0.86, 0.30, 1.0)
	_sb_swap_cancel.set_border_width_all(3)
	_sb_swap_cancel.set_corner_radius_all(9)

	_sb_swap_cancel_hover = StyleBoxFlat.new()
	_sb_swap_cancel_hover.bg_color = Color(0.70, 0.45, 0.09, 1.0)
	_sb_swap_cancel_hover.border_color = Color(1.0, 0.94, 0.56, 1.0)
	_sb_swap_cancel_hover.set_border_width_all(3)
	_sb_swap_cancel_hover.set_corner_radius_all(9)

	_sb_swap_disabled = StyleBoxFlat.new()
	_sb_swap_disabled.bg_color = Color(0.18, 0.20, 0.25, 0.72)
	_sb_swap_disabled.border_color = Color(0.34, 0.38, 0.46, 0.55)
	_sb_swap_disabled.set_border_width_all(2)
	_sb_swap_disabled.set_corner_radius_all(9)

func _build_dual_piles() -> void:
	_piles_row = HBoxContainer.new()
	_piles_row.position = Vector2(692, 224)
	_piles_row.size = Vector2(530, 392)
	_piles_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_piles_row.add_theme_constant_override("separation", 56)
	_piles_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_piles_row)

	for idx in [0, 1]:
		var col := VBoxContainer.new()
		col.alignment = BoxContainer.ALIGNMENT_BEGIN
		col.add_theme_constant_override("separation", 6)
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_piles_row.add_child(col)

		var header_lbl := Label.new()
		header_lbl.text = tr("Pile L") if idx == 0 else tr("Pile R")
		header_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		header_lbl.add_theme_font_size_override("font_size", 20)
		header_lbl.add_theme_color_override("font_color", Color(0.84, 0.90, 0.98))
		header_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(header_lbl)

		var card_wrap := Control.new()
		card_wrap.custom_minimum_size = PILE_SIZE
		card_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(card_wrap)

		var sel_ring := Panel.new()
		sel_ring.position = Vector2(-8, -8)
		sel_ring.size = PILE_SIZE + Vector2(16, 16)
		sel_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rsb := StyleBoxFlat.new()
		rsb.bg_color = Color(0.98, 0.84, 0.22, 0.14)
		rsb.border_color = Color(1.0, 0.88, 0.22, 1.0)
		rsb.set_border_width_all(6)
		rsb.set_corner_radius_all(18)
		sel_ring.add_theme_stylebox_override("panel", rsb)
		sel_ring.visible = false
		card_wrap.add_child(sel_ring)

		var dash_ring := DashedRectPanel.new()
		dash_ring.position = Vector2(-8, -8)
		dash_ring.size = PILE_SIZE + Vector2(16, 16)
		dash_ring.stroke_color = Color(0.45, 0.92, 1.0, 0.92)
		dash_ring.stroke_width = 4.0
		dash_ring.visible = false
		card_wrap.add_child(dash_ring)

		var card_holder := Control.new()
		card_holder.size = PILE_SIZE
		card_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_wrap.add_child(card_holder)

		# Corner Block icon badge (crisp vector icon, no text covering the card center!)
		var block_badge := PanelContainer.new()
		block_badge.position = Vector2(PILE_SIZE.x - 30, -18)
		block_badge.custom_minimum_size = Vector2(52, 52)
		block_badge.size = Vector2(52, 52)
		block_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color(0.80, 0.12, 0.14, 0.98)
		bsb.border_color = Color(1.0, 0.95, 0.92, 1.0)
		bsb.set_border_width_all(3)
		bsb.set_corner_radius_all(26)
		bsb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
		bsb.shadow_size = 6
		bsb.content_margin_left = 7
		bsb.content_margin_right = 7
		bsb.content_margin_top = 7
		bsb.content_margin_bottom = 7
		block_badge.add_theme_stylebox_override("panel", bsb)
		var b_icon := BlockStampIcon.new()
		b_icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
		block_badge.add_child(b_icon)
		block_badge.visible = false
		card_wrap.add_child(block_badge)

		# Corner penalty stamp badge (+2 / +4 / +8 / stacked) matching Block stamp style
		var penalty_badge := PanelContainer.new()
		penalty_badge.position = Vector2(PILE_SIZE.x - 30, -18)
		penalty_badge.custom_minimum_size = Vector2(52, 52)
		penalty_badge.size = Vector2(52, 52)
		penalty_badge.pivot_offset = Vector2(26, 26)
		penalty_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var psb := StyleBoxFlat.new()
		psb.bg_color = Color(0.86, 0.14, 0.14, 0.98)
		psb.border_color = Color(1.0, 0.90, 0.28, 1.0)
		psb.set_border_width_all(3)
		psb.set_corner_radius_all(26)
		psb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
		psb.shadow_size = 6
		penalty_badge.add_theme_stylebox_override("panel", psb)
		var penalty_badge_lbl := Label.new()
		penalty_badge_lbl.text = ""
		penalty_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		penalty_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		penalty_badge_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		penalty_badge_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		penalty_badge_lbl.add_theme_font_size_override("font_size", 20)
		penalty_badge_lbl.add_theme_color_override("font_color", Color.WHITE)
		penalty_badge_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.72))
		penalty_badge_lbl.add_theme_constant_override("outline_size", 3)
		penalty_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		penalty_badge.add_child(penalty_badge_lbl)
		penalty_badge.visible = false
		card_wrap.add_child(penalty_badge)

		var btn := Button.new()
		btn.size = PILE_SIZE
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		UiUtils.apply_empty_button_style(btn, _empty_btn_sb)
		btn.pressed.connect(func() -> void: pile_clicked.emit(idx))
		card_wrap.add_child(btn)

		var footer_lbl := Label.new()
		footer_lbl.text = "-"
		footer_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		footer_lbl.custom_minimum_size = Vector2(PILE_SIZE.x, 26)
		footer_lbl.clip_text = true
		footer_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		footer_lbl.add_theme_font_size_override("font_size", 18)
		footer_lbl.add_theme_color_override("font_color", Color(0.78, 0.86, 0.96, 0.95))
		footer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(footer_lbl)

		var badge_lbl := Label.new()
		badge_lbl.text = ""
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.custom_minimum_size = Vector2(PILE_SIZE.x, 24)
		badge_lbl.add_theme_font_size_override("font_size", 17)
		badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.56, 0.36))
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(badge_lbl)

		_pile_slots.append({
			"col": col,
			"btn": btn,
			"card_holder": card_holder,
			"header_lbl": header_lbl,
			"footer_lbl": footer_lbl,
			"badge_lbl": badge_lbl,
			"block_badge": block_badge,
			"penalty_badge": penalty_badge,
			"penalty_badge_lbl": penalty_badge_lbl,
			"penalty_badge_sb": psb,
			"sel_ring": sel_ring,
			"dash_ring": dash_ring,
			"last_card_id": ""
		})

func _build_teammate_bar() -> void:
	_mate_panel = PanelContainer.new()
	_mate_panel.position = Vector2(490, 622)
	_mate_panel.custom_minimum_size = Vector2(940, 128)
	_mate_panel.size = Vector2(940, 128)
	_mate_panel_sb = StyleBoxFlat.new()
	_mate_panel_sb.bg_color = Color(0.08, 0.12, 0.18, 0.88)
	_mate_panel_sb.border_color = Color(0.28, 0.72, 0.62, 0.80)
	_mate_panel_sb.set_border_width_all(2)
	_mate_panel_sb.set_corner_radius_all(12)
	_mate_panel.add_theme_stylebox_override("panel", _mate_panel_sb)
	add_child(_mate_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_mate_panel.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(row)

	var left_col := VBoxContainer.new()
	left_col.custom_minimum_size = Vector2(248, 0)
	left_col.alignment = BoxContainer.ALIGNMENT_CENTER
	left_col.add_theme_constant_override("separation", 4)
	row.add_child(left_col)

	_mate_title_lbl = Label.new()
	_mate_title_lbl.text = tr("Teammate")
	_mate_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mate_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mate_title_lbl.custom_minimum_size = Vector2(0, 24)
	_mate_title_lbl.clip_text = true
	_mate_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_mate_title_lbl.add_theme_font_size_override("font_size", 19)
	_mate_title_lbl.add_theme_color_override("font_color", Color(0.42, 0.94, 0.78))
	left_col.add_child(_mate_title_lbl)

	_mate_status_row = HBoxContainer.new()
	_mate_status_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_mate_status_row.custom_minimum_size = Vector2(0, 24)
	_mate_status_row.add_theme_constant_override("separation", 6)
	left_col.add_child(_mate_status_row)

	_mate_tags_lbl = Label.new()
	_mate_tags_lbl.text = tr("[TEAM]")
	_mate_tags_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mate_tags_lbl.add_theme_font_size_override("font_size", 14)
	_mate_tags_lbl.add_theme_color_override("font_color", Color(0.66, 0.90, 0.84, 0.92))
	_mate_status_row.add_child(_mate_tags_lbl)

	_mate_token_holder = Control.new()
	_mate_token_holder.custom_minimum_size = Vector2(22, 22)
	_mate_token_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mate_status_row.add_child(_mate_token_holder)

	_mate_uno_lbl = Label.new()
	_mate_uno_lbl.text = tr("UNO!")
	_mate_uno_lbl.add_theme_font_size_override("font_size", 14)
	_mate_uno_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.24))
	_mate_uno_lbl.visible = false
	_mate_status_row.add_child(_mate_uno_lbl)

	_swap_btn = Button.new()
	_swap_btn.text = tr("Swap Ally")
	_swap_btn.custom_minimum_size = Vector2(204, 40)
	_swap_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_swap_btn.focus_mode = Control.FOCUS_NONE
	_swap_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_swap_btn.add_theme_font_size_override("font_size", 17)
	_swap_btn.pressed.connect(func() -> void: swap_toggle_pressed.emit())
	_apply_swap_btn_style(false, true)
	left_col.add_child(_swap_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.custom_minimum_size = Vector2(0, 108)
	row.add_child(scroll)

	_mate_cards_box = HBoxContainer.new()
	_mate_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_mate_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mate_cards_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_mate_cards_box)

	# Compact Super Craft slot preview for teammate (visible when Super Craft is enabled)
	_mate_craft_box = PanelContainer.new()
	_mate_craft_box.custom_minimum_size = Vector2(166, 0)
	_mate_craft_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_mate_craft_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mcsb := StyleBoxFlat.new()
	mcsb.bg_color = Color(0.11, 0.08, 0.19, 0.88)
	mcsb.border_color = Color(0.56, 0.34, 0.84, 0.72)
	mcsb.set_border_width_all(2)
	mcsb.set_corner_radius_all(9)
	mcsb.content_margin_left = 8
	mcsb.content_margin_right = 8
	mcsb.content_margin_top = 5
	mcsb.content_margin_bottom = 6
	_mate_craft_box.add_theme_stylebox_override("panel", mcsb)
	_mate_craft_box.visible = false
	row.add_child(_mate_craft_box)

	var mc_col := VBoxContainer.new()
	mc_col.alignment = BoxContainer.ALIGNMENT_CENTER
	mc_col.add_theme_constant_override("separation", 4)
	mc_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mate_craft_box.add_child(mc_col)

	_mate_craft_lbl = Label.new()
	_mate_craft_lbl.text = ""
	_mate_craft_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mate_craft_lbl.add_theme_font_size_override("font_size", 12)
	_mate_craft_lbl.add_theme_color_override("font_color", Color(0.88, 0.78, 1.0))
	_mate_craft_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc_col.add_child(_mate_craft_lbl)

	_mate_craft_slots = HBoxContainer.new()
	_mate_craft_slots.alignment = BoxContainer.ALIGNMENT_CENTER
	_mate_craft_slots.add_theme_constant_override("separation", 6)
	_mate_craft_slots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mc_col.add_child(_mate_craft_slots)

func _apply_swap_btn_style(swap_mode: bool, can_swap: bool) -> void:
	if _swap_btn == null:
		return
	_swap_btn.disabled = not can_swap
	_swap_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_swap else Control.CURSOR_ARROW
	if not can_swap:
		_swap_btn.add_theme_stylebox_override("normal", _sb_swap_disabled)
		_swap_btn.add_theme_stylebox_override("hover", _sb_swap_disabled)
		_swap_btn.add_theme_stylebox_override("pressed", _sb_swap_disabled)
		_swap_btn.add_theme_stylebox_override("disabled", _sb_swap_disabled)
		_swap_btn.add_theme_color_override("font_disabled_color", Color(0.56, 0.60, 0.68, 0.85))
	elif swap_mode:
		_swap_btn.add_theme_stylebox_override("normal", _sb_swap_cancel)
		_swap_btn.add_theme_stylebox_override("hover", _sb_swap_cancel_hover)
		_swap_btn.add_theme_stylebox_override("pressed", _sb_swap_cancel_hover)
		_swap_btn.add_theme_color_override("font_color", Color(1.0, 0.96, 0.80))
		_swap_btn.add_theme_color_override("font_hover_color", Color.WHITE)
		_swap_btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	else:
		_swap_btn.add_theme_stylebox_override("normal", _sb_swap_active)
		_swap_btn.add_theme_stylebox_override("hover", _sb_swap_hover)
		_swap_btn.add_theme_stylebox_override("pressed", _sb_swap_hover)
		_swap_btn.add_theme_color_override("font_color", Color(0.92, 1.0, 0.96))
		_swap_btn.add_theme_color_override("font_hover_color", Color.WHITE)
		_swap_btn.add_theme_color_override("font_pressed_color", Color.WHITE)

func _build_ghost_banner() -> void:
	_ghost_banner = PanelContainer.new()
	_ghost_banner.position = Vector2(670, 566)
	_ghost_banner.size = Vector2(580, 46)
	_ghost_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gsb := StyleBoxFlat.new()
	gsb.bg_color = Color(0.16, 0.12, 0.28, 0.92)
	gsb.border_color = Color(0.68, 0.52, 1.0, 0.95)
	gsb.set_border_width_all(2)
	gsb.set_corner_radius_all(10)
	_ghost_banner.add_theme_stylebox_override("panel", gsb)
	_ghost_lbl = Label.new()
	_ghost_lbl.text = tr("GHOST — take 1 market card (max 3) or Pass")
	_ghost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ghost_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ghost_lbl.add_theme_font_size_override("font_size", 18)
	_ghost_lbl.add_theme_color_override("font_color", Color(0.86, 0.78, 1.0))
	_ghost_banner.add_child(_ghost_lbl)
	_ghost_banner.visible = false
	add_child(_ghost_banner)

func _process(delta: float) -> void:
	if not visible or (_captain_blink_idx < 0 and _my_penalty_pulse_idxs.is_empty()):
		return
	_blink_time += delta
	var pulse: float = 0.5 + 0.5 * sin(_blink_time * 6.5)
	for i in range(_pile_slots.size()):
		var ring: Panel = _pile_slots[i]["sel_ring"]
		if i == _captain_blink_idx:
			ring.modulate.a = lerpf(0.42, 1.0, pulse)
		else:
			ring.modulate.a = 1.0
		var pbadge: PanelContainer = _pile_slots[i]["penalty_badge"]
		if i in _my_penalty_pulse_idxs and pbadge.visible:
			var sc: float = lerpf(1.0, 1.13, pulse)
			pbadge.scale = Vector2(sc, sc)
		else:
			pbadge.scale = Vector2.ONE

func sync_state(
	engine: GameEngine,
	my_id: int,
	my_turn: bool,
	swap_mode: bool,
	selected_my_swap_cid: String,
	selected_mate_swap_cid: String,
	mate_offline: bool = false
) -> void:
	if engine == null or not engine.team_2v2_active or engine.team_piles.size() < 2:
		visible = false
		_captain_blink_idx = -1
		_my_penalty_pulse_idxs.clear()
		return
	visible = true

	var cur_p: Dictionary = engine.get_current_player()
	var cur_pid: int = int(cur_p.get("id", 0)) if not cur_p.is_empty() else 0
	var is_local_ghost: bool = engine.is_ghost_player(my_id)
	var is_locked: bool = engine.is_pile_locked_for_player(my_id)
	var eff_idx: int = engine.get_effective_pile_idx(my_id)
	var can_choose_pile: bool = my_turn and not is_local_ghost and not is_locked and not engine.opening_draft_active and engine.taken_from_table_this_turn == null and engine.plus_two_taken_this_penalty == 0 and engine.pending_trade.is_empty()
	_captain_blink_idx = eff_idx if can_choose_pile else -1

	_my_penalty_pulse_idxs.clear()
	var my_team: int = engine.get_player_team(my_id)
	for i in [0, 1]:
		var pile: Dictionary = engine.team_piles[i]
		var slot: Dictionary = _pile_slots[i]
		var top: Card = pile.get("current_card", null)
		var holder: Control = slot["card_holder"]
		var top_id: String = top.id if top != null else ""
		if top_id != str(slot["last_card_id"]):
			slot["last_card_id"] = top_id
			UiUtils.clear_children(holder)
			if top != null:
				var cv := CardVisualFactory.create_card_visual(top, PILE_SIZE, 38)
				cv.size = PILE_SIZE
				holder.add_child(cv)
				cv.pivot_offset = PILE_SIZE * 0.5
				cv.scale = Vector2(1.18, 1.18)
				var tw := create_tween()
				tw.tween_property(cv, "scale", Vector2.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

		var last_pid: int = int(pile.get("last_player_id", 0))
		var last_name: String = str(pile.get("last_player_name", ""))
		var last_team: int = engine.get_player_team(last_pid) if last_pid > 0 else 0
		var footer_lbl: Label = slot["footer_lbl"]
		if last_name != "":
			footer_lbl.text = last_name
			if last_team == my_team and my_team != 0:
				footer_lbl.add_theme_color_override("font_color", Color(0.42, 0.94, 0.78))
			elif last_team != 0:
				footer_lbl.add_theme_color_override("font_color", Color(1.0, 0.62, 0.58))
			else:
				footer_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
		else:
			footer_lbl.text = "-"
			footer_lbl.add_theme_color_override("font_color", Color(0.62, 0.68, 0.78))

		var is_blocked: bool = bool(pile.get("blocked", false))
		slot["block_badge"].visible = is_blocked

		var pen_cnt: int = int(pile.get("stacked_penalty_count", 0))
		var pen_type: int = int(pile.get("pending_penalty_type", 0))
		var pen_tgt: int = int(pile.get("penalty_target_id", 0))
		var badge_lbl: Label = slot["badge_lbl"]
		var pbadge: PanelContainer = slot["penalty_badge"]
		var pbadge_lbl: Label = slot["penalty_badge_lbl"]
		var pbadge_sb: StyleBoxFlat = slot["penalty_badge_sb"]
		if pen_type != 0 and pen_cnt > 0 and pen_tgt > 0:
			var tp: Dictionary = engine.find_player(pen_tgt)
			var tname: String = str(tp.get("name", "?")) if not tp.is_empty() else "?"
			var tgt_team: int = engine.get_player_team(pen_tgt)
			badge_lbl.text = "+%d → %s" % [pen_cnt, tname]
			var ptxt: String = "+%d" % pen_cnt
			pbadge_lbl.text = ptxt
			pbadge_lbl.add_theme_font_size_override("font_size", 20 if ptxt.length() <= 2 else (16 if ptxt.length() == 3 else 14))
			# Keep both circular corner stamps visible without overlapping
			pbadge.position = Vector2(-22, -18) if is_blocked else Vector2(PILE_SIZE.x - 30, -18)
			pbadge.visible = true
			if pen_tgt == my_id:
				pbadge_sb.bg_color = Color(0.86, 0.14, 0.14, 0.98)
				pbadge_sb.border_color = Color(1.0, 0.90, 0.28, 1.0)
				pbadge_sb.set_border_width_all(4)
				badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.34))
				_my_penalty_pulse_idxs.append(i)
			elif tgt_team == my_team and my_team != 0:
				pbadge_sb.bg_color = Color(0.86, 0.46, 0.08, 0.98)
				pbadge_sb.border_color = Color(1.0, 0.88, 0.62, 1.0)
				pbadge_sb.set_border_width_all(3)
				badge_lbl.add_theme_color_override("font_color", Color(1.0, 0.68, 0.32))
				pbadge.scale = Vector2.ONE
			else:
				pbadge_sb.bg_color = Color(0.24, 0.34, 0.48, 0.96)
				pbadge_sb.border_color = Color(0.76, 0.86, 0.98, 0.90)
				pbadge_sb.set_border_width_all(2)
				badge_lbl.add_theme_color_override("font_color", Color(0.76, 0.86, 0.98))
				pbadge.scale = Vector2.ONE
		else:
			badge_lbl.text = ""
			pbadge.visible = false
			pbadge.scale = Vector2.ONE

		slot["header_lbl"].text = tr("Pile L") if i == 0 else tr("Pile R")

		var is_selected_pile: bool = my_turn and not is_local_ghost and (i == eff_idx)
		var is_switchable_alt: bool = can_choose_pile and (i != eff_idx)
		var is_locked_out_pile: bool = my_turn and not is_local_ghost and is_locked and (i != eff_idx)

		slot["sel_ring"].visible = is_selected_pile
		slot["dash_ring"].visible = is_switchable_alt
		slot["btn"].disabled = not is_switchable_alt
		slot["col"].modulate = Color(0.46, 0.48, 0.56, 0.68) if is_locked_out_pile else Color.WHITE

	# Teammate mini-hand bar (replaces top opponent card for teammate)
	var mate_id: int = engine.get_teammate_id(my_id)
	var mate_p: Dictionary = engine.find_player(mate_id) if mate_id > 0 else {}
	if mate_p.is_empty():
		_mate_panel.visible = false
	else:
		_mate_panel.visible = true
		var mate_is_ghost: bool = engine.is_ghost_player(mate_id)
		var mate_is_turn: bool = (not engine.opening_draft_active and cur_pid == mate_id and not engine.is_game_over)
		var mate_hand: Array = mate_p.get("hand", [])

		if mate_is_turn:
			_mate_panel_sb.bg_color = Color(0.18, 0.19, 0.08, 0.94)
			_mate_panel_sb.border_color = Color(0.95, 0.86, 0.24, 1.0)
			_mate_panel_sb.set_border_width_all(4)
		elif swap_mode:
			_mate_panel_sb.bg_color = Color(0.08, 0.18, 0.16, 0.94)
			_mate_panel_sb.border_color = Color(0.36, 0.98, 0.78, 1.0)
			_mate_panel_sb.set_border_width_all(3)
		elif mate_is_ghost:
			_mate_panel_sb.bg_color = Color(0.14, 0.11, 0.22, 0.88)
			_mate_panel_sb.border_color = Color(0.66, 0.50, 1.0, 0.85)
			_mate_panel_sb.set_border_width_all(2)
		else:
			_mate_panel_sb.bg_color = Color(0.08, 0.12, 0.18, 0.86)
			_mate_panel_sb.border_color = Color(0.28, 0.72, 0.62, 0.80)
			_mate_panel_sb.set_border_width_all(2)

		var tag: String = tr("[GHOST]") if mate_is_ghost else tr("[TEAM]")
		var turn_tag: String = (" " + tr("[TURN]")) if mate_is_turn else ""
		var off_tag: String = (" " + tr("[Offline]")) if mate_offline else ""
		_mate_title_lbl.text = str(mate_p.get("name", tr("Teammate")))
		_mate_tags_lbl.text = "%s%s%s" % [tag, turn_tag, off_tag]
		var name_clr: Color = Color(1.0, 0.94, 0.52) if mate_is_turn else (Color(0.84, 0.76, 1.0) if mate_is_ghost else Color(0.42, 0.94, 0.78))
		_mate_title_lbl.add_theme_color_override("font_color", name_clr)
		_mate_tags_lbl.add_theme_color_override("font_color", name_clr.lerp(Color(0.88, 0.92, 0.96), 0.32))

		var show_tokens: bool = (engine.settings != null and engine.settings.enable_blind_trade and not mate_is_ghost)
		UiUtils.clear_children(_mate_token_holder)
		_mate_token_holder.visible = show_tokens
		if show_tokens:
			var has_tok: bool = int(engine.trade_tokens.get(mate_id, 0)) >= 1
			var tok_cd: int = int(engine.trade_token_cooldowns.get(mate_id, 0))
			var tb := TradeTokenBadge.new(has_tok, tok_cd, Vector2(22, 22))
			_mate_token_holder.add_child(tb)

		_mate_uno_lbl.visible = (not mate_is_ghost and mate_hand.size() == 1)

		var can_swap: bool = my_turn and engine.can_swap_with_teammate(my_id)
		_swap_btn.visible = (not is_local_ghost)
		_swap_btn.text = tr("Cancel Swap") if (swap_mode and can_swap) else tr("Swap Ally")
		_apply_swap_btn_style(swap_mode and can_swap, can_swap)

		_mate_cards_box.modulate = Color.WHITE if (swap_mode and can_swap) else Color(0.82, 0.86, 0.92, 0.78)
		UiUtils.clear_children(_mate_cards_box)
		if mate_hand.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = tr("No cards")
			empty_lbl.add_theme_font_size_override("font_size", 16)
			empty_lbl.add_theme_color_override("font_color", Color(0.66, 0.72, 0.82))
			_mate_cards_box.add_child(empty_lbl)
		else:
			for c in mate_hand:
				var btn := Button.new()
				btn.custom_minimum_size = MATE_CARD_SIZE
				btn.focus_mode = Control.FOCUS_NONE
				UiUtils.apply_empty_button_style(btn, _empty_btn_sb)
				var cv := CardVisualFactory.create_card_visual(c, MATE_CARD_SIZE, 16)
				cv.size = MATE_CARD_SIZE
				cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
				btn.add_child(cv)
				var clickable: bool = swap_mode and can_swap and (not c.is_trade_locked)
				btn.disabled = not clickable
				btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if clickable else Control.CURSOR_ARROW
				var is_sel_m: bool = swap_mode and (c.id == selected_mate_swap_cid)
				if is_sel_m:
					var mring := Panel.new()
					mring.position = Vector2(-3, -3)
					mring.size = MATE_CARD_SIZE + Vector2(6, 6)
					mring.mouse_filter = Control.MOUSE_FILTER_IGNORE
					var msb := StyleBoxFlat.new()
					msb.bg_color = Color(0.24, 0.94, 0.74, 0.16)
					msb.border_color = Color(0.32, 0.96, 0.78, 1.0)
					msb.set_border_width_all(4)
					msb.set_corner_radius_all(10)
					mring.add_theme_stylebox_override("panel", msb)
					btn.add_child(mring)
				btn.modulate = Color(1.12, 1.12, 1.12, 1.0) if is_sel_m else (Color(0.55, 0.55, 0.60, 0.75) if (swap_mode and c.is_trade_locked) else (Color(1.0, 1.0, 1.0, 1.0) if swap_mode else Color(0.92, 0.94, 0.98, 0.92)))
				if clickable:
					btn.pressed.connect(func() -> void: teammate_card_clicked.emit(c.id))
				_mate_cards_box.add_child(btn)

		var show_mate_craft: bool = (engine.settings != null and engine.settings.enable_super_craft)
		_mate_craft_box.visible = show_mate_craft
		if show_mate_craft:
			var mate_stack: Array = engine.player_craft_stacks.get(mate_id, [])
			var mate_sum: int = 0
			for mcc in mate_stack:
				mate_sum += int(mcc.weight)
			_mate_craft_lbl.text = tr("Craft (%d/3) | Sum: %d") % [mate_stack.size(), mate_sum]
			UiUtils.clear_children(_mate_craft_slots)
			var slot_sz := Vector2(42, 58)
			for slot_idx in range(3):
				if slot_idx < mate_stack.size():
					var cc: Card = mate_stack[slot_idx]
					var vis := CardVisualFactory.create_card_visual(cc, slot_sz, 15)
					vis.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
					_mate_craft_slots.add_child(vis)
				else:
					var empty_slot := Panel.new()
					empty_slot.custom_minimum_size = slot_sz
					empty_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					empty_slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
					var esb := StyleBoxFlat.new()
					esb.draw_center = false
					esb.border_color = Color(0.62, 0.44, 0.86, 0.55)
					esb.set_border_width_all(2)
					esb.set_corner_radius_all(6)
					empty_slot.add_theme_stylebox_override("panel", esb)
					_mate_craft_slots.add_child(empty_slot)

	_ghost_banner.visible = is_local_ghost and not engine.is_game_over
	if is_local_ghost:
		_ghost_lbl.text = tr("GHOST — take 1 market card (max 3) or Pass")
	elif swap_mode and selected_my_swap_cid != "" and selected_mate_swap_cid == "":
		pass
