extends "res://tests/test_jobs.gd"
## Side missions: every kind of step from beginning to end, what they open, and going back in time. Run: TEST=test_missions tools/battles.sh

var p: Player
var c: Campaign
var m: Missions

func _start(id: String, at_step := 0) -> void:
	if p:
		for x: Node in [m, p.jobs, p.fires, p.story, c, p]: if x: x.free()
	var it := Missions.find(id)
	Missions.tale.now = ""
	Missions.tale.step = 0
	Galaxy.here = int((it.steps[at_step] as Dictionary).get("star", it.get("star", 5)))
	var w: Array = await _world(7, 60.0)
	p = w[0]
	c = w[1]
	c.war.locals_hostile = false
	Campaign.CALM = 1e9
	Campaign.GAP = 1e9
	p.jobs = Jobs.new()
	root.add_child(p.jobs)
	p.jobs.setup(p)
	p.fires = Fires.new()
	root.add_child(p.fires)
	p.fires.setup(p)
	p.story = Story.new()
	root.add_child(p.story)
	p.story.player = p
	m = Missions.new()
	root.add_child(m)
	m.setup(p)
	p.missions = m
	m.take(id)
	Missions.tale.step = at_step
	m._wait = 0.0
	await _ready()

func _ready() -> void:
	m._wait = 0.0
	m.update(0.02)
	for i in 600:
		if m.step and m.step.ready_: break
		await process_frame
	ok(m.step != null and m.step.ready_, "%s, step %d: %s" % [Missions.tale.now, Missions.tale.step, m.line()])

func _at(to: Vector3, high := NAN) -> void:
	p.frame.advance(to.x, to.z, 0.0)
	p.flight.altitude = maxf(to.y, 120.0) if is_nan(high) else high
	p.flight.vel = Vector3(0, 0, -130)
	p.flight.basis = Basis.IDENTITY
	p.flight.mode = Flight.Mode.FLY
	p.flight.ground = 60.0
	p.hull = 1e6

func _go_mark() -> void:
	for i in 4: if m.step and not m.marks().is_empty(): _at(m.marks()[0][0])

func _tick(secs: float) -> void:
	for i in int(secs * 30.0):
		p.war.clock += 1.0 / 30.0
		m.update(1.0 / 30.0)

func _kill_all() -> void:
	for u: Unit in m.step.foes.duplicate():
		p.war.hurt_unit(u, 1e6, Unit.Team.YOU)
		if is_instance_valid(u) and u.alive: p.war._gone(u)

func _down() -> void: # on the ground, standing still
	p.flight.mode = Flight.Mode.LANDED
	p.flight.vel = Vector3.ZERO
	p.flight.altitude = 61.0

## Flies whatever is left of the mission, the way a player would.
func _finish() -> void:
	var id: String = Missions.tale.now
	var at_ := -1
	for i in 900:
		if Missions.tale.now != id: return
		if m.step == null or not m.step.ready_ or int(Missions.tale.step) != at_:
			at_ = int(Missions.tale.step)
			if m.step == null or not m.step.ready_ or m.step.what != Missions.find(id).steps[at_]: await _ready()
		var k := m.marks()
		match m.step.what.do:
			"down", "waves", "guard", "chase": _at(Vector3.ZERO, 900.0)
			"steal", "race": p.jobs._done()
			"dive":
				_go_mark()
				p.flight.mode = Flight.Mode.WATER
				p.flight.altitude = m.marks()[0][0].y
			"pick", "drop", "visit", "choose":
				if not k.is_empty(): _go_mark()
				if m.step.left() == 0: _down()
			_: if not k.is_empty(): _go_mark()
		_tick(0.5)
		if m.step == null: continue
		if m.step.left() > 0:
			for u: Unit in m.step.foes.duplicate():
				if not is_instance_valid(u) or u.safe: continue
				p.war.hurt_unit(u, 1e6, Unit.Team.YOU)
				if is_instance_valid(u) and u.alive: p.war._gone(u)
		_tick(2.0)
	ok(false, "%s never ends: step %d, %s" % [id, int(Missions.tale.step), m.line()])

func _is_over(id: String) -> void:
	if not Missions.over(id): await _finish()
	var it := Missions.find(id)
	ok(Missions.over(id) and Missions.current().is_empty(), "%s is over" % it.name)
	for s: int in it.opens: ok(Routes.opened.has(s), "%s is open" % Galaxy.stars[s].title)

func _initialize() -> void:
	await process_frame
	Galaxy.keep = false
	Galaxy.make()
	Routes.opened = []
	Missions.tale = {}
	for x: Dictionary in Missions.LIST + Missions.AGAIN:
		for l: Array in x.talk + x.end: if not Story.WHO.has(l[0]) or String(l[1]).length() > 190: ok(false, "a line in %s: %s" % [x.id, l])
	# ---- a town on fire
	await _start("varn1")
	_go(p, c, m.step.town, 900.0)
	p.flight.altitude = m.step.town.height + 400.0
	c.update(0.1)
	_tick(0.3)
	ok(p.fires.fires.size() == 4, "%d buildings burn" % p.fires.fires.size())
	ok(m.busy(), "nothing else may start while they do")
	for f: Fires.Fire in p.fires.fires.duplicate(): p.fires.douse(p.fires._place(f))
	_tick(0.3)
	await _is_over("varn1")
	ok(Missions.trust("varn") == 1 and Galaxy.salvage >= 160, "Varn knows you, and paid")
	ok(m.offers().is_empty(), "no Fire Watch without a sea to fill up from")
	var port := Campaign.Site.new()
	port.kind = "port"
	c.sites.append(port)
	var board := m.offers().filter(func(x: Dictionary) -> bool: return x.get("id", "") == "watch")
	ok(board.size() == 1, "from now on there is always work for the Fire Watch")
	await _start("watch")
	_go(p, c, m.step.town, 900.0)
	p.flight.altitude = m.step.town.height + 400.0
	c.update(0.1)
	_tick(0.3)
	var had := Galaxy.salvage
	for f: Fires.Fire in p.fires.fires.duplicate(): p.fires.douse(p.fires._place(f))
	_tick(0.3)
	ok(Missions.current().is_empty() and Galaxy.salvage > had and Missions.trust("varn") == 1 and not Missions.over("watch"), "put out on another world, and it will come again")
	# ---- what lit it
	await _start("varn2", 1)
	_go_mark()
	_tick(1.0)
	ok(m.line().contains("Reading"), m.line())
	_tick(2.0)
	await _is_over("varn2")
	# ---- somebody stranded, then home with them
	await _start("juno1")
	_go_mark()
	_tick(2.0)
	ok(int(Missions.tale.step) == 0, "flying past is not enough")
	_down()
	_tick(2.0)
	ok(int(Missions.tale.step) == 1, "Juno is aboard")
	await _ready()
	_go_mark()
	_down()
	_tick(0.5)
	await _is_over("juno1")
	# ---- with company
	await _start("juno2")
	_go_mark()
	_tick(0.2)
	ok(m.step.left() == 2, "two came for the passenger: %s" % m.line())
	_down()
	_tick(2.0)
	ok(int(Missions.tale.step) == 0, "not while they are about")
	_kill_all()
	_tick(2.0)
	ok(int(Missions.tale.step) == 1, "aboard, and now they come after you: %s" % m.line())
	# ---- something under water
	await _start("juno3")
	_go_mark()
	p.flight.mode = Flight.Mode.WATER
	p.flight.altitude = m.marks()[0][0].y
	_tick(5.0)
	await _is_over("juno3")
	# ---- stones, and going back in time
	await _start("noor1")
	for i in 3:
		_go_mark()
		_tick(3.0)
		if i == 0:
			ok(m.step.got.count(true) == 1, "one stone read")
			p.war.clock -= 4.0
			m.step.rewound()
			ok(m.step.got.count(true) == 0, "back in time it is unread")
			p.war.clock += 4.0
			_tick(3.0)
	await _is_over("noor1")
	# ---- a hunt
	await _start("rook1", 1)
	_at(Vector3.ZERO, 900.0)
	_tick(0.3)
	ok(m.step.left() == 3 and m.marks()[0][1] == "Vash the Quick", "the name on the list has friends")
	m.step.crashed()
	_tick(0.1)
	ok(m.step.stage <= 1, "after a crash they come again")
	_tick(0.3)
	_kill_all()
	_tick(0.3)
	await _is_over("rook1")
	# ---- a heist
	await _start("sesk1")
	_tick(0.3)
	ok(p.jobs.heist != null and p.jobs.job.kind == "heist", "a tower to steal from: %s" % p.jobs.line())
	p.jobs._done()
	_tick(0.3)
	await _is_over("sesk1")
	# ---- a race
	await _start("vane1")
	_at(Vector3.ZERO, 900.0)
	_tick(0.3)
	ok(p.jobs.job.get("kind", "") == "race", "a course through the town: %s" % p.jobs.line())
	p.jobs._failed("Too late")
	_tick(6.0)
	ok(p.jobs.job.get("kind", "") == "race", "too late, and it begins again")
	p.jobs._done()
	_tick(0.3)
	await _is_over("vane1")
	# ---- a ship to look after
	await _start("quill1", 1)
	_at(Vector3.ZERO, 900.0)
	_tick(0.3)
	ok(m.step.up(m.step.ship) and m.marks()[0][1] == "The grain ship", "a ship to look after: %s" % m.line())
	p.war._gone(m.step.ship) if m.step.ship.alive else null
	_tick(0.5)
	ok(m.step.up(m.step.ship), "it went down, so another one flies")
	_tick(10.0)
	ok(m.step.left() == 3, "here they come: %s" % m.line())
	_kill_all()
	_tick(70.0)
	await _is_over("quill1")
	# ---- up to where the sky is black, then a storm
	await _start("sol2")
	_at(Vector3.ZERO, 9000.0)
	_tick(3.3)
	ok(int(Missions.tale.step) == 1, "high enough")
	await _start("sol1")
	var w := Weather.new()
	root.add_child(w)
	w.setup(p, Galaxy.stars[22])
	p.weather = w
	_at(Vector3.ZERO, 500.0)
	_tick(0.3)
	ok(w.twist_left > 0.0 and m.marks().size() == 1, "a tornado is made to order")
	for i in 3: _at(w.twist_place(), 500.0)
	_tick(5.5)
	await _is_over("sol1")
	w.queue_free()
	# ---- the chapters made of the same steps
	for n: int in [8, 9]:
		await _start("rook2")
		m.give_up()
		Story.tale = {"act": n, "ally": "sunny"}
		Galaxy.here = Story.ACTS[n].star
		Story.forced = Story.ACTS[n].id
		p.story.setup(p)
		p.story._wait = 0.0
		var asked := 0
		for i in 60 * 40:
			p.war.clock += 1.0 / 30.0
			p.story.update(1.0 / 30.0)
			if Story.number() > n: break
			var act: Act = p.story.act
			if act == null: continue
			if not act.ready_ or act.step == null or not act.step.ready_:
				await process_frame
				continue
			asked = maxi(asked, act._at + 1)
			if act.step.left() > 0:
				for u: Unit in act.step.foes.duplicate():
					p.war.hurt_unit(u, 1e6, Unit.Team.YOU)
					if is_instance_valid(u) and u.alive: p.war._gone(u)
			var k: Array = act.marks()
			if not k.is_empty():
				_at(k[0][0])
				if act.step.what.do == "dive":
					p.flight.mode = Flight.Mode.WATER
					p.flight.altitude = k[0][0].y
				if act.step.what.do == "visit": _down()
			else: _at(Vector3.ZERO, 900.0)
		ok(Story.number() == n + 1 and asked == 4, "%s: %d steps, and it is over" % [Story.ACTS[n].name, asked])
	Story.forced = ""
	# ---- guns first, then what they protect
	await _start("depot")
	_go_mark()
	p.flight.altitude += 400.0
	_tick(0.3)
	var aim: Unit = m.step._aim
	ok(m.step.left() == 6 and aim.safe, "guns, a helicopter and what they protect: %s" % m.line())
	p.war.hurt_unit(aim, 1e4, Unit.Team.YOU)
	ok(aim.alive and aim.hp == 400.0, "it cannot be hurt while they stand")
	for u: Unit in m.step.foes.duplicate(): if u != aim: p.war._gone(u)
	_tick(0.2)
	ok(not aim.safe and m.line().contains("bomb"), "then it can: %s" % m.line())
	p.war.hurt_unit(aim, 220.0, Unit.Team.YOU)
	ok(aim.alive, "one bomb is not enough")
	p.war.hurt_unit(aim, 220.0, Unit.Team.YOU)
	_tick(0.3)
	ok(int(Missions.tale.step) == 1, "two are")
	# ---- waves, and a crash in the second
	await _ready()
	_at(Vector3.ZERO, 900.0)
	_tick(0.3)
	var first := m.step.left()
	_kill_all()
	_tick(6.0)
	var second := m.step.left()
	ok(first == 2 and second > first, "each wave is bigger: %d, then %d" % [first, second])
	m.step.crashed()
	_tick(0.5)
	_at(Vector3.ZERO, 900.0)
	_tick(0.5)
	ok(m.step._rounds == 1 and m.step.left() == second, "after a crash you go on at the wave you had reached: %s" % m.line())
	_kill_all()
	_tick(6.0)
	ok(Missions.current().is_empty(), "and the last one ends it")
	# ---- one that runs
	await _start("airdrop")
	_at(Vector3.ZERO, 900.0)
	_tick(0.3)
	ok(m.step.up(m.step._aim) and m.step._aim.flees and m.marks()[0][1] == "The gun runner", "a transport on the run: %s" % m.line())
	p.war._gone(m.step._aim)
	_tick(0.3)
	ok(int(Missions.tale.step) == 1, "stopped, its friends do not matter")
	# ---- every mission, from its first step to its last
	for x: Dictionary in Missions.LIST:
		if x.steps.any(func(y: Dictionary) -> bool: return y.do in ["giant", "storm"]): continue
		ok(x.steps.size() >= 2, "%s has %d parts" % [x.name, x.steps.size()])
	# ---- giving up
	await _start("rook2")
	m.give_up()
	ok(Missions.current().is_empty() and m.step == null and Missions.at(19).any(func(x: Dictionary) -> bool: return x.id == "rook2"), "given up, and still on offer")
	print("FAIL" if fails else "PASS")
	quit()
