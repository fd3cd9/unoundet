class_name SystemLogPanel
extends PanelContainer

const MAX_LINES := 5

var _rich_lbl: RichTextLabel = null
var _hdr_lbl: Label = null
var _margin: MarginContainer = null
var _regex: RegEx = null
var _last_signature: String = ""

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _hdr_lbl != null:
		_hdr_lbl.text = tr("Events")

func _init() -> void:
	offset_left = 1520.0
	offset_top = 396.0
	offset_right = 1880.0
	offset_bottom = 606.0
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 1

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.10, 0.14, 0.80)
	sb.border_color = Color(0.28, 0.34, 0.44, 0.72)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	add_theme_stylebox_override("panel", sb)

	_regex = RegEx.new()
	_regex.compile("(?<![A-Za-z0-9_])(Change Hands|Color Stack|Return Trade|Return token|blind trade|Match started!|finished #\\d+|Team 1|Team 2|Ghost|UNO!|Reverse|Block|Wild|\\+8|\\+4|\\+2|Purple|Yellow|Green|Blue|Red|crafted|Craft|swapped|declined|restored!)(?![A-Za-z0-9_])")

	_margin = MarginContainer.new()
	_margin.add_theme_constant_override("margin_left", 12)
	_margin.add_theme_constant_override("margin_right", 12)
	_margin.add_theme_constant_override("margin_top", 8)
	_margin.add_theme_constant_override("margin_bottom", 8)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(vbox)

	_hdr_lbl = Label.new()
	_hdr_lbl.text = tr("Events")
	_hdr_lbl.add_theme_font_size_override("font_size", 16)
	_hdr_lbl.add_theme_color_override("font_color", Color(0.66, 0.75, 0.88, 0.90))
	_hdr_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_hdr_lbl)

	_rich_lbl = RichTextLabel.new()
	_rich_lbl.bbcode_enabled = true
	_rich_lbl.fit_content = false
	_rich_lbl.scroll_active = false
	_rich_lbl.scroll_following = false
	_rich_lbl.selection_enabled = false
	_rich_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rich_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rich_lbl.add_theme_font_size_override("normal_font_size", 16)
	_rich_lbl.add_theme_font_size_override("bold_font_size", 16)
	_rich_lbl.add_theme_color_override("default_color", Color(0.84, 0.88, 0.94))
	_rich_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_rich_lbl)

func set_embedded(embedded: bool) -> void:
	if not embedded:
		return
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	custom_minimum_size = Vector2(0, 194)
	var empty_sb := StyleBoxEmpty.new()
	add_theme_stylebox_override("panel", empty_sb)
	if _margin != null:
		_margin.add_theme_constant_override("margin_left", 4)
		_margin.add_theme_constant_override("margin_right", 4)
		_margin.add_theme_constant_override("margin_top", 2)
		_margin.add_theme_constant_override("margin_bottom", 2)

func update_events(events: Array) -> void:
	if _rich_lbl == null:
		return
	var start_idx: int = maxi(0, events.size() - MAX_LINES)
	var slice: Array = events.slice(start_idx)
	var sig: String = "|".join(PackedStringArray(slice))
	if sig == _last_signature:
		return
	_last_signature = sig

	if slice.is_empty():
		_rich_lbl.text = ""
		return

	var lines := PackedStringArray()
	for i in range(slice.size() - 1, -1, -1):
		var is_latest: bool = (i == slice.size() - 1)
		var raw_line: String = str(slice[i]).strip_edges()
		if raw_line == "":
			continue
		var formatted: String = _highlight_keywords(raw_line)
		if is_latest:
			lines.append("[color=#f8fafc]>[/color] %s" % formatted)
		else:
			lines.append("[color=#94a3b8]- %s[/color]" % formatted)

	_rich_lbl.text = "\n".join(lines)

func _highlight_keywords(raw: String) -> String:
	var escaped: String = raw.replace("[", "[lb]")
	if _regex == null:
		return escaped
	var out: String = ""
	var cursor: int = 0
	for m in _regex.search_all(escaped):
		var s: int = m.get_start()
		var e: int = m.get_end()
		if s > cursor:
			out += escaped.substr(cursor, s - cursor)
		var tok: String = m.get_string()
		out += _style_token(tok)
		cursor = e
	if cursor < escaped.length():
		out += escaped.substr(cursor)
	return out

func _style_token(tok: String) -> String:
	match tok:
		"Red":
			return "[color=#ff6b6b][b][u]Red[/u][/b][/color]"
		"Blue":
			return "[color=#60a5fa][b][u]Blue[/u][/b][/color]"
		"Green":
			return "[color=#4ade80][b][u]Green[/u][/b][/color]"
		"Yellow":
			return "[color=#facc15][b][u]Yellow[/u][/b][/color]"
		"Purple":
			return "[color=#c084fc][b][u]Purple[/u][/b][/color]"
		"Change Hands", "Color Stack", "+8":
			return "[color=#fde047][b][u]%s[/u][/b][/color]" % tok
		"+4", "+2", "Wild", "Block", "Reverse":
			return "[color=#fbbf24][b][u]%s[/u][/b][/color]" % tok
		"UNO!":
			return "[color=#facc15][b][u]UNO![/u][/b][/color]"
		"Return Trade", "Return token", "restored!":
			return "[color=#38bdf8][b][u]%s[/u][/b][/color]" % tok
		"blind trade", "swapped", "declined":
			return "[color=#7dd3fc][u]%s[/u][/color]" % tok
		"Craft", "crafted":
			return "[color=#d8b4fe][b][u]%s[/u][/b][/color]" % tok
		"Team 1":
			return "[color=#38bdf8][b][u]Team 1[/u][/b][/color]"
		"Team 2":
			return "[color=#fb7185][b][u]Team 2[/u][/b][/color]"
		"Ghost":
			return "[color=#c084fc][b][u]Ghost[/u][/b][/color]"
		"Match started!":
			return "[color=#86efac][b]%s[/b][/color]" % tok
		_:
			if tok.begins_with("finished #"):
				return "[color=#fde047][b][u]%s[/u][/b][/color]" % tok
			return "[b][u]%s[/u][/b]" % tok
