class_name MarketAnimator
extends RefCounted

const CARD_SIZE := Vector2(135, 189)
const EXIT_DELTA_X := 160.0
const EXIT_DURATION := 0.24
const ENTER_OFFSET_X := -24.0
const ENTER_DURATION := 0.20
const MAX_EXIT_GHOSTS := 6

var _owner: Node = null
var _table_container: VBoxContainer = null
var _backdrop_panel: Panel = null
var _overlay_layer: Control = null
var _has_snapshot: bool = false
var _prev_entries: Array = []

func _init(owner: Node, containers_node: Control, table_container: VBoxContainer, ghost_z_index: int = 11) -> void:
	_owner = owner
	_table_container = table_container

	if containers_node != null and _table_container != null:
		_backdrop_panel = Panel.new()
		_backdrop_panel.name = "MarketBackdrop"
		_backdrop_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_backdrop_style()
		_apply_backdrop_bounds(true)
		containers_node.add_child(_backdrop_panel)
		containers_node.move_child(_backdrop_panel, _table_container.get_index())

	if _owner != null:
		_overlay_layer = Control.new()
		_overlay_layer.name = "MarketAnimOverlay"
		_overlay_layer.position = Vector2.ZERO
		_overlay_layer.size = Vector2(1920, 1080)
		_overlay_layer.z_index = ghost_z_index
		_overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_owner.add_child(_overlay_layer)

func _apply_backdrop_style() -> void:
	if _backdrop_panel == null:
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.58)
	sb.border_color = Color(0.32, 0.40, 0.54, 0.46)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.30)
	sb.shadow_size = 8
	_backdrop_panel.add_theme_stylebox_override("panel", sb)

func _apply_backdrop_bounds(open_market: bool) -> void:
	if _backdrop_panel == null:
		return
	if open_market:
		_backdrop_panel.offset_left = 30.0
		_backdrop_panel.offset_top = 194.0
		_backdrop_panel.offset_right = 220.0
		_backdrop_panel.offset_bottom = 822.0
	else:
		_backdrop_panel.offset_left = 34.0
		_backdrop_panel.offset_top = 384.0
		_backdrop_panel.offset_right = 216.0
		_backdrop_panel.offset_bottom = 632.0

func reset() -> void:
	_has_snapshot = false
	_prev_entries.clear()
	if _overlay_layer != null:
		for child in _overlay_layer.get_children():
			_overlay_layer.remove_child(child)
			child.queue_free()

func capture_before_rebuild(table_cards: Array, open_market: bool) -> Dictionary:
	_apply_backdrop_bounds(open_market)
	if not open_market:
		_has_snapshot = false
		_prev_entries.clear()
		return {
			"animate_enter": false,
			"prev_id_set": {}
		}

	var cur_id_set: Dictionary = {}
	for c in table_cards:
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
	_has_snapshot = not new_entries.is_empty()

func _animate_card_enter(card_vis: Control, order_idx: int) -> void:
	card_vis.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card_vis.position = Vector2(ENTER_OFFSET_X, 0.0)
	card_vis.size = CARD_SIZE
	card_vis.modulate.a = 0.0

	var delay: float = minf(float(order_idx) * 0.04, 0.12)
	var tw := _owner.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_property(card_vis, "position:x", 0.0, ENTER_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(card_vis, "modulate:a", 1.0, ENTER_DURATION * 0.85).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _spawn_exit_ghosts(cur_id_set: Dictionary) -> void:
	if _overlay_layer == null or not is_instance_valid(_overlay_layer) or not _owner.is_inside_tree():
		return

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

		var pos: Vector2 = Vector2(57.5, 204.5 + float(i) * (CARD_SIZE.y + 20.0))
		var btn: Button = entry.get("btn", null)
		if btn != null and is_instance_valid(btn) and btn.is_inside_tree():
			var gp: Vector2 = btn.global_position
			if gp.x >= 0.0 and gp.y >= 0.0:
				pos = gp

		var ghost := CardVisualFactory.create_card_visual(card, CARD_SIZE, 30)
		ghost.position = pos
		ghost.size = CARD_SIZE
		ghost.pivot_offset = CARD_SIZE * 0.5
		ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay_layer.add_child(ghost)

		var tw := _owner.create_tween()
		tw.tween_property(ghost, "position:x", pos.x + EXIT_DELTA_X, EXIT_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(ghost, "scale", Vector2(0.88, 0.88), EXIT_DURATION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.parallel().tween_property(ghost, "modulate:a", 0.0, EXIT_DURATION * 0.92).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(ghost.queue_free)
		spawned += 1
