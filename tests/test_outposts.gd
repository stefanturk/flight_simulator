extends SceneTree
## The raiders' radar dishes, depots and towers, your course, and losing the police. Run: TEST=test_outposts tools/battles.sh
const W := preload("res://tests/test_war.gd")
var fails := 0

func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	fails += int(not c)

func _world(seed_: int, level: float, great := false) -> Array:
	var p := Player.new()
	p.frame = PlanetFrame.new()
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
	Galaxy.razed.clear()
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var o := Outposts.new()
	root.add_child(o)
	await o.setup(p)
	p.outposts = o
	ok(o.posts.size() >= 3 and o.works("dish") and not o.lost("dish"), "the raiders have %d outposts" % o.posts.size())
	for x in o.posts:
		var near := 1e9
		for s in c.sites: near = minf(near, c._apart(x.dir, s.dir))
		ok(near > 1000.0, "%s stands %.1f km from the nearest town" % [x.kind, near / 1000.0])
	var pay := Galaxy.salvage
	for n in o.posts.size():
		var x := o.posts[n]
		var q := o.place(x)
		p.frame.go_to(x.dir)
		p.frame.advance(0.0, 900.0, 0.0)
		p.flight.altitude = x.height + 500.0
		p.flight.vel = Vector3(0, 0, -130)
		_fly(p, 1.0)
		if x.unit == null:
			ok(false, "%s is there" % x.kind)
			continue
		p.war.hurt_unit(x.unit, 300.0, 0)
		ok(x.unit.alive and not x.gone, "%s stands after two bombs" % x.kind)
		p.war.hurt_unit(x.unit, 999.0, 0)
		ok(x.gone, "%s falls after more" % x.kind)
		if n == 0:
			p.rewind()
			_fly(p, 2.0)
			ok(not x.gone and x.unit != null and x.unit.alive, "going back in time puts it up again")
			if x.unit: p.war.hurt_unit(x.unit, 999.0, 0)
			_fly(p, 0.2)
	ok(o.lost("dish") and o.lost("depot"), "blind and short of fuel")
	ok(Galaxy.salvage > pay + 250, "paid %d" % (Galaxy.salvage - pay))
	ok((Galaxy.razed.get(Galaxy.here, {}) as Dictionary).size() == o.posts.size(), "all of them are remembered")
	var d := c.sites[0].dir
	p.course = {"dir": d, "height": c.sites[0].height, "name": "there"}
	ok(absf(p.course_at().length() - (c.place(c.sites[0]) - p.war.me()).length()) < 1.0, "the course leads to the town")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
