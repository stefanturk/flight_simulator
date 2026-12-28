class_name Film
extends CanvasLayer
## Glow, colour, lens, and shock waves: everything done to the finished picture.

var _m := ShaderMaterial.new()
var _waves: Array = [] # [world position, age, strength, size]
var _rush := 0.0


func _ready() -> void:
	layer = 0 # over the world, under the display
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_m.shader = load("res://src/film.gdshader")
	r.material = _m
	add_child(r)


## Bright things bleed light. Set once on the world's environment.
static func glow(env: Environment) -> void:
	env.glow_enabled = true
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_intensity = 0.55
	env.glow_strength = 1.0
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 3.0
	env.glow_hdr_scale = 1.2
	env.glow_hdr_luminance_cap = 18.0
	for i in 7: env.set_glow_level(i, [0.0, 0.9, 1.0, 0.9, 0.0, 0.0, 0.0][i])


## An explosion bends the picture as its wave passes.
func wave(at: Vector3, size: float) -> void:
	if _waves.size() > 3: _waves.pop_front()
	_waves.append([at, 0.0, size])


func update(dt: float, moved: Vector3, cam: Camera3D, sun: Vector3, sun_tone: Vector3, f: Flight) -> void:
	var s := cam.get_viewport().get_visible_rect().size
	var ahead := -cam.global_basis.z
	var up_there := cam.global_position + sun * 10000.0
	var k := smoothstep(0.35, 0.7, ahead.dot(sun)) * smoothstep(-0.03, 0.03, sun.y)
	var at := cam.unproject_position(up_there) / s if k > 0.0 else Vector2.ZERO
	k *= smoothstep(-0.02, 0.04, minf(minf(at.x, 1.0 - at.x), minf(at.y, 1.0 - at.y)))
	_m.set_shader_parameter(&"sun", Vector3(at.x, at.y, k))
	_m.set_shader_parameter(&"sun_color", sun_tone)
	_m.set_shader_parameter(&"aspect", s.x / s.y)
	_m.set_shader_parameter(&"wet", 1.0 if cam.global_position.y < -0.5 else 0.0)
	var want := 0.0
	if f: want = clampf((f.vel.length() - 190.0) / 260.0, 0.0, 0.7) + (0.3 if f.boosting else 0.0) + (0.5 if f.slinging > 0.0 else 0.0) + f.warp * 0.6
	_rush = lerpf(_rush, minf(want, 1.0), 1.0 - exp(-3.0 * dt))
	_m.set_shader_parameter(&"rush", _rush)
	var list := PackedVector4Array()
	for w in _waves:
		w[0] -= moved
		w[1] += dt
		var far: float = maxf(cam.global_position.distance_to(w[0]), 12.0)
		var fade: float = 1.0 - w[1] / 0.8
		if fade <= 0.0 or cam.is_position_behind(w[0]): list.append(Vector4.ZERO)
		else:
			var p := cam.unproject_position(w[0]) / s
			var tall := 2.0 * far * tan(deg_to_rad(cam.fov) * 0.5)
			var wide: float = w[2] * (20.0 + 260.0 * w[1])
			list.append(Vector4(p.x, p.y, wide / tall, minf(w[2] * 9.0 / tall, 0.035) * fade * fade))
	while list.size() < 4: list.append(Vector4.ZERO)
	_m.set_shader_parameter(&"waves", list)
	_waves = _waves.filter(func(w: Array) -> bool: return w[1] < 0.8)
