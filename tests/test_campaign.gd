extends SceneTree
## Winning a world, without graphics. Run: TEST=test_campaign tools/battles.sh
const W := preload("res://tests/test_war.gd")
var fails := 0

func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	fails += int(not c)

func _world(seed_: int, level: float, great := false, radius := 0.0) -> Array:
	var p := Player.new()
	p.frame = PlanetFrame.new()
	p.frame.radius = radius if radius > 0.0 else 40000.0 # as big as worlds get
	var land := W.FlatGround.new()
	land.level = level
	land.mountain_height = 2600.0
	p.terrain = land
	p.ocean = W.CalmSea.new()
	p.cam = Camera3D.new()
	p.flight.altitude = level + 600.0
	root.add_child(land)
	root.add_child(p.cam)
	root.add_child(p)
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, level + 600.0)
	Campaign.CALM = -1.0
	Campaign.ARRIVE = -1.0
	Campaign.GAP = -1.0
	var c := Campaign.new()
	root.add_child(c)
	c.great = great
	c.setup(p, seed_)
	await c.find_sites()
	p.campaign = c
	return [p, c, land]

func _go(p: Player, c: Campaign, s: Campaign.Site, back: float) -> void:
	p.frame.go_to(s.dir)
	p.frame.advance(0.0, back, 0.0)
	p.flight.vel = Vector3(0, 0, -130)
	p.flight.mode = Flight.Mode.FLY
	p.hull = 1e6

func _fly(p: Player, secs: float) -> void:
	for i in int(secs * 60.0):
		p.hull = 1e6
		p.step(1.0 / 60.0)

func _land(p: Player, c: Campaign, s: Campaign.Site) -> void:
	_go(p, c, s, 0.0)
	p.flight.altitude = s.height + 1.0
	p.flight.ground = s.height
	p.flight.vel = Vector3.ZERO
	p.flight.mode = Flight.Mode.LANDED
	c.update(1.0 / 60.0)

func _initialize() -> void:
	await process_frame
	# friends: beat the raid, then land
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	ok(c.sites.size() >= 3 and not c.war.locals_hostile, "world 7 has %d strongholds and starts peaceful" % c.sites.size())
	var s := c.sites[0]
	_go(p, c, s, 2500.0)
	_fly(p, 0.5)
	ok(s.guards.size() >= 5 and s.raiders.size() >= 2, "%s wakes with %d defenders and %d raiders" % [s.title, s.guards.size(), s.raiders.size()])
	_land(p, c, s)
	ok(s.state == "busy", "landing during the raid does not count")
	p.flight.mode = Flight.Mode.FLY
	var sizes := []
	for wave in Campaign.WAVES:
		var up := s.raiders.filter(func(u: Unit) -> bool: return is_instance_valid(u) and u.alive and u.falling < 0.0)
		sizes.append(up.size())
		if wave == 1: # going back to before this wave: it has still to come
			for u: Unit in up:
				p.war.unmade.emit(u)
				p.war.drop(u)
			ok(s.wave == 1, "going back in time takes back only the last wave")
			c.update(Campaign.BREATH + 0.1)
			up = s.raiders.filter(func(u: Unit) -> bool: return is_instance_valid(u) and u.alive and u.falling < 0.0)
		for u: Unit in up:
			p.war.hurt_unit(u, 10.0, Unit.Team.LOCALS)
			p.war.hurt_unit(u, 999.0, 0)
		c.update(0.016)
		if wave < Campaign.WAVES - 1:
			ok(s.state == "busy", "wave %d beaten, the raid goes on" % (wave + 1))
			c.update(Campaign.BREATH + 0.1)
	ok(sizes[0] >= 2 and sizes[2] > sizes[0], "waves of %s" % str(sizes))
	ok(s.state == "clear", "raid beaten: %s" % c.said)
	_land(p, c, s)
	p.hull = 15.0
	for i in 60 * 6: c.update(1.0 / 60.0)
	ok(p.hull > 40.0 and p.hull < 50.0, "repairs take their time: 15 to %.0f in 6 s" % p.hull)
	for i in 60 * 12: c.update(1.0 / 60.0)
	ok(p.hull == 100.0 and c.nearest_help() == s, "standing on a town's runway repairs everything")
	p.war.locals_hostile = true
	ok(c.mends(s) and not c.mends(c.sites[2]), "but only towns that are not your enemies")
	p.war.locals_hostile = false
	ok(s.state == "friend", "landing makes friends: %s" % c.said)
	ok(c.goal() != s and c.goal() != null, "the marker moves on to %s" % (c.goal().title if c.goal() else "nothing"))
	# enemies: shoot the locals, beat them, land
	var s2: Campaign.Site = c.goal()
	_go(p, c, s2, 2000.0)
	_fly(p, 0.3)
	for i in 10: p.war.hurt_unit(s2.guards[0], 0.5, 0)
	ok(p.war.locals_hostile, "shooting the locals turns the world against you")
	for u: Unit in s2.guards.duplicate(): p.war.hurt_unit(u, 999.0, 0)
	c.update(0.016)
	if s2.kind == "base": _land(p, c, s2)
	ok(s2.state == "won", "beaten and taken: %s" % c.said)
	# going back in time brings the dead back, but not what you have won
	var s3: Campaign.Site = c.goal()
	if s3:
		_go(p, c, s3, 3000.0)
		p.flight.altitude = s3.height + 900.0
		_fly(p, 0.5)
		p._history.clear() # only times when they were awake
		_fly(p, 3.0)
		var before := c._left(s3.guards)
		var one: Unit = s3.guards[0]
		p.war.hurt_unit(one, 999.0, 0)
		_fly(p, 1.0)
		p.rewind()
		_fly(p, 2.0)
		ok(c._left(s3.guards) >= before and one.alive, "going back in time revives them: %d of %d" % [c._left(s3.guards), before])
		ok(s.state == "friend", "friends stay friends")
	var s4: Campaign.Site = null
	for x in c.sites: if x.state == "new": s4 = x
	if s4 == null: s4 = s3
	if s4:
		p._history.clear()
		_go(p, c, s4, 60000.0) # far away, then beside it, then back to before it woke
		_fly(p, 1.0)
		var asleep := s4.state
		_go(p, c, s4, 3000.0)
		_fly(p, 1.0)
		var woke := s4.guards.size()
		p.rewind()
		_fly(p, 1.6)
		ok(asleep == "new" and woke > 0 and s4.state == "new" and s4.guards.is_empty(), "going back to before it woke puts it to sleep, not in your hands (%s, %d, %s)" % [asleep, woke, s4.state])
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
