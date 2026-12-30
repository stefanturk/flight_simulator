extends "res://tests/test_campaign.gd"
## The world that is one city, and trees that grow on roofs. Without graphics.

func _initialize() -> void:
	_city.call_deferred()


func _city() -> void:
	Galaxy.make()
	Galaxy.upgrades = {}
	seed(5)
	Galaxy.here = Metro.STAR
	var w: Array = await _world(Galaxy.now().seed_, Metro.HIGH, false, Galaxy.now().radius)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.sites.clear()
	await c.find_sites()
	p.war.locals_hostile = false
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base")
	ok(towns.size() >= 2 and towns.all(func(s: Campaign.Site) -> bool: return s.form == "district"), "%d districts" % towns.size())
	ok(towns.filter(func(s: Campaign.Site) -> bool: return s.capital).size() == 1, "one of them the capital")
	var m := Metro.new()
	c.metro = m
	root.add_child(m)
	var t0 := Time.get_ticks_msec()
	m.fill(c, [])
	print("      built in %d ms: %d buildings, %d parks, %d bays" % [Time.get_ticks_msec() - t0, m.town.solids.size(), m.parks, m.bays])
	ok(m.town.solids.size() > 3000 and m.parks > 200 and m.bays > 50, "towers, parks and water all the way round")
	var bad := 0
	for i in 400:
		var d := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		var q := Metro.where(d)
		if Metro.dir(int(q.x), q.y, q.z).distance_to(d) > 0.0001: bad += 1
	ok(bad == 0, "every place knows its block")
	bad = 0
	for s: Campaign.Site in towns: # nothing stands on a runway or in the way in
		var ax := c._axes(s)
		for z in range(-900, 901, 20):
			for x: float in [-28.0, 0.0, 28.0]:
				if m.at((ax * Vector3(x, m.r + 25.0 + maxf(absf(z) - 400.0, 0.0) * 0.15, z)), 3.0) >= 0: bad += 1
	ok(bad == 0, "the runways and the ways in are clear (%d in the way)" % bad)
	_go(p, c, towns[0], 0.0)
	c.update(0.0)
	var o: Array = []
	var k := -1
	var here := m.transform.affine_inverse() * p.war.me()
	for i in m.town.solids.size():
		var x: Array = m.town.solids[i]
		if float(x[3]) > 200.0 and (k < 0 or (x[8] as Transform3D).origin.distance_to(here) < (o[8] as Transform3D).origin.distance_to(here)):
			k = i
			o = x
	var up := Campaign.up_of(o)
	var mid := (o[8] as Transform3D).origin + up * float(o[3]) * 0.4
	var out := up.cross(Vector3(0.3, 0.9, 0.2)).normalized() * (float(o[2]) + 25.0)
	ok(m.at(mid, 0.0) == k and m.at(mid + out * 1.6, 0.0) != k, "a tower is solid, and the air beside it is not that tower")
	ok(c.hides(m.transform * (mid + out), m.transform * (mid - out)), "nobody sees through it")
	ok(c.roof(m.transform * (mid + out)) >= float(o[3]) - 1.0, "planes know how high it is")
	var n := 0
	while float(o[5]) < 0.0 and n < 200:
		n += 1
		c.struck(m.transform * (mid + out), m.transform * mid, 40.0, Unit.Team.YOU)
	ok(float(o[5]) >= 0.0, "it comes down after %d hits" % n)
	ok(m.at(mid, 0.0) < 0, "and then you can fly where it stood")
	var clock := p.war.clock
	p.war.clock = clock + 2.0
	c.update(0.016)
	var now := (m.town.falling[-1][1] as Node3D).position
	ok((now - (o[8] as Transform3D).origin).dot(up) < -1.0, "it falls towards the middle of the world")
	p.war.clock = clock - 1.0
	c.update(0.016)
	ok(float(o[5]) < 0.0 and m.at(mid, 0.0) == k, "going back in time stands it up again")
	ok(m.around(mid, 200.0).size() > 0, "fire finds its neighbours")
	p.war.clock = clock + 5.0
	# the flying cars
	var gone := 0
	for i in range(0, 1500, 50):
		var car := m.transform * m.flyer(i)
		var up_ := (m.transform.basis * m.flyer(i)).normalized()
		if c.struck(car + up_ * 3.0, car - up_ * 3.0, 1.0, Unit.Team.YOU) and m._lost.has(i): gone += 1
	ok(gone >= 27, "%d of 30 flying cars blow up when shot" % gone)
	t0 = Time.get_ticks_usec()
	for i in 1000: m.flyer_hit(mid + out * 2.0, mid + out * 2.2, 6.5)
	print("      looking for one takes %.3f ms" % ((Time.get_ticks_usec() - t0) / 1e6))
	p.flight.mode = Flight.Mode.FLY
	m.bump(p.flight, m.transform * mid)
	ok(p.flight.mode == Flight.Mode.WRECKED, "flying into it ends badly")
	_land(p, c, towns[0])
	towns[0].state = "friend"
	p.shop.update(p)
	ok(p.shop.site == towns[0], "you can land and shop")
	# green towns
	Galaxy.here = Culture.GREEN[1]
	w = await _world(Galaxy.now().seed_, 60.0)
	c = w[1]
	for s in c.sites:
		if s.kind != "base": continue
		_go(w[0], c, s, 0.0)
		c.update(0.0)
		ok(s.green != null and s.greens.size() > 20, "trees grow on %d buildings of %s" % [s.greens.size(), s.title])
		var i: int = s.greens.keys()[0]
		var tree: int = s.greens[i][0]
		var back := (w[0] as Player).war.clock
		c.fell(s, i, Unit.Team.YOU)
		var seen := DisplayServer.get_name() != "headless" # without graphics nobody remembers where the trees are
		if seen: ok(s.green.get_instance_transform(tree).basis.get_scale().x < 0.01, "they go when the building falls")
		(w[0] as Player).war.clock = back - 1.0
		c._step_falling(s, 0.016)
		ok(float(s.solids[i][5]) < 0.0, "going back in time stands the building up")
		if seen: ok(s.green.get_instance_transform(tree).origin.distance_to((s.green_at[tree] as Transform3D).origin) < 0.01 and s.green.get_instance_transform(tree).basis.get_scale().x > 1.0, "with its trees")
		break
	print("PASS" if fails == 0 else "FAIL")
	quit(fails)
