extends Act
## An armoured train runs along the floor of the long canyon. Fly in behind it, break its guns, then its engine.

const CARS := "EGCGCLCGC" # engine, gun, cargo, launcher; the engine is in front
const SPACE := 37.0
const FAST := 70.0
const AHEAD := 1500.0
const SIZE := 1.45

var gorge: Gorge
var cars: Array[Node3D] = []
var guns: Array[Unit] = []
var engine: Unit
var began := 0.0
var from := 0.0
var _sky := 0.0
var _seen_high := false
var _dead_at := -1.0
var _boom := 0
var _smoke: Array = []
var _helped := false


func begin() -> void:
	gorge = player.gorge
	if gorge == null: return
	var rail := gorge.line
	if rail._head == null: rail._make_cars(campaign)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.055, 0.055, 0.062)
	iron.metallic = 0.6
	iron.roughness = 0.42
	var rust := StandardMaterial3D.new()
	rust.albedo_color = Color(0.17, 0.085, 0.055)
	rust.metallic = 0.4
	rust.roughness = 0.75
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(4.5, 0.55, 0.15)
	for k in CARS.length():
		var n := Node3D.new()
		add_child(n)
		cars.append(n)
		var put := func(mesh: Mesh, m: Material, at := Vector3.ZERO, turn := Basis.IDENTITY) -> void:
			var x := MeshInstance3D.new()
			x.mesh = mesh
			x.material_override = m
			x.transform = Transform3D(turn, at)
			n.add_child(x)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		if CARS[k] == "E": # the engine: a ram, plates down the sides, and a row of glowing vents
			var skin := MeshInstance3D.new()
			skin.mesh = rail._head
			skin.scale = Vector3.ONE * 1.05
			n.add_child(skin)
			for i in 5: # over the lit windows
				for q: float in [-1.0, 1.0]: Outposts._box(st, Vector3(0.35, 3.0, 4.3), Vector3(q * 1.95, 2.3, -6.0 + i * 4.5), Basis(Vector3.BACK, q * 0.08))
			Outposts._box(st, Vector3(2.6, 0.7, 17.0), Vector3(0, 4.5, 2.0))
			for q: float in [-1.0, 1.0]: Outposts._box(st, Vector3(0.4, 2.4, 6.5), Vector3(q * 1.25, 1.2, -14.4), Basis(Vector3.UP, q * 0.42))
			var vents := SurfaceTool.new()
			vents.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in 7: Outposts._box(vents, Vector3(1.9, 0.5, 0.9), Vector3(0, 4.75, -4.0 + i * 2.1))
			put.call(vents.commit(), hot)
		else:
			Outposts._box(st, Vector3(3.5, 0.9, 23.2), Vector3(0, 1.15, 0))
			for i in 4: Outposts._box(st, Vector3(2.7, 0.9, 2.2), Vector3(0, 0.55, [-9.0, -6.2, 6.2, 9.0][i]))
			if CARS[k] == "C": # ribs of something enormous
				for i in 4:
					var t := TorusMesh.new()
					t.inner_radius = 2.7
					t.outer_radius = 3.9
					t.rings = 28
					t.ring_segments = 8
					put.call(t, rust, Vector3(0, 4.9, -8.4 + i * 5.6), Basis(Vector3.RIGHT, PI / 2.0))
					var c := CylinderMesh.new()
					c.top_radius = 2.72
					c.bottom_radius = 2.72
					c.height = 0.3
					if i == 0: put.call(c, hot, Vector3(0, 4.9, -8.4), Basis(Vector3.RIGHT, PI / 2.0))
			else:
				Outposts._box(st, Vector3(4.2, 1.6, 9.5), Vector3(0, 2.3, 0))
				for q: float in [-1.0, 1.0]: Outposts._box(st, Vector3(0.3, 1.7, 21.0), Vector3(q * 1.75, 2.2, 0))
		put.call(st.commit(), iron)
	_wait_here()


## It stands ready near the beginning of the canyon.
func _wait_here() -> void:
	from = AHEAD + SPACE * CARS.length()
	_place(from, 0.0)


func leave() -> void:
	for t: Variant in _smoke: if t: t.on = false
	super()


func _u() -> float:
	return from if stage == 0 else from + FAST * (war.clock - began) if _dead_at < 0.0 else from + FAST * (_dead_at - began)


func _start() -> void:
	go(1)
	began = war.clock
	guns.clear()
	for k in CARS.length():
		if not CARS[k] in ["G", "L"]: continue
		var u := add("railgun" if CARS[k] == "G" else "raillauncher", _spot(from - k * SPACE, 7.0), Vector3.FORWARD, Unit.Team.RAIDERS, Color(0.10, 0.10, 0.11))
		u.level = 2
		u.set_meta(&"car", k)
		guns.append(u)
	engine = add("engine", _spot(from, 5.0), Vector3.FORWARD)
	engine.safe = true
	note(func() -> void:
		guns.clear()
		engine = null)
	campaign.say("There it is.  Stay down in the canyon, and break its guns", 7.0)
	war.fx.heard.append(["train", cars[-1].position, 1.6, _behind(cars[-1])])


## Where the last car is, for as long as there is one. Static, so that the sound may outlive the chapter.
static func _behind(car: Node3D) -> Callable:
	var which := car.get_instance_id()
	return func() -> Vector3: return (instance_from_id(which) as Node3D).position if is_instance_id_valid(which) else Vector3.INF


func _spot(u: float, h: float) -> Array:
	var l := gorge.link
	var i := clampi(int(u / l.step), 0, l.dirs.size() - 2)
	var t := clampf(u / l.step - i, 0.0, 1.0)
	var d := l.dirs[i].lerp(l.dirs[i + 1], t).normalized()
	var r := frame.radius + lerpf(l.high[i], l.high[i + 1], t) + h
	return [float(d.x) * r, float(d.y) * r, float(d.z) * r]


func _place(u: float, gone: float) -> void:
	var l := gorge.link
	var back := frame.basis().transposed()
	var middle := gorge.line.point(l, clampi(int(u / l.step), 0, l.dirs.size() - 1))
	for k in cars.size():
		var n := cars[k]
		var w := u - k * SPACE
		n.visible = w > 5.0 and w < l.long - 20.0 and middle.length() < 11000.0
		if not n.visible: continue
		var a := gorge.line.along(l, minf(w + 11.0, l.long - 1.0))
		var b := gorge.line.along(l, maxf(w - 11.0, 0.0))
		var top: Vector3 = (a[2] + b[2]).normalized()
		var fwd: Vector3 = ((a[0] as Vector3) - b[0]).normalized()
		var p: Vector3 = ((a[0] as Vector3) + b[0]) * 0.5 + top * 0.3
		var rot := Basis.looking_at(fwd, top)
		if gone > 0.0: # it piles up against the canyon wall
			var g := maxf(gone - k * 0.16, 0.0)
			var q := 1.0 if k % 2 else -1.0
			var slide := minf(g, 2.8)
			p += fwd * FAST * 0.55 * (slide - slide * slide * 0.178) + fwd.cross(top) * q * minf(g * 8.0, 9.0 + k * 1.3) + top * (maxf(sin(minf(g * 1.7, PI)), 0.0) * 7.0)
			rot = Basis(top, minf(g, 2.4) * 0.42 * q) * Basis(fwd, minf(g, 2.4) * 0.72 * q) * rot
		n.transform = Transform3D(rot * Basis.from_scale(Vector3.ONE * SIZE), p)
	for g in guns:
		if not is_instance_valid(g): continue
		var k: int = g.get_meta(&"car")
		var w := world(_spot(u - k * SPACE, 6.4))
		g.at = _spot(u - k * SPACE, 6.4)
		g._pr = back * cars[k].transform.basis.orthonormalized()
		if gone > 0.0 or not up(g): g.position = w
		g.ride = -cars[k].basis.z.normalized() * FAST if gone <= 0.0 else Vector3.ZERO
	if up(engine):
		engine.at = _spot(u, 4.5)
		engine._pr = back * cars[0].transform.basis.orthonormalized()
		engine.ride = -cars[0].basis.z.normalized() * FAST


func rest(_dt: float) -> bool:
	_place(_u(), war.clock - _dead_at)
	return away(_spot(_u(), 0.0)) < 9000.0


func marks() -> Array:
	if gorge == null: return []
	if stage == 0: return [[gorge.place(5), "Dive into the canyon here"]]
	if _dead_at >= 0.0: return []
	var best: Unit = null
	for g in guns: if up(g) and (best == null or g.pos.distance_to(war.me()) < best.pos.distance_to(war.me())): best = g
	if best: return [[best.pos + Vector3(0, 9, 0), "Train gun"]]
	return [[engine.pos + Vector3(0, 9, 0), "The engine"]] if up(engine) else []


func line() -> String:
	if stage == 0: return super() + "      It runs through the long canyon"
	var n := guns.filter(up).size()
	if _dead_at >= 0.0: return super()
	var km := maxf(gorge.link.long - _u(), 0.0) / 1000.0
	return super() + ("      %d guns left" % n if n > 0 else "      Hit the engine!") + "      %.0f km of canyon left" % km


func update(dt: float) -> String:
	if gorge == null: return "done"
	rewound()
	var g := gorge.where()
	if stage == 0:
		_place(from, 0.0)
		if gorge.place(5).distance_to(war.me()) < 1500.0 and float(g[1]) < Gorge.RIM + 420.0 and story.idle(): _start()
		return ""
	var alive := guns.filter(up).size()
	if up(engine): engine.safe = alive > 0
	if _dead_at < 0.0 and engine and not up(engine):
		_dead_at = war.clock
		_boom = 0
		note(func() -> void:
			_dead_at = -1.0)
		campaign.say("It is off the rails!", 4.0)
		war.fx.boom("huge", cars[0].position, 0.45)
	var gone := maxf(war.clock - _dead_at, 0.0) if _dead_at >= 0.0 else 0.0
	_place(_u(), gone)
	if _dead_at >= 0.0:
		while _boom < CARS.length() and gone > 0.35 + _boom * 0.42:
			var p := cars[_boom].position
			war.fx.boom("ground", p + Vector3(0, 3, 0), 2.2)
			war.fx.fireball(p + Vector3(0, 8, 0), randf_range(14.0, 26.0), 3, 1.2, 3.4, 9.0)
			war.fx.blaze(p, 30.0, 1.8)
			war.fx.rubble(p, 1.6)
			_boom += 1
		return "done" if gone > 7.0 else ""
	if alive <= 2 and not _helped: # two planes come to its rescue
		_helped = true
		note(func() -> void: _helped = false)
		for q: float in [-1.0, 1.0]: add_near("fighter", war.me() - player.flight.vel.normalized() * 1500.0 + Vector3(q * 120.0, 160.0, 0), player.flight.vel).level = 2
		campaign.say("Fighters behind you", 4.0)
	# above the rim the batteries see you
	_sky -= dt
	if float(g[0]) < 2500.0 and float(g[1]) > Gorge.RIM + 90.0 and player.flight.mode == Flight.Mode.FLY and war.clock - began > 6.0:
		if not _seen_high:
			_seen_high = true
			campaign.say("The guns on the rim see you up here.  Get back down", 4.0)
		if _sky <= 0.0:
			_sky = randf_range(0.7, 1.3)
			var p := war.me() + player.flight.vel * 0.12 + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * randf_range(22.0, 60.0)
			war.fx.boom("flak", p, 1.6)
			if p.distance_to(war.me()) < 40.0: player.hurt(6.0, p)
	else: _seen_high = false
	# flying into it
	if player.flight.mode == Flight.Mode.FLY:
		for n in cars:
			if not n.visible: continue
			var q := n.basis.orthonormalized().transposed() * (war.me() - n.position)
			if absf(q.z) < 19.0 and absf(q.x) < 5.0 and q.y > -1.0 and q.y < 8.0: player.flight.wreck("Hit the iron train")
	if _u() > gorge.link.long - 60.0 and player.flight.mode != Flight.Mode.WRECKED:
		story.say([["sunny", "It got into the tunnel. No matter, it runs in a circle. Meet it at the start again."]])
		story.again()
	return ""
