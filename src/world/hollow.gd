class_name Hollow
extends Node3D
## A small hollow moon that hangs over some worlds, with rocks drifting around it.
## Fly in through one end and out of the other. The crystal at its heart gives you something the first time.

const OUT := 1400.0
const IN := 1030.0
const HOLE := 0.27 # half the angle of each opening
const LUMPS := 95.0
const HEART := 95.0
const ROCKS := 54

var frame: PlanetFrame
var at := [0.0, 1.0, 0.0]
var axes := Basis.IDENTITY
var height := 4300.0
var opened := false
var rocks: Array[Vector4] = [] # centre and size, in the moon's own space
var _noise := FastNoiseLite.new()
var _heart := Node3D.new()
signal reached


func setup(f: PlanetFrame, star: Galaxy.Star) -> void:
	frame = f
	var rng := RandomNumberGenerator.new()
	rng.seed = star.seed_ + 733
	var a := rng.randf_range(-0.6, 0.6)
	var d := minf(9000.0, frame.radius * 0.35)
	var y := frame.dir_to_planet(Vector3(sin(a) * d, frame.radius, -cos(a) * d).normalized())
	at = [y.x, y.y, y.z]
	var z := frame.dir_to_planet(Vector3(sin(a + 0.4), 0, -cos(a + 0.4))).slide(y).normalized()
	axes = Basis(y.cross(z).normalized(), y, z)
	opened = Galaxy.taken.get(star.number, {}).has("Hollow")
	_noise.seed = star.seed_
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 0.0016
	_noise.fractal_octaves = 4
	var glow := Color.from_hsv(rng.randf(), 0.65, 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/world/hollow.gdshader")
	mat.set_shader_parameter(&"rock_tint", star.rock)
	mat.set_shader_parameter(&"glow", glow)
	mat.set_shader_parameter(&"rock", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
	mat.set_shader_parameter(&"bumps", load("res://assets/textures/rock_face_03_nor_gl_2k.jpg"))
	var tex := FastNoiseLite.new()
	tex.seed = star.seed_ + 1
	tex.frequency = 0.012
	tex.fractal_octaves = 5
	var img := tex.get_seamless_image(512, 512)
	img.generate_mipmaps()
	mat.set_shader_parameter(&"noise_tex", ImageTexture.create_from_image(img))
	var shell := MeshInstance3D.new()
	shell.mesh = _shell()
	shell.material_override = mat
	add_child(shell)
	_add_rocks(rng, mat)
	_add_heart(rng, glow)


## The shell is a thick curve turned around the tunnel's axis, then made lumpy.
func _shell() -> Mesh:
	var line := [] # [across, along, normal across, normal along, inside?]
	var lines := [[OUT, 72, 1.0], [IN, 52, -1.0]]
	var rim := 9
	for side in 2:
		var r: float = lines[side][0]
		var n: int = lines[side][1]
		var s: float = lines[side][2]
		for i in n + 1:
			var t := lerpf(HOLE, PI - HOLE, float(i) / n)
			if side == 1: t = PI - t
			line.append([sin(t) * r, cos(t) * r, sin(t) * s, cos(t) * s, float(side)])
		var e := PI - HOLE if side == 0 else HOLE
		for i in range(1, rim):
			var k := float(i) / rim
			var q := lerpf(r, IN if side == 0 else OUT, k)
			line.append([sin(e) * q, cos(e) * q, -absf(cos(e)), sin(e) * signf(cos(e)), k if side == 0 else 1.0 - k]) # the wall looks at the axis
	var round_ := 200
	var m := line.size()
	var v := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	for i in round_:
		var a := TAU * i / round_
		var o := Vector3(cos(a), sin(a), 0)
		for l: Array in line:
			var p := o * float(l[0]) + Vector3(0, 0, l[1])
			var n := (o * float(l[2]) + Vector3(0, 0, l[3])).normalized()
			v.append(p + n * LUMPS * _noise.get_noise_3dv(p) * 1.3)
			c.append(Color(l[4], 0, 0))
	for i in round_:
		for j in m:
			var a := i * m + j
			var b := i * m + (j + 1) % m
			var e := ((i + 1) % round_) * m + j
			var g := ((i + 1) % round_) * m + (j + 1) % m
			ix.append_array(PackedInt32Array([a, g, b, a, e, g]))
	return _finish(v, c, ix)


## Smooth normals from the triangles, and tangents that only have to be steady.
static func _finish(v: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array) -> Mesh:
	var n := PackedVector3Array()
	n.resize(v.size())
	for i in range(0, ix.size(), 3):
		var f := (v[ix[i + 2]] - v[ix[i]]).cross(v[ix[i + 1]] - v[ix[i]])
		for k in 3: n[ix[i + k]] += f
	var t := PackedFloat32Array()
	for i in n.size():
		n[i] = n[i].normalized()
		var q := n[i].cross(Vector3.UP if absf(n[i].y) < 0.9 else Vector3.RIGHT).normalized()
		t.append_array(PackedFloat32Array([q.x, q.y, q.z, 1.0]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TANGENT] = t
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


func _add_rocks(rng: RandomNumberGenerator, mat: Material) -> void:
	var lists := [[], [], []]
	var tilt := Basis(Vector3(1, 0, 0.4).normalized(), rng.randf_range(0.15, 0.4))
	while rocks.size() < ROCKS:
		var a := rng.randf() * TAU
		var r := rng.randf_range(1900.0, 3500.0)
		var p := tilt * Vector3(cos(a) * r, rng.randfn(0.0, 170.0), sin(a) * r)
		if Vector2(p.x, p.y).length() < 560.0: continue # keep both ways in open
		var s := 22.0 * pow(rng.randf_range(1.0, 2.5), 2.0)
		rocks.append(Vector4(p.x, p.y, p.z, s))
		var turn := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
		lists[rocks.size() % 3].append(Transform3D(turn.scaled(Vector3.ONE * s), p))
	for k in 3:
		var ball := SphereMesh.new()
		ball.radial_segments = 40
		ball.rings = 22
		var src := ball.get_mesh_arrays()
		var v: PackedVector3Array = src[Mesh.ARRAY_VERTEX]
		var c := PackedColorArray()
		for i in v.size():
			var u := v[i].normalized()
			v[i] = u * (0.92 + 0.5 * _noise.get_noise_3dv(u * 620.0 + Vector3(k * 5000.0, 0, 0)))
			c.append(Color(0, 0, 0))
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _finish(v, c, src[Mesh.ARRAY_INDEX])
		mm.instance_count = lists[k].size()
		for i in mm.instance_count: mm.set_instance_transform(i, lists[k][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = mat
		add_child(node)


func _add_heart(rng: RandomNumberGenerator, glow: Color) -> void:
	var lamp := OmniLight3D.new()
	lamp.light_color = glow.lerp(Color.WHITE, 0.3)
	lamp.omni_range = 1500.0
	lamp.omni_attenuation = 1.1
	lamp.light_energy = 14.0
	add_child(lamp)
	var shine := StandardMaterial3D.new()
	shine.albedo_color = glow.lerp(Color.WHITE, 0.25)
	shine.roughness = 0.12
	shine.emission_enabled = true
	shine.emission = glow
	shine.emission_energy_multiplier = 0.35
	shine.rim_enabled = true
	shine.rim = 1.0
	for i in 11: # a star of crystals
		var pin := CylinderMesh.new()
		pin.radial_segments = 6
		pin.rings = 1
		pin.top_radius = 0.0
		pin.bottom_radius = rng.randf_range(6.0, 11.0)
		pin.height = rng.randf_range(38.0, 78.0)
		pin.material = shine
		var m := MeshInstance3D.new()
		m.mesh = pin
		var way := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		m.basis = Basis(Quaternion(Vector3.UP, way))
		m.position = way * pin.height * 0.5
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_heart.add_child(m)
	_heart.visible = not opened
	add_child(_heart)


## Is this point (in the moon's own space) inside rock?
func solid(l: Vector3, grow := 0.0) -> bool:
	var r := l.length()
	if r > 4000.0: return false
	if r < OUT + LUMPS + grow and r > IN - LUMPS - grow:
		var t := acos(clampf(absf(l.z) / r, 0.0, 1.0))
		var gap := maxf(absf(r - (OUT + IN) * 0.5) - (OUT - IN) * 0.5, (HOLE - t) * r)
		if gap < LUMPS * 1.3 * _noise.get_noise_3dv(l) + grow: return true
	for q in rocks:
		if l.distance_squared_to(Vector3(q.x, q.y, q.z)) < pow(q.w * 0.9 + grow, 2.0): return true
	return false


func update(dt: float, player: Player) -> void:
	var r := frame.radius + height
	position = frame.to_world(at[0] * r, at[1] * r, at[2] * r)
	basis = frame.basis() * axes
	_heart.rotate_object_local(Vector3(0.3, 1, 0.1).normalized(), dt * 0.35)
	var me := Vector3(0, player.flight.altitude, 0)
	var l := basis.transposed() * (me - position)
	if l.length() > 4000.0 or player.flight.mode == Flight.Mode.WRECKED or player.rewinding > 0.0: return
	if solid(l, 2.0): player.flight.wreck("Hit the hollow moon")
	elif not opened and l.length() < HEART:
		opened = true
		_heart.visible = false
		player.war.fx.boom("flak", me + player.flight.vel * 0.3, 3.0)
		reached.emit()
