extends "res://tests/test_campaign.gd"
## Less pressure: stars that go away, and only ever one thing at a time.

func _initialize() -> void:
	_story.call_deferred()


func _run(p: Player, secs: float) -> float: # flies until the stars are gone; how long that took
	for i in int(secs * 60.0):
		p.hull = 1000.0
		p.step(1.0 / 60.0)
		if not p.law.wanted: return i / 60.0
	return 1e9


func _story() -> void:
	Galaxy.make()
	Galaxy.wing = []
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var s := c.sites[0]
	# far from everything
	_go(p, c, s, 14000.0)
	p.flight.altitude = 1500.0
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 1500.0)
	# running away: slowly it does not work, at full power it does, and more stars take longer
	var took := []
	for many in [1, 3, 5]:
		p.law.forget(p)
		p.law._pardon = -99.0
		p.flight.vel = Vector3(0, 0, -200)
		p.law.alarm(p, many)
		p.autopilot = func(x: Player) -> void:
			Pilot._hold(x.flight, 1500.0)
			x.flight.faster = true
		took.append(_run(p, 210.0))
		ok(p.law.stars() == 0 and p.law.police.is_empty(), "%d stars are gone after %.0f s at full power" % [many, took[-1]])
		if many == 1: ok(took[-1] > 28.0, "and even one takes half a minute")
	ok(took[0] < took[1] and took[1] < took[2], "more stars take longer")
	# a crash ends it, whoever caused it
	p.law._pardon = -99.0
	p.law.alarm(p, 4)
	p.flight.mode = Flight.Mode.FLY
	p._history.clear()
	for i in 12: p._remember(0.06)
	p.flight.wreck("Hit the ground")
	p.dead_for = 0.5
	p.rewind()
	ok(p.law.stars() == 0 and not p.law.wanted, "crashing and going back clears 4 stars")
	p.law.did(p, "building")
	ok(p.law.stars() == 0, "and what still falls down afterwards does not bring them back")
	p.rewinding = 0.0
	p._clear_wreck()
	p.law._pardon = -99.0
	# no raid while the police are after you, and none right after
	Campaign.GAP = 3.0
	c.peace = 1e9
	_go(p, c, s, 2500.0)
	p.law.alarm(p, 5)
	_fly(p, 1.0)
	ok(s.state == "busy" and s.wave == 0 and c.trouble() == "police", "with the police behind you no raid begins")
	p.law.forget(p)
	_go(p, c, s, 2500.0)
	_fly(p, 1.0)
	ok(s.wave == 0, "nor in the first moments of peace")
	_go(p, c, s, 2500.0)
	_fly(p, 3.0)
	ok(s.wave == 1 and c.trouble() == "raid", "then it does")
	# and during the raid the police and the battle wait
	p.law._pardon = -99.0
	p.law.alarm(p, 2)
	_fly(p, 5.0)
	ok(p.law.police.is_empty(), "no police during a raid")
	p.front = Front.new()
	root.add_child(p.front)
	p.front.setup(c)
	Galaxy.here = 5
	Powers.wars = [{"star": 5, "by": (Powers.owner(5) + 1) % 3, "kind": "front", "left": 5}]
	p.front.ready_in = 0.0
	_go(p, c, s, 2500.0)
	_fly(p, 0.5)
	ok(p.front.over and not p.front._busy, "no war is declared during a raid")
	await p.front.begin(Powers.wars[0])
	p.front.dir = s.dir.duplicate() # right there
	_fly(p, 0.5)
	ok(p.front.waiting() and not p.front.fighting(), "and one that was there already waits")
	c._stand_down(s)
	s.state = "friend"
	_fly(p, 0.2)
	ok(c.trouble("battle") == "police" and p.front.waiting(), "stars left over from the raid still hold it: %s" % c.trouble("battle"))
	p.law.forget(p)
	_fly(p, 0.2)
	ok(p.front.fighting() and c.trouble() == "battle" and not c.calm_enough(), "until all that is over (%s)" % c.trouble())
	# practice shots behind the loading screen, and somebody who has just asked for your help
	c._stand_down(s)
	p.law.forget(p)
	p.law._pardon = -99.0
	p.warming = true
	p.law.harm(p)
	ok(not p.law.wanted, "practice shots before you have started bring no police")
	p.warming = false
	p.front.over = true
	c.peace = 1e9
	p.time = maxf(p.time, Campaign.ARRIVE + 1.0)
	ok(c.calm_enough(), "all is calm (%s)" % c.trouble())
	p.story = Story.new()
	p.story.player = p
	p.story.act = Act.new()
	p.story.act.ready_ = true
	p.story._asked = p.time
	ok(not c.calm_enough(), "nothing begins right after somebody has asked for help")
	p.story._asked = p.time - 300.0
	ok(c.calm_enough(), "but later it may")
	var gone := Unit.new()
	var posts := Outposts.new()
	posts.player = p
	var post := Outposts.Post.new()
	post.guards.append(gone)
	gone.free()
	posts._sleep(post)
	ok(post.guards.is_empty(), "guards that are gone already are cleared away")
	print("FAIL" if fails else "PASS")
	quit(fails)
