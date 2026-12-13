class_name SettingsGearIcon
extends Control

@export var icon_color: Color = Color(0.92, 0.94, 0.98, 1.0)

func _init(p_size: Vector2 = Vector2(36, 36), p_color: Color = Color(0.92, 0.94, 0.98, 1.0)) -> void:
	custom_minimum_size = p_size
	size = p_size
	icon_color = p_color
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.5
	if r <= 4.0:
		return

	var num_teeth: int = 8
	var outer_r: float = r * 0.92
	var inner_tooth_r: float = r * 0.62
	var tooth_half_angle: float = PI / float(num_teeth) * 0.42

	for i in range(num_teeth):
		var a: float = (TAU / float(num_teeth)) * float(i)
		var a1: float = a - tooth_half_angle
		var a2: float = a + tooth_half_angle
		var a3: float = a + tooth_half_angle * 1.28
		var a4: float = a - tooth_half_angle * 1.28
		var poly := PackedVector2Array([
			c + Vector2(cos(a1), sin(a1)) * outer_r,
			c + Vector2(cos(a2), sin(a2)) * outer_r,
			c + Vector2(cos(a3), sin(a3)) * inner_tooth_r,
			c + Vector2(cos(a4), sin(a4)) * inner_tooth_r,
		])
		draw_colored_polygon(poly, icon_color)

	# Gear ring with hollow center
	var ring_radius: float = r * 0.50
	var ring_width: float = maxf(2.5, r * 0.36)
	draw_arc(c, ring_radius, 0.0, TAU, 32, icon_color, ring_width, true)
