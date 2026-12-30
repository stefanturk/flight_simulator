extends "res://tests/test_campaign.gd"
## Galactic Credits: what things cost, where they are sold, thieves, smugglers, and what starting over costs. Without graphics.

func _initialize() -> void:
	_money.call_deferred()


func _money() -> void:
	Galaxy.make()
	Galaxy.upgrades = {}
	seed(4)
	# prices and places
	ok(Shop.price("engine", 0) == 80 and Shop.price("engine", 1) == 200 and Shop.price("engine", 3) > 1000, "engine tuning: %s" % [range(4).map(func(i: int) -> int: return Shop.price("engine", i))])
	var total := 0
	for u: String in Shop.UPGRADES: for i in int(Shop.UPGRADES[u].get("most", Shop.MOST)): total += Shop.price(u, i)
	print("      every level of every upgrade: %d credits" % total)
	for u: String in Shop.UPGRADES: ok(range(Galaxy.COUNT).any(func(i: int) -> bool: return Style.great(i) and u in Shop.native(i)), "%s is made somewhere" % u)
	for a: String in Gear.ABILITIES: if a != "bend": ok(range(Galaxy.COUNT).any(func(i: int) -> bool: return Shop.taught(i) == a), "%s is taught somewhere" % a)
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var s := c.sites[0]
	# stock changes with time, prices do not, and natives are cheaper
	Galaxy.played = 0.0
	var first := Shop.make(s.title).map(func(o: Dictionary) -> String: return o.name)
	Galaxy.played = 60.0 if (absi(hash(s.title)) % 1800) < 1700 else 200.0
	var changed := 0
	for i in range(1, 6):
		Galaxy.played = i * 1800.0
		if Shop.make(s.title).map(func(o: Dictionary) -> String: return o.name) != first: changed += 1
	ok(changed >= 4, "half an hour later there are other things (%d of 5 times)" % changed)
	Galaxy.played = 0.0
	Galaxy.here = 18
	s.form = "cloud"
	var u: String = Shop.native(18)[0]
	var card: Dictionary = Shop.stock(s).filter(func(o: Dictionary) -> bool: return o.what == u)[0]
	ok(card.has("local") and int(card.cost) < Shop.price(u, 0), "%s costs %d where it is made, %d elsewhere" % [u, card.cost, Shop.price(u, 0)])
	var other := "armour" if not "armour" in Shop.native(18) else "engine"
	Galaxy.upgrades = {other: Shop.COMMON}
	card = Shop.stock(s).filter(func(o: Dictionary) -> bool: return o.what == other)[0]
	ok(card.get("where", "") != "", "level 3 of %s is made at %s" % [other, card.get("where", "")])
	Galaxy.done = {18: "friend"}
	ok(int(Shop.stock(s).filter(func(o: Dictionary) -> bool: return o.what == "part")[0].cost) < int(Style.PARTS[Style.part_of(18)].cost), "a friendly world sells for less")
	Galaxy.done = {}
	Galaxy.upgrades = {}
	Galaxy.learn({"gear": Gear.FOUND.orb.duplicate(), "cost": 340})
	Galaxy.learn({"plane": "wasp", "cost": 450})
	var stock := Shop.stock(s)
	ok(stock.any(func(o: Dictionary) -> bool: return o.name == "Spectrum Ray") and stock.any(func(o: Dictionary) -> bool: return o.what == "hull"), "blueprints are for sale in great markets")
	s.form = ""
	Galaxy.here = 0
	# starting over
	for x: Array in [[0, 0, 0], [30, 5, 0], [200, 0, 5], [1000, 0, 20], [1000, 3, 80], [10000, 5, 380]]:
		Galaxy.salvage = x[0]
		p.law.caught = x[1]
		ok(p.toll() == x[2], "with %d credits and %d stars, starting over costs %d" % [x[0], x[1], p.toll()])
	Galaxy.goods = ["insurance"]
	ok(p.toll() == 190, "insurance pays half")
	Galaxy.goods = []
	Galaxy.salvage = 1000
	p.law.caught = 0
	p.flight.mode = Flight.Mode.FLY
	_go(p, c, s, 3000.0)
	p.flight.altitude = 1500.0
	p.ready_to_fly()
	p.flight.mode = Flight.Mode.WRECKED
	p.start_over()
	ok(Galaxy.salvage == 980 and p.flight.mode == Flight.Mode.FLY, "the tow truck takes 20")
	# far from where you began, you start again near where you went down
	var up0 := p.frame.up_dir()
	p.frame.advance(0.0, -30000.0, 0.0)
	p.flight.altitude = 700.0
	p.flight.basis = Basis(Vector3.UP, 0.7) * Basis(Vector3.RIGHT, -1.2)
	for i in 5: p._remember(0.06)
	var fell := p.frame.up_dir()
	p.flight.mode = Flight.Mode.WRECKED
	p.start_over()
	var gap := fell.angle_to(p.frame.up_dir()) * p.frame.radius
	ok(gap > 1000.0 and gap < 3000.0 and up0.angle_to(p.frame.up_dir()) * p.frame.radius > 20000.0, "you start again %.0f m from where you went down" % gap)
	ok(p.flight.mode == Flight.Mode.FLY and p.flight.altitude >= 900.0 and p.flight.basis.y.y > 0.99 and p.flight.vel.length() > 100.0 and p.hull == 100.0, "high, level and whole")
	_thief(p)
	await _smugglers(p, c)
	print("PASS" if fails == 0 else "FAIL")
	quit(fails)


func _thief(p: Player) -> void:
	var t := Thieves.new()
	root.add_child(t)
	t.setup(p)
	p.thieves = t
	p.war.clock = 100.0
	Galaxy.salvage = 1000
	t.come(3)
	ok(t.here() and p.campaign.trouble() == "thief", "a thief comes, and nobody else meanwhile")
	var beside := func() -> void: t.unit.pos = p.war.me() + Vector3(200, 0, 0)
	for i in 100:
		beside.call()
		t.unit.unseen = 0.0
		p.war.clock += 0.1
		t.update(0.1)
	ok(t.hooked() and t.grab > 0.5 and Galaxy.salvage == 1000, "on the hook: %.0f%%" % (t.grab * 100.0))
	for i in 30:
		t.unit.pos = p.war.me() + Vector3(2000, 0, 0)
		t.update(0.1)
	ok(t.grab < 0.5, "out of reach it lets go: %.0f%%" % (t.grab * 100.0))
	var before := p.war.clock
	for i in 200:
		if t.loot > 0: break
		beside.call()
		t.unit.unseen = 0.0
		p.war.clock += 0.1
		t.update(0.1)
	ok(Galaxy.salvage == 900 and int(Thieves.purse["Low Tide"]) == 100 and t.unit.leaving, "then a tenth is gone, and so is Bob")
	p.war.clock = before
	t.update(0.0)
	ok(Galaxy.salvage == 1000 and Thieves.purse.is_empty() and not t.unit.leaving, "going back in time undoes it")
	t._steal()
	p.war.clock += 1.0
	t.fell(t.unit)
	ok(Galaxy.salvage == 1000 and Thieves.purse.is_empty(), "shooting them down brings it back")
	p.war.drop(t.unit)
	t.unit = null
	t._log.clear()
	Galaxy.salvage = 10
	ok(Thieves.worth() == 10, "nobody can take more than you have")
	Galaxy.salvage = 1000
	Galaxy.goods = ["wallet"]
	ok(Thieves.worth() == 50, "the chain saves half")
	Galaxy.goods = []


func _smugglers(p: Player, c: Campaign) -> void:
	var seen := {}
	var both := [0, 0]
	for e in 40:
		Galaxy.played = e * 1800.0
		for i in Galaxy.COUNT:
			var k := Goods.over(i)
			if k == "": continue
			both[int(k == "ship")] += 1
			seen[i] = true
	ok(both[0] > 60 and both[1] > 60 and both[0] + both[1] < 400 and seen.size() > 24, "about %.1f of them at a time, over %d worlds in 20 hours" % [(both[0] + both[1]) / 40.0, seen.size()])
	Galaxy.played = 0.0
	var m := Smugglers.new()
	root.add_child(m)
	p.smugglers = m
	var x := Trinkets.new()
	root.add_child(x)
	x.setup(p)
	p.trinkets = x
	for kind: String in ["ship", "market"]:
		m.forced = kind
		await m.setup(p)
		ok(m.open() and m.height > 400.0, "%s, %d m up" % [m.site.title, int(m.height)])
		var at := m.place()
		for i in 3: # closer each time, for the ground is round
			at = m.place()
			p.frame.advance(at.x + 60.0, at.z, 0.0)
		for x_: Campaign.Site in p.campaign.sites: p.campaign._stand_down(x_)
		print("ok    now: raid %s, %.0f m from it" % [p.campaign.raid() != null, m.place().distance_to(p.war.me())])
		p.flight.mode = Flight.Mode.FLY
		p.flight.altitude = m.height + 12.0
		p.flight.vel = Vector3(0, 0, -20)
		p.flight.basis = Basis.IDENTITY
		p.flight.hovering = false
		m.update(0.02)
		ok(m.near and p.flight.hover and not m.trading and p.flight.mode == Flight.Mode.FLY, "beside it you can stop in the air, without hover jets")
		p.flight.hovering = true
		p.flight.vel = Vector3.ZERO
		m.update(0.02)
		p.shop.update(p)
		ok(p.shop.site == m.site and p.shop.offers.size() == 4 and p.shop.shelves() == [6], "four things under the counter: %s" % [p.shop.offers.map(func(o: Dictionary) -> String: return o.name)])
		Galaxy.salvage = 5000
		var worked := 0
		for i in 4:
			for q in p.shop.offers.size(): if not p.shop.offers[q].sold: p.shop.pick = q
			worked += int(p.shop.buy(p))
		ok(worked == 4 and Galaxy.salvage < 5000 and Galaxy.goods.size() >= 3, "all bought, %d credits left" % Galaxy.salvage)
		p.shop.take_back(p, -1.0)
		ok(Galaxy.salvage == 5000 and Galaxy.goods.is_empty(), "and all given back")
		p.flight.hovering = false
		p.flight.faster = true
		p.shop.update(p)
		m.update(0.02)
		p.flight.faster = false
		var where := m._body.transform
		p.frame.advance(m.place().x, m.place().z, 0.0)
		p.flight.altitude = m.height
		m.update(0.02)
		ok(p.flight.mode == Flight.Mode.WRECKED, p.flight.wreck_reason)
		p._clear_wreck()
		p.flight.mode = Flight.Mode.FLY
		p.flight.altitude += 300.0
	# all the trinkets on one plane
	Galaxy.goods = Goods.SHIP.keys() + Goods.MARKET.keys()
	Galaxy.egg = 0.0
	Galaxy.played = Trinkets.HATCH - 5.0
	x.update(0.02)
	ok(x.pip == null, "the pod is still closed")
	Galaxy.played += 10.0
	for i in 120: x.update(0.02)
	ok(x.pip != null and x._pip_at.length() < 20.0 and x._worn.size() == 2, "something came out, and stays close: %.0f m" % x._pip_at.length())
	x.fell(p.war.me())
	Galaxy.goods = []
	x.update(0.02)
	ok(x._worn.is_empty() and not x.pip.visible, "and all of it comes off again")
