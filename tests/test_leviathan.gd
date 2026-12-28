extends "res://tests/test_campaign.gd"
## The great serpent: its path, its sacs, its death. Run: TEST=test_leviathan tools/battles.sh

func _initialize() -> void:
	await process_frame
	Galaxy.make()
	var with := Galaxy.stars.filter(func(s: Galaxy.Star) -> bool: return s.serpent)
	ok(with.size() >= 2, "%d worlds have one: %s" % [with.size(), str(with.map(func(s: Galaxy.Star) -> String: return "%d %s" % [s.number, s.title]))])
	# the drawn path is the solid path: same numbers in the shader
	var code := FileAccess.get_file_as_string("res://src/war/leviathan.gdshader")
	ok(code.contains("q / 900.0") and code.contains("900.0 + 24.0 * sin(a * 11.0)") and code.contains("45.0 + 190.0 * sin(a * 3.0)") and Leviathan.ROUND == 900.0, "shader and game use the same path")
	var jump := Leviathan.path(TAU * 900.0, 1e5).distance_to(Leviathan.path(0.0, 1e5))
	ok(jump < 0.1, "the path closes on itself (%.3f m)" % jump)
	var out := 0
	for q in range(0, 5654, 10): out += int(Leviathan.path(q, 1e5).y > 0.0)
	ok(out > 250 and out < 420, "above water %d%% of the way" % int(out / 5.66))
	var p := Player.new()
	p.frame = PlanetFrame.new()
	var land := W.FlatGround.new()
	land.level = -200.0
	p.terrain = land
	p.ocean = W.CalmSea.new()
	p.cam = Camera3D.new()
	p.flight.altitude = 500.0
	for n: Node in [land, p.cam, p]: root.add_child(n)
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 500.0)
	var c := Campaign.new()
	root.add_child(c)
	c.serpent = true
	c.setup(p, 7)
	await c.find_sites()
	p.campaign = c
	var s: Campaign.Site = null
	for x in c.sites: if x.kind == "beast": s = x
	ok(s != null, "it has a home in the sea")
	c.sites = [s]
	_go(p, c, s, 2500.0)
	_fly(p, 1.0)
	var b: Leviathan = s.boss
	ok(b != null and b.left() == 6 and s.raiders.size() == 6 and not s.raid_done, "it wakes with %d sacs, and nobody else comes" % b.left())
	_fly(p, 1.0)
	var worst := 0.0
	var free := 0
	for i in 6:
		var l := b.local(b.sacs[i].pos)
		var near := 1e9
		for q in b.spine: near = minf(near, q.distance_to(l))
		worst = maxf(worst, near)
		if not b.touches(l + (l - b.spine[int(Leviathan.SACS[i] / 10.0)]).normalized() * 10.0, 0.0): free += 1
	ok(worst < 26.0 and free == 6, "sacs ride on the body (%.0f m from its middle) and stick out where you can hit them (%d of 6)" % [worst, free])
	# a round at a sac bursts it, a round at the body does nothing
	var u := b.sacs[2]
	var off := (b.basis * (b.local(u.pos) - b.spine[19])).normalized()
	ok(p.war.hits(u.pos + off * 60.0, u.pos + off * 2.0, 0, 30.0) and u.hp < 60.0, "rounds reach a sac (%.0f left)" % u.hp)
	var mid := b.position + b.basis * b.spine[22]
	var all := b.sacs.map(func(x: Unit) -> float: return x.hp)
	ok(p.war.hits(mid + Vector3(0, -40, 0), mid, 0, 30.0) and all == b.sacs.map(func(x: Unit) -> float: return x.hp), "and the body shrugs them off")
	p.war.lock = 0.0
	var fired := 0
	p.hull = 1e6
	for i in 900:
		var here := b.position
		p.frame.advance(here.x * 0.02, here.z * 0.02, 0.0)
		_fly(p, 1.0 / 60.0)
		fired = maxi(fired, p.war.rounds.filter(func(r: Array) -> bool: return r[3] == Unit.Team.RAIDERS).size())
	ok(fired >= 5, "it spits at you (%d globes at once)" % fired)
	# into its side
	p.flight.mode = Flight.Mode.FLY
	for i in 4:
		c.update(0.0)
		var m := b.position + b.basis * b.spine[20]
		p.frame.advance(m.x, m.z, 0.0)
		p.flight.altitude = m.y
	c.update(1.0 / 60.0)
	ok(p.flight.mode == Flight.Mode.WRECKED, "flying into it: %s" % p.flight.wreck_reason)
	_fly(p, 0.6) # the game waits a moment before R works
	p.rewind()
	_fly(p, 3.0)
	ok(s.boss != null and p.flight.mode != Flight.Mode.WRECKED, "and back in time (boss %s, state %s, mode %d %s, height %.0f, clock %.1f)" % [s.boss, s.state, p.flight.mode, p.flight.wreck_reason, p.flight.altitude, p.war.clock])
	b = s.boss
	p.flight.altitude = 500.0
	for x in b.sacs: p.war.hurt_unit(x, 999.0, 0)
	_fly(p, 3.0)
	ok(b.fade > 2.0 and not b.dead and s.state == "busy", "all sacs burst: %s" % c.said)
	_fly(p, 12.0)
	ok(b.dead and s.state in ["won", "friend"], "it dies: %s" % c.said)
	_fly(p, 3.0)
	ok(p.flight.vel.is_finite(), "life goes on")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
