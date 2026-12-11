class_name DirectionIndicator
extends Control

var direction: int = 1 # 1: CW, -1: CCW
var current_angle: float = 0.0
var spin_speed: float = 1.4 # rad/sec
var glow_color: Color = Color(0.98, 0.82, 0.18, 0.85)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	pivot_offset = size * 0.5

func _process(delta: float) -> void:
	current_angle += float(direction) * spin_speed * delta
	if current_angle > TAU:
		current_angle -= TAU
	elif current_angle < -TAU:
		current_angle += TAU
	queue_redraw()

func set_direction(new_dir: int) -> void:
	if new_dir == 0:
		new_dir = 1
	if new_dir != direction:
		direction = new_dir
		glow_color = Color(0.2, 0.85, 0.95, 0.95) if direction == -1 else Color(0.98, 0.82, 0.18, 0.85)
		var tw := create_tween()
		tw.tween_property(self, "scale", Vector2(1.15, 1.15), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(self, "scale", Vector2(1.0, 1.0), 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)

func _draw() -> void:
	var center: Vector2 = size * 0.5
	var radius: float = minf(center.x, center.y) - 8.0
	if radius <= 12.0:
		return

	# Draw 3 curved orbital segments with arrowheads pointing in direction
	var num_arrows: int = 3
	var seg_length: float = (TAU / float(num_arrows)) * 0.62
	var step: float = TAU / float(num_arrows)

	for i in range(num_arrows):
		var start_a: float = current_angle + (float(i) * step)
		var end_a: float = start_a + seg_length
		draw_arc(center, radius, start_a, end_a, 16, glow_color, 4.0, true)

		# Draw arrow head at the leading tip
		var tip_a: float = end_a if direction >= 0 else start_a
		var tip_pos: Vector2 = center + Vector2(cos(tip_a), sin(tip_a)) * radius
		var tangent: Vector2 = Vector2(-sin(tip_a), cos(tip_a)) * float(direction)
		var normal: Vector2 = Vector2(cos(tip_a), sin(tip_a))

		var arrow_size: float = 8.5
		var p1: Vector2 = tip_pos + tangent * arrow_size
		var p2: Vector2 = tip_pos - tangent * (arrow_size * 0.55) + normal * (arrow_size * 0.85)
		var p3: Vector2 = tip_pos - tangent * (arrow_size * 0.55) - normal * (arrow_size * 0.85)
		draw_colored_polygon(PackedVector2Array([p1, p2, p3]), glow_color)
