class_name SuperCraftUi
extends Control

signal craft_chosen(super_weight: int)
signal change_hands_confirmed(card_id: String, target_id: int)
signal plus8_target_confirmed(card_id: String, chosen_color: int, target_id: int)

var _craft_panel: PanelContainer = null
var _craft_header_lbl: Label = null
var _craft_slots_box: HBoxContainer = null

var _craft_choice_panel: PanelContainer = null
var _craft_choice_title: Label = null
var _craft_choice_cards_box: HBoxContainer = null

var _change_hands_panel: PanelContainer = null
var _target_title_lbl: Label = null
var _target_desc_lbl: Label = null
var _change_hands_targets_box: VBoxContainer = null
var _change_hands_confirm_btn: Button = null

var _target_picker_mode: String = "change_hands"
var _pending_change_card_id: String = ""
var _pending_plus8_color: int = 1
var _selected_change_target_id: int = 0

func _ready() -> void:
	position = Vector2.ZERO
	size = Vector2(1920, 1080)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()

func _build_ui() -> void:
	# 1. Local Player Personal Craft Stack (sits below Trade modals z=20/25 and ColorPicker z=20)
	_craft_panel = PanelContainer.new()
	_craft_panel.visible = false
	_craft_panel.z_index = 2
	_craft_panel.offset_left = 260.0
	_craft_panel.offset_top = 566.0
	_craft_panel.offset_right = 690.0
	_craft_panel.offset_bottom = 724.0
	_apply_craft_panel_style(false)
	add_child(_craft_panel)

	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 14)
	cm.add_theme_constant_override("margin_right", 14)
	cm.add_theme_constant_override("margin_top", 10)
	cm.add_theme_constant_override("margin_bottom", 10)
	_craft_panel.add_child(cm)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	cm.add_child(cv)

	_craft_header_lbl = Label.new()
	_craft_header_lbl.text = "Craft (0/3) | Sum: 0"
	_craft_header_lbl.add_theme_font_size_override("font_size", 21)
	_craft_header_lbl.add_theme_color_override("font_color", Color(0.92, 0.84, 1.0))
	cv.add_child(_craft_header_lbl)

	var content_row := HBoxContainer.new()
	content_row.add_theme_constant_override("separation", 16)
	cv.add_child(content_row)

	_craft_slots_box = HBoxContainer.new()
	_craft_slots_box.add_theme_constant_override("separation", 10)
	content_row.add_child(_craft_slots_box)

	var tier_hint := Label.new()
	tier_hint.text = "<12: Change Hands\n12-20: Color Stack\n21+: +8 Wild"
	tier_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tier_hint.add_theme_font_size_override("font_size", 16)
	tier_hint.add_theme_color_override("font_color", Color(0.76, 0.80, 0.90))
	content_row.add_child(tier_hint)

	# 2. Supercard Choice Modal (when Craft reaches 3/3)
	_craft_choice_panel = PanelContainer.new()
	_craft_choice_panel.visible = false
	_craft_choice_panel.z_index = 26
	_craft_choice_panel.offset_left = 420.0
	_craft_choice_panel.offset_top = 210.0
	_craft_choice_panel.offset_right = 1500.0
	_craft_choice_panel.offset_bottom = 820.0
	_craft_choice_panel.add_theme_stylebox_override("panel", _make_modal_style(Color(0.46, 0.24, 0.72, 0.98)))
	add_child(_craft_choice_panel)

	var ccm := MarginContainer.new()
	ccm.add_theme_constant_override("margin_left", 32)
	ccm.add_theme_constant_override("margin_right", 32)
	ccm.add_theme_constant_override("margin_top", 26)
	ccm.add_theme_constant_override("margin_bottom", 26)
	_craft_choice_panel.add_child(ccm)

	var ccv := VBoxContainer.new()
	ccv.add_theme_constant_override("separation", 20)
	ccm.add_child(ccv)

	_craft_choice_title = Label.new()
	_craft_choice_title.text = "Craft Complete! Choose your Supercard"
	_craft_choice_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_craft_choice_title.add_theme_font_size_override("font_size", 32)
	_craft_choice_title.add_theme_color_override("font_color", Color(0.96, 0.90, 1.0))
	ccv.add_child(_craft_choice_title)

	var sub_lbl := Label.new()
	sub_lbl.text = "Lower tiers remain unlocked. Select one supercard to add to your hand:"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 21)
	sub_lbl.add_theme_color_override("font_color", Color(0.78, 0.82, 0.92))
	ccv.add_child(sub_lbl)

	_craft_choice_cards_box = HBoxContainer.new()
	_craft_choice_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_craft_choice_cards_box.add_theme_constant_override("separation", 28)
	_craft_choice_cards_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ccv.add_child(_craft_choice_cards_box)

	# 3. Change Hands Opponent Selection Modal
	_change_hands_panel = PanelContainer.new()
	_change_hands_panel.visible = false
	_change_hands_panel.z_index = 24
	_change_hands_panel.offset_left = 560.0
	_change_hands_panel.offset_top = 240.0
	_change_hands_panel.offset_right = 1360.0
	_change_hands_panel.offset_bottom = 780.0
	_change_hands_panel.add_theme_stylebox_override("panel", _make_modal_style(Color(0.28, 0.56, 0.95, 0.98)))
	add_child(_change_hands_panel)

	var chm := MarginContainer.new()
	chm.add_theme_constant_override("margin_left", 32)
	chm.add_theme_constant_override("margin_right", 32)
	chm.add_theme_constant_override("margin_top", 26)
	chm.add_theme_constant_override("margin_bottom", 26)
	_change_hands_panel.add_child(chm)

	var chv := VBoxContainer.new()
	chv.add_theme_constant_override("separation", 18)
	chm.add_child(chv)

	_target_title_lbl = Label.new()
	_target_title_lbl.text = "Change Hands — Choose Opponent"
	_target_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_title_lbl.add_theme_font_size_override("font_size", 32)
	chv.add_child(_target_title_lbl)

	_target_desc_lbl = Label.new()
	_target_desc_lbl.text = "Swap your entire hand with the selected opponent (table color stays unchanged)."
	_target_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_target_desc_lbl.add_theme_font_size_override("font_size", 20)
	_target_desc_lbl.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92))
	chv.add_child(_target_desc_lbl)

	var ch_scroll := ScrollContainer.new()
	ch_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ch_scroll.custom_minimum_size = Vector2(0, 220)
	chv.add_child(ch_scroll)

	_change_hands_targets_box = VBoxContainer.new()
	_change_hands_targets_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_change_hands_targets_box.add_theme_constant_override("separation", 12)
	ch_scroll.add_child(_change_hands_targets_box)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 18)
	chv.add_child(actions)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(180, 62)
	cancel_btn.add_theme_font_size_override("font_size", 24)
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.pressed.connect(close_change_hands)
	actions.add_child(cancel_btn)

	_change_hands_confirm_btn = Button.new()
	_change_hands_confirm_btn.text = "Confirm Swap"
	_change_hands_confirm_btn.custom_minimum_size = Vector2(230, 62)
	_change_hands_confirm_btn.add_theme_font_size_override("font_size", 24)
	_change_hands_confirm_btn.focus_mode = Control.FOCUS_NONE
	_change_hands_confirm_btn.pressed.connect(_on_change_hands_confirm)
	actions.add_child(_change_hands_confirm_btn)

func _make_modal_style(border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.17, 0.97)
	sb.border_color = border_col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	return sb

func _apply_craft_panel_style(highlighted: bool) -> void:
	if _craft_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.19, 0.11, 0.30, 0.94) if highlighted else Color(0.12, 0.11, 0.19, 0.88)
	sb.border_color = Color(0.95, 0.78, 0.25, 1.0) if highlighted else Color(0.48, 0.28, 0.76, 0.80)
	sb.set_border_width_all(3 if highlighted else 2)
	sb.set_corner_radius_all(12)
	_craft_panel.add_theme_stylebox_override("panel", sb)

func _clear_children(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

func sync_state(engine: GameEngine, my_id: int, can_act: bool) -> void:
	if _craft_panel == null:
		return
	if engine == null or engine.settings == null or not engine.settings.enable_super_craft:
		_craft_panel.visible = false
		_craft_choice_panel.visible = false
		_change_hands_panel.visible = false
		return

	_craft_panel.visible = true
	var stack: Array = engine.player_craft_stacks.get(my_id, [])
	var craft_sum: int = 0
	for c in stack:
		craft_sum += int(c.weight)

	var my_craft_pending: bool = (
		not engine.is_game_over
		and can_act
		and not engine.pending_craft_choice.is_empty()
		and int(engine.pending_craft_choice.get("player_id", 0)) == my_id
	)
	_apply_craft_panel_style(my_craft_pending)
	_craft_header_lbl.text = "Craft (%d/3) | Sum: %d" % [stack.size(), craft_sum]

	_clear_children(_craft_slots_box)
	for slot_idx in range(3):
		if slot_idx < stack.size():
			var cc: Card = stack[slot_idx]
			var vis := CardVisualFactory.create_card_visual(cc, Vector2(60, 84), 22)
			vis.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_craft_slots_box.add_child(vis)
		else:
			var empty_slot := Panel.new()
			empty_slot.custom_minimum_size = Vector2(60, 84)
			empty_slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var esb := StyleBoxFlat.new()
			esb.draw_center = false
			esb.border_color = Color(0.62, 0.44, 0.86, 0.55)
			esb.set_border_width_all(2)
			esb.set_corner_radius_all(8)
			empty_slot.add_theme_stylebox_override("panel", esb)
			_craft_slots_box.add_child(empty_slot)

	if my_craft_pending:
		_show_craft_choice_modal(engine.pending_craft_choice)
	else:
		_craft_choice_panel.visible = false

	if _change_hands_panel.visible:
		var cur: Dictionary = engine.get_current_player()
		var my_turn: bool = (not cur.is_empty() and int(cur.get("id", 0)) == my_id)
		var still_valid: bool = (
			can_act
			and my_turn
			and not engine.is_game_over
			and engine.pending_trade.is_empty()
			and engine.pending_craft_choice.is_empty()
			and engine.get_card_by_id(my_id, _pending_change_card_id) != null
		)
		if not still_valid:
			close_change_hands()

func _show_craft_choice_modal(choice_dict: Dictionary) -> void:
	var craft_sum: int = int(choice_dict.get("sum", 0))
	var unlocked_options: Array = choice_dict.get("options", [])
	_craft_choice_title.text = "Craft Complete! Sum = %d — Choose Supercard" % craft_sum
	_clear_children(_craft_choice_cards_box)

	var defs := [
		{
			"weight": 15,
			"name": "Change Hands",
			"req": "Any Sum (<12+)",
			"desc": "Swap hands with\nan opponent"
		},
		{
			"weight": 16,
			"name": "Color Stack",
			"req": "Requires Sum >= 12",
			"desc": "Dump all cards of\nchosen color"
		},
		{
			"weight": 17,
			"name": "+8 Wild",
			"req": "Requires Sum >= 21",
			"desc": "Pick color, +8 &\nchoose target player"
		}
	]

	for d in defs:
		var w: int = int(d["weight"])
		var is_unlocked: bool = (w in unlocked_options)

		var col_box := VBoxContainer.new()
		col_box.add_theme_constant_override("separation", 10)
		col_box.alignment = BoxContainer.ALIGNMENT_CENTER

		var preview_card := Card.new(0, w)
		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(180, 252)
		card_btn.focus_mode = Control.FOCUS_NONE
		card_btn.disabled = not is_unlocked
		card_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if is_unlocked else Control.CURSOR_ARROW

		var bsb := StyleBoxFlat.new()
		bsb.bg_color = Color(0.18, 0.14, 0.28, 1.0) if is_unlocked else Color(0.12, 0.12, 0.15, 0.75)
		bsb.border_color = Color(0.95, 0.80, 0.25, 1.0) if is_unlocked else Color(0.30, 0.30, 0.36, 0.7)
		bsb.set_border_width_all(3 if is_unlocked else 1)
		bsb.set_corner_radius_all(12)
		card_btn.add_theme_stylebox_override("normal", bsb)
		card_btn.add_theme_stylebox_override("hover", bsb)
		card_btn.add_theme_stylebox_override("pressed", bsb)
		card_btn.add_theme_stylebox_override("disabled", bsb)

		var vis := CardVisualFactory.create_card_visual(preview_card, Vector2(150, 210), 32)
		vis.set_anchors_preset(Control.PRESET_CENTER)
		vis.offset_left = -75.0
		vis.offset_top = -105.0
		vis.offset_right = 75.0
		vis.offset_bottom = 105.0
		vis.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_btn.add_child(vis)

		if not is_unlocked:
			card_btn.modulate = Color(0.55, 0.55, 0.60, 0.65)
		else:
			card_btn.pressed.connect(_on_craft_option_clicked.bind(w))

		col_box.add_child(card_btn)

		var info_lbl := Label.new()
		info_lbl.text = "%s\n%s" % [d["desc"], "Unlocked" if is_unlocked else d["req"]]
		info_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		info_lbl.add_theme_font_size_override("font_size", 18)
		info_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 0.85) if is_unlocked else Color(0.75, 0.55, 0.55))
		col_box.add_child(info_lbl)

		_craft_choice_cards_box.add_child(col_box)

	_craft_choice_panel.visible = true

func _on_craft_option_clicked(super_weight: int) -> void:
	_craft_choice_panel.visible = false
	craft_chosen.emit(super_weight)

func open_change_hands(engine: GameEngine, my_id: int, card_id: String) -> void:
	_open_target_picker(engine, my_id, card_id, "change_hands", 1)

func open_plus8_target(engine: GameEngine, my_id: int, card_id: String, chosen_color: int) -> void:
	_open_target_picker(engine, my_id, card_id, "plus8", chosen_color)

func _open_target_picker(engine: GameEngine, my_id: int, card_id: String, mode: String, chosen_color: int) -> void:
	if engine == null:
		return
	_target_picker_mode = mode
	_pending_change_card_id = card_id
	_pending_plus8_color = chosen_color
	_selected_change_target_id = 0
	_clear_children(_change_hands_targets_box)

	if _target_picker_mode == "plus8":
		_change_hands_panel.add_theme_stylebox_override("panel", _make_modal_style(Color(0.88, 0.34, 0.92, 0.98)))
		_target_title_lbl.text = "+8 Wild — Choose Target"
		_target_desc_lbl.text = "Choose which opponent receives the +8 penalty (next turn moves to them)."
		_change_hands_confirm_btn.text = "Send +8"
	else:
		_change_hands_panel.add_theme_stylebox_override("panel", _make_modal_style(Color(0.28, 0.56, 0.95, 0.98)))
		_target_title_lbl.text = "Change Hands — Choose Opponent"
		_target_desc_lbl.text = "Swap your entire hand with the selected opponent (table color stays unchanged)."
		_change_hands_confirm_btn.text = "Confirm Swap"

	for p in engine.players:
		var pid: int = int(p.get("id", 0))
		if pid == my_id or int(p.get("finished_rank", 0)) > 0:
			continue
		if _selected_change_target_id == 0:
			_selected_change_target_id = pid
		var btn := Button.new()
		btn.text = "%s  —  %d cards" % [str(p.get("name", "Player")), p.get("hand", []).size()]
		btn.custom_minimum_size = Vector2(0, 62)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 24)
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.set_meta("target_id", pid)
		btn.pressed.connect(_on_change_target_clicked.bind(pid))
		_change_hands_targets_box.add_child(btn)

	_refresh_change_hands_selection()
	_change_hands_confirm_btn.disabled = (_selected_change_target_id == 0)
	_change_hands_panel.visible = true

func close_change_hands() -> void:
	if _change_hands_panel != null:
		_change_hands_panel.visible = false
	_pending_change_card_id = ""
	_selected_change_target_id = 0
	_pending_plus8_color = 1

func _on_change_target_clicked(target_id: int) -> void:
	_selected_change_target_id = target_id
	_refresh_change_hands_selection()

func _refresh_change_hands_selection() -> void:
	if _change_hands_targets_box == null:
		return
	for child in _change_hands_targets_box.get_children():
		if child is Button:
			var tid: int = int(child.get_meta("target_id", 0))
			var selected: bool = (tid == _selected_change_target_id)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.16, 0.42, 0.85, 1.0) if selected else Color(0.16, 0.18, 0.24, 1.0)
			sb.border_color = Color(0.95, 0.85, 0.30, 1.0) if selected else Color(0.34, 0.38, 0.48, 1.0)
			sb.set_border_width_all(4 if selected else 2)
			sb.set_corner_radius_all(10)
			child.add_theme_stylebox_override("normal", sb)
			child.add_theme_stylebox_override("hover", sb)
			child.add_theme_stylebox_override("pressed", sb)

func _on_change_hands_confirm() -> void:
	var mode: String = _target_picker_mode
	var cid: String = _pending_change_card_id
	var clr: int = _pending_plus8_color
	var tid: int = _selected_change_target_id
	close_change_hands()
	if cid != "" and tid > 0:
		if mode == "plus8":
			plus8_target_confirmed.emit(cid, clr, tid)
		else:
			change_hands_confirmed.emit(cid, tid)
