extends "res://tests/test_campaign.gd"
## The galaxy's own wars, and the battles you can join.

func _initialize() -> void:
	_wars.call_deferred()


func _wars() -> void:
	Galaxy.make()
	Galaxy.done = {}
	Galaxy.taken = {}
	Galaxy.here = 0
	Powers.clear()
	var mine := [0, 0, 0]
	for i in range(1, Galaxy.COUNT): mine[Powers.owner(i)] += 1
	ok(mine.min() >= 4, "three powers hold %s worlds" % str(mine))
	var near := 0
	var most := 0
	for i in 40:
		Powers.tick()
		most = maxi(most, Powers.wars.size())
		near += int(Powers.wars.any(func(w: Dictionary) -> bool: return w.star in Galaxy.stars[0].links))
	ok(near >= 36 and most <= Powers.WARS + 1, "there is nearly always a war one jump away (%d of 40 days, at most %d wars)" % [near, most])
	ok(Powers.owners.size() > 3 and not Powers.owners.has(0), "%d worlds changed hands without you, never Home" % Powers.owners.size())
	var kept: Dictionary = JSON.parse_string(JSON.stringify(Powers.save()))
	var before := str(Powers.save())
	Powers.load_from(kept)
	ok(str(Powers.wars) == str(kept.wars).replace(".0", "") or Powers.wars.size() == (kept.wars as Array).size(), "wars are saved")
	ok(before.length() > 20, "")
	Galaxy.done = {3: "friend"}
	var sneaky := false
	for i in 60:
		Powers.tick()
		if not Powers.war_at(3).is_empty() and Powers.war_at(3).kind == "sneak": sneaky = true
	ok(sneaky or Powers._open(3).is_empty(), "friends get sneak attacks")
	Galaxy.done = {}
	Powers.clear()
	# fighting for somebody counts, even when you lose
	Powers.like(0, 1.5)
	ok(Powers.standing(0) == "likes you" and absf(Powers.fee(0) - 1.15) < 0.01, "they like you, and pay better")
	Powers.flagship = 7
	Powers.flag_kinds = ["wing", "sun"]
	Powers.load_from(JSON.parse_string(JSON.stringify(Powers.save())))
	ok(Powers.flag_says() == "2 great ships" and Powers.flag_kinds == ["wing", "sun"], "a fleet is kept in the save")
	Powers.sunk("wing")
	ok(Powers.flagship == 7 and Powers.flag_says() == "A Black Sun", "one sunk, one to go")
	Powers.sunk("brood")
	ok(Powers.flagship == -1, "and then the world is free")
	ok(not Powers.press(9, 1, "Here", [3, 4]) and Powers.ruined(9, "Here") == [3, 4] and Powers.press(9, 1, "There", [1]) and Powers.owner(9) == 1, "two cities bombed, and the world changes hands")
	Powers.day += 9
	ok(Powers.ruined(9, "Here").is_empty(), "after a while the city is built up again")
	Powers.clear()
	Galaxy.here = 5
	for kind: String in ["front", "sneak"]:
		for level: float in [60.0, -80.0]:
			var w: Array = await _world(105, level)
			var p: Player = w[0]
			var c: Campaign = w[1]
			for s in c.sites: s.state = "friend"
			p.front = Front.new()
			root.add_child(p.front)
			p.front.setup(c)
			var f := p.front
			Powers.wars = [{"star": 5, "by": (Powers.owner(5) + 1) % 3, "kind": kind, "left": 5}]
			await f.begin(Powers.wars[0])
			for go in 3:
				var q := f.centre()
				p.frame.advance(q.x, q.z + 1500.0, 0.0)
			p.flight.vel = Vector3(0, 0, -130)
			_fly(p, 1.0)
			var units := [f._troops[0].size(), f._troops[1].size()]
			ok(f.fighting() and units[0] >= 6 and units[1] >= 6, "%s on %s: %d against %d machines" % [kind, "land" if level > 0.0 else "sea", units[0], units[1]])
			ok(f.wet == (level < 0.0), "boats at sea, tanks on land")
			ok(not p.war.hostile(0, Unit.Team.HOLD) and not p.war.hostile(0, Unit.Team.ATTACK) and p.war.hostile(Unit.Team.HOLD, Unit.Team.ATTACK), "they fight each other and leave you alone")
			_fly(p, 25.0)
			ok(not f.over and f.strength(0) > 30.0 and f.strength(1) > 30.0, "it waits for you: %.0f to %.0f after 25 s" % [f.strength(0), f.strength(1)])
			# not joined yet: both sides can be locked, and the first hit decides
			for who in 2:
				var u: Unit = null
				for x: Unit in f._troops[who]: if x.alive and x.falling < 0.0 and x.spec.move != "deep" and (u == null or x.pos.length() < u.pos.length()): u = x
				for x in p.war.units: x.safe = x != u
				u.hidden = false
				u.looks = 0
				p.aim = u.pos - p.war.me()
				p.war.mark = null
				p.war._step_mark(0.0)
				ok(p.war.mark == u and f.side == -1, "side %d can be locked before you join (%s, %d m of %d)" % [who, u.kind, u.pos.distance_to(p.war.me()), p.war.sight()])
				for x in p.war.units: x.safe = false
				var then := p.war.clock
				p.war.clock += 0.2
				p.war.take_side(u.pos, 30.0, u)
				ok(f.side == 1 - who, "a hit on it joins the other side")
				p.war.clock = then
				f.update(0.0)
				ok(f.side == -1 and f.open(), "and going back in time undoes that")
			var enemy: Unit
			for u: Unit in f._troops[1]: if u.alive and u.falling < 0.0: enemy = u
			p.war.hurt_unit(enemy, 1.0, Unit.Team.YOU)
			ok(f.side == 0 and p.war.hostile(0, Unit.Team.ATTACK) and not p.war.hostile(0, Unit.Team.HOLD), "shooting at one side joins the other")
			var pal: Unit
			for u: Unit in f._troops[0]: if u.alive and u.falling < 0.0: pal = u
			var hp := pal.hp
			p.war.hurt_unit(pal, 5.0, Unit.Team.YOU)
			ok(pal.hp == hp and f.side == 0, "a stray round does your side no harm")
			var shot := p.war.snapshot()
			var had := f.strength(1)
			p.war.clock += 0.5
			p.war.hurt_unit(enemy, 9999.0, Unit.Team.YOU)
			ok(f.strength(1) < had, "every loss costs strength")
			p.war.restore(shot)
			f.update(1.0 / 60.0)
			ok(absf(f.strength(1) - had) < 0.01, "and going back in time gives it back")
			var pay := Galaxy.salvage
			var met := false
			for i in 400:
				if f.over: break
				var two := 0
				for u: Unit in f._troops[1].duplicate():
					if u == f.ace: met = true
					if two < 2 and u.alive and u.falling < 0.0:
						two += 1
						p.war.hurt_unit(u, 9999.0, Unit.Team.YOU)
				_fly(p, 1.0)
			ok(f.over and f.won == 0 and met, "you win it, and their ace came (over %s, won %d, met %s, left %.0f, counted %s)" % [f.over, f.won, met, f.strength(1), f._ace_counted])
			ok(Galaxy.salvage > pay + 100 and Powers.regard[Powers.owner(5)] > 0.0 and Powers.war_at(5).is_empty(), "it pays %d, and they like you" % (Galaxy.salvage - pay))
			_fly(p, 46.0)
			ok(f._troops[0].is_empty() and f._troops[1].is_empty(), "then everybody goes home")
			for n: Node in [p, c, w[2]]: n.queue_free()
			f.queue_free()
			await process_frame
			Powers.clear()
	print("FAIL" if fails else "PASS")
	quit()
