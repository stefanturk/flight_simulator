extends "res://tests/test_jobs.gd"
## Heists, stolen planes, and weather that comes and goes. Run: TEST=test_heist tools/battles.sh

func _to(p: Player, at: Vector3, high: float) -> void:
	p.frame.advance(at.x, at.z, 0.0)
	p.flight.altitude = high
	p.flight.vel = Vector3(0, 0, -120)
	p.flight.basis = Basis.IDENTITY
	p.flight.mode = Flight.Mode.FLY

func _initialize() -> void:
	await process_frame
	Galaxy.keep = false
	Galaxy.make()
	Galaxy.planes = []
	Galaxy.look = {"paint": -1, "glow": -1}
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.war.locals_hostile = false
	var j := Jobs.new()
	root.add_child(j)
	j.setup(p)
	p.jobs = j
	var from: Campaign.Site = c.sites[0]
	var kinds := {}
	var rng := RandomNumberGenerator.new()
	for i in 60:
		rng.seed = i
		var o := Heist.offer(p, from, rng)
		o.what = "job"
		kinds[o.loot] = o
	ok(kinds.has("plane") and kinds.has("gold"), "towns want %s" % [kinds.keys()])
	# ---- the secret plane: seen from high up, not from low down
	var to: Campaign.Site = kinds.plane.to
	for i in 3: _go(p, c, to, 3500.0)
	p.flight.altitude = to.height + 90.0
	c.update(0.02)
	j.take(kinds.plane)
	var h := j.heist
	for i in 60:
		_to(p, c.place(to) + Vector3(0, 0, 3000), 150.0)
		p.flight.ground = 60.0
		h.update(0.1)
	ok(not h.alarm and h.seen < 0.01, "low down nobody sees you")
	for i in 20:
		p.flight.altitude = 700.0
		h.update(0.1)
	ok(not h.alarm and h.seen > 0.5, "high up they begin to: %.2f" % h.seen)
	for i in 80:
		p.flight.altitude = 130.0
		h.update(0.1)
	ok(h.seen < 0.01, "and lose you again")
	ok(h.things.size() == 1 and h.shut(to), "the plane is there, and the town's shop is shut")
	var pay := Galaxy.salvage
	var before := p.war.clock
	_to(p, h._at(0) + Vector3(8, 0, 25), to.height + 1.0)
	p.flight.mode = Flight.Mode.LANDED
	p.flight.vel = Vector3.ZERO
	p.war.clock += 1.0
	h.update(0.02)
	var kind: String = kinds.plane.plane
	ok(h.stage == Heist.AWAY and Hangar.now() == kind and p.law.wanted and p.law.stars() == 3 and Galaxy.salvage == pay + Heist.UNSEEN, "in the %s, %d stars, paid %d for not being seen" % [Hangar.title(kind), p.law.stars(), Galaxy.salvage - pay])
	ok(p.flight.nimble > 1.2, "it turns harder: %.2f" % p.flight.nimble)
	p.war.clock = before
	p.flight.vel = Vector3(0, 0, -60)
	h.update(0.02)
	ok(h.stage == Heist.SNEAK and Hangar.now() == "" and Galaxy.salvage == pay and p.flight.nimble == 1.0, "going back in time puts it back")
	p.war.clock += 1.0
	p.flight.vel = Vector3.ZERO
	h.update(0.02)
	for i in 3: _go(p, c, from, 0.0)
	p.flight.altitude = from.height + 1.0
	p.flight.vel = Vector3.ZERO
	p.flight.mode = Flight.Mode.LANDED
	p.war.clock += 1.0
	j.update(0.02)
	ok(j.job.is_empty() and not kind in Galaxy.planes and Galaxy.knows({"plane": kind}) and Hangar.now() == "" and c.quiet == null, "delivered, and markets can build it")
	Galaxy.planes.append(kind)
	ok(Shop.stock(from).any(func(o: Dictionary) -> bool: return o.what == "plane"), "towns let you change planes")
	ok(Hangar.wanted() != kind, "the next one is the %s" % Hangar.title(Hangar.wanted()))
	for k: String in Hangar.PLANES.keys() + [""]: # every shape, and back again
		Galaxy.look.plane = k
		p.ship.wear()
		p.ship.update(0.02)
	ok(p.ship.model.find_children("Extra*", "MeshInstance3D", true, false).is_empty(), "all shapes come and go")
	p.take_gear()
	# ---- gold, then starting over
	to = kinds.gold.to
	for i in 3: _go(p, c, to, 2000.0)
	c.update(0.02)
	p.law.forget(p)
	j.take(kinds.gold)
	h = j.heist
	h.update(0.02)
	for i in 3:
		_to(p, h._at(i), h._at(i).y + 12.0)
		p.war.clock += 1.0
		h.update(0.02)
	ok(h.stage == Heist.AWAY and h.heavy() and p.flight.tuned < 1.0, "three crates on the hook, and the plane feels it")
	p.ready_to_fly()
	p.start_over()
	ok(j.job.is_empty() and p.flight.tuned == 1.0 and not p.law.wanted, "starting over ends it, at no cost")
	p.flight.mode = Flight.Mode.FLY
	# ---- weather
	var kindset := {}
	var ice := {}
	for i in 300:
		kindset[Weather.kind_at(Galaxy.stars[0], i)] = true
		for x: Dictionary in Weather.fronts_at(Galaxy.stars[0], i * 700.0): kindset[x.kind] = true
	for s in Galaxy.stars: if s.kind == "pale": for i in 200: for x: Dictionary in Weather.fronts_at(s, i * 700.0): ice[x.kind] = ice.get(x.kind, 0) + 1
	var a_: Dictionary = Weather.fronts_at(Galaxy.stars[0], 5000.0)[0]
	var b_: Dictionary = Weather.fronts_at(Galaxy.stars[0], 5060.0)[0]
	ok(a_.kind == b_.kind and a_.dir.angle_to(b_.dir) * Galaxy.stars[0].radius < 900.0 and absf(a_.strong - b_.strong) < 0.35, "a front drifts slowly: %.0f m in a minute" % (a_.dir.angle_to(b_.dir) * Galaxy.stars[0].radius))
	ok(kindset.size() == 7 and not kindset.has("dust"), "at home: %s" % [kindset.keys()])
	ok(ice.is_empty() or int(ice.get("snow", 0)) > 20 and not ice.has("rain"), "pale worlds get snow, never rain: %s" % ice)
	Weather.forced = "storm"
	var wx := Weather.new()
	root.add_child(wx)
	wx.setup(p, Galaxy.stars[0])
	p.weather = wx
	ok(wx.gale > 0.7 and wx.storm.bolts > 0.9 and p.war._veil(p.war.add("fighter", 1, p.frame.ey, Vector3.FORWARD, Color.RED, Color.RED)) < 0.9, "a storm blows, and hides you a little")
	Weather.forced = "fair"
	for i in 60 * 90: wx._blend(1.0 / 60.0) if wx._pick() or true else null
	ok(wx.gale < 0.05 and wx.storm.much < 0.05, "and it passes")
	Weather.forced = "" # one front, and you fly out of it
	wx.sky_kind = "fair"
	wx.fronts = [{"kind": "storm", "dir": p.frame.up_dir(), "wide": 9000.0, "strong": 1.0}]
	wx.front = wx.fronts[0]
	wx.inside = 1.0
	wx.kind = "storm"
	for i in 60 * 10: wx._blend(1.0 / 60.0)
	ok(wx.storm.much > 0.2 and wx.storm.much < 0.6, "rain takes its time: %.2f after ten seconds" % wx.storm.much)
	for i in 60 * 60: wx._blend(1.0 / 60.0)
	ok(wx.storm.much > 0.9 and wx.gale > 0.7, "and is all there after a minute: %.2f" % wx.storm.much)
	ok(wx.in_the_air().size() == 1 and absf(wx.in_the_air()[0][0].y - wx.storm.base) < 1.0, "its clouds hang right above")
	wx.inside = 0.0
	for i in 60 * 90: wx._blend(1.0 / 60.0)
	ok(wx.storm.much < 0.05, "outside it, it is dry")
	wx.fronts = []
	# a tornado carries you up without killing you
	Weather.forced = "tornado"
	for i in 60 * 60:
		wx._pick()
		wx._blend(1.0 / 60.0)
	for u in p.war.units.duplicate(): p.war.drop(u)
	p.weather = null
	c.sites = []
	p.law.forget(p)
	p.autopilot = func(x: Player) -> void: x.flight.pitch = 0.0
	p.flight.lost_wing = 0.0
	p.hull = 100.0
	p.flight.altitude = 260.0
	p.flight.vel = Vector3(0, 0, -120)
	p.flight.basis = Basis.IDENTITY
	p.weather = wx
	wx.twist(1500.0)
	wx.twist_left = 110.0
	pay = Galaxy.salvage
	var top := 0.0
	for i in 60 * 45:
		var at := wx.twist_place()
		var d := Vector2(at.x - p.war.me().x, at.z - p.war.me().z)
		var fw := p.flight.forward()
		p.autopilot = func(x: Player) -> void: # steers at it, like a person would
			x.flight.turn = clampf(Vector2(fw.x, fw.z).angle_to(d) * 2.0, -1.0, 1.0)
			x.flight.pitch = 0.35 if wx._rode > 0.0 else 0.0
		p.step(1.0 / 60.0)
		if i % 180 == 0: print("  %d s: %.0f m away, %.0f m up, climbing %.0f, inside %.1f s, hull %.0f" % [i / 60, d.length(), p.flight.altitude, p.flight.vel.y, wx._rode, p.hull])
		top = maxf(top, p.flight.altitude)
	ok(wx._rode > 2.0 and p.flight.mode == Flight.Mode.FLY, "inside a tornado for %.1f s, up to %.0f m, hull %.0f %s" % [wx._rode, top, p.hull, p.flight.wreck_reason])
	ok(Galaxy.salvage >= pay + Weather.EYE_PAY, "riding it up pays")
	# falling stars
	wx.twist_left = 0.0
	Weather.forced = "stars"
	wx._pick()
	wx.fall(1000.0, 0.0, true)
	for i in 60 * 9: p.step(1.0 / 60.0)
	ok(not wx.stones.is_empty(), "a star came down")
	if not wx.stones.is_empty():
		pay = Galaxy.salvage
		var st: Array = wx.stones[0]
		var at := wx._spot(st[0], st[1])
		_to(p, at, at.y + 40.0)
		wx._step_stars(0.02, Vector3.ZERO)
		ok(Galaxy.salvage == pay + Weather.STONE_PAY, "and pays when you fly over it")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
