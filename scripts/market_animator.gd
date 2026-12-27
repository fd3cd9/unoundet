class_name MarketAnimator
extends CardSlotAnimator

const CARD_SIZE := Vector2(135, 189)
const EXIT_DELTA_X := 160.0
const EXIT_DURATION := 0.24
const ENTER_OFFSET_X := -24.0
const ENTER_DURATION := 0.20
const MAX_EXIT_GHOSTS := 6

var _table_container: VBoxContainer = null
var _backdrop_panel: Panel = null

func _init(owner: Node, containers_node: Control, table_container: VBoxContainer, ghost_z_index: int = 11) -> void:
	_table_container = table_container

	if containers_node != null and _table_container != null:
		_backdrop_panel = Panel.new()
		_backdrop_panel.name = "MarketBackdrop"
		_backdrop_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_apply_backdrop_style()
		_apply_backdrop_bounds(true)
		containers_node.add_child(_backdrop_panel)
		containers_node.move_child(_backdrop_panel, _table_container.get_index())

	_create_overlay_layer(owner, "MarketAnimOverlay", ghost_z_index)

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

func capture_before_rebuild(table_cards: Array, open_market: bool) -> Dictionary:
	_apply_backdrop_bounds(open_market)
	if not open_market:
		_has_snapshot = false
		_prev_entries.clear()
		return {
			"animate_enter": false,
			"prev_id_set": {}
		}
	return _capture_entries(table_cards, _spawn_exit_ghosts)

func apply_after_rebuild(new_entries: Array, ctx: Dictionary) -> void:
	_apply_entries(new_entries, ctx, _animate_card_enter, not new_entries.is_empty())

func _animate_card_enter(card_vis: Control, order_idx: int) -> void:
	var delay: float = minf(float(order_idx) * 0.04, 0.12)
	_run_enter_tween(
		card_vis,
		Vector2(ENTER_OFFSET_X, 0.0),
		CARD_SIZE,
		"position:x",
		delay,
		ENTER_DURATION,
		0.85
	)

func _spawn_exit_ghosts(cur_id_set: Dictionary) -> void:
	_spawn_exit_ghost_loop(
		cur_id_set,
		MAX_EXIT_GHOSTS,
		func(i: int, entry: Dictionary) -> Variant:
			var pos: Vector2 = Vector2(57.5, 204.5 + float(i) * (CARD_SIZE.y + 20.0))
			var btn: Button = entry.get("btn", null)
			if btn != null and is_instance_valid(btn) and btn.is_inside_tree():
				var gp: Vector2 = btn.global_position
				if gp.x >= 0.0 and gp.y >= 0.0:
					pos = gp
			return pos,
		CARD_SIZE,
		30,
		"position:x",
		EXIT_DELTA_X,
		EXIT_DURATION,
		Vector2(0.88, 0.88),
		Tween.EASE_OUT,
		0.92
	)
