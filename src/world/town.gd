class_name Town
extends RefCounted
## An ordinary town: streets around a runway, towers in the middle, flats around them, homes with
## gardens at the edge, hangars at the ends of the runway, and real trees, lamps and parked cars.

const PITCH := 60.0
const FIRST := 60.0 # middle of the street nearest the runway
const ROAD := 7.5
const EDGE := 262.0

var b: Builder
var radius: float
var kits := {}
var tree_card: ArrayMesh
var tree_mat: ShaderMaterial
var tree_kinds := [5.0, 6.0, 7.0, 8.0]
var _lamp: ArrayMesh
var mat: ShaderMaterial # of the buildings, when they are not the ordinary kind
const CARS_WIDE := 130.0 # one group of parked cars (m)
const CARS_NEAR := 230.0 # beyond this they are plain
var _car: ArrayMesh
var _far_car: ArrayMesh
var _stuff: Array[ArrayMesh] = []


func _init(builder: Builder, _world_seed: int, r: float) -> void:
	b = builder
	radius = r
	kits = {"tower": [b.tower(), b.tower(), b.tower()], "flats": [b.flats(), b.flats(), b.flats()], "house": [b.house(), b.house(), b.house(), b.house()],
		"hangar": [b.hangar(), b.hangar()], "dome": [b.dome()], "tanks": [b.tanks()], "mast": [b.mast()]}
	var culture := Culture.new(b, Galaxy.now())
	if culture.style != "old":
		var rng := RandomNumberGenerator.new()
		rng.seed = Galaxy.now().seed_ + 3
		for k: String in ["tower", "flats", "house"]:
			for i in kits[k].size(): kits[k][i] = culture.building(k, rng)
		mat = culture.mat
	_lamp = b.lamp()
	_car = b.car()
	_far_car = b.far_car()
	var star := Galaxy.now()
	tree_card = PlanetTerrain._make_cards(1)
	tree_mat = PlanetTerrain.plant_material("#define CROWN\n#define TOWN", 1, star.soft_flora())
	if star.kind in ["amber", "ember"] and star.number > 0: tree_kinds = [9.0, 9.0, 5.0]
	elif star.kind == "pale": tree_kinds = [0.0, 1.0, 2.0, 3.0]


func _drop(x: float, z: float) -> float:
	return -(x * x + z * z) / (2.0 * radius)


func build(s: Campaign.Site, rng: RandomNumberGenerator) -> void:
	var spots := {}
	var trees := []
	var cars := []
	var lamps := []
	var ground := Builder.Shape.new()
	var put := func(kind: String, x: float, z: float, turn: float) -> void:
		var n: int = rng.randi() % kits[kind].size()
		var made: Array = kits[kind][n]
		var size := rng.randf_range(0.94, 1.06)
		var stand := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * size), Vector3(x, _drop(x, z) + 0.2, z))
		s.solids.append([x, z, float(made[1]) * size, float(made[2]) * size, 0.0, -1.0, null, 0, stand, made[3]])
		s.solids[-1][4] = Campaign.tough(s.solids[-1])
		spots.get_or_add([kind, n], []).append(s.solids[-1])
	var tree := func(x: float, z: float, tall: float) -> void:
		trees.append([Vector3(x, _drop(x, z), z), tall])
	var paved := func(x: float, z: float, hx: float, hz: float, surface: int) -> void: # a raised block with a kerb
		b.strip(ground, Vector2(x, z - hz), Vector2(x, z + hz), hx * 2.0, 0.30, Builder.ink(surface), radius)
		ground.move = Transform3D(Basis.IDENTITY, Vector3(0, _drop(x, z), 0))
		b.walls(ground, b.rect(hx, hz, Vector2(x, z)), -0.4, 0.30, Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5))
		ground.move = Transform3D.IDENTITY

	# blocks, from the middle outward
	var dome_done := false
	var many := int(Layout.bound(s) / PITCH) + 1
	var main: Vector4 = s.lobes[0]
	for side: float in [-1.0, 1.0]:
		for i in many:
			for j in range(-many, many + 1):
				var x := side * (FIRST + PITCH * (i + 0.5))
				var z := j * PITCH
				var here := Vector2(x, z)
				if Layout.far(s, here) > 1.0 or Layout.wet(s, here, 36.0): continue
				var l: Vector4 = s.lobes[Layout.half(s, here)]
				var room := (PITCH - ROAD) * 0.5
				var q := PI * 0.5 * (rng.randi() % 4)
				var middle := Vector2((absf(x) - 90.0 if l == main else x - l.x) * EDGE / l.z, z * 0.8 * EDGE / l.w).length()
				if s.capital and i == 0 and j == 0 and side > 0.0: # the seat of its government
					paved.call(x, z, room, room, Builder.PAVING)
					if not kits.has("palace"): kits["palace"] = [Culture.new(b, Galaxy.now()).palace(24.0, 88.0)]
					put.call("palace", x, z, 0.0)
				elif absf(z) > main.w - 72.0 and i == 0: # works at the ends of the runway
					paved.call(x, z, room, room, Builder.GRAVEL)
					if rng.randf() < 0.65: put.call("hangar", x, z, PI * 0.5)
					else: put.call("tanks", x, z, q)
				elif middle < 75.0 and rng.randf() < 0.85:
					paved.call(x, z, room, room, Builder.PAVING)
					if not dome_done and rng.randf() < 0.22:
						dome_done = true
						put.call("dome", x, z, q)
					else: put.call("tower", x, z, q)
					for k in 8:
						var c := Vector2(1, 0).rotated(k * PI * 0.25 + PI * 0.125) * 23.0
						tree.call(x + clampf(c.x * 1.2, -22, 22), z + clampf(c.y * 1.2, -22, 22), rng.randf_range(5.0, 8.0))
				elif middle < 150.0 and rng.randf() < 0.75:
					paved.call(x, z, room, room, Builder.PAVING if rng.randf() < 0.5 else Builder.GRAVEL)
					for e: float in [-1.0, 1.0]: put.call("flats", x, z + e * 14.5, 0.0 if e > 0.0 else PI)
					for k in 5: tree.call(x + (k - 2) * 9.0, z + rng.randf_range(-2.0, 2.0), rng.randf_range(5.0, 9.0))
					for k in 6: if rng.randf() < 0.7: cars.append([x - 14.0 + k * 3.0, z + rng.randf_range(4.0, 5.0) * (1.0 if k % 2 else -1.0), 0.0])
				elif rng.randf() < 0.10: # a park
					for k in 16: tree.call(x + rng.randf_range(-24, 24), z + rng.randf_range(-24, 24), rng.randf_range(7.0, 14.0))
				else: # homes and gardens
					for e: float in [-1.0, 1.0]:
						for k in 3:
							var hx := x + (k - 1) * 17.0 + rng.randf_range(-1.0, 1.0)
							var hz := z + e * rng.randf_range(12.5, 15.0)
							put.call("house", hx, hz, (0.0 if e > 0.0 else PI) + rng.randf_range(-0.06, 0.06))
							b.strip(ground, Vector2(hx + 5.0, hz), Vector2(hx + 5.0, z + e * 26.0), 3.0, 0.2, Builder.ink(Builder.GRAVEL), radius)
							if rng.randf() < 0.5: cars.append([hx + 5.0, hz + e * 7.5, PI * 0.5 * 0.0])
							if rng.randf() < 0.85: tree.call(hx + rng.randf_range(-6, 1), z + e * rng.randf_range(2.0, 6.0), rng.randf_range(4.5, 11.0))
					for k in 3: tree.call(x + rng.randf_range(-24, 24), z + rng.randf_range(-2, 2), rng.randf_range(5.0, 9.0))
	put.call("mast", -44.0, 30.0 + rng.randf_range(-20.0, 20.0), 0.0)
	if not s.solids.is_empty(): s.tower = Vector3(s.solids[-1][0], s.solids[-1][3], s.solids[-1][1])

	# streets
	var street := Builder.ink(Builder.STREET)
	for side: float in [-1.0, 1.0]:
		for i in many + 1:
			var x := side * (FIRST + PITCH * i)
			for h in s.lobes.size():
				var o := Layout.span(s, x, true, 34.0, h)
				if o.y - o.x < 80.0 or Layout.half(s, Vector2(x, 0)) != h: continue
				b.strip(ground, Vector2(x, o.x), Vector2(x, o.y), ROAD, 0.16, street, radius)
				var n := int((o.y - o.x) / 26.0)
				for k in n: # the lamps stand where the shader draws their light
					var z := o.x + (k + 0.5) * 26.0
					lamps.append([x + ROAD * 0.5 + 0.9, z, -PI * 0.5])
					if rng.randf() < 0.55: cars.append([x - ROAD * 0.5 + 1.1, z + rng.randf_range(4.0, 9.0), 0.0])
		for j in range(-many - 1, many + 1):
			var z := (j + 0.5) * PITCH
			var o := Layout.span(s, z, false, 34.0, 0)
			if side * (o.y if side > 0.0 else o.x) > FIRST + 20.0: b.strip(ground, Vector2(side * FIRST, z), Vector2(o.y if side > 0.0 else o.x, z), ROAD, 0.18, street, radius)
			if s.lobes.size() > 1 and side > 0.0:
				o = Layout.span(s, z, false, 34.0, 1)
				if o.y - o.x > 60.0: b.strip(ground, Vector2(o.x, z), Vector2(o.y, z), ROAD, 0.18, street, radius)
	# the apron between the runway and the first street
	b.strip(ground, Vector2(-44.0, -70.0), Vector2(-44.0, 90.0), 26.0, 0.17, Builder.ink(Builder.GRAVEL), radius)
	b.strip(ground, Vector2(-58.0, 0.0), Vector2(-16.0, 0.0), 12.0, 0.19, Builder.ink(Builder.ASPHALT), radius)
	b.strip(ground, Vector2(16.0, 0.0), Vector2(58.0, 0.0), 12.0, 0.19, Builder.ink(Builder.ASPHALT), radius)

	for i in s.solids.size(): # so that a shot only asks the houses it passes
		var o: Array = s.solids[i]
		var r := float(o[2]) + 3.0
		for u in range(floori((o[0] - r) / PITCH), floori((o[0] + r) / PITCH) + 1):
			for v in range(floori((o[1] - r) / PITCH), floori((o[1] + r) / PITCH) + 1): s.cells.get_or_add(Vector2i(u, v), []).append(i)
	for key: Array in spots:
		var list: Array = spots[key]
		var mm := _many(s, kits[key[0]][key[1]][0], list.size())
		for i in list.size():
			mm.set_instance_transform(i, list[i][8])
			list[i][6] = mm
			list[i][7] = i
	if Galaxy.here in Culture.GREEN: Greens.plant(s, rng, 5.5)
	var g := MeshInstance3D.new()
	g.mesh = ground.done(b.material)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.node.add_child(g)
	var lm := _many(s, _lamp, lamps.size(), 1500.0)
	for i in lamps.size(): lm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, lamps[i][2]), Vector3(lamps[i][0], _drop(lamps[i][0], lamps[i][1]) + 0.1, lamps[i][1])))
	if _stuff.is_empty(): for k in 3: _stuff.append(b.furniture(k))
	for k in 3:
		var here := range(lamps.size()).filter(func(i: int) -> bool: return (i * 7 + int(absf(float(lamps[i][0])))) % 5 == k)
		var fm := _many(s, _stuff[k], here.size(), 700.0)
		for i in here.size():
			var l: Array = lamps[here[i]]
			var z := float(l[1]) + 7.0
			fm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, 0.0), Vector3(float(l[0]) + 1.1, _drop(l[0], z) + 0.12, z)))
	# parked cars, in groups: full models close by, plain ones farther out. All of them in full were most of what a town cost to draw.
	var groups := {}
	for i in cars.size(): groups.get_or_add(Vector2i(floori(float(cars[i][0]) / CARS_WIDE), floori(float(cars[i][1]) / CARS_WIDE)), []).append(Transform3D(Basis(Vector3.UP, float(cars[i][2]) + PI * (i % 2)), Vector3(cars[i][0], _drop(cars[i][0], cars[i][1]) + 0.17, cars[i][1])))
	for g_: Vector2i in groups:
		for far in 2:
			var cm := _many(s, _far_car if far else _car, groups[g_].size(), 1500.0 if far else CARS_NEAR)
			for i in groups[g_].size(): cm.set_instance_transform(i, groups[g_][i])
			var node: MultiMeshInstance3D = s.node.get_child(-1)
			node.set_instance_shader_parameter(&"first", float(absi(g_.x * 37 + g_.y * 101) % 900)) # or every group starts with the same colours
			if far:
				node.visibility_range_begin = CARS_NEAR
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# trees
	var tm := MultiMesh.new()
	tm.transform_format = MultiMesh.TRANSFORM_3D
	tm.use_custom_data = true
	tm.mesh = tree_card
	tm.instance_count = trees.size()
	for i in trees.size():
		tm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * float(trees[i][1])), trees[i][0]))
		tm.set_instance_custom_data(i, Color(tree_kinds[rng.randi() % tree_kinds.size()], 0, 0.5, rng.randf()))
	var ti := MultiMeshInstance3D.new()
	ti.multimesh = tm
	ti.material_override = tree_mat
	ti.custom_aabb = AABB(Vector3(-many * PITCH - 80.0, -60, -many * PITCH - 80.0), Vector3(many * PITCH * 2.0 + 160.0, 110, many * PITCH * 2.0 + 160.0))
	s.node.add_child(ti)


func _many(s: Campaign.Site, mesh: Mesh, n: int, seen := 0.0) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = seen
	s.node.add_child(mi)
	return mm
