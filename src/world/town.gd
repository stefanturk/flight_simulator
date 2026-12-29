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
var _car: ArrayMesh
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
	for side: float in [-1.0, 1.0]:
		for i in 4:
			for j in range(-4, 5):
				var x := side * (FIRST + PITCH * (i + 0.5))
				var z := j * PITCH
				var far := Vector2(x, z).length()
				if far > EDGE: continue
				var room := (PITCH - ROAD) * 0.5
				var q := PI * 0.5 * (rng.randi() % 4)
				var middle := Vector2(absf(x) - 90.0, z * 0.8).length()
				if absf(z) > 190.0 and i == 0: # works at the ends of the runway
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
		for i in 5:
			var x := side * (FIRST + PITCH * i)
			var long := sqrt(maxf(pow(EDGE + 34.0, 2.0) - x * x, 0.0))
			if long < 40.0: continue
			b.strip(ground, Vector2(x, -long), Vector2(x, long), ROAD, 0.16, street, radius)
			var n := int(long * 2.0 / 26.0)
			for k in n: # the lamps stand where the shader draws their light
				var z := -long + (k + 0.5) * 26.0
				lamps.append([x + ROAD * 0.5 + 0.9, z, -PI * 0.5])
				if rng.randf() < 0.55: cars.append([x - ROAD * 0.5 + 1.1, z + rng.randf_range(4.0, 9.0), 0.0])
		for j in range(-5, 5):
			var z := (j + 0.5) * PITCH
			var long := sqrt(maxf(pow(EDGE + 34.0, 2.0) - z * z, 0.0))
			if long < FIRST + 20.0: continue
			b.strip(ground, Vector2(side * FIRST, z), Vector2(side * long, z), ROAD, 0.18, street, radius)
	# the apron between the runway and the first street
	b.strip(ground, Vector2(-44.0, -70.0), Vector2(-44.0, 90.0), 26.0, 0.17, Builder.ink(Builder.GRAVEL), radius)
	b.strip(ground, Vector2(-58.0, 0.0), Vector2(-16.0, 0.0), 12.0, 0.19, Builder.ink(Builder.ASPHALT), radius)
	b.strip(ground, Vector2(16.0, 0.0), Vector2(58.0, 0.0), 12.0, 0.19, Builder.ink(Builder.ASPHALT), radius)

	for key: Array in spots:
		var list: Array = spots[key]
		var mm := _many(s, kits[key[0]][key[1]][0], list.size())
		for i in list.size():
			mm.set_instance_transform(i, list[i][8])
			list[i][6] = mm
			list[i][7] = i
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
	var cm := _many(s, _car, cars.size(), 1500.0)
	for i in cars.size(): cm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(cars[i][2]) + PI * (i % 2)), Vector3(cars[i][0], _drop(cars[i][0], cars[i][1]) + 0.17, cars[i][1])))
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
	ti.custom_aabb = AABB(Vector3(-320, -40, -320), Vector3(640, 80, 640))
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
