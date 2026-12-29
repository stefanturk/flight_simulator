extends "res://tests/test_campaign.gd"
## What hangs over a downtown: bridges, gardens, flying cars, and the space lift. Without graphics.

func _initialize() -> void:
	_high.call_deferred()


func _high() -> void:
	Galaxy.make()
	Galaxy.here = 18
	Galaxy.upgrades = {}
	Galaxy.salvage = 500
	seed(5)
	var w: Array = await _world(Galaxy.now().seed_, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.sites.clear()
	c.cities = 1
	await c.find_sites()
	p.skyway = Skyway.new()
	root.add_child(p.skyway)
	await p.skyway.setup(c)
	p.war.locals_hostile = false
	var cities := c.sites.filter(func(s: Campaign.Site) -> bool: return s.city)
	ok(not cities.is_empty(), "%d cities" % cities.size())
	var s: Campaign.Site = cities[0]
	_go(p, c, s, 1500.0)
	_fly(p, 0.2)
	ok(s.bridges.size() >= 3 and s.isles.size() == 3, "%d bridges, %d gardens" % [s.bridges.size(), s.isles.size()])
	var x: Dictionary = s.bridges[0]
	var mid: Vector3 = ((x.a as Vector3) + (x.b as Vector3)) * 0.5
	ok(not HighCity.on_bridge(s, mid, mid + Vector3(0, 0.1, 0), 2.0).is_empty(), "a bridge is solid")
	ok(HighCity.on_bridge(s, mid - Vector3(0, 22, 0), mid - Vector3(0, 21.9, 0), 2.0).is_empty(), "with room to fly under it")
	ok(HighCity.in_isle(s, (s.isles[0][0] as Vector3) - Vector3(0, 10, 0), 0.0) and not HighCity.in_isle(s, (s.isles[0][0] as Vector3) - Vector3(0, 90, 0), 0.0), "a garden is solid, the air below it is not")
	# shoot a bridge down
	var before := p.war.clock
	var t := s.node.transform
	var money := Galaxy.salvage
	var n := 0
	while x.fell < 0.0 and n < 40:
		n += 1
		c.struck(t * (mid + Vector3(0, 25, 0)), t * (mid - Vector3(0, 2, 0)), 20.0, Unit.Team.YOU)
	ok(x.fell >= 0.0 and Galaxy.salvage == money - Law.FINE.bridge, "it falls after %d hits and costs %d" % [n, money - Galaxy.salvage])
	_fly(p, 1.0)
	p.war.clock = before - 0.5
	c.update(0.0)
	ok(x.fell < 0.0 and (x.node as Node3D).visible, "going back in time puts it up again")
	p.war.clock = before + 5.0
	p.law = Law.new()
	c.fell(s, s.solids.find(x.one), Unit.Team.RAIDERS)
	c.update(0.0)
	ok(x.fell >= 0.0, "it falls with its tower")
	# a flying car
	var i := 0
	var q := c.downtown.flyer(s, i)
	ok(c.downtown.flyer_hit(s, q - Vector3(3, 0, 0), q + Vector3(3, 0, 0), 5.0) >= 0, "a shot can hit a flying car")
	money = Galaxy.salvage
	c._lose_flyer(s, i)
	ok(s.lost.has(i) and Galaxy.salvage == money - Law.FINE.flyer, "which costs %d" % (money - Galaxy.salvage))
	# the lift
	Galaxy.taken = {}
	p.lift = SpaceLift.new()
	root.add_child(p.lift)
	p.lift.setup(p, s)
	p.lift.update(0.1, p)
	var foot := p.lift.position
	ok(foot.is_finite() and absf(p.lift.basis.determinant() - 1.0) < 0.01, "the lift stands %.1f km away" % (foot.length() / 1000.0))
	p.frame.advance(foot.x + 80.0, foot.z, 0.0)
	money = Galaxy.salvage
	p.flight.mode = Flight.Mode.FLY
	p.flight.vel = Vector3(0, 200, 0)
	for k in 5:
		p.flight.altitude = SpaceLift.HIGH + s.height - 200.0 + k * 100.0
		p.lift.update(0.1, p)
	ok(p.lift.reached and Galaxy.salvage == money + SpaceLift.PAY and p.flight.mode == Flight.Mode.FLY, "flying through its ring pays %d" % (Galaxy.salvage - money))
	print("FAIL" if fails else "PASS")
	quit(fails)
