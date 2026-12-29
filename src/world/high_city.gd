class_name HighCity
extends RefCounted
## What hangs in the air over a downtown: glass bridges between towers, and gardens that float.
## Bridges fall with either of their towers.

const WIDE := 4.0 # half
const TALL := 5.6
const MOST := 24

var city: City
var _under: ShaderMaterial
var _grass: ShaderMaterial
var _falls: ShaderMaterial
var _trees: ShaderMaterial
var _card: ArrayMesh
var _isle: ArrayMesh
var _lawn: ArrayMesh
var _sheet: ArrayMesh


func _init(c: City) -> void:
	city = c


static func _rim(o: Array, y: float) -> float: # how wide a tower still is at a height
	return float(o[2]) * (1.0 - float(o[9]) * clampf(y / float(o[3]), 0.0, 1.0))


func build(s: Campaign.Site, rng: RandomNumberGenerator) -> void:
	var pairs := []
	for lot: Vector2i in s.lots:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if not s.lots.has(lot + d): continue
			var a: Array = s.solids[s.lots[lot]]
			var b: Array = s.solids[s.lots[lot + d]]
			var most := minf(a[3], b[3]) * 0.82
			if most > 235.0: pairs.append([a, b, most]) # above the flying traffic
	for i in range(pairs.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Array = pairs[i]
		pairs[i] = pairs[j]
		pairs[j] = t
	for p: Array in pairs.slice(0, MOST):
		var y := rng.randf_range(222.0, p[2])
		_bridge(s, p[0], p[1], y)
		if p[2] - y > 90.0 and rng.randf() < 0.5: _bridge(s, p[0], p[1], y + rng.randf_range(45.0, 80.0))
	var spots := [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]
	spots.shuffle()
	for i in 3:
		var at := Vector2(spots[i].x * rng.randf_range(330.0, 480.0), spots[i].y * rng.randf_range(430.0, 600.0))
		var roof := 0.0
		for o: Array in s.solids: if Vector2(o[0], o[1]).distance_to(at) < 105.0: roof = maxf(roof, o[3])
		_garden(s, Vector3(at.x, maxf(roof + 75.0, 230.0) + rng.randf_range(0.0, 50.0), at.y), rng)


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3, col: Color, w: float, h: float) -> void:
	var nm := (b - a).cross(e - a).normalized()
	var c := [a, b, d, e]
	var uv := [Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]
	var order := [0, 2, 1, 0, 3, 2]
	if nm.dot(out) < 0.0:
		nm = -nm
		order = [0, 1, 2, 0, 2, 3]
	for k: int in order:
		st.set_normal(nm)
		st.set_color(col)
		st.set_uv(uv[k])
		st.add_vertex(c[k])


func _bridge(s: Campaign.Site, a: Array, b: Array, y: float) -> void:
	var p := Vector3(a[0], y, a[1])
	var q := Vector3(b[0], y, b[1])
	var way := (q - p).normalized()
	p += way * _rim(a, y) * 0.5
	q -= way * _rim(b, y) * 0.5
	var long := p.distance_to(q)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 10
	var glass := Color(1, 0, 0)
	var frame := Color(0, 0, 0)
	var lit := Color(0, 1, 0)
	var arch := func(t: float) -> float: return 4.0 * t * (1.0 - t) * 5.0 - 2.5
	for i in n:
		var z0 := long * i / n - long * 0.5
		var z1 := long * (i + 1) / n - long * 0.5
		var y0: float = arch.call(i / float(n))
		var y1: float = arch.call((i + 1) / float(n))
		var w := long / n
		for e: float in [-1.0, 1.0]:
			var x := e * WIDE
			var side := Vector3(e, 0, 0)
			_quad(st, Vector3(x, y0, z0), Vector3(x, y1, z1), Vector3(x, y1 + TALL, z1), Vector3(x, y0 + TALL, z0), side, glass, w, TALL)
			for h: float in [0.0, TALL]: _quad(st, Vector3(x + e * 0.15, y0 + h - 0.35, z0), Vector3(x + e * 0.15, y1 + h - 0.35, z1), Vector3(x + e * 0.15, y1 + h + 0.3, z1), Vector3(x + e * 0.15, y0 + h + 0.3, z0), side, lit if h == 0.0 else frame, w, 0.6)
			# the ribs of the arch below
			_quad(st, Vector3(x * 0.8, y0 - 2.6 - 7.0 * pow(absf(z0 / long * 2.0), 2.0), z0), Vector3(x * 0.8, y1 - 2.6 - 7.0 * pow(absf(z1 / long * 2.0), 2.0), z1), Vector3(x * 0.8, y1, z1), Vector3(x * 0.8, y0, z0), side, frame, w, 3.0)
		_quad(st, Vector3(-WIDE, y0 + TALL, z0), Vector3(WIDE, y0 + TALL, z0), Vector3(WIDE, y1 + TALL, z1), Vector3(-WIDE, y1 + TALL, z1), Vector3.UP, frame, WIDE * 2.0, w)
		_quad(st, Vector3(-WIDE, y0, z0), Vector3(WIDE, y0, z0), Vector3(WIDE, y1, z1), Vector3(-WIDE, y1, z1), Vector3.DOWN, frame, WIDE * 2.0, w)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = city.glass
	mi.set_instance_shader_parameter(&"own_id", float(s.bridges.size() + 60))
	mi.transform = Transform3D(Basis.looking_at(way), (p + q) * 0.5)
	s.node.add_child(mi)
	s.bridges.append({"a": p, "b": q, "one": a, "two": b, "node": mi, "hp": 90.0, "fell": -1.0})


func _make_isle() -> void:
	var star := Galaxy.now()
	var rock := load("res://assets/textures/rock_face_03_diff_2k.jpg")
	var bump := load("res://assets/textures/rock_face_03_nor_gl_2k.jpg")
	_under = ShaderMaterial.new()
	_grass = ShaderMaterial.new()
	for m: ShaderMaterial in [_under, _grass]:
		m.shader = load("res://src/world/organic.gdshader")
		m.set_shader_parameter(&"rock", rock)
		m.set_shader_parameter(&"rock_n", bump)
		var body := Vector3(0.62, 0.56, 0.50) * star.rock
		var top := Vector3(0.12, 0.145, 0.06) * star.soft_flora()
		m.set_shader_parameter(&"body", Color(body.x, body.y, body.z))
		m.set_shader_parameter(&"top", Color(top.x, top.y, top.z))
		m.set_shader_parameter(&"glow", city.b.trim)
	_falls = ShaderMaterial.new()
	_falls.shader = load("res://src/world/falls.gdshader")
	_card = PlanetTerrain._make_cards(1)
	_trees = PlanetTerrain.plant_material("#define CROWN\n#define TOWN", 1, star.soft_flora())
	# a lump of rock, flat on top, that somebody lifted out of the ground
	var noise := FastNoiseLite.new()
	noise.seed = star.seed_ + 9
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 40
	var rows := 16
	var at := func(i: int, j: int) -> Vector3:
		var a := TAU * (i % n) / n
		var t := j / float(rows) # 0 on top in the middle, 0.3 at the rim, 1 at the tip below
		var r: float
		var y: float
		if t < 0.32:
			r = 44.0 * t / 0.32
			y = 0.0
		else:
			var k := (t - 0.32) / 0.68
			r = 44.0 * pow(1.0 - k, 0.62)
			y = -46.0 * pow(k, 1.25)
		var d := Vector3(cos(a) * r, y, sin(a) * r)
		var rough := noise.get_noise_3d(d.x * 1.6, d.y * 1.2, d.z * 1.6)
		d.x *= 1.0 + rough * 0.45 * smoothstep(0.15, 0.4, t)
		d.z *= 1.0 + rough * 0.45 * smoothstep(0.15, 0.4, t)
		d.y += rough * (3.0 if t < 0.32 else 16.0 * (t - 0.3))
		return d
	for j in rows:
		for i in n:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]: st.add_vertex(at.call(i + q.x, j + q.y))
	st.index()
	st.generate_normals()
	_isle = st.commit()
	st = SurfaceTool.new() # water over the edge: a sheet that hangs down and widens
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 14:
		for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var t := (j + q.y) / 14.0
			st.set_uv(Vector2(q.x, t))
			st.set_normal(Vector3.FORWARD)
			st.add_vertex(Vector3((q.x - 0.5) * (6.0 + t * 7.0), -t * t * 150.0 - t * 12.0, -3.0 - t * 11.0))
	_sheet = st.commit()


func _garden(s: Campaign.Site, at: Vector3, rng: RandomNumberGenerator) -> void:
	if _isle == null: _make_isle()
	var n := Node3D.new()
	n.position = at
	n.rotation.y = rng.randf() * TAU
	var size := rng.randf_range(0.8, 1.15)
	n.scale = Vector3.ONE * size
	s.node.add_child(n)
	var rock := MeshInstance3D.new()
	rock.mesh = _isle
	rock.material_override = _under
	n.add_child(rock)
	for i in 2:
		var w := MeshInstance3D.new()
		w.mesh = _sheet
		w.material_override = _falls
		w.rotation.y = i * 2.3
		w.position = Basis(Vector3.UP, i * 2.3) * Vector3(0, 0.6, -41.0)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(w)
	var ring := TorusMesh.new() # whatever holds it up
	ring.inner_radius = 27.0
	ring.outer_radius = 29.0
	ring.rings = 60
	ring.ring_segments = 6
	ring.material = city.ring
	var r := MeshInstance3D.new()
	r.mesh = ring
	r.position.y = -40.0
	r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(r)
	var kinds := [5.0, 6.0, 7.0, 8.0]
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.use_custom_data = true
	tm.mesh = _card
	tm.instance_count = 26
	for i in tm.instance_count:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 35.0
		tm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(7.0, 15.0)), Vector3(cos(a) * d, -1.0, sin(a) * d)))
		tm.set_instance_custom_data(i, Color(kinds[rng.randi() % 4], 0, 0.5, rng.randf()))
	var ti := MultiMeshInstance3D.new()
	ti.multimesh = tm
	ti.material_override = _trees
	ti.custom_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 50, 120))
	n.add_child(ti)
	Puffs.under(n, 40.0, -14.0, 42.0, 30, 15.0, int(at.x * 7.0 + at.z))
	s.isles.append([at, 44.0 * size, 46.0 * size])


# ------------------------------------------------------------------ solid things, in site space

static func on_bridge(s: Campaign.Site, a: Vector3, b: Vector3, room: float) -> Dictionary:
	for x: Dictionary in s.bridges:
		if x.fell >= 0.0: continue
		var q := Geometry3D.get_closest_points_between_segments(a, b, x.a, x.b)
		var d := q[0] - q[1] - Vector3(0, 2.8, 0)
		if absf(d.y) < TALL * 0.5 + 1.2 + room * 0.5 and Vector2(d.x, d.z).length() < float(x.get("wide", WIDE)) + room: return x
	return {}


static func in_isle(s: Campaign.Site, p: Vector3, room: float) -> bool:
	for x: Array in s.isles:
		var d: Vector3 = p - (x[0] as Vector3)
		if d.y > 3.0 + room or d.y < -float(x[2]) - room: continue
		if Vector2(d.x, d.z).length() < float(x[1]) * pow(clampf(1.0 + d.y / float(x[2]), 0.0, 1.0), 0.6) + room: return true
	return false


## Bridges whose tower has gone, or that were shot, come down. Going back in time puts them back.
static func update(s: Campaign.Site, war: War, dt: float) -> void:
	for x: Dictionary in s.bridges:
		if x.fell > war.clock:
			x.fell = -1.0
			x.hp = 90.0
			(x.node as Node3D).visible = true
			(x.node as Node3D).transform = x.stand
		if x.fell < 0.0:
			if float(x.one[5]) >= 0.0 or float(x.two[5]) >= 0.0: drop(s, x, war)
			continue
		var t := war.clock - float(x.fell)
		var m: Node3D = x.node
		m.visible = t < 9.0
		if m.visible: m.transform = Transform3D((x.stand as Transform3D).basis * Basis(Vector3.RIGHT, t * 0.16) * Basis(Vector3.BACK, t * 0.3), (x.stand as Transform3D).origin - Vector3(0, 4.9 * t * t, 0))
		if m.visible and m.position.y < 3.0:
			m.visible = false
			if t < 9.0 and dt > 0.0:
				war.fx.boom("ground", s.node.transform * m.position, 1.8)
				war.fx.rubble(s.node.transform * m.position, 1.8)


static func drop(s: Campaign.Site, x: Dictionary, war: War) -> void:
	x.fell = war.clock
	x.stand = (x.node as Node3D).transform
	var a: Vector3 = s.node.transform * (x.a as Vector3)
	var b: Vector3 = s.node.transform * (x.b as Vector3)
	for i in 3: war.fx.boom("pop", a.lerp(b, i * 0.5), 2.0)
	war.fx.heard.append(["collapse", (a + b) * 0.5, 1.4])
