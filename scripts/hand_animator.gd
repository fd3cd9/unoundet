class_name HandAnimator
extends RefCounted

const CARD_SIZE := Vector2(180, 252)
const ENTER_OFFSET_Y := 68.0
const ENTER_DURATION := 0.20
const ENTER_STAGGER := 0.03
const ENTER_MAX_DELAY := 0.14
const EXIT_DELTA_Y := -115.0
const EXIT_DURATION := 0.20
const MAX_EXIT_GHOSTS := 10

var _owner: Node = null
var _scroll_container: ScrollContainer = null
var _overlay_layer: Control = null
var _has_snapshot: bool = false
var _prev_entries: Array = [] # Array of { "id": String, "card": Card, "btn": Button }

func _init(owner: Node, scroll_container: ScrollContainer, ghost_z_index: int = 12) -> void:
	_owner = owner
	_scroll_container = scroll_container
	if _owner != null:
		_overlay_layer = Control.new()
		_overlay_layer.name = "HandAnimOverlay"
		_overlay_layer.position = Vector2.ZERO
		_overlay_layer.size = Vector2(1920, 1080)
		_overlay_layer.z_index = ghost_z_index
		_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_owner.add_child(_overlay_layer)

func reset() -> void:
	_has_snapshot = false
	_prev_entries.clear()
	if _overlay_layer != null:
		for child in _overlay_layer.get_children():
			_overlay_layer.remove_child(child)
			child.queue_free()

func capture_before_rebuild(hand_cards: Array) -> Dictionary:
	var cur_id_set: Dictionary = {}
	for c in hand_cards:
		if c != null:
			cur_id_set[c.id] = true

	var prev_id_set: Dictionary = {}
	for entry in _prev_entries:
		prev_id_set[str(entry.get("id", ""))] = true

	if _has_snapshot:
		_spawn_exit_ghosts(cur_id_set)

	return {
		"animate_enter": _has_snapshot,
		"prev_id_set": prev_id_set
	}

func apply_after_rebuild(new_entries: Array, ctx: Dictionary) -> void:
	var animate_enter: bool = bool(ctx.get("animate_enter", false))
	var prev_id_set: Dictionary = ctx.get("prev_id_set", {})

	if animate_enter and _owner != null and _owner.is_inside_tree():
		var enter_order: int = 0
		for entry in new_entries:
			var cid: String = str(entry.get("id", ""))
			if not prev_id_set.has(cid):
				var card_vis: Control = entry.get("vis", null)
				if card_vis != null and is_instance_valid(card_vis):
					_animate_card_enter(card_vis, enter_order)
					enter_order += 1

	_prev_entries.clear()
	for entry in new_entries:
		_prev_entries.append({
			"id": str(entry.get("id", "")),
			"card": entry.get("card", null),
			"btn": entry.get("btn", null)
		})
	_has_snapshot = true

func _animate_card_enter(card_vis: Control, order_idx: int) -> void:
	# Keep top-left anchor with explicit size so HBoxContainer layout cannot reset position.y
	card_vis.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card_vis.position = Vector2(0.0, ENTER_OFFSET_Y)
	card_vis.size = CARD_SIZE
	card_vis.modulate.a = 0.0

	var delay: float = minf(float(order_idx) * ENTER_STAGGER, ENTER_MAX_DELAY)
	var tw := _owner.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(card_vis, "position:y", 0.0, ENTER_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card_vis, "modulate:a", 1.0, ENTER_DURATION * 0.72).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _spawn_exit_ghosts(cur_id_set: Dictionary) -> void:
	if _overlay_layer == null or not is_instance_valid(_overlay_layer) or not _owner.is_inside_tree():
		return

	var view_left: float = 200.0
	var view_right: float = 1920.0
	var base_origin: Vector2 = Vector2(260.0, 773.0)
	var scroll_x: float = 0.0
	if _scroll_container != null and is_instance_valid(_scroll_container):
		var sr: Rect2 = _scroll_container.get_global_rect()
		if sr.size.x > 10.0:
			view_left = sr.position.x - CARD_SIZE.x * 0.85
			view_right = sr.end.x + CARD_SIZE.x * 0.25
			base_origin = sr.position + Vector2(0.0, maxf(0.0, (sr.size.y - CARD_SIZE.y) * 0.5))
		scroll_x = float(_scroll_container.scroll_horizontal)

	var spawned: int = 0
	for i in range(_prev_entries.size()):
		if spawned >= MAX_EXIT_GHOSTS:
			break
		var entry: Dictionary = _prev_entries[i]
		var cid: String = str(entry.get("id", ""))
		if cid == "" or cur_id_set.has(cid):
			continue
		var card: Card = entry.get("card", null)
		if card == null:
			continue

		var pos: Vector2 = base_origin + Vector2(float(i) * (CARD_SIZE.x + 16.0) - scroll_x, 0.0)
		var btn: Button = entry.get("btn", null)
		if btn != null and is_instance_valid(btn) and btn.is_inside_tree():
			var gp: Vector2 = btn.global_position
			if gp.y > 50.0:
				pos = gp

		if pos.x < view_left or pos.x > view_right:
			continue

		var ghost := CardVisualFactory.create_card_visual(card, CARD_SIZE, 38)
		ghost.position = pos
		ghost.size = CARD_SIZE
		ghost.pivot_offset = CARD_SIZE * 0.5
		ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay_layer.add_child(ghost)

		var tw := _owner.create_tween()
		tw.tween_property(ghost, "position:y", pos.y + EXIT_DELTA_Y, EXIT_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(ghost, "scale", Vector2(0.86, 0.86), EXIT_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(ghost, "modulate:a", 0.0, EXIT_DURATION * 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(ghost.queue_free)
		spawned += 1
