extends "res://tests/test_campaign.gd"
## The nine other great ships: each from waking up to falling down. Run: TEST=test_giants tools/battles.sh

func _still(p: Player, at: Vector3) -> void: # you hang here and look on
	p.autopilot = func(x: Player) -> void:
		x.hull = 100.0
		x.flight.vel = Vector3(0, 0, -1)
		x.flight.altitude = at.y

func _meet(p: Player, c: Campaign, s: Campaign.Site, kind: String) -> Giant:
	if s.boss: c._stand_down(s)
	s.state = "new"
	s.model = kind
	s.height = 1160.0
	c._settle(s, 0.0, RandomNumberGenerator.new())
	_go(p, c, s, 2500.0)
	p.flight.altitude = maxf(s.height + 900.0, 900.0)
	_still(p, Vector3(0, p.flight.altitude, 0))
	_fly(p, 0.5)
	return s.boss as Giant

func _break(p: Player, g: Giant, n: int) -> void:
	for i in g.units.size():
		if g.parts[i][3] != n: continue
		var u := g.units[i]
		p.war.cause = String(u.spec.get("only", "gun"))
		p.war.by_torpedo = u.spec.get("only", "") == "torpedo"
		if g.kind == "lance" and n == 1: u.safe = false
		p.war.hurt_unit(u, 9999.0, 0)
		p.war.by_torpedo = false
		p.war.cause = ""

func _seas() -> Array: return [0]
func _which(n: int) -> bool: return n % 2 == 0

func _initialize() -> void:
	await process_frame
	seed(3)
	for sea: int in _seas():
		var w: Array = await _world(7, -220.0 if sea else 40.0, true)
		var p: Player = w[0]
		var c: Campaign = w[1]
		var s: Campaign.Site = null
		for x in c.sites: if x.kind == "capital": s = x
		c.sites = [s]
		for kind: String in Giant.ALL:
			if sea == 0 and not _which(Giant.ALL.keys().find(kind)): continue
			if kind == "ironclad" or (Giant.ALL[kind].where in ["sea", "deep"]) != (sea == 1): continue
			var g := _meet(p, c, s, kind)
			if g == null:
				ok(false, "%s wakes" % kind)
				continue
			print("  %.1f s" % (Time.get_ticks_msec() / 1000.0))
			print("  -- %s: %d parts in %d stages, %.0f m across" % [s.title, g.units.size(), g.stages, g.body.reach * 2.0])
			ok(g.stage == 0 and g.units.all(func(u: Unit) -> bool: return u.pos.is_finite() and u.pos.distance_to(g.position) < g.body.reach + 160.0), "all of its parts are on it")
			var buried := range(g.units.size()).filter(func(i: int) -> bool: return g.solid(g.units[i].pos + g.units[i].basis.y * float(g.units[i].spec.r) * 1.05) and kind != "sun").map(func(i: int) -> String: return g.parts[i][0])
			ok(buried.is_empty(), "nothing is stuck inside the hull: %s" % [buried])
			var later := range(g.units.size()).filter(func(i: int) -> bool: return int(g.parts[i][3]) > 0)
			ok(later.all(func(i: int) -> bool: return g.units[i].safe), "the later parts are protected")
			var was := g.position - p.war.me()
			_fly(p, 3.0)
			var gone := (g.position - p.war.me()).distance_to(was)
			ok(absf(gone - float(g.spec.speed) * 3.0) < float(g.spec.speed) + 6.0, "it moves: %.0f m in 3 s" % gone)
			if g.spec.has("nest"):
				_fly(p, 16.0)
				ok(g._brood.size() > 0, "it launches: %s" % [g._brood.map(func(u: Unit) -> String: return u.kind)])
			for n in g.stages:
				ok(g.stage == n and not g.dead, "stage %d" % n)
				_break(p, g, n)
				_fly(p, 0.5)
			if kind == "anvil":
				_fly(p, 3.0)
				ok(g.fuse < 0.0, "it waits until somebody lands")
				g.bring(Vector3(0, Giant.DECK.y + 1.5, 200), 1.0)
				p.flight.vel = Vector3.ZERO
				p.flight.mode = Flight.Mode.LANDED
				p.autopilot = func(x: Player) -> void: x.hull = 100.0
				_fly(p, 4.0)
				ok(c.on_deck == s and p.flight.mode == Flight.Mode.LANDED and absf(p.flight.altitude - p.flight.ground) < 6.0, "you stand on its deck, %.1f m over it (%s)" % [p.flight.altitude - p.flight.ground, p.flight.wreck_reason])
				ok(g.boarded > 0.0, "and it gives up: %s" % c.said)
				p.flight.mode = Flight.Mode.FLY
				p.flight.altitude += 1500.0
				_still(p, Vector3(0, p.flight.altitude, 0))
			ok(g.stage == g.stages, "every part is broken")
			_fly(p, float(g.spec.fuse) + 1.0)
			ok(g.dead and s.state in ["friend", "won"], "it blows up, and that counts: %s" % s.state)
			_fly(p, 30.0)
			var seen := g.body.pieces.filter(func(x: Orbital.Piece) -> bool: return x.node.visible)
			ok(seen.size() == 0, "30 s later nothing of it is left in the sky (%d pieces)" % seen.size())
		if sea == 0:
			# back in time: whole again
			var g := _meet(p, c, s, "twin")
			_fly(p, 12.0)
			_break(p, g, 0)
			_fly(p, 3.0)
			ok(g.stage == 1 and absf(g.body.pieces[0].node.position.x) > 130.0, "Gemini comes apart")
			p.rewind()
			_fly(p, 3.0)
			ok(g.stage == 0 and absf(g.body.pieces[0].node.position.x) < 119.0 and g.units[g.of("heart")[0]].safe, "and is one ship again after going back in time")
			# only a bomb will do
			g = _meet(p, c, s, "sun")
			ok(g.solid(g.position + g.basis.z * -614.0) and g.solid(g.position + g.basis.y * 600.0), "the Black Sun is shut")
			_break(p, g, 0)
			_fly(p, 3.0)
			ok(not g.solid(g.position + g.basis.z * -614.0) and not g.solid(g.position) and g.solid(g.position + g.basis.y * 300.0), "then its gates open, and a hole leads through")
			var well := g.units[g.of("well")[0]]
			p.war.cause = "missile"
			p.war.hurt_unit(well, 9999.0, 0)
			ok(well.alive, "a missile does nothing to the well")
			g.bring(Vector3(0, 0, 1000), 150.0)
			p.war.bombs.left = 3.0
			var h := p.flight.altitude
			p.autopilot = func(x: Player) -> void:
				x.hull = 100.0
				Pilot._hold(x.flight, h)
			var inside := false
			var dropped := false
			for i in 60 * 16:
				p.step(1.0 / 60.0)
				var l := g.local(p.war.me())
				inside = inside or g.you_inside
				if not dropped and l.z < WELL_FROM:
					dropped = true
					p.war.bombs.drop()
				if dropped and i % 20 == 0: print("    you %s, bombs %s" % [l.round(), p.war.bombs.falling.map(func(b: Bombs.Bomb) -> String: return "%s %s" % [g.local(b.pos).round(), b.goal.kind if b.goal else "-"])])
				if p.flight.mode == Flight.Mode.WRECKED or g.dead: break
			ok(inside and p.flight.mode != Flight.Mode.WRECKED, "you fly in one side and out of the other %s" % p.flight.wreck_reason)
			ok(not well.alive, "and the bomb finds the well")
		for n in w: if is_instance_valid(n): n.queue_free()
		await process_frame
	# which kinds come where
	var near := {}
	var far := {}
	for i in 200:
		near[Giant.pick(i, 1)] = true
		far[Giant.pick(i, 4)] = true
	ok(near.size() == Giant.EASY.size() and far.size() == 10, "%d kinds near Earth, %d far out" % [near.size(), far.size()])
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

const WELL_FROM := 590.0
