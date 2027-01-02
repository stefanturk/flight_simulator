extends "res://tests/test_campaign.gd"
## What Stefan asked for on the last day of the year. Run: TEST=test_wishes tools/battles.sh

func _foe(p: Player, kind: String, x: float, z: float, h: float, team := Unit.Team.RAIDERS) -> Unit:
	return p.war.add(kind, team, Unit.spot(p.frame, [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]], x, z, h), Vector3(0, 0, -1), Color.BLACK, Color.RED)


func _initialize() -> void:
	_go_on.call_deferred()


func _go_on() -> void:
	seed(4)
	# ---- marks follow the ground
	var r := 40000.0
	var me := Vector3(0, 500, 0)
	var near := Vector3(2000, 100, -3000)
	ok((Hud.way_to(near, me, r)[0] as Vector3) == near, "what you can see is pointed at directly")
	var a := 2.6
	var w := Hud.way_to(Vector3(0, r * cos(a) - r, -r * sin(a)), me, r)
	var to := (w[0] - me as Vector3).normalized()
	ok(to.z < -0.95 and absf(to.y) < 0.25 and absf(float(w[1]) - r * a) < 1.0, "the far side lies ahead over the horizon, %.0f km along the ground" % (float(w[1]) / 1000.0))
	# ---- clouds
	ok(AirEffect.cloud_base(40000.0) >= 2000.0 and AirEffect.cloud_base(24000.0) >= 2000.0 and AirEffect.cloud_top(40000.0) > AirEffect.cloud_base(40000.0) + 400.0, "clouds from %.0f to %.0f m" % [AirEffect.cloud_base(40000.0), AirEffect.cloud_top(40000.0)])
	# ---- the towns are spread
	Galaxy.make()
	for n: int in [1, 2, 6]:
		Galaxy.here = n
		var g: Array = await _world(Galaxy.now().seed_, 60.0)
		var gp: Player = g[0]
		var gc: Campaign = g[1]
		gp.frame.radius = Galaxy.now().radius
		gc.sites.clear()
		await gc.find_sites()
		var towns := gc.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base")
		var mid := Vector3.ZERO
		var least := 1e9
		for s: Campaign.Site in towns:
			mid += Vector3(s.dir[0], s.dir[1], s.dir[2])
			for o: Campaign.Site in towns: if o != s: least = minf(least, gc._apart(s.dir, o.dir))
		mid /= towns.size()
		ok(mid.length() < 0.55, "%s: %d towns, %.2f from evenly spread, the closest two %.0f km apart" % [Galaxy.now().title, towns.size(), mid.length(), least / 1000.0])
		gp.queue_free()
	Galaxy.here = 0
	# ---- bombs fall
	var x: Array = await _world(7, 500.0)
	var p: Player = x[0]
	var c: Campaign = x[1]
	c.sites = []
	p.flight.vel = Vector3(0, 0, -150)
	var drop := p.flight.altitude - p.war.bombs._floor()
	var secs := Bombs.fall_time(drop, 0.0)
	var reach := 150.0 * secs
	var far := _foe(p, "tank", 0.0, -reach - 600.0, p.war.bombs._floor())
	p.war.bombs.look()
	ok(p.war.bombs.aim == null, "an enemy 600 m beyond where it falls is left alone")
	p.war.drop(far)
	var close := _foe(p, "tank", 90.0, -reach, p.war.bombs._floor())
	p.war.bombs.look()
	ok(p.war.bombs.aim == close, "one 90 m off is nudged at")
	p.war.drop(close)
	# ---- what each does: missiles for the air, bombs for the ground
	var took := {}
	for kind: String in ["heavy", "siege", "gunboat", "railgun"]:
		for what: String in ["missile", "bomb"]:
			var u := _foe(p, kind, 0.0, -900.0, 300.0)
			var full := u.hp
			u.hp = 1000.0
			if what == "missile":
				p.war.cause = "missile"
				p.war.hurt_unit(u, 70.0, Unit.Team.YOU)
				p.war.cause = "guns"
			else:
				var b := Bombs.Bomb.new()
				b.pos = u.pos + Vector3(0, float(u.spec.r) + 8.0, 0)
				b.vel = Vector3(0, -90, 0)
				b.age = 1.0
				b.node = MeshInstance3D.new()
				p.war.bombs.add_child(b.node)
				p.war.bombs.falling = [b] as Array[Bombs.Bomb]
				if kind == "railgun": # lands on it by itself, though nothing else is there
					for i in 30: p.war.bombs.step(1.0 / 60.0, Vector3.ZERO)
				else:
					b.pos = u.pos
					p.war.bombs._burst(b)
				p.war.bombs.falling.clear()
			took[kind + " " + what] = 1000.0 - u.hp
			u.hp = full
			p.war.drop(u)
	print("  damage: %s" % took)
	ok(took["heavy missile"] == 70.0 and took["siege missile"] < 50.0 and took["gunboat missile"] == 70.0, "a missile does less to a gun on land than to a plane or a ship")
	ok(took["siege bomb"] > 200.0 and took["gunboat bomb"] > 200.0, "a bomb does about three times as much as a missile")
	ok(took["railgun bomb"] > 150.0, "and it hurts a gun on a train or great ship too")
	var misses := []
	for off: float in [0.0, 25.0, 50.0, 80.0, 110.0]:
		var u := _foe(p, "siege", 0.0, -900.0, 300.0)
		u.hp = 1000.0
		var b := Bombs.Bomb.new()
		b.pos = u.pos + Vector3(off + float(u.spec.half), 0, 0)
		b.node = MeshInstance3D.new()
		p.war.bombs.add_child(b.node)
		p.war.bombs._burst(b)
		misses.append(roundi(1000.0 - u.hp))
		p.war.drop(u)
	ok(misses[0] == 220 and misses[1] > 120 and misses[2] > 50 and misses[3] > 0 and misses[3] < 20 and misses[4] == 0, "0, 25, 50, 80 and 110 m off a bomb does %s" % [misses])
	# ---- flares of theirs
	var fooled := 0
	for i in 20:
		var ace := _foe(p, "ace", 0.0, -1200.0, 700.0)
		var m := p.war.launch(p.war.me(), p.flight.vel, Vector3.FORWARD, 0, ace, false)
		p.war._their_flares(m, ace)
		fooled += int(m.fooled)
		if i == 0: ok(ace.flares == 3, "an ace has four flares and uses one")
		p.war.drop(ace)
	ok(fooled > 9 and fooled < 20, "they fool %d of 20 missiles" % fooled)
	p.war.missiles.clear()
	# ---- two trades
	Galaxy.wing = [{"name": "Old Hand", "kills": 9}]
	Galaxy.new_pilot("bomber", 2)
	ok(Galaxy.role(0) == "fighter" and Galaxy.trade(1) == "Master bomber" and Galaxy.weakest() == 0, "an old wingman is a dogfighter, the new one a %s" % Galaxy.trade(1))
	for i in 4: Galaxy.new_pilot("fighter", 1)
	var better := Shop.pilot("Anywhere", "bomber", 1)
	ok(not better.is_empty() and better.good >= 1 and "Old Hand" in better.say, "with six, a better one takes the weakest one's place: %s, %s" % [better.name, better.say])
	seed(101) # the same minute every time
	Galaxy.wing = []
	Galaxy.new_pilot("bomber", 1)
	p.autopilot = func(q: Player) -> void: Pilot._hold(q.flight, 660.0)
	_fly(p, 5.0)
	var tanks: Array[Unit] = []
	for i in 3: tanks.append(_foe(p, "tank", -200.0 + i * 200.0, -2600.0, p.war.bombs._floor()))
	p.autopilot = func(q: Player) -> void:
		Pilot._hold(q.flight, 660.0)
		q.flight.turn = 0.7
	var bombs := 0
	var had := 0
	for i in 60 * 60:
		_fly(p, 1.0 / 60.0)
		var now := p.war.bombs.falling.filter(func(b: Bombs.Bomb) -> bool: return b.wing).size()
		bombs += maxi(now - had, 0)
		had = now
	ok(bombs > 1, "a bomber drops bombs: %d in a minute, %d of 3 targets left" % [bombs, c._left(tanks)])
	ok(c._left(tanks) < 3, "and hits something")
	Galaxy.wing = []
	# ---- double pay
	Galaxy.keep = true
	Galaxy.hold = true
	Powers.deals = {Galaxy.here: {"kind": "double", "until": 99}}
	ok(Powers.double() == 2 and Powers.pays(90) == "180,  double", "double pay is written on the card: %s" % Powers.pays(90))
	Powers.deals = {}
	ok(Powers.double() == 1 and Powers.pays(90) == "90", "and not elsewhere")
	Galaxy.keep = false
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
