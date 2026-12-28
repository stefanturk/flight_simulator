extends "res://tests/test_campaign.gd"
## The old machine: rings, seals, beams, eye. Run: TEST=test_warden tools/battles.sh

func _initialize() -> void:
	await process_frame
	Galaxy.make()
	var p := Player.new()
	p.frame = PlanetFrame.new()
	p.frame.radius = 40000.0
	var land := W.FlatGround.new()
	land.level = 100.0
	p.terrain = land
	p.ocean = W.CalmSea.new()
	p.cam = Camera3D.new()
	p.flight.altitude = 1200.0
	for n: Node in [land, p.cam, p]: root.add_child(n)
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 1200.0)
	var c := Campaign.new()
	root.add_child(c)
	c.warden = true
	c.setup(p, 4242)
	p.war.locals_hostile = true
	await c.find_sites()
	p.campaign = c
	ok(c.sites.size() == 1 and c.sites[0].kind == "warden", "nobody else lives there")
	var s := c.sites[0]
	_go(p, c, s, 5000.0)
	_fly(p, 1.0)
	var b: Warden = s.boss
	ok(b != null and b.unbroken() == 6 and b.eye.safe, "it wakes with six seals and a shut eye: %s" % c.said)
	# the rings never touch each other or the eye: each sits inside the next
	ok(Warden.RINGS[1][1] + 50.0 < Warden.RINGS[0][0] and Warden.RINGS[2][1] + 50.0 < Warden.RINGS[1][0] and Warden.RINGS[2][0] > Warden.EYE + 60.0, "the rings and seals clear each other")
	# drawn where solid
	var wrong := 0
	var n := 0
	for i in 3:
		for m: MeshInstance3D in b._parts[i]:
			var v: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for j in range(0, v.size(), 61):
				n += 1
				if not b.touches(m.transform * v[j], 6.0): wrong += 1
	ok(wrong < n * 0.01, "stone drawn where it is solid: %d of %d wrong" % [wrong, n])
	var far := 0.0
	for k in 6: far = maxf(far, b.local(b.seals[k].pos).distance_to(Warden.seal_at(k, b.now())))
	ok(far < 4.0, "seals ride on the rings (%.1f m off)" % far)
	# a seal can be hit from outside its ring
	var u := b.seals[0]
	var out := (u.pos - b.position).normalized()
	ok(p.war.hits(u.pos + out * 90.0, u.pos + out * 10.0, 0, 50.0) and u.hp < 110.0, "rounds reach a seal (%.0f left)" % u.hp)
	ok(p.war.hits(b.position + out * 200.0, b.position + out * 60.0, 0, 50.0) and b.eye.hp == b.eye.spec.hp, "the shut eye feels nothing")
	# beams
	_fly(p, 5.0)
	ok(b.heat(0) == 1.0 and b.heat(1) == 1.0 and b.heat(2) == 0.0, "two beams sweep")
	ok(b.burns(Warden.ray(0, b.now()) * 1500.0) and not b.burns(Warden.ray(0, b.now()) * 1500.0 + Vector3(0, 60, 0)), "in the beam burns, beside it does not")
	var worst := 0.0
	for k in Warden.BEAMS:
		for t in range(0, 400): worst = maxf(worst, Warden.ray(k, t).angle_to(Warden.ray(k, t + 1.0)))
	ok(worst < 0.16, "no beam turns faster than %.2f radians a second" % worst)
	p.hull = 100.0
	p.flight.mode = Flight.Mode.FLY
	b._burn = 0.0
	for i in 4:
		c.update(0.0)
		var at := b.position + b.basis * Warden.ray(0, b.now()) * 1500.0
		p.frame.advance(at.x, at.z, 0.0)
		p.flight.altitude = at.y
	c.update(1.0 / 60.0)
	ok(p.hull < 70.0 and p.hull > 0.0, "a beam costs a third of the hull (%.0f left)" % p.hull)
	c.update(1.0 / 60.0)
	ok(p.hull > 60.0, "and not twice at once")
	_go(p, c, s, 2600.0)
	p.flight.altitude = 1500.0
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 1500.0)
	var most := 0
	for i in 600:
		_fly(p, 1.0 / 60.0)
		if p.flight.mode == Flight.Mode.WRECKED: break
		most = maxi(most, p.war.missiles.size())
	ok(most >= 1, "it launches missiles (%d at once)" % most)
	# into a ring, and back
	p.flight.mode = Flight.Mode.FLY
	if p.wreck: p._clear_wreck()
	_go(p, c, s, 5000.0)
	p._history.clear()
	_fly(p, 3.0)
	var clock := p.war.clock
	for k in 2: p.war.hurt_unit(b.seals[k + 2], 999.0, 0)
	_fly(p, 4.5)
	ok(b.unbroken() == 4 and b.heat(2) == 1.0 and b.heat(3) == 0.0, "two seals gone, a third beam burns")
	p.rewind()
	_fly(p, 1.7)
	ok(s.boss == b and b.unbroken() == 6 and b.heat(2) == 0.0 and p.war.clock < clock + 2.0, "going back in time mends them (%d seals)" % b.unbroken())
	for i in 4:
		c.update(0.0)
		var at := b.position + b.basis * Warden.lie(0, b.now()) * Vector3(0, 610, 0)
		p.frame.advance(at.x, at.z, 0.0)
		p.flight.altitude = at.y
	c.update(1.0 / 60.0)
	ok(p.flight.mode == Flight.Mode.WRECKED, "into a ring: %s" % p.flight.wreck_reason)
	_fly(p, 0.6)
	p.rewind()
	_fly(p, 1.7)
	ok(p.flight.mode == Flight.Mode.FLY and s.boss == b, "and back")
	for x in b.seals: p.war.hurt_unit(x, 999.0, 0)
	_go(p, c, s, 2000.0)
	p.flight.altitude = 1000.0
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 1000.0)
	_fly(p, 0.2)
	ok(not b.eye.safe and s.state == "busy", "all seals broken: %s" % c.said)
	var shots := 0
	ok(b.heat(4) < 1.0 and b.heat(3) < 1.0 and b.heat(4) > 0.0, "new beams warn first")
	for i in 270:
		_fly(p, 1.0 / 60.0)
		shots = maxi(shots, p.war.rounds.size())
	ok(shots >= 8, "the open eye throws light at you (%d at once)" % shots)
	p.war.hurt_unit(b.eye, 9999.0, 0)
	_go(p, c, s, 5000.0)
	_fly(p, 2.0)
	ok(b.fade > 1.5 and not b.dead, "it comes apart: %s" % c.said)
	_fly(p, 10.0)
	ok(b.dead and s.state == "won", "and is quiet: %s" % c.said)
	_fly(p, 2.0)
	ok(p.flight.vel.is_finite(), "life goes on")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
