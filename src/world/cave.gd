class_name Cave
extends Wonder
## A hollow mountain with a town inside: ways in at both ends of the runway and at the sides, holes in the roof that let
## the light and the rain in, and towers that hang from the ceiling. Those come down when they are shot.

const WIDE := 760.0 # inside, half
const LONG := 1010.0
const HIGH := 390.0
const N := 288
const M := 76
const HOLES := [Vector3(-230, -300, 135), Vector3(260, 60, 105), Vector3(-90, 470, 95)] # x, z, radius

var _noise := FastNoiseLite.new()
var hung: Array[Dictionary] = [] # {at, r, long, hp, fell, node}
var _lamps: Array[OmniLight3D] = []
var _glow: StandardMaterial3D


## How far out the inner and outer rock begin in this direction, with 1 = the plain oval.
func _in(d: Vector3) -> float:
	return 1.0 + _noise.get_noise_3dv(d * 3.0) * 0.16


func _out(d: Vector3) -> float:
	return 1.17 + absf(_noise.get_noise_3dv(d * 2.1 + Vector3(9, 4, 2))) * 0.55 * smoothstep(0.1, 0.8, d.y) + _noise.get_noise_3dv(d * 6.0) * 0.03 + 0.26 * pow(1.0 - minf(d.y / 0.4, 1.0), 2.0)


static func open(p: Vector3) -> bool:
	if absf(p.z) > LONG * 0.5 and pow(p.x / 185.0, 2.0) + pow(p.y / 215.0, 2.0) < 1.0: return true
	if absf(p.x) > WIDE * 0.5 and pow((p.z - 90.0 * signf(p.x)) / 120.0, 2.0) + pow(p.y / 150.0, 2.0) < 1.0: return true
	if p.y > HIGH * 0.45:
		for h: Vector3 in HOLES: if Vector2(p.x - h.x, p.z - h.y).length() < h.z: return true
	return false


func rock(p: Vector3) -> bool:
	if p.y < -30.0: return false
	var q := Vector3(p.x / WIDE, maxf(p.y, 0.0) / HIGH, p.z / LONG)
	var k := q.length()
	if k < 0.8 or k > 1.95: return false
	var d := q / k
	return k > _in(d) and k < _out(d) and not open(p)


func setup(c_: Campaign, s: Campaign.Site) -> void:
	super(c_, s)
	_noise.seed = hash(s.title) % 100000
	_noise.frequency = 0.9
	_noise.fractal_octaves = 4
	var star := Galaxy.now()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.title) + 5
	# the shell: two sheets of points, and a wall wherever a hole goes through
	var inner := PackedVector3Array()
	var outer := PackedVector3Array()
	for j in M + 1:
		var e := (j / float(M)) * PI * 0.5
		for i in N:
			var a := TAU * i / N
			var d := Vector3(cos(a) * cos(e), sin(e), sin(a) * cos(e))
			var size := Vector3(WIDE, HIGH, LONG)
			inner.append(d * size * _in(d) - Vector3(0, 24.0 if j == 0 else 0.0, 0))
			outer.append(d * size * _out(d) - Vector3(0, 70.0 if j == 0 else 0.0, 0))
	var hole := PackedByteArray()
	hole.resize(N * M)
	for j in M:
		for i in N:
			var k := j * N + i
			var mid := (inner[k] + inner[(j + 1) * N + (i + 1) % N] + outer[k] + outer[(j + 1) * N + (i + 1) % N]) * 0.25
			hole[k] = int(open(mid))
	var at := inner + outer
	var half := inner.size()
	var idx := PackedInt32Array()
	var face := func(a: int, b: int, d: int, e: int) -> void: idx.append_array(PackedInt32Array([a, b, d, a, d, e]))
	for j in M:
		for i in N:
			var k := j * N + i
			var r := j * N + (i + 1) % N
			var u := (j + 1) * N + i
			var v := (j + 1) * N + (i + 1) % N
			if hole[k]: continue
			face.call(k, u, v, r) # seen from inside
			face.call(k + half, r + half, v + half, u + half)
			if hole[j * N + (i + 1) % N]: face.call(r, v, v + half, r + half)
			if hole[j * N + (i + N - 1) % N]: face.call(u, k, k + half, u + half)
			if j < M - 1 and hole[k + N]: face.call(v, u, u + half, v + half)
			if j > 0 and hole[k - N]: face.call(k, r, r + half, k + half)
	var st := SurfaceTool.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = at
	arr[Mesh.ARRAY_INDEX] = idx
	st.create_from_arrays(arr)
	st.generate_normals()
	var stone := ShaderMaterial.new()
	stone.shader = load("res://src/world/organic.gdshader")
	stone.set_shader_parameter(&"rock", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
	stone.set_shader_parameter(&"rock_n", load("res://assets/textures/rock_face_03_nor_gl_2k.jpg"))
	var body := Vector3(0.60, 0.54, 0.49) * star.rock
	var moss := Vector3(0.12, 0.145, 0.06) * star.soft_flora()
	stone.set_shader_parameter(&"body", Color(body.x, body.y, body.z))
	stone.set_shader_parameter(&"top", Color(moss.x, moss.y, moss.z))
	stone.set_shader_parameter(&"glow", c.accent)
	stone.set_shader_parameter(&"glow_on", 0.8)
	var shell := MeshInstance3D.new()
	shell.mesh = st.commit()
	shell.material_override = stone
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	add_child(shell)
	_hang(rng)
	_spikes(rng, stone)
	_crystals(rng)
	_rain()


func ceiling(x: float, z: float) -> float:
	var q := Vector2(x / WIDE, z / LONG)
	if q.length() > 0.97: return 0.0
	var y := sqrt(1.0 - q.length_squared())
	return y * HIGH * _in(Vector3(q.x, y, q.y).normalized())


func _hang(rng: RandomNumberGenerator) -> void:
	var cul := Culture.new(c.builder, Galaxy.now())
	if cul.style == "old": cul.style = "shards"
	var kinds := []
	for i in 4: kinds.append(cul.building("tower", rng))
	var mat := cul.mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter(&"sunk", 0.16) # it is always evening in here
	var go := 0
	while hung.size() < 34 and go < 400:
		go += 1
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * Vector2(WIDE, LONG) * 0.78
		var y := ceiling(p.x, p.y)
		var k: Array = kinds[rng.randi() % 4]
		var size := rng.randf_range(1.5, 2.7)
		var long := float(k[2]) * size
		var r := float(k[1]) * size
		if y - long < 150.0 or open(Vector3(p.x, y, p.y)) or HOLES.any(func(h: Vector3) -> bool: return Vector2(p.x - h.x, p.y - h.y).length() < h.z + r + 12.0): continue
		if hung.any(func(o: Dictionary) -> bool: return Vector2(o.at.x - p.x, o.at.z - p.y).length() < o.r + r + 16.0): continue
		var n := MeshInstance3D.new()
		n.mesh = k[0]
		n.material_override = mat
		n.set_instance_shader_parameter(&"own_id", float(hung.size() + 7))
		n.transform = Transform3D(Basis(Vector3.RIGHT, PI) * Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3.ONE * size), Vector3(p.x, y + 7.0, p.y))
		add_child(n)
		hung.append({"at": Vector3(p.x, y + 7.0, p.y), "r": r * 0.9, "long": long, "hp": 160.0, "fell": -1.0, "node": n, "stand": n.transform})


func _spikes(rng: RandomNumberGenerator, stone: Material) -> void: # dripstone between them
	var st: SurfaceTool = null
	for i in 90:
		var p := Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * Vector2(WIDE, LONG) * 0.9
		var y := ceiling(p.x, p.y)
		if y < 90.0 or open(Vector3(p.x, y, p.y)) or hung.any(func(o: Dictionary) -> bool: return Vector2(o.at.x - p.x, o.at.z - p.y).length() < o.r + 14.0): continue
		var long := minf(rng.randf_range(18.0, 70.0), y - 60.0)
		var r := long * rng.randf_range(0.10, 0.2)
		var rings := [[-long, 0.2, 0, 0]]
		for q in 5: rings.append([-long * (0.8 - q * 0.2), r * pow((q + 1) / 5.0, 1.5) * rng.randf_range(0.85, 1.15), 0, 0])
		rings.append([14.0, r * 1.7, 0, 0])
		st = c.builder.lathe(rings, 9, 0.0, 1.0, Vector3(p.x, y, p.y), st)
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = stone
	add_child(m)


func _crystals(rng: RandomNumberGenerator) -> void: # they light the place, along the foot of the walls
	var glow := StandardMaterial3D.new()
	glow.albedo_color = c.accent.darkened(0.55)
	glow.roughness = 0.12
	glow.emission_enabled = true
	glow.emission = c.accent
	glow.emission_energy_multiplier = 1.6
	var st: SurfaceTool = null
	for i in 26:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 26.0
		var mid := Vector3(cos(a) * WIDE * 0.88, 0, sin(a) * LONG * 0.88)
		if open(Vector3(mid.x * 1.2, 5.0, mid.z * 1.2)): continue
		for q in 6:
			var h := rng.randf_range(12.0, 52.0)
			var from := mid + Vector3(rng.randf_range(-24, 24), -3.0, rng.randf_range(-24, 24))
			st = c.builder.lathe([[0.0, h * 0.10, 0, 0], [h * 0.75, h * 0.13, 0, 0], [h, 0.1, 0, 0]], 6, 0.0, 1.0, from, st)
		if i % 4 == 0:
			var l := OmniLight3D.new()
			l.light_color = c.accent.lerp(Color(1, 0.9, 0.8), 0.35)
			l.light_energy = 14.0
			l.omni_range = 420.0
			l.omni_attenuation = 0.8
			l.position = mid * 0.86 + Vector3(0, 90, 0)
			add_child(l)
			_lamps.append(l)
	_glow = glow
	var m := MeshInstance3D.new()
	m.mesh = st.commit()
	m.material_override = glow
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


func _rain() -> void: # water falls in through the holes in the roof
	var falls := ShaderMaterial.new()
	falls.shader = load("res://src/world/falls.gdshader")
	for h: Vector3 in HOLES:
		for i in 2:
			var a := 0.8 + i * 2.6 + h.x
			var p := Vector2(h.x, h.y) + Vector2.from_angle(a) * h.z * 0.93
			var high := ceiling(p.x, p.y) + 10.0
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for j in 14:
				for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					var t := (j + q.y) / 14.0
					st.set_uv(Vector2(q.x, t))
					st.set_normal(Vector3.BACK)
					st.add_vertex(Vector3((q.x - 0.5) * (16.0 + t * 16.0), -t * high, t * 12.0))
			var m := MeshInstance3D.new()
			m.mesh = st.commit()
			m.material_override = falls
			m.position = Vector3(p.x, high, p.y)
			m.rotation.y = -a - PI * 0.5
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)


func _hung(a: Vector3, b: Vector3, room: float) -> Dictionary:
	if maxf(a.y, b.y) < 120.0: return {}
	for o in hung:
		if o.fell >= 0.0: continue
		var q := Geometry3D.get_closest_points_between_segments(a, b, o.at, o.at - Vector3(0, o.long, 0))
		var thin: float = 1.0 - 0.45 * clampf((o.at.y - q[1].y) / o.long, 0.0, 1.0)
		if q[0].distance_to(q[1]) < o.r * thin + room: return o
	return {}


func bump(p: Vector3) -> String:
	if rock(p): return "Hit the mountain" if p.y > 0.0 and Vector3(p.x / WIDE, p.y / HIGH, p.z / LONG).length() > 1.1 else "Hit the cave wall"
	return "Hit a hanging tower" if not _hung(p, p + Vector3(0, 0.01, 0), 3.0).is_empty() else ""


func blocks(a: Vector3, b: Vector3) -> bool:
	var long := a.distance_to(b)
	var near := Geometry3D.get_closest_point_to_segment(Vector3(0, HIGH * 0.4, 0), a, b)
	if near.length() > LONG * 1.6: return false
	var steps := mini(int(long / 45.0) + 1, 90)
	for i in range(1, steps): if rock(a.lerp(b, i / float(steps))): return true
	return false


func shot(a: Vector3, b: Vector3, much: float, team: int) -> bool:
	var o := _hung(a, b, 0.5)
	if not o.is_empty():
		o.hp -= much
		if o.hp <= 0.0:
			o.fell = c.war.clock
			c.war.fx.boom("ground", site.node.transform * (o.at as Vector3), 2.0)
			c.war.fx.heard.append(["collapse", site.node.transform * (o.at as Vector3), 1.6])
			if team == Unit.Team.YOU: c.player.law.did(c.player, "building", Callable(), site)
		return true
	return rock(b)


func top(p: Vector3) -> float:
	var q := Vector2(p.x / WIDE, p.z / LONG).length() / 1.6
	return HIGH * 1.75 if q < 1.0 else 0.0


func step(dt: float) -> void:
	var night := smoothstep(0.16, -0.06, c.player.sun_height) # the picture is exposed longer at night
	for l in _lamps: l.light_energy = lerpf(14.0, 2.6, night)
	_glow.emission_energy_multiplier = lerpf(1.6, 0.45, night)
	for o in hung:
		if o.fell < 0.0: continue
		var n: Node3D = o.node
		if o.fell > c.war.clock: # gone back to before it came down
			o.fell = -1.0
			o.hp = 160.0
			n.visible = true
			n.transform = o.stand
			continue
		if not n.visible: continue
		var t := c.war.clock - float(o.fell)
		n.transform = Transform3D((o.stand as Transform3D).basis, (o.at as Vector3) - Vector3(0, 4.9 * t * t, 0))
		if n.position.y - o.long < 0.0:
			n.visible = false
			if dt <= 0.0 or t > 12.0: continue
			var at := site.node.transform * Vector3(o.at.x, 4.0, o.at.z)
			c.war.fx.boom("ground", at, 2.4)
			c.war.fx.rubble(at, 2.4)
			c.struck(at + c.war.me().normalized() * 0.1 + Vector3(-30, 4, 0), at + Vector3(30, 4, 0), 400.0, Unit.Team.RAIDERS) # and lands on somebody's roof
