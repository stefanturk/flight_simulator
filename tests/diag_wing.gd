extends "res://tests/test_campaign.gd"
## Nine fights, three wingmen against three raiders: how many are left after 9, 18, 27, 36, 45 s. Run: TEST=diag_wing tools/battles.sh
func _initialize() -> void:
	await process_frame
	for sd in 9:
		seed(sd)
		Galaxy.wing = []
		for i in 3: Galaxy.new_pilot()
		var w: Array = await _world(7, 60.0)
		var p: Player = w[0]
		var c: Campaign = w[1]
		c.sites = []
		p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 660.0)
		_fly(p, 12.0)
		var foes: Array[Unit] = []
		for i in 3: foes.append(p.war.add("fighter", Unit.Team.RAIDERS, Unit.spot(p.frame, [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]], -300.0 + i * 300.0, -1500.0, 700.0), Vector3(0, 0, 1), Color.BLACK, Color.RED))
		var line := ""
		for i in 45:
			_fly(p, 1.0)
			if i % 9 == 8: line += " | %d left" % c._left(foes)
		for u in foes: if is_instance_valid(u) and u.alive: line += " foe hp %.0f %.0fm %s" % [u.hp, u.pos.distance_to(p.war.me()), u.mood]
		for u in c.wing: if is_instance_valid(u): line += " W %s hunt %s %.0fm hp%.0f" % [u.mood, u.hunting, u.pos.distance_to(p.war.me()), u.hp]
		print(sd, line)
		for n: Node in [c, p, w[2]]: n.free()
	quit()
