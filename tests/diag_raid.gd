extends "res://tests/test_campaign.gd"
## How long a raid lasts, and who wins it. Run: TEST=diag_raid tools/battles.sh
func _initialize() -> void:
	await process_frame
	for who: String in ["fighting"]:
		for n in 2:
			var w: Array = await _world(7, 60.0)
			var p: Player = w[0]
			var c: Campaign = w[1]
			var s := c.sites[n * 2]
			seed(n + 1)
			_go(p, c, s, 4500.0)
			var tally := [0, 0, 0]
			c.war.killed.connect(func(u: Unit, mine: bool) -> void: if u.wave > 0: tally[0 if mine else 1] += 1)
			p.autopilot = Pilot.get_pilot("fight", p) if who == "fighting" else func(x: Player) -> void:
				Pilot._hold(x.flight, 1400.0)
				x.flight.turn = 0.5
			var began := -1.0
			var ends := -1.0
			var marks := []
			var last := 0
			for i in 60 * 200:
				p.step(1.0 / 60.0)
				if p.flight.mode == Flight.Mode.WRECKED and p.dead_for > 1.0:
					tally[2] += 1
					p.rewind()
				if s.wave != last:
					marks.append("%.0f" % p.time)
					last = s.wave
				if s.wave > 0 and began < 0.0: began = p.time
				if s.state != "busy" and began > 0.0:
					ends = p.time
					break
			print("%s, %s: raid from %.0f to %.0f s (waves at %s), you downed %d, others %d, you died %d times, state %s" % [who, s.title, began, ends, ", ".join(marks), tally[0], tally[1], tally[2], s.state])
			for x: Node in [c, p, p.cam, w[2]]: x.queue_free()
			await process_frame
	quit()
