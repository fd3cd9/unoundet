class_name CardSlotAnimator
extends RefCounted

var _owner: Node = null
var _overlay_layer: Control = null
var _has_snapshot: bool = false
var _prev_entries: Array = []

func _create_overlay_layer(owner: Node, layer_name: String, ghost_z_index: int) -> void:
	_owner = owner
	if _owner != null:
		_overlay_layer = Control.new()
		_overlay_layer.name = layer_name
		_overlay_layer.position = Vector2.ZERO
		_overlay_layer.size = Vector2(1920, 1080)
		_overlay_layer.z_index = ghost_z_index
		_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_owner.add_child(_overlay_layer)

func reset() -> void:
	_has_snapshot = false
	_prev_entries.clear()
	UiUtils.clear_children(_overlay_layer)

func _capture_entries(cards: Array, on_spawn_ghosts: Callable) -> Dictionary:
	var cur_id_set: Dictionary = {}
	for c in cards:
		if c != null:
			cur_id_set[c.id] = true

	var prev_id_set: Dictionary = {}
	for entry in _prev_entries:
		prev_id_set[str(entry.get("id", ""))] = true

	if _has_snapshot and on_spawn_ghosts.is_valid():
		on_spawn_ghosts.call(cur_id_set)

	return {
		"animate_enter": _has_snapshot,
		"prev_id_set": prev_id_set
	}

func _apply_entries(new_entries: Array, ctx: Dictionary, on_enter: Callable, has_snapshot_after: bool) -> void:
	var animate_enter: bool = bool(ctx.get("animate_enter", false))
	var prev_id_set: Dictionary = ctx.get("prev_id_set", {})

	if animate_enter and _owner != null and _owner.is_inside_tree() and on_enter.is_valid():
		var enter_order: int = 0
		for entry in new_entries:
			var cid: String = str(entry.get("id", ""))
			if not prev_id_set.has(cid):
				var card_vis: Control = entry.get("vis", null)
				if card_vis != null and is_instance_valid(card_vis):
					on_enter.call(card_vis, enter_order)
					enter_order += 1

	_prev_entries.clear()
	for entry in new_entries:
		_prev_entries.append({
			"id": str(entry.get("id", "")),
			"card": entry.get("card", null),
			"btn": entry.get("btn", null)
		})
	_has_snapshot = has_snapshot_after

func _run_enter_tween(
	card_vis: Control,
	start_pos: Vector2,
	card_size: Vector2,
	prop_path: String,
	delay: float,
	duration: float,
	alpha_frac: float
) -> void:
	card_vis.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card_vis.position = start_pos
	card_vis.size = card_size
	card_vis.modulate.a = 0.0

	var tw := _owner.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(card_vis, prop_path, 0.0, duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card_vis, "modulate:a", 1.0, duration * alpha_frac).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _spawn_exit_ghost_loop(
	cur_id_set: Dictionary,
	max_ghosts: int,
	resolve_pos: Callable,
	card_size: Vector2,
	font_sz: int,
	prop_path: String,
	axis_delta: float,
	duration: float,
	exit_scale: Vector2,
	exit_ease: Tween.EaseType,
	alpha_frac: float
) -> void:
	if _overlay_layer == null or not is_instance_valid(_overlay_layer) or not _owner.is_inside_tree():
		return

	var spawned: int = 0
	for i in range(_prev_entries.size()):
		if spawned >= max_ghosts:
			break
		var entry: Dictionary = _prev_entries[i]
		var cid: String = str(entry.get("id", ""))
		if cid == "" or cur_id_set.has(cid):
			continue
		var card: Card = entry.get("card", null)
		if card == null:
			continue

		var pos_res: Variant = resolve_pos.call(i, entry)
		if pos_res == null:
			continue
		var pos: Vector2 = pos_res

		var ghost := CardVisualFactory.create_card_visual(card, card_size, font_sz)
		ghost.position = pos
		ghost.size = card_size
		ghost.pivot_offset = card_size * 0.5
		ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay_layer.add_child(ghost)

		var base_val: float = pos.y if prop_path == "position:y" else pos.x
		var tw := _owner.create_tween()
		tw.tween_property(ghost, prop_path, base_val + axis_delta, duration).set_trans(Tween.TRANS_CUBIC).set_ease(exit_ease)
		tw.parallel().tween_property(ghost, "scale", exit_scale, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(ghost, "modulate:a", 0.0, duration * alpha_frac).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(ghost.queue_free)
		spawned += 1
