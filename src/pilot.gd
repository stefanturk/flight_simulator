class_name Pilot
extends RefCounted
## The test pilot: set manoeuvres for pictures and for the full-lap check.


static func get_pilot(what: String, pl: Player) -> Callable:
	var f := pl.flight
	match what:
		"low": # skim the ground or sea
			f.wings_open = true
			return func(p: Player) -> void: _hold(p.flight, maxf(p.flight.ground, p.flight.water) + 9.0)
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
	return func(_p: Player) -> void: pass


static func _hold(f: Flight, h: float) -> void:
	var climb := clampf((h - f.altitude) * 0.02 - f.vel.y * 0.012, -0.5, 0.6)
	f.pitch = clampf((climb - f.forward().y) * 5.0, -1.0, 1.0)
