class_name CardTiltFx
extends Control

const MAX_TILT := 1.0
const TILT_SMOOTH := 16.0
const SCALE_SMOOTH := 16.0
const TILT_STRENGTH := 1.5
const MAX_ROT := 0.014
const MAX_DIP_X := 4.5
const MAX_DIP_Y := 5.5
const FORESHORTEN_X := 0.050
const FORESHORTEN_Y := 0.046

static var _fx_shader: Shader = null

var _card: Card = null
var _card_size: Vector2 = Vector2(180, 252)
var _font_sz: int = 38
var _hover_ctrl: Control = null
var _hover_scale_max: float = 1.08
var _manage_z_index: bool = true
var _base_z_index: int = 0
var _is_glossy: bool = false

var _shadow_panel: Panel = null
var _pivot_node: Node2D = null
var _fx_rect: ColorRect = null
var _fx_mat: ShaderMaterial = null

var _is_hovered: bool = false
var _current_tilt: Vector2 = Vector2.ZERO # -1..1
var _current_cursor: Vector2 = Vector2(0.5, 0.5)
var _current_hover: float = 0.0
var _current_scale: float = 1.0

static func _get_fx_shader() -> Shader:
	if _fx_shader != null:
		return _fx_shader
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;

uniform vec2 tilt = vec2(0.0, 0.0);
uniform vec2 cursor_pos = vec2(0.5, 0.5);
uniform float hover_amount = 0.0;
uniform float glossy = 0.0;
uniform float aspect = 0.714;
uniform sampler2D card_mask : filter_linear, repeat_disable;
uniform float use_card_mask = 0.0;
const float LIGHT_STRENGTH = 1.7;

float rounded_box_mask(vec2 uv, float card_aspect, vec2 half_ext, float radius) {
	vec2 p = (uv - 0.5) * vec2(card_aspect, 1.0);
	vec2 q = abs(p) - (half_ext - vec2(radius));
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
	return 1.0 - smoothstep(-0.004, 0.001, d);
}

void fragment() {
	float tilt_mask = 0.0;
	if (use_card_mask > 0.5) {
		float border_a = texture(card_mask, UV).a;
		tilt_mask = smoothstep(0.45, 0.98, border_a);
	} else {
		vec2 card_half = vec2(aspect * (100.0 / 210.0), 140.0 / 297.0);
		tilt_mask = rounded_box_mask(UV, aspect, card_half, 20.0 / 297.0);
	}
	if (tilt_mask <= 0.001) {
		COLOR = vec4(0.0);
	} else {
		// Static overhead light above and slightly in front of the card
		vec3 light_dir = normalize(vec3(0.0, -0.75, 0.66));
		vec3 card_n = normalize(vec3(-tilt.x * 0.45, tilt.y * 0.65, 1.0));
		float delta_light = dot(card_n, light_dir) - light_dir.z;
		float edge_grad = -(UV.x - 0.5) * tilt.x * 0.14 - (UV.y - 0.5) * tilt.y * 0.06;
		float net_light = delta_light + edge_grad;

		float shade_amt = clamp(-net_light * 0.56 * LIGHT_STRENGTH * hover_amount, 0.0, 0.61);
		float light_amt = clamp(net_light * 0.54 * LIGHT_STRENGTH * hover_amount, 0.0, 0.44);

		vec3 out_rgb = vec3(1.0);
		float out_a = light_amt * tilt_mask;

		if (shade_amt > light_amt) {
			out_rgb = vec3(0.0);
			out_a = shade_amt * tilt_mask;
		}

		if (glossy > 0.5) {
			vec2 inner_half = vec2(aspect * 0.5 - 0.044, 0.5 - 0.044);
			float gloss_mask = rounded_box_mask(UV, aspect, inner_half, 0.055) * tilt_mask;
			float sweep_pos = fract(TIME * 0.22) * 2.6 - 0.8;
			float diag = UV.x * 0.65 + UV.y * 0.35;
			float ambient_band = exp(-pow((diag - sweep_pos) * 7.5, 2.0)) * 0.14;

			vec2 refl_center = mix(vec2(0.5), clamp(cursor_pos, vec2(0.0), vec2(1.0)), hover_amount);
			vec2 d_cur = (UV - refl_center) * vec2(aspect, 1.0);
			float spec_spot = exp(-dot(d_cur, d_cur) * 5.0) * (0.24 * hover_amount);

			float tilt_band_pos = 0.5 + (tilt.x * 0.36 + tilt.y * 0.26);
			float foil_streak = exp(-pow((diag - tilt_band_pos) * 5.2, 2.0)) * (0.28 * hover_amount);

			float prism_phase = (UV.x - UV.y) * 5.0 + tilt.x * 2.2 - tilt.y * 1.8;
			vec3 prism = 0.55 + 0.45 * cos(prism_phase + vec3(0.0, 2.094, 4.188));

			float gloss_a = clamp(ambient_band + spec_spot + foil_streak, 0.0, 0.42) * gloss_mask;
			vec3 gloss_rgb = mix(vec3(1.0), prism, 0.34);

			if (gloss_a > 0.005) {
				out_rgb = mix(out_rgb, gloss_rgb, clamp(gloss_a / max(0.001, out_a + gloss_a), 0.0, 1.0));
				out_a = clamp(out_a + gloss_a * 0.85, 0.0, max(0.48, out_a));
			}
		}

		COLOR = vec4(out_rgb * COLOR.rgb, out_a * COLOR.a);
	}
}
"""
	_fx_shader = sh
	return _fx_shader

func _init(
	card: Card,
	min_size: Vector2,
	font_sz: int,
	hover_ctrl: Control = null,
	hover_scale_max: float = 1.08,
	manage_z_index: bool = true
) -> void:
	_card = card
	_card_size = min_size
	_font_sz = font_sz
	_hover_ctrl = hover_ctrl
	_hover_scale_max = maxf(1.0, hover_scale_max)
	_manage_z_index = manage_z_index
	if card != null:
		_is_glossy = CardCatalog.is_glossy(card.weight)

	custom_minimum_size = min_size
	size = min_size
	clip_contents = false

	if _hover_ctrl == null:
		_hover_ctrl = self
		mouse_filter = Control.MOUSE_FILTER_PASS
	else:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_hover_ctrl.clip_contents = false

	_base_z_index = _hover_ctrl.z_index

	_build_layers()

func _get_shadow_base_pos() -> Vector2:
	return Vector2(_card_size.x * (5.0 / 210.0) + 2.0, _card_size.y * (8.5 / 297.0) + 2.0)

func _build_layers() -> void:
	var half: Vector2 = _card_size * 0.5
	var shadow_pos: Vector2 = _get_shadow_base_pos()
	var shadow_sz := Vector2(
		maxf(4.0, _card_size.x * (200.0 / 210.0) - 4.0),
		maxf(4.0, _card_size.y * (280.0 / 297.0) - 4.0)
	)

	# 1. Soft drop shadow strictly BEHIND the card
	_shadow_panel = Panel.new()
	_shadow_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow_panel.size = shadow_sz
	_shadow_panel.position = shadow_pos
	_shadow_panel.visible = false
	_shadow_panel.modulate.a = 0.0
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.0, 0.0, 0.0, 0.16)
	ssb.set_corner_radius_all(int(clampf(_card_size.x * 0.08, 8.0, 18.0)))
	ssb.shadow_color = Color(0.0, 0.0, 0.0, 0.22)
	ssb.shadow_size = 16
	ssb.shadow_offset = Vector2(0.0, 2.0)
	_shadow_panel.add_theme_stylebox_override("panel", ssb)
	add_child(_shadow_panel)

	# 2. Pivot Node2D centered on the card for smooth 2D tilt/skew/foreshortening
	_pivot_node = Node2D.new()
	_pivot_node.position = half
	add_child(_pivot_node)

	# 3. Native crisp CardVisualFactory control with rasterized text for smooth tilt
	var inner := CardVisualFactory.create_card_visual(_card, _card_size, _font_sz, true)
	inner.set_anchors_preset(Control.PRESET_TOP_LEFT)
	inner.position = -half
	inner.size = _card_size
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pivot_node.add_child(inner)

	# 4. Lightweight subtle shading + wild/supercard glossy foil overlay strictly inside card border
	_fx_mat = ShaderMaterial.new()
	_fx_mat.shader = _get_fx_shader()
	_fx_mat.set_shader_parameter("tilt", Vector2.ZERO)
	_fx_mat.set_shader_parameter("cursor_pos", Vector2(0.5, 0.5))
	_fx_mat.set_shader_parameter("hover_amount", 0.0)
	_fx_mat.set_shader_parameter("glossy", 1.0 if _is_glossy else 0.0)
	_fx_mat.set_shader_parameter("aspect", _card_size.x / maxf(1.0, _card_size.y))
	if CardVisualFactory.tex_border != null:
		_fx_mat.set_shader_parameter("card_mask", CardVisualFactory.tex_border)
		_fx_mat.set_shader_parameter("use_card_mask", 1.0)
	else:
		_fx_mat.set_shader_parameter("use_card_mask", 0.0)

	_fx_rect = ColorRect.new()
	_fx_rect.position = -half
	_fx_rect.size = _card_size
	_fx_rect.color = Color.WHITE
	_fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_rect.material = _fx_mat
	_pivot_node.add_child(_fx_rect)

func _ready() -> void:
	if is_instance_valid(_hover_ctrl):
		if _hover_scale_max > 1.001:
			_hover_ctrl.pivot_offset = _card_size * 0.5
		if not _hover_ctrl.mouse_entered.is_connected(_on_hover_entered):
			_hover_ctrl.mouse_entered.connect(_on_hover_entered)
		if not _hover_ctrl.mouse_exited.is_connected(_on_hover_exited):
			_hover_ctrl.mouse_exited.connect(_on_hover_exited)
	set_process(true)

func _on_hover_entered() -> void:
	_is_hovered = true

func _on_hover_exited() -> void:
	_is_hovered = false

func _process(delta: float) -> void:
	if not is_instance_valid(_hover_ctrl):
		return

	var ctrl_size: Vector2 = _hover_ctrl.size
	if ctrl_size.x < 1.0 or ctrl_size.y < 1.0:
		ctrl_size = _card_size

	var local_mouse: Vector2 = _hover_ctrl.get_local_mouse_position()
	var inside_rect: bool = Rect2(Vector2.ZERO, ctrl_size).has_point(local_mouse)
	var vp := get_viewport()
	var top_ctrl: Control = vp.gui_get_hovered_control() if vp != null else null
	var blocked: bool = (top_ctrl != null and top_ctrl != _hover_ctrl and not _hover_ctrl.is_ancestor_of(top_ctrl))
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
	var motion_tilt: Vector2 = eff_tilt
	if tilt_len > 1.0:
		motion_tilt = eff_tilt / lerpf(1.0, tilt_len, 0.6)
	var strength: float = TILT_STRENGTH if tilt_enabled else 1.0
	var half: Vector2 = _card_size * 0.5

	if _pivot_node != null:
		_pivot_node.position = half + Vector2(motion_tilt.x * MAX_DIP_X * strength, motion_tilt.y * MAX_DIP_Y * strength)
		_pivot_node.scale = Vector2(
			1.0 - absf(motion_tilt.x) * clampf(FORESHORTEN_X * strength, 0.0, 0.28),
			1.0 - absf(motion_tilt.y) * clampf(FORESHORTEN_Y * strength, 0.0, 0.28)
		)
		_pivot_node.skew = 0.0
		_pivot_node.rotation = motion_tilt.x * motion_tilt.y * MAX_ROT * strength

	if _shadow_panel != null:
		if _current_hover > 0.01:
			_shadow_panel.visible = true
			_shadow_panel.modulate.a = _current_hover * 0.70
			_shadow_panel.position = _get_shadow_base_pos() + Vector2(-motion_tilt.x * 4.5 * TILT_STRENGTH, -motion_tilt.y * 4.5 * TILT_STRENGTH + 4.0 * _current_hover)
		else:
			_shadow_panel.visible = false

	if _fx_mat != null:
		_fx_mat.set_shader_parameter("tilt", eff_tilt)
		_fx_mat.set_shader_parameter("cursor_pos", _current_cursor)
		_fx_mat.set_shader_parameter("hover_amount", _current_hover)

	if _hover_scale_max > 1.001:
		var s_alpha: float = clampf(delta * SCALE_SMOOTH, 0.0, 1.0)
		_current_scale = lerpf(_current_scale, target_scale, s_alpha)
		_hover_ctrl.pivot_offset = ctrl_size * 0.5
		_hover_ctrl.scale = Vector2(_current_scale, _current_scale)
		if _manage_z_index:
			_hover_ctrl.z_index = (_base_z_index + 6) if _current_scale > 1.006 else _base_z_index
