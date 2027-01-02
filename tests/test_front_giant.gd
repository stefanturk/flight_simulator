extends "res://tests/test_campaign.gd"
## A great ship in a battle between two powers. Run: TEST=test_front_giant tools/battles.sh

func _initialize() -> void:
	await process_frame
	Galaxy.make()
	Powers.clear()
	Galaxy.here = 5
	for kind: String in ["brood", "wing", "lance", "twin", "strider"]:
		var w: Array = await _world(105, 60.0)
		var p: Player = w[0]
		var c: Campaign = w[1]
		for s in c.sites: s.state = "friend"
		p.front = Front.new()
		root.add_child(p.front)
		p.front.setup(c)
		var f := p.front
		Front.bring = kind
		Powers.wars = [{"star": 5, "by": (Powers.owner(5) + 1) % 3, "kind": "front", "left": 5}]
		await f.begin(Powers.wars[0])
		for go in 3:
			var q := f.centre()
			p.frame.advance(q.x, q.z + 1500.0, 0.0)
		p.flight.altitude = 700.0
		p.autopilot = func(x: Player) -> void:
			x.hull = 100.0
			x.flight.vel = Vector3(0, 0, -1)
			x.flight.altitude = 700.0
		_fly(p, 1.0)
		ok(f.giant != null and f.giant.quiet and p.war.bigs.has(f.giant), "%s comes, and leaves you alone" % f.giant.site.title)
		_fly(p, 12.0)
		print("      parts left: %d of %d, strength %.0f to %.0f" % [f.giant.units.filter(func(u: Unit) -> bool: return u.alive).size(), f.giant.units.size(), f.strength(0), f.strength(1)])
		f._join(1 - f.giant_side)
		_fly(p, 0.2)
		ok(not f.giant.quiet, "now it is your enemy")
		var g := f.giant
		var pay := Galaxy.salvage
		for n in g.stages:
			for i in g.units.size():
				if g.parts[i][3] != n or not g.up(i): continue
				g.units[i].safe = false
				p.war.hurt_unit(g.units[i], 9999.0, 0)
			_fly(p, 0.3)
		var had := f.strength(f.giant_side)
		_fly(p, float(g.spec.fuse) + 1.5)
		ok(g.dead and f.strength(f.giant_side) < maxf(had - 35.0, 1.0), "it goes down, and its side with it: %.0f to %.0f" % [had, f.strength(f.giant_side)])
		ok(Galaxy.salvage >= pay + Powers.FLAG_PAY, "you are paid for it: %d" % (Galaxy.salvage - pay))
		var liked := float(Powers.regard[f.power(f.side)])
		var mine := f.power(f.side)
		if not f.over: f._end(f.giant_side) # they win all the same
		ok(f.ledger_for > 0.0 and float(Powers.regard[mine]) > liked - 0.01, "and your side remembers: %.1f to %.1f" % [liked, Powers.regard[mine]])
		f._clear_troops()
		ok(f.giant == null and p.war.bigs.is_empty(), "nothing is left behind")
		Front.bring = ""
		f.queue_free()
		for n in w: if is_instance_valid(n): n.queue_free()
		await process_frame
	print("FAIL" if fails else "PASS")
	quit()
