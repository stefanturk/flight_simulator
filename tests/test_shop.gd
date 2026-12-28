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
	ok(p.shop.site == s and p.shop.offers.size() == 3, "stopping in a town brings up %d offers" % p.shop.offers.size())
	Galaxy.salvage = 0
	ok(not p.shop.buy(p) and p.shop.note != "", "you cannot buy without salvage: %s" % p.shop.note)
	var guns := Galaxy.weapons.size()
	for i in 3:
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
	ok(p.shop.offers.all(func(o: Dictionary) -> bool: return o.sold), "what you bought stays sold")
	Galaxy.won_site("Somewhere", true, 1)
	ok(Shop.make(s.title).any(func(o: Dictionary) -> bool: return not o.sold), "new offers after you settle another place")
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
