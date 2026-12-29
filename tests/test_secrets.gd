extends "res://tests/test_campaign.gd"
## The hidden things all work, without graphics. (Spoilers.)

func _initialize() -> void:
	_all.call_deferred()


func _all() -> void:
	Galaxy.make()
	Galaxy.here = 0
	Galaxy.taken = {}
	Galaxy.upgrades = {}
	Galaxy.salvage = 0
	seed(5)
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	p.war.locals_hostile = false
	p.skyway = Skyway.new()
	root.add_child(p.skyway)
	await p.skyway.setup(c)
	p.secrets = Secrets.new()
	root.add_child(p.secrets)
	await p.secrets.setup(p)
	var x := p.secrets
	# the other you
	_fly(p, 9.0)
	p.autopilot = func(q: Player) -> void: Pilot._hold(q.flight, 660.0)
	p.rewind()
	ok(p.rewinding > 0.0, "back in time")
	var seen := 0
	for i in 60 * 13:
		p.step(1.0 / 60.0)
		seen += int(x.echo.visible)
	ok(seen > 120 and x._echo_paid and Galaxy.salvage >= 100, "the echo flew for %.1f s, %d salvage" % [seen / 60.0, Galaxy.salvage])
	ok(not x.echo.visible, "and then it was gone")
	# the code
	for k: Key in Secrets.CODE: x.key(k)
	ok(p.war.bombs.ducks and p.war.bombs._toy().get_surface_count() == 3, "the code works")
	p.war.bombs.drop()
	_fly(p, 0.5)
	for k: Key in Secrets.CODE: x.key(k)
	ok(not p.war.bombs.ducks, "and works back")
	# lanterns
	var s: Campaign.Site = c.sites.filter(func(q: Campaign.Site) -> bool: return q.kind == "base")[0]
	c._stand_down(s)
	s.state = "friend"
	_go(p, c, s, 0.0)
	p.flight.altitude = s.height + 300.0
	c.update(0.1)
	p.sun_height = 0.3
	x._step_lights(0.1, p)
	ok(not x._lights.visible, "no lanterns by day")
	p.sun_height = -0.2
	Galaxy.salvage = 0
	for i in 110: x._step_lights(0.1, p)
	ok(x._lights.visible and Galaxy.salvage == 60, "lanterns at night")
	# the tower
	ok(s.tower.y > 30.0, "%s has a tower %.0f m tall" % [s.title, s.tower.y])
	var t := s.node.transform * (s.tower + Vector3(25, -4, 0))
	p.frame.advance(t.x, t.z, 0.0)
	c.update(0.0)
	p.flight.mode = Flight.Mode.FLY
	p.flight.altitude = t.y
	p.flight.vel = Vector3(0, 0, -150)
	Galaxy.salvage = 0
	x._step_tower(0.1, p)
	ok(Galaxy.salvage >= 12, "the tower complains")
	# the singer
	p.flight.altitude = 6000.0
	x.call_whale(p)
	for i in 200:
		x._step_whale(0.1, p)
		if i > 5:
			x._whale_at = p.war.me() + Vector3(120, 0, 0)
			p.flight.vel = x._whale_way * 82.0
	ok(Galaxy.taken[Galaxy.SECRET + 1].has("Song") and p.flight.mode == Flight.Mode.FLY, "the song was heard")
	# breakfast
	var d := p.frame.to_world(x.dough_at[0], x.dough_at[1], x.dough_at[2])
	for i in 3:
		p.frame.advance(d.x, d.z, 0.0)
		d = p.frame.to_world(x.dough_at[0], x.dough_at[1], x.dough_at[2])
	x._step_doughnut(p)
	var way := x.doughnut.basis.z
	Galaxy.salvage = 0
	p.flight.fuel = 0.1
	for i in range(-3, 4):
		p.frame.advance(way.x * 12.0 + (d.x - way.x * 48.0 if i == -3 else 0.0), way.z * 12.0 + (d.z - way.z * 48.0 if i == -3 else 0.0), 0.0)
		p.flight.altitude = d.y
		x._step_doughnut(p)
	ok(p.flight.mode == Flight.Mode.FLY and p.flight.fuel == 1.0 and Galaxy.salvage >= 55, "through the hole: %d" % Galaxy.salvage)
	p.flight.altitude = d.y + Secrets.RING
	p.frame.advance(-way.x * 36.0, -way.z * 36.0, 0.0)
	x._step_doughnut(p)
	ok(p.flight.mode == Flight.Mode.WRECKED, p.flight.wreck_reason)
	# the slab
	p._clear_wreck()
	p.flight.mode = Flight.Mode.FLY
	p.frame.radius = 3000.0
	var y := Secrets.new()
	root.add_child(y)
	var q := p.skyway
	p.skyway = null
	await y.setup(p)
	p.skyway = q
	ok(not y.slab_at.is_empty(), "the slab stands on a tiny world")
	var to := [-1]
	y.fling.connect(func(i: int) -> void: to[0] = i)
	for i in 6:
		var v := p.frame.to_world(y.slab_at[0], y.slab_at[1], y.slab_at[2])
		p.frame.advance(v.x, v.z, 0.0)
		p.flight.altitude = v.y
	y._step_slab(0.1, p)
	ok(to[0] > 0 and to[0] != Galaxy.SECRET and not to[0] in Galaxy.now().links, "it throws you to world %d" % to[0])
	print("FAIL" if fails else "PASS")
	quit(fails)
