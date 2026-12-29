extends "res://tests/test_campaign.gd"
## Storms, and worlds the size of an asteroid. Run: TEST=test_storm tools/battles.sh

func _initialize() -> void:
	await process_frame
	seed(3)
	Galaxy.make()
	var wild := Galaxy.stars.filter(func(s: Galaxy.Star) -> bool: return s.storm)
	var tiny := Galaxy.stars.filter(func(s: Galaxy.Star) -> bool: return s.radius < 5000.0)
	ok(wild.size() == 3 and tiny.size() == 2, "storms on %s, asteroids %s" % [wild.map(func(s: Galaxy.Star) -> String: return s.title), tiny.map(func(s: Galaxy.Star) -> String: return "%d %s" % [s.number, s.title])])
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	(w[1] as Campaign).sites = []
	var s := Storm.new()
	root.add_child(s)
	s.setup(p)
	p.storm = s
	p.flight.altitude = 400.0
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 400.0)
	p.war.missiles_left = 0.0
	var hurt := 0
	for i in 3600:
		p.hull = 100.0
		p.step(1.0 / 60.0)
		hurt += int(p.hull < 100.0)
	ok(s.strikes > 8 and s.strikes < 45, "%d strikes in a minute" % s.strikes)
	ok(hurt == 0, "low down, none of them hits you")
	p.flight.altitude = s.base * 1.3
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, s.base * 1.3)
	var hit := 0
	var warned := 0.0
	for i in 60 * 90:
		p.hull = 100.0
		p.war.missiles_left = 1.0
		p.flight.fuel = 0.1
		var was := s.charge
		p.step(1.0 / 60.0)
		if s.charge > 0.0: warned += 1.0 / 60.0
		if was > 0.0 and s.charge < 0.0:
			hit += 1
			ok(p.hull < 80.0 and p.war.missiles_left == War.carry("missile") and p.flight.fuel > 0.95, "struck: hull %.0f, missiles %.0f, afterburner %.2f" % [p.hull, p.war.missiles_left, p.flight.fuel])
	ok(hit >= 2 and hit < 14 and warned / hit > 1.3, "near the clouds it hits %d times in 90 s, always with a warning" % hit)
	p.hull = 10.0
	s.charge = 0.001
	p.step(1.0 / 60.0)
	ok(p.hull > 0.0 and p.flight.mode == Flight.Mode.FLY, "lightning never kills")
	p.storm = null
	s.free()
	# an asteroid
	var q := Player.new()
	q.frame = PlanetFrame.new()
	q.frame.radius = 3000.0
	var land := W.FlatGround.new()
	land.level = 40.0
	land.mountain_height = 390.0
	q.terrain = land
	q.ocean = W.CalmSea.new()
	q.cam = Camera3D.new()
	for n: Node in [land, q.cam, q]: root.add_child(n)
	q.flight.altitude = 300.0
	q.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 300.0)
	var c := Campaign.new()
	root.add_child(c)
	c.setup(q, tiny[0].seed_)
	await c.find_sites()
	q.campaign = c
	var close := 1e9
	for a in c.sites: for b in c.sites: if a != b and a.kind == "base" and b.kind == "base": close = minf(close, c._apart(a.dir, b.dir))
	ok(c.sites.size() >= 3 and close > 560.0, "%d strongholds, towns at least %.0f m apart" % [c.sites.size(), close])
	var most := 0
	for i in 150:
		_fly(q, 1.0)
		most = maxi(most, c.sites.filter(func(x: Campaign.Site) -> bool: return x.state == "busy").size())
	ok(q.lap > TAU * 3000.0 and q.flight.mode == Flight.Mode.FLY, "right round it: %.0f km flown, %s" % [q.lap / 1000.0, q.flight.wreck_reason])
	ok(most < 5, "at most %d of %d strongholds awake at once" % [most, c.sites.size()])
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
