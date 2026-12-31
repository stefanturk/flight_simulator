extends "res://tests/test_campaign.gd"
## The pilot who keeps coming back.

func _initialize() -> void:
	_story.call_deferred()


func _story() -> void:
	Galaxy.make()
	Galaxy.wing = []
	Rival.tale = {}
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var r := Rival.new()
	p.add_child(r)
	r.setup(p)
	p.rival = r
	_go(p, c, c.sites[0], 9000.0)
	p.flight.altitude = 900.0
	r.come()
	ok(r.here() and r.unit.title == Rival.NAME, "they come, %.0f m away" % r.unit.pos.distance_to(p.war.me()))
	var near := 1e9
	var hurt := 0.0
	var shots := 0
	var moods := {}
	seed(3)
	for i in 60 * 75: # they are meant to miss a lot
		p.hull = 1000.0
		p.step(1.0 / 60.0)
		hurt += maxf(1000.0 - p.hull, 0.0)
		if r.here() and i % 60 == 0: print("  %d s: %.0f m, %.0f above, nose off %.2f, %.0f m/s, %s" % [i / 60, r.unit.pos.distance_to(p.war.me()), r.unit.pos.y - p.flight.altitude, r.unit.vel.angle_to(p.war.me() - r.unit.pos), r.unit.vel.length(), r.unit.mood])
		if r.here():
			moods[r.unit.mood] = int(moods.get(r.unit.mood, 0)) + 1
			shots = maxi(shots, p.war.rounds.filter(func(x: Array) -> bool: return x[3] == Unit.Team.RAIDERS).size())
		if r.here(): near = minf(near, r.unit.pos.distance_to(p.war.me()))
	print("  moods %s, most rounds in the air %d, missiles %d, mode %d, height %.0f" % [moods, shots, p.war.missiles.size(), p.flight.mode, p.flight.altitude])
	ok(near < 700.0 and hurt > 0.0, "and fight: %.0f m close, %.0f damage in 75 s to somebody flying straight" % [near, hurt])
	# beaten, then undone by going back in time
	if not r.here(): r.come()
	p.war.cause = "missile"
	var t := p.war.clock
	p.war.hurt_unit(r.unit, 999.0, 0)
	ok(Rival.level() == 1 and Rival.tale.last == "missile" and r.takes("missile") < 1.0 and r.takes("guns") == 1.0, "beaten once, and ready for missiles next time")
	p.war.clock = t - 1.0
	r.update(0.016)
	ok(Rival.level() == 0, "going back in time undoes it")
	# all the way to friendship
	for n in Rival.FIGHTS:
		if is_instance_valid(r.unit): r._leave()
		r.come()
		ok(r.helpers.size() == clampi(n - 2, 0, 2) and r.unit.hp > 90.0 + 30.0 * n, "visit %d: %.0f hull, %d helpers" % [n + 1, r.unit.hp, r.helpers.size()])
		if n == 3:
			var m := p.war.launch(r.unit.pos + Vector3(0, 0, 300), r.unit.vel, Vector3.FORWARD, 0, r.unit, false)
			r._flare_in = 0.0
			r.update(0.016)
			ok(m.fooled, "flares fool your missile")
		p.war.cause = "guns"
		p.war.hurt_unit(r.unit, 9999.0, 0)
	ok(Rival.ally() and Galaxy.wing.size() == 1 and Galaxy.wing[0].name == Rival.NAME, "after %d fights they fly with you" % Rival.FIGHTS)
	r._leave()
	r._in = 0.0
	r.update(0.016)
	ok(not r.here(), "and never attack again")
	var kept: Dictionary = JSON.parse_string(JSON.stringify(Rival.tale))
	Rival.tale = kept
	ok(Rival.ally(), "it is saved")
	# losing
	Rival.tale = Rival.fresh()
	Galaxy.wing = []
	r.come()
	p.flight.wreck("Shot down")
	r.update(0.016)
	ok(int(Rival.tale.lost) == 1 and r.unit.leaving, "when they win they go home and say so")
	print("PASS" if fails == 0 else "FAILED %d" % fails)
	quit(fails)
