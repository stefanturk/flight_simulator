extends "res://tests/test_campaign.gd"
## The hollow moon: open through the middle, solid shell, solid rocks. Run: TEST=test_hollow tools/battles.sh

func _initialize() -> void:
	await process_frame
	Galaxy.make()
	var with := Galaxy.stars.filter(func(s: Galaxy.Star) -> bool: return s.hollow)
	ok(with.size() >= 3 and with.any(func(s: Galaxy.Star) -> bool: return s.number in Galaxy.stars[0].links), "%d worlds have a hollow moon: %s" % [with.size(), str(with.map(func(s: Galaxy.Star) -> String: return "%d %s" % [s.number, s.title]))])
	for s: Galaxy.Star in with: # every one must be open from end to end
		var x := Hollow.new()
		root.add_child(x)
		var f := PlanetFrame.new()
		f.radius = s.radius
		var t := Time.get_ticks_msec()
		x.setup(f, s)
		t = Time.get_ticks_msec() - t
		var clear := true
		for z in range(-4000, 4001, 10):
			for o: Vector2 in [Vector2.ZERO, Vector2(120, 0), Vector2(-120, 0), Vector2(0, 120), Vector2(0, -120)]:
				if x.solid(Vector3(o.x, o.y, z), 3.0): clear = false
		ok(clear and x.solid(Vector3(1215, 0, 0)) and not x.solid(Vector3(700, 0, 0)), "%s: open from end to end, built in %d ms" % [s.title, t])
		# what you see is what you hit: points just inside and outside the drawn surface
		var v: PackedVector3Array = (x.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var nn: PackedVector3Array = (x.get_child(0) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
		var wrong := 0
		var n := 0
		for i in range(0, v.size(), 37):
			n += 2
			if not x.solid(v[i] - nn[i] * 25.0): wrong += 1
			if x.solid(v[i] + nn[i] * 25.0): wrong += 1
		ok(wrong < n * 0.02, "drawn and solid agree: %d of %d wrong" % [wrong, n])
		x.free()
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	(w[1] as Campaign).sites = []
	var h := Hollow.new()
	root.add_child(h)
	h.setup(p.frame, with[0])
	p.hollow = h
	var got := [0]
	h.reached.connect(func() -> void: got[0] += 1)
	var bring := func(l: Vector3, across: bool) -> void:
		p.hollow = null
		for i in 5:
			h.position = p.frame.to_world(h.at[0] * (p.frame.radius + h.height), h.at[1] * (p.frame.radius + h.height), h.at[2] * (p.frame.radius + h.height))
			h.basis = p.frame.basis() * h.axes
			var t := h.position + h.basis * l
			p.frame.advance(t.x, t.z, 0.0)
			p.flight.altitude = t.y
		p.hollow = h
		p.flight.mode = Flight.Mode.FLY
		p.flight.basis = Basis.looking_at((-h.basis.x if across else -h.basis.z).slide(Vector3.UP).normalized())
		p.flight.vel = -p.flight.basis.z * 150.0
		var keep := p.flight.altitude
		p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, keep)
	bring.call(Vector3(0, 0, 1900), false)
	_fly(p, 24.0)
	ok(got[0] == 1 and p.flight.mode == Flight.Mode.FLY, "flown right through, gift once: %d %s" % [got[0], p.flight.wreck_reason])
	bring.call(Vector3(1750, 0, 0), true)
	_fly(p, 6.0)
	ok(p.flight.mode == Flight.Mode.WRECKED, "into the side: %s" % p.flight.wreck_reason)
	var q := h.rocks[0]
	ok(h.solid(Vector3(q.x, q.y, q.z)), "rocks are solid")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
