class_name Pilot
extends RefCounted
## The test pilot: set manoeuvres for pictures and for the full-lap check.


static func get_pilot(what: String, pl: Player) -> Callable:
	var f := pl.flight
	match what:
		"low": # skim the ground or sea
			f.wings_open = true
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
				p.flight.boost = p.time > 0.6
				p.flight.wings_open = false
		"turn":
			return func(p: Player) -> void:
				p.flight.turn = 1.0
				p.flight.pitch = 0.5
		"roll":
			return func(p: Player) -> void:
				if p.time > 1.6 and p.time < 1.65:
					p.flight.barrel_roll(1.0)
		"dive":
			return func(p: Player) -> void:
				p.flight.wings_open = p.flight.mode == Flight.Mode.WATER
				p.flight.pitch = -1.0 if p.flight.forward().y > -0.7 and p.flight.altitude > 0.0 else (0.6 if p.flight.altitude < -14.0 and p.flight.forward().y < 0.05 else 0.0)
		"land": # settle onto the ground and stop
			return func(p: Player) -> void:
				var fl := p.flight
				fl.brake = fl.vel.length() > 45.0
				if fl.mode != Flight.Mode.LANDED:
					_hold(fl, fl.ground + (6.0 if fl.altitude - fl.ground > 12.0 else -4.0))
		"space": # nose slightly down, looking back at the planet
			return func(p: Player) -> void: p.flight.pitch = clampf((-0.5 - p.flight.forward().y) * 4.0, -1.0, 1.0)
		"lap": # climb, cruise once around the planet, and come back down where it started
			return func(p: Player) -> void:
				var fl := p.flight
				var whole := TAU * p.frame.radius
				var done := p.lap > whole * 0.985
				fl.boost = not done or fl.altitude > 4000.0 and fl.vel.length() < 150.0
				fl.wings_open = not fl.boost
				fl.cruise = fl.boost and fl.altitude > 6000.0 and not done
				_hold(fl, 1500.0 if done else 17000.0)
	return func(_p: Player) -> void: pass


static func _hold(f: Flight, h: float) -> void:
	var climb := clampf((h - f.altitude) * 0.02 - f.vel.y * 0.012, -0.5, 0.6)
	f.pitch = clampf((climb - f.forward().y) * 5.0, -1.0, 1.0)
