class_name Pilot
extends RefCounted
## The test pilot: set manoeuvres for pictures and for the full-lap check.


static func get_pilot(what: String, pl: Player) -> Callable:
	var f := pl.flight
	match what:
		"low": # skim the ground or sea
			return func(p: Player) -> void: _hold(p.flight, maxf(p.flight.ground, p.flight.water) + 9.0)
		"skim":
			return func(p: Player) -> void: _hold(p.flight, p.flight.water + 4.0)
		"level":
			var h := f.altitude
			return func(p: Player) -> void: _hold(p.flight, h)
		"boost":
			var h2 := f.altitude
			return func(p: Player) -> void:
				_hold(p.flight, h2)
				p.flight.throttle = 1.0
				p.flight.faster = p.time > 0.6
		"turn":
			return func(p: Player) -> void:
				p.flight.turn = 1.0
				p.flight.pitch = 0.5
		"seacrash":
			return func(p: Player) -> void:
				p.flight.pitch = -0.4 if p.flight.forward().y > -0.2 else 0.0
				if p.flight.altitude < p.flight.water + 3.0: p.flight.wreck("Hit the water badly")
		"reef": # explore just above the sea floor
			return func(p: Player) -> void:
				p.flight.throttle = 0.25
				_hold(p.flight, minf(p.flight.ground + 20.0, -9.0))
		"crash": # fly into the ground ahead
			return func(p: Player) -> void: p.flight.pitch = -0.5 if p.flight.forward().y > -0.35 else 0.0
		"trees": # low through the forest until something gives
			return func(p: Player) -> void: _hold(p.flight, p.flight.ground + 9.0)
		"stall":
			return func(p: Player) -> void:
				p.flight.slower = true
				p.flight.pitch = 1.0
		"shoot":
			return func(p: Player) -> void:
				_hold(p.flight, maxf(p.flight.water, p.flight.ground) + 60.0)
				p.look_yaw = 0.35
				p.look_pitch = -0.12
				p.guns.firing = true
		"roll":
			return func(p: Player) -> void:
				if p.time > 1.6 and p.time < 1.65:
					p.flight.barrel_roll(1.0)
		"dive":
			return func(p: Player) -> void:
				p.flight.throttle = 0.35
				p.flight.pitch = -1.0 if p.flight.forward().y > -0.7 and p.flight.altitude > 0.0 else (0.6 if p.flight.altitude < -14.0 and p.flight.forward().y < 0.05 else 0.0)
		"land": # settle onto the ground and stop
			return func(p: Player) -> void:
				var fl := p.flight
				fl.slower = fl.vel.length() > 78.0 or fl.mode == Flight.Mode.LANDED
				fl.faster = fl.vel.length() < 72.0 and fl.mode != Flight.Mode.LANDED
				if fl.mode != Flight.Mode.LANDED:
					# come down steadily, then almost level off just above the ground
					var up := fl.altitude - fl.ground
					var sink := -clampf(up * 0.16, 2.0, 12.0)
					fl.pitch = clampf(((sink - fl.vel.y) * 0.02 - fl.omega.x * 0.5) * 3.0, -1.0, 1.0)
				else:
					fl.pitch = 0.0
		"space": # nose slightly down, looking back at the planet
			return func(p: Player) -> void: p.flight.pitch = clampf((-0.5 - p.flight.forward().y) * 4.0, -1.0, 1.0)
		"lap": # climb, cruise once around the planet, and come back down where it started
			return func(p: Player) -> void:
				var fl := p.flight
				var whole := TAU * p.frame.radius
				var done := p.lap > whole * 0.985
				fl.faster = not done
				fl.slower = done and fl.vel.length() > 200.0
				_hold(fl, 1500.0 if done else 17000.0)
	return func(_p: Player) -> void: pass


static func _hold(f: Flight, h: float) -> void:
	var climb := clampf((h - f.altitude) * 0.02 - f.vel.y * 0.012, -0.5, 0.6)
	f.pitch = clampf((climb - f.forward().y) * 5.0, -1.0, 1.0)
