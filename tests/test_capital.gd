extends "res://tests/test_campaign.gd"
## The great ship: generators, hatches, core, escape. Run: TEST=test_capital tools/battles.sh

func _bring(p: Player, b: Capital, at: Vector3, speed: float) -> void:
	for i in 4: # settle: moving the planet turns the ship a little
		b.campaign.update(0.0)
		var w := b.position + b.basis * at
		p.frame.advance(w.x, w.z, 0.0)
		p.flight.altitude = w.y
	b.campaign.update(0.0)
	p.flight.altitude = (b.position + b.basis * at).y
	p.flight.basis = Basis.looking_at((-b.basis.z).slide(Vector3.UP).normalized())
	p.flight.vel = -p.flight.basis.z * speed
	p.flight.mode = Flight.Mode.FLY
	var h := p.flight.altitude
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, h)

func _initialize() -> void:
	await process_frame
	var ends := 0
	for z in range(-550, 540, 10): ends += int(not Capital.in_hull(Vector3(0, 0, z)) or Capital.tunnel(z) + 4.0 > minf(Capital.section(z).y, -Capital.section(z).z) + 2.0)
	ok(ends == 0, "the tunnel fits inside the hull all the way (%d bad places)" % ends)
	var w: Array = await _world(7, 60.0, true)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var s: Campaign.Site = null
	for x in c.sites: if x.kind == "capital": s = x
	ok(s != null, "the great ship has a place, %.0f m up" % (s.height if s else 0.0))
	_go(p, c, s, 4000.0)
	p.flight.altitude = s.height
	_fly(p, 1.0)
	var b: Capital = s.boss
	ok(b != null and b._left() == 4 and b.core.safe and b.open == 0.0, "it wakes with %d generators and shut hatches" % b._left())
	p.war.hurt_unit(b.core, 50.0, 0)
	ok(b.core.hp == float(b.core.spec.hp), "the core cannot be hurt through the hull")
	_bring(p, b, Vector3(26, 0, 640), 120.0)
	_fly(p, 1.6)
	ok(p.flight.mode == Flight.Mode.WRECKED, "flying at the shut hatch: %s" % p.flight.wreck_reason)
	p.rewind()
	_fly(p, 3.0)
	b = s.boss
	ok(b != null and s.raiders.size() == 15 and b.core in p.war.units, "going back in time leaves the ship whole, with %d parts" % s.raiders.size())
	for g in b.gens: p.war.hurt_unit(g, 999.0, 0)
	_bring(p, b, Vector3(26, 0, 1100), 120.0)
	_fly(p, 3.2)
	ok(b.open == 1.0, "all generators down: %s" % c.said)
	p.guns.firing = true
	var was_in := false
	var low := 1e9
	for i in 620:
		p.guns.firing = true
		_fly(p, 1.0 / 60.0)
		was_in = was_in or b.you_inside
		if b.core.alive: low = b.core.hp
	ok(was_in and p.flight.mode != Flight.Mode.WRECKED, "flew right through the ship %s (at %s)" % [p.flight.wreck_reason, b.local(p.war.me()).round()])
	ok(not b.core.alive, "and shot the core on the way (%.0f left)" % low)
	p.guns.firing = false
	if b.core.alive: p.war.hurt_unit(b.core, 999.0, 0)
	_fly(p, 14.0)
	ok(b.dead and s.state != "busy" and s.state != "new", "it blew up: %s" % c.said)
	_fly(p, 30.0)
	ok(p.flight.vel.is_finite() and c.goal() != s, "the wreck falls and the marker moves on")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
