class_name Oddity
extends Node3D
## Things that have no business being there. One world has a golden banana the size of a tower, another a mirror ball.

var kind := "banana"
var frame: PlanetFrame
var campaign: Campaign
var at := [0.0, 1.0, 0.0]
var axes := Basis.IDENTITY
var got := false
var _spin := 0.0
var _path: Array[Vector3] = []
var _fat: Array[float] = []
var _rays: Array[MeshInstance3D] = []
var _body := Node3D.new()
var _lamps: Array[OmniLight3D] = []
const BALL := 120.0
signal found


func setup(c: Campaign, star: Galaxy.Star) -> void:
	campaign = c
	frame = c.frame
	kind = star.odd
	got = Galaxy.taken.get(star.number, {}).has("Odd")
	var rng := RandomNumberGenerator.new()
	rng.seed = star.seed_ + 99
	var here := [frame.ey[0], frame.ey[1], frame.ey[2]]
	var a := rng.randf_range(-0.8, 0.8)
	var d := minf(rng.randf_range(6000.0, 9000.0), frame.radius * 0.4)
	at = Unit.spot(frame, here, sin(a) * d, -cos(a) * d, 0.0)
	var up := at.duplicate()
	PlanetFrame._normalize(up)
	var y := Vector3(up[0], up[1], up[2])
	var h := await c._probe(PackedVector3Array([y]))
	var high := maxf(h[0], 0.0) + (190.0 if kind == "banana" else 620.0)
	for i in 3: at[i] = float(up[i]) * (frame.radius + high)
	var x := y.cross(Vector3(0.3, 0.5, 0.81)).normalized()
	axes = Basis(x, y, x.cross(y))
	add_child(_body)
	if kind == "banana": _banana()
	else: _ball()


func _banana() -> void:
	var n := 40
	for i in n + 1:
		var f := float(i) / n
		var t := lerpf(-1.15, 1.15, f)
		_path.append(Vector3(sin(t) * 105.0, 95.0 - cos(t) * 105.0, 0))
		var r := 22.0 * pow(sin(PI * clampf(f * 0.86 + 0.07, 0.0, 1.0)), 0.55)
		if f > 0.9: r = lerpf(r, 5.0, smoothstep(0.9, 0.95, f)) # the stalk
		if f < 0.035: r = 5.0
		_fat.append(r)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 30
	for i in n + 1:
		var t := (_path[mini(i + 1, n)] - _path[maxi(i - 1, 0)]).normalized()
		var u := Vector3(0, 0, 1)
		var w := t.cross(u)
		for j in sides + 1:
			var a := TAU * j / sides
			var r := _fat[i] * (1.0 + 0.055 * cos(a * 5.0)) # five soft edges, like the real thing
			var tip := maxf(1.0 - i / 2.0, smoothstep(n * 0.955, float(n), i))
			st.set_color(Color(1.0, 0.70, 0.05).lerp(Color(0.12, 0.08, 0.03), clampf(tip, 0.0, 1.0)))
			st.set_smooth_group(0)
			st.add_vertex(_path[i] + (u * cos(a) + w * sin(a)) * r)
	for i in n:
		for j in sides:
			var a := i * (sides + 1) + j
			for k: int in [a, a + 1, a + sides + 1, a + 1, a + sides + 2, a + sides + 1]: st.add_index(k)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.metallic = 0.85
	m.roughness = 0.24
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = Color(1.0, 0.6, 0.05)
	m.emission_energy_multiplier = 0.06
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	_body.add_child(mi)


func _ball() -> void:
	var s := SphereMesh.new()
	s.radius = BALL
	s.height = BALL * 2.0
	s.radial_segments = 64
	s.rings = 32
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/mirror_ball.gdshader")
	s.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = s
	_body.add_child(mi)
	for i in 14:
		var c := Color.from_hsv(i / 14.0 * 3.0 - floorf(i / 14.0 * 3.0), 0.85, 1.0)
		var r := Ancient.beam(1500.0, 7.0, c)
		var y := 1.0 - 2.0 * (i + 0.5) / 14.0
		var way := Vector3(cos(i * 2.4) * sqrt(1.0 - y * y), y, sin(i * 2.4) * sqrt(1.0 - y * y))
		r.position = way * (750.0 + BALL * 0.9)
		r.basis = Basis(Quaternion(Vector3.UP, way))
		_body.add_child(r)
		_rays.append(r)
	for i in 3:
		var l := OmniLight3D.new()
		l.omni_range = 1100.0
		l.light_energy = 18.0
		add_child(l)
		_lamps.append(l)


func update(dt: float, player: Player) -> void:
	_spin = fmod(_spin + dt * (0.35 if kind == "banana" else 0.22), TAU)
	position = frame.to_world(at[0], at[1], at[2])
	basis = frame.basis() * axes
	visible = position.length() < 40000.0
	_body.basis = Basis(Vector3.UP, _spin)
	for i in _rays.size(): # they come and go to a beat
		var on := pow(0.5 + 0.5 * sin(_spin * 20.0 + i * 1.7), 2.0)
		_rays[i].visible = on > 0.06
		_rays[i].set_instance_shader_parameter(&"lit", 0.4 + 2.0 * on)
	for i in _lamps.size():
		var a := _spin * 3.0 + i * TAU / 3.0
		_lamps[i].position = Vector3(cos(a) * 260.0, -170.0, sin(a) * 260.0)
		_lamps[i].light_color = Color.from_hsv(fmod(_spin * 0.8 + i / 3.0, 1.0), 0.85, 1.0)
	var me := Vector3(0, player.flight.altitude, 0)
	if player.flight.mode == Flight.Mode.WRECKED or player.rewinding > 0.0 or position.distance_to(me) > 1000.0: return
	var l := (basis * _body.basis).transposed() * (me - position)
	var gap := l.length() - BALL
	if kind == "banana":
		gap = 1e9
		for i in _path.size() - 1: gap = minf(gap, Geometry3D.get_closest_point_to_segment(l, _path[i], _path[i + 1]).distance_to(l) - _fat[i])
	if gap < 2.0: player.flight.wreck("Slipped on a banana" if kind == "banana" else "Hit the dance floor")
	elif gap < 110.0 and not got:
		got = true
		found.emit()
