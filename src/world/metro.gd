class_name Metro
extends Node3D
## A world that is one city, all the way round: towers on every block, parks and bays between them, and flying cars.
## The streets are drawn on the six sides of a cube blown up to a ball. Everything here is in planet space, in metres.

const STAR := 7
const N := 36 # blocks along each side
const CUT := 9 # blocks along each piece that is hidden behind the horizon
const HIGH := 12.0 # the streets, above the sea there is not
const FACES := [[Vector3.RIGHT, Vector3.UP, Vector3.BACK], [Vector3.LEFT, Vector3.UP, Vector3.FORWARD], [Vector3.UP, Vector3.BACK, Vector3.RIGHT], [Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT], [Vector3.BACK, Vector3.UP, Vector3.LEFT], [Vector3.FORWARD, Vector3.UP, Vector3.RIGHT]] # out, u, v

var c: Campaign
var town := Campaign.Site.new() # all the buildings, the way towns keep them
var r := 3000.0
var lots := PackedInt32Array() # which building stands on each block, or -1
var parks := 0
var bays := 0
var _pieces: Array = [] # [node, direction]
var _cars: ShaderMaterial
var _street: ShaderMaterial
var _water: ShaderMaterial
var _noise := FastNoiseLite.new()
var _fleet: MultiMesh
var _paths: Array = [] # of each flying car: [its side of the cube, Color(line, height, start, speed)]
var _lines := {} # which of them use a street: Vector2i(side, line) -> [numbers]
var _lost := {}


static func dir(f: int, u: float, v: float) -> Vector3: # u, v in blocks
	var x: Array = FACES[f]
	return ((x[0] as Vector3) + (x[1] as Vector3) * tan((u / N - 0.5) * PI * 0.5) + (x[2] as Vector3) * tan((v / N - 0.5) * PI * 0.5)).normalized()


## Side and place in blocks: (side, u, v).
static func where(d: Vector3) -> Vector3:
	var best := 0
	for f in 6: if d.dot(FACES[f][0]) > d.dot(FACES[best][0]): best = f
	var x: Array = FACES[best]
	var k := d.dot(x[0])
	return Vector3(best, (atan(d.dot(x[1]) / k) / (PI * 0.5) + 0.5) * N, (atan(d.dot(x[2]) / k) / (PI * 0.5) + 0.5) * N)


static func lot(d: Vector3) -> int:
	var q := where(d)
	return (int(q.x) * N + clampi(int(q.y), 0, N - 1)) * N + clampi(int(q.z), 0, N - 1)


## keep: places where nothing is built: [direction, metres].
func fill(c_: Campaign, keep: Array) -> void:
	c = c_
	r = c.frame.radius + HIGH
	town.kind = "metro"
	town.title = Galaxy.now().title
	town.pad = 1e9
	town.node = self
	_noise.seed = c.world_seed
	_noise.frequency = 1.0
	_noise.fractal_octaves = 2
	if c.downtown == null: c.downtown = City.new(c.builder, c.world_seed, 1e9)
	var kits: Array = c.downtown.kits
	var rng := RandomNumberGenerator.new()
	rng.seed = c.world_seed + 77
	_street = c.downtown.street.duplicate()
	_street.set_shader_parameter(&"globe", 1.0)
	_water = ShaderMaterial.new()
	_water.shader = load("res://src/world/bay.gdshader")
	var tree := PlanetTerrain.plant_material("#define CROWN\n#define TOWN", 1, Vector3(0.9, 1.0, 0.8))
	var card := PlanetTerrain._make_cards(1)
	var places := [] # the districts: [direction, along the runway, across it, half its length]
	for s in c.sites:
		if s.kind != "base": continue
		var ax := c._axes(s)
		places.append([ax.y, ax.z, ax.x, s.run * 0.5, s.capital])
	lots.resize(6 * N * N)
	lots.fill(-1)
	var needles := 0
	var hall := false
	for f in 6:
		for cu in range(0, N, CUT):
			for cv in range(0, N, CUT):
				var piece := Node3D.new()
				add_child(piece)
				_pieces.append([piece, dir(f, cu + CUT * 0.5, cv + CUT * 0.5)])
				var sets := {}
				var trees := []
				var ground := SurfaceTool.new()
				var wet := SurfaceTool.new()
				ground.begin(Mesh.PRIMITIVE_TRIANGLES)
				wet.begin(Mesh.PRIMITIVE_TRIANGLES)
				var any := false
				for u in range(cu, cu + CUT):
					for v in range(cv, cv + CUT):
						var d := dir(f, u + 0.5, v + 0.5)
						var bay := _bay(d, places)
						var most := 900.0 # how high it may be here
						var near := 0.0
						for x: Array in places:
							var o := (d - (x[0] as Vector3)) * r
							if d.dot(x[0]) < 0.5: continue
							var z := absf(o.dot(x[1]))
							var w := absf(o.dot(x[2]))
							if z < float(x[3]) + 210.0 and w < 165.0: most = 0.0
							elif w < 150.0 + z * 0.10 and z < 1700.0: most = minf(most, 8.0 + (z - float(x[3]) - 150.0) * 0.15)
							near = maxf(near, exp(-pow(o.length() / (620.0 if x[4] else 430.0), 2.0)) * (1.0 if x[4] else 0.62))
						for x: Array in keep: if d.distance_to(x[0]) * r < float(x[1]) + 75.0: most = 0.0
						var park := not bay and (most < 24.0 or _noise.get_noise_3dv(d * 5.0 + Vector3(30, 0, 0)) > 0.20 or rng.randf() < 0.05)
						_block(ground, f, u, v, park)
						if bay:
							bays += 1
							any = true
							_quads(wet, f, u, v, 2, 0.9, Color.WHITE)
							_quay(ground, f, u, v, places)
							continue
						var a := (dir(f, u + 1, v + 0.5) - dir(f, u, v + 0.5)) * r
						var b := (dir(f, u + 0.5, v + 1) - dir(f, u + 0.5, v)) * r
						var half := 0.5 * minf(a.length(), b.length()) * a.normalized().cross(b.normalized()).length() - 15.0
						var turn := Basis(a.normalized(), d, a.normalized().cross(d)).orthonormalized()
						if park:
							parks += 1
							if most > 0.0: for k in 11: trees.append(Transform3D(turn.scaled_local(Vector3.ONE * rng.randf_range(7.0, 17.0)), d * (r + 0.1) + a * rng.randf_range(-0.36, 0.36) + b * rng.randf_range(-0.36, 0.36)))
							continue
						var want := minf(lerpf(40.0, 620.0, near) * rng.randf_range(0.5, 1.1) + maxf(_noise.get_noise_3dv(d * 3.0), 0.0) * 260.0, most)
						var k := kits.size() - 1
						for q in kits.size(): if absf(kits[q][2] - want) < absf(kits[k][2] - want): k = q
						while k < kits.size() - 1 and float(kits[k][2]) > most: k += 1
						if k == 0 and needles > 0: k = 1 + rng.randi() % 3
						if k == 0: needles += 1
						var made: Array = kits[k]
						if not hall and near > 0.6 and most > 200.0: # the seat of its government
							hall = true
							k = -1
							made = c.downtown._palace()
						var size := minf(rng.randf_range(0.9, 1.05), half / float(made[1]))
						if k >= 0: turn = turn * Basis(Vector3.UP, PI * 0.25 + PI * 0.5 * (rng.randi() % 4))
						var stand := Transform3D(turn.scaled_local(Vector3.ONE * size), d * r)
						var o := [0.0, 0.0, float(made[1]) * size, float(made[2]) * size, 0.0, -1.0, null, 0, stand, made[3]]
						o[4] = Campaign.tough(o)
						town.solids.append(o)
						lots[(f * N + u) * N + v] = town.solids.size() - 1
						sets.get_or_add(k, []).append(o)
				for k: int in sets:
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.mesh = kits[k][0] if k >= 0 else c.downtown._palace()[0]
					mm.instance_count = sets[k].size()
					for i in sets[k].size():
						mm.set_instance_transform(i, sets[k][i][8])
						sets[k][i][6] = mm
						sets[k][i][7] = i
					var mi := MultiMeshInstance3D.new()
					mi.multimesh = mm
					piece.add_child(mi)
				var g := MeshInstance3D.new()
				g.mesh = ground.commit()
				g.material_override = _street
				g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				piece.add_child(g)
				if any:
					var w := MeshInstance3D.new()
					w.mesh = wet.commit()
					w.material_override = _water
					w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					piece.add_child(w)
				if not trees.is_empty():
					var tm := MultiMesh.new()
					tm.transform_format = MultiMesh.TRANSFORM_3D
					tm.use_custom_data = true
					tm.mesh = card
					tm.instance_count = trees.size()
					for i in trees.size():
						tm.set_instance_transform(i, trees[i])
						tm.set_instance_custom_data(i, Color([5.0, 6.0, 7.0, 8.0][rng.randi() % 4], 0, 0.5, rng.randf()))
					var ti := MultiMeshInstance3D.new()
					ti.multimesh = tm
					ti.material_override = tree
					ti.extra_cull_margin = 30.0
					piece.add_child(ti)
	_traffic(rng)


func _bay(d: Vector3, places: Array) -> bool:
	for x: Array in places: if d.distance_to(x[0]) * r < float(x[3]) + 420.0: return false
	return _noise.get_noise_3dv(d * 1.7 + Vector3(0, 50, 0)) > 0.24


## The street and what lies between, in planet space. Red marks a park.
func _block(st: SurfaceTool, f: int, u: int, v: int, park: bool) -> void:
	_quads(st, f, u, v, 5, 0.18, Color(1.0 if park else 0.0, 0, 0))


func _quads(st: SurfaceTool, f: int, u: int, v: int, n: int, up: float, col: Color) -> void:
	st.set_color(col)
	for i in n:
		for j in n:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
				var a := u + (i + q.x) / float(n)
				var b := v + (j + q.y) / float(n)
				var d := dir(f, a, b)
				st.set_normal(d)
				st.set_uv(Vector2(a, b) * City.LOT)
				st.add_vertex(d * (r + up))


## A stone edge wherever the water meets the town.
func _quay(st: SurfaceTool, f: int, u: int, v: int, places: Array) -> void:
	for e: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		if _bay(dir(f, u + 0.5 + e.x, v + 0.5 + e.y), places): continue
		var a := Vector2(u + 0.5 + e.x * 0.5 - absf(e.y) * 0.5, v + 0.5 + e.y * 0.5 - absf(e.x) * 0.5)
		var b := a + Vector2(absf(e.y), absf(e.x))
		var p := dir(f, a.x, a.y)
		var q := dir(f, b.x, b.y)
		var out := (dir(f, u + 0.5 + e.x, v + 0.5 + e.y) - dir(f, u + 0.5, v + 0.5)).normalized() * 6.0
		var c0 := [p * (r + 0.2) - out, q * (r + 0.2) - out, q * (r + 2.0) - out, p * (r + 2.0) - out, q * (r + 2.0) + out * 0.2, p * (r + 2.0) + out * 0.2]
		for face: Array in [[0, 1, 2, 3, -out.normalized()], [3, 2, 4, 5, p]]:
			var nm: Vector3 = face[4]
			var ok: bool = ((c0[face[1]] as Vector3) - (c0[face[0]] as Vector3)).cross((c0[face[2]] as Vector3) - (c0[face[0]] as Vector3)).dot(nm) < 0.0
			for k: int in ([0, 1, 2, 0, 2, 3] if ok else [0, 2, 1, 0, 3, 2]):
				st.set_normal(nm)
				st.set_color(Color(0, 0, 0))
				st.set_uv(Vector2(48.0 + (k % 2) * 3.0, 48.0))
				st.add_vertex(c0[face[k]])


func _traffic(rng: RandomNumberGenerator) -> void:
	_cars = ShaderMaterial.new()
	var sh := Shader.new()
	var code: String = (load("res://src/world/traffic.gdshader") as Shader).code
	# the same cars, along the streets of a ball: each keeps to one line across one side of the cube
	var from := code.find("	float reach =")
	var to := code.find("	VERTEX = v;")
	sh.code = code.substr(0, from) + """	float s = fract(INSTANCE_CUSTOM.z + clock * INSTANCE_CUSTOM.w / (1.5708 * bend)) * 2.0 - 1.0;
	float small = smoothstep(1.0, 0.97, abs(s));
	vec3 v = VERTEX * small, n = NORMAL;
	if (way < 0.0) { v.xz = -v.xz; n.xz = -n.xz; }
	float ta = tan(INSTANCE_CUSTOM.x), tb = tan(s * 0.7854);
	vec3 up = normalize(vec3(ta, 1.0, tb));
	vec3 ahead = normalize(vec3(0.0, 0.0, 1.0) - up * up.z);
	vec3 side = cross(up, ahead);
	v = up * (bend + INSTANCE_CUSTOM.y) + side * (v.x + way * 6.0) + up * v.y + ahead * v.z;
	n = side * n.x + up * n.y + ahead * n.z;
""" + code.substr(to)
	_cars.shader = sh
	_cars.set_shader_parameter(&"bend", r)
	_cars.set_shader_parameter(&"trim", c.builder.trim)
	var body := City._car()
	body.surface_set_material(0, _cars)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = body
	mm.instance_count = 1500
	for i in mm.instance_count:
		var side := rng.randi() % 6
		var x: Array = FACES[side]
		var flip := rng.randf() < 0.5
		var a: Vector3 = x[2] if flip else x[1]
		var b := a.cross(x[0]) # right-handed, or the cars would be inside out
		mm.set_instance_transform(i, Transform3D(Basis(a, x[0], b), Vector3.ZERO))
		mm.set_instance_color(i, Color(0, 0, 0))
		var line := rng.randi_range(1, N - 1)
		_paths.append([Basis(a, x[0], b), Color((line / float(N) - 0.5) * PI * 0.5, 26.0 + 34.0 * (rng.randi() % 7), rng.randf(), (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(32.0, 58.0))])
		mm.set_instance_custom_data(i, _paths[i][1])
		_lines.get_or_add(Vector2i(side * 2 + int(flip), line), []).append(i)
	_fleet = mm
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3.ONE * -(r + 400.0), Vector3.ONE * (r + 400.0) * 2.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ------------------------------------------------------------------ what stands where. All places in the world.

func _local(p: Vector3) -> Vector3:
	return transform.affine_inverse() * p


## The building at a place, or -1.
func at(p: Vector3, room: float) -> int:
	var high := p.length() - r
	if high > 760.0 or high < -20.0: return -1
	var i := lots[lot(p)]
	if i < 0: return -1
	var o: Array = town.solids[i]
	if o[5] >= 0.0 or high > float(o[3]) + room: return -1
	var stand: Transform3D = o[8]
	var up := stand.basis.y.normalized()
	var q := p - stand.origin
	var y := q.dot(up)
	return i if (q - up * y).length() < float(o[2]) * (1.0 - float(o[9]) * clampf(y / float(o[3]), 0.0, 1.0)) + room else -1


func roof(p: Vector3) -> float:
	var q := _local(p)
	if q.length() - r > 1200.0: return 0.0
	var w := where(q.normalized())
	var most := 0.0
	for a: float in [-1.0, 0.0, 1.0]:
		for b: float in [-1.0, 0.0, 1.0]:
			var i := lots[lot(dir(int(w.x), w.y + a, w.z + b))]
			if i >= 0 and town.solids[i][5] < 0.0: most = maxf(most, town.solids[i][3])
	return most


func hides(a: Vector3, b: Vector3) -> bool:
	var p := _local(a)
	var q := _local(b)
	var n := mini(int(p.distance_to(q) / 38.0) + 1, 110)
	for i in range(1, n):
		var x := p.lerp(q, i / float(n))
		if x.length() < r - 6.0 or at(x, -3.0) >= 0: return true # the ball itself hides things too
	return false


## Where a flying car is now. The same sum as in the shader above.
func flyer(i: int) -> Vector3:
	var d: Color = _paths[i][1]
	var s := fposmod(d.b + c.downtown.clock * d.a / (1.5708 * r), 1.0) * 2.0 - 1.0
	var up := Vector3(tan(d.r), 1.0, tan(s * 0.7854)).normalized()
	var ahead := (Vector3.BACK - up * up.z).normalized()
	return (_paths[i][0] as Basis) * (up * (r + d.g) + up.cross(ahead) * signf(d.a) * 6.0)


## The flying car within reach of the line from a to b, or -1.
func flyer_hit(a: Vector3, b: Vector3, room: float) -> int:
	var mid := (a + b) * 0.5
	if mid.length() - r > 300.0: return -1
	for side in 12:
		var x: Array = FACES[side / 2]
		var u: Vector3 = x[2] if side % 2 else x[1]
		var k := mid.dot(x[0])
		if k < 0.4 * mid.length() or absf(mid.dot(u)) > k * 1.05: continue
		for i: int in _lines.get(Vector2i(side, roundi((atan(mid.dot(u) / k) / (PI * 0.5) + 0.5) * N)), []):
			if _lost.has(i): continue
			var at_ := flyer(i)
			if Geometry3D.get_closest_point_to_segment(at_, a, b).distance_to(at_) < room: return i
	return -1


func _lose_flyer(i: int) -> void:
	var at_ := transform * flyer(i)
	_lost[i] = true
	_fleet.set_instance_transform(i, Folk.NOWHERE)
	c.war.fx.boom("air", at_, 0.7)
	c.war.fx.rubble(at_, 0.6)
	c.player.law.did(c.player, "flyer", func() -> void:
		_lost.erase(i)
		_fleet.set_instance_transform(i, Transform3D(_paths[i][0], Vector3.ZERO)))


func struck(a: Vector3, b: Vector3, much: float, team: int) -> bool:
	var p := _local(a)
	var q := _local(b)
	if minf(p.length(), q.length()) - r > 760.0: return false
	if team == Unit.Team.YOU and much > 0.0:
		var car := flyer_hit(p, q, 6.5)
		if car >= 0:
			_lose_flyer(car)
			return true
	var n := mini(int(p.distance_to(q) / 14.0) + 1, 60)
	for i in n + 1:
		var k := at(p.lerp(q, i / float(n)), 0.0)
		if k < 0: continue
		town.solids[k][4] -= much
		if town.solids[k][4] <= 0.0: c.fell(town, k, team)
		return true
	return false


func bump(f: Flight, me: Vector3) -> void:
	var car := flyer_hit(_local(me), _local(me) + Vector3(0, 0.01, 0), 6.0)
	if car >= 0:
		_lose_flyer(car)
		c.player.hurt(18.0, me + f.vel.normalized() * 5.0)
	if at(_local(me), 2.5) < 0: return
	if f.mode == Flight.Mode.LANDED and f.vel.length() < 12.0: f.vel = Vector3.ZERO
	else: f.wreck("Hit a building")


## Buildings close to a place in planet space: [gap, number].
func around(p: Vector3, wide: float) -> Array:
	var w := where(p.normalized())
	var out := []
	for a in range(-2, 3):
		for b in range(-2, 3):
			var i := lots[lot(dir(int(w.x), w.y + a, w.z + b))]
			if i < 0 or town.solids[i][5] >= 0.0: continue
			var gap := ((town.solids[i][8] as Transform3D).origin - p.normalized() * r).length() - float(town.solids[i][2])
			if gap < wide and not out.any(func(x: Array) -> bool: return x[1] == i): out.append([gap, i])
	return out


func step(night: float) -> void:
	transform = Transform3D(c.frame.basis(), c.frame.to_world(0.0, 0.0, 0.0))
	var here := _local(c.war.me())
	var high := maxf(here.length() - r, 5.0)
	var sees := acos(r / (r + high)) + acos(r / (r + 420.0)) + 0.32
	for x: Array in _pieces: (x[0] as Node3D).visible = here.normalized().angle_to(x[1]) < sees
	_street.set_shader_parameter(&"night", night)
	_cars.set_shader_parameter(&"night", night)
	_cars.set_shader_parameter(&"clock", c.downtown.clock)
