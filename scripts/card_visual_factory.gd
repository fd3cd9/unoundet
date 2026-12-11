class_name CardVisualFactory
extends RefCounted

static var tex_border: Texture2D = null
static var tex_fill: Texture2D = null
static var tex_icon_block: Texture2D = null
static var tex_icon_reverse: Texture2D = null
static var tex_icon_tradelock: Texture2D = null
static var _initialized: bool = false

static func _ensure_textures() -> void:
	if _initialized:
		return
	_initialized = true
	if ResourceLoader.exists("res://assets/card_border.svg"):
		tex_border = load("res://assets/card_border.svg")
	if ResourceLoader.exists("res://assets/card_fill.svg"):
		tex_fill = load("res://assets/card_fill.svg")
	if ResourceLoader.exists("res://assets/card_icon_block.svg"):
		tex_icon_block = load("res://assets/card_icon_block.svg")
	if ResourceLoader.exists("res://assets/card_icon_reverse.svg"):
		tex_icon_reverse = load("res://assets/card_icon_reverse.svg")
	if ResourceLoader.exists("res://assets/card_icon_tradelock.svg"):
		tex_icon_tradelock = load("res://assets/card_icon_tradelock.svg")

static func get_card_color(clr: int) -> Color:
	match clr:
		1: return Color(0.82, 0.15, 0.15) # Red
		2: return Color(0.15, 0.38, 0.85) # Blue
		3: return Color(0.12, 0.62, 0.25) # Green
		4: return Color(0.85, 0.70, 0.08) # Yellow
		_: return Color(0.20, 0.22, 0.26) # Wild / Masked

static func create_card_visual(card: Card, min_size: Vector2, font_sz: int) -> Control:
	_ensure_textures()

	var root := Control.new()
	root.custom_minimum_size = min_size
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var card_col: Color = get_card_color(card.clr)

	# 1. Border Layer (Bottom: card_border.svg)
	if tex_border != null:
		var border_rect := TextureRect.new()
		border_rect.texture = tex_border
		border_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		border_rect.stretch_mode = TextureRect.STRETCH_SCALE
		border_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		border_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(border_rect)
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
		root.add_child(border_panel)

	# 2. Fill Layer (Top: card_fill.svg with color modulation)
	if tex_fill != null:
		var fill_rect := TextureRect.new()
		fill_rect.texture = tex_fill
		fill_rect.modulate = card_col
		fill_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fill_rect.stretch_mode = TextureRect.STRETCH_SCALE
		fill_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		fill_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(fill_rect)
	else:
		var bg := Panel.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = card_col
		sb.set_corner_radius_all(8)
		bg.add_theme_stylebox_override("panel", sb)
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg)

	# 3. Center Icon or Text Label
	var icon_placed: bool = false

	if card.weight == 10 and tex_icon_reverse != null:
		var rev_rect := TextureRect.new()
		rev_rect.texture = tex_icon_reverse
		rev_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rev_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var icon_sz: float = minf(min_size.x * 0.82, min_size.y * 0.72)
		rev_rect.custom_minimum_size = Vector2(icon_sz, icon_sz)
		rev_rect.set_anchors_preset(Control.PRESET_CENTER)
		rev_rect.offset_left = -icon_sz * 0.5
		rev_rect.offset_top = -icon_sz * 0.5
		rev_rect.offset_right = icon_sz * 0.5
		rev_rect.offset_bottom = icon_sz * 0.5
		rev_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(rev_rect)
		icon_placed = true
	elif card.weight == 11 and tex_icon_block != null:
		var blk_rect := TextureRect.new()
		blk_rect.texture = tex_icon_block
		blk_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		blk_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var icon_sz: float = minf(min_size.x * 0.82, min_size.y * 0.72)
		blk_rect.custom_minimum_size = Vector2(icon_sz, icon_sz)
		blk_rect.set_anchors_preset(Control.PRESET_CENTER)
		blk_rect.offset_left = -icon_sz * 0.5
		blk_rect.offset_top = -icon_sz * 0.5
		blk_rect.offset_right = icon_sz * 0.5
		blk_rect.offset_bottom = icon_sz * 0.5
		blk_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(blk_rect)
		icon_placed = true

	if not icon_placed:
		var label := Label.new()
		var txt: String = ""
		match card.weight:
			0, 1, 2, 3, 4, 5, 6, 7, 8, 9:
				txt = str(card.weight)
			10: txt = "Reverse"
			11: txt = "Block"
			12: txt = "Wild"
			13: txt = "+2"
			14: txt = "+4"
			_:
				txt = "?" if card.id == "hidden" else ""
		label.text = txt
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.add_theme_font_size_override("font_size", font_sz)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(label)

	# 4. Corner Mini-Value Badges (top-left & bottom-right for realistic playing cards)
	if card.weight >= 0 and card.weight <= 9 and min_size.x >= 70:
		var corner_font_sz: int = maxi(11, int(font_sz * 0.45))

		var tl := Label.new()
		tl.text = str(card.weight)
		tl.add_theme_font_size_override("font_size", corner_font_sz)
		tl.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
		tl.offset_left = 6.0
		tl.offset_top = 4.0
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(tl)

		var br := Label.new()
		br.text = str(card.weight)
		br.add_theme_font_size_override("font_size", corner_font_sz)
		br.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
		br.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		br.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		br.offset_left = -28.0
		br.offset_top = -24.0
		br.offset_right = -6.0
		br.offset_bottom = -4.0
		br.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(br)

	# 5. Trade Lock Icon Badge
	if card.is_trade_locked:
		if tex_icon_tradelock != null:
			var lock_rect := TextureRect.new()
			lock_rect.texture = tex_icon_tradelock
			lock_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			lock_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var lsz: Vector2 = tex_icon_tradelock.get_size()
			var is_full_card_overlay: bool = (lsz.x > 0.0 and lsz.y > lsz.x * 1.15)
			if is_full_card_overlay:
				lock_rect.stretch_mode = TextureRect.STRETCH_SCALE
				lock_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			else:
				lock_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				var lock_sz: float = clampf(minf(min_size.x * 0.44, min_size.y * 0.26), 18.0, 56.0)
				var bottom_pad: float = maxf(4.0, min_size.y * 0.05)
				lock_rect.custom_minimum_size = Vector2(lock_sz, lock_sz)
				lock_rect.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
				lock_rect.offset_left = -lock_sz * 0.5
				lock_rect.offset_right = lock_sz * 0.5
				lock_rect.offset_bottom = -bottom_pad
				lock_rect.offset_top = -bottom_pad - lock_sz
			root.add_child(lock_rect)
		else:
			var lock_lbl := Label.new()
			lock_lbl.text = "[Lock]"
			lock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lock_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			lock_lbl.offset_top = -22.0
			lock_lbl.offset_bottom = -2.0
			lock_lbl.add_theme_font_size_override("font_size", maxi(10, int(font_sz * 0.4)))
			lock_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
			lock_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(lock_lbl)

	return root
