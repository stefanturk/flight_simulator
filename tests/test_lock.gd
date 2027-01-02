extends SceneTree
## Locking on and your missiles, without graphics. Run: TEST=test_lock tools/battles.sh
const W := preload("res://tests/test_war.gd")
var fails := 0

func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	fails += int(not c)

func _initialize() -> void:
	await process_frame
	seed(4)
	var p := Player.new()
	p.frame = PlanetFrame.new()
	var land := W.FlatGround.new()
	land.level = -200.0
	p.terrain = land
	p.ocean = W.CalmSea.new()
	p.cam = Camera3D.new()
	p.flight.altitude = 900.0
	for n: Node in [land, p.cam, p]: root.add_child(n)
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 900.0)
	await process_frame
	var here := [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]]
	var put := func(x: float, z: float) -> Unit:
		var u := p.war.add("fighter", Unit.Team.RAIDERS, Unit.spot(p.frame, here, x, z, 900.0), Vector3(0, 0, -1), Color.BLACK, Color.RED)
		u.hp = 1e6
		return u
	var one: Unit = put.call(0.0, -1800.0)
	var two: Unit = put.call(500.0, -2000.0)
	for i in 190: p.step(1.0 / 60.0)
	ok(p.war.mark != null and p.war.lock >= 1.0, "flying toward an enemy locks on by itself")
	var first := p.war.mark
	p.war.next_mark()
	ok(p.war.mark != first and p.war.lock == 0.0, "Tab moves to the other one")
	for i in 180: p.step(1.0 / 60.0)
	ok(p.war.mark != first and p.war.lock >= 1.0, "and it stays there and locks")
	p.war.next_mark()
	ok(p.war.mark == first, "Tab again goes back")
	for u: Unit in [one, two]: p.war.drop(u)
	# your missile against your own plane at every speed
	for speed: float in [130.0, 280.0, 425.0]:
		p.war.clear_shots()
		p.flight.vel = Vector3(0, 0, -speed)
		p.flight.fuel = 1.0
		p.war.fire_missile()
		var m := p.war.missiles[0]
		var gap := []
		var hold := speed
		for i in 60:
			p.flight.vel = p.flight.vel.normalized() * hold
			p.step(1.0 / 60.0)
			if i in [14, 59]: gap.append(m.pos.distance_to(p.war.me()))
		ok(gap[0] > 30.0 and gap[1] > 200.0, "at %.0f m/s the missile is %.0f m ahead after a quarter second, %.0f m after one, doing %.0f m/s" % [speed, gap[0], gap[1], m.vel.length()])
	# and it still hits what it is locked on to
	p.war.clear_shots()
	p.flight.vel = Vector3(0, 0, -130)
	here.assign([p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]])
	var ahead := p.frame.dir_to_planet(Vector3(300, p.frame.radius + 900.0, -1500))
	var u := p.war.add("fighter", Unit.Team.RAIDERS, [float(ahead.x), float(ahead.y), float(ahead.z)], Vector3(0, 0, -1), Color.BLACK, Color.RED)
	u.hp = 1e6
	for i in 180: p.step(1.0 / 60.0)
	var full := u.hp
	ok(p.war.mark == u and p.war.lock >= 1.0, "locked again")
	p.war.fire_missile()
	var shot := p.war.missiles[-1]
	var least := 1e9
	for i in 360:
		p.step(1.0 / 60.0)
		if shot in p.war.missiles: least = minf(least, shot.pos.distance_to(u.pos))
	print("      closest %.0f m, fooled %s, lived %.1f s, hit for %.0f" % [least, shot.fooled, shot.age, full - u.hp])
	ok(u.hp < full - 45.0, "a locked missile hits a fighter")
	# close shots arrive, far ones are often shaken off, and a better motor helps
	ok(War.far_miss(900.0) == 0.0 and War.far_miss(2800.0) > 0.5 and War.far_miss(2800.0, 4) < 0.25, "fired from 0.9 km none miss, from 2.8 km %d%% do, %d%% with the best motor" % [War.far_miss(2800.0) * 100.0, War.far_miss(2800.0, 4) * 100.0])
	# the harder a gun hits, the less it turns toward what you mark
	var helps := [Gear.FIRST, Gear.FAMILIES.rail, Gear.SNIPER].map(func(g: Dictionary) -> float: return Guns.help_of(g))
	ok(helps[0] > helps[1] and helps[1] > helps[2] and helps[2] > 0.0, "aim help falls with power: %s" % [helps])
	# the long gun charges, fires once, and cools
	p.war.clear_shots()
	p.guns.use(Gear.SNIPER.duplicate())
	p.guns.rounds.clear()
	p.guns._wait = 0.0
	var fired := []
	for i in 60 * 10:
		p.guns.firing = true
		var had := p.guns.rounds.size()
		p.step(1.0 / 60.0)
		if p.guns.rounds.size() > had: fired.append(i / 60.0)
	ok(fired.size() == 2 and float(fired[0]) > 1.2 and float(fired[1]) - float(fired[0]) > 6.0, "the Longshot fires at %s s" % [fired])
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
