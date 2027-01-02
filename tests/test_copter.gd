extends SceneTree
const Flat := preload("res://tests/test_war.gd")
## Helicopters: they fly, shoot from both doors and hit about half, bring tanks, and fall. Tougher enemies farther out. Run: TEST=test_copter tools/battles.sh
var fails := 0
func ok(yes: bool, what: String) -> void:
	print("ok    " if yes else "FAIL  ", what)
	if not yes: fails += 1

func _initialize() -> void:
	Galaxy.make()
	seed(11)
	var p := Player.new()
	p.frame = PlanetFrame.new()
	var land := Flat.FlatGround.new()
	land.level = 40.0
	p.terrain = land
	p.ocean = Flat.CalmSea.new()
	p.cam = Camera3D.new()
	root.add_child(p.cam)
	p.frame.radius = Galaxy.stars[0].radius
	root.add_child(p)
	await process_frame
	p.set_process(false)
	p.autopilot = func(x: Player) -> void: x.flight.pitch = 0.0
	var w := p.war
	var fly := func(high: float, speed: float) -> void:
		p.flight.mode = Flight.Mode.FLY
		p.flight.altitude = high
		p.flight.ground = 40.0
		p.flight.vel = Vector3(0, 0, -speed)
		p.flight.basis = Basis.IDENTITY
		p.flight.lost_wing = 0.0
		p.hull = 100.0
	var put := func(kind: String, team: int, x: float, z: float, h: float) -> Unit:
		var d := p.frame.dir_to_planet(Vector3(x, p.frame.radius, z)).normalized()
		var r := p.frame.radius + h
		var u := w.add(kind, team, [float(d.x) * r, float(d.y) * r, float(d.z) * r], Vector3.FORWARD, Color.GRAY, Color.RED)
		u.ground = 40.0
		return u
	# one on its own: stays up, comes near, keeps shooting
	fly.call(260.0, 90.0)
	var u: Unit = put.call("copter", Unit.Team.RAIDERS, 300.0, -1300.0, 200.0)
	var shots := 0
	var firing := 0
	var seen := 0
	var low := 1e9
	var near := 1e9
	for i in 60 * 40:
		p.flight.vel = p.flight.vel.rotated(Vector3.UP, 0.12 / 60.0) # a slow circle
		p.flight.altitude = 260.0
		p.flight.basis = Basis.looking_at(p.flight.vel.normalized())
		u.ground = 40.0
		var had := w.rounds.size()
		p.step(1.0 / 60.0)
		p.hull = maxf(p.hull, 1.0)
		if p.hull < 50.0: shots += 1; p.hull = 100.0
		if not u.alive: break
		var d := u.pos.distance_to(w.me())
		near = minf(near, d)
		low = minf(low, u.height - 40.0)
		if d < 900.0:
			seen += 1
			if w.rounds.size() > 0: firing += 1
	ok(u.alive and low > 8.0, "it never touches the ground: %.0f m at the lowest" % low)
	ok(near < 900.0, "it comes to you: %.0f m" % near)
	ok(seen > 0 and firing > seen * 0.6, "close by its guns are busy %.0f%% of the time" % (100.0 * firing / maxf(seen, 1)))
	print("      half your hull gone %d times in 40 s" % shots)
	ok(u.basis.is_finite() and u.basis.y.y > 0.5, "and it stays upright")
	# it comes down
	w.hurt_unit(u, 500.0, Unit.Team.YOU)
	for i in 60 * 14:
		u.ground = 40.0
		p.step(1.0 / 60.0)
	ok(not u.alive, "shot down, it falls and is gone")
	w.clear_shots()
	# a transport sets its tanks down
	fly.call(3000.0, 90.0)
	var t: Unit = put.call("lifter", Unit.Team.RAIDERS, 0.0, -2500.0, 200.0)
	t.home = t.at.duplicate()
	t.cargo = 2
	var out := []
	w.landed.connect(func(_f: Unit, x: Unit) -> void: out.append(x))
	for i in 60 * 40:
		t.ground = 40.0
		t.hunting = false
		p.flight.altitude = 9000.0
		p.flight.vel = Vector3(0, 0, -1)
		p.step(1.0 / 60.0)
		if out.size() > 0: break
	ok(out.size() == 2 and out[0].kind == "tank", "a transport brings %d tanks" % out.size())
	ok(out.size() == 2 and out.all(func(x: Unit) -> bool: return x.pos.distance_to(t.pos) < 120.0 and absf(x.height - 40.0) < 3.0), "and they stand on the ground right below it")
	# a hired one
	Galaxy.wing = [{"name": "Tern", "kills": 0, "role": "copter", "skill": 2}]
	ok(Galaxy.trade(0).to_lower().contains("helicopter"), "for hire: %s" % Galaxy.trade(0))
	var h: Unit = put.call("copter", Unit.Team.YOU, 40.0, -200.0, 300.0)
	h.spec = h.spec.duplicate()
	h.adorn(2, Color.CYAN)
	ok(h.field > 0.0 and h.turret != null, "a master has a turret and a force field of %.0f" % h.field)
	var hp := h.hp
	w.hurt_unit(h, 20.0, Unit.Team.RAIDERS)
	ok(h.hp == hp and h.field < h.field_most, "the field takes the first hits")
	# farther out they are tougher
	var before := []
	for g in 4:
		Routes.forced = g + 1
		var a: Unit = put.call("fighter", Unit.Team.RAIDERS, 500.0, -9000.0, 900.0)
		var b: Unit = put.call("tank", Unit.Team.RAIDERS, 700.0, -9000.0, 40.0)
		before.append([ceili(a.hp / 50.0), ceili(b.hp / (50.0 * War.ON_LAND))])
		w.drop(a)
		w.drop(b)
	Routes.forced = 0
	ok(before[0][0] == 2 and before[1][0] == 3 and before[2][0] >= 3 and before[3][0] == 5 and before[3][1] >= 3, "missiles for a fighter and a tank, ring by ring: %s" % [before])
	Galaxy.wing = []
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
