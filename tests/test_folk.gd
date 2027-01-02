extends "res://tests/test_campaign.gd"
## Civilians, skyways, and the law, without graphics.

func _initialize() -> void:
	_folk.call_deferred()


func _folk() -> void:
	Galaxy.make()
	seed(5)
	Galaxy.upgrades = {}
	Galaxy.abilities = []
	Galaxy.salvage = 100
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	p.war.locals_hostile = false
	c.reach = 1.0
	var sky := Skyway.new()
	root.add_child(sky)
	await sky.setup(c)
	p.skyway = sky
	var folk := Folk.new()
	root.add_child(folk)
	p.folk = folk
	folk.setup(p)
	folk._stolen_in = 1e9
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base")
	ok(sky.links.size() >= 2 and sky.links.all(func(x: Skyway.Link) -> bool: return x.long < Skyway.LONGEST * 1.3), "%d towns, %d skyways" % [towns.size(), sky.links.size()])
	var l := sky.links[0]
	var steep := 0.0
	var low := 1e9
	for i in l.high.size() - 1: steep = maxf(steep, absf(l.high[i + 1] - l.high[i]) / l.step)
	for i in range(8, l.high.size() - 8): low = minf(low, l.high[i] - l.land[i])
	ok(steep < 0.125 and low > 20.0, "%.1f km long, at most %.0f%% steep, at least %.0f m clear" % [l.long / 1000.0, steep * 100.0, low])
	# stand over the middle of the road
	var mid := l.dirs.size() / 2
	var over := func(up: float, side: float) -> void:
		for go in 3:
			l.world.clear()
			var a := sky.along(l, mid * l.step + 40.0)
			var q: Vector3 = a[0] + a[3] * side
			p.frame.advance(q.x, q.z, 0.0)
		l.world.clear()
		var b := sky.along(l, mid * l.step + 40.0)
		sky._look = 0
		p.flight.mode = Flight.Mode.FLY
		p.flight.altitude = (b[0] as Vector3).y + up
		p.flight.basis = Basis.looking_at((b[1] as Vector3).slide(Vector3.UP).normalized())
		p.flight.vel = -p.flight.basis.z * 95.0
		p.flight.omega = Vector3.ZERO
		p.hull = 100.0
		sky.hold(p)
	over.call(8.0, 0.0)
	ok(sky.on_it and absf(p.flight.ground - (p.flight.altitude - 8.0)) < 0.3, "over the road, the road is the ground")
	over.call(8.0, 30.0)
	ok(not sky.on_it and p.flight.mode == Flight.Mode.FLY, "30 m to the side it is not")
	over.call(-12.0, 0.0)
	ok(sky.under and p.flight.mode == Flight.Mode.FLY, "you can fly under it")
	over.call(-1.8, 0.0)
	ok(p.flight.mode == Flight.Mode.WRECKED, "but not through it: %s" % p.flight.wreck_reason)
	p._clear_wreck()
	for k in [mid, mid + 1]: if k % 2 == 0: mid = k
	over.call(0.0, 0.0)
	p.frame.advance(sky.point(l, mid).x, sky.point(l, mid).z, 0.0)
	p.flight.mode = Flight.Mode.FLY
	p.flight.altitude = l.high[mid] - 12.0
	l.world.clear()
	sky.hold(p)
	ok(p.flight.mode == Flight.Mode.WRECKED, "or through a leg: %s" % p.flight.wreck_reason)
	p.flight.wreck_reason = ""
	# land on it
	over.call(1.0, 0.0)
	p.flight.mode = Flight.Mode.LANDED
	p.flight.vel = -p.flight.basis.z * 30.0
	p.autopilot = func(x: Player) -> void:
		x.flight.faster = false
		x.flight.slower = x.flight.vel.length() > 1.0 and not x.flight.backing
	for car in folk.cars: car.u = l.long * 0.02 # clear the road first
	for i in 60 * 4: p.step(1.0 / 60.0)
	ok(p.flight.mode == Flight.Mode.LANDED and sky.on_it and p.flight.altitude > l.land[mid] + 20.0, "you can land on it: %.0f m up, %.1f m/s, hull %.0f" % [p.flight.altitude - l.land[mid], p.flight.vel.length(), p.hull])
	var one := folk.cars[0]
	one.dead = -1.0
	one.way = 1.0
	one.now = 25.0
	one.u = l.cursor * l.step - 160.0
	for i in 60 * 9: p.step(1.0 / 60.0)
	ok(one.now < 0.1 and one.dead < 0.0 and one.pos.distance_to(p.war.me()) > 6.0, "cars stop behind you: %.0f m away, %.1f m/s" % [one.pos.distance_to(p.war.me()), one.now])
	# from both sides, fast, in both lanes: they all stop, and in a row
	for i in 12:
		var car := folk.cars[i]
		car.dead = -1.0
		car.way = 1.0 if i % 2 else -1.0
		car.lane = 1.9 if i % 4 < 2 else 5.0
		car.now = 45.0
		car.u = l.cursor * l.step - car.way * (150.0 + 25.0 * i)
	var closest := 1e9
	for i in 60 * 20:
		p.step(1.0 / 60.0)
		for j in 12: closest = minf(closest, folk.cars[j].pos.distance_to(p.war.me()))
	var tight := 1e9
	for i in 12: for j in i: if folk.cars[i].way == folk.cars[j].way and folk.cars[i].lane == folk.cars[j].lane: tight = minf(tight, folk.cars[i].pos.distance_to(folk.cars[j].pos))
	for i in 12: if folk.cars[i].now >= 0.5: print("      still rolling: car %d way %.0f lane %.1f now %.1f gap %s, %.0f m away, dead %.1f" % [i, folk.cars[i].way, folk.cars[i].lane, folk.cars[i].now, folk._gaps.get(folk.cars[i]), folk.cars[i].pos.distance_to(p.war.me()), folk.cars[i].dead])
	ok(closest > 7.0 and range(12).all(func(i: int) -> bool: return folk.cars[i].now < 0.5), "twelve cars all stop, the nearest %.0f m from you" % closest)
	ok(tight > 4.0, "one behind the other, %.0f m apart" % tight)
	# too late to stop: it hits you, and you feel it
	for i in 12: folk.cars[i].u = l.long * 0.02
	p.step(1.0 / 60.0)
	one.way = 1.0
	one.lane = 1.9
	one.now = 45.0
	one.pos = Vector3(0, -1e6, 0)
	var spot := l.cursor * l.step
	for i in range(-60, 61): if (sky.along(l, l.cursor * l.step + i)[0] as Vector3).distance_to(p.war.me()) < (sky.along(l, spot)[0] as Vector3).distance_to(p.war.me()): spot = l.cursor * l.step + i
	one.u = spot - 14.0
	var from := [p.frame.up_dir()]
	var whole := p.hull
	for i in 60 * 3: p.step(1.0 / 60.0)
	var moved_ := (from[0] as Vector3).angle_to(p.frame.up_dir()) * p.frame.radius
	ok(moved_ > 0.8 and moved_ < 25.0 and p.hull < whole, "a car that comes too late shoves you %.1f m, hull %.0f to %.0f" % [moved_, whole, p.hull])
	# hitting people
	p.autopilot = func(x: Player) -> void: x.flight.faster = false
	Galaxy.salvage = 100
	var clock := p.war.clock
	folk._cells_at = -1
	ok(folk.struck(one.pos + Vector3(0, 40, 0), one.pos - Vector3(0, 4, 0), 50.0) and one.dead >= 0.0, "a shot hits a car")
	ok(Galaxy.salvage == 100 and p.law.stars() == 1 and p.law.wanted, "which is free, and worth %d star" % p.law.stars())
	p.war.clock = clock - 1.0 # as rewinding does
	p.law.update(0.0, p)
	ok(Galaxy.salvage == 100 and one.dead < 0.0 and p.law.stars() == 0, "going back in time takes it back")
	p.war.clock = clock
	p.war.locals_hostile = true
	folk._cells_at = -1
	folk.struck(one.pos + Vector3(0, 40, 0), one.pos - Vector3(0, 4, 0), 50.0)
	ok(Galaxy.salvage == 100 + Law.LOOT.car and p.law.stars() == 1, "at war it also pays %d" % (Galaxy.salvage - 100))
	p.war.locals_hostile = false
	# a balloon and an airship
	var b := folk.balloons[0]
	b.pos = Vector3(0, 500, -300)
	b.node.visible = true
	Galaxy.salvage = 200
	ok(not folk.struck(Vector3(30, 508, -260), Vector3(30, 508, -340), 0.1), "a near miss is a miss")
	p.war.fx.heard.clear()
	folk.struck(Vector3(0, 495, -260), Vector3(0, 495, -300), 0.1) # the basket, with the weakest shot there is
	ok(p.war.fx.heard.any(func(x: Array) -> bool: return x[0] == "air"), "and it explodes")
	ok(b.dead >= 0.0 and Galaxy.salvage == 200, "a balloon bursts for free")
	var a := folk.ships[0]
	a.pos = Vector3(0, 900, -600)
	a.rot = Basis.IDENTITY
	a.node.visible = true
	var shots := 0
	while a.dead < 0.0 and shots < 500:
		shots += 1
		folk.struck(Vector3(60, 900, -600), Vector3(0, 900, -600), 5.0)
	ok(shots > 10 and shots < 30 and p.law.stars() >= 2, "an airship takes %d rounds: %d stars" % [shots, p.law.stars()])
	# the police
	p.flight.mode = Flight.Mode.FLY
	p.flight.altitude = 1500.0
	p.flight.vel = Vector3(0, 0, -160)
	p.flight.basis = Basis.IDENTITY
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 1500.0)
	for i in 60 * 12:
		p.hull = 100.0
		p.step(1.0 / 60.0)
	ok(p.law.police.size() >= 2 and p.law.police[0].hunting and p.law.police[0].target == null, "%d police planes hunt you" % p.law.police.size())
	Galaxy.salvage = 100
	var hot := p.law.heat
	p.war.hurt_unit(p.law.police[0], 999.0, Unit.Team.YOU)
	ok(Galaxy.salvage == 100 and p.law.heat > hot, "shooting one down costs nothing and makes it hotter: %.1f" % p.law.heat)
	p.law._quiet = 99.0
	for u in p.law.police.duplicate(): p.war.drop(u)
	p.law._more = 1e9
	for i in 60 * 100:
		p.law.update(1.0 / 60.0, p)
	ok(not p.law.wanted and p.law.stars() == 0, "stay away long enough and they give up")
	p.law.heat = 2.4
	p.law.wanted = true
	Galaxy.salvage = 100
	c._stand_down(towns[0])
	towns[0].state = "friend"
	_land(p, c, towns[0])
	p.autopilot = func(x: Player) -> void:
		x.flight.faster = false
		x.flight.slower = false
	for i in 30: p.step(1.0 / 60.0)
	ok(not p.law.wanted and Galaxy.salvage == 100, "or land in a town and hide")
	# town traffic keeps to the streets
	for i in 60 * 20: folk._step_town(1.0 / 60.0)
	var good := true
	for car in folk.town_cars:
		var q: Vector3 = towns[0].node.transform.affine_inverse() * car.pos
		if absf(q.x) < 50.0 or Layout.far(towns[0], Vector2(q.x, q.z)) > 1.2: good = false
	ok(good, "%d cars drive in %s and none is on the runway" % [folk.town_cars.size(), towns[0].title])
	# too much
	for i in 12: p.law.did(p, "building")
	ok(not p.war.locals_hostile and p.law.stars() == 5, "five stars is the most, and the world still loves you")
	_law_ways(p, c, towns[0])
	p.war.locals_hostile = false
	# a stolen car
	p.law.heat = 0.0
	_go(p, c, towns[0], 9000.0)
	folk._road = l
	folk.steal()
	Galaxy.salvage = 0
	folk._crash(folk.stolen)
	ok(Galaxy.salvage == 0 and p.law.stars() == 0 and p.war.missiles_left == War.carry("missile"), "stopping a stolen car fills you up")
	print("FAIL" if fails else "PASS")
	quit(fails)


## People on foot, tanks, boats, submarines, and WASTED.
func _law_ways(p: Player, c: Campaign, t: Campaign.Site) -> void:
	for u in p.law.police.duplicate(): p.war.drop(u)
	p.law.police.clear()
	p.law.heat = 0.0
	p.law.wanted = false
	var folk := p.folk
	_go(p, c, t, 900.0)
	p.flight.mode = Flight.Mode.FLY
	for i in 5: folk._step_town(1.0 / 60.0)
	var walker: Folk.Car = null
	for x in folk.town_cars: if x.foot and x.dead < 0.0: walker = x
	folk._cells_at = -1
	folk.struck(walker.pos + Vector3(0, 20, 0), walker.pos - Vector3(0, 2, 0), 0.1)
	ok(walker.dead >= 0.0 and p.law.stars() == 1, "a scratch on somebody walking: %d star" % p.law.stars())
	for want: Array in [[60.0, false, "police_tank"], [-60.0, false, "police_boat"], [-60.0, true, "police_sub"]]:
		p.law.police.clear()
		p.flight.ground = want[0]
		p.law.sunken = want[1]
		for i in 2: p.law._send_low(p, i)
		ok(p.law.police.any(func(u: Unit) -> bool: return u.kind == want[2]), "over %s they send a %s" % ["land" if want[0] > 0.0 else "a sunken city" if want[1] else "the sea", want[2]])
		for u in p.law.police: p.war.drop(u)
	p.law.police.clear()
	p.law.sunken = false
	p.law.hit_at = p.war.clock
	p.dead_for = 0.0
	p.flight.mode = Flight.Mode.WRECKED
	ok(p.law.wasted(p), "brought down by them you are WASTED")
	p.law.hit_at = p.war.clock - 60.0
	ok(not p.law.wasted(p), "but not when you simply crash")
	p.flight.mode = Flight.Mode.FLY
