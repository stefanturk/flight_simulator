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
	p.war.locals_hostile = false
	s.state = "busy"
	s.wave = 1
	p.shop.update(p)
	ok(c.raid() == s and p.shop.site == s, "the shop is open during a raid")
	c._stand_down(s)
	s.state = "friend"
	p.shop.update(p)
	ok(p.shop.site == s and p.shop.offers.size() == 11 and p.shop.offers[5].name == "Laser" and p.shop.offers[4].what == "paint", "stopping in a town brings up %d offers" % p.shop.offers.size())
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
	Galaxy.won_site("Somewhere", true)
	ok(Shop.make(s.title).any(func(o: Dictionary) -> bool: return not o.sold), "new offers after you settle another place")
	_rack(p, s)
	_back(p)
	_laser(p)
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


## Three weapons fly with you; the others are chosen in town.
func _rack(p: Player, s: Campaign.Site) -> void:
	Galaxy.weapons = [Gear.FIRST]
	Galaxy.carried = [0]
	Galaxy.using = 0
	for i in 4: Galaxy.gain(Gear.weapon(40 + i))
	ok(Galaxy.hands() == [0, 1, 2] and Galaxy.where_is_it().contains("town"), "the fourth weapon waits in town")
	var seen := {}
	for i in 7:
		p.next_weapon()
		seen[Galaxy.using] = true
	ok(seen.size() == 3, "E goes through three weapons")
	Galaxy.using = 1
	p.shop.site = s
	p.shop.offers = Shop.stock(s)
	for i in p.shop.offers.size():
		if p.shop.offers[i].what == "fit" and p.shop.offers[i].number == 4: p.shop.pick = i
	var find := func(n: int) -> void:
		for i in p.shop.offers.size(): if p.shop.offers[i].what == "fit" and p.shop.offers[i].number == n: p.shop.pick = i
	ok(String(p.shop.offers[p.shop.pick].tag).begins_with("Stored") and not p.shop.buy(p), "no room for a fourth: %s" % p.shop.note)
	find.call(0)
	ok(p.shop.buy(p) and not 0 in Galaxy.hands() and String(p.shop.offers[p.shop.pick].tag).begins_with("Stored"), "the twin cannons stay in town: %s" % p.shop.note)
	find.call(4)
	ok(p.shop.buy(p) and Galaxy.hands() == [1, 2, 4] and String(p.shop.offers[p.shop.pick].tag).begins_with("With you"), "and another comes along: %s" % p.shop.note)
	for n: int in [1, 2]:
		find.call(n)
		p.shop.buy(p)
	find.call(4)
	ok(not p.shop.buy(p) and Galaxy.hands() == [4] and is_same(p.guns.gear, Galaxy.weapons[4]), "the last one cannot be left behind")


## Going back in time: money, damage, a lost wing, and the police.
func _back(p: Player) -> void:
	p.autopilot = func(x: Player) -> void: x.flight.faster = false
	p._history.clear()
	p.hull = 41.0
	p.flight.damage = 0.59
	for i in 30: p.step(1.0 / 60.0)
	var hurt := p.hull
	Galaxy.upgrades = {}
	p.shop.update(p)
	var sold := 0
	for i in 4:
		if p.shop.site == null or p.shop.offers[i].what == "rumour": continue
		p.shop.pick = i
		Galaxy.salvage = maxi(Galaxy.salvage, 1000)
		if sold == 0: Galaxy.salvage = 3000
		if p.shop.buy(p): sold += 1
	var guns := Galaxy.weapons.size()
	ok(sold >= 1 and Galaxy.salvage < 3000, "bought %d things, %d left" % [sold, Galaxy.salvage])
	for i in 12: p.step(1.0 / 60.0)
	p.hull = 90.0
	p.rewind()
	ok(Galaxy.salvage == 3000 and Galaxy.upgrades.is_empty() and Galaxy.weapons.size() <= guns, "going back gives all of it back: %d" % Galaxy.salvage)
	for i in 120: p.step(1.0 / 60.0)
	ok(p.rewinding == 0.0 and absf(p.hull - hurt) < 9.0, "and the damage: %.0f, it was %.0f" % [p.hull, hurt])
	p.shop.update(p)
	ok(p.shop.site != null and p.shop.offers.slice(0, 4).any(func(o: Dictionary) -> bool: return not o.sold), "and they are for sale again")
	# a lost wing is lost again
	p._history.clear()
	p.flight.lost_wing = 1.0
	for i in 12: p._remember(0.06)
	p.flight.lost_wing = 0.0
	p.rewind()
	p._step_rewind(5.0)
	ok(p.flight.lost_wing == 1.0, "a wing you had lost is gone again")
	p.rewinding = 0.0
	p._clear_wreck()
	# brought down by the police
	for enter in [false, true]:
		p.law._pardon = -99.0
		p.law.harm(p)
		p.law.hit_at = p.war.clock
		p.flight.mode = Flight.Mode.FLY
		p._start = p._state()
		p._history.clear()
		for i in 12: p._remember(0.06)
		p.law._put(p, "police", Vector3(0, 900, 900), Vector3.FORWARD)
		p.flight.wreck("Shot down")
		p.dead_for = 0.5
		p.war.clock += 0.5
		ok(p.law.wasted(p) and p.law.stars() >= 1, "wasted, with %d star" % p.law.stars())
		if enter: p.start_over()
		else: p.rewind()
		ok(p.law.stars() == 0 and not p.law.wanted and not p.war.units.any(func(u: Unit) -> bool: return u.team == Unit.Team.POLICE), "and nobody is after you any more")
		p.rewinding = 0.0
	p.flight.mode = Flight.Mode.LANDED
	p.flight.vel = Vector3.ZERO
	p._history.clear()


## The laser: straight, first thing it meets, stopped by the ground, and it overheats.
func _laser(p: Player) -> void:
	var g := p.guns
	g.use(Gear.LASER)
	g.firing = true
	var at := Transform3D(Basis.IDENTITY, Vector3(0, 9000, 0))
	var near := p.war.add("fighter", Unit.Team.RAIDERS, [0.0, 1.0, 0.0], Vector3.FORWARD, Color.BLACK, Color.RED)
	near.pos = Vector3(0, 9000, -600)
	var hp: float = near.hp
	for i in 20: g.update(1.0 / 60.0, at, Vector3.FORWARD, Vector3.ZERO, 0.0, 100.0)
	ok(near.hp < hp and g.beaming and absf(g._beam_long - 600.0) < 60.0 and g.rounds.is_empty(), "the laser burns a fighter at 600 m: %.0f of %.0f left, beam %.0f m" % [near.hp, hp, g._beam_long])
	near.pos = Vector3(200, 9000, -600)
	hp = near.hp
	for i in 20: g.update(1.0 / 60.0, at, Vector3.FORWARD, Vector3.ZERO, 0.0, 100.0)
	ok(near.hp == hp and g._beam_long == Guns.REACH, "and only what it touches")
	p.war.drop(near)
	var secs := 0.0
	while not g.jammed and secs < 20.0:
		g.update(1.0 / 60.0, at, Vector3.FORWARD, Vector3.ZERO, 0.0, 100.0)
		secs += 1.0 / 60.0
	g.update(1.0 / 60.0, at, Vector3.FORWARD, Vector3.ZERO, 0.0, 100.0)
	ok(secs > 1.0 and secs < 6.0 and not g.beaming, "too hot after about %.1f s, and it stops" % (secs + 0.7))
	g.heat = 0.0
	g.jammed = false
	for x: Array in g.sense: x[3] = 0.0
	var low := Transform3D(Basis.IDENTITY, Vector3(0, 300, 0))
	for i in 8: g.update(1.0 / 60.0, low, Vector3(0, -0.6, -0.8), Vector3.ZERO, 0.0, 0.0)
	ok(absf(g._beam_long - 500.0) < 3.0, "the ground stops it: %.0f m" % g._beam_long)
	g.firing = false
	p.take_gear()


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
	_land(p, p.campaign, s)
	for x: Campaign.Site in p.campaign.sites: p.campaign._stand_down(x)
	s.state = "friend"
	s.form = "cloud"
	Galaxy.upgrades = {}
	p.flight.faster = true
	p.shop.update(p)
	p.flight.faster = false
	p.shop.update(p)
	ok(p.shop.site == s and p.shop.shelves() == [1, 2, 3, 4], "a great market has four shelves, %d things" % p.shop.offers.size())
	var bought := 0
	for go in 120:
		var next := -1
		for i in p.shop.offers.size():
			if not p.shop.offers[i].sold and not p.shop.offers[i].has("where") and int(p.shop.offers[i].cost) > 0: next = i
		if next < 0: break
		p.shop.pick = next
		Galaxy.salvage = 50000
		if p.shop.buy(p): bought += 1
	var here := Shop.native(18)
	ok(bought >= 25 and Shop.UPGRADES.keys().all(func(u: String) -> bool: return int(Galaxy.upgrades.get(u, 0)) == (int(Shop.UPGRADES[u].get("most", Shop.MOST)) if u in here else mini(int(Shop.UPGRADES[u].get("most", Shop.MOST)), Shop.COMMON))), "bought %d things: two levels of everything, all of what it makes: %s" % [bought, here])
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
	Galaxy.upgrades = {"magnet": 3}
	var pay := Galaxy.salvage
	var u := p.war.add("fighter", Unit.Team.RAIDERS, p.campaign._spot(s, 0, 900, 500.0), Vector3.FORWARD, Color.BLACK, Color.RED)
	p.war.killed.emit(u, true)
	ok(Galaxy.salvage - pay == int(Shop.worth(float(u.spec.hp)) * 1.3), "three magnets pay 30% more")
	p.war.drop(u)
	Galaxy.upgrades = {}
	Galaxy.parts = []
	Galaxy.here = was
	s.form = ""
