extends "res://tests/test_campaign.gd"
## One great swarm or up to four growing waves, with tanks on land and boats at sea. Run: TEST=test_raids tools/battles.sh

func _initialize() -> void:
	_raids.call_deferred()


func _clear(p: Player, s: Campaign.Site) -> void:
	for u in s.raiders: if is_instance_valid(u) and u in p.war.units: p.war.drop(u)
	s.raiders.clear()


func _raids() -> void:
	Galaxy.make()
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.war.locals_hostile = false
	var tally := {}
	for i in 400:
		var x := Campaign.Site.new()
		x.title = "Town %d" % i
		var n := c.waves(x)
		tally[n] = tally.get(n, 0) + 1
	ok(tally.size() == 4 and tally.values().min() > 60 and tally.has(1) and tally.has(4), "raids of 1 to 4 waves: %s" % str(tally))
	for of: int in [1, 2, 3, 4]:
		var sum := 0
		for n in of: sum += Campaign.wave_pay(n + 1, of)
		ok(sum >= 80 and sum <= 140, "%d waves pay %d" % [of, sum])
	var s: Campaign.Site = c.sites.filter(func(x: Campaign.Site) -> bool: return x.kind == "base" and x.form == "")[0]
	_go(p, c, s, 2000.0)
	for of: int in [1, 2, 3, 4]:
		_clear(p, s)
		s.waves = of
		s.wave = 0
		s.state = "busy"
		var sizes := []
		var tanks := 0
		var tags := {}
		for n in of:
			_clear(p, s)
			c._raid(s)
			sizes.append(s.raiders.size())
			tanks = s.raiders.filter(func(u: Unit) -> bool: return u.kind == "tank" or u.cargo > 0).size() # some are flown in
			for u in s.raiders: tags[u.tag] = true
		var grows := true
		for i in range(1, sizes.size()): grows = grows and sizes[i] > sizes[i - 1]
		ok(grows and (of > 1 or sizes[0] >= 7) and tanks > 0, "%d waves: %s raiders, %d tanks in the last" % [of, str(sizes), tanks])
		ok(tags.size() == sizes.reduce(func(a: int, b: int) -> int: return a + b), "each has its own number")
	# the tanks drive up to the town
	var t: Unit = s.raiders.filter(func(u: Unit) -> bool: return u.kind == "tank")[0]
	var far := c._apart(t.at, s.dir.map(func(v: float) -> float: return v * p.frame.radius)) / p.frame.radius
	for u in s.raiders: if u.spec.move == "land": u.ground = 20.0
	for i in 60 * 20:
		for u in s.raiders: if u.alive and u.spec.move == "land": p.war._think_land(u, 1.0 / 60.0); u.leave(p.frame, p.frame.basis().transposed(), 1.0 / 60.0)
	var now := c._apart(t.at, s.dir.map(func(v: float) -> float: return v * p.frame.radius)) / p.frame.radius
	ok(now < far - 100.0, "a tank comes closer in 20 s: %.0f to %.0f m" % [far, now])
	# a tank that would stand in the sea
	t.ground = -5.0
	c._dry(s)
	ok(t.at == t.home and is_nan(t.ground), "a tank in the sea starts at the edge of town")
	t.ground = -5.0
	c._dry(s)
	ok(not t in s.raiders, "and if that is wet too it does not come")
	# at sea
	_clear(p, s)
	s.wave = 0
	s.waves = 1
	s.form = "turtle"
	c._raid(s)
	var boats := s.raiders.filter(func(u: Unit) -> bool: return u.spec.move in ["sea", "deep"]).size()
	ok(boats > 1 and boats < s.raiders.size() and not s.raiders.any(func(u: Unit) -> bool: return u.kind == "tank"), "a town at sea: %d boats and submarines of %d" % [boats, s.raiders.size()])
	_clear(p, s)
	s.wave = 0
	s.form = "cloud"
	c._raid(s)
	ok(s.raiders.all(func(u: Unit) -> bool: return u.spec.move == "air"), "a town in the clouds: planes only")
	print("FAIL" if fails else "PASS")
	quit(fails)
