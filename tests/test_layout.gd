extends "res://tests/test_campaign.gd"
## Towns of all shapes: long, wide, twins with a lagoon, and one capital per world, the biggest. Without graphics.

func _initialize() -> void:
	_shapes.call_deferred()


func _shapes() -> void:
	Galaxy.make()
	var kinds := {"twin": 0, "long": 0, "wide": 0}
	var caps := 0
	var worst := 0
	var twin_city := -1
	var twin_town := -1
	for n: int in [0, 1, 2, 3, 5, 6, 9, 10, 14, 15, 16, 18, 22, 23, 24, 26, 27]:
		Galaxy.here = n
		var star := Galaxy.now()
		var w: Array = await _world(star.seed_, 60.0)
		var p: Player = w[0]
		var c: Campaign = w[1]
		p.frame.radius = star.radius
		c.sites.clear()
		c.cities = star.city
		c.forms.clear()
		for x: Array in [["cloud", Culture.CLOUD], ["sunken", Culture.SUNKEN], ["peak", Culture.PEAK]]: if n in x[1]: c.forms.append(x[0])
		await c.find_sites()
		var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base")
		var cap := towns.filter(func(s: Campaign.Site) -> bool: return s.capital)
		caps += int(cap.size() == 1)
		if cap.size() == 1: for s: Campaign.Site in towns: if s != cap[0] and Layout.size(s) > Layout.size(cap[0]) * 1.001: ok(false, "%s: %s is bigger than the capital" % [star.title, s.title])
		var far := 0.0
		for s: Campaign.Site in towns: far = maxf(far, rad_to_deg(Vector3(s.dir[0], s.dir[1], s.dir[2]).angle_to(p.frame.up_dir())))
		if star.radius > 6000.0 and not star.kind == "ocean" and not c.warden: ok(far > 80.0 and towns.size() >= 4, "%s: %d towns, the farthest %.0f degrees round the planet" % [star.title, towns.size(), far])
		var pads := 0
		for s: Campaign.Site in towns:
			if s.form == "": pads += Layout.pads(s, c._margin(s)).size()
			elif s.form != "cloud": pads += 1
			if s.lobes.size() > 1:
				kinds.twin += 1
				if s.city: twin_city = n
				else: twin_town = n
			elif s.lobes[0].w > s.lobes[0].z * 1.3: kinds.long += 1
			elif s.lobes[0].z > s.lobes[0].w * 1.1: kinds.wide += 1
			for o: Campaign.Site in towns:
				if o != s and s.form != "cloud" and o.form != "cloud" and c._apart(s.dir, o.dir) < s.pad + o.pad: ok(false, "%s: %s and %s overlap" % [star.title, s.title, o.title])
		worst = maxi(worst, pads)
		print("  %d %s: %s" % [n, star.title, ", ".join(towns.map(func(s: Campaign.Site) -> String: return ("CAPITAL " if s.capital else "") + ("city " if s.city else s.form + " ") + " + ".join(s.lobes.map(func(l: Vector4) -> String: return "%dx%d" % [l.z * 2, l.w * 2])) + " run %d" % s.run))])
		for s: Campaign.Site in towns:
			if s.form != "" or not (s.capital or s.lobes.size() > 1): continue
			var t := Time.get_ticks_msec()
			c._build(s)
			t = Time.get_ticks_msec() - t
			var bad := 0
			for o: Array in s.solids:
				var q := Vector2(o[0], o[1])
				if absf(q.x) < 34.0 and absf(q.y) < s.run * 0.5: bad += 1
				if not o[9] == 0.2 and Layout.wet(s, q, 0.0): bad += 1
			ok(bad == 0 and s.solids.size() > 60, "%s has %d buildings, none in the water or on the runway, built in %d ms" % [s.title, s.solids.size(), t])
			if s.city:
				var out := 0
				for i in s.sky_paths.size(): # flying cars stay over their own city
					var q := c.downtown.flyer(s, i)
					if Layout.far(s, Vector2(q.x, q.z)) > 1.02 and s.lobes.size() < 2: out += 1
				if out > 0: ok(false, "flying cars stay over it")
			for side: float in [-1.0, 1.0]: if Layout.reach(s, side, 30.0) < 120.0 or Layout.wet(s, Vector2(side * (Layout.reach(s, side, 30.0) + 33.0), 30.0), 0.0): ok(false, "roads can leave %s" % s.title)
		p.queue_free()
		c.queue_free()
		w[2].queue_free()
		await process_frame
	ok(caps == 17, "%d of 17 worlds have one capital, the biggest town there" % caps)
	ok(worst <= PlanetTerrain.PADS, "at most %d level circles" % worst)
	ok(kinds.twin > 4 and kinds.long > 8 and kinds.wide > 1, "%s, twins at %d and %d" % [kinds, twin_city, twin_town])
	print("FAIL" if fails else "PASS")
	quit(fails)
