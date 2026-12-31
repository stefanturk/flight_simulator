extends "res://tests/test_campaign.gd"
## The giants in orbit, liners, and the high harbour. Run: TEST=test_orbit tools/battles.sh

func _orbit(p: Player, what: String) -> Orbit:
	if p.orbit: p.orbit.free()
	Orbit.forced = what
	var o := Orbit.new()
	root.add_child(o)
	o.setup(p)
	p.orbit = o
	return o

func _initialize() -> void:
	await process_frame
	seed(4)
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.war.locals_hostile = false
	for kind: String in ["wheel", "carrier", "mirror"]:
		var o := _orbit(p, kind)
		ok(o.body.pieces.size() >= 2 and o.ring.h > 3000.0, "%s: %d pieces, %.0f m across, %.0f m up" % [kind, o.body.pieces.size(), o.body.reach * 2.0, o.ring.h])
		# what you see is what you hit, and what blocks the view
		var rng := RandomNumberGenerator.new()
		rng.seed = 2
		o.where = o.ring.place(p.frame, p.war.clock)
		var wrong := 0
		var hits := 0
		for i in 300:
			var a := o.where.origin + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized() * 1600.0
			var b := o.where.origin + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 700.0
			var real := 0
			var n := int(a.distance_to(b) / 3.0)
			for k in n: real += int(o.body.at(o.where, a.lerp(b, k / float(n))) != null)
			var says := o.cut(a, b)
			hits += int(says)
			if says and real == 0 or not says and real > 6: wrong += 1
		ok(hits > 40 and wrong <= 3, "  %d of 300 lines are blocked, %d judged wrongly" % [hits, wrong])
		p.autopilot = func(x: Player) -> void: x.flight.vel = -o.where.basis.z * o.ring.speed; x.flight.basis = Basis.looking_at(-o.where.basis.z); x.flight.altitude = o.ring.h + 900.0
		o.bring(Vector3(300, 900, 200), 60.0)
		_fly(p, 0.5)
		ok(o.awake and o.left() >= 6 and c.trouble() == "orbit", "  wakes: %s" % c.said)
		var u: Unit = o._units.filter(func(x: Unit) -> bool: return x.kind == o.aim())[0]
		var on := o._units.filter(func(x: Unit) -> bool: return Orbit.PART.has(x.kind) and x.position.distance_to(o.where.origin) < o.body.reach + 60.0).size()
		ok(on == o.left() and u.visible, "  its parts sit on it")
		var deep := o._units.filter(func(x: Unit) -> bool: return Orbit.PART.has(x.kind) and o.stops(x.pos + (o.where.basis.y if false else x.rot.y) * (float(x.spec.r) + 1.0))).size()
		ok(deep == 0, "  and every one can be hit (%d buried)" % deep)
		var before := Galaxy.salvage
		_fly(p, 1.0)
		var shot := p.war.snapshot()
		for go in 2:
			for x: Unit in o._units.duplicate(): if o.up(x) and Orbit.PART.has(x.kind): p.war.hurt_unit(x, 9999.0, 0)
			_fly(p, 0.1)
		ok(o.broke_at >= 0.0 and not o.whole() and c.trouble() != "orbit", "  without them it breaks: %s" % c.said)
		p.war.restore(shot)
		_fly(p, 0.05)
		ok(o.whole() and o.left() >= 6, "  going back in time puts it together again")
		for go in 2:
			for x: Unit in o._units.duplicate(): if o.up(x) and Orbit.PART.has(x.kind): p.war.hurt_unit(x, 9999.0, 0)
			_fly(p, 0.1)
		p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, o.ring.h + 2500.0)
		p.flight.altitude += 1500.0
		_fly(p, 20.0)
		var y := (o.where * o.body.pieces[0].node.position).y
		ok(y < o.ring.h - 100.0 and Galaxy.salvage >= before + Orbit.PAY[kind], "  it falls (%.0f m up now) and pays %d" % [y, Galaxy.salvage - before])
		_fly(p, 60.0)
		ok(o.body.pieces.all(func(x: Orbital.Piece) -> bool: return not x.node.visible), "  and reaches the ground")
		ok(Galaxy.razed[Galaxy.here].has(Orbit.NUMBER), "  and stays down for a while")
		for x: Unit in p.war.units.duplicate(): p.war.drop(x)
	# ---- the harbour
	var o := _orbit(p, "lanes")
	ok(o.boats.size() == 7 or o.boats.size() == 4, "%d ships and a harbour" % (o.boats.size() - 1))
	p.autopilot = func(x: Player) -> void: x.flight.vel = Vector3.ZERO; x.flight.braking = true; x.flight.slower = true; x.flight.throttle = 0.0
	o.update(0.0)
	o.bring(Vector3(0, 60, 520), 60.0, true)
	p.hull = 40.0
	p.flight.hover = true
	p.flight.hovering = true
	for i in 120: p.step(1.0 / 60.0)
	print("ok    now: trouble '%s', near %s, hovering %s, parked %s, %.0f m from it, mode %d %s" % [c.trouble(), o.near, p.flight.hovering, p.parked, o.harbour.where.origin.distance_to(p.war.me()), p.flight.mode, p.flight.wreck_reason])
	ok(o.trading and p.shop.site == o.site and p.shop.offers.size() > 15, "stopped beside the harbour: %d things for sale" % p.shop.offers.size())
	ok(p.hull > 45.0, "and it mends the plane")
	var b := o.boats[0]
	for i in 3: p.frame.advance(b.where.origin.x, b.where.origin.z, 0.0); o.update(0.0) # go where it is
	ok(o.stops(b.where.origin, Unit.Team.YOU) and p.law.wanted, "shooting at a liner brings the police")
	var n := 0
	while b.dead < 0.0 and n < 500:
		n += 1
		o.stops(b.where.origin, Unit.Team.YOU, 6.0)
	ok(n > 20 and n < 120, "it takes %d rounds to blow up" % n)
	var at := p.war.clock
	p.war.clock = at + 4.0
	o.update(0.016)
	ok(b.node.visible and not o.stops(b.where.origin, Unit.Team.YOU, 6.0), "it burns and sinks")
	p.war.clock = at + 12.0
	o.update(0.016)
	ok(not b.node.visible, "and is gone")
	p.war.clock = at - 1.0
	o.update(0.016)
	ok(b.dead < 0.0 and b.node.visible, "going back in time brings it back")
	var h := o.harbour
	for i in 200: o.stops(h.where.origin, Unit.Team.YOU, 6.0)
	ok(h.dead < 0.0, "the harbour stands")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
