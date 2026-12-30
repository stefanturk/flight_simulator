extends "res://tests/test_jobs.gd"
## The story: all eight acts from beginning to end, and going back in time in each. Run: TEST=test_story tools/battles.sh

var p: Player
var c: Campaign
var st: Story

func _start(act: int, seed_ := 7, star := -1) -> void:
	if p:
		p.free()
		c.free()
		st.free()
	Galaxy.here = Story.ACTS[act].star if star < 0 else star
	Story.tale.act = act
	Story.forced = Story.ACTS[act].id
	Campaign.CALM = 1e9 # no raids in between
	var w: Array = await _world(seed_, 60.0)
	p = w[0]
	c = w[1]
	c.war.locals_hostile = false
	Campaign.CALM = 1e9
	p.jobs = Jobs.new()
	root.add_child(p.jobs)
	p.jobs.setup(p)
	st = Story.new()
	root.add_child(st)
	st.setup(p)
	st._wait = 0.0
	p.story = st
	if act == 1:
		p.gorge = Gorge.new()
		root.add_child(p.gorge)
		ok(await p.gorge.find(p, c), "there is room for the canyon")
	st.update(0.02)
	for i in 400:
		if st.act == null or st.act.ready_: break
		await process_frame
	ok(st.act != null and st.act.ready_, "%s begins" % Story.ACTS[act].name)

func _at(to: Vector3, high := NAN, back := 0.0) -> void:
	p.frame.advance(to.x, to.z + back, 0.0)
	p.flight.altitude = maxf(to.y, 120.0) if is_nan(high) else high
	p.flight.vel = Vector3(0, 0, -130)
	p.flight.basis = Basis.IDENTITY
	p.flight.mode = Flight.Mode.FLY
	p.flight.ground = 60.0
	p.hull = 1e6

func _tick(secs: float) -> void:
	for i in int(secs * 30.0):
		p.war.clock += 1.0 / 30.0
		p.hull = 1e6
		if st.act: st.update(1.0 / 30.0)

func _kill(u: Unit) -> void:
	p.war.hurt_unit(u, 1e6, Unit.Team.YOU)
	if is_instance_valid(u): u.falling = -1.0 if not u.alive else u.falling
	if is_instance_valid(u) and u.alive: p.war._gone(u)

func _over(act: int) -> void:
	ok(st.act == null and Story.number() == act + 1, "%s is over, and the next one is due" % Story.ACTS[act].name)

func _initialize() -> void:
	await process_frame
	Galaxy.keep = false
	Galaxy.make()
	Galaxy.salvage = 0
	Story.tale = {"act": 0, "ally": "sunny"}
	for x: Dictionary in Story.ACTS:
		for a: String in ["sunny", "brakk"]:
			Story.tale.ally = a
			for l: Array in Lines.open(x.id) + Lines.close(x.id): if not Story.WHO.has(l[0]) or String(l[1]).length() > 190: ok(false, "a line in %s: %s" % [x.id, l])
	Story.tale.ally = "sunny"
	# ---- 1
	await _start(0)
	for i in 3: _at(st.act.marks()[0][0], 400.0, 3000.0)
	_tick(0.1)
	ok(st.act.stage == 1 and st.act.left() == 4 and c.trouble() == "story", "the drones wake up, and nothing else may start")
	var then := p.war.clock
	for u in st.act.foes.duplicate(): _kill(u)
	p.war.clock = then + 1.0
	_tick(0.1)
	ok(st.act.stage == 2, "all four are gone: now look at the wreck")
	p.war.clock = then - 0.05
	st.act.rewound()
	ok(st.act.stage == 1, "going back in time takes that back")
	p.war.clock = then + 1.0
	st.act.go(2)
	for i in 3: _at(st.act.marks()[0][0], 120.0)
	_tick(0.1)
	_over(0)
	ok(Galaxy.salvage >= 60, "it paid %d" % Galaxy.salvage)
	# ---- 2
	await _start(1)
	var g := p.gorge
	for i in 3: _at(g.place(5), g.place(5).y + 60.0)
	g.update()
	_tick(0.1)
	var tr: Act = st.act
	ok(tr.stage == 1 and tr.guns.size() == 4 and tr.engine.safe, "the train rolls with %d guns" % tr.guns.size())
	var was: float = tr._u()
	_tick(2.0)
	ok(absf(tr._u() - was - 140.0) < 8.0, "it runs at 70 m/s: %.0f m in 2 s" % (tr._u() - was))
	ok(tr.away(tr.guns[0].at) > 0.0 and tr.world(tr.guns[0].at).distance_to(tr.cars[1].position) < 16.0, "its guns ride on their cars: %.1f m" % tr.world(tr.guns[0].at).distance_to(tr.cars[1].position))
	for u in tr.guns.duplicate(): _kill(u)
	_tick(0.1)
	ok(not tr.engine.safe, "without guns the engine can be hit")
	then = p.war.clock
	_tick(0.2)
	_kill(tr.engine)
	_tick(0.2)
	ok(tr._dead_at > 0.0, "it goes off the rails")
	_tick(8.0)
	_over(1)
	ok(st.past.size() == 1, "the wreck stays while you are near")
	_at(Vector3(20000, 0, 0), 800.0)
	st.update(0.03)
	ok(st.past.is_empty(), "and goes when you are far away")
	# ---- 3
	await _start(2)
	var ship: Act = st.act
	if ship:
		if ship.site == null: # this test world has no ship: put one in
			ship.site = c.sites[0]
		ship.site.state = "clear"
		_tick(0.1)
		ok(st.act == ship, "it waits for you to sink the ship")
		ship.site.state = "friend"
		_tick(0.1)
	_over(2)
	# ---- 4
	await _start(3)
	var wk: Walker = st.act.walker
	for i in 3:
		wk.place()
		_at(wk._body.position, wk._body.position.y + 200.0, 2000.0)
	_tick(0.1)
	ok(st.act.stage == 1 and wk.whole() == 4, "it has four knees")
	ok(st.act.world(wk.knees[2].at).distance_to(wk.knees[2].pos) < 2.0, "and they can be hit where you see them")
	was = wk.gone()
	_tick(4.0)
	ok(absf(wk.gone() - was - 52.0) < 3.0, "it walks 13 m/s: %.0f m in 4 s" % (wk.gone() - was))
	var worst := 0.0
	for i in 120:
		_tick(0.034)
		for k in 4:
			var q: Vector3 = (wk._legs[k][3] as Node3D).position
			worst = maxf(worst, -(p.frame.dir_to_planet(q + Vector3(0, p.frame.radius, 0)).length() - 1.0) + maxf(60.0 - ((q + Vector3(0, p.frame.radius, 0)).length() - p.frame.radius), 0.0))
	ok(worst < 0.5, "no foot sinks into the ground: %.2f m" % worst)
	then = p.war.clock
	_tick(0.1)
	_kill(wk.knees[0])
	_tick(0.1)
	ok(wk.whole() == 3 and float(wk._walk[-1][2]) < Walker.FAST, "with three it limps")
	for k in wk.knees.duplicate(): if st.act.up(k): _kill(k)
	_tick(1.0)
	ok(wk.heart.safe, "it is still falling")
	_tick(3.0)
	ok(not wk.heart.safe and wk._body.position.y < 60.0 + 40.0, "it lies on its belly, and the heart is open")
	_kill(wk.heart)
	_tick(6.0)
	_over(3)
	# ---- 5
	await _start(4)
	var v: Act = st.act
	if v.tower and v.sunny and v.brakk:
		_tick(0.1)
		for i in 3: _at(c.place(v.tower), 400.0, 2000.0)
		c.update(0.02)
		p.jobs.heist.update(0.02)
		ok(p.jobs.job == v.job and p.jobs.heist.things.size() == 1, "the plans are on the tower at %s" % v.tower.title)
		_at(p.jobs.heist._at(0), p.jobs.heist._at(0).y)
		p.war.clock += 1.0
		p.jobs.heist.update(0.02)
		ok(p.jobs.heist.stage == Heist.AWAY, "you have them")
		_tick(0.1)
		ok(st.marks().size() == 2, "two people want them")
		for i in 3: _at(c.place(v.brakk), v.brakk.height + 1.0)
		_tick(0.1)
		p.flight.vel = Vector3.ZERO
		p.flight.mode = Flight.Mode.LANDED
		p.war.clock += 1.0
		p.jobs.update(0.02)
		_tick(0.1)
		ok(Story.ally() == "brakk" and p.jobs.job.is_empty(), "you gave them to the General")
	else: ok(false, "a tower and two towns")
	_over(4)
	# ---- 6
	await _start(5)
	var f: Act = st.act
	for i in 3: _at(c.place(f.city), f.city.height + 1.0)
	p.flight.vel = Vector3.ZERO
	p.flight.mode = Flight.Mode.LANDED
	_tick(0.1)
	ok(f.stage == 1, "Doctor Sand is aboard")
	p.flight.mode = Flight.Mode.FLY
	p.flight.altitude = 400.0
	p.flight.vel = Vector3(0, 0, -130)
	_tick(12.0)
	ok(f.ray.visible, "a thin line shows where it will fire")
	_tick(4.0)
	ok(f._path.size() > 30, "it burns, and crawls after you: %d %.1f" % [f._path.size(), p.war.clock - f.began])
	for i in 3: _at(c.place(f.haven), f.haven.height + 1.0)
	p.flight.mode = Flight.Mode.LANDED
	p.flight.vel = Vector3.ZERO
	_tick(0.1)
	_over(5)
	# ---- 7
	await _start(6)
	var d: Act = st.act
	for i in 3: _at(d._heart(), 1200.0)
	_tick(0.1)
	ok(d.stage == 1 and d.up(d.oren), "Oren is here")
	p.war.hurt_unit(d.oren, 180.0, Unit.Team.YOU)
	d.oren.hp = 250.0
	_tick(0.1)
	ok(d.part == 1 and d.fakes.size() == 3, "three false copies")
	d.oren.hp = 100.0
	_tick(0.1)
	ok(d.part == 2 and d.pals.size() == 3, "friends come for the last part")
	_kill(d.oren)
	_tick(0.1)
	_over(6)
	st.update(0.03)
	ok(Weather.forced == "", "the storm may pass")
	# ---- 8
	await _start(7)
	var h: Hammer = st.act.hammer
	for i in 3:
		h.place()
		_at(h.position, h.position.y, 4000.0)
	_tick(0.1)
	ok(st.act.stage == 1 and h.cooling() == 3, "the Hammer has three coolers")
	ok(h.solid(Vector3(0, 80, 0)) and not h.solid(Vector3.ZERO) and not h.solid(Vector3(0, 400, 0)), "you can fly through its barrel, not through its walls")
	var fallen := 0
	for o: Array in c.sites[0].solids: fallen += int(float(o[5]) >= 0.0)
	_tick(Hammer.EVERY)
	ok(h._shot == 0, "it fires")
	for u in h.coolers.duplicate(): _kill(u)
	_tick(2.0)
	var into := h.transform * Vector3(0, 0, 0)
	_at(into, into.y)
	h.place()
	into = h.transform * Vector3(0, 0, 0)
	_at(into, into.y)
	_tick(0.034)
	ok(h.you_inside and not h.heart.safe, "inside, the heart can be hit")
	then = p.war.clock
	_tick(0.1)
	_kill(h.heart)
	_tick(0.1)
	ok(h.over_at > 0.0, "it breaks")
	p.war.clock = then
	st.act.rewound()
	ok(h.over_at < 0.0, "not if you go back in time")
	h.over_at = then
	_at(Vector3(6000, 0, 0), 900.0)
	var guns := Galaxy.plans.size()
	_tick(45.0)
	_over(7)
	ok(Story.number() == 8 and Galaxy.plans.size() == guns + 1, "you got the drawings of %s, and something has answered" % Galaxy.plans[-1].gear.name)
	# ---- 11: the thing in the core (9 and 10 are in test_missions)
	await _start(10)
	_at(Vector3.ZERO, 1500.0)
	_tick(0.2)
	ok(st.act.stage == 1, "with the great ship gone the ground begins to move")
	_tick(10.0)
	ok(st.act.stage == 2 and p.war.warden == st.act.it and st.act.it.unbroken() == 6, "it wakes, with six seals")
	ok(st.act.pals.size() == 6, "and everybody came: %d" % st.act.pals.size())
	for n in 6:
		for u: Unit in st.act.it.seals:
			if st.act.up(u):
				_kill(u)
				break
		_tick(0.3)
	ok(st.act.it.unbroken() == 0, "the eye is open: %s" % st.act.line())
	for i in 40:
		if st.act == null or st.act.it == null or st.act.it.fade >= 0.0: break
		p.war.hurt_unit(st.act.it.eye, 100.0, Unit.Team.YOU)
		_tick(0.5)
	_tick(30.0)
	_over(10)
	ok(Story.over() and Story.star() == -1, "and that is the end of the story")
	print("PASS" if fails == 0 else "FAIL  %d" % fails)
	quit(fails)
