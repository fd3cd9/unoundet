class_name TradeTokenBadge
extends Control

var has_token: bool = true
var cooldown: int = 0

func _init(p_has_token: bool = true, p_cooldown: int = 0, p_size: Vector2 = Vector2(26, 26)) -> void:
	has_token = p_has_token
	cooldown = maxi(0, p_cooldown)
	custom_minimum_size = p_size
	size = p_size
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_PASS
	_update_tooltip()

func set_token_state(p_has_token: bool, p_cooldown: int = 0) -> void:
	var new_cd: int = maxi(0, p_cooldown)
	if has_token == p_has_token and cooldown == new_cd:
		return
	has_token = p_has_token
	cooldown = new_cd
	_update_tooltip()
	queue_redraw()

func _update_tooltip() -> void:
	if has_token:
		tooltip_text = tr("Return Trade token ready (1/1)")
	elif cooldown > 0:
		tooltip_text = tr("Return Trade token empty (%d of your turns to recharge, or accept a trade)") % cooldown
	else:
		tooltip_text = tr("Return Trade token empty")

func _draw() -> void:
	var c: Vector2 = size * 0.5
	var r: float = minf(size.x, size.y) * 0.44
	if r <= 2.0:
		return

	if has_token:
		draw_circle(c, r, Color(0.14, 0.52, 0.88, 0.96))
		draw_arc(c, r, 0.0, TAU, 28, Color(0.72, 0.90, 1.0, 1.0), maxf(1.6, r * 0.14), true)

		# Crisp curved return arrow (↪)
		var stroke: float = maxf(1.8, r * 0.17)
		var col: Color = Color.WHITE
		var arc_center: Vector2 = c + Vector2(-r * 0.10, -r * 0.04)
		var ar: float = r * 0.27
		draw_arc(arc_center, ar, PI * 0.5, PI * 1.5, 16, col, stroke, true)
		draw_line(
			arc_center + Vector2(0.0, -ar),
			arc_center + Vector2(r * 0.26, -ar),
			col,
			stroke,
			true
		)
		var y_bot: float = arc_center.y + ar
		var x_tip: float = c.x + r * 0.44
		draw_line(
			Vector2(arc_center.x, y_bot),
			Vector2(x_tip - r * 0.05, y_bot),
			col,
			stroke,
			true
		)
		var head_len: float = r * 0.25
		var head_half: float = r * 0.21
		draw_line(Vector2(x_tip, y_bot), Vector2(x_tip - head_len, y_bot - head_half), col, stroke, true)
		draw_line(Vector2(x_tip, y_bot), Vector2(x_tip - head_len, y_bot + head_half), col, stroke, true)
	else:
		draw_circle(c, r, Color(0.08, 0.10, 0.15, 0.42))
		draw_arc(c, r, 0.0, TAU, 28, Color(0.58, 0.64, 0.76, 0.65), maxf(1.6, r * 0.15), true)
