extends "res://tests/test_campaign.gd"
## Towns in the clouds, on peaks and under the sea, cable cars, and nine ways of building. Without graphics.

func _initialize() -> void:
	_places.call_deferred()


func _places() -> void:
	Galaxy.make()
	seed(5)
	# every way of building makes solid, finite buildings
	var b := Builder.new(9, Color(0.1, 0.7, 0.8))
	var seen := {}
	for n in range(1, 29):
		Galaxy.here = n
		var cu := Culture.new(b, Galaxy.stars[n])
		seen[cu.style] = true
		if cu.style == "old": continue
		for size: String in ["house", "flats", "tower"]:
			var rng := RandomNumberGenerator.new()
			rng.seed = n
			var k := cu.building(size, rng)
			var box: AABB = (k[0] as ArrayMesh).get_aabb()
			var tris: int = (k[0] as ArrayMesh).surface_get_array_len(0) / 3
			if not (box.size.is_finite() and box.end.y > float(k[2]) * 0.8 and tris < 3000 and float(k[1]) < 20.0): ok(false, "%s %s: %s, %d triangles" % [cu.style, size, box, tris])
	ok(seen.size() == 9, "%d ways of building" % seen.size())
	for n in range(1, 28):
		if n in [7, 25]: continue
		if not (n in Culture.CLOUD or n in Culture.SUNKEN or n in Culture.PEAK): ok(false, "world %d has no special town" % n)
	# in the clouds
	Galaxy.here = 16
	Galaxy.upgrades = {}
	var w: Array = await _world(Galaxy.now().seed_, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var old := c.sites.map(func(s: Campaign.Site) -> String: return s.title)
	c.sites.clear()
	c.forms = ["cloud"]
	await c.find_sites()
	var names := c.sites.map(func(s: Campaign.Site) -> String: return s.title)
	ok(names.slice(0, old.size()) == old, "the older towns keep their names and places")
	var s: Campaign.Site = c.sites.filter(func(x: Campaign.Site) -> bool: return x.form == "cloud")[0]
	ok(s.form == "cloud" and s.height > 1400.0, "%s floats %.0f m up" % [s.title, s.height])
	p.war.locals_hostile = false
	_go(p, c, s, 0.0)
	p._bare = 60.0
	p.flight.altitude = s.height + 30.0
	c.update(0.016)
	c.hold(p)
	ok(c.on_deck == s and p.flight.ground == s.height, "its deck is your ground")
	p.flight.altitude = s.height - 30.0
	c.hold(p)
	ok(p.flight.mode == Flight.Mode.WRECKED, p.flight.wreck_reason)
	p._clear_wreck()
	p.flight.mode = Flight.Mode.FLY
	p.flight.altitude = s.height - 300.0
	c.hold(p)
	ok(c.on_deck == null and p.flight.mode == Flight.Mode.FLY and p.flight.ground == 60.0, "with room to fly under it")
	ok(s.solids.size() > 30 and s.guards.all(func(u: Unit) -> bool: return u.spec.move != "land"), "%d buildings, and no tanks up here" % s.solids.size())
	s.state = "friend"
	p.flight.altitude = s.height + 1.0
	c.hold(p)
	p.flight.mode = Flight.Mode.LANDED
	p.flight.vel = Vector3.ZERO
	p.shop.update(p)
	ok(p.shop.site == s, "you can land and shop there")
	# cable cars
	var way := Cableway.new()
	root.add_child(way)
	way.player = p
	way.site = s
	for i in 8:
		way.tops.append(Vector3(350.0 + i * 200.0, 20.0 - i * 60.0, 0))
		if i > 0: way.runs.append(way.runs[-1] + way.tops[i].distance_to(way.tops[i - 1]))
	way.long = way.runs[-1]
	way._build([40.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0, 40.0])
	way.update(0.0)
	p.law = Law.new()
	p.flight.mode = Flight.Mode.FLY
	var ok_all := true
	for k in way._mm.instance_count: if not way.cabin(k).is_finite(): ok_all = false
	var cab := way.transform * (way.cabin(2) - Vector3(0, Cableway.HANG + 1.0, 0))
	way.struck(cab + Vector3(0, 30, 0), cab - Vector3(0, 1, 0))
	ok(ok_all and way.dead.has(2) and p.law.stars() == 1, "%d cable cars; shooting one down is worth a star" % way._mm.instance_count)
	p.war.clock -= 1.0
	p.law.update(0.0, p)
	ok(not way.dead.has(2), "going back in time hangs it up again")
	way.blast(way.transform * way.cabin(3), 40.0)
	ok(way.dead.has(3), "a bomb takes one down too")
	# under the sea
	var w2: Array = await _world(500, -90.0)
	p = w2[0]
	c = w2[1]
	c.sites.clear()
	c.forms = ["sunken"]
	await c.find_sites()
	s = c.sites[-1]
	ok(s.form == "sunken" and s.height < -45.0, "%s lies %.0f m deep" % [s.title, -s.height])
	p.war.locals_hostile = false
	for i in 3: _go(p, c, s, 0.0) # closer each time, on a round world
	p.flight.mode = Flight.Mode.WATER
	p.flight.altitude = -30.0
	p.flight.vel = Vector3(0, 0, -5)
	s.state = "friend"
	c.update(0.016)
	ok(p.law.sunken and c.docked == s, "stop over the great dome and you are docked")
	p.flight.vel = Vector3.ZERO
	p.shop.update(p)
	ok(p.shop.site == s, "and can shop")
	p.flight.faster = true
	c.update(0.016)
	ok(c.docked == null, "Shift leaves")
	p.flight.faster = false
	s.state = "new"
	c._wake(s)
	ok(s.guards.size() == 4 and s.guards.all(func(u: Unit) -> bool: return u.spec.move in ["sea", "deep"]), "boats and submarines guard it")
	c._raid(s)
	ok(s.raiders.all(func(u: Unit) -> bool: return u.spec.move in ["sea", "deep"]), "and raid it")
	print("FAIL" if fails else "PASS")
	quit(fails)
