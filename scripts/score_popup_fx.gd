class_name ScorePopupFx
extends RefCounted

static func combo_color_for_mult(mult: float) -> Color:
	if mult >= 1.48:
		return Color(1.0, 0.78, 0.18) # Gold x1.5
	if mult >= 1.38:
		return Color(1.0, 0.56, 0.24) # Amber x1.4
	if mult >= 1.28:
		return Color(0.35, 0.94, 0.58) # Emerald x1.3
	if mult >= 1.18:
		return Color(0.38, 0.85, 1.0) # Cyan x1.2
	if mult >= 1.08:
		return Color(0.62, 0.82, 1.0) # Soft blue x1.1
	return Color(0.74, 0.78, 0.86) # Neutral x1.0

static func spawn_popups_from_engine(
	host_node: Node,
	engine: GameEngine,
	last_seen_seq: int,
	initialized: bool,
	anchor_pos: Vector2,
	local_player_id: int,
	player_anchors: Dictionary = {}
) -> Dictionary:
	if host_node == null or engine == null or not engine.is_score_rush():
		return { "seq": last_seen_seq, "initialized": initialized }
	if not initialized:
		return { "seq": engine.score_event_seq, "initialized": true }

	var new_seq: int = last_seen_seq
	var delay_idx: int = 0
	for ev in engine.recent_score_events:
		var ev_seq: int = int(ev.get("seq", 0))
		if ev_seq <= last_seen_seq:
			continue
		if ev_seq > new_seq:
			new_seq = ev_seq
		var pid: int = int(ev.get("player_id", 0))
		var pname: String = str(ev.get("player_name", "Player"))
		var pts: int = int(ev.get("points", 0))
		var mult: float = float(ev.get("mult", 1.0))
		var dom: int = int(ev.get("domination", 0))
		var empty_hand: int = int(ev.get("empty_hand", 0))
		var source: String = str(ev.get("source", "card"))
		var is_local: bool = (pid == local_player_id)

		var main_txt: String = ""
		var sub_txt: String = ""
		var main_col: Color = Color(0.45, 0.96, 0.65) if is_local else Color(0.75, 0.88, 1.0)

		var you_label: String = TranslationServer.translate("YOU")
		if source == "empty_hand":
			main_txt = "%s +%d" % [pname if not is_local else you_label, empty_hand]
			sub_txt = TranslationServer.translate("EMPTY HAND BONUS!")
			main_col = Color(1.0, 0.88, 0.22)
		else:
			var prefix: String = you_label if is_local else pname
			main_txt = "%s +%d" % [prefix, pts]
			var tags: Array[String] = []
			if source == "craft":
				tags.append(TranslationServer.translate("CRAFT"))
			if mult > 1.01:
				tags.append("x%.1f" % mult)
			if dom > 0:
				tags.append(TranslationServer.translate("+%d DOMINATION!") % dom)
				main_col = Color(1.0, 0.62, 0.24)
			sub_txt = "  |  ".join(tags)

		var base_pos: Vector2 = anchor_pos
		if player_anchors.has(pid):
			base_pos = player_anchors[pid]
		var offset_pos := base_pos + Vector2(randf_range(-24.0, 24.0), -float(delay_idx) * 58.0)
		_spawn_floating_label(host_node, offset_pos, main_txt, sub_txt, main_col, float(delay_idx) * 0.14)
		delay_idx += 1

	return { "seq": new_seq, "initialized": true }

static func _spawn_floating_label(
	host_node: Node,
	pos: Vector2,
	main_text: String,
	sub_text: String,
	main_color: Color,
	delay_sec: float
) -> void:
	var box := VBoxContainer.new()
	box.z_index = 40
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	box.custom_minimum_size = Vector2(340, 68)
	box.size = Vector2(340, 68)
	box.position = pos - Vector2(170, 34)
	box.pivot_offset = Vector2(170, 34)
	box.modulate = Color(1, 1, 1, 0)
	box.scale = Vector2(0.78, 0.78)

	var main_lbl := Label.new()
	main_lbl.text = main_text
	main_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	main_lbl.add_theme_font_size_override("font_size", 32)
	main_lbl.add_theme_color_override("font_color", main_color)
	main_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.08, 0.94))
	main_lbl.add_theme_constant_override("outline_size", 6)
	main_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(main_lbl)

	if sub_text != "":
		var sub_lbl := Label.new()
		sub_lbl.text = sub_text
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.add_theme_font_size_override("font_size", 18)
		sub_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 1.0, 0.96))
		sub_lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.08, 0.92))
		sub_lbl.add_theme_constant_override("outline_size", 4)
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(sub_lbl)

	host_node.add_child(box)

	var tw := host_node.create_tween()
	if delay_sec > 0.0:
		tw.tween_interval(delay_sec)
	tw.tween_property(box, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(box, "scale", Vector2(1.12, 1.12), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(box, "position:y", box.position.y - 34.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(box, "scale", Vector2(1.0, 1.0), 0.12)
	tw.tween_interval(0.38)
	tw.tween_property(box, "position:y", box.position.y - 84.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(box, "modulate:a", 0.0, 0.42)
	tw.tween_callback(box.queue_free)
