class_name GoldSheetCardPreview
extends Control

const MAX_TILT := CardTiltFx.MAX_TILT
const TILT_SMOOTH := CardTiltFx.TILT_SMOOTH
const SCALE_SMOOTH := CardTiltFx.SCALE_SMOOTH
const TILT_STRENGTH := CardTiltFx.TILT_STRENGTH
const MAX_ROT := CardTiltFx.MAX_ROT
const MAX_DIP_X := CardTiltFx.MAX_DIP_X
const MAX_DIP_Y := CardTiltFx.MAX_DIP_Y
const FORESHORTEN_X := CardTiltFx.FORESHORTEN_X
const FORESHORTEN_Y := CardTiltFx.FORESHORTEN_Y

const METAL_PRESETS := {
	"gold": {
		"c0": Color(0.24, 0.16, 0.03),
		"c1": Color(0.56, 0.40, 0.09),
		"c2": Color(0.84, 0.66, 0.22),
		"c3": Color(0.97, 0.87, 0.50),
		"c4": Color(1.00, 0.97, 0.84),
		"rim": Color(1.00, 0.96, 0.78),
		"tint": Vector3(0.035, 0.02, -0.015)
	},
	"silver": {
		"c0": Color(0.26, 0.29, 0.35),
		"c1": Color(0.52, 0.56, 0.64),
		"c2": Color(0.76, 0.80, 0.87),
		"c3": Color(0.93, 0.95, 0.99),
		"c4": Color(1.00, 1.00, 1.00),
		"rim": Color(1.00, 1.00, 1.00),
		"tint": Vector3(-0.012, 0.0, 0.022)
	}
}

static var _metal_shader: Shader = null

var _card_size: Vector2 = Vector2(142, 199)
var _hover_scale_max: float = 1.09
var _metal_variant: String = "gold"
var _base_z_index: int = 0

var _shadow_panel: Panel = null
var _pivot_node: Node2D = null
var _metal_rect: ColorRect = null
var _metal_mat: ShaderMaterial = null

var _is_hovered: bool = false
var _current_tilt: Vector2 = Vector2.ZERO
var _current_cursor: Vector2 = Vector2(0.5, 0.5)
var _current_hover: float = 0.0
var _current_scale: float = 1.0

static func _get_metal_shader() -> Shader:
	if _metal_shader != null:
		return _metal_shader
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;

uniform vec2 tilt = vec2(0.0, 0.0);
uniform vec2 cursor_pos = vec2(0.5, 0.5);
uniform float hover_amount = 0.0;
uniform float aspect = 0.714;

uniform vec4 c0 : source_color = vec4(0.18, 0.12, 0.02, 1.0);
uniform vec4 c1 : source_color = vec4(0.48, 0.34, 0.07, 1.0);
uniform vec4 c2 : source_color = vec4(0.76, 0.59, 0.17, 1.0);
uniform vec4 c3 : source_color = vec4(0.95, 0.83, 0.44, 1.0);
uniform vec4 c4 : source_color = vec4(1.00, 0.96, 0.78, 1.0);
uniform vec4 rim_hi : source_color = vec4(1.00, 0.95, 0.74, 1.0);
uniform vec3 streak_tint = vec3(0.04, 0.025, -0.02);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float rounded_box_sdf(vec2 uv, float card_aspect, float inset, float radius) {
	vec2 p = (uv - 0.5) * vec2(card_aspect, 1.0);
	vec2 half_ext = vec2(card_aspect * 0.5 - inset, 0.5 - inset);
	vec2 q = abs(p) - (half_ext - vec2(radius));
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

vec3 metal_ramp(float v) {
	float t = clamp(v, 0.0, 1.0);
	if (t < 0.25) return mix(c0.rgb, c1.rgb, t / 0.25);
	if (t < 0.52) return mix(c1.rgb, c2.rgb, (t - 0.25) / 0.27);
	if (t < 0.80) return mix(c2.rgb, c3.rgb, (t - 0.52) / 0.28);
	return mix(c3.rgb, c4.rgb, (t - 0.80) / 0.20);
}

void fragment() {
	float sdf = rounded_box_sdf(UV, aspect, 0.005, 0.074);
	float outer_mask = 1.0 - smoothstep(-0.008, 0.004, sdf);
	if (outer_mask <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		// Smooth polished metal coordinates shifted by tilt (studio horizon reflection feel)
		vec2 p = UV - 0.5;
		vec2 light_shift = vec2(tilt.x * 0.30, tilt.y * 0.22);
		float diag_coord = (p.x * 0.78 - p.y * 0.52) + light_shift.x * 0.65 - light_shift.y * 0.45;

		// Broad silky studio softbox reflections (zero hair-like streaks)
		float base_grad = smoothstep(-0.62, 0.62, p.x * 0.65 + p.y * 0.35 + light_shift.x * 0.7);
		float primary_band = exp(-pow((diag_coord + 0.14) * 3.1, 2.0)) * 0.44;
		float secondary_band = exp(-pow((diag_coord - 0.34) * 4.8, 2.0)) * 0.26;
		float dark_horizon = exp(-pow((diag_coord - 0.08) * 5.2, 2.0)) * 0.22;
		float soft_glow = exp(-dot((p - vec2(0.18 - light_shift.x * 0.5, -0.22 - light_shift.y * 0.5)) * vec2(aspect, 1.0), (p - vec2(0.18 - light_shift.x * 0.5, -0.22 - light_shift.y * 0.5)) * vec2(aspect, 1.0)) * 3.2) * 0.20;

		// Ultra-subtle isotropic satin smoothness (barely perceptible, never looks like hair)
		float silk_var = noise2(vec2(UV.x * 6.5 + 3.1, UV.y * 6.5 + 1.7)) - 0.5;
		float fine_satin = noise2(vec2(UV.x * 28.0 + 7.4, UV.y * 28.0 + 2.3)) - 0.5;
		float micro_sheen = (hash21(floor(UV * vec2(180.0, 250.0))) - 0.5) * 0.010;

		float lum = 0.26 + base_grad * 0.34 + primary_band + secondary_band - dark_horizon + soft_glow;
		lum += silk_var * 0.032 + fine_satin * 0.014 + micro_sheen;

		// Smooth 3D tilt shading
		vec3 light_dir = normalize(vec3(0.24, -0.66, 0.71));
		vec3 card_n = normalize(vec3(-tilt.x * 0.52, tilt.y * 0.62, 1.0));
		float delta_light = dot(card_n, light_dir) - light_dir.z;
		lum += delta_light * 0.48 * hover_amount;
		lum = clamp(lum, 0.05, 1.0);

		vec3 metal_col = metal_ramp(lum);
		metal_col += streak_tint * (silk_var * 0.65 + (primary_band - dark_horizon) * 0.35);

		// Crisp double-step chamfered edge reflection (polished cut metal bevel)
		float inner_bevel = smoothstep(-0.026, -0.010, sdf) * (1.0 - smoothstep(-0.010, -0.002, sdf));
		float rim_bright = smoothstep(-0.014, -0.005, sdf) * (1.0 - smoothstep(-0.005, 0.002, sdf));
		float edge_light = clamp(0.55 + (0.5 - UV.y) * 0.58 + (UV.x - 0.5) * 0.42 + tilt.x * 0.38 - tilt.y * 0.38, 0.14, 1.0);
		metal_col = mix(metal_col, c0.rgb, inner_bevel * (0.28 * (1.0 - edge_light * 0.55)));
		metal_col = mix(metal_col, rim_hi.rgb, rim_bright * 0.72 * edge_light);

		// Smooth mirror-like white sweeping sheen (matches Wild / +4 cards cleanly)
		float sweep_pos = fract(TIME * 0.24) * 2.6 - 0.8;
		float diag = UV.x * 0.65 + UV.y * 0.35;
		float main_sweep = exp(-pow((diag - sweep_pos) * 7.2, 2.0)) * 0.56;
		float trail_sweep = exp(-pow((diag - (sweep_pos - 0.17)) * 14.0, 2.0)) * 0.22;
		float ambient_shine = main_sweep + trail_sweep;

		vec2 refl_center = mix(vec2(0.5), clamp(cursor_pos, vec2(0.0), vec2(1.0)), hover_amount);
		vec2 d_cur = (UV - refl_center) * vec2(aspect, 1.0);
		float spec_spot = exp(-dot(d_cur, d_cur) * 6.0) * (0.36 * hover_amount);
		float tilt_band_pos = 0.5 + (tilt.x * 0.38 + tilt.y * 0.28);
		float tilt_streak = exp(-pow((diag - tilt_band_pos) * 5.2, 2.0)) * (0.30 * hover_amount);

		float white_shine = clamp(ambient_shine + spec_spot + tilt_streak, 0.0, 0.84);
		vec3 final_col = mix(metal_col, vec3(1.0, 1.0, 1.0), white_shine);

		COLOR = vec4(clamp(final_col, vec3(0.0), vec3(1.0)), outer_mask * COLOR.a);
	}
}
"""
	_metal_shader = sh
	return _metal_shader

func _init(min_size: Vector2 = Vector2(142, 199), hover_scale_max: float = 1.09, metal_variant: String = "gold") -> void:
	_card_size = min_size
	_hover_scale_max = maxf(1.0, hover_scale_max)
	_metal_variant = metal_variant if METAL_PRESETS.has(metal_variant) else "gold"
	custom_minimum_size = min_size
	size = min_size
	clip_contents = false
	mouse_filter = Control.MOUSE_FILTER_PASS
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_base_z_index = z_index
	_build_layers()

func _build_layers() -> void:
	var half: Vector2 = _card_size * 0.5

	_shadow_panel = Panel.new()
	_shadow_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow_panel.size = _card_size - Vector2(12.0, 12.0)
	_shadow_panel.position = Vector2(6.0, 6.0)
	_shadow_panel.visible = false
	_shadow_panel.modulate.a = 0.0
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.0, 0.0, 0.0, 0.24)
	ssb.set_corner_radius_all(int(clampf(_card_size.x * 0.08, 8.0, 18.0)))
	ssb.shadow_color = Color(0.0, 0.0, 0.0, 0.32)
	ssb.shadow_size = 16
	ssb.shadow_offset = Vector2(0.0, 2.0)
	_shadow_panel.add_theme_stylebox_override("panel", ssb)
	add_child(_shadow_panel)

	_pivot_node = Node2D.new()
	_pivot_node.position = half
	add_child(_pivot_node)

	_metal_mat = ShaderMaterial.new()
	_metal_mat.shader = _get_metal_shader()
	_metal_mat.set_shader_parameter("tilt", Vector2.ZERO)
	_metal_mat.set_shader_parameter("cursor_pos", Vector2(0.5, 0.5))
	_metal_mat.set_shader_parameter("hover_amount", 0.0)
	_metal_mat.set_shader_parameter("aspect", _card_size.x / maxf(1.0, _card_size.y))
	_apply_variant_uniforms()

	_metal_rect = ColorRect.new()
	_metal_rect.position = -half
	_metal_rect.size = _card_size
	_metal_rect.color = Color.WHITE
	_metal_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_metal_rect.material = _metal_mat
	_pivot_node.add_child(_metal_rect)

func _apply_variant_uniforms() -> void:
	if _metal_mat == null:
		return
	var p: Dictionary = METAL_PRESETS.get(_metal_variant, METAL_PRESETS["gold"])
	_metal_mat.set_shader_parameter("c0", p["c0"])
	_metal_mat.set_shader_parameter("c1", p["c1"])
	_metal_mat.set_shader_parameter("c2", p["c2"])
	_metal_mat.set_shader_parameter("c3", p["c3"])
	_metal_mat.set_shader_parameter("c4", p["c4"])
	_metal_mat.set_shader_parameter("rim_hi", p["rim"])
	_metal_mat.set_shader_parameter("streak_tint", p["tint"])

func _ready() -> void:
	pivot_offset = _card_size * 0.5
	mouse_entered.connect(func() -> void: _is_hovered = true)
	mouse_exited.connect(func() -> void: _is_hovered = false)
	set_process(true)

func _process(delta: float) -> void:
	var ctrl_size: Vector2 = size if size.x >= 1.0 and size.y >= 1.0 else _card_size
	var local_mouse: Vector2 = get_local_mouse_position()
	var inside_rect: bool = Rect2(Vector2.ZERO, ctrl_size).has_point(local_mouse)
	var vp := get_viewport()
	var top_ctrl: Control = vp.gui_get_hovered_control() if vp != null else null
	var blocked: bool = (top_ctrl != null and top_ctrl != self and not is_ancestor_of(top_ctrl))
	var active_hover: bool = (_is_hovered or inside_rect) and inside_rect and not blocked

	var tilt_enabled: bool = AppOverlay.card_tilt_enabled
	var target_hover: float = 1.0 if active_hover else 0.0
	var target_tilt: Vector2 = Vector2.ZERO
	var target_cursor: Vector2 = Vector2(0.5, 0.5)
	var target_scale: float = _hover_scale_max if active_hover else 1.0

	if active_hover:
		var nx: float = clampf(local_mouse.x / maxf(1.0, ctrl_size.x), 0.0, 1.0)
		var ny: float = clampf(local_mouse.y / maxf(1.0, ctrl_size.y), 0.0, 1.0)
		target_cursor = Vector2(nx, ny)
		if tilt_enabled:
			target_tilt = Vector2((nx - 0.5) * 2.0 * MAX_TILT, (ny - 0.5) * 2.0 * MAX_TILT)

	var t_alpha: float = clampf(delta * TILT_SMOOTH, 0.0, 1.0)
	_current_tilt = _current_tilt.lerp(target_tilt, t_alpha)
	_current_cursor = _current_cursor.lerp(target_cursor, t_alpha)
	_current_hover = lerpf(_current_hover, target_hover, t_alpha)

	var eff_tilt: Vector2 = _current_tilt if tilt_enabled else Vector2.ZERO
	var tilt_len: float = eff_tilt.length()
	var motion_tilt: Vector2 = eff_tilt / lerpf(1.0, tilt_len, 0.6) if tilt_len > 1.0 else eff_tilt
	var strength: float = TILT_STRENGTH if tilt_enabled else 1.0
	var half: Vector2 = _card_size * 0.5

	if _pivot_node != null:
		_pivot_node.position = half + Vector2(motion_tilt.x * MAX_DIP_X * strength, motion_tilt.y * MAX_DIP_Y * strength)
		_pivot_node.scale = Vector2(
			1.0 - absf(motion_tilt.x) * clampf(FORESHORTEN_X * strength, 0.0, 0.28),
			1.0 - absf(motion_tilt.y) * clampf(FORESHORTEN_Y * strength, 0.0, 0.28)
		)
		_pivot_node.rotation = motion_tilt.x * motion_tilt.y * MAX_ROT * strength

	if _shadow_panel != null:
		if _current_hover > 0.01:
			_shadow_panel.visible = true
			_shadow_panel.modulate.a = _current_hover * 0.72
			_shadow_panel.position = Vector2(6.0, 6.0) + Vector2(-motion_tilt.x * 4.5 * TILT_STRENGTH, -motion_tilt.y * 4.5 * TILT_STRENGTH + 4.0 * _current_hover)
		else:
			_shadow_panel.visible = false

	if _metal_mat != null:
		_metal_mat.set_shader_parameter("tilt", eff_tilt)
		_metal_mat.set_shader_parameter("cursor_pos", _current_cursor)
		_metal_mat.set_shader_parameter("hover_amount", _current_hover)

	if _hover_scale_max > 1.001:
		var s_alpha: float = clampf(delta * SCALE_SMOOTH, 0.0, 1.0)
		_current_scale = lerpf(_current_scale, target_scale, s_alpha)
		pivot_offset = ctrl_size * 0.5
		scale = Vector2(_current_scale, _current_scale)
		z_index = (_base_z_index + 6) if _current_scale > 1.006 else _base_z_index
