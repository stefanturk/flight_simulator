extends "res://tests/test_campaign.gd"
## Bombs, the turret, the force field, being left alone on the ground, stunts, and surprises.

func _initialize() -> void:
	_extras.call_deferred()


func _extras() -> void:
	Galaxy.make()
	seed(5)
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var s := c.sites[0]
	var war := p.war
	Galaxy.upgrades = {}
	p.take_gear()
	c.reach = 1.0 # nothing wakes by itself
	var put := func(kind: String, x: float, z: float, up: float) -> Unit:
		var d := p.frame.dir_to_planet(Vector3(x, p.frame.radius + up, z))
		return war.add(kind, Unit.Team.RAIDERS, [float(d.x), float(d.y), float(d.z)], Vector3.FORWARD, Color.BLACK, Color.RED)
	var level := func(alt: float, speed: float) -> void:
		p.flight.mode = Flight.Mode.FLY
		p.flight.altitude = alt
		p.flight.basis = Basis.IDENTITY
		p.flight.vel = Vector3(0, 0, -speed)
		p.flight.omega = Vector3.ZERO
	# damage stays while you fly, however long
	level.call(900.0, 150.0)
	p.hull = 40.0
	p._safe_for = 99.0
	for i in 60 * 20: p.step(1.0 / 60.0)
	ok(absf(p.hull - 40.0) < 0.01, "twenty seconds of flying repair nothing: %.0f" % p.hull)
	# bombs
	var used := false
	for alt: float in [250.0, 900.0]:
		for x: float in [0.0, 45.0]:
			_go(p, c, s, 9000.0)
			level.call(alt, 160.0)
			war.bombs.left = 2.0
			var ahead := -160.0 * Bombs.fall_time(alt - 60.0, 0.0) - 120.0
			var tank: Unit = put.call("tank", x, ahead, 60.0)
			tank.ground = 60.0
			tank.home = tank.at.duplicate()
			p.step(1.0 / 60.0)
			var seen := war.bombs.aim == tank
			war.bombs.drop()
			used = war.bombs.left == 1.0
			for i in 60 * 16:
				p.hull = 100.0
				p.step(1.0 / 60.0)
				if war.bombs.falling.is_empty(): break
			ok(seen and not tank.alive, "from %.0f m a bomb finds a tank %.0f m to the side" % [alt, x])
			war.drop(tank)
	ok(used, "one bomb used each time")
	# the turret
	for has: int in [0, 2]:
		Galaxy.upgrades = {"gunner": has}
		p.take_gear()
		level.call(900.0, 150.0)
		var foe: Unit = put.call("heavy", 120.0, 260.0, 960.0)
		foe.spec = foe.spec.duplicate()
		foe.spec.g = 0.4
		var full := foe.hp
		for i in 60 * 5:
			p.hull = 100.0
			p.step(1.0 / 60.0)
			if not foe.alive or foe.falling >= 0.0: break
		if has == 0: ok(foe.hp == full, "without a turret nothing shoots back")
		else: ok(foe.hp < full - 12.0, "the turret hits a plane behind you: %.0f of %.0f left" % [foe.hp, full])
		if has == 2:
			foe.hp = 1.0
			var rich := Galaxy.salvage
			var red := 0.0
			for i in 240:
				p.step(1.0 / 60.0)
				red = maxf(red, p.ship.kit.fired)
				if not foe.alive or foe.falling >= 0.0: break
			ok(red > 0.5 and (not foe.alive or foe.falling >= 0.0), "its barrels glow when it shoots, and it finishes the plane off; you have %d credits more" % (Galaxy.salvage - rich))
		ok(p.ship.kit.turret.visible == (has > 0), "and you can see it" if has else "and none is on the plane")
		war.clear_shots()
		war.drop(foe)
	# force field
	Galaxy.upgrades = {"shield": 2}
	p.take_gear()
	p.hull = 100.0
	p.field = p.field_most
	p.hurt(20.0, Vector3(50, 900, 0))
	ok(p.hull == 100.0 and absf(p.field - 4.0) < 0.1, "the field takes 20 and has %.0f left" % p.field)
	p.hurt(30.0, Vector3(50, 900, 0))
	ok(p.hull < 90.0 and p.field == 0.0, "then the hull takes the rest: %.0f" % p.hull)
	level.call(900.0, 150.0)
	for i in 60 * 17: p.step(1.0 / 60.0)
	ok(p.field == p.field_most and p.hull < 90.0, "it comes back, the hull does not")
	# left alone on the ground, until you shoot
	Galaxy.upgrades = {}
	p.take_gear()
	_land(p, c, s)
	p.autopilot = func(x: Player) -> void: x.flight.faster = false
	var fighter: Unit = put.call("fighter", 0.0, 900.0, 700.0)
	p._shot_at = -99.0
	for i in 120: war._pick(fighter, 1.0 / 60.0)
	ok(p.resting() and not (fighter.hunting and fighter.target == null), "parked, nobody hunts you")
	p._shot_at = p.time
	for i in 120: war._pick(fighter, 1.0 / 60.0)
	ok(fighter.hunting and fighter.target == null, "shoot from the ground and they do")
	war.drop(fighter)
	# a wing comes back in town
	c._stand_down(s)
	s.state = "friend"
	p.flight.lost_wing = 1.0
	p.hull = 60.0
	for i in 60 * 10: c.update(1.0 / 60.0)
	ok(p.hull == 100.0 and p.flight.lost_wing == 0.0, "a town builds you a new wing")
	# waves pay once
	Galaxy.salvage = 0
	c._pay_wave(s, 1)
	c._pay_wave(s, 1)
	ok(Galaxy.salvage == 20, "a wave pays %d, once" % Galaxy.salvage)
	# stunts
	Galaxy.salvage = 0
	level.call(p.flight.ground + 30.0, 130.0)
	p.flight.basis = Basis(Vector3.BACK, PI)
	for i in 130: p.stunts.update(1.0 / 60.0, p)
	ok(Galaxy.salvage == 10, "low and upside down pays %d" % Galaxy.salvage)
	p.stunts.did(p, "Another", 10)
	ok(Galaxy.salvage == 30, "a second one in a row counts double")
	# surprises
	var x := Surprises.new()
	p.add_child(x)
	await x.setup(p, Galaxy.stars[16])
	_go(p, c, s, 9000.0)
	level.call(900.0, 170.0)
	x.call_gold(p)
	var from := x.gold.pos.distance_to(war.me())
	for i in 60 * 6:
		p.hull = 100.0
		p.step(1.0 / 60.0)
	ok(x.gold.vel.length() > 130.0 and x.gold.pos.y > 200.0, "the golden raider runs: %.0f m ahead, then %.0f, at %.0f m/s" % [from, x.gold.pos.distance_to(war.me()), x.gold.vel.length()])
	Galaxy.salvage = 0
	war.hurt_unit(x.gold, 999.0, 0)
	ok(Galaxy.salvage == Surprises.GOLD_PAY, "and pays %d" % Galaxy.salvage)
	x.come(p)
	var guns := Galaxy.plans.size()
	for i in 60 * 5:
		p.step(1.0 / 60.0)
		x.update(1.0 / 60.0, p)
	ok(x.state == "here" and x.saucer.position.distance_to(war.me()) < 90.0, "the visitor flies beside you, %.0f m away" % x.saucer.position.distance_to(war.me()))
	for i in 3:
		p.flight.events.append(&"barrel_roll")
		x.update(1.0 / 60.0, p)
		p.flight.events.clear()
	ok(Galaxy.plans.size() == guns + 1 and x.state == "leaving", "three rolls and it draws you the %s" % Galaxy.plans[-1].gear.name)
	for i in 60 * 3: x.update(1.0 / 60.0, p)
	ok(x.state == "away" and not x.saucer.visible, "then it is gone")
	x.wreck_at = Unit.spot(p.frame, [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]], 0.0, -80.0, 0.0)
	p.flight.altitude = 40.0
	Galaxy.salvage = 0
	x.update(1.0 / 60.0, p)
	ok(x.wreck_met and Galaxy.salvage > 0, "the drowned ship pays %d" % Galaxy.salvage)
	print("FAIL" if fails else "PASS")
	quit()
