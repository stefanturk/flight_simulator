extends "res://tests/test_missions.gd"
## Work for the three powers, choices, trips to odd cities, hunters, and walking machines. Run: TEST=test_powers tools/battles.sh

func _initialize() -> void:
	await process_frame
	Galaxy.keep = false
	Galaxy.make()
	Routes.opened = []
	Missions.tale = {}
	Powers.clear()
	Galaxy.pilot = "Zoe"
	# ---- who offers what
	await _start("juno1")
	m.give_up()
	Mercs.always = true
	Galaxy.here = 5
	ok(Mercs.offers({}).is_empty(), "nobody hires a stranger")
	Powers.regard = [1.0, 2.5, 0.0]
	var got := Mercs.offers({})
	ok(got.size() == 2 and "convoy" in got[0].id and "bomb" in got[1].id, "who likes you has small work, who counts on you wants a city bombed: %s" % [got.map(func(x: Dictionary) -> String: return x.name + " | " + x.tag)])
	ok("Zoe" in got[0].say and not "%s" in got[1].say and not "{" in got[1].say, "and they know your name: %s" % got[1].say)
	for q in 3: for kind: String in ["convoy", "bomb"]:
		for l: Array in Mercs.make("merc/%d/%s/7/0" % [q, kind]).talk: ok(String(l[1]).length() < 210, "short enough: %d" % String(l[1]).length())
	# ---- a city bombed
	var target := Mercs.target(1)
	ok(target > 0 and Powers.owner(target) != 1, "the city is on a world of %s" % Powers.title(Powers.owner(target)))
	var foe := Powers.owner(target)
	var id := "merc/1/bomb/%d/0" % target
	for turn in 2:
		await _start(id, 1)
		_go(p, c, m.step.town, 900.0)
		p.flight.altitude = m.step.town.height + 500.0
		c.update(0.1)
		_tick(0.3)
		ok(m.step.stage == 1 and m.step.left() == int(m.step.what.foes) + 2, "%s defends itself: %s" % [m.step.town.title, m.line()])
		var t: Campaign.Site = m.step.town
		p.law.wanted = true
		p.law.heat = 3.0
		for i in 6: c.fell(t, i)
		_tick(0.2)
		ok(int(Missions.tale.step) == 2 and not p.law.wanted, "six buildings, and the police are paid off")
		ok(Powers.ruined(target, t.title).size() >= 6, "the city lies in ruins for a while")
		if turn == 0:
			ok(Powers.owner(target) == foe, "one city is not enough")
			var liked: float = Powers.regard[1]
			await _ready()
			_at(Vector3.ZERO, 900.0)
			_tick(0.3)
			_kill_all()
			_tick(0.3)
			ok(Missions.current().is_empty() and float(Powers.regard[1]) > liked and float(Powers.regard[foe]) < 0.0, "paid, and they all know: %s" % [Powers.regard])
			t.node.free()
			t.node = null
			t.solids.clear()
			Galaxy.keep = true
			Galaxy.hold = true
			c._build(t)
			Galaxy.keep = false
			ok(range(6).all(func(i: int) -> bool: return float(t.solids[i][5]) >= 0.0), "come back, and it is still in ruins")
		else: ok(Powers.owner(target) == 1, "after the second the world has changed hands")
	# ---- you decide
	Powers.regard = [0.0, 0.0, 0.0]
	await _start("juno6", 1)
	_tick(0.1)
	ok(m.marks().size() == 2, m.line())
	for i in 4: _at(m.marks()[1][0])
	_down()
	_tick(0.3)
	ok(Powers.regard == [-1.0, 1.5, 0.0] and Missions.over("juno6"), "it went to the Pact, and both remember: %s" % [Powers.regard])
	# ---- a city under the sea
	await _start("fenn2")
	var under: Campaign.Site = c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s != m.step.town)[0]
	under.form = "sunken"
	m.step.town = m.step._special("sunken")
	ok(m.step.town == under and m.line().contains("under the sea"), m.line())
	_go_mark()
	_tick(1.5)
	ok(int(Missions.tale.step) == 0, "flying over it is not enough")
	c.docked = under
	_tick(1.5)
	ok(int(Missions.tale.step) == 1, "docked at its dome is")
	# ---- hunters
	m.give_up()
	Powers.regard = [0.0, -3.5, 0.0]
	p.hunters = Hunters.new()
	root.add_child(p.hunters)
	p.hunters.setup(p)
	_at(Vector3.ZERO, 900.0)
	ok(Hunters.angry() == 1, "the Pact hates you")
	p.hunters.come(1)
	ok(p.hunters.here() and c.trouble() == "hunters", "its hunters come: %s" % c.said)
	for u: Unit in p.hunters.flight.duplicate(): p.war._gone(u)
	var had := Galaxy.salvage
	p.hunters.update(0.1)
	ok(Galaxy.salvage > had and not p.hunters.here() and c.trouble() == "", "beaten, and paid")
	# ---- machines with legs
	for kind: String in ["stalker", "ogre"]:
		var s: Campaign.Site = c.sites[0]
		var u := p.war.add(kind, Unit.Team.RAIDERS, c._spot(s, 900.0, 0.0, 0.0), Vector3.FORWARD, Color.DARK_RED, Color.RED)
		u.ground = 60.0
		_go(p, c, s, 300.0)
		p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 900.0)
		_fly(p, 3.0)
		ok(u.walked > 0.5 and u.rotors.size() == 9, "%s walks: %.1f steps" % [u.spec.say, u.walked / Legs.STEP])
		var high := u.barrel.global_position.y - u.pos.y
		ok(high > 7.0 * float(u.spec.legs), "its gun is %.0f m up" % high)
		var low := INF
		for i in 4:
			var shin := u.rotors[2 + i * 2] as Node3D
			low = minf(low, (shin.global_transform * Vector3(0, -Legs.SHIN, 0)).y - u.pos.y)
		ok(absf(low) < 1.2 * float(u.spec.legs), "and its feet are on the ground: %.1f m" % low)
		var hp := u.hp
		var mid := u.pos + u.rot.y * Legs.HIGH * float(u.spec.legs)
		ok(p.war.hits(mid + Vector3(20, 0, 0), mid - Vector3(12, 0, 0), Unit.Team.YOU, 10.0) and u.hp < hp, "you can hit its body")
		p.war.drop(u)
	# ---- a town that burns after a raid, and a moat
	var t2: Campaign.Site = c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form == "")[0]
	_go(p, c, t2, 900.0)
	c.update(0.1)
	var port := Campaign.Site.new()
	port.kind = "port"
	c.sites.append(port)
	p.fires.calm = 9.0
	for i in t2.solids.size(): if p.fires.light(t2, i): break
	p.fires.call_out(t2)
	ok(p.fires.duty == t2 and p.fires.fires.size() >= 2 and "credits for each" in c.said, "a burning town asks for water: %s" % c.said)
	c.sites.erase(port)
	t2.ward = "moat"
	var wet := Wards.edge(t2) + Wards.WET * 0.5
	var stuck := 0
	var tried := 0
	for i in 24:
		var a := TAU * i / 24.0 + 0.13
		var q := Vector2.from_angle(a) * wet
		for go in 6: q *= (q.length() + Wards.WET * 0.5 - Wards.out(t2, q)) / q.length() # the middle of the water
		if Wards.gap(t2, q.x, q.y): continue
		tried += 1
		var u := p.war.add("tank", Unit.Team.RAIDERS, c._spot(t2, q.x, q.y, 0.0), Vector3.FORWARD, Color.RED, Color.RED)
		u.pos = p.frame.to_world(u.at[0], u.at[1], u.at[2])
		c.keep_dry(u)
		var l := t2.node.transform.affine_inverse() * u.pos
		var off := Wards.out(t2, Vector2(l.x, l.z))
		stuck += int(off > 0.0 and off < Wards.WET)
		p.war.drop(u)
	ok(tried > 10 and stuck == 0, "no tank stays in the moat: %d of %d" % [stuck, tried])
	print("FAIL" if fails else "PASS")
	quit()
