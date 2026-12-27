class_name CardDropModal
extends PanelContainer

signal confirmed(card_id: String, discard_ids: Array)

var _pending_card_id: String = ""
var _max_discard: int = 3
var _selected_ids: Array[String] = []

var _title_lbl: Label = null
var _desc_lbl: Label = null
var _cards_box: HBoxContainer = null
var _confirm_btn: Button = null

func _ready() -> void:
	visible = false
	z_index = 25
	offset_left = 340.0
	offset_top = 230.0
	offset_right = 1580.0
	offset_bottom = 780.0

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.18, 0.97)
	sb.border_color = Color(0.42, 0.86, 1.0, 0.98)
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(14)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	sb.shadow_size = 18
	add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	_title_lbl = Label.new()
	_title_lbl.text = "Card Drop — Select Cards to Discard"
	_title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_lbl.add_theme_font_size_override("font_size", 30)
	_title_lbl.add_theme_color_override("font_color", Color(0.92, 0.97, 1.0))
	vbox.add_child(_title_lbl)

	_desc_lbl = Label.new()
	_desc_lbl.text = "Pick up to 3 cards to discard (at least 1 card must remain in your hand). Table color stays unchanged."
	_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_desc_lbl.add_theme_font_size_override("font_size", 19)
	_desc_lbl.add_theme_color_override("font_color", Color(0.76, 0.84, 0.94))
	vbox.add_child(_desc_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 250)
	vbox.add_child(scroll)

	_cards_box = HBoxContainer.new()
	_cards_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_box.add_theme_constant_override("separation", 14)
	scroll.add_child(_cards_box)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 16)
	vbox.add_child(actions)

	var cancel_btn := Button.new()
	cancel_btn.text = tr("Cancel")
	cancel_btn.custom_minimum_size = Vector2(160, 56)
	cancel_btn.add_theme_font_size_override("font_size", 22)
	cancel_btn.focus_mode = Control.FOCUS_NONE
	cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cancel_btn.pressed.connect(close_modal)
	actions.add_child(cancel_btn)

	_confirm_btn = Button.new()
	_confirm_btn.text = "Play Card Drop (0/3)"
	_confirm_btn.custom_minimum_size = Vector2(280, 56)
	_confirm_btn.add_theme_font_size_override("font_size", 22)
	_confirm_btn.focus_mode = Control.FOCUS_NONE
	_confirm_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	actions.add_child(_confirm_btn)

func open_for_card(engine: GameEngine, my_id: int, card_id: String) -> void:
	if engine == null:
		return
	var me: Dictionary = engine.find_player(my_id)
	if me.is_empty():
		return
	_pending_card_id = card_id
	_selected_ids.clear()

	var candidates: Array = []
	for c in me.get("hand", []):
		if c.id != card_id:
			candidates.append(c)

	_max_discard = mini(3, maxi(0, candidates.size() - 1))
	_title_lbl.text = tr("Card Drop — Discard up to %d") % _max_discard
	_desc_lbl.text = tr("Choose up to %d card(s) to discard (min 1 card remains in hand). Table color stays unchanged.") % _max_discard

	UiUtils.clear_children(_cards_box)
	for c in candidates:
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(150, 210)
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.set_meta("card_id", c.id)

		var cv := CardVisualFactory.create_interactive_card(c, Vector2(130, 182), 26, btn, 1.05, true)
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.offset_left = 10
		cv.offset_top = 10
		cv.offset_right = -10
		cv.offset_bottom = -10
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(cv)

		btn.pressed.connect(_on_card_toggled.bind(c.id))
		_cards_box.add_child(btn)

	_refresh_selection_ui()
	visible = true

func close_modal() -> void:
	visible = false
	_pending_card_id = ""
	_selected_ids.clear()

func _on_card_toggled(cid: String) -> void:
	var idx: int = _selected_ids.find(cid)
	if idx >= 0:
		_selected_ids.remove_at(idx)
	elif _selected_ids.size() < _max_discard:
		_selected_ids.append(cid)
	_refresh_selection_ui()

func _refresh_selection_ui() -> void:
	for child in _cards_box.get_children():
		if child is Button:
			var cid: String = str(child.get_meta("card_id", ""))
			var is_sel: bool = (cid in _selected_ids)
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.88, 0.28, 0.28, 0.96) if is_sel else Color(0.16, 0.19, 0.26, 0.96)
			sb.border_color = Color(1.0, 0.85, 0.30, 1.0) if is_sel else Color(0.36, 0.42, 0.54, 0.85)
			sb.set_border_width_all(4 if is_sel else 2)
			sb.set_corner_radius_all(10)
			child.add_theme_stylebox_override("normal", sb)
			child.add_theme_stylebox_override("hover", sb)
			child.add_theme_stylebox_override("pressed", sb)
			child.modulate = Color(1.08, 1.08, 1.08, 1.0) if is_sel else Color(0.88, 0.88, 0.92, 0.94)
	_confirm_btn.text = tr("Discard %d/%d & Play") % [_selected_ids.size(), _max_discard]

func _on_confirm_pressed() -> void:
	var cid: String = _pending_card_id
	var drops: Array = _selected_ids.duplicate()
	close_modal()
	if cid != "":
		confirmed.emit(cid, drops)
