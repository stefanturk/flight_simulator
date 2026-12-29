class_name Landmarks
extends Node3D
## Huge natural shapes scattered over a world, each world with its own two or three kinds. All are solid.
## The world is divided into cells; the same cell always grows the same things.

class Cluster:
	var at := [0.0, 0.0, 0.0] # planet space, on the sphere
	var axes := Basis.IDENTITY
	var things: Array = [] # [kind index, x, z, size, turn, ground height]
	var need := 0 # heights still to be measured
	var node: Node3D
	var seen := 0

const CELL := 2400.0
const REACH := 13000.0
const KINDS := ["arch", "canopy", "spire", "ribs", "crystal"]

var frame: PlanetFrame
var campaign: Campaign
var shapes: Array = [] # [mesh, [[path points], [radii]], most size]
var _cells := {}
var _asked: Array = []
var _n := 0
var _looked := Vector3.ZERO
var _seed := 0
var _peak: Array = []
var _card: ArrayMesh
var _crown_mat: ShaderMaterial
var _leaf := 0.0 # 1 while making leaves


func setup(c: Campaign, star: Galaxy.Star) -> void:
	campaign = c
	frame = c.frame
	if c.player and c.player.volcano: _peak = [Vector3(c.player.volcano.at[0], c.player.volcano.at[1], c.player.volcano.at[2]) / frame.radius, c.player.volcano.high]
	_seed = star.seed_
	_card = PlanetTerrain._make_cards(1)
	_crown_mat = PlanetTerrain.plant_material("#define CROWN", 1, star.soft_flora())
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed * 13 + 1
	var kinds := KINDS.duplicate()
	for i in range(kinds.size() - 1, 0, -1): # shuffle with our own numbers
		var j := rng.randi() % (i + 1)
		var t: String = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = t
	if star.number == 0: kinds = ["arch", "canopy", "spire"]
	var stone := Vector3(0.62, 0.56, 0.50) * star.rock
	for k: String in kinds.slice(0, 2 + rng.randi() % 2 if star.number > 0 else 3):
		var m := ShaderMaterial.new()
		m.shader = load("res://src/world/organic.gdshader")
		m.set_shader_parameter(&"rock", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
		m.set_shader_parameter(&"rock_n", load("res://assets/textures/rock_face_03_nor_gl_2k.jpg"))
		var plant := Vector3(0.12, 0.145, 0.06) * star.soft_flora()
		var glow := Color.from_hsv(rng.randf(), 0.5, 1.0)
		var body := stone
		match k:
			"canopy": body = Vector3(0.34, 0.24, 0.17) * (star.flora * 0.5 + Vector3.ONE * 0.5)
			"ribs": body = Vector3(0.80, 0.76, 0.66)
			"crystal": body = Vector3(glow.r, glow.g, glow.b) * 0.7
		m.set_shader_parameter(&"body", Color(body.x, body.y, body.z))
		m.set_shader_parameter(&"top", Color(plant.x, plant.y, plant.z))
		m.set_shader_parameter(&"glow", glow)
		m.set_shader_parameter(&"glow_on", 1.0 if k == "crystal" else (0.8 if k == "canopy" or rng.randf() < 0.3 else 0.0))
		m.set_shader_parameter(&"glassy", 1.0 if k == "crystal" else 0.0)
		m.set_shader_parameter(&"leafy", 1.0 if k == "canopy" else 0.0)
		for v in 2: shapes.append(_shape(k, rng, m))


# ------------------------------------------------------------------ shapes, about 100 m tall at size 1

func _sweep(st: SurfaceTool, path: Array, radii: Array, sides: int, rough: float, rng: RandomNumberGenerator) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = rng.randi()
	noise.frequency = 0.035
	var rings := []
	var side := Vector3.ZERO
	for i in path.size():
		var way: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO: side = way.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		side = (side - way * side.dot(way)).normalized()
		var other := way.cross(side)
		var ring := []
		for j in sides:
			var a := TAU * j / sides
			var out := side * cos(a) + other * sin(a)
			var p: Vector3 = path[i] + out * float(radii[i])
			ring.append(path[i] + out * float(radii[i]) * (1.0 + noise.get_noise_3dv(p) * rough))
		rings.append(ring)
	for i in rings.size() - 1:
		for j in sides:
			var k := (j + 1) % sides
			var q := [rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]]
			for v: int in [0, 2, 1, 0, 3, 2]:
				var mid: Vector3 = path[i] if v < 2 else path[i + 1]
				st.set_smooth_group(0)
				st.set_color(Color(_leaf, 0, 0))
				st.set_normal((q[v] - mid).normalized())
				st.add_vertex(q[v])


func _shape(kind: String, rng: RandomNumberGenerator, m: Material) -> Array:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var solid := []
	var leaves := [] # clusters of leaves on a giant tree
	var add := func(path: Array, radii: Array, sides: int, rough: float) -> void:
		_sweep(st, path, radii, sides, rough, rng)
		solid.append([path, radii])
	match kind:
		"arch": # wide enough to fly through
			var path := []
			var radii := []
			var lean := rng.randf_range(-14.0, 14.0)
			var span := rng.randf_range(62.0, 85.0)
			for i in 41:
				var a := lerpf(-0.12, PI + 0.12, i / 40.0)
				path.append(Vector3(-cos(a) * span, sin(a) * 88.0 - 6.0, sin(a) * lean + sin(a * 3.0) * 5.0))
				radii.append(lerpf(8.0, 19.0, pow(absf(cos(a)), 1.6)) * rng.randf_range(0.9, 1.12))
			for i in range(1, 40): radii[i] = (radii[i - 1] + radii[i] * 2.0 + radii[i + 1]) / 4.0
			add.call(path, radii, 26, 0.55)
		"canopy": # one trunk, spreading roof
			var path := []
			var radii := []
			for i in 12:
				var f := i / 11.0
				path.append(Vector3(sin(f * 2.4) * 5.0, f * 92.0 - 8.0, cos(f * 2.0) * 5.0))
				radii.append(4.0 + 11.0 * pow(1.0 - f, 3.0) + 5.0 * pow(f, 5.0))
			add.call(path, radii, 24, 0.35)
			var crowns := [[Vector3(4, 98, 0), 34.0]]
			for c in 7: # limbs, each carrying its own cloud of leaves
				var a := TAU * c / 7.0 + rng.randf_range(-0.25, 0.25)
				var far := rng.randf_range(27.0, 44.0)
				var from := Vector3(3, 74.0 + (c % 3) * 4.0, 0) # high enough to fly under
				var to := Vector3(cos(a) * far, rng.randf_range(83.0, 97.0), sin(a) * far)
				var limb := []
				var thick := []
				for i in 6:
					var f := i / 5.0
					limb.append(from.lerp(to, f) + Vector3(0, sin(f * PI) * 2.0, 0))
					thick.append(lerpf(4.2, 1.3, f))
				add.call(limb, thick, 7, 0.25)
				crowns.append([to + Vector3(0, 1, 0), rng.randf_range(17.0, 26.0)])
			_leaf = 1.0
			for c: Array in crowns:
				var r: float = c[1]
				var o: Vector3 = c[0]
				for i in int(r * 0.52): # evenly over the top and rim
					var f := (i + 0.5) / int(r * 0.52)
					var y := lerpf(1.0, -0.30, f)
					var a := i * 2.39996 + r
					var out := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
					leaves.append([o + Vector3(0, 3, 0) + out * Vector3(r * 0.80, 8.0, r * 0.80), (out * Vector3(0.9, 1.0, 0.9) + Vector3(0, 0.55, 0)).normalized(), rng.randf_range(13.0, 19.0), rng.randf()])
				r *= 0.86 # the solid middle, dark behind the leaves
				add.call([o + Vector3(0, -4, 0), o + Vector3(0, 0, 0), o + Vector3(0, 5, 0), o + Vector3(0, 11, 0), o + Vector3(0, 14, 0)], [r * 0.45, r * 0.95, r, r * 0.66, 0.5], 18, 0.65)
			_leaf = 0.0
		"spire":
			for c in 3:
				var path := []
				var radii := []
				var o := Vector3(rng.randf_range(-24, 24), 0, rng.randf_range(-24, 24)) if c > 0 else Vector3.ZERO
				var tall := 110.0 if c == 0 else rng.randf_range(35.0, 75.0)
				var turn := rng.randf_range(1.5, 4.5)
				for i in 16:
					var f := i / 15.0
					path.append(o + Vector3(sin(f * turn) * 9.0, f * tall - 8.0, cos(f * turn) * 9.0 - 9.0))
					radii.append(maxf((17.0 if c == 0 else 11.0) * pow(1.0 - f, 0.75) * (1.0 + 0.25 * sin(f * 19.0)), 0.3))
				add.call(path, radii, 20, 0.6)
		"ribs": # what is left of something enormous
			for c in 6:
				var z := (c - 2.5) * 27.0
				var big := 1.0 - absf(c - 2.2) * 0.13
				for s: float in [-1.0, 1.0]:
					var path := []
					var radii := []
					for i in 13:
						var f := i / 12.0
						var a := f * 2.35
						path.append(Vector3(s * (sin(a) * 46.0 + 3.0) * big, (1.0 - cos(a)) * 46.0 * big - 8.0, z + f * f * 13.0))
						radii.append(maxf(5.4 * (1.0 - f * 0.86) * big, 0.4))
					add.call(path, radii, 9, 0.2)
			var back := []
			var br := []
			for i in 15:
				back.append(Vector3(sin(i * 0.5) * 3.0, -1.0, (i - 7) * 14.0))
				br.append(6.5 * (1.0 - absf(i - 7) * 0.09) * (1.15 if i % 2 == 0 else 0.8))
			add.call(back, br, 10, 0.2)
		"crystal":
			for c in 9:
				var lean := Vector3(rng.randf_range(-0.5, 0.5), 1.0, rng.randf_range(-0.5, 0.5)).normalized() if c > 0 else Vector3(0.06, 1, 0.03).normalized()
				var o := Vector3(rng.randf_range(-26, 26), -6, rng.randf_range(-26, 26)) if c > 0 else Vector3(0, -6, 0)
				var tall := 105.0 if c == 0 else rng.randf_range(22.0, 66.0)
				var r := tall * 0.10
				add.call([o, o + lean * tall * 0.8, o + lean * tall], [r * 0.8, r, 0.2], 6, 0.0)
	if kind == "crystal": st.generate_normals(true) # sharp facets
	elif kind == "canopy":
		st.index()
		st.generate_normals() # or the flat tops would be shaded as if they stood upright
	var mesh := st.commit()
	if kind == "crystal": # flat faces instead of smooth ones
		var flat := SurfaceTool.new()
		flat.begin(Mesh.PRIMITIVE_TRIANGLES)
		var v: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, v.size(), 3):
			var n := (v[i + 2] - v[i]).cross(v[i + 1] - v[i]).normalized()
			for j in 3:
				flat.set_normal(n)
				flat.add_vertex(v[i + j])
		mesh = flat.commit()
	mesh.surface_set_material(0, m)
	return [mesh, solid, kind, m, leaves]


# ------------------------------------------------------------------ cells

## Which cells are near. Runs a few times a second; new clusters wait for their heights.
func _look_round() -> void:
	var up := frame.up_dir()
	var a := up.abs()
	var r := frame.radius
	var steps := int(ceilf(2.0 * r / CELL))
	var span := int(ceilf(REACH / CELL)) + 1
	_n += 1
	for f in 6:
		var face: Array = PlanetTerrain.FACES[f]
		var along: float = up.dot(face[0])
		if along < 0.45: continue
		var ci := int((up.dot(face[1]) / along * 0.5 + 0.5) * steps)
		var cj := int((up.dot(face[2]) / along * 0.5 + 0.5) * steps)
		for i in range(maxi(ci - span, 0), mini(ci + span + 1, steps)):
			for j in range(maxi(cj - span, 0), mini(cj + span + 1, steps)):
				var key := Vector3i(f, i, j)
				if _cells.has(key):
					if _cells[key]: _cells[key].seen = _n
					continue
				var rng := RandomNumberGenerator.new()
				rng.seed = hash(key) + _seed * 7919
				if rng.randf() > 0.42:
					_cells[key] = null
					continue
				var u := ((i + rng.randf_range(0.2, 0.8)) / steps) * 2.0 - 1.0
				var v := ((j + rng.randf_range(0.2, 0.8)) / steps) * 2.0 - 1.0
				var d: Vector3 = face[0] + face[1] * u + face[2] * v
				var at := [d.x, d.y, d.z]
				PlanetFrame._normalize(at)
				if Vector3(at[0], at[1], at[2]).distance_to(up) * r > REACH: continue
				if _peak and Vector3(at[0], at[1], at[2]).distance_to(_peak[0]) * r < _peak[1] * 2.6 + 900.0: # not on the volcano
					_cells[key] = null
					continue
				var c := Cluster.new()
				for q in 3: c.at[q] = at[q] * r
				var y := Vector3(at[0], at[1], at[2])
				var x := y.cross(Vector3(0.36, 0.48, 0.8)).normalized()
				c.axes = Basis(x, y, x.cross(y))
				c.seen = _n
				_plant(c, rng)
				_cells[key] = c
	for key: Vector3i in _cells.keys():
		var c: Cluster = _cells[key]
		if c == null:
			if _cells.size() > 900: _cells.erase(key)
		elif c.seen != _n or frame.to_world(c.at[0], c.at[1], c.at[2]).length() > REACH * 1.25:
			if c.node: c.node.queue_free()
			_cells.erase(key)


func _plant(c: Cluster, rng: RandomNumberGenerator) -> void:
	var small := clampf(frame.radius / 60000.0, 0.4, 1.0)
	var pair := rng.randi() % (shapes.size() / 2) * 2
	var kind: String = shapes[pair][2]
	var count: int = {"arch": 2, "canopy": 7, "spire": 6, "ribs": 1, "crystal": 5}[kind] + rng.randi() % 3
	for i in count:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * (900.0 if count > 3 else 560.0) * small
		var size := rng.randf_range(0.8, 2.3) * (1.6 if i == 0 else 1.0) * small
		c.things.append([pair + rng.randi() % 2, cos(a) * d, sin(a) * d, size, rng.randf() * TAU, NAN])
	c.need = c.things.size()


func wanted_probes(most: int) -> Array[Vector3]:
	_asked.clear()
	var out: Array[Vector3] = []
	for key: Vector3i in _cells:
		var c: Cluster = _cells[key]
		if c == null or c.need == 0: continue
		for t: Array in c.things:
			if not is_nan(t[5]): continue
			if out.size() >= most: return out
			out.append((c.axes * Vector3(t[1], frame.radius, t[2])).normalized())
			_asked.append([c, t])
	return out


func got_probes(p: PackedFloat32Array, from: int) -> void:
	for i in _asked.size():
		var c: Cluster = _asked[i][0]
		var t: Array = _asked[i][1]
		if from + i >= p.size() or not is_nan(t[5]): continue
		t[5] = p[from + i]
		c.need -= 1
		if c.need == 0: _grow(c)
	_asked.clear()


func _grow(c: Cluster) -> void:
	c.node = Node3D.new()
	add_child(c.node)
	var here := Vector3(c.at[0], c.at[1], c.at[2]).normalized()
	var sets := {}
	var keep := []
	for t: Array in c.things:
		var flat := Vector2(t[1], t[2]).length_squared() / (2.0 * frame.radius)
		var clear := true
		var spot: Vector3 = (c.axes * Vector3(t[1], frame.radius, t[2])).normalized()
		for s in campaign.sites: # never on a town or its approach
			if s.kind == "base" and spot.distance_to(Vector3(s.dir[0], s.dir[1], s.dir[2])) * frame.radius < s.pad + 520.0: clear = false
		if not clear or t[5] < -45.0: continue
		t[5] -= flat
		keep.append(t)
		sets.get_or_add(t[0], []).append(Transform3D(Basis(Vector3.UP, t[4]).scaled(Vector3.ONE * t[3]), Vector3(t[1], t[5], t[2])))
	c.things = keep
	for k: int in sets:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = shapes[k][0]
		mm.instance_count = sets[k].size()
		for i in sets[k].size(): mm.set_instance_transform(i, sets[k][i])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		c.node.add_child(mi)
		var leaves: Array = shapes[k][4]
		if leaves.is_empty(): continue
		var lm := MultiMesh.new()
		lm.transform_format = MultiMesh.TRANSFORM_3D
		lm.use_custom_data = true
		lm.mesh = _card
		lm.instance_count = leaves.size() * sets[k].size()
		var n := 0
		var box := AABB()
		for t: Transform3D in sets[k]:
			for l: Array in leaves:
				var y: Vector3 = l[1]
				var x := y.cross(Vector3(0.36, 0.48, 0.8)).normalized()
				var at := Transform3D(Basis(x, y, x.cross(y)).scaled(Vector3.ONE * float(l[2])), l[0] - y * float(l[2]) * 0.35)
				lm.set_instance_transform(n, t * at)
				lm.set_instance_custom_data(n, Color([10.0, 11.0, 5.0, 11.0][n % 4], 0, 0.5, l[3]))
				box = AABB((t * at).origin, Vector3.ZERO) if n == 0 else box.expand((t * at).origin)
				n += 1
		var li := MultiMeshInstance3D.new()
		li.multimesh = lm
		li.material_override = _crown_mat
		li.custom_aabb = box.grow(60.0)
		li.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		c.node.add_child(li)


## The nearest place where this kind grows, for pictures and tests.
func nearest(kind: String) -> Cluster:
	_look_round()
	var best: Cluster = null
	var far := 1e9
	for key: Vector3i in _cells:
		var c: Cluster = _cells[key]
		if c == null or shapes[c.things[0][0]][2] != kind: continue
		var d := frame.to_world(c.at[0], c.at[1], c.at[2]).length()
		if d < far:
			far = d
			best = c
	return best


func update(player: Player) -> void:
	if Engine.get_process_frames() % 12 == 0: _look_round()
	var night := clampf(0.5 - player.sun_height * 5.0, 0.0, 1.0)
	for s: Array in shapes: s[3].set_shader_parameter(&"night", night)
	var b := frame.basis()
	var me := Vector3(0, player.flight.altitude, 0)
	for key: Vector3i in _cells:
		var c: Cluster = _cells[key]
		if c == null or c.node == null: continue
		var p := frame.to_world(c.at[0], c.at[1], c.at[2])
		c.node.transform = Transform3D(b * c.axes, p)
		if (p - me).length() < 2200.0 and player.flight.mode != Flight.Mode.WRECKED and player.rewinding <= 0.0: _touch(c, player, me)


## Is the ship inside one of them?
func _touch(c: Cluster, player: Player, me: Vector3) -> void:
	var l := c.node.basis.transposed() * (me - c.node.position)
	for t: Array in c.things:
		var o := l - Vector3(t[1], t[5], t[2])
		var size: float = t[3]
		if o.length() > 175.0 * size: continue
		var q := Basis(Vector3.UP, t[4]).transposed() * o / size
		for part: Array in shapes[t[0]][1]:
			if inside(part, q, 1.8 / size):
				player.flight.wreck({"arch": "Hit an arch", "canopy": "Hit a giant tree", "spire": "Hit a spire", "ribs": "Hit old bones", "crystal": "Hit a crystal"}[shapes[t[0]][2]])
				return


## Is a point inside one swept part, or closer to it than `near_by`?
static func inside(part: Array, q: Vector3, near_by: float) -> bool:
	var path: Array = part[0]
	var radii: Array = part[1]
	# a treetop is far wider than it is thick: only its real thickness counts, so you can fly under it
	var disc: bool = float(radii.max()) > (path[0] as Vector3).distance_to(path[-1])
	for i in path.size() - 1:
		var a: Vector3 = path[i]
		var way: Vector3 = path[i + 1] - a
		var k := (q - a).dot(way) / maxf(way.length_squared(), 1e-4)
		if disc and (k < 0.0 and -k * way.length() > near_by or k > 1.0 and (k - 1.0) * way.length() > near_by): continue
		k = clampf(k, 0.0, 1.0)
		var off := q - (a + way * k)
		if disc: off -= way * (off.dot(way) / maxf(way.length_squared(), 1e-4))
		if off.length() < lerpf(radii[i], radii[i + 1], k) * 0.95 + near_by: return true
	return false
