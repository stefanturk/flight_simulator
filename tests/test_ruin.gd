extends "res://tests/test_campaign.gd"
## Buildings: shots wear them down, they fall once, and going back in time puts them up again. Also every gun has its own look.

func _initialize() -> void:
	var bad := 0
	var looks := {}
	for f: String in Gear.FAMILIES:
		var g: Dictionary = Gear.FAMILIES[f].duplicate()
		g.family = f
		g.name = "Plain X"
		var l := Gear.look(g)
		if looks.has(l.sound): bad += 1; print("FAIL same sound ", f)
		looks[l.sound] = true
		g.name = "Quiet X"
		if Gear.look(g).sound != "gun_quiet" or Gear.look(g).flash > 0.0: bad += 1; print("FAIL quiet ", f)
		for s: String in [l.sound, "gun_quiet"]:
			if not ResourceLoader.exists("res://assets/sounds/%s.wav" % s): bad += 1; print("FAIL no sound ", s)
	for i in 40:
		var l := Gear.look(Gear.weapon(i * 77 + 3))
		if l.wide <= 0.0 or l.pitch <= 0.3: bad += 1; print("FAIL look ", i)
	ok(bad == 0, "every kind of gun has its own look and sound")
	_ruin.call_deferred()


func _ruin() -> void:
	var w: Array = await _world(7, 40.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var s: Campaign.Site = c.sites[0]
	_go(p, c, s, 1500.0)
	_fly(p, 0.2)
	ok(s.solids.size() > 8, "the town has buildings (%d)" % s.solids.size())
	var o: Array = s.solids[0]
	var at := func(y: float) -> Vector3: return s.node.transform * Vector3(o[0], y, o[1])
	var side := s.node.basis.x * 60.0
	var shoot := func(team: int) -> bool: return c.struck(at.call(6.0) - side, at.call(6.0) + side, 20.0, team)
	ok(not shoot.call(Unit.Team.LOCALS), "the town's own shots pass")
	ok(not c.struck(at.call(o[3] + 30.0) - side, at.call(o[3] + 30.0) + side, 20.0, Unit.Team.YOU), "a shot over the roof misses")
	var n := 0
	while o[5] < 0.0 and n < 60:
		shoot.call(Unit.Team.YOU)
		n += 1
	ok(n > 2 and n < 40 and s.falling.size() == 1, "it falls after %d hits" % n)
	var before := p.war.clock
	_fly(p, 5.0)
	ok(p.war.clock > before + 4.0 and not s.falling[0][1].visible and s.falling[0][3].visible, "only rubble is left")
	ok(not shoot.call(Unit.Team.RAIDERS) or s.solids.any(func(x: Array) -> bool: return x[4] < Campaign._tough(x[2], x[3])), "shots pass where it stood")
	p.war.clock = before - 1.0
	c.update(0.0)
	ok(s.falling.is_empty() and o[5] < 0.0 and o[4] > 0.0, "going back in time puts it up again")
	for i in 4: c.fell(s, i + 1, Unit.Team.YOU)
	ok(p.war.locals_hostile, "a town turns on whoever flattens it")
	print("FAIL" if fails else "PASS")
	quit()
