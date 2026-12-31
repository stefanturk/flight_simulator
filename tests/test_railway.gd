extends SceneTree
## Trains, tunnels, runways, and what guards the towns. Run: TEST=test_railway tools/battles.sh
const W := preload("res://tests/test_war.gd")
var fails := 0

func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	fails += int(not c)

func _world(seed_: int, level: float, great := false) -> Array:
	var p := Player.new()
	p.frame = PlanetFrame.new()
	p.frame.radius = 40000.0 # as big as worlds get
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
	var at := c.place(s)
	p.frame.advance(at.x, at.z + back, 0.0)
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
	Galaxy.keep = false
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	p.skyway = Skyway.new()
	root.add_child(p.skyway)
	await p.skyway.setup(c)
	var rail := Railway.new()
	root.add_child(rail)
	await rail.start(p)
	p.rail = rail
	print("  towns %s, %d roads" % [c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base").map(func(s: Campaign.Site) -> int: return int(c._apart(s.dir, c.sites[0].dir) / 1000.0)), p.skyway.links.size()])
	ok(rail.links.size() >= 1 and not rail.trains.is_empty(), "%d railways, %d trains" % [rail.links.size(), rail.trains.size()])
	for l in rail.links + p.skyway.links:
		var worst := 0.0
		for i in range(1, l.high.size()): worst = maxf(worst, absf(l.high[i] - l.high[i - 1]) / l.step)
		ok(worst < 0.35, "steepest place %.2f on %.1f km" % [worst, l.long / 1000.0])
	for s in c.sites: if s.kind == "base" and s.form == "": ok(s.run >= 560.0 and s.pad >= s.run * 0.5, "%s has %d m of runway, %s" % [s.title, int(s.run), s.ward if s.ward else "open"])
	# a train goes from end to end, turns round, and comes off the rails when it is shot
	var t := rail.trains[0]
	var ways := {}
	for i in 6000:
		rail.run(0.1)
		ways[t.way] = true
		if t.u < -1.0 or t.u > t.link.long + 1.0: break
	ok(t.home != null or ways.size() == 2 and t.u >= -1.0 and t.u <= t.link.long + 1.0, "it turns round at the stations")
	var a := rail.along(t.link, t.u)
	var d := t.link.dirs[clampi(int(t.u / t.link.step), 0, t.link.dirs.size() - 1)]
	p.frame.go_to([float(d.x), float(d.y), float(d.z)])
	p.frame.advance(0.0, 400.0, 0.0)
	t.link.world.clear()
	a = rail.along(t.link, t.u)
	p.flight.altitude = a[0].y + 200.0
	_fly(p, 3.0)
	print("  clock %.1f" % p.war.clock)
	var hit := t.at[1] + Vector3(0, 2, 0)
	ok(rail.shot(hit + Vector3(0, 60, 0), hit, 20.0) and t.dead < 0.0, "one shot hits it and does not stop it")
	var pay := Galaxy.salvage
	rail.shot(hit + Vector3(0, 60, 0), hit, 500.0)
	ok(t.dead >= 0.0 and p.law.stars() > 0 and Galaxy.salvage == pay, "enough shots do: stars, no fine")
	var when := t.dead
	p.rewind()
	_fly(p, 2.6)
	print("  hit at %.1f, now %.1f, %s" % [when, p.war.clock, p.flight.wreck_reason])
	ok(t.dead < 0.0, "going back in time puts it on the rails again")
	# walls stop shots and planes, except at the gaps; a field stops shots only from one side to the other
	var s := c.sites[0]
	Layout.plain(s)
	s.ward = "wall"
	var r := Wards.edge(s)
	var out := Vector3(r + 40.0, 10.0, 0).rotated(Vector3.UP, 0.8)
	var inside := Vector3(r - 40.0, 10.0, 0).rotated(Vector3.UP, 0.8)
	ok(Wards.stops(s, c, out, inside), "the wall stops a low shot")
	ok(not Wards.stops(s, c, out + Vector3(0, 40, 0), inside + Vector3(0, 40, 0)), "not a high one")
	ok(not Wards.stops(s, c, Vector3(0, 5, r + 40), Vector3(0, 5, r - 40)) and Wards.bumps(s, Vector3(0, 5, r), p.frame.radius) == "", "the runway has a gap")
	ok(Wards.bumps(s, Vector3(r, 5, 0).rotated(Vector3.UP, 0.8), p.frame.radius) != "", "you can fly into the wall")
	s.ward = "shield"
	s.state = "new"
	s.dome = MeshInstance3D.new()
	s.dome.material_override = ShaderMaterial.new()
	c.war.locals_hostile = true
	var f := Wards.field(s)
	ok(Wards.stops(s, c, Vector3(0, f + 30, 0), Vector3(0, f - 30, 0)) and not Wards.stops(s, c, Vector3(0, 90, 0), Vector3(0, 30, 0)), "the force field stops shots from outside, not from inside")
	c.war.locals_hostile = false
	ok(not Wards.stops(s, c, Vector3(0, f + 30, 0), Vector3(0, f - 30, 0)), "in peace it is off")
	s.dome.free()
	s.dome = null
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
