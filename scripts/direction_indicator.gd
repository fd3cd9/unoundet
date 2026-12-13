class_name DirectionIndicator
extends Control

var direction: int = 1 # 1: CW, -1: CCW
var spin_speed: float = 1.4 # rad/sec
var glow_color: Color = Color(0.98, 0.82, 0.18, 0.85)
var _pulse_tween: Tween = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	pivot_offset = size * 0.5
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		pivot_offset = size * 0.5
		queue_redraw()

func _process(delta: float) -> void:
	rotation = fmod(rotation + float(direction) * spin_speed * delta, TAU)

func set_direction(new_dir: int) -> void:
	if new_dir == 0:
		new_dir = 1
	if new_dir != direction:
		direction = new_dir
		glow_color = Color(0.2, 0.85, 0.95, 0.95) if direction == -1 else Color(0.98, 0.82, 0.18, 0.85)
		queue_redraw()
		if _pulse_tween != null and _pulse_tween.is_valid():
			_pulse_tween.kill()
		_pulse_tween = create_tween()
		_pulse_tween.tween_property(self, "scale", Vector2(1.15, 1.15), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_pulse_tween.tween_property(self, "scale", Vector2(1.0, 1.0), 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var pad: float = maxf(8.0, minf(size.x, size.y) * 0.028)
	var radius: float = minf(center.x, center.y) - pad
	if radius <= 12.0:
		return

	# Draw 3 curved orbital segments with arrowheads once; _process() rotates the Control on GPU
	var num_arrows: int = 3
	var seg_length: float = (TAU / float(num_arrows)) * 0.62
	var step: float = TAU / float(num_arrows)
	var stroke_w: float = maxf(4.0, minf(size.x, size.y) * 0.014)
	var arrow_size: float = maxf(8.5, minf(size.x, size.y) * 0.03)

	for i in range(num_arrows):
		var start_a: float = float(i) * step
		var end_a: float = start_a + seg_length
		draw_arc(center, radius, start_a, end_a, 18, glow_color, stroke_w, true)

		var tip_a: float = end_a if direction >= 0 else start_a
		var tip_pos: Vector2 = center + Vector2(cos(tip_a), sin(tip_a)) * radius
		var tangent: Vector2 = Vector2(-sin(tip_a), cos(tip_a)) * float(direction)
		var normal: Vector2 = Vector2(cos(tip_a), sin(tip_a))

		var p1: Vector2 = tip_pos + tangent * arrow_size
		var p2: Vector2 = tip_pos - tangent * (arrow_size * 0.55) + normal * (arrow_size * 0.85)
		var p3: Vector2 = tip_pos - tangent * (arrow_size * 0.55) - normal * (arrow_size * 0.85)
		draw_colored_polygon(PackedVector2Array([p1, p2, p3]), glow_color)
