class_name TurnFocusFx
extends RefCounted

# Draws a soft radial glow directly behind the central deck/direction ring
class _DeckAuraControl:
	extends Control

	var glow_alpha: float = 0.0:
		set(v):
			glow_alpha = clampf(v, 0.0, 1.0)
			visible = (glow_alpha > 0.005)
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false

	func _draw() -> void:
		if glow_alpha <= 0.005:
			return
		var center: Vector2 = size * 0.5
		var max_r: float = minf(center.x, center.y)
		# Layered soft translucent discs emulate a smooth radial glow in GL Compatibility
		var steps: int = 8
		for i in range(steps, 0, -1):
			var t: float = float(i) / float(steps)
			var r: float = max_r * (0.48 + 0.52 * t)
			var ring_a: float = glow_alpha * (1.0 - t) * (1.0 - t) * 0.28 + glow_alpha * 0.03
			var col := Color(1.0, 0.84, 0.16, clampf(ring_a, 0.0, 0.55))
			draw_circle(center, r, col)
		# Crisp warm halo ring around the outer edge of the card pile
		draw_arc(center, max_r * 0.72, 0.0, TAU, 48, Color(1.0, 0.88, 0.28, glow_alpha * 0.42), 6.0, true)

var _owner: Node = null
var _edge_layer: CanvasLayer = null
var _edge_rect: ColorRect = null
var _edge_mat: ShaderMaterial = null
var _deck_aura: _DeckAuraControl = null

var _is_active: bool = false
var _edge_tween: Tween = null
var _deck_tween: Tween = null
var _edge_strength: float = 0.0
var _deck_strength: float = 0.0

func _init(owner: Node2D, insert_before_node: Node) -> void:
	_owner = owner
	if owner == null:
		return

	# 1. Soft radial golden glow underneath the central card & DirectionIndicator
	_deck_aura = _DeckAuraControl.new()
	_deck_aura.name = "TurnDeckAura"
	var aura_size := Vector2(680.0, 680.0)
	_deck_aura.custom_minimum_size = aura_size
	_deck_aura.size = aura_size
	_deck_aura.position = Vector2(807.0 + 150.0 - aura_size.x * 0.5, 257.0 + 210.0 - aura_size.y * 0.5)
	_deck_aura.z_index = -1
	owner.add_child(_deck_aura)
	if insert_before_node != null and insert_before_node.get_parent() == owner:
		owner.move_child(_deck_aura, insert_before_node.get_index())

	# 2. Full-screen golden edge vignette flash (behind UI modals, never blocks clicks)
	_edge_layer = CanvasLayer.new()
	_edge_layer.name = "TurnEdgeFlashLayer"
	_edge_layer.layer = 5
	owner.add_child(_edge_layer)

	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
uniform vec4 glow_color : source_color = vec4(1.0, 0.82, 0.16, 1.0);
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * vec2(2.0, 2.0);
	float dist = length(centered * vec2(0.95, 1.05));
	float vig = smoothstep(0.58, 1.38, dist);
	float alpha = vig * vig * intensity;
	COLOR = vec4(glow_color.rgb, clamp(alpha, 0.0, 0.65));
}
"""
	_edge_mat = ShaderMaterial.new()
	_edge_mat.shader = shader
	_edge_mat.set_shader_parameter("intensity", 0.0)

	_edge_rect = ColorRect.new()
	_edge_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_edge_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge_rect.material = _edge_mat
	_edge_rect.visible = false
	_edge_layer.add_child(_edge_rect)

func set_my_turn(is_my_turn: bool) -> void:
	if is_my_turn == _is_active:
		return
	_is_active = is_my_turn
	_kill_tweens()
	if _owner == null or not is_instance_valid(_owner):
		return

	if is_my_turn:
		_play_enter_flash_then_pulse()
	else:
		_fade_out()

func _play_enter_flash_then_pulse() -> void:
	if _edge_rect != null:
		_edge_rect.visible = true
	if _deck_aura != null:
		_deck_aura.visible = true

	# Crisp burst flash on turn start, then settle into gentle breathing pulse
	_edge_tween = _owner.create_tween()
	_edge_tween.tween_method(_set_edge_strength, _edge_strength, 0.62, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_edge_tween.tween_method(_set_edge_strength, 0.62, 0.14, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_edge_tween.tween_callback(_start_edge_loop)

	_deck_tween = _owner.create_tween()
	_deck_tween.tween_method(_set_deck_strength, _deck_strength, 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_deck_tween.tween_method(_set_deck_strength, 1.0, 0.48, 0.50).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_deck_tween.tween_callback(_start_deck_loop)

func _start_edge_loop() -> void:
	if not _is_active or _owner == null or not is_instance_valid(_owner):
		return
	if _edge_tween != null:
		_edge_tween.kill()
	_edge_tween = _owner.create_tween().set_loops()
	_edge_tween.tween_method(_set_edge_strength, 0.14, 0.28, 0.95).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_edge_tween.tween_method(_set_edge_strength, 0.28, 0.14, 0.95).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _start_deck_loop() -> void:
	if not _is_active or _owner == null or not is_instance_valid(_owner):
		return
	if _deck_tween != null:
		_deck_tween.kill()
	_deck_tween = _owner.create_tween().set_loops()
	_deck_tween.tween_method(_set_deck_strength, 0.48, 0.92, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_deck_tween.tween_method(_set_deck_strength, 0.92, 0.48, 0.85).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _fade_out() -> void:
	if _edge_strength > 0.005:
		_edge_tween = _owner.create_tween()
		_edge_tween.tween_method(_set_edge_strength, _edge_strength, 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_set_edge_strength(0.0)
	if _deck_strength > 0.005:
		_deck_tween = _owner.create_tween()
		_deck_tween.tween_method(_set_deck_strength, _deck_strength, 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_set_deck_strength(0.0)

func _set_edge_strength(val: float) -> void:
	_edge_strength = clampf(val, 0.0, 1.0)
	if _edge_mat != null:
		_edge_mat.set_shader_parameter("intensity", _edge_strength)
	if _edge_rect != null:
		_edge_rect.visible = (_edge_strength > 0.005)

func _set_deck_strength(val: float) -> void:
	_deck_strength = clampf(val, 0.0, 1.0)
	if _deck_aura != null:
		_deck_aura.glow_alpha = _deck_strength

func _kill_tweens() -> void:
	if _edge_tween != null and _edge_tween.is_valid():
		_edge_tween.kill()
	_edge_tween = null
	if _deck_tween != null and _deck_tween.is_valid():
		_deck_tween.kill()
	_deck_tween = null
