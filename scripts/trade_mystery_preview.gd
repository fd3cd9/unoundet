class_name TradeMysteryPreview
extends VBoxContainer

const COLOR_CYCLE := [1, 2, 3, 4]
const NUMBER_POOL := [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]
const SPECIAL_POOL := [10, 11, 12, 13, 14] # Reverse, Block, Wild, +2, +4 (no supercards)
const SYMBOL_SWAP_SEC := 0.62
const COLOR_CYCLE_SPEED := 0.42

var _kind: String = "number"
var _is_purple: bool = false
var _color_t: float = 0.0
var _sym_timer: float = 0.0
var _last_weight: int = -1

var _fill_node: CanvasItem = null
var _center_lbl: Label = null
var _center_icon: TextureRect = null
var _kind_lbl: Label = null
var _title_rich: RichTextLabel = null

func _ready() -> void:
	CardVisualFactory._ensure_textures()
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 8)
	_build_preview()
	_pick_next_symbol()

func _build_preview() -> void:
	var hdr := Label.new()
	hdr.text = "Incoming"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 19)
	hdr.add_theme_color_override("font_color", Color(0.80, 0.85, 0.94))
	add_child(hdr)

	var card_root := Control.new()
	card_root.custom_minimum_size = Vector2(120, 168) # Strict 5:7 ratio
	card_root.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	card_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card_root)

	if CardVisualFactory.tex_border != null:
		var border_rect := TextureRect.new()
		border_rect.texture = CardVisualFactory.tex_border
		border_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		border_rect.stretch_mode = TextureRect.STRETCH_SCALE
		border_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		border_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_root.add_child(border_rect)
	else:
		var border_panel := Panel.new()
		var bsb := StyleBoxFlat.new()
		bsb.draw_center = false
		bsb.border_color = Color(1.0, 1.0, 1.0, 0.35)
		bsb.set_border_width_all(2)
		bsb.set_corner_radius_all(8)
		border_panel.add_theme_stylebox_override("panel", bsb)
		border_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		border_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_root.add_child(border_panel)

	if CardVisualFactory.tex_fill != null:
		var fill_rect := TextureRect.new()
		fill_rect.texture = CardVisualFactory.tex_fill
		fill_rect.modulate = CardVisualFactory.get_card_color(1)
		fill_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fill_rect.stretch_mode = TextureRect.STRETCH_SCALE
		fill_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_root.add_child(fill_rect)
		_fill_node = fill_rect
	else:
		var bg := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.WHITE
		sb.set_corner_radius_all(8)
		bg.add_theme_stylebox_override("panel", sb)
		bg.modulate = CardVisualFactory.get_card_color(1)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_root.add_child(bg)
		_fill_node = bg

	_center_icon = TextureRect.new()
	_center_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_center_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_center_icon.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center_icon.offset_left = 8.0
	_center_icon.offset_top = 10.0
	_center_icon.offset_right = -8.0
	_center_icon.offset_bottom = -10.0
	_center_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_icon.visible = false
	card_root.add_child(_center_icon)

	_center_lbl = Label.new()
	_center_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_center_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_center_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	_center_lbl.add_theme_font_size_override("font_size", 32)
	_center_lbl.add_theme_color_override("font_color", Color.WHITE)
	_center_lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.82))
	_center_lbl.add_theme_constant_override("shadow_offset_x", 1)
	_center_lbl.add_theme_constant_override("shadow_offset_y", 2)
	_center_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_root.add_child(_center_lbl)

	_kind_lbl = Label.new()
	_kind_lbl.text = "Number card"
	_kind_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kind_lbl.add_theme_font_size_override("font_size", 20)
	_kind_lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.45))
	add_child(_kind_lbl)

func set_card_kind(kind: String, is_purple: bool = false) -> void:
	var norm: String = "number" if is_purple else ("special" if kind == "special" else "number")
	var changed: bool = (norm != _kind) or (is_purple != _is_purple)
	_kind = norm
	_is_purple = is_purple
	if _kind_lbl != null:
		if _is_purple:
			_kind_lbl.text = "Purple card"
			_kind_lbl.add_theme_color_override("font_color", Color(0.82, 0.56, 1.0))
		else:
			_kind_lbl.text = "Special card" if _kind == "special" else "Number card"
			_kind_lbl.add_theme_color_override("font_color", Color(0.98, 0.90, 0.45))
	if _fill_node != null and _is_purple:
		_fill_node.modulate = CardVisualFactory.get_card_color(5)
	if changed or _last_weight < 0:
		_last_weight = -1
		_sym_timer = 0.0
		_pick_next_symbol()

func set_incoming_title(sender_name: String, kind: String, is_purple: bool) -> void:
	if _title_rich == null:
		return
	var safe_sender: String = sender_name.replace("[", "[lb]")
	if is_purple:
		_title_rich.text = "%s offers you a [color=#c98bff][b]purple[/b][/color] card! Pick a card to swap:" % safe_sender
	else:
		var kind_txt: String = "Special card" if kind == "special" else "Number card"
		_title_rich.text = "%s offers you a %s! Pick a card to swap:" % [safe_sender, kind_txt]

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return

	if _is_purple:
		if _fill_node != null:
			_fill_node.modulate = CardVisualFactory.get_card_color(5)
	else:
		# Smooth uniform color cross-fade across the 4 UNO colors (no spatial gradient)
		_color_t = fmod(_color_t + delta * COLOR_CYCLE_SPEED, float(COLOR_CYCLE.size()))
		var idx_a: int = int(floor(_color_t)) % COLOR_CYCLE.size()
		var idx_b: int = (idx_a + 1) % COLOR_CYCLE.size()
		var frac: float = _color_t - floor(_color_t)
		var col_a: Color = CardVisualFactory.get_card_color(COLOR_CYCLE[idx_a])
		var col_b: Color = CardVisualFactory.get_card_color(COLOR_CYCLE[idx_b])
		if _fill_node != null:
			_fill_node.modulate = col_a.lerp(col_b, frac)

	_sym_timer += delta
	if _sym_timer >= SYMBOL_SWAP_SEC:
		_sym_timer -= SYMBOL_SWAP_SEC
		_pick_next_symbol()

func _pick_next_symbol() -> void:
	var pool: Array = SPECIAL_POOL if _kind == "special" else NUMBER_POOL
	var chosen_w: int = int(pool[randi() % pool.size()])
	if pool.size() > 1 and chosen_w == _last_weight:
		var fallback_idx: int = (pool.find(chosen_w) + 1 + randi() % (pool.size() - 1)) % pool.size()
		chosen_w = int(pool[fallback_idx])
	_last_weight = chosen_w
	_apply_symbol(chosen_w)

func _apply_symbol(w: int) -> void:
	if _center_lbl == null or _center_icon == null:
		return
	if w == 10 and CardVisualFactory.tex_icon_reverse != null:
		_center_lbl.visible = false
		_center_icon.texture = CardVisualFactory.tex_icon_reverse
		var rsz: Vector2 = CardVisualFactory.tex_icon_reverse.get_size()
		if rsz.x > 0.0 and rsz.y > rsz.x * 1.15:
			_center_icon.stretch_mode = TextureRect.STRETCH_SCALE
			_center_icon.offset_left = 0.0
			_center_icon.offset_top = 0.0
			_center_icon.offset_right = 0.0
			_center_icon.offset_bottom = 0.0
		else:
			_center_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_center_icon.offset_left = 5.0
			_center_icon.offset_top = 10.0
			_center_icon.offset_right = -5.0
			_center_icon.offset_bottom = -10.0
		_center_icon.visible = true
		return
	if w == 11 and CardVisualFactory.tex_icon_block != null:
		_center_lbl.visible = false
		_center_icon.texture = CardVisualFactory.tex_icon_block
		var bsz: Vector2 = CardVisualFactory.tex_icon_block.get_size()
		if bsz.x > 0.0 and bsz.y > bsz.x * 1.15:
			_center_icon.stretch_mode = TextureRect.STRETCH_SCALE
			_center_icon.offset_left = 0.0
			_center_icon.offset_top = 0.0
			_center_icon.offset_right = 0.0
			_center_icon.offset_bottom = 0.0
		else:
			_center_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_center_icon.offset_left = 5.0
			_center_icon.offset_top = 10.0
			_center_icon.offset_right = -5.0
			_center_icon.offset_bottom = -10.0
		_center_icon.visible = true
		return

	_center_icon.visible = false
	_center_lbl.visible = true
	match w:
		0, 1, 2, 3, 4, 5, 6, 7, 8, 9:
			_center_lbl.text = str(w)
			_center_lbl.add_theme_font_size_override("font_size", 36)
		10:
			_center_lbl.text = "Rev"
			_center_lbl.add_theme_font_size_override("font_size", 26)
		11:
			_center_lbl.text = "Block"
			_center_lbl.add_theme_font_size_override("font_size", 24)
		12:
			_center_lbl.text = "Wild"
			_center_lbl.add_theme_font_size_override("font_size", 26)
		13:
			_center_lbl.text = "+2"
			_center_lbl.add_theme_font_size_override("font_size", 34)
		14:
			_center_lbl.text = "+4"
			_center_lbl.add_theme_font_size_override("font_size", 34)

static func attach_to_incoming_panel(incoming_panel: PanelContainer) -> TradeMysteryPreview:
	if incoming_panel == null:
		return null
	var vbox := incoming_panel.get_node_or_null("Margin/VBox")
	var cards_scroll := incoming_panel.get_node_or_null("Margin/VBox/CardsScroll")
	if vbox == null or cards_scroll == null:
		return null

	var rich_title := RichTextLabel.new()
	rich_title.bbcode_enabled = true
	rich_title.fit_content = true
	rich_title.scroll_active = false
	rich_title.selection_enabled = false
	rich_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rich_title.add_theme_font_size_override("normal_font_size", 30)
	rich_title.add_theme_font_size_override("bold_font_size", 30)
	rich_title.add_theme_color_override("default_color", Color.WHITE)
	var orig_title := incoming_panel.get_node_or_null("Margin/VBox/TitleLabel")
	if orig_title is Control:
		var title_idx: int = orig_title.get_index()
		orig_title.visible = false
		vbox.add_child(rich_title)
		vbox.move_child(rich_title, title_idx)
	else:
		vbox.add_child(rich_title)
		vbox.move_child(rich_title, 0)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	var scroll_idx: int = cards_scroll.get_index()
	vbox.remove_child(cards_scroll)

	var preview_box := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.16, 0.90)
	sb.border_color = Color(0.42, 0.48, 0.65, 0.70)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	preview_box.add_theme_stylebox_override("panel", sb)

	var pm := MarginContainer.new()
	pm.add_theme_constant_override("margin_left", 14)
	pm.add_theme_constant_override("margin_right", 14)
	pm.add_theme_constant_override("margin_top", 10)
	pm.add_theme_constant_override("margin_bottom", 10)
	preview_box.add_child(pm)

	var preview := TradeMysteryPreview.new()
	preview._title_rich = rich_title
	pm.add_child(preview)
	row.add_child(preview_box)

	cards_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_scroll.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cards_scroll)

	vbox.add_child(row)
	vbox.move_child(row, scroll_idx)
	return preview
