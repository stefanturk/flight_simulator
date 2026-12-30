extends "res://tests/test_campaign.gd"
## A town inside a hollow mountain, and one on something that swims. Without graphics.

func _initialize() -> void:
	_odd.call_deferred()


func _place(n: int, form: String, level: float) -> Array:
	Galaxy.here = n
	var w: Array = await _world(Galaxy.now().seed_, level)
	var c: Campaign = w[1]
	c.sites.clear()
	c.forms = [form]
	await c.find_sites()
	w.append(c.sites.filter(func(x: Campaign.Site) -> bool: return x.form == form)[0])
	w[0].war.locals_hostile = false
	_go(w[0], c, c.sites.filter(func(x: Campaign.Site) -> bool: return x.form == form)[0], 0.0)
	w[0].flight.altitude = c.sites.filter(func(x: Campaign.Site) -> bool: return x.form == form)[0].height + 60.0
	c.update(0.0)
	return w


func _odd() -> void:
	Galaxy.make()
	Galaxy.upgrades = {}
	seed(5)
	var w: Array = await _place(22, "cave", 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var s: Campaign.Site = w[3]
	var cave := s.wonder as Cave
	ok(s.form == "cave" and cave != null and cave.hung.size() > 15, "%s lies in a mountain, %d towers hang from its roof" % [s.title, cave.hung.size() if cave else 0])
	var bad := 0
	for z in range(-2200, 2201, 20): # straight in at one end and out at the other, low and a little to the side
		for x: float in [-60.0, 0.0, 60.0]:
			for y: float in [12.0, 60.0, 110.0]: if cave.bump(Vector3(x, y, z)) != "": bad += 1
	ok(bad == 0, "you can fly in along the runway and out at the other end")
	ok(cave.bump(Vector3(600, 200, 700)) != "" or cave.bump(Vector3(620, 220, 720)) != "" or cave.bump(Vector3(660, 230, 760)) != "", "its walls are solid")
	ok(cave.blocks(Vector3(700, 100, -2500), Vector3(100, 60, 0)), "nobody sees through the mountain")
	ok(not cave.blocks(Vector3(0, 60, 2200), Vector3(0, 60, 0)), "but in through the entrance you can")
	var hole: Vector3 = Cave.HOLES[0]
	ok(not cave.rock(Vector3(hole.x, cave.ceiling(hole.x, hole.y) + 20.0, hole.y)), "there is a hole in the roof")
	var inside := 0
	for o: Array in s.solids: if cave.rock(Vector3(o[0], 5.0, o[1])): inside += 1
	ok(inside == 0 and s.solids.size() > 200, "%d buildings, none of them in the rock" % s.solids.size())
	ok(s.guards.all(func(u: Unit) -> bool: return cave.bump(s.node.transform.affine_inverse() * p.frame.to_world(u.p[0], u.p[1], u.p[2])) == "" if "p" in u else true), "nobody starts inside the rock")
	var o: Dictionary = cave.hung[0]
	var mid: Vector3 = o.at - Vector3(0, float(o.long) * 0.4, 0)
	var before := p.war.clock
	var n := 0
	while o.fell < 0.0 and n < 60:
		n += 1
		c.struck(s.node.transform * (mid + Vector3(60, 0, 0)), s.node.transform * mid, 20.0, Unit.Team.YOU)
	ok(o.fell >= 0.0, "a hanging tower comes loose after %d hits" % n)
	p.war.clock = before + 3.0
	cave.step(0.016)
	ok((o.node as Node3D).position.y < o.at.y - 30.0, "and falls")
	p.war.clock = before - 1.0
	cave.step(0.016)
	ok(o.fell < 0.0 and (o.node as Node3D).position.is_equal_approx(o.at), "going back in time hangs it up again")
	_land(p, c, s)
	s.state = "friend"
	p.shop.update(p)
	ok(p.shop.site == s and p.flight.mode == Flight.Mode.LANDED, "you can land and shop in there")
	# something that swims
	w = await _place(26, "turtle", -200.0)
	p = w[0]
	c = w[1]
	s = w[3]
	var t := s.wonder as Turtle
	ok(s.form == "turtle" and t != null and s.height == Turtle.UP, "%s rides %d m above the sea" % [s.title, int(s.height)])
	p._bare = -200.0
	p.flight.altitude = s.height + 20.0
	c.hold(p)
	ok(c.on_deck == s and p.flight.ground == s.height, "its back is your ground")
	ok(t.bump(Vector3(0, -60, 420)) != "" and t.bump(Vector3(0, 30, 420)) == "", "its shell is solid, the air above it is not")
	ok(t.bump(Vector3(0, -30, -680)) != "", "so is its head")
	for z in range(-900, 901, 15): if t.bump(Vector3(0, 45, z)) != "": ok(false, "the way in is blocked at %d" % z)
	for i in 600: t.step(0.1)
	ok(t._head.rotation.length() < 0.8 and t._head.position.is_finite(), "it looks around")
	ok(s.guards.all(func(u: Unit) -> bool: return u.spec.move != "land"), "no tanks on its back")
	print("PASS" if fails == 0 else "FAIL")
	quit(fails)
