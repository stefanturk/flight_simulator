extends SceneTree
## Nothing goes through giant rocks, planes, or hills. Run: TEST=test_solid tools/battles.sh
const W := preload("res://tests/test_war.gd")
var fails := 0

func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	fails += int(not c)

## Low ground, and a plateau 300 m high from 700 m ahead on.
class Step extends W.FlatGround:
	var r := 1.0
	var got := PackedFloat32Array()
	func request_probes(d: PackedVector3Array) -> void:
		_n += 1
		got = PackedFloat32Array()
		for i in PROBES: got.append((300.0 if d[mini(i, d.size() - 1)].z * r < -700.0 else 10.0) + (_n % 2) * 0.001)
	func get_probes() -> PackedFloat32Array: return got

## The same height everywhere and always, like the city planet.
class Level extends W.FlatGround:
	func request_probes(_d: PackedVector3Array) -> void: answers += 1
	func get_probes() -> PackedFloat32Array:
		var a := PackedFloat32Array()
		a.resize(PROBES)
		a.fill(12.0)
		return a

## Stays as it is planted here.
class Grove extends Landmarks:
	func update(_p: Player) -> void: pass

func _initialize() -> void:
	await process_frame
	seed(11)
	var p := Player.new()
	p.frame = PlanetFrame.new()
	var land := Step.new()
	land.r = p.frame.radius
	p.terrain = land
	p.ocean = W.CalmSea.new()
	p.cam = Camera3D.new()
	p.flight.altitude = 700.0
	for x: Node in [land, p.cam, p]: root.add_child(x)
	var still := func(x: Player) -> void:
		x.flight.vel = Vector3(0, 0, -1)
		x.flight.altitude = 700.0
		x.flight.basis = Basis.IDENTITY
		x.hull = 100.0
	p.autopilot = still
	await process_frame
	var here := [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]]
	# ---- a grove of every kind, compared with the shapes themselves
	var lm := Grove.new()
	root.add_child(lm)
	lm.frame = p.frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for kind: String in Landmarks.KINDS: lm.shapes.append(lm._shape(kind, rng, StandardMaterial3D.new()))
	var c := Landmarks.Cluster.new()
	c.at = here.map(func(v: float) -> float: return v * p.frame.radius)
	c.axes = p.frame.basis().transposed()
	c.node = Node3D.new()
	lm.add_child(c.node)
	for i in 5: c.things.append([i, -1600.0 + i * 800.0, -2000.0, 1.5, i * 1.1, 500.0])
	lm._cells[Vector3i.ZERO] = c
	p.landmarks = null
	var b := p.war.blocks
	b.gather()
	ok(not b.cut(Vector3(0, 700, 0), Vector3(0, 700, -4000)), "nothing there: nothing in the way")
	p.landmarks = lm
	b.gather()
	for i in 5:
		var wrong := 0
		var blocked := 0
		var o := Vector3(c.things[i][1], 500.0, c.things[i][2])
		for k in 500:
			var a := o + Vector3(rng.randf_range(-150, 150), rng.randf_range(5, 150), 260.0)
			var z := o + Vector3(rng.randf_range(-150, 150), rng.randf_range(5, 150), -260.0)
			var real := false
			var close := false
			for s in 521:
				var q := Basis(Vector3.UP, c.things[i][4]).transposed() * (a.lerp(z, s / 520.0) - o) / 1.5
				for part: Array in lm.shapes[i][1]:
					if not real and Landmarks.inside(part, q, 0.0): real = true
					if not close and Landmarks.inside(part, q, 2.0): close = true
				if real: break
			var says := b.cut(a, z)
			blocked += int(says)
			if says != real and (says and not close or real and not says): wrong += 1
		ok(wrong <= 15 and blocked > 25, "%s: %d of 500 lines blocked, %d wrong" % [Landmarks.KINDS[i], blocked, wrong])
	# ---- shots, sight and missiles, with the spire in between
	var at := Vector3(c.things[2][1], 560.0, c.things[2][2])
	ok(p.war.hits(at + Vector3(0, 0, 120), at, Unit.Team.LOCALS, 1.0) and p.war.hits(at + Vector3(0, 0, 120), at, Unit.Team.YOU, 1.0), "rounds stop at a spire, theirs and yours")
	ok(b.roof(at) > 600.0 and b.roof(at + Vector3(420, 0, 0)) == 0.0, "planes keep above it, %.0f m" % b.roof(at))
	var u := p.war.add("fighter", Unit.Team.RAIDERS, Unit.spot(p.frame, here, 0.0, -4000.0, 500.0), Vector3(0, 0, 1), Color.BLACK, Color.RED)
	u.spec = u.spec.duplicate()
	u.spec["move"] = "still_air"
	u.hp = 1e6
	for i in 60: p.step(1.0 / 60.0)
	ok(u.hidden and p.war.mark == null, "a plane behind it is hidden")
	u.pos = Vector3(0, 700, -600)
	u.hidden = true
	ok(p.guns._closest(p.war.me(), Vector3.FORWARD, 2000.0, 0.5) == null, "lightning and seeking rounds do not find what is hidden")
	u.hidden = false
	ok(p.guns._closest(p.war.me(), Vector3.FORWARD, 2000.0, 0.5) == u, "and find it when it is not")
	p.war.drop(u)
	var m := p.war.launch(at + Vector3(0, -45, -400), Vector3.ZERO, Vector3(0, 0, 1), Unit.Team.RAIDERS, null, true)
	for i in 500:
		if not m in p.war.missiles: break
		p.step(1.0 / 60.0)
	ok(m.pos.z < at.z + 60.0, "a missile hits the spire, not you, %.0f m from it" % (at.z - m.pos.z))
	p.landmarks = null
	# ---- flying into others
	var bang := func(kind: String, team: int) -> Array:
		p.hull = 100.0
		p.flight.mode = Flight.Mode.FLY
		p.war._bumped = -9.0
		var x := p.war.add(kind, team, Unit.spot(p.frame, here, 0.0, 0.0, 700.0), Vector3(0, 0, 1), Color.BLACK, Color.RED)
		x.pos = Vector3(2, 700, -3)
		x.vel = Vector3(0, 0, 150)
		x.rot = Basis.IDENTITY
		p.flight.vel = Vector3(0, 0, -150)
		p.war._bump(1.0 / 60.0)
		var out := [p.hull, x.alive and x.falling < 0.0, p.flight.mode]
		p.war.drop(x)
		return out
	var r: Array = bang.call("fighter", Unit.Team.RAIDERS)
	ok(r[0] < 80.0 and r[0] > 50.0 and not r[1] and r[2] == Flight.Mode.FLY, "ramming a fighter: it falls, you keep %.0f" % r[0])
	p.war.locals_hostile = false
	r = bang.call("fighter", Unit.Team.LOCALS)
	ok(r[0] < 80.0 and r[1], "a friendly plane is not shot down by it")
	r = bang.call("gunboat", Unit.Team.RAIDERS)
	ok(r[2] == Flight.Mode.WRECKED, "a boat does not give way: %s" % p.flight.wreck_reason)
	# ---- bombs come down on the ground below them
	p.wreck = null
	p.flight.mode = Flight.Mode.FLY
	p.rewinding = 0.0
	p.hull = 100.0
	p.flight.vel = Vector3(0, 0, -1)
	p.flight.altitude = 700.0
	for i in 20: p.step(1.0 / 60.0)
	p.war.bombs.left = 2.0
	p.war.bombs.drop()
	var bomb := p.war.bombs.falling[0]
	bomb.vel = Vector3(0, 0, -160)
	var last := bomb.pos
	for i in 900:
		if not bomb in p.war.bombs.falling: break
		p.step(1.0 / 60.0)
		last = bomb.pos
	ok(last.z < -800.0 and absf(last.y - 300.0) < 12.0, "a bomb bursts on the plateau it falls on, at %.0f m, not at your own ground" % last.y)
	# ---- perfectly level ground is an answer too
	var level := Level.new()
	root.add_child(level)
	p.terrain = level
	for i in 30: p.step(1.0 / 60.0)
	p.war.locals_hostile = true
	var tank := p.war.add("tank", Unit.Team.LOCALS, Unit.spot(p.frame, here, 0.0, -2500.0, 12.0), Vector3(0, 0, 1), Color.BLACK, Color.RED)
	for i in 90: p.step(1.0 / 60.0)
	ok(tank.ground == 12.0 and p.war.mark == tank, "on level ground a tank knows its height and can be locked")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
