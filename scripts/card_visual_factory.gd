class_name CardVisualFactory
extends RefCounted

static var tex_border: Texture2D = null
static var tex_fill: Texture2D = null
static var tex_icon_block: Texture2D = null
static var tex_icon_reverse: Texture2D = null
static var tex_icon_tradelock: Texture2D = null
static var _super_shader_mat: ShaderMaterial = null
static var _initialized: bool = false

static func _ensure_textures() -> void:
	if _initialized:
		return
	_initialized = true
	if ResourceLoader.exists("res://assets/textures/cards/card_border.svg"):
		tex_border = load("res://assets/textures/cards/card_border.svg")
	if ResourceLoader.exists("res://assets/textures/cards/card_fill.svg"):
		tex_fill = load("res://assets/textures/cards/card_fill.svg")
	if ResourceLoader.exists("res://assets/textures/cards/card_icon_block.svg"):
		tex_icon_block = load("res://assets/textures/cards/card_icon_block.svg")
	if ResourceLoader.exists("res://assets/textures/cards/card_icon_reverse.svg"):
		tex_icon_reverse = load("res://assets/textures/cards/card_icon_reverse.svg")
	if ResourceLoader.exists("res://assets/textures/cards/card_icon_tradelock.svg"):
		tex_icon_tradelock = load("res://assets/textures/cards/card_icon_tradelock.svg")

static func _get_super_shader_material() -> ShaderMaterial:
	if _super_shader_mat != null:
		return _super_shader_mat
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	float phase = UV.x * 0.42 + UV.y * 0.30 - TIME * 0.24;
	vec3 c1 = vec3(0.24, 0.08, 0.44);
	vec3 c2 = vec3(0.08, 0.25, 0.48);
	vec3 c3 = vec3(0.45, 0.12, 0.34);
	vec3 c4 = vec3(0.38, 0.28, 0.07);
	float t = fract(phase);
	vec3 grad;
	if (t < 0.25) {
		grad = mix(c1, c2, t * 4.0);
	} else if (t < 0.5) {
		grad = mix(c2, c3, (t - 0.25) * 4.0);
	} else if (t < 0.75) {
		grad = mix(c3, c4, (t - 0.5) * 4.0);
	} else {
		grad = mix(c4, c1, (t - 0.75) * 4.0);
	}
	float sheen = pow(0.5 + 0.5 * sin((UV.x - UV.y) * 2.2 + TIME * 0.95), 3.0) * 0.14;
	vec3 final_col = clamp(grad + vec3(sheen), vec3(0.06), vec3(0.56));
	COLOR = vec4(final_col * tex.rgb, tex.a * COLOR.a);
}
"""
	_super_shader_mat = ShaderMaterial.new()
	_super_shader_mat.shader = sh
	return _super_shader_mat

static func get_card_color(clr: int) -> Color:
	match clr:
		1: return Color(0.82, 0.15, 0.15) # Red
		2: return Color(0.15, 0.38, 0.85) # Blue
		3: return Color(0.12, 0.62, 0.25) # Green
		4: return Color(0.85, 0.70, 0.08) # Yellow
		5: return Color(0.34, 0.12, 0.56) # Dark Purple (Craft)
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

	# 2. Fill Layer (Top: card_fill.svg with color modulation or supercard GPU shimmer)
	var is_super: bool = card.is_supercard()
	if tex_fill != null:
		var fill_rect := TextureRect.new()
		fill_rect.texture = tex_fill
		fill_rect.modulate = Color.WHITE if is_super else card_col
		if is_super:
			fill_rect.material = _get_super_shader_material()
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
		if is_super:
			bg.material = _get_super_shader_material()
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(bg)

	# Small active-color pill on played Supercard so table color remains unmistakable
	if is_super and card.clr in [1, 2, 3, 4]:
		var clr_dot := Panel.new()
		var dot_sb := StyleBoxFlat.new()
		dot_sb.bg_color = get_card_color(card.clr)
		dot_sb.border_color = Color(1.0, 1.0, 1.0, 0.85)
		dot_sb.set_border_width_all(2)
		dot_sb.set_corner_radius_all(99)
		clr_dot.add_theme_stylebox_override("panel", dot_sb)
		var dot_sz: float = clampf(min_size.x * 0.18, 16.0, 44.0)
		clr_dot.set_anchors_preset(Control.PRESET_TOP_LEFT)
		clr_dot.offset_left = maxf(8.0, min_size.x * 0.09)
		clr_dot.offset_top = maxf(8.0, min_size.y * 0.06)
		clr_dot.offset_right = clr_dot.offset_left + dot_sz
		clr_dot.offset_bottom = clr_dot.offset_top + dot_sz
		clr_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(clr_dot)

	if card.is_purple_craft():
		var craft_tag := Label.new()
		craft_tag.text = "CRAFT"
		craft_tag.set_anchors_preset(Control.PRESET_TOP_WIDE)
		craft_tag.offset_top = maxf(6.0, min_size.y * 0.05)
		craft_tag.offset_bottom = craft_tag.offset_top + maxf(16.0, min_size.y * 0.14)
		craft_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		craft_tag.add_theme_font_size_override("font_size", maxi(10, int(min_size.y * 0.085)))
		craft_tag.add_theme_color_override("font_color", Color(0.92, 0.82, 1.0, 0.95))
		craft_tag.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
		craft_tag.add_theme_constant_override("shadow_offset_x", 1)
		craft_tag.add_theme_constant_override("shadow_offset_y", 1)
		craft_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(craft_tag)

	# 3. Center Icon or Text Label
	var icon_placed: bool = false

	if card.weight == 10 and tex_icon_reverse != null:
		var rev_rect := TextureRect.new()
		rev_rect.texture = tex_icon_reverse
		rev_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rev_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rsz: Vector2 = tex_icon_reverse.get_size()
		if rsz.x > 0.0 and rsz.y > rsz.x * 1.15:
			rev_rect.stretch_mode = TextureRect.STRETCH_SCALE
			rev_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		else:
			rev_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			rev_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			var pad_x: float = min_size.x * 0.04
			var pad_y: float = min_size.y * 0.06
			rev_rect.offset_left = pad_x
			rev_rect.offset_top = pad_y
			rev_rect.offset_right = -pad_x
			rev_rect.offset_bottom = -pad_y
		root.add_child(rev_rect)
		icon_placed = true
	elif card.weight == 11 and tex_icon_block != null:
		var blk_rect := TextureRect.new()
		blk_rect.texture = tex_icon_block
		blk_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		blk_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bsz: Vector2 = tex_icon_block.get_size()
		if bsz.x > 0.0 and bsz.y > bsz.x * 1.15:
			blk_rect.stretch_mode = TextureRect.STRETCH_SCALE
			blk_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		else:
			blk_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			blk_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			var pad_x: float = min_size.x * 0.04
			var pad_y: float = min_size.y * 0.06
			blk_rect.offset_left = pad_x
			blk_rect.offset_top = pad_y
			blk_rect.offset_right = -pad_x
			blk_rect.offset_bottom = -pad_y
		root.add_child(blk_rect)
		icon_placed = true

	if not icon_placed:
		var label := Label.new()
		var txt: String = ""
		var label_font_sz: int = font_sz
		match card.weight:
			0, 1, 2, 3, 4, 5, 6, 7, 8, 9:
				txt = str(card.weight)
			10: txt = "Reverse"
			11: txt = "Block"
			12: txt = "Wild"
			13: txt = "+2"
			14: txt = "+4"
			15:
				txt = "CHANGE\nHANDS"
				label_font_sz = maxi(12, int(round(float(font_sz) * 0.62)))
			16:
				txt = "COLOR\nSTACK"
				label_font_sz = maxi(12, int(round(float(font_sz) * 0.62)))
			17:
				txt = "+8"
				label_font_sz = maxi(18, int(round(float(font_sz) * 1.08)))
			_:
				txt = "?" if card.id == "hidden" else ""
		label.text = txt
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD
		label.set_anchors_preset(Control.PRESET_FULL_RECT)
		label.add_theme_font_size_override("font_size", label_font_sz)
		label.add_theme_color_override("font_color", Color.WHITE)
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.90 if is_super else 0.80))
		label.add_theme_constant_override("shadow_offset_x", 2 if is_super else 1)
		label.add_theme_constant_override("shadow_offset_y", 2)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(label)

	# 4. Trade Lock Icon Badge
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
				var lock_sz: float = clampf(minf(min_size.x * 0.44, min_size.y * 0.26), 18.0, 110.0)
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

static func attach_played_by_badge(card_root: Control, player_name: String) -> void:
	var clean_name: String = player_name.strip_edges()
	if clean_name == "" or card_root == null:
		return

	var badge := PanelContainer.new()
	badge.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	badge.offset_left = 4.0
	badge.offset_right = -4.0
	badge.offset_top = -28.0
	badge.offset_bottom = -3.0
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.86)
	sb.border_color = Color(1.0, 1.0, 1.0, 0.24)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	badge.add_theme_stylebox_override("panel", sb)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_top", 1)
	margin.add_theme_constant_override("margin_bottom", 1)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(margin)

	var lbl := Label.new()
	lbl.text = clean_name
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", Color(0.98, 0.99, 1.0))
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(lbl)

	card_root.add_child(badge)
