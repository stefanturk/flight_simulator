class_name City
extends RefCounted
## A downtown: glass towers on a street grid with a wide avenue down the middle, where the runway is,
## flying traffic between the towers, and light rings over the tallest one.

const LOT := 96.0
const PAD := 1000.0
const AVENUE := 110.0

var b: Builder
var kits: Array = [] # [mesh, radius, height, how much it narrows toward the top]
var glass := ShaderMaterial.new()
var street := ShaderMaterial.new()
var cars := ShaderMaterial.new()
var ring := StandardMaterial3D.new()
var other: Color
var rings: Array[Node3D] = []
var high := HighCity.new(self)
var clock := 0.0
var bend := 100000.0


var _stuff: Array = []
var builder_: Builder

func _init(builder: Builder, world_seed: int, radius: float) -> void:
	builder_ = builder
	b = builder
	bend = radius
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 17 + 11
	var other := Color.from_hsv(fposmod(b.trim.h + rng.randf_range(0.3, 0.55), 1.0), 0.85, 1.0)
	glass.shader = load("res://src/world/city.gdshader")
	street.shader = load("res://src/world/street.gdshader")
	cars.shader = load("res://src/world/traffic.gdshader")
	for m: ShaderMaterial in [glass, street, cars]: m.set_shader_parameter(&"trim", b.trim)
	glass.set_shader_parameter(&"trim2", other)
	glass.set_shader_parameter(&"ivy", 1.0 if Galaxy.here in Culture.GREEN else 0.0)
	glass.set_shader_parameter(&"flora", Galaxy.now().soft_flora())
	street.set_shader_parameter(&"lot", LOT)
	street.set_shader_parameter(&"flora", Galaxy.now().flora)
	cars.set_shader_parameter(&"bend", radius)
	self.other = other
	ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring.albedo_color = Color(other.r * 3.0 + 0.1, other.g * 3.0 + 0.1, other.b * 3.0 + 0.1)
	var plan := [[640.0, "decks"], [560.0, "twist"], [500.0, "tiers"], [430.0, "round"], [370.0, "twin"], [320.0, "twist"], [270.0, "stack"], [220.0, "tiers"], [180.0, "round"], [140.0, "twin"], [105.0, "stack"], [72.0, "tiers"], [44.0, "low"], [30.0, "low"]]
	for p: Array in plan: kits.append(_tower(p[1], p[0], rng))


func _sign(st: SurfaceTool, at: Vector3, wide: float, tall: float, turn: float) -> void:
	var side := Vector3(cos(turn), 0, -sin(turn))
	var out := Vector3(sin(turn), 0, cos(turn))
	var c := [at - side * wide * 0.5, at + side * wide * 0.5, at + side * wide * 0.5 + Vector3.UP * tall, at - side * wide * 0.5 + Vector3.UP * tall]
	for j: int in [0, 2, 1, 0, 3, 2]:
		st.set_normal(out)
		st.set_color(Color(0, 0, 1))
		st.set_uv(Vector2(wide if j in [1, 2] else 0.0, tall if j > 1 else 0.0))
		st.add_vertex(c[j])


func _tower(kind: String, h: float, rng: RandomNumberGenerator) -> Array:
	var st: SurfaceTool = null
	var r := clampf(h * 0.105, 26.0, 52.0)
	var narrow := 0.25
	var solid := r
	match kind:
		"tiers": # steps back as it climbs, with a lit edge at each step
			var rings_ := [[-14.0, r, 0, 0]]
			var y := 0.0
			var rr := r
			var steps := 4 + rng.randi() % 2
			for i in steps:
				var up: float = h * [0.34, 0.24, 0.18, 0.14, 0.10][i] * (1.0 if steps == 5 else 1.11)
				rings_.append_array([[y, rr, 1, 0], [y + up - 3.0, rr, 1, 0], [y + up - 3.0, rr * 1.015, 0, 1], [y + up - 1.6, rr * 1.015, 0, 1], [y + up - 1.6, rr * 1.015, 0, 0], [y + up, rr, 0, 0]])
				y += up
				rr *= 0.80
				rings_.append([y + 0.05, rr, 0, 0])
			rings_.append_array([[y + 2.0, rr * 0.3, 0, 0], [y + h * 0.10, 0.6, 0, 0], [y + h * 0.10, 0.9, 1, 1], [y + h * 0.10 + 1.6, 0.9, 1, 1], [y + h * 0.10 + 2.0, 0.05, 0, 0]])
			st = b.lathe(rings_, 4)
			_sign(st, Vector3(0, h * 0.10, 0) + Vector3(1, 0, 1) * (r * 0.5 + 0.8), r * 0.55, h * 0.20, PI * 0.25)
			narrow = 0.55
			solid = r * 0.86
		"twist":
			var rings_ := [[-14.0, r, 0, 0]]
			for i in 25:
				var f := i / 24.0
				rings_.append([h * f, r * (1.0 - 0.38 * f * f), 1, 0])
			rings_.append_array([[h, r * 0.63, 0, 1], [h + 2.0, r * 0.63, 0, 1], [h + 2.1, r * 0.5, 0, 0], [h + 2.2, 0.1, 0, 0]])
			st = b.lathe(rings_, [4, 6, 5][rng.randi() % 3], rng.randf_range(1.0, 1.9))
			narrow = 0.35
			solid = r * 0.88
		"round":
			var rings_ := [[-14.0, r * 0.8, 0, 0]]
			for i in 15:
				var f := i / 14.0
				rings_.append([h * 0.94 * f, r * (0.8 + 0.22 * sin(f * PI * 0.9) - 0.35 * f * f), 1, 0])
				if i in [5, 10]:
					var here := float(rings_[-1][1])
					rings_.append_array([[h * 0.94 * f, here * 1.05, 0, 1], [h * 0.94 * f + 1.8, here * 1.05, 0, 1], [h * 0.94 * f + 1.9, here, 1, 0]])
			rings_.append_array([[h * 0.94, r * 0.30, 0, 0], [h, r * 0.12, 0, 0], [h * 1.10, 0.4, 0, 0], [h * 1.10, 0.8, 1, 1], [h * 1.10 + 1.5, 0.8, 1, 1], [h * 1.10 + 1.6, 0.05, 0, 0]])
			st = b.lathe(rings_, 24)
			narrow = 0.3
		"twin": # two slabs joined by bridges
			for s: float in [-1.0, 1.0]:
				var tall := h if s < 0.0 else h * 0.86
				st = b.lathe([[-14.0, r * 0.62, 0, 0], [0.0, r * 0.62, 1, 0], [tall - 4.0, r * 0.62, 1, 0], [tall - 4.0, r * 0.63, 0, 1], [tall - 2.0, r * 0.63, 0, 1], [tall, r * 0.60, 0, 0], [tall + 0.1, 0.1, 0, 0]], 4, 0.0, 1.0, Vector3(s * r * 0.44, 0, -s * r * 0.44), st)
			for i in 3:
				st = b.lathe([[0.0, 0.1, 0, 0], [0.1, r * 0.34, 0, 1], [1.2, r * 0.34, 1, 0], [7.0, r * 0.34, 0, 1], [8.0, r * 0.34, 0, 0], [8.1, 0.1, 0, 0]], 4, 0.0, 1.0, Vector3(0, h * (0.28 + i * 0.22), 0), st)
			_sign(st, Vector3(r * 0.44, h * 0.35, -r * 0.44) + Vector3(1, 0, 1) * (r * 0.31 + 0.8), r * 0.5, h * 0.28, PI * 0.25)
			narrow = 0.1
			solid = r * 0.95
		"decks": # a slim needle through floating discs: the tallest thing for miles
			var rings_ := [[-14.0, r, 0, 0], [0.0, r, 1, 0]]
			for i in 19:
				var f := (i + 1) / 19.0
				rings_.append([h * 0.90 * f, r * (0.22 + 0.78 * pow(1.0 - f, 2.2)), 1, 0])
				if i in [7, 11, 14]:
					var here := float(rings_[-1][1])
					var y := float(rings_[-1][0])
					rings_.append_array([[y + 2.0, here + 15.0, 0, 0], [y + 2.1, here + 16.5, 0, 1], [y + 3.4, here + 16.5, 0, 1], [y + 3.5, here + 16.0, 1, 0], [y + 11.0, here + 14.0, 1, 0], [y + 11.1, here + 14.0, 0, 0], [y + 12.0, here, 0, 0]])
			rings_.append_array([[h, 1.2, 0, 0], [h * 1.15, 0.5, 0, 0], [h * 1.15, 1.0, 1, 1], [h * 1.15 + 2.0, 1.0, 1, 1], [h * 1.15 + 2.1, 0.05, 0, 0]])
			st = b.lathe(rings_, 24)
			narrow = 0.62
		"stack": # boxes piled a little out of line
			var y := 0.0
			var n := 5
			for i in n:
				var up := h / n * (1.1 if i == 0 else 0.975)
				var rr := r * (1.0 - i * 0.09)
				st = b.lathe([[-14.0 if i == 0 else 0.0, 0.1 if i > 0 else rr, 0, 0], [0.05, rr, 1, 0], [up - 2.0, rr, 0, 1], [up - 0.8, rr, 0, 0], [up, rr * 0.98, 0, 0], [up + 0.05, 0.1, 0, 0]], 4, 0.0, 1.0, Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * r * 0.16 * minf(i, 1.0) + Vector3(0, y, 0), st)
				y += up
			narrow = 0.2
			solid = r * 0.92
		_: # shops and halls between the towers
			st = b.lathe([[-14.0, r * 1.25, 0, 0], [0.0, r * 1.25, 1, 0], [h * 0.8, r * 1.25, 0, 1], [h * 0.8 + 1.0, r * 1.27, 0, 0], [h * 0.8 + 1.8, r * 1.27, 0, 0], [h * 0.8 + 1.9, r * 0.8, 1, 0], [h, r * 0.72, 0, 0], [h + 0.1, 0.1, 0, 0]], [4, 4, 8, 20][rng.randi() % 4])
			narrow = 0.2
			solid = r * 1.1
	var m := st.commit()
	m.surface_set_material(0, glass)
	return [m, solid, h, narrow]


## Fills a site. Returns nothing: buildings go into s.solids and s.lots, meshes under s.node.
func build(s: Campaign.Site, rng: RandomNumberGenerator, radius: float) -> void:
	var sets := {}
	var n := int(Layout.bound(s) / LOT) + 1
	var needles := {}
	var hall := false
	for i in range(-n, n):
		for j in range(-n, n):
			var x := (i + 0.5) * LOT
			var z := (j + 0.5) * LOT
			var here := Vector2(x, z)
			var out := Layout.far(s, here)
			var h := Layout.half(s, here)
			var l: Vector4 = s.lobes[h]
			var far := here.length()
			if absf(x - l.x) < AVENUE + 20.0 or out > 0.93 or Layout.wet(s, here, 52.0): continue
			if s.capital and i == -2 and j == 0: # the seat of its government
				var pal: Array = _palace()
				var at_ := Transform3D(Basis.IDENTITY, Vector3(x, -far * far / (2.0 * radius), z))
				s.solids.append([x, z, float(pal[1]), float(pal[2]), 650.0, -1.0, null, 0, at_, pal[3]])
				s.lots[Vector2i(i, j)] = s.solids.size() - 1
				sets.get_or_add(-1, []).append(s.solids[-1])
				continue
			if rng.randf() < 0.10 + 0.35 * smoothstep(0.6, 0.95, out): continue # gardens and squares
			var kx := l.z / PAD
			var kz := l.w / PAD
			var near := exp(-(pow((absf(x - l.x) - 170.0) / kx - 80.0, 2.0) + z * z / (kz * kz)) / (2.0 * 300.0 * 300.0)) * (1.0 if h == 0 else 0.86)
			var want := lerpf(34.0, 640.0, pow(near, 1.5)) * rng.randf_range(0.55, 1.12)
			var k := 0
			for q in kits.size(): if absf(kits[q][2] - want) < absf(kits[k][2] - want): k = q
			if k + 1 < kits.size() and rng.randf() < 0.3: k += 1
			if k == 0 and needles.has(h): k = 1 + rng.randi() % 3 # only one needle
			var size := rng.randf_range(0.90, 1.05)
			var made: Array = kits[k]
			var stand := Transform3D(Basis(Vector3.UP, PI * 0.25 + PI * 0.5 * (rng.randi() % 4)).scaled(Vector3.ONE * size), Vector3(x, -far * far / (2.0 * radius), z))
			s.solids.append([x, z, float(made[1]) * size, float(made[2]) * size, 0.0, -1.0, null, 0, stand, made[3]])
			s.solids[-1][4] = Campaign.tough(s.solids[-1])
			s.lots[Vector2i(i, j)] = s.solids.size() - 1
			sets.get_or_add(k, []).append(s.solids[-1])
			if k == 0: needles[h] = s.solids[-1]
	for k: int in sets:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kits[k][0] if k >= 0 else _palace()[0]
		mm.instance_count = sets[k].size()
		for i in sets[k].size():
			mm.set_instance_transform(i, sets[k][i][8])
			sets[k][i][6] = mm
			sets[k][i][7] = i
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		s.node.add_child(mi)
	s.node.add_child(_ground(s, radius))
	for l: Vector4 in s.lobes: _furnish(s, builder_, radius, l.x)
	s.node.add_child(_traffic(rng, s))
	high.build(s, rng)
	if Galaxy.here in Culture.GREEN: Greens.plant(s, rng, 15.0)
	for tallest: Array in needles.values():
		for i in 3:
			var t := TorusMesh.new()
			t.inner_radius = 62.0 + i * 24.0
			t.outer_radius = t.inner_radius + 5.0
			t.rings = 72
			t.ring_segments = 6
			t.material = ring
			var mi := MeshInstance3D.new()
			mi.mesh = t
			mi.position = Vector3(tallest[0], float(tallest[3]) * (0.80 + i * 0.09), tallest[1])
			mi.rotation = Vector3(0.12 * i, 0, 0.1)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.set_meta("tower", tallest)
			s.node.add_child(mi)
			rings.append(mi)


## Lamps, benches, planters and shelters along the inner streets, in pieces so that far ones cost nothing.
func _furnish(s: Campaign.Site, b: Builder, radius: float, mid: float) -> void:
	if _stuff.is_empty(): _stuff = [b.lamp(), b.furniture(0), b.furniture(1), b.furniture(2)]
	var lists := {}
	var n := int(620.0 / LOT)
	for i in range(-n, n + 1):
		for j in range(-n * 3, n * 3):
			for across in 2:
				for side: float in [-1.0, 1.0]:
					var a := i * LOT + side * 10.6
					var c := (j + 0.5) * LOT / 3.0
					if absf(fposmod(c / LOT + 0.5, 1.0) - 0.5) * LOT < 14.0: continue # not on a crossing
					var x := c if across else a
					var z := a if across else c
					if absf(x) < AVENUE + 4.0 or Vector2(x, z).length() > 640.0: continue
					x += mid
					if Layout.far(s, Vector2(x, z)) > 0.92 or Layout.wet(s, Vector2(x, z), 8.0): continue
					var turn := (0.0 if side > 0.0 else PI) if not across else (-PI * 0.5 if side > 0.0 else PI * 0.5)
					var kind := 0 if (j + i) % 2 == 0 else 1 + absi(i * 5 + j * 3 + across) % 3
					lists.get_or_add([kind, floori(x / 320.0), floori(z / 320.0)], []).append(Transform3D(Basis(Vector3.UP, turn - (PI * 0.5 if kind == 0 else 0.0)), Vector3(x, 0.2 - (x * x + z * z) / (2.0 * radius), z)))
	for key: Array in lists:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _stuff[key[0]]
		mm.instance_count = lists[key].size()
		for i in mm.instance_count: mm.set_instance_transform(i, lists[key][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.visibility_range_end = 620.0
		s.node.add_child(mi)


var _hall := []

func _palace() -> Array:
	if _hall.is_empty(): _hall = Culture.new(b, Galaxy.now()).palace(43.0, 190.0)
	return _hall


func _ground(s: Campaign.Site, radius: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var from := Vector2(1e9, 1e9)
	var to := -from
	for l: Vector4 in s.lobes:
		from = from.min(Vector2(l.x - l.z, l.y - l.w))
		to = to.max(Vector2(l.x + l.z, l.y + l.w))
	var n := int((to.x - from.x) / 50.0) + 1
	var m := int((to.y - from.y) / 50.0) + 1
	var at := func(i: int, j: int) -> void:
		var x := lerpf(from.x, to.x, i / float(n))
		var z := lerpf(from.y, to.y, j / float(m))
		st.set_normal(Vector3(x / radius, 1.0, z / radius).normalized())
		st.set_uv(Vector2(x, z))
		st.add_vertex(Vector3(x, 0.18 - (x * x + z * z) / (2.0 * radius), z))
	for i in n:
		for j in m:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]: at.call(i + q.x, j + q.y)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = street
	mi.set_instance_shader_parameter(&"one", s.lobes[0])
	mi.set_instance_shader_parameter(&"two", s.lobes[-1])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## A flying car, nose toward +z: a low hull, a glass cabin, four round lifters, lamps, and a glow underneath.
static func _car() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(q: Array, part: float, mid: Vector3) -> void:
		var out: Vector3 = (q[1] - q[0]).cross(q[2] - q[0])
		if out.length() < 1e-5: out = (q[2] - q[0]).cross(q[3] - q[0])
		out = out.normalized()
		var flip: bool = out.dot((q[0] + q[1] + q[2] + q[3]) * 0.25 - mid) < 0.0
		if flip: out = -out
		for j: int in ([0, 1, 2, 0, 2, 3] if flip else [0, 2, 1, 0, 3, 2]): # clockwise from outside
			st.set_normal(out)
			st.set_uv(Vector2(part, 0))
			st.set_color(Color.WHITE)
			st.add_vertex(q[j])
	var tube := func(rings: Array, part: float, ends: Array) -> void: # each ring: z, half as wide, bottom, top, how much the edges are cut
		var loops := []
		for r: Array in rings:
			var w: float = r[1]
			var c: float = r[4]
			var o: float = r[5] if r.size() > 5 else 0.0
			loops.append([Vector3(-w + c, r[2], r[0]), Vector3(w - c, r[2], r[0]), Vector3(w, r[2] + c, r[0]), Vector3(w, r[3] - c, r[0]), Vector3(w - c, r[3], r[0]), Vector3(-w + c, r[3], r[0]), Vector3(-w, r[3] - c, r[0]), Vector3(-w, r[2] + c, r[0])].map(func(v: Vector3) -> Vector3: return v + Vector3(o, 0, 0)))
		for i in loops.size() - 1:
			var mid := Vector3(rings[i][5] if rings[i].size() > 5 else 0.0, (rings[i][2] + rings[i][3]) * 0.5, (rings[i][0] + rings[i + 1][0]) * 0.5)
			for j in 8: quad.call([loops[i][j], loops[i][(j + 1) % 8], loops[i + 1][(j + 1) % 8], loops[i + 1][j]], part, mid)
		for e in 2: # closed at both ends
			var l: Array = loops[-e]
			var inside := Vector3(0, l[0].y, rings[1 if e == 0 else -2][0])
			for t: Array in [[0, 1, 2, 7], [7, 2, 3, 6], [6, 3, 4, 5]]: quad.call([l[t[0]], l[t[1]], l[t[2]], l[t[3]]], ends[e], inside)
	tube.call([[-5.4, 1.5, 0.05, 0.75, 0.2], [-4.6, 1.9, -0.45, 0.95, 0.3], [-1.0, 2.05, -0.6, 0.85, 0.32], [2.4, 1.95, -0.55, 0.55, 0.3], [4.6, 1.6, -0.35, 0.22, 0.2], [5.5, 1.15, -0.2, 0.05, 0.1]], 0.0, [3.0, 2.0])
	tube.call([[-3.6, 1.0, 0.6, 0.98, 0.12], [-2.0, 1.35, 0.6, 1.65, 0.35], [0.4, 1.35, 0.5, 1.7, 0.38], [3.0, 1.0, 0.2, 0.55, 0.1]], 1.0, [1.0, 1.0])
	for x: float in [-1.0, 1.0]:
		for z: float in [-3.3, 3.1]:
			tube.call([[z - 1.5, 0.34, -0.45, 0.1, 0.12], [z - 1.1, 0.62, -0.68, 0.32, 0.25], [z + 1.0, 0.62, -0.68, 0.32, 0.25], [z + 1.5, 0.34, -0.45, 0.1, 0.12]].map(func(r: Array) -> Array: return r + [x * 2.25]), 0.0, [4.0, 0.0])
			quad.call([Vector3(x * 0.4, -0.64, z - 1.0), Vector3(x * 1.4, -0.64, z - 1.0), Vector3(x * 1.4, -0.64, z + 1.0), Vector3(x * 0.4, -0.64, z + 1.0)], 4.0, Vector3.ZERO)
	return st.commit()


func _traffic(rng: RandomNumberGenerator, s: Campaign.Site) -> MultiMeshInstance3D:
	var body := _car()
	body.surface_set_material(0, cars)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = body
	mm.instance_count = int(clampf(520.0 * Layout.size(s) / (PI * PAD * PAD), 300.0, 1000.0))
	var n := int(Layout.bound(s) / LOT)
	for i in mm.instance_count:
		var way := 1.0 if rng.randf() < 0.5 else -1.0
		var across_x := rng.randf() < 0.5
		var line := 0.0
		var way_ := Vector2(1e9, -1e9)
		for go in 30: # a street of this city
			line = rng.randi_range(-n + 1, n - 1) * LOT
			if not across_x:
				if absf(line) < AVENUE: line = signf(line + 0.1) * LOT * 2.0
				if s.lobes.size() > 1 and absf(line - s.lobes[1].x) < AVENUE: line += LOT * 2.0
			way_ = Layout.span(s, -line if across_x else line, not across_x, -40.0)
			if way_.y - way_.x > 300.0: break
		if way_.y <= way_.x: way_ = Vector2(-400, 400)
		var mid := (way_.x + way_.y) * 0.5
		var reach := (way_.y - way_.x) * 0.5
		s.sky_spans.append(Vector2(mid, reach))
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_color(i, Color(1.0 if across_x else 0.0, reach / 1000.0, mid / 1000.0))
		s.sky_paths.append(Color(line + way * 6.0, 26.0 + 34.0 * (rng.randi() % 6) + way * 6.0, rng.randf(), way * rng.randf_range(32.0, 58.0)))
		mm.set_instance_custom_data(i, s.sky_paths[i])
		s.sky_ways.append(across_x)
		s.flyers.get_or_add(Vector2i(int(across_x), roundi(line / LOT)), []).append(i)
	s.sky_cars = mm
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3(-n * LOT - 200.0, -60, -n * LOT - 200.0), Vector3(n * LOT * 2.0 + 400.0, 350, n * LOT * 2.0 + 400.0))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Where a flying car is now, in site space. The same sum as in traffic.gdshader.
func flyer(s: Campaign.Site, i: int) -> Vector3:
	var c := s.sky_paths[i]
	var reach := s.sky_spans[i].y
	var z := (fposmod(c.b + clock * c.a / (2.0 * reach), 1.0) * 2.0 - 1.0) * reach + s.sky_spans[i].x
	var v := Vector3(c.r, c.g, z)
	if s.sky_ways[i]: v = Vector3(v.z, v.y, -v.x)
	v.y -= (v.x * v.x + v.z * v.z) / (2.0 * bend)
	return v


## The flying car that a line from a to b touches, or -1. Site space.
func flyer_hit(s: Campaign.Site, a: Vector3, c: Vector3, room: float) -> int:
	if s.sky_cars == null or minf(a.y, c.y) > 240.0: return -1
	var p := (a + c) * 0.5
	for key: Vector2i in [Vector2i(0, roundi(p.x / LOT)), Vector2i(1, roundi(-p.z / LOT))]:
		for i: int in s.flyers.get(key, []):
			if s.lost.has(i): continue
			var q := flyer(s, i)
			if absf(q.y - p.y) < 40.0 and Geometry3D.get_closest_point_to_segment(q, a, c).distance_to(q) < room: return i
	return -1


func update(dt: float, night: float) -> void:
	clock = fmod(clock + dt, 36000.0)
	cars.set_shader_parameter(&"clock", clock)
	for m: ShaderMaterial in [glass, street, cars]: m.set_shader_parameter(&"night", night)
	ring.albedo_color = Color(other.r * 3.0 + 0.1, other.g * 3.0 + 0.1, other.b * 3.0 + 0.1) * lerpf(1.0, 0.16, night)
	for i in rings.size():
		if not is_instance_valid(rings[i]): continue
		rings[i].rotate_object_local(Vector3.UP, dt * 0.1)
		rings[i].rotate_y(dt * (0.25 + 0.1 * (i % 3)) * (1.0 if i % 2 == 0 else -1.0))
		rings[i].visible = float((rings[i].get_meta("tower") as Array)[5]) < 0.0 # they go out when the tower falls
