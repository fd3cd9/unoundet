class_name HandAnimator
extends CardSlotAnimator

const CARD_SIZE := Vector2(180, 252)
const ENTER_OFFSET_Y := 68.0
const ENTER_DURATION := 0.20
const ENTER_STAGGER := 0.03
const ENTER_MAX_DELAY := 0.14
const EXIT_DELTA_Y := -115.0
const EXIT_DURATION := 0.20
const MAX_EXIT_GHOSTS := 10

var _scroll_container: ScrollContainer = null

func _init(owner: Node, scroll_container: ScrollContainer, ghost_z_index: int = 12) -> void:
	_scroll_container = scroll_container
	_create_overlay_layer(owner, "HandAnimOverlay", ghost_z_index)

func capture_before_rebuild(hand_cards: Array) -> Dictionary:
	return _capture_entries(hand_cards, _spawn_exit_ghosts)

func apply_after_rebuild(new_entries: Array, ctx: Dictionary) -> void:
	_apply_entries(new_entries, ctx, _animate_card_enter, true)

func _animate_card_enter(card_vis: Control, order_idx: int) -> void:
	var delay: float = minf(float(order_idx) * ENTER_STAGGER, ENTER_MAX_DELAY)
	_run_enter_tween(
		card_vis,
		Vector2(0.0, ENTER_OFFSET_Y),
		CARD_SIZE,
		"position:y",
		delay,
		ENTER_DURATION,
		0.72
	)

func _spawn_exit_ghosts(cur_id_set: Dictionary) -> void:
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

	_spawn_exit_ghost_loop(
		cur_id_set,
		MAX_EXIT_GHOSTS,
		func(i: int, entry: Dictionary) -> Variant:
			var pos: Vector2 = base_origin + Vector2(float(i) * (CARD_SIZE.x + 16.0) - scroll_x, 0.0)
			var btn: Button = entry.get("btn", null)
			if btn != null and is_instance_valid(btn) and btn.is_inside_tree():
				var gp: Vector2 = btn.global_position
				if gp.y > 50.0:
					pos = gp
			if pos.x < view_left or pos.x > view_right:
				return null
			return pos,
		CARD_SIZE,
		38,
		"position:y",
		EXIT_DELTA_Y,
		EXIT_DURATION,
		Vector2(0.86, 0.86),
		Tween.EASE_IN,
		0.9
	)
