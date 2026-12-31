extends SceneTree
## Jobs, the new weapons, hover jets, deals and your own paint. Run: TEST=test_jobs tools/battles.sh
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
	Galaxy.keep = false
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	p.outposts = Outposts.new()
	root.add_child(p.outposts)
	await p.outposts.setup(p)
	var j := Jobs.new()
	root.add_child(j)
	j.setup(p)
	p.jobs = j
	var kinds := {}
	for i in 40:
		Galaxy.jobs_done = i
		for o: Dictionary in j.offers(c.sites[0]): kinds[o.kind] = o
	ok(kinds.size() == 5, "towns offer %s" % [kinds.keys()])
	Galaxy.jobs_done = 0
	# a raid: the squadron flies there, and the job pays once the target falls
	_go(p, c, c.sites[0], 0.0)
	p.flight.altitude = 500.0
	Campaign.CALM = 1e9 # during a job no raid comes
	for x: Campaign.Site in c.sites: c._stand_down(x)
	_fly(p, 0.2)
	j.take(kinds.raid)
	var goal := p.outposts.place(kinds.raid.post)
	var was := j.leader.pos.distance_to(goal)
	_fly(p, 12.0)
	var now := j.leader.pos.distance_to(p.outposts.place(kinds.raid.post)) if is_instance_valid(j.leader) else 0.0
	ok(now < was - 1300.0, "the leader heads for it: %.1f km, then %.1f km" % [was / 1000.0, now / 1000.0])
	var pay := Galaxy.salvage
	var goal2 := p.outposts.place(kinds.raid.post)
	p.frame.advance(goal2.x, goal2.z + 900.0, 0.0)
	p.flight.altitude = kinds.raid.post.height + 500.0
	_fly(p, 0.5)
	p.war.hurt_unit(kinds.raid.post.unit, 9999.0, 0)
	_fly(p, 0.1)
	ok(j.job.is_empty() and Galaxy.salvage >= pay + 90, "it pays when the target falls")
	# a parcel
	j.take(kinds.parcel)
	pay = Galaxy.salvage
	for i in 3: _go(p, c, kinds.parcel.to, 0.0)
	_land(p, c, kinds.parcel.to)
	p.flight.altitude = kinds.parcel.to.height + 1.0
	j.update(0.02)
	ok(j.job.is_empty() and Galaxy.salvage > pay, "the parcel arrived")
	kinds.parcel.time = 1.0
	_go(p, c, c.sites[0], 9000.0)
	p.flight.altitude = 700.0
	pay = Galaxy.salvage
	j.take(kinds.parcel)
	for i in 80: j.update(0.02)
	ok(j.job.is_empty() and Galaxy.salvage == pay, "too late costs nothing")
	for i in 3: _go(p, c, c.sites[0], 3000.0)
	# the course
	j.take(kinds.race)
	for i in 20: await process_frame
	ok(j.rings.size() == Jobs.RINGS, "%d rings" % j.rings.size())
	for i in j.rings.size():
		var at := j._ring(j.next)
		p.frame.advance(at.x, at.z, 0.0)
		p.flight.altitude = j._ring(j.next).y
		j._last = p.war.me()
		j.update(0.02)
	ok(j.job.is_empty() and Galaxy.salvage == pay + 130, "the course pays: %d, still on %s" % [Galaxy.salvage - pay, j.job.get("kind", "nothing")])
	# the wanted raider
	p.flight.altitude = 900.0
	p.flight.vel = Vector3(0, 0, -130)
	j.take(kinds.hunt)
	_fly(p, 0.2)
	pay = Galaxy.salvage
	p.war.hurt_unit(j.prey, 999.0, 0)
	_fly(p, 0.1)
	ok(j.job.is_empty() and Galaxy.salvage == pay + int(kinds.hunt.pay), "the price on their head, once: %d" % (Galaxy.salvage - pay))
	# weapons
	for fam: String in ["swarm", "flak", "arc"]:
		for u in p.war.units.duplicate(): p.war.drop(u)
		var g: Dictionary = Gear.FAMILIES[fam].duplicate()
		g.merge({"family": fam, "name": fam, "color": [1.0, 0.5, 0.2]})
		p.guns.use(g)
		var u := p.war.add("tank", Unit.Team.RAIDERS, [0.0, p.frame.radius, 0.0], Vector3.FORWARD, Color.RED, Color.RED)
		var q := p.frame.dir_to_planet(Vector3(18, p.flight.altitude + p.frame.radius + 6, -420))
		u.at = [float(q.x), float(q.y), float(q.z)]
		u.pos = Vector3(18, p.flight.altitude + 6, -420)
		var hp := u.hp
		for i in 90:
			u.pos = Vector3(18, p.flight.altitude + 6, -420)
			p.guns.firing = true
			p.guns.update(1.0 / 60.0, Transform3D(Basis.IDENTITY, Vector3(0, p.flight.altitude, 0)), Vector3.FORWARD, Vector3.ZERO, 0.0, 0.0)
		p.guns.firing = false
		ok(u.hp < hp or not u.alive, "%s hits something beside the line of fire: %.0f of %.0f left" % [fam, u.hp, hp])
	# hover jets
	var f := Flight.new()
	f.hover = true
	f.altitude = 700.0
	f.ground = 50.0
	f.vel = Vector3(0, 0, -76)
	f.slower = true
	f.throttle = 0.0
	f.step(1.0 / 60.0)
	ok(not f.hovering, "high up, Down only brakes")
	f = Flight.new()
	f.hover = true
	f.altitude = 125.0
	f.ground = 50.0
	f.slower = true
	var stood := 0.0
	for i in 60 * 60:
		if f.mode != Flight.Mode.FLY: break
		f.step(1.0 / 60.0)
		stood += 1.0 / 60.0
	ok(f.mode == Flight.Mode.LANDED, "near the ground, holding Down sets it down in %.0f s: %s" % [stood, f.wreck_reason])
	f.slower = false
	f.vel = Vector3.ZERO
	f.pitch = 1.0
	for i in 60: f.step(1.0 / 60.0)
	ok(f.mode == Flight.Mode.LANDED, "S does nothing there")
	f.pitch = 0.0
	f.faster = true
	var start := f.altitude
	for i in 90: f.step(1.0 / 60.0)
	ok(f.hovering and f.altitude > start + 8.0 and Vector2(f.vel.x, f.vel.z).length() < 25.0, "Up lifts it straight up: %.0f m after 1.5 s" % (f.altitude - start))
	var least := 1e9
	for i in 60 * 8:
		f.step(1.0 / 60.0)
		least = minf(least, f.altitude)
	ok(not f.hovering and f.mode == Flight.Mode.FLY and f.vel.length() > 80.0 and least > start + 8.0, "and then it flies on: %.0f m/s at %.0f m" % [f.vel.length(), f.altitude])
	# deals and paint
	Powers.clear()
	for i in 12: Powers.tick()
	ok(Powers.deals.size() == 3 and Powers.flagship >= 0 and not Powers.tips().is_empty(), "%d deals, a dreadnought at %d" % [Powers.deals.size(), Powers.flagship])
	var again := Powers.save()
	var there := Powers.flagship
	Powers.load_from(JSON.parse_string(JSON.stringify(again)))
	ok(Powers.deals.size() == 3 and Powers.flagship == there, "they are kept in the save")
	Style.change("a")
	var first := Style.own_name("a")
	Style.change("a")
	ok(Style.worn().name == "Your own" and Style.own_name("a") != first, "your own paint: %s, then %s" % [first, Style.own_name("a")])
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
