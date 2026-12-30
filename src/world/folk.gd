class_name Folk
extends Node3D
## Ordinary life: cars and trucks in the towns and on the skyways, balloons, cargo airships, and now and then a stolen car.
## None of them fight. What it means to hit one is up to the law (law.gd).

class Car:
	var slot := 0 # its place in the MultiMesh, which also picks its paint
	var truck := false
	var foot := false # a person walking
	var speed := 25.0
	var now := 25.0
	var way := 1.0 # along the road or against it
	var lane := 1.9
	var u := 0.0 # metres along
	var from := Vector2i.ZERO # in a town: from one corner to the next
	var to := Vector2i.ZERO
	var dead := -1.0 # when it was hit
	var pos := Vector3.ZERO # world
	var rot := Basis.IDENTITY
	var spin := Vector3.ZERO
	var stolen := false

class Balloon:
	var home: Array
	var node: MeshInstance3D
	var r := 200.0
	var phase := 0.0
	var pace := 0.01
	var dead := -1.0
	var high := 200.0 # above the town: how far it can fall
	var puff := 0.0
	var landed := false
	var pos := Vector3.ZERO
	var site: Campaign.Site

class Airship:
	var link: Skyway.Link
	var u := 0.0
	var way := 1.0
	var node: MeshInstance3D
	var hp := SHIP_HP
	var dead := -1.0
	var pos := Vector3.ZERO
	var rot := Basis.IDENTITY
	var puff := 0.0
	var over := 330.0 # above the road, more where that goes through a mountain

const ROAD := 64 # cars on the skyway near you
const TOWN := 40
const TRUCKS := 22
const WALKERS := 110
const FAR := 2300.0
const GONE := 26.0 # seconds until a wrecked car is replaced
const SHIP_HP := 90.0 # a good burst; everything smaller goes up at the first hit
const SHIP_LONG := 74.0
const SHIP_WIDE := 17.0

var player: Player
var cars: Array[Car] = []
var town_cars: Array[Car] = []
var balloons: Array[Balloon] = []
var ships: Array[Airship] = []
var stolen: Car # the one the police are after
var _stolen_in := 120.0
var _stolen_for := 0.0
var _mm := MultiMesh.new()
var _tm := MultiMesh.new()
var _pm := MultiMesh.new()
var _town: Campaign.Site
var _grid := {} # corner -> corners next to it
var _cells := {} # where everything is, for shots
var _cells_at := -1
var _road: Skyway.Link
var _honk := 0.0
var _red: MeshInstance3D
var _rng := RandomNumberGenerator.new()
var _balloon_mat := ShaderMaterial.new()
var _ship_mat := ShaderMaterial.new()
var _loud := 0 # cars that blew up in this very moment
var _loud_at := -1.0


func setup(p: Player) -> void:
	player = p
	_rng.seed = p.campaign.world_seed * 13 + 1
	_stolen_in = _rng.randf_range(80.0, 150.0)
	var b := p.campaign.builder
	var hover := p.campaign.culture.style in Culture.PODS
	for x: Array in [[_mm, p.campaign.culture.pod() if hover else b.car(true), ROAD + TOWN], [_tm, b.truck(), TRUCKS]]:
		var mm: MultiMesh = x[0]
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = x[1]
		mm.instance_count = x[2]
		for i in mm.instance_count: mm.set_instance_transform(i, NOWHERE)
		var n := MultiMeshInstance3D.new()
		n.multimesh = mm
		n.custom_aabb = AABB(Vector3(-4000, -2000, -4000), Vector3(8000, 4000, 8000))
		add_child(n)
	for i in ROAD + TOWN:
		var c := Car.new()
		c.slot = i
		c.speed = _rng.randf_range(24.0, 36.0) if i < ROAD else _rng.randf_range(9.0, 14.0)
		if i < ROAD: cars.append(c)
		else: town_cars.append(c)
	for i in TRUCKS:
		var c := Car.new()
		c.slot = i
		c.truck = true
		c.speed = _rng.randf_range(20.0, 25.0) if i < 16 else _rng.randf_range(8.0, 11.0)
		if i < 16: cars.append(c)
		else: town_cars.append(c)
	_pm.transform_format = MultiMesh.TRANSFORM_3D
	_pm.use_custom_data = true
	_pm.mesh = _person()
	_pm.instance_count = WALKERS
	var pn := MultiMeshInstance3D.new()
	pn.multimesh = _pm
	pn.custom_aabb = AABB(Vector3(-4000, -2000, -4000), Vector3(8000, 4000, 8000))
	add_child(pn)
	for i in WALKERS:
		var c := Car.new()
		c.slot = i
		c.foot = true
		c.speed = _rng.randf_range(1.1, 1.9)
		c.lane = 1.0 if i % 2 else -1.0
		_pm.set_instance_transform(i, NOWHERE)
		_pm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), c.speed))
		town_cars.append(c)
	_make_red(b)
	_make_balloons()
	_make_ships()


const NOWHERE := Transform3D(Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO), Vector3.ZERO)

func _make_red(b: Builder) -> void:
	_red = MeshInstance3D.new()
	_red.mesh = b.car(true)
	var hot := StandardMaterial3D.new()
	hot.albedo_color = Color(0.75, 0.01, 0.02)
	hot.metallic = 0.4
	hot.roughness = 0.2
	hot.emission_enabled = true
	hot.emission = Color(0.5, 0.0, 0.0)
	_red.material_override = hot
	_red.scale = Vector3(1.15, 0.85, 1.15)
	_red.visible = false
	var ball := SphereMesh.new()
	ball.radius = 0.5
	ball.height = 1.0
	add_child(_red)


## A walking figure, 1.78 m tall. COLOR: r = legs, g = skin, b = which side, a = 1, or 0.5 hair, 0 shoes. The shader swings the limbs.
func _person() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var part := func(at: Vector3, rows: Array, col: Color) -> void: # rows: [height, half width, half depth, further back]
		var n := 9
		var point := func(i: int, k: int) -> Array:
			var r: Array = rows[i]
			var a := TAU * k / n
			var up: Array = rows[mini(i + 1, rows.size() - 1)]
			var down: Array = rows[maxi(i - 1, 0)]
			var slope := (float(down[1]) - float(up[1])) / maxf(float(up[0]) - float(down[0]), 0.01)
			return [at + Vector3(cos(a) * float(r[1]), r[0], sin(a) * float(r[2]) + (float(r[3]) if r.size() > 3 else 0.0)), Vector3(cos(a) / maxf(float(r[1]), 0.01), slope / maxf(float(r[1]), 0.01), sin(a) / maxf(float(r[2]), 0.01)).normalized()]
		for i in rows.size() - 1:
			for k in n:
				for c: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
					var q: Array = point.call(i + c.x, (k + c.y) % n)
					st.set_color(col)
					st.set_normal(q[1])
					st.add_vertex(q[0])
	for x: float in [-1.0, 1.0]:
		var side := 0.5 + x * 0.5
		part.call(Vector3(x * 0.095, 0, 0), [[0.07, 0.045, 0.05], [0.28, 0.058, 0.066], [0.48, 0.056, 0.060], [0.70, 0.078, 0.085], [0.88, 0.092, 0.10]], Color(1, 0, side, 1))
		part.call(Vector3(x * 0.10, 0, -0.04), [[0.0, 0.042, 0.125], [0.05, 0.045, 0.12], [0.09, 0.038, 0.06, 0.04], [0.10, 0.0, 0.0, 0.04]], Color(1, 0, side, 0))
		part.call(Vector3(x * 0.235, 0, 0), [[0.82, 0.032, 0.034], [1.08, 0.041, 0.044], [1.32, 0.052, 0.058], [1.42, 0.035, 0.045], [1.44, 0.0, 0.0]], Color(0, 0, side, 1))
		part.call(Vector3(x * 0.235, 0, 0), [[0.71, 0.0, 0.0], [0.73, 0.026, 0.036], [0.82, 0.026, 0.030]], Color(0, 1, side, 1))
	part.call(Vector3.ZERO, [[0.80, 0.150, 0.105], [0.92, 0.158, 0.110], [1.04, 0.142, 0.100], [1.26, 0.190, 0.122], [1.38, 0.188, 0.105], [1.45, 0.085, 0.070], [1.47, 0.05, 0.05]], Color(0, 0, 0.5, 1))
	part.call(Vector3.ZERO, [[1.42, 0.050, 0.052], [1.53, 0.050, 0.056], [1.57, 0.066, 0.082], [1.66, 0.078, 0.096], [1.74, 0.068, 0.084], [1.77, 0.0, 0.0]], Color(0, 1, 0.5, 1))
	part.call(Vector3.ZERO, [[1.60, 0.070, 0.060, 0.048], [1.67, 0.086, 0.088, 0.022], [1.74, 0.080, 0.096, 0.008], [1.79, 0.045, 0.055, 0.008], [1.80, 0.0, 0.0]], Color(0, 0, 0.5, 0.5))
	var m := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/world/person.gdshader")
	mat.set_shader_parameter(&"accent", player.campaign.accent)
	m.surface_set_material(0, mat)
	return m


# ------------------------------------------------------------------ balloons and airships

func _make_balloons() -> void:
	_balloon_mat.shader = load("res://src/world/balloon.gdshader")
	var mesh := _balloon()
	for s in player.campaign.sites:
		if s.kind != "base" or s.form == "sunken": continue
		for i in _rng.randi_range(4, 6):
			var x := Balloon.new()
			var a := _rng.randf() * TAU
			var d := _rng.randf_range(520.0, 1500.0) + maxf(s.pad - 300.0, 0.0)
			if absf(sin(a)) > 0.86: a += 0.8 # not in the way of the runway
			x.high = _rng.randf_range(130.0, 430.0)
			x.home = Unit.spot(player.frame, s.dir, cos(a) * d, sin(a) * d, s.height + x.high)
			x.r = _rng.randf_range(60.0, 160.0)
			x.phase = _rng.randf() * TAU
			x.pace = _rng.randf_range(0.006, 0.014) * (1.0 if _rng.randf() < 0.5 else -1.0)
			x.site = s
			x.node = MeshInstance3D.new()
			x.node.mesh = mesh
			x.node.material_override = _balloon_mat
			x.node.visible = false
			var hue := _rng.randf()
			x.node.set_instance_shader_parameter(&"one", Color.from_hsv(hue, 0.78, 0.75))
			x.node.set_instance_shader_parameter(&"two", Color.from_hsv(fposmod(hue + _rng.randf_range(0.10, 0.5), 1.0), _rng.randf_range(0.1, 0.8), 0.85))
			x.node.set_instance_shader_parameter(&"kind", float(_rng.randi() % 4))
			x.node.set_instance_shader_parameter(&"own", _rng.randf())
			add_child(x.node)
			balloons.append(x)


## The envelope is 19 m tall. COLOR.r = 1 on the basket. UV = around 0..1 and up 0..1.
func _balloon() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var rows := 18
	var at := func(i: int, j: int) -> Array:
		var v := j / float(rows)
		var a := TAU * i / n
		var th := v * PI * 0.93 # from the crown down to the mouth
		var r := 8.6 * sin(th) * (1.0 if th < PI * 0.5 else pow(sin(th), 0.32)) if th < PI * 0.5 else 8.6 * lerpf(1.0, 0.17, pow((th - PI * 0.5) / (PI * 0.43), 1.55))
		var y := 9.4 + 7.2 * cos(th) if th < PI * 0.5 else 9.4 - 10.4 * (th - PI * 0.5) / (PI * 0.43)
		r *= 1.0 + 0.022 * absf(cos(a * 12.0)) # cloth bulges between the ropes
		return [Vector3(cos(a) * r, y, sin(a) * r), Vector2(i / float(n), 1.0 - v)]
	for j in rows:
		for i in n:
			var q := [at.call(i, j), at.call(i + 1, j), at.call(i + 1, j + 1), at.call(i, j + 1)]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(0, 0, 0))
				st.set_uv(q[k][1])
				var p: Vector3 = q[k][0]
				st.set_normal((p - Vector3(0, 9.4 if p.y > 9.4 else 13.0, 0)).normalized())
				st.add_vertex(p)
	var box := func(mid: Vector3, size: Vector3) -> void:
		for f: Array in [[Vector3.RIGHT, Vector3.UP], [Vector3.LEFT, Vector3.UP], [Vector3.BACK, Vector3.UP], [Vector3.FORWARD, Vector3.UP], [Vector3.UP, Vector3.BACK], [Vector3.DOWN, Vector3.BACK]]:
			var o: Vector3 = f[0]
			var u: Vector3 = f[1]
			var r := u.cross(o)
			var c := []
			for e: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]: c.append(mid + (o + r * e.x + u * e.y) * size * 0.5)
			for k: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(Color(1, 0, 0))
				st.set_uv(Vector2(c[k].x + c[k].z, c[k].y))
				st.set_normal(o)
				st.add_vertex(c[k])
	box.call(Vector3(0, -5.0, 0), Vector3(1.7, 1.2, 1.7))
	for x: float in [-0.8, 0.8]:
		for z: float in [-0.8, 0.8]: box.call(Vector3(x, -2.7, z), Vector3(0.07, 3.6, 0.07))
	return st.commit()


func _make_ships() -> void:
	_ship_mat.shader = load("res://src/world/airship.gdshader")
	_ship_mat.set_shader_parameter(&"trim", player.campaign.accent)
	if player.skyway == null: return
	var mesh := _airship()
	for l in player.skyway.links:
		for i in (2 if l.long > 9000.0 else 1):
			var x := Airship.new()
			x.link = l
			x.way = -1.0 if i else 1.0
			x.u = l.long * _rng.randf_range(0.15, 0.85)
			x.node = MeshInstance3D.new()
			x.node.mesh = mesh
			x.node.material_override = _ship_mat
			x.node.visible = false
			add_child(x.node)
			ships.append(x)


## 150 m long, nose toward -z. COLOR: r = lit banner, g = lamps, b = dark parts. UV = along and around, in metres.
func _airship() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 36
	var rows := 40
	var rad := func(t: float) -> float: return SHIP_WIDE * pow(maxf(sin(PI * pow(t, 0.78)), 0.0), 0.55)
	var add := func(p: Vector3, nm: Vector3, c: Color, uv: Vector2) -> void:
		st.set_color(c)
		st.set_uv(uv)
		st.set_normal(nm)
		st.add_vertex(p)
	for j in rows:
		for i in n:
			var c := []
			for q: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
				var t := q.y / float(rows)
				var a := TAU * q.x / n
				var r: float = rad.call(t)
				var slope: float = (rad.call(minf(t + 0.01, 1.0)) - rad.call(maxf(t - 0.01, 0.0))) / (0.02 * SHIP_LONG * 2.0)
				c.append([Vector3(cos(a) * r, sin(a) * r, lerpf(-SHIP_LONG, SHIP_LONG, t)), Vector3(cos(a), sin(a), -slope).normalized(), Vector2(lerpf(-SHIP_LONG, SHIP_LONG, t), a)])
			for k: int in [0, 1, 2, 0, 2, 3]: add.call(c[k][0], c[k][1], Color(0, 0, 0), c[k][2])
	var quad := func(a: Vector3, b: Vector3, d: Vector3, e: Vector3, c: Color, w: float, h: float) -> void: # both sides
		var nm := (b - a).cross(e - a).normalized()
		var pts := [a, b, d, e]
		var uv := [Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]
		for k: int in [0, 2, 1, 0, 3, 2]: add.call(pts[k], nm, c, uv[k])
		for k: int in [0, 1, 2, 0, 2, 3]: add.call(pts[k], -nm, c, Vector2(w - uv[k].x, uv[k].y))
	for i in 4: # fins
		var o := Vector3(cos(PI * 0.25 + i * PI * 0.5), sin(PI * 0.25 + i * PI * 0.5), 0)
		quad.call(o * 10.0 + Vector3(0, 0, 45), o * 20.5 + Vector3(0, 0, 60), o * 20.5 + Vector3(0, 0, 73), o * 4.0 + Vector3(0, 0, 71), Color(0, 0, 0.5), 20.0, 20.0)
	for s: float in [-1.0, 1.0]: # the lit banners, just off the skin
		var x := s * (SHIP_WIDE + 0.25)
		quad.call(Vector3(x, -4.5, -14.0 + 19.0 * s), Vector3(x, -4.5, -14.0 - 19.0 * s), Vector3(x, 4.5, -14.0 - 19.0 * s), Vector3(x, 4.5, -14.0 + 19.0 * s), Color(1, 0, 0), 38.0, 11.0)
		for z: float in [-18.0, 14.0]: # engines
			for k in 4:
				var a := k * PI * 0.5 + PI * 0.25
				var a2 := a + PI * 0.5
				var m := Vector3(s * 13.5, -15.0, z)
				quad.call(m + Vector3(cos(a), sin(a), -2.2) * 2.0, m + Vector3(cos(a2), sin(a2), -2.2) * 2.0, m + Vector3(cos(a2), sin(a2), 2.2) * 2.0, m + Vector3(cos(a), sin(a), 2.2) * 2.0, Color(0, 0, 1), 3.0, 8.0)
	for x: Array in [[Vector3(0, -19.6, -22), Vector3(7, 5, 26), 0.0], [Vector3(0, -18.5, 12), Vector3(5, 3.6, 30), 0.0], [Vector3(0, -22.3, -22), Vector3(1.4, 0.5, 20), 1.0], [Vector3(0, 0, -SHIP_LONG), Vector3(1.4, 1.4, 1.4), 1.0], [Vector3(0, 25, 66), Vector3(1.2, 1.2, 1.2), 1.0]]: # cabin, hold, lamps
		var m: Vector3 = x[0]
		var h: Vector3 = x[1] * 0.5
		for s: float in [-1.0, 1.0]:
			var c := Color(0, x[2], 1)
			quad.call(m + Vector3(s * h.x, -h.y, -h.z), m + Vector3(s * h.x, -h.y, h.z), m + Vector3(s * h.x, h.y, h.z), m + Vector3(s * h.x, h.y, -h.z), c, h.z * 2.0, h.y * 2.0)
			quad.call(m + Vector3(-h.x, -h.y, s * h.z), m + Vector3(h.x, -h.y, s * h.z), m + Vector3(h.x, h.y, s * h.z), m + Vector3(-h.x, h.y, s * h.z), c, h.x * 2.0, h.y * 2.0)
			quad.call(m + Vector3(-h.x, s * h.y, -h.z), m + Vector3(h.x, s * h.y, -h.z), m + Vector3(h.x, s * h.y, h.z), m + Vector3(-h.x, s * h.y, h.z), c, h.x * 2.0, h.z * 2.0)
	return st.commit()


func _step_air(dt: float) -> void:
	var f := player.frame
	var fl := player.flight
	var night := smoothstep(0.12, -0.05, player.sun_height)
	_balloon_mat.set_shader_parameter(&"night", night)
	_ship_mat.set_shader_parameter(&"night", night)
	var me := player.war.me()
	for x in balloons:
		if x.dead > player.war.clock: _back(x)
		x.phase += x.pace * dt
		var w := f.to_world(x.home[0], x.home[1], x.home[2])
		var war_ := player.war.locals_hostile and not x.site.state in ["won", "friend"]
		if w.length() > 11000.0 or war_ and x.dead < 0.0:
			x.node.visible = false
			x.pos = Vector3(0, -1e6, 0)
			continue
		x.pos = w + Vector3(cos(x.phase) * x.r, sin(x.phase * 5.0) * 12.0, sin(x.phase) * x.r)
		var gone := player.war.clock - x.dead if x.dead >= 0.0 else 0.0
		x.node.visible = gone < 14.0 and not x.landed
		var limp := smoothstep(0.0, 0.7, gone) # the blast leaves a burning rag and the basket
		var fell := minf(4.0 * gone * gone, 34.0 * gone)
		x.pos.y -= fell
		if x.dead >= 0.0 and x.node.visible and dt > 0.0:
			x.puff -= dt
			if x.puff <= 0.0:
				x.puff = 0.16
				player.war.fx.fireball(x.pos + Vector3(0, 6, 0), _rng.randf_range(3.5, 6.0), 1, 1.0, 1.4, 6.0)
			if fell > x.high - 4.0: # and that comes down too
				x.landed = true
				player.war.fx.boom("ground", x.pos, 0.6)
		x.node.position = x.pos
		x.node.basis = Basis(Vector3(sin(gone * 5.0) * 0.5, 1, cos(gone * 4.0) * 0.4).normalized() if gone > 0.0 else Vector3.UP, x.phase * 3.0 + gone * 2.0) * Basis.from_scale(Vector3(1.0 - limp * 0.72, 1.0 + limp * 0.12, 1.0 - limp * 0.55))
		if x.dead < 0.0 and fl.mode == Flight.Mode.FLY and me.distance_to(x.pos + Vector3(0, 9, 0)) < 12.0:
			_pop(x, true)
			player.hurt(12.0, x.pos)
	for x in ships:
		if x.dead > player.war.clock:
			x.dead = -1.0
			x.hp = SHIP_HP
		if x.dead >= 0.0 and player.war.clock - x.dead > 240.0: # another one sets out
			x.dead = -1.0
			x.hp = SHIP_HP
			x.u = 0.0
			x.way = 1.0
		if x.dead < 0.0: x.u += x.way * 24.0 * dt
		if x.u > x.link.long or x.u < 0.0:
			x.way = -x.way
			x.u = clampf(x.u, 0.0, x.link.long)
		if absf(x.u - x.link.cursor * x.link.step) > 13000.0:
			x.node.visible = false
			x.pos = Vector3(0, -1e6, 0)
			continue
		var a := player.skyway.along(x.link, x.u)
		var fwd: Vector3 = a[1] * x.way
		var gone := maxf(player.war.clock - x.dead, 0.0) if x.dead >= 0.0 else 0.0
		var want := 330.0
		var n0 := int(x.u / x.link.step)
		for i in range(maxi(n0 - 8, 0), mini(n0 + 9, x.link.land.size())): want = maxf(want, x.link.land[i] - x.link.high[clampi(n0, 0, x.link.high.size() - 1)] + 220.0)
		x.over = want if dt == 0.0 or not x.node.visible else move_toward(x.over, want, 22.0 * dt)
		x.pos = a[0] + a[2] * (x.over + 60.0 * sin(x.u * 0.0007) - gone * gone * 1.7) + a[3] * x.way * 90.0
		x.rot = Basis.looking_at(fwd.rotated(a[3], -minf(gone * 0.05, 0.6) * x.way), a[2])
		x.node.transform = Transform3D(x.rot, x.pos)
		var floor_ := maxf(fl.ground, 0.0) - 60.0
		x.node.visible = x.pos.y > floor_ and gone < 40.0
		if x.dead >= 0.0 and x.node.visible and dt > 0.0:
			x.puff -= dt
			if x.puff <= 0.0:
				x.puff = 0.28
				player.war.fx.fireball(x.pos + x.rot * Vector3(0, _rng.randf_range(-8, 14), _rng.randf_range(-60, 60)), _rng.randf_range(14.0, 26.0), 2, 1.2, 3.0, 12.0)
				if _rng.randf() < 0.25: player.war.fx.boom("air", x.pos + x.rot * Vector3(0, 0, _rng.randf_range(-50, 50)), 1.6)
		elif x.dead < 0.0 and fl.mode == Flight.Mode.FLY:
			var l := x.rot.transposed() * (me - x.pos)
			if absf(l.z) < SHIP_LONG and Vector2(l.x, l.y).length() < SHIP_WIDE * sqrt(maxf(1.0 - pow(l.z / SHIP_LONG, 2.0), 0.0)) + 2.0: fl.wreck("Hit an airship")


func _back(x: Balloon) -> void:
	x.dead = -1.0
	x.landed = false


func _pop(x: Balloon, yours := true) -> void:
	x.dead = player.war.clock
	x.landed = false
	x.puff = 0.0
	var at := x.pos + Vector3(0, 7, 0)
	player.war.fx.boom("air", at, 1.25)
	player.war.fx.fireball(at, 11.0, 3, 1.4, 1.8, 10.0)
	player.war.fx.heard.append(["burst", x.pos, 1.6])
	if yours: player.law.did(player, "balloon", _back.bind(x), x.site)


func _down(x: Airship) -> void:
	x.dead = player.war.clock
	x.puff = 0.0
	player.war.fx.boom("huge", x.pos, 0.55)
	player.law.did(player, "airship", func() -> void:
		x.dead = -1.0
		x.hp = SHIP_HP)


# ------------------------------------------------------------------ cars

func _step_road(dt: float) -> void:
	var sky := player.skyway
	var l: Skyway.Link = null
	if sky:
		for x in sky.links: if x.near < 5200.0 and (l == null or x.near < l.near): l = x
	if l != _road:
		_road = l
		stolen = null
		_red.visible = false
		for c in cars:
			_hide(c)
			c.dead = -1.0
			if l: c.u = clampf(l.cursor * l.step + _rng.randf_range(-FAR, FAR), 0.0, l.long)
	if l == null: return
	var mid := l.cursor * l.step
	var me := player.war.me()
	var slow := player.flight.mode == Flight.Mode.LANDED and sky.on_it # you are standing on the road
	_gaps.clear()
	if slow: _mind_you(me)
	for c in cars: _drive(c, l, mid, me, slow, dt)
	if stolen:
		_stolen_for += dt
		_drive(stolen, l, mid, me, false, dt)
		_red.visible = stolen.dead < 0.0
		_red.transform = Transform3D(stolen.rot.scaled_local(Vector3(1.15, 0.85, 1.15)), stolen.pos)
		if stolen.dead >= 0.0 or _stolen_for > 100.0 or stolen.u < 5.0 or stolen.u > l.long - 5.0:
			if stolen.dead < 0.0: player.campaign.say("The stolen car got away", 5.0)
			_end_stolen()


const BRAKE := 26.0
var _gaps := {} # car -> metres it may still roll, while you stand on the road

## You are standing on the road: every car on its way to you stops short, one behind the other.
func _mind_you(me: Vector3) -> void:
	var rows := {}
	var all: Array = cars.duplicate()
	if stolen: all.append(stolen)
	for c: Car in all:
		if c.dead >= 0.0 or c.pos.y < -1e5: continue
		var to := me - c.pos
		if to.length_squared() > 90000.0: continue
		var gap := to.dot(-c.rot.z)
		if gap > 0.0: rows.get_or_add([c.way, c.lane], []).append([gap, c])
	for row: Array in rows.values():
		row.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var stop := 11.0
		for x: Array in row:
			_gaps[x[1]] = float(x[0]) - stop
			stop = maxf(float(x[0]), stop) + 7.0 + (5.0 if (x[1] as Car).truck else 0.0)


## A car rolls into you while you stand or roll slowly: it shoves you along.
func _shove(c: Car, me: Vector3) -> void:
	var f := player.flight
	if c.dead >= 0.0 or c.now < 2.0 or f.mode != Flight.Mode.LANDED or f.vel.length() > 9.0: return
	var l := f.basis.transposed() * (c.pos - me)
	if absf(l.x) > 5.0 or absf(l.z) > 7.5 or absf(l.y) > 4.0 or (me - c.pos).dot(-c.rot.z) < 0.0: return
	var hard := c.now * (0.6 if c.truck else 0.35)
	f.shove += (-c.rot.z * hard).slide(f.ground_normal).limit_length(16.0)
	f.shove_turn += clampf(l.x * 0.05, -0.3, 0.3) * hard * 0.1 * (1.0 if l.z < 0.0 else -1.0)
	player.hurt(minf(c.now * 0.6, 12.0), c.pos)
	player.war.fx.boom("hit", (c.pos + me) * 0.5 + c.rot.y, 1.4)
	player.war.fx.heard.append(["crash", c.pos, 0.5])
	c.now = 0.0


func _drive(c: Car, l: Skyway.Link, mid: float, me: Vector3, slow: bool, dt: float) -> void:
	if c.dead > player.war.clock: c.dead = -1.0 # gone back to before you hit it
	var gone := player.war.clock - c.dead if c.dead >= 0.0 else 0.0
	if gone > GONE and not c.stolen or absf(c.u - mid) > FAR + 40.0 and not c.stolen:
		var end := FAR if c.u < mid else -FAR
		if gone > GONE: end = FAR * (1.0 if _rng.randf() < 0.5 else -1.0)
		c.dead = -1.0
		c.u = mid + end + _rng.randf_range(-35.0, 35.0)
		c.way = 1.0 if _rng.randf() < 0.5 else -1.0
		c.lane = 1.9 if _rng.randf() < 0.45 and not c.truck else 5.0
		gone = 0.0
	if c.dead < 0.0:
		var want := c.speed * (1.25 if c.lane < 3.0 else 1.0)
		if slow and _gaps.has(c):
			var gap: float = _gaps[c]
			var most := sqrt(2.0 * BRAKE * maxf(gap, 0.0))
			if most < want:
				want = most
				if gap < 45.0 and _honk <= 0.0:
					_honk = _rng.randf_range(0.7, 2.5)
					player.war.fx.heard.append(["horn", c.pos, 1.3])
		c.now = move_toward(c.now, want, (BRAKE * 1.8 if want < c.now else 6.0) * dt)
		c.u += c.way * c.now * dt
	if c.u < 1.0 or c.u > l.long - 1.0:
		_hide(c)
		c.pos = Vector3(0, -1e6, 0)
		if c.u < -60.0 or c.u > l.long + 60.0: c.way = signf(mid - c.u)
		return
	var a := player.skyway.along(l, c.u)
	_place(c, a[0] + a[3] * c.way * c.lane, a[1] * c.way, a[2], gone)
	_bump(c, me)
	if slow: _shove(c, me)


## Where it stands now, tumbling through the air if it was hit.
func _place(c: Car, at: Vector3, fwd: Vector3, up: Vector3, gone: float) -> void:
	c.rot = Basis.looking_at(fwd, up)
	c.pos = at
	if c.dead >= 0.0:
		var t := minf(gone, 1.9)
		c.pos += up * maxf(9.5 * t - 5.0 * t * t, 0.0) + fwd * c.now * t * 0.5
		c.rot = c.rot * Basis.from_euler(c.spin * t)
		if gone > 18.0:
			_hide(c)
			return
	if not c.stolen: _many(c).set_instance_transform(c.slot, Transform3D(c.rot, c.pos))


func _hide(c: Car) -> void:
	if not c.stolen: _many(c).set_instance_transform(c.slot, NOWHERE)


func _many(c: Car) -> MultiMesh:
	return _pm if c.foot else _tm if c.truck else _mm


func _bump(c: Car, me: Vector3) -> void:
	if c.dead < 0.0 and player.flight.mode in [Flight.Mode.FLY, Flight.Mode.LANDED] and player.flight.vel.length() > 9.0 and me.distance_squared_to(c.pos) < (30.0 if c.truck else 16.0):
		_crash(c)
		if not c.foot: player.hurt(14.0, c.pos)


func _crash(c: Car) -> void:
	c.dead = player.war.clock
	c.spin = Vector3(_rng.randf_range(-5, 5), _rng.randf_range(-4, 4), _rng.randf_range(-6, 6))
	var fx := player.war.fx
	if c.foot: fx.boom("hit", c.pos + Vector3.UP, 0.7) # over they go
	else:
		if _loud_at != player.war.clock: _loud = 0
		_loud_at = player.war.clock
		_loud += 1
		if _loud < 4: fx.boom("ground", c.pos + Vector3.UP, 1.05 if c.truck else 0.7)
		else: fx.boom("pop", c.pos + Vector3.UP, 1.5 if c.truck else 1.1) # a whole street at once: the small kind will do
		fx.blaze(c.pos, 9.0, 0.5)
	if c.stolen:
		player.war.refill()
		player.flight.fuel = 1.0
		player.campaign.say("Got it.  The police filled up your missiles, bombs and afterburner", 6.0)
		return
	player.law.did(player, "person" if c.foot else "truck" if c.truck else "car", func() -> void:
		c.dead = -1.0, _town if c in town_cars else null)


# in the towns: corners of the streets, and from each to the next

func _corners(s: Campaign.Site) -> void:
	_grid.clear()
	var ok := func(v: Vector2i) -> bool:
		var p := _corner(s, v)
		if Layout.wet(s, p, 8.0): return false
		if s.city: return absi(v.x) >= 2 and (s.lobes.size() < 2 or absf(p.x - s.lobes[1].x) > City.AVENUE) and Layout.far(s, p) < 0.91
		return v.x != 0 and Layout.far(s, p) < 1.09
	var n := int(Layout.bound(s) / (City.LOT if s.city else Town.PITCH)) + 1
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var v := Vector2i(i, j)
			if not ok.call(v): continue
			var next := []
			for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
				if ok.call(v + d): next.append(v + d)
			if not next.is_empty(): _grid[v] = next


func _corner(s: Campaign.Site, v: Vector2i) -> Vector2:
	if s.city: return Vector2(v) * City.LOT
	return Vector2(signf(v.x) * (Town.FIRST + Town.PITCH * (absi(v.x) - 1)), (v.y + 0.5) * Town.PITCH)


func _step_town(dt: float) -> void:
	var best := 3800.0
	var s: Campaign.Site = null
	for x in player.campaign.sites:
		if x.kind != "base" or x.node == null or x.form in ["sunken", "district"]: continue
		var d := x.node.position.length()
		if d < best:
			best = d
			s = x
	if s != _town:
		_town = s
		if s: _corners(s)
		var all := _grid.keys()
		for c in town_cars:
			_hide(c)
			c.dead = -1.0
			if s and not all.is_empty():
				c.from = all[_rng.randi() % all.size()]
				c.to = (_grid[c.from] as Array)[0]
				c.u = _rng.randf() * 50.0
	if s == null: return
	var me := player.war.me()
	var t := s.node.transform
	var fear := 3.2 if player.law.wanted or player.campaign.raid() else 1.0 # they run
	var parked := player.flight.mode == Flight.Mode.LANDED
	for c in town_cars:
		if c.dead > player.war.clock: c.dead = -1.0
		var gone := player.war.clock - c.dead if c.dead >= 0.0 else 0.0
		if gone > GONE:
			c.dead = -1.0
		var a := _corner(s, c.from)
		var b := _corner(s, c.to)
		var long := a.distance_to(b)
		var to := me - c.pos
		var waits := parked and to.length_squared() < 256.0 and to.dot(-c.rot.z) > 0.0 # not through your plane
		if c.dead < 0.0 and not waits: c.u += c.speed * (fear if c.foot else 1.0) * dt
		if c.u > long:
			c.u -= long
			var next: Array = _grid[c.to]
			var go: Vector2i = next[_rng.randi() % next.size()]
			if go == c.from and next.size() > 1: go = next[(next.find(go) + 1) % next.size()]
			c.from = c.to
			c.to = go
			a = b
			b = _corner(s, c.to)
			long = a.distance_to(b)
		var way := (b - a) / long
		var p := a + way * c.u + Vector2(-way.y, way.x) * ((4.2 if s.city else 1.9) if not c.foot else (10.5 if s.city else 4.9) * c.lane)
		_place(c, t * Vector3(p.x, 0.32 - p.length_squared() / (2.0 * player.frame.radius), p.y), t.basis * Vector3(way.x, 0, way.y), t.basis.y, gone)
		_bump(c, me)


# ------------------------------------------------------------------ a stolen car

func _step_stolen(dt: float) -> void:
	if stolen or _road == null or player.skyway.links.is_empty(): return
	if player.law.wanted or player.war.locals_hostile or player.campaign.raid() or player.flight.mode != Flight.Mode.FLY or _road.near > 2500.0: return
	_stolen_in -= dt
	if _stolen_in <= 0.0: steal()


func steal() -> void:
	_stolen_in = _rng.randf_range(200.0, 330.0)
	_stolen_for = 0.0
	stolen = Car.new()
	stolen.stolen = true
	stolen.speed = 58.0
	stolen.now = 58.0
	stolen.lane = 0.4
	var mid := _road.cursor * _road.step
	stolen.way = 1.0 if mid < _road.long * 0.5 else -1.0
	stolen.u = clampf(mid + stolen.way * 700.0, 20.0, _road.long - 20.0)
	player.campaign.say("Police radio:  a stolen red car on the skyway.  Stop it and they fill you up.  Mind the others", 9.0)
	player.war.fx.heard.append(["siren", player.war.me() + Vector3(0, -200, 0), 0.8])


func _end_stolen() -> void:
	stolen = null
	_red.visible = false


# ------------------------------------------------------------------ shots

const CELL := 48.0

func _cell(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / CELL), floori(p.y / CELL), floori(p.z / CELL))


func _sort() -> void:
	var now := Engine.get_process_frames() if not player.autopilot.is_valid() else int(player.time * 60.0 + 0.5)
	if now == _cells_at: return
	_cells_at = now
	_cells.clear()
	var lists: Array = [town_cars if _town else [], cars if _road else []]
	for list: Array in lists:
		for c: Car in list:
			if c.dead >= 0.0 or c.pos.y < -1e5: continue
			var lo := _cell(c.pos - Vector3.ONE * 7.0)
			var hi := _cell(c.pos + Vector3.ONE * 7.0)
			for x in range(lo.x, hi.x + 1):
				for y in range(lo.y, hi.y + 1):
					for z in range(lo.z, hi.z + 1): _cells.get_or_add(Vector3i(x, y, z), []).append(c)
	if stolen and stolen.dead < 0.0: _cells.get_or_add(_cell(stolen.pos), []).append(stolen)


## Your shot flies from a to b. Did it hit anybody?
func struck(a: Vector3, b: Vector3, much: float, wide := 0.0) -> bool:
	_sort()
	var steps := int(a.distance_to(b) / 32.0) + 1
	for i in steps + 1:
		var list: Array = _cells.get(_cell(a.lerp(b, i / float(steps))), [])
		for c: Car in list:
			if c.dead >= 0.0: continue
			var mid := c.pos + Vector3.UP
			if Geometry3D.get_closest_point_to_segment(mid, a, b).distance_to(mid) < (4.6 if c.truck else 2.2 if c.foot else 3.0) + wide * 0.5:
				if not c.stolen: player.law.harm(player)
				_crash(c)
				return true
	for x in balloons:
		if x.dead >= 0.0 or not x.node.visible: continue
		var mid := x.pos + Vector3(0, 9.0, 0)
		if (mid - b).length_squared() > 40000.0: continue
		var rope := Geometry3D.get_closest_points_between_segments(a, b, x.pos + Vector3(0, -5.0, 0), mid) # the basket counts as well
		if Geometry3D.get_closest_point_to_segment(mid, a, b).distance_to(mid) < 9.5 + wide * 0.5 or rope[0].distance_to(rope[1]) < 2.5 + wide * 0.5:
			player.law.harm(player)
			_pop(x)
			return true
	for x in ships:
		if x.dead >= 0.0 or not x.node.visible or (x.pos - b).length_squared() > 40000.0: continue
		var p := x.rot.transposed() * (a - x.pos)
		var q := x.rot.transposed() * (b - x.pos)
		var size := Vector3(SHIP_WIDE, SHIP_WIDE + 2.0, SHIP_LONG)
		if Geometry3D.get_closest_point_to_segment(Vector3.ZERO, p / size, q / size).length() < 1.0:
			x.hp -= much
			player.law.harm(player)
			if x.hp <= 0.0: _down(x)
			return true
	return false


## A bomb went off here.
func blast(at: Vector3, wide: float) -> void:
	for list: Array in [town_cars if _town else [], cars if _road else [], [stolen] if stolen else []]:
		for c: Car in list:
			if c.dead < 0.0 and c.pos.y > -1e5 and c.pos.distance_to(at) < wide * 0.6: _crash(c)
	for x in balloons: if x.dead < 0.0 and x.node.visible and x.pos.distance_to(at) < wide: _pop(x)
	for x in ships: if x.dead < 0.0 and x.node.visible and x.pos.distance_to(at) < wide + SHIP_WIDE: _down(x)


func update(dt: float, p: Player) -> void:
	_honk = maxf(_honk - dt, 0.0)
	_step_road(dt)
	_step_town(dt)
	_step_air(dt)
	_step_stolen(dt)
