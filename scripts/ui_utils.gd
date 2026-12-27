class_name UiUtils
extends RefCounted

static func clear_children(node: Node) -> void:
	if node == null:
		return
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()

static func apply_empty_button_style(btn: Button, empty_sb: StyleBoxEmpty = null) -> void:
	if btn == null:
		return
	var sb: StyleBoxEmpty = empty_sb if empty_sb != null else StyleBoxEmpty.new()
	btn.flat = true
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("disabled", sb)
	btn.add_theme_stylebox_override("focus", sb)
	btn.add_theme_stylebox_override("hover_pressed", sb)

static func append_wl_badges(
	row: HBoxContainer,
	wins: int,
	losses: int,
	trophy_sz: Vector2,
	cross_sz: Vector2,
	font_sz: int
) -> void:
	if row == null:
		return
	var trophy_icon := StatBadgeIcon.new(StatBadgeIcon.BadgeType.TROPHY, trophy_sz)
	trophy_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(trophy_icon)

	var wins_lbl := Label.new()
	wins_lbl.text = str(wins)
	wins_lbl.add_theme_font_size_override("font_size", font_sz)
	wins_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	row.add_child(wins_lbl)

	var cross_icon := StatBadgeIcon.new(StatBadgeIcon.BadgeType.LOSS_CROSS, cross_sz)
	cross_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(cross_icon)

	var losses_lbl := Label.new()
	losses_lbl.text = str(losses)
	losses_lbl.add_theme_font_size_override("font_size", font_sz)
	losses_lbl.add_theme_color_override("font_color", Color(0.98, 0.35, 0.35))
	row.add_child(losses_lbl)

static func is_mobile_web() -> bool:
	if not OS.has_feature("web"):
		return false
	var mob: Variant = JavaScriptBridge.eval("/Android|webOS|iPhone|iPad|iPod|BlackBerry|IEMobile|Opera Mini/i.test(navigator.userAgent)", true)
	return bool(mob)

static func bind_mobile_web_prompt(
	line: LineEdit,
	prompt_title: String,
	on_accept: Callable,
	min_interval_msec: int = 450
) -> void:
	if line == null or not is_mobile_web():
		return
	line.gui_input.connect(func(event: InputEvent) -> void:
		if not is_instance_valid(line) or not line.editable:
			return
		if not (event is InputEventScreenTouch and event.pressed):
			return
		var now: int = Time.get_ticks_msec()
		var last_msec: int = int(line.get_meta("_last_prompt_msec", 0))
		if now - last_msec < min_interval_msec:
			return
		line.set_meta("_last_prompt_msec", now)
		line.accept_event()
		line.release_focus()
		var res: Variant = JavaScriptBridge.eval(
			"window.prompt(%s, %s)" % [JSON.stringify(prompt_title), JSON.stringify(line.text)],
			true
		)
		if typeof(res) == TYPE_STRING and on_accept.is_valid():
			on_accept.call(str(res))
	)
