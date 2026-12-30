extends "res://tests/test_campaign.gd"
## Time stands still while you are parked at a shop. Run: TEST=test_parked tools/battles.sh

func _initialize() -> void:
	await process_frame
	seed(4)
	Galaxy.salvage = 0
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	c.war.locals_hostile = false
	Campaign.CALM = 1e9 # no raid of its own
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base")
	for s: Campaign.Site in towns: s.state = "friend"
	var t: Campaign.Site = towns[0]
	p.autopilot = func(x: Player) -> void: x.flight.vel = Vector3.ZERO; x.flight.faster = false; x.flight.slower = false
	_land(p, c, t)
	p.hull = 50.0
	for i in 30: p.step(1.0 / 60.0)
	ok(p.shop.site == t and p.parked, "parked at %s, the shop is open" % t.title)
	var clock := p.war.clock
	var played := Galaxy.played
	var hull := p.hull
	for i in 60 * 30: p.step(1.0 / 60.0)
	ok(p.war.clock == clock and Galaxy.played == played, "half a minute later no time has passed")
	ok(p.hull > hull, "but the plane is mended: %.0f to %.0f" % [hull, p.hull])
	ok(c.raid() == null and c.trouble() == "", "and nobody came")
	ok(p.sound.still and p.sound.world.sources().values().all(func(l: Array) -> bool: return l.is_empty()), "it is quiet")
	p.flight.altitude += 900.0
	p.flight.mode = Flight.Mode.FLY
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 1200.0)
	p.flight.vel = p.flight.forward() * 130.0
	for i in 60: p.step(1.0 / 60.0)
	ok(not p.parked and not p.sound.still and p.war.clock > clock, "in the air again time goes on")
	print("PASS" if fails == 0 else "FAIL")
	quit(fails)
