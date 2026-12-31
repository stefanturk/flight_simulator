extends "res://tests/test_campaign.gd"
## Bombing a downtown, fires that spread, water, and torpedoes. Without graphics.

func _initialize() -> void:
	_fire.call_deferred()


func _fire() -> void:
	Galaxy.make()
	Galaxy.here = 18
	Galaxy.upgrades = {}
	seed(5)
	var w: Array = await _world(Galaxy.now().seed_, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.sites.clear()
	c.cities = 1
	await c.find_sites()
	p.war.locals_hostile = false
	var s: Campaign.Site = c.sites.filter(func(x: Campaign.Site) -> bool: return x.city)[0]
	_go(p, c, s, 1500.0)
	_fly(p, 0.2)
	p.fires = Fires.new()
	root.add_child(p.fires)
	p.fires.setup(p)
	# the biggest tower
	var big := 0
	for i in s.solids.size(): if s.solids[i][3] > s.solids[big][3]: big = i
	var o: Array = s.solids[big]
	var n := 0
	while o[5] < 0.0 and n < 9:
		n += 1
		var b := Bombs.Bomb.new()
		b.node = Node3D.new()
		root.add_child(b.node)
		b.pos = s.node.transform * Vector3(o[0], float(o[3]) * 0.5 + 30.0, o[1])
		b.vel = Vector3(0, -3000, 0)
		p.war.bombs.falling = [b] as Array[Bombs.Bomb]
		p.war.bombs.step(1.0 / 60.0, Vector3.ZERO)
	ok(o[5] >= 0.0 and n <= 3, "a %.0f m tower comes down after %d bombs" % [o[3], n])
	ok(p.law.stars() >= 1, "%d stars" % p.law.stars())
	ok(p.fires.fires.size() >= 1, "%d buildings beside it burn" % p.fires.fires.size())
	# it spreads, and eats
	p.fires.clear()
	seed(1) # now and then a fire dies with its building; here it should spread
	var lit := -1
	for i in s.solids.size(): if s.solids[i][5] < 0.0 and s.solids[i][3] > 60.0 and lit < 0: lit = i
	var start := p.war.clock
	var whole: float = s.solids[lit][4]
	ok(p.fires.light(s, lit), "a building burns")
	var most := 0
	for i in 60 * 60:
		p.war.clock += 1.0 / 60.0
		p.fires.update(1.0 / 60.0, Vector3.ZERO)
		most = maxi(most, p.fires.fires.size())
	ok(s.solids[lit][5] >= 0.0 and most >= 2, "a minute later it has fallen, and up to %d burned at once" % most)
	ok(most <= Fires.MOST, "never more than %d" % Fires.MOST)
	p.war.clock = start - 0.1
	p.fires.update(0.0, Vector3.ZERO)
	c.update(0.0)
	ok(p.fires.fires.is_empty() and s.solids[lit][5] < 0.0 and s.solids[lit][4] >= whole - 1.0, "going back in time puts it out and up again")
	# scooping
	p.flight.mode = Flight.Mode.FLY
	p.flight.ground = -40.0
	p.flight.altitude = 9.0
	p.flight.vel = Vector3(0, 0, -120)
	for i in 60 * 3: p.fires.update(1.0 / 60.0, Vector3.ZERO)
	ok(p.fires.tank == 1.0, "skimming fills the tank")
	ok(not p.fires.drop(), "nothing burns, so B stays a bomb")
	p.fires.light(s, lit)
	p.flight.altitude = p.fires._place(p.fires.fires[0]).y + 220.0
	p.flight.vel = Vector3.ZERO
	var at := p.fires._place(p.fires.fires[0])
	p.frame.advance(at.x, at.z, 0.0)
	s.node.position = c.place(s)
	p.law.heat = 2.0
	ok(p.fires.drop() and p.fires.tank == 0.0, "over a fire B drops the water")
	for i in 60 * 9: p.fires.update(1.0 / 60.0, Vector3.ZERO)
	ok(p.fires.fires.is_empty() and p.law.heat < 2.0, "and it is out")
	# torpedoes
	p.flight.mode = Flight.Mode.WATER
	p.flight.altitude = -40.0
	p.flight.ground = -200.0
	p.flight.basis = Basis.IDENTITY
	p.flight.vel = Vector3(0, 0, -50)
	for u in p.war.units.duplicate(): p.war.drop(u)
	p.war.locals_hostile = true
	var d := p.frame.dir_to_planet(Vector3(0, p.frame.radius - 40.0, -700))
	var sub := p.war.add("submarine", Unit.Team.LOCALS, [float(d.x), float(d.y), float(d.z)], Vector3.FORWARD, Color.GRAY, Color.RED)
	p.war.mark = sub
	p.war.lock = 1.0
	p.aim = Vector3.FORWARD
	p.war.hurt_unit(sub, 500.0, Unit.Team.YOU)
	ok(sub.hp == 140.0, "guns and bombs do nothing to a submarine")
	p.war.missiles_left = 2.0
	p.war.torpedoes_left = 2.0
	p.war.fire_missile()
	ok(p.war.missiles_left == 2.0 and p.war.torpedoes_left == 1.0, "Shift under water uses a torpedo, not a missile")
	var plane := p.war.add("fighter", Unit.Team.LOCALS, [float(d.x), float(d.y), float(d.z)], Vector3.FORWARD, Color.GRAY, Color.RED)
	plane.pos = Vector3(0, 300, -500)
	p.war.mark = plane
	p.war._step_mark(0.1)
	ok(p.war.mark != plane, "planes cannot be locked from under water")
	p.war.drop(plane)
	var tank := p.war.add("tank", Unit.Team.LOCALS, [float(d.x), float(d.y), float(d.z)], Vector3.FORWARD, Color.GRAY, Color.RED)
	tank.height = 60.0
	ok(p.war.out_of_reach(tank) and not p.war.out_of_reach(sub), "nor tanks up on land, but submarines can")
	p.war.drop(tank)
	var secs := 0.0
	while sub.alive and sub.hp >= 140.0 and secs < 12.0:
		secs += 1.0 / 60.0
		p.war.clock += 1.0 / 60.0
		p.war._step_missiles(1.0 / 60.0, Vector3.ZERO)
	ok(not sub.alive or sub.hp <= 0.0, "a torpedo reaches a submarine 700 m away in %.1f s and leaves it %.0f of 140" % [secs, sub.hp])
	print("FAIL" if fails else "PASS")
	quit(fails)
