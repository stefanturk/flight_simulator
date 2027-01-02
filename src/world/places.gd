class_name Places
extends RefCounted
## The ground that cloud cities stand on, and cities on the sea floor.

const DECK := 338.0 # radius of the platform
const DEEP := 74.0 # from the deck to the tip below

var culture: Culture
var radius: float
var _sheet: ArrayMesh
var _falls := ShaderMaterial.new()


func _init(c: Culture, r: float) -> void:
	culture = c
	radius = r
	_falls.shader = load("res://src/world/falls.gdshader")


func _drop(d: float) -> float:
	return -d * d / (2.0 * radius)


## How far the platform reaches at a height below its deck.
static func hull(y: float) -> float:
	if y > -9.0: return DECK
	return DECK * lerpf(0.86, 0.12, clampf((-y - 9.0) / (DEEP - 9.0), 0.0, 1.0))


func platform(s: Campaign.Site) -> void:
	var rings := []
	for i in 9: rings.append([_drop(DECK * i / 8.0), maxf(DECK * i / 8.0, 0.05), 0, 0])
	var edge := _drop(DECK)
	rings.append_array([[edge + 1.6, DECK, 0, 1], [edge + 1.6, DECK + 1.5, 0, 0, 1], [edge - 1.5, DECK + 4.0, 0, 1], [edge - 2.5, DECK + 4.0, 1, 0], [edge - 9.0, DECK - 6.0, 0, 0, 1]])
	for i in 5: # a hull in steps, smaller and smaller
		var y := -9.0 - (DEEP - 9.0) * i / 5.0
		var r := hull(y - 2.0)
		rings.append_array([[y - 0.5, r, 0, 1], [y - 1.6, r, 1, 0], [y - 10.0, r * 0.94, 0, 0, 1]])
	rings.append([-DEEP, 0.05, 0, 0])
	# the lathe turns each stretch the right way out from its middle; the deck itself faces up
	var st := culture._turn(rings.slice(8), 72)
	var floor_ := _floor()
	for m: ArrayMesh in [_both(culture._end(st)), _both(floor_)]:
		var mi := MeshInstance3D.new()
		mi.mesh = m
		s.node.add_child(mi)
	Puffs.under(s.node, DECK * 1.02, -6.0, DEEP * 1.05, 190, 62.0, hash(s.title))
	if _sheet == null: _make_sheet()
	for i in 7: # the rain it catches runs off the edge
		var a := i * TAU / 7.0 + 0.45
		var w := MeshInstance3D.new()
		w.mesh = _sheet
		w.material_override = _falls
		w.rotation.y = a
		w.position = Basis(Vector3.UP, a) * Vector3(0, edge, -DECK - 1.0)
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.node.add_child(w)


## Only the round floor, for a town that stands on something else.
func deck(s: Campaign.Site) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _both(_floor())
	s.node.add_child(mi)


func _floor() -> ArrayMesh:
	var deck := SurfaceTool.new()
	deck.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 72:
		for j in 8:
			var p := []
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				var a := TAU * (i + q.x) / 72.0
				var d := DECK * (j + q.y) / 8.0
				p.append(Vector3(cos(a) * d, _drop(d) - 0.05, sin(a) * d))
			for v: Vector3 in p:
				deck.set_normal(Vector3.UP)
				deck.set_color(Color(0, 0, 0))
				deck.set_uv(Vector2(v.x, v.z))
				deck.add_vertex(v)
	var floor_ := culture._end(deck)
	var stone := culture.mat.duplicate() as ShaderMaterial
	stone.set_shader_parameter(&"wall", Color(0.40, 0.39, 0.37))
	stone.set_shader_parameter(&"gloss", 0.0)
	stone.set_shader_parameter(&"grain", load("res://assets/walls/04_color.png"))
	stone.set_shader_parameter(&"flat_", 1.0)
	floor_.surface_set_material(0, stone)
	return floor_


## The same shape, seen from both sides: nobody should look through a city from below.
static func _both(m: ArrayMesh) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV]:
		var d: Variant = a[k].duplicate()
		for i in range(0, n, 3):
			for q: int in [0, 2, 1]: d.append(-a[k][i + q] if k == Mesh.ARRAY_NORMAL else a[k][i + q])
		out[k] = d
	var o := ArrayMesh.new()
	o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	o.surface_set_material(0, m.surface_get_material(0))
	return o


func _make_sheet() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 18:
		for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var t := (j + q.y) / 18.0
			st.set_uv(Vector2(q.x, t))
			st.set_normal(Vector3.FORWARD)
			st.add_vertex(Vector3((q.x - 0.5) * (20.0 + t * 26.0), -t * t * 330.0 - t * 20.0, -4.0 - t * 26.0))
	_sheet = st.commit()


## Domes, spires and tubes on the sea floor, lit from inside.
func sunken(s: Campaign.Site, rng: RandomNumberGenerator) -> void:
	var mat := culture.mat.duplicate() as ShaderMaterial
	mat.set_shader_parameter(&"sunk", 1.0)
	var deep := -s.height
	var kits := {}
	var put := func(kind: String, x: float, z: float) -> void: kits.get_or_add(kind, []).append(Vector2(x, z))
	put.call("great", 0.0, 0.0)
	var hubs := [Vector2.ZERO]
	for ring: Array in [[6, 105.0, "dome"], [10, 190.0, "small"]]:
		for i in int(ring[0]):
			var p := Vector2.from_angle(TAU * (i + rng.randf_range(-0.2, 0.2)) / float(ring[0])) * float(ring[1]) * rng.randf_range(0.92, 1.08)
			put.call(ring[2], p.x, p.y)
			hubs.append(p)
	for i in 14:
		var p := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(60.0, 235.0)
		if hubs.all(func(q: Vector2) -> bool: return p.distance_to(q) > 38.0):
			hubs.append(p)
			put.call("spire", p.x, p.y)
	var tall := clampf(deep - 16.0, 24.0, 90.0)
	for kind: String in kits:
		var st: SurfaceTool = null
		var r := 0.0
		var h := 0.0
		match kind:
			"great":
				r = 46.0
				h = 34.0
				st = culture._dome(r, h, Vector3.ZERO, null, 40)
				st = culture._turn([[h - 2.0, 9.0, 1, 0], [tall * 0.8, 5.0, 0, 1], [tall * 0.8 + 1.5, 7.5, 0, 0, 1], [tall * 0.8 + 4.0, 4.0, 1, 0], [tall, 0.3, 0, 0]], 20, Vector3.ZERO, st)
			"dome":
				r = 25.0
				h = 20.0
				st = culture._dome(r, h, Vector3.ZERO, null, 28)
			"small":
				r = 15.0
				h = 13.0
				st = culture._dome(r, h)
			"spire":
				r = 8.0
				h = tall * 0.85
				st = culture._turn([[-4.0, r, 0, 0], [0.0, r, 1, 0], [h * 0.5, r * 0.62, 0, 1], [h * 0.5 + 1.2, r * 1.3, 0, 0, 1], [h * 0.5 + 4.5, r * 1.1, 1, 0], [h * 0.5 + 8.0, r * 0.5, 1, 0], [h * 0.92, r * 0.3, 0, 1], [h, 0.1, 0, 0]], 16)
		var mesh := st.commit()
		mesh.surface_set_material(0, mat)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = kits[kind].size()
		for i in mm.instance_count:
			var p: Vector2 = kits[kind][i]
			var stand := Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(p.x, _drop(p.length()), p.y))
			mm.set_instance_transform(i, stand)
			var o := [p.x, p.y, r, h, 0.0, -1.0, mm if kind != "great" else null, i, stand, 0.6 if kind != "spire" else 0.4]
			o[4] = Campaign.tough(o)
			s.solids.append(o)
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		s.node.add_child(mi)
	# tubes from the middle outward
	var st: SurfaceTool = null
	for i in range(1, 17):
		var a: Vector2 = hubs[i]
		var b := Vector2.ZERO if i < 7 else hubs[1 + (i * 3) % 6] as Vector2
		var best := 1e9
		if i >= 7:
			for q: Vector2 in hubs.slice(1, 7): if q.distance_to(a) < best:
				best = q.distance_to(a)
				b = q
		st = _tube(st, Vector3(a.x, 5.0, a.y), Vector3(b.x, 5.0, b.y), 3.2)
	var tm := st.commit()
	tm.surface_set_material(0, mat)
	var ti := MeshInstance3D.new()
	ti.mesh = tm
	s.node.add_child(ti)
	for i in 5:
		var l := OmniLight3D.new()
		l.light_color = [Color(0.25, 0.8, 1.0), Color(0.2, 0.95, 0.75), Color(0.3, 0.5, 1.0), Color(0.6, 0.45, 1.0), Color(0.2, 0.85, 1.0)][i]
		l.light_energy = 75.0
		l.omni_range = 210.0
		l.position = Vector3(0, 48, 0) if i == 0 else Vector3(cos(i * PI * 0.5) * 140.0, 30.0, sin(i * PI * 0.5) * 140.0)
		s.node.add_child(l)


func _tube(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> SurfaceTool:
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP).normalized()
	var up := side.cross(way)
	var long := a.distance_to(b)
	for i in 10:
		var p := []
		for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
			var g := TAU * (i + q.x) / 10.0
			p.append([a + way * long * q.y + (side * cos(g) + up * sin(g)) * r, side * cos(g) + up * sin(g), Vector2(long * q.y, g * r)])
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(p[k][1])
			st.set_color(Color(1.0 if i in [0, 4, 5, 9] else 0.0, 0.0, 0.0))
			st.set_uv(p[k][2])
			st.add_vertex(p[k][0])
	return st
