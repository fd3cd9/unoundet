class_name StatBadgeIcon
extends Control

enum BadgeType {
	TROPHY,
	LOSS_CROSS
}

var badge_type: int = BadgeType.TROPHY

func _init(p_type: int = BadgeType.TROPHY, p_size: Vector2 = Vector2(18, 18)) -> void:
	badge_type = p_type
	custom_minimum_size = p_size
	size = p_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if badge_type == BadgeType.TROPHY:
		var gold := Color(1.0, 0.84, 0.16)
		var dark_gold := Color(0.78, 0.56, 0.06)
		# Cup bowl
		var cup := PackedVector2Array([
			Vector2(w * 0.22, h * 0.14),
			Vector2(w * 0.78, h * 0.14),
			Vector2(w * 0.68, h * 0.56),
			Vector2(w * 0.32, h * 0.56)
		])
		draw_colored_polygon(cup, gold)
		# Handles
		var handle_w: float = maxf(2.0, minf(w, h) * 0.11)
		draw_arc(Vector2(w * 0.22, h * 0.32), w * 0.12, PI * 0.5, PI * 1.5, 10, dark_gold, handle_w, true)
		draw_arc(Vector2(w * 0.78, h * 0.32), w * 0.12, -PI * 0.5, PI * 0.5, 10, dark_gold, handle_w, true)
		# Stem & base
		draw_rect(Rect2(w * 0.43, h * 0.56, w * 0.14, h * 0.20), dark_gold)
		draw_rect(Rect2(w * 0.26, h * 0.76, w * 0.48, h * 0.14), gold)
	else:
		var red := Color(0.96, 0.24, 0.24)
		var pad: float = minf(w, h) * 0.2
		var cross_w: float = maxf(3.0, minf(w, h) * 0.17)
		draw_line(Vector2(pad, pad), Vector2(w - pad, h - pad), red, cross_w, true)
		draw_line(Vector2(w - pad, pad), Vector2(pad, h - pad), red, cross_w, true)
