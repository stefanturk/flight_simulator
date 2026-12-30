class_name Oddity
extends Node3D
## Things that nobody can explain. Over one world hangs a dead ship half a kilometre long, over another a black sphere that hums.

var kind := "hulk"
var frame: PlanetFrame
var campaign: Campaign
var at := [0.0, 1.0, 0.0]
var axes := Basis.IDENTITY
var got := false
var _spin := 0.0
var _rays: Array[MeshInstance3D] = []
var _body := Node3D.new()
var _lamps: Array[OmniLight3D] = []
const BALL := 120.0
const LONG := 520.0
const FAT := 62.0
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
	var high := maxf(h[0], 0.0) + (190.0 if kind == "hulk" else 620.0)
	for i in 3: at[i] = float(up[i]) * (frame.radius + high)
	var x := y.cross(Vector3(0.3, 0.5, 0.81)).normalized()
	axes = Basis(x, y, x.cross(y))
	add_child(_body)
	if kind == "hulk": _hulk()
	else: _ball()


func _hulk() -> void: # half a kilometre of it, broken in the middle
	var n := Relic.hull(LONG, FAT, Color(0.2, 0.9, 1.0), true, 3)
	n.rotation = Vector3(0.10, 0.0, 0.35)
	_body.add_child(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	for i in 9: # what broke off never fell
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		Ancient.block(st, FAT * 0.5, FAT * 0.72, 5.0, 0.0, rng.randf_range(0.5, 1.2), 0.9)
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = Relic.metal(Color(0.2, 0.9, 1.0), 14.0)
		m.position = Vector3(rng.randf_range(-1, 1) * 190.0, rng.randf_range(-1, 1) * 90.0, rng.randf_range(-0.2, 0.4) * LONG)
		m.rotation = Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
		_body.add_child(m)


func _ball() -> void:
	var s := SphereMesh.new()
	s.radius = BALL
	s.height = BALL * 2.0
	s.radial_segments = 64
	s.rings = 32
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/dark_sphere.gdshader")
	s.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = s
	_body.add_child(mi)
	for i in 2:
		var r := Relic.ring(BALL * (1.45 + 0.4 * i), 7.0, Color(1.0, 0.55, 0.2), i)
		r.rotation = Vector3(0.5 + i, 0.4, 0)
		_body.add_child(r)
	for i in 14:
		var c := Color(1.0, 0.55, 0.2) if i % 2 else Color(0.5, 0.35, 1.0)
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
	_spin = fmod(_spin + dt * (0.02 if kind == "hulk" else 0.22), TAU)
	position = frame.to_world(at[0], at[1], at[2])
	basis = frame.basis() * axes
	visible = position.length() < 40000.0
	_body.basis = Basis(Vector3.UP, _spin)
	for i in _rays.size(): # they come and go to a beat
		var on := pow(0.5 + 0.5 * sin(_spin * 6.0 + i * 1.7), 2.0)
		_rays[i].visible = on > 0.06
		_rays[i].set_instance_shader_parameter(&"lit", 0.4 + 2.0 * on)
	for i in _lamps.size():
		var a := _spin * 3.0 + i * TAU / 3.0
		_lamps[i].position = Vector3(cos(a) * 260.0, -170.0, sin(a) * 260.0)
		_lamps[i].light_color = Color(0.7, 0.45, 1.0)
	var me := Vector3(0, player.flight.altitude, 0)
	if player.flight.mode == Flight.Mode.WRECKED or player.rewinding > 0.0 or position.distance_to(me) > 1000.0: return
	var l := (basis * _body.basis).transposed() * (me - position)
	var gap := l.length() - BALL
	if kind == "hulk":
		var q := Basis.from_euler(Vector3(0.10, 0.0, 0.35)).transposed() * l
		gap = (Vector3(q.x / FAT, (q.y - FAT * 0.25) / (FAT * 0.66), q.z / (LONG * 0.5)).length() - 1.0) * FAT * 0.66
	if gap < 2.0: player.flight.wreck("Hit the dead ship" if kind == "hulk" else "Hit the sphere")
	elif gap < 110.0 and not got:
		got = true
		found.emit()
