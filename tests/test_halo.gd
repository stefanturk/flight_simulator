extends "res://tests/test_campaign.gd"
## The great ring: solid where it looks solid, open where it looks open. Run: TEST=test_halo tools/battles.sh

func _initialize() -> void:
	await process_frame
	Galaxy.make()
	var with := Galaxy.stars.filter(func(s: Galaxy.Star) -> bool: return s.halo)
	ok(with.size() >= 3 and with.any(func(s: Galaxy.Star) -> bool: return s.number in Galaxy.stars[0].links), "%d worlds have a halo, one of them next to home: %s" % [with.size(), str(with.map(func(s: Galaxy.Star) -> String: return s.title))])
	ok(not Halo.solid(Vector3.ZERO) and Halo.solid(Vector3(6100, 0, 0)) and not Halo.solid(Vector3(5900, 0, 0)) and Halo.solid(Vector3(0, 5900, 430)) and not Halo.solid(Vector3(0, 6100, 700)), "solid band, raised edges, open middle")
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.sites = []
	var h := Halo.new()
	root.add_child(h)
	h.setup(p.frame, with[0])
	p.halo = h
	var got := [0]
	h.reached.connect(func() -> void: got[0] += 1)
	var bring := func(l: Vector3) -> void:
		for i in 4:
			h.update(0.0, p)
			var t := h.position + h.basis * l
			p.frame.advance(t.x, t.z, 0.0)
			p.flight.altitude = t.y
		h.opened = true # do not count the visits made while placing
		h.update(0.0, p)
		h.opened = got[0] > 0
		p.flight.altitude = (h.position + h.basis * l).y
		p.flight.mode = Flight.Mode.FLY
		p.flight.basis = Basis.looking_at((-h.basis.z).slide(Vector3.UP).normalized())
		p.flight.vel = -p.flight.basis.z * 130.0
		var keep := p.flight.altitude
		p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, keep)
	bring.call(Vector3(0, 0, 700))
	_fly(p, 10.0)
	ok(got[0] == 1 and p.flight.mode == Flight.Mode.FLY, "straight through the heart, once: %d %s" % [got[0], p.flight.wreck_reason])
	bring.call(Vector3(0, R_TOP, 900))
	_fly(p, 8.0)
	ok(p.flight.mode == Flight.Mode.WRECKED, "into the band at the top: %s" % p.flight.wreck_reason)
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
const R_TOP := Halo.R + 100.0
