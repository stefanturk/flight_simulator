extends "res://tests/test_campaign.gd"
## Salvage and the three offers in a town.

func _initialize() -> void:
	_shop.call_deferred()


func _shop() -> void:
	Galaxy.make()
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var s := c.sites[0]
	Galaxy.salvage = 0
	_go(p, c, s, 1500.0)
	_fly(p, 0.2)
	ok(p.shop.site == null, "no offers while flying")
	var raider := p.war.add("fighter", Unit.Team.RAIDERS, c._spot(s, 0, 900, 500.0), Vector3.FORWARD, Color.BLACK, Color.RED)
	p.war.killed.emit(raider, true)
	var got := Galaxy.salvage
	p.war.killed.emit(raider, true)
	ok(got > 0 and Galaxy.salvage == got, "a fighter pays %d, and only once" % got)
	var other := p.war.add("fighter", Unit.Team.RAIDERS, c._spot(s, 0, 900, 500.0), Vector3.FORWARD, Color.BLACK, Color.RED)
	p.war.killed.emit(other, false)
	ok(Galaxy.salvage == got, "somebody else's kill pays nothing")
	p.war.drop(raider)
	p.war.drop(other)
	c._stand_down(s)
	_land(p, c, s)
	p.shop.update(p)
	ok(c.raid() == null or p.shop.site == null, "nobody trades during a raid")
	c._stand_down(s)
	s.state = "friend"
	p.shop.update(p)
	ok(p.shop.site == s and p.shop.offers.size() == 5 and p.shop.offers[4].what == "paint", "stopping in a town brings up %d offers" % p.shop.offers.size())
	Galaxy.salvage = 0
	ok(not p.shop.buy(p) and p.shop.note != "", "you cannot buy without salvage: %s" % p.shop.note)
	var guns := Galaxy.weapons.size()
	for i in 4:
		p.shop.pick = i
		Galaxy.salvage = 1000
		var cost := int(p.shop.offers[i].cost)
		ok(p.shop.buy(p) and Galaxy.salvage == 1000 - cost, "bought %s for %d: %s" % [p.shop.offers[i].name, cost, p.shop.note])
		ok(not p.shop.buy(p), "but only once")
	ok(Galaxy.weapons.size() > guns and p.guns.gear == Galaxy.weapons[Galaxy.using], "the new weapon is fitted")
	p.flight.faster = true
	p.shop.update(p)
	ok(p.shop.site == null, "asking for power closes it")
	p.flight.faster = false
	p.shop.update(p)
	ok(p.shop.offers.slice(0, 4).all(func(o: Dictionary) -> bool: return o.sold), "what you bought stays sold")
	Galaxy.won_site("Somewhere", true, 1)
	ok(Shop.make(s.title).any(func(o: Dictionary) -> bool: return not o.sold), "new offers after you settle another place")
	_market(p, s)
	Galaxy.upgrades = {}
	p.hull = 100.0
	p.hurt(20.0, Vector3.ZERO)
	var plain := 100.0 - p.hull
	Galaxy.upgrades = {"armour": 2}
	p.hull = 100.0
	p.hurt(20.0, Vector3.ZERO)
	ok(100.0 - p.hull < plain * 0.8, "armour helps: %.1f instead of %.1f" % [100.0 - p.hull, plain])
	c.war.locals_hostile = true
	s.state = "new"
	p.shop.update(p)
	ok(p.shop.site == null, "an enemy town sells nothing")
	print("FAIL" if fails else "PASS")
	quit()


## Great markets: every shelf can be bought empty, and the rare parts do what they say.
func _market(p: Player, s: Campaign.Site) -> void:
	var seen := {}
	var with := 0
	for i in Galaxy.COUNT:
		ok(not seen.has(Style.paint(i).name), "paint of its own: %s" % Style.known_for(i))
		seen[Style.paint(i).name] = true
		if Style.great(i): with += 1
	for part: String in Style.PARTS: ok(range(Galaxy.COUNT).any(func(i: int) -> bool: return Style.part_of(i) == part), "%s is sold somewhere" % part)
	ok(with > 15, "%d worlds have a great market" % with)
	var was := Galaxy.here
	Galaxy.here = 18
	s.form = "cloud"
	Galaxy.upgrades = {}
	p.flight.faster = true
	p.shop.update(p)
	p.flight.faster = false
	p.shop.update(p)
	ok(p.shop.site == s and p.shop.shelves() == [1, 2, 3], "a great market has three shelves, %d things" % p.shop.offers.size())
	var bought := 0
	for go in 120:
		var next := -1
		for i in p.shop.offers.size():
			if not p.shop.offers[i].sold and int(p.shop.offers[i].cost) > 0: next = i
		if next < 0: break
		p.shop.pick = next
		Galaxy.salvage = 5000
		if p.shop.buy(p): bought += 1
	ok(bought >= 30 and War.carry() == 5, "bought everything: %d things, room for %d missiles" % [bought, War.carry()])
	ok(Style.has(Style.part_of(18)) and int(Galaxy.look.paint) == 18 and int(Galaxy.look.glow) == Style.glow_of(18), "the part, the paint and the engines are on the plane")
	p.shop.turn(1); p.shop.turn(1); p.shop.turn(1)
	for i in p.shop.offers.size():
		if p.shop.offers[i].what == "repaint": p.shop.pick = i
	Galaxy.salvage = 0
	ok(p.shop.buy(p) and int(Galaxy.look.paint) == -1 and p.shop.buy(p) and int(Galaxy.look.paint) == 18, "changing paint is free")
	Galaxy.parts = ["guardian"]
	Galaxy.upgrades = {}
	p.field = 0.0
	p.hull = 10.0
	p.guarded = false
	p.flight.mode = Flight.Mode.FLY
	p.hurt(900.0, Vector3.ZERO)
	ok(p.hull > 0.0 and p.flight.mode == Flight.Mode.FLY, "the Guardian saves you once")
	p.flight.mode = Flight.Mode.LANDED
	Galaxy.parts = ["magnet"]
	var pay := Galaxy.salvage
	var u := p.war.add("fighter", Unit.Team.RAIDERS, p.campaign._spot(s, 0, 900, 500.0), Vector3.FORWARD, Color.BLACK, Color.RED)
	p.war.killed.emit(u, true)
	ok(Galaxy.salvage - pay == int(Shop.worth(float(u.spec.hp)) * 1.5), "the magnet pays half as much again")
	p.war.drop(u)
	Galaxy.parts = []
	Galaxy.here = was
	s.form = ""
