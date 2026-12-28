class_name TradeResultPanel
extends PanelContainer

signal return_trade_pressed()

const TARGET_X := 1586.0
const TARGET_Y := 742.0
const HIDDEN_Y := 1096.0
const PANEL_W := 308.0
const PANEL_H := 314.0
const HAND_RIGHT_DEFAULT := 1894.0
const HAND_RIGHT_SHRUNK := 1566.0

class _CrossOutOverlay:
	extends Control

	var progress: float = 0.0:
		set(v):
			progress = clampf(v, 0.0, 1.0)
			queue_redraw()

	func _draw() -> void:
		if progress <= 0.01:
			return
		var pad_x: float = 12.0
		var pad_y: float = 8.0
		var w: float = maxf(10.0, size.x - pad_x * 2.0)
		var h: float = maxf(10.0, size.y - pad_y * 2.0)
		var p1_a := Vector2(pad_x, pad_y)
		var p1_b := Vector2(pad_x + w, pad_y + h)
		var p2_a := Vector2(pad_x + w, pad_y)
		var p2_b := Vector2(pad_x, pad_y + h)

		var t1: float = clampf(progress * 2.0, 0.0, 1.0)
		var t2: float = clampf((progress - 0.35) * 1.54, 0.0, 1.0)

		if t1 > 0.0:
			var cur1: Vector2 = p1_a.lerp(p1_b, t1)
			draw_line(p1_a, cur1, Color(0.05, 0.04, 0.06, 0.85), 9.0, true)
			draw_line(p1_a, cur1, Color(0.98, 0.30, 0.32, 0.96), 5.0, true)
		if t2 > 0.0:
			var cur2: Vector2 = p2_a.lerp(p2_b, t2)
			draw_line(p2_a, cur2, Color(0.05, 0.04, 0.06, 0.85), 9.0, true)
			draw_line(p2_a, cur2, Color(0.98, 0.30, 0.32, 0.96), 5.0, true)

var _hand_scroll: ScrollContainer = null
var _title_lbl: Label = null
var _swap_row: HBoxContainer = null
var _from_holder: CenterContainer = null
var _to_holder: CenterContainer = null
var _arrow_lbl: Label = null
var _cross_overlay: _CrossOutOverlay = null
var _returned_stamp: PanelContainer = null
var _return_btn: Button = null
var _btn_badge: TradeTokenBadge = null
var _btn_lbl: Label = null

var _sb_normal: StyleBoxFlat = null
var _sb_returned: StyleBoxFlat = null
var _btn_sb_active: StyleBoxFlat = null
var _btn_sb_hover: StyleBoxFlat = null
var _btn_sb_disabled: StyleBoxFlat = null

var _slide_tween: Tween = null
var _hand_tween: Tween = null
var _cross_tween: Tween = null
var _is_shown: bool = false
var _last_trade_sig: String = ""
var _last_returned: bool = false

func _init(hand_scroll: ScrollContainer = null) -> void:
	_hand_scroll = hand_scroll
	visible = false
	z_index = 8
	position = Vector2(TARGET_X, HIDDEN_Y)
	custom_minimum_size = Vector2(PANEL_W, PANEL_H)
	size = Vector2(PANEL_W, PANEL_H)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_init_styles()
	_build_ui()

func _init_styles() -> void:
	_sb_normal = StyleBoxFlat.new()
	_sb_normal.bg_color = Color(0.08, 0.10, 0.15, 0.95)
	_sb_normal.border_color = Color(0.36, 0.62, 0.92, 0.90)
	_sb_normal.set_border_width_all(2)
	_sb_normal.set_corner_radius_all(14)
	_sb_normal.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_sb_normal.shadow_size = 10
	_sb_normal.shadow_offset = Vector2(0, 4)

	_sb_returned = StyleBoxFlat.new()
	_sb_returned.bg_color = Color(0.11, 0.08, 0.11, 0.95)
	_sb_returned.border_color = Color(0.86, 0.34, 0.38, 0.88)
	_sb_returned.set_border_width_all(2)
	_sb_returned.set_corner_radius_all(14)
	_sb_returned.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	_sb_returned.shadow_size = 10
	_sb_returned.shadow_offset = Vector2(0, 4)

	_btn_sb_active = StyleBoxFlat.new()
	_btn_sb_active.bg_color = Color(0.11, 0.25, 0.42, 0.96)
	_btn_sb_active.border_color = Color(0.45, 0.78, 1.0, 0.95)
	_btn_sb_active.set_border_width_all(2)
	_btn_sb_active.set_corner_radius_all(10)

	_btn_sb_hover = StyleBoxFlat.new()
	_btn_sb_hover.bg_color = Color(0.16, 0.35, 0.58, 0.98)
	_btn_sb_hover.border_color = Color(0.70, 0.92, 1.0, 1.0)
	_btn_sb_hover.set_border_width_all(2)
	_btn_sb_hover.set_corner_radius_all(10)

	_btn_sb_disabled = StyleBoxFlat.new()
	_btn_sb_disabled.bg_color = Color(0.13, 0.15, 0.20, 0.78)
	_btn_sb_disabled.border_color = Color(0.30, 0.34, 0.42, 0.65)
	_btn_sb_disabled.set_border_width_all(2)
	_btn_sb_disabled.set_corner_radius_all(10)

	add_theme_stylebox_override("panel", _sb_normal)

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.text = tr("Blind Trade")
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.clip_text = true
	_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title_lbl.add_theme_font_size_override("font_size", 19)
	_title_lbl.add_theme_color_override("font_color", Color(0.86, 0.92, 1.0))
	vbox.add_child(_title_lbl)

	var swap_stage := Control.new()
	swap_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	swap_stage.custom_minimum_size = Vector2(276, 152)
	swap_stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(swap_stage)

	_swap_row = HBoxContainer.new()
	_swap_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_swap_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_swap_row.add_theme_constant_override("separation", 10)
	_swap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swap_stage.add_child(_swap_row)

	var from_col := VBoxContainer.new()
	from_col.alignment = BoxContainer.ALIGNMENT_CENTER
	from_col.add_theme_constant_override("separation", 4)
	from_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swap_row.add_child(from_col)

	var gave_lbl := Label.new()
	gave_lbl.text = tr("Gave")
	gave_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gave_lbl.add_theme_font_size_override("font_size", 14)
	gave_lbl.add_theme_color_override("font_color", Color(0.72, 0.78, 0.88))
	from_col.add_child(gave_lbl)

	_from_holder = CenterContainer.new()
	_from_holder.custom_minimum_size = Vector2(86, 120)
	_from_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	from_col.add_child(_from_holder)

	_arrow_lbl = Label.new()
	_arrow_lbl.text = "->"
	_arrow_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_arrow_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_arrow_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_arrow_lbl.add_theme_font_size_override("font_size", 28)
	_arrow_lbl.add_theme_color_override("font_color", Color(0.55, 0.85, 1.0))
	_swap_row.add_child(_arrow_lbl)

	var to_col := VBoxContainer.new()
	to_col.alignment = BoxContainer.ALIGNMENT_CENTER
	to_col.add_theme_constant_override("separation", 4)
	to_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swap_row.add_child(to_col)

	var got_lbl := Label.new()
	got_lbl.text = tr("Got")
	got_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	got_lbl.add_theme_font_size_override("font_size", 14)
	got_lbl.add_theme_color_override("font_color", Color(0.98, 0.88, 0.45))
	to_col.add_child(got_lbl)

	_to_holder = CenterContainer.new()
	_to_holder.custom_minimum_size = Vector2(86, 120)
	_to_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	to_col.add_child(_to_holder)

	_cross_overlay = _CrossOutOverlay.new()
	_cross_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cross_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swap_stage.add_child(_cross_overlay)

	_returned_stamp = PanelContainer.new()
	_returned_stamp.visible = false
	_returned_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_returned_stamp.set_anchors_preset(Control.PRESET_CENTER)
	_returned_stamp.offset_left = -66.0
	_returned_stamp.offset_top = -18.0
	_returned_stamp.offset_right = 66.0
	_returned_stamp.offset_bottom = 18.0
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.45, 0.09, 0.12, 0.94)
	rsb.border_color = Color(1.0, 0.45, 0.45, 0.95)
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(8)
	_returned_stamp.add_theme_stylebox_override("panel", rsb)
	var stamp_lbl := Label.new()
	stamp_lbl.text = tr("RETURNED")
	stamp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stamp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	stamp_lbl.add_theme_font_size_override("font_size", 17)
	stamp_lbl.add_theme_color_override("font_color", Color(1.0, 0.88, 0.88))
	_returned_stamp.add_child(stamp_lbl)
	swap_stage.add_child(_returned_stamp)

	_return_btn = Button.new()
	_return_btn.custom_minimum_size = Vector2(0, 56)
	_return_btn.focus_mode = Control.FOCUS_NONE
	_return_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_return_btn.pressed.connect(func(): return_trade_pressed.emit())
	vbox.add_child(_return_btn)

	var bhbox := HBoxContainer.new()
	bhbox.alignment = BoxContainer.ALIGNMENT_CENTER
	bhbox.add_theme_constant_override("separation", 8)
	bhbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	bhbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_return_btn.add_child(bhbox)

	_btn_badge = TradeTokenBadge.new(true, 0, Vector2(26, 26))
	_btn_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bhbox.add_child(_btn_badge)

	_btn_lbl = Label.new()
	_btn_lbl.text = tr("Return trade")
	_btn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_btn_lbl.add_theme_font_size_override("font_size", 20)
	_btn_lbl.add_theme_color_override("font_color", Color.WHITE)
	_btn_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bhbox.add_child(_btn_lbl)

func sync_state(engine: GameEngine, my_id: int, can_interact: bool) -> void:
	if engine == null or engine.is_game_over:
		_animate_hide()
		return

	var cur: Dictionary = engine.get_current_player()
	var my_turn: bool = (not cur.is_empty() and int(cur.get("id", 0)) == my_id)
	var lt: Dictionary = engine.last_completed_trade
	var should_show: bool = (
		can_interact
		and my_turn
		and not lt.is_empty()
		and int(lt.get("from_id", 0)) == my_id
	)
	if not should_show:
		_animate_hide()
		return

	var cf_id: String = str(lt.get("card_from_id", ""))
	var ct_id: String = str(lt.get("card_to_id", ""))
	var to_id: int = int(lt.get("to_id", 0))
	var returned: bool = bool(lt.get("returned", false))
	var sig: String = "%d|%d|%s|%s" % [my_id, to_id, cf_id, ct_id]

	if sig != _last_trade_sig:
		_last_trade_sig = sig
		_rebuild_cards(engine, lt, my_id, to_id, cf_id, ct_id)

	var target_name: String = str(lt.get("to_name", ""))
	if target_name == "":
		var tp: Dictionary = engine.find_player(to_id)
		target_name = str(tp.get("name", tr("Opponent"))) if not tp.is_empty() else tr("Opponent")
	_title_lbl.text = (tr("Returned: %s") % target_name) if returned else (tr("Swapped with %s") % target_name)

	_apply_returned_state(returned)

	var can_ret: bool = (not returned) and engine.can_return_trade(my_id)
	var has_tok: bool = int(engine.trade_tokens.get(my_id, 0)) >= 1
	var tok_cd: int = int(engine.trade_token_cooldowns.get(my_id, 0))
	_update_button_state(can_ret, returned, has_tok, tok_cd)
	_animate_show()

func _rebuild_cards(engine: GameEngine, lt: Dictionary, my_id: int, to_id: int, cf_id: String, ct_id: String) -> void:
	for holder in [_from_holder, _to_holder]:
		UiUtils.clear_children(holder)

	var c_from: Card = _resolve_card(engine, lt.get("card_from", null), to_id, my_id, cf_id)
	var c_to: Card = _resolve_card(engine, lt.get("card_to", null), my_id, to_id, ct_id)

	var vis_from := CardVisualFactory.create_card_visual(c_from, Vector2(86, 120), 20)
	_from_holder.add_child(vis_from)

	var vis_to := CardVisualFactory.create_card_visual(c_to, Vector2(86, 120), 20)
	_to_holder.add_child(vis_to)

func _resolve_card(engine: GameEngine, raw_dict: Variant, primary_pid: int, fallback_pid: int, cid: String) -> Card:
	if typeof(raw_dict) == TYPE_DICTIONARY and not (raw_dict as Dictionary).is_empty():
		var d: Dictionary = (raw_dict as Dictionary).duplicate()
		d["is_trade_locked"] = false
		return Card.from_dict(d)
	var found: Card = engine.get_card_by_id(primary_pid, cid)
	if found == null:
		found = engine.get_card_by_id(fallback_pid, cid)
	if found != null:
		return Card.new(found.clr, found.weight, found.id, false, found.played_by)
	return Card.new(0, 0, "hidden", false)

func _apply_returned_state(returned: bool) -> void:
	add_theme_stylebox_override("panel", _sb_returned if returned else _sb_normal)
	_returned_stamp.visible = returned
	if returned:
		_swap_row.modulate = Color(0.68, 0.68, 0.74, 0.78)
		if not _last_returned:
			if _cross_tween != null:
				_cross_tween.kill()
			_cross_overlay.progress = 0.0
			_cross_tween = create_tween()
			_cross_tween.tween_property(_cross_overlay, "progress", 1.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			_cross_overlay.progress = 1.0
	else:
		_swap_row.modulate = Color.WHITE
		if _cross_tween != null:
			_cross_tween.kill()
			_cross_tween = null
		_cross_overlay.progress = 0.0
	_last_returned = returned

func _update_button_state(can_ret: bool, returned: bool, has_tok: bool, tok_cd: int) -> void:
	_return_btn.disabled = not can_ret
	_return_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if can_ret else Control.CURSOR_ARROW
	if can_ret:
		_return_btn.add_theme_stylebox_override("normal", _btn_sb_active)
		_return_btn.add_theme_stylebox_override("hover", _btn_sb_hover)
		_return_btn.add_theme_stylebox_override("pressed", _btn_sb_hover)
		_btn_badge.set_token_state(true, 0)
		_btn_lbl.text = tr("Return trade")
		_btn_lbl.add_theme_color_override("font_color", Color.WHITE)
	else:
		_return_btn.add_theme_stylebox_override("normal", _btn_sb_disabled)
		_return_btn.add_theme_stylebox_override("hover", _btn_sb_disabled)
		_return_btn.add_theme_stylebox_override("pressed", _btn_sb_disabled)
		_return_btn.add_theme_stylebox_override("disabled", _btn_sb_disabled)
		_btn_badge.set_token_state(has_tok, tok_cd)
		if returned:
			_btn_lbl.text = tr("Returned")
			_btn_lbl.add_theme_color_override("font_color", Color(0.95, 0.62, 0.64))
		elif not has_tok and tok_cd > 0:
			_btn_lbl.text = tr("Cooldown: %dt") % tok_cd
			_btn_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84))
		else:
			_btn_lbl.text = tr("Return locked")
			_btn_lbl.add_theme_color_override("font_color", Color(0.68, 0.74, 0.84))

func _animate_show() -> void:
	if _is_shown:
		return
	_is_shown = true
	visible = true
	if _slide_tween != null:
		_slide_tween.kill()
	if position.y >= HIDDEN_Y - 2.0 or modulate.a < 0.1:
		position = Vector2(TARGET_X, HIDDEN_Y)
		modulate.a = 0.4
	_slide_tween = create_tween()
	_slide_tween.tween_property(self, "position:y", TARGET_Y, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_slide_tween.parallel().tween_property(self, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween_hand_right(HAND_RIGHT_SHRUNK)

func _animate_hide() -> void:
	if not _is_shown:
		return
	_is_shown = false
	_last_trade_sig = ""
	_last_returned = false
	if _slide_tween != null:
		_slide_tween.kill()
	_slide_tween = create_tween()
	_slide_tween.tween_property(self, "position:y", HIDDEN_Y, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_slide_tween.parallel().tween_property(self, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_slide_tween.finished.connect(func():
		if not _is_shown:
			visible = false
	)
	_tween_hand_right(HAND_RIGHT_DEFAULT)

func _tween_hand_right(target_right: float) -> void:
	if not is_instance_valid(_hand_scroll):
		return
	if _hand_tween != null:
		_hand_tween.kill()
	_hand_tween = _hand_scroll.create_tween()
	_hand_tween.tween_property(_hand_scroll, "offset_right", target_right, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
