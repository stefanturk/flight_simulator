extends "res://tests/test_campaign.gd"
## The old gates, the hidden world, the silly finds, and two abilities. Run: TEST=test_gates tools/battles.sh

func _put(p: Player, at: Array, axes: Basis, l: Vector3, way: Vector3) -> void: # beside a thing in planet space
	for i in 5:
		var w := p.frame.to_world(at[0], at[1], at[2]) + p.frame.basis() * axes * l
		p.frame.advance(w.x, w.z, 0.0)
		p.flight.altitude = w.y
	p.flight.mode = Flight.Mode.FLY
	p.flight.basis = Basis.looking_at((p.frame.basis() * axes * way).normalized())
	p.flight.vel = -p.flight.basis.z * 150.0

func _initialize() -> void:
	await process_frame
	Galaxy.make()
	var with := Galaxy.stars.filter(func(s: Galaxy.Star) -> bool: return s.gates)
	ok(with.size() >= Galaxy.KEYS + 1 and with[0].number == 0, "%d worlds have old gates, home is one" % with.size())
	ok(not Galaxy.unveiled() and not Galaxy.SECRET in Galaxy.reach(0), "the last world is on no map")
	var room := 9.0
	for s in Galaxy.stars: if s.number != Galaxy.SECRET: room = minf(room, s.at.distance_to(Galaxy.stars[Galaxy.SECRET].at))
	ok(room > 0.12, "and has its own patch of sky (%.2f)" % room)
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.sites = []
	var g := Gates.new()
	root.add_child(g)
	await g.setup(c, Galaxy.stars[0])
	p.gates = g
	var got := [0]
	g.finished.connect(func() -> void: got[0] += 1)
	ok(g.at.size() == Gates.COUNT, "nine gates")
	var gap := 0.0
	var bend := 0.0
	for i in Gates.COUNT - 1:
		var d := Vector3(g.at[i + 1][0] - g.at[i][0], g.at[i + 1][1] - g.at[i][1], g.at[i + 1][2] - g.at[i][2])
		gap = maxf(gap, d.length())
		bend = maxf(bend, g.axes[i].z.angle_to(g.axes[i + 1].z))
	ok(gap / Gates.TIME < 125.0 and bend < 0.75, "flyable: at most %.0f m apart, %.0f degrees of turn" % [gap, rad_to_deg(bend)])
	# what you see is what you hit
	var wrong := 0
	var n := 0
	var arr := (g._rings[0].mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in range(0, v.size() - 2, 3):
		n += 1
		var m := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		var end := absf(nn[i].z) < 0.1 and absf(nn[i].dot(Vector3(m.x, m.y, 0).normalized())) < 0.3 # faces its neighbour
		if not end and g.solid(0, m + nn[i] * 14.0): wrong += 1
		var turn := (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
		if turn.length() > 0.01 and turn.dot(nn[i] + nn[i + 1] + nn[i + 2]) < 0.0: wrong += 1
	ok(wrong < n * 0.03, "stone drawn where it is solid, faces outward: %d of %d wrong" % [wrong, n])
	# fly the course: steer at each gate in turn
	var run := func(from: int, secs: float) -> void:
		var on := 1.0 if from == 0 else -1.0
		_put(p, g.at[from], g.axes[from], Vector3(0, 0, -500.0 * on), Vector3(0, 0, on))
		g.update(0.0, p)
		p.autopilot = func(x: Player) -> void:
			var i: int = g.next if g.next >= 0 else from
			var to: Vector3 = x.frame.to_world(g.at[i][0], g.at[i][1], g.at[i][2]) - Vector3(0, x.flight.altitude, 0)
			var f := x.flight
			f.vel = f.vel.normalized().slerp(to.normalized(), 0.05).normalized() * 165.0
			f.basis = Basis.looking_at(f.vel.normalized())
			f.omega = Vector3.ZERO
			f.pitch = 0.0
			f.turn = 0.0
		for i in int(secs * 60.0):
			if g.open or p.flight.mode == Flight.Mode.WRECKED: break
			_fly(p, 1.0 / 60.0)
	run.call(0, 11.0)
	ok(g.passed >= 1 and not g.open, "the run starts (%d passed) %s" % [g.passed, p.flight.wreck_reason])
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 2500.0)
	_fly(p, 10.0)
	ok(g.next == -1 and got[0] == 0, "too slow and they go dark: %s" % c.said)
	run.call(Gates.COUNT - 1, 80.0)
	ok(g.open and got[0] == 1, "all nine, from the far end: open %s %s" % [g.open, p.flight.wreck_reason])
	p.flight.mode = Flight.Mode.FLY
	_put(p, g.at[4], g.axes[4], Vector3(cos(0.27) * 85.0, sin(0.27) * 85.0, -200.0), Vector3(0, 0, 1))
	g.gaps[4].clear()
	p.autopilot = Callable()
	_fly(p, 2.5)
	ok(p.flight.mode == Flight.Mode.WRECKED, "into the stone: %s" % p.flight.wreck_reason)
	p.gates = null
	# keys
	for i in Galaxy.KEYS:
		ok(not Galaxy.unveiled(), "%d keys: still hidden" % Galaxy.keys())
		Galaxy.here = with[i].number
		Galaxy.won_site("Gates", true)
		Galaxy.unveil()
	ok(Galaxy.unveiled() and Galaxy.SECRET in Galaxy.stars[0].links and Galaxy.SECRET in Galaxy.reach(0), "five keys: %s is one jump from home" % Galaxy.stars[Galaxy.SECRET].title)
	ok(not Galaxy.unveil(), "and it appears only once")
	Galaxy.here = Galaxy.SECRET
	ok(Galaxy.won_world(false) and Galaxy.knows({"ability": "bend"}) and not Galaxy.has("bend"), "winning it lets you buy Bend")
	# the finds
	for i in [11, 17]:
		var o := Oddity.new()
		root.add_child(o)
		await o.setup(c, Galaxy.stars[i])
		var hits := [0]
		o.found.connect(func() -> void: hits[0] += 1)
		p._clear_wreck()
		_put(p, o.at, o.axes, Vector3(0, 0, 900), Vector3(0, 0, -1))
		p.flight.altitude += 30.0
		p.oddity = o
		var h := p.flight.altitude
		p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, h)
		_fly(p, 12.0)
		Galaxy.here = i
		ok(hits[0] == 1, "%s found once (%d) %s; shows how to build the %s" % [o.kind, hits[0], p.flight.wreck_reason, Galaxy.found_odd(o.kind)])
		p.oddity = null
		o.queue_free()
	# graze and bend
	p._clear_wreck()
	p.flight.mode = Flight.Mode.FLY
	p.flight.altitude = 900.0
	p.war.clear_all()
	Galaxy.abilities = []
	for has in [false, true]:
		if has: Galaxy.abilities = ["graze"]
		p.war.missiles_left = 1.0
		p.war.rounds.clear()
		p.war.rounds.append([p.war.me() + Vector3(10, 0, -200), Vector3(0, 0, 900), 0.0, Unit.Team.RAIDERS, 5.0, 0.0, 1.0])
		for i in 30: p.war._step_rounds(1.0 / 60.0, Vector3.ZERO)
		ok((p.war.missiles_left > 1.05) == has, "a near miss %s missiles (%.2f)" % ["reloads" if has else "does not reload", p.war.missiles_left])
	var miss := []
	for has in [false, true]:
		Galaxy.abilities = ["bend"] if has else []
		p.war.clear_all()
		var here := [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]]
		var u := p.war.add("eye", Unit.Team.RAIDERS, Unit.spot(p.frame, here, 0, -1500, 900), Vector3.FORWARD, Color.BLACK, Color.RED)
		u.enter(p.frame, p.frame.basis())
		p.war.mark = u
		p.guns.use(Gear.FIRST)
		p.guns.rounds = [[p.war.me(), Vector3(-0.2, 0, -1).normalized() * 950.0, 0.0, NAN, null, Color.WHITE]]
		var near := 1e9
		for i in 110:
			p.guns.firing = false
			p.guns.update(1.0 / 60.0, Transform3D(Basis.IDENTITY, p.war.me()), Vector3.FORWARD, Vector3.ZERO, 0.0, 0.0)
			for r in p.guns.rounds: near = minf(near, u.pos.distance_to(r[0]))
		miss.append(near)
	ok(miss[0] > 200.0 and miss[1] < 130.0, "rounds aimed off by 11 degrees pass at %.0f m, or bend in to %.0f m" % miss)
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
