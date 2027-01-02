extends "res://tests/test_campaign.gd"
## Wingmen: formation, fighting, coming back. Run: TEST=test_wing tools/battles.sh

func _initialize() -> void:
	await process_frame
	seed(5)
	Galaxy.wing = []
	for i in 4: Galaxy.new_pilot()
	ok(Galaxy.wing.size() == 3 and Galaxy.wing[0].name != Galaxy.wing[1].name, "at most three pilots: %s" % str(Galaxy.wing.map(func(x: Dictionary) -> String: return x.name)))
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var home := c.sites
	c.sites = [] # nobody else about
	_fly(p, 14.0)
	var worst := 0.0
	for u in c.wing: worst = maxf(worst, u.pos.distance_to(p.war.me()) if u else 1e9)
	ok(worst < 125.0, "they join up beside you, the farthest %.0f m away" % worst)
	p.autopilot = func(x: Player) -> void: x.flight.turn = 1.0
	_fly(p, 8.0)
	worst = 0.0
	for u in c.wing: worst = maxf(worst, u.pos.distance_to(p.war.me()))
	ok(worst < 170.0, "and keep up in a hard turn, the farthest %.0f m away" % worst)
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 660.0)
	_fly(p, 5.0)
	var foes: Array[Unit] = []
	for i in 3: foes.append(p.war.add("fighter", Unit.Team.RAIDERS, Unit.spot(p.frame, [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]], -300.0 + i * 300.0, -1500.0, 700.0), Vector3(0, 0, 1), Color.BLACK, Color.RED))
	var first := -1.0
	for i in 60:
		_fly(p, 1.0)
		if first < 0.0 and c._left(foes) < 3: first = i
	var kills := 0
	for x: Dictionary in Galaxy.wing: kills += int(x.kills)
	ok(c._left(foes) < 3 and kills > 0, "you never fire: they down %d of 3, credited %d, first after %.0f s" % [3 - c._left(foes), kills, first])
	ok(not p.war.locals_hostile, "and do not start a war with the locals")
	for u in foes: if is_instance_valid(u): p.war.hurt_unit(u, 999.0, 1)
	_fly(p, 12.0)
	var one := c.wing[0]
	if one.alive and one.falling < 0.0: p.war.hurt_unit(one, 999.0, 2)
	Galaxy.salvage = 100
	_fly(p, 50.0)
	ok(c.wing[0] == one or not is_instance_valid(c.wing[0]), "a lost wingman is not back at once")
	_fly(p, 60.0)
	ok(c.wing[0] != one and c.wing[0].alive and Galaxy.salvage < 100, "a lost wingman comes back, for %d credits" % (100 - Galaxy.salvage))
	p.rewind()
	_fly(p, 6.0)
	ok(c.wing.all(func(u: Unit) -> bool: return is_instance_valid(u) and u in p.war.units and u.alive), "all three are there after going back in time")
	var life := SkyLife.new()
	root.add_child(life)
	life.setup(p.frame, Galaxy.stars[0] if not Galaxy.stars.is_empty() else Galaxy.now())
	p.sky_life = life
	_fly(p, 40.0)
	var seen := life.groups.filter(func(g: SkyLife.Group) -> bool: return g.node.visible and g.height > 60.0 and g.node.position.is_finite())
	var birds := life.groups.filter(func(g: SkyLife.Group) -> bool: return not g.ray)
	ok(seen.size() >= birds.size() - 1 and seen.all(func(g: SkyLife.Group) -> bool: return not g.ray), "%d of %d flocks are in the sky, and no rays" % [seen.size(), birds.size()])
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
