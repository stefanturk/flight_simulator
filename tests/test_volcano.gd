extends "res://tests/test_campaign.gd"
## The volcano: where it stands, waking it, the heat, and diving through.

func _initialize() -> void:
	_story.call_deferred()


func _story() -> void:
	Galaxy.make()
	seed(3) # the rocks fly by chance
	Galaxy.here = 0
	Galaxy.taken = {}
	var w: Array = await _world(7, 60.0)
	var p: Player = w[0]
	var c: Campaign = w[1]
	var v := Volcano.new()
	p.add_child(v)
	ok(await v.find(p, c, Galaxy.now()), "there is room for it, %.0f m high" % v.high)
	p.volcano = v
	var near := 1e9
	for s in c.sites: near = minf(near, Vector3(s.dir[0], s.dir[1], s.dir[2]).distance_to(Vector3(v.at[0], v.at[1], v.at[2]) / p.frame.radius) * p.frame.radius)
	ok(near > v.high * 3.0 + 2000.0, "no town within %.1f km" % (near / 1000.0))
	for go in 3:
		var q := p.frame.to_world(v.at[0], v.at[1], v.at[2])
		p.frame.advance(q.x, q.z, 0.0)
	p.flight.mode = Flight.Mode.FLY
	# a bomb in the lake
	p.flight.altitude = v.lava() + v.high
	v.update(0.016)
	ok(v.fury <= 0.0, "asleep")
	var b := Bombs.Bomb.new()
	b.pos = v.position + v._up() * v.lava()
	p.war.bombs.falling.append(b)
	v.update(0.016)
	p.war.bombs.falling.clear()
	ok(v.fury > 20.0, "a bomb in the crater wakes it")
	# rising air
	p.flight.vel = Vector3.ZERO
	v.update(0.1)
	ok(p.flight.vel.y > 0.5, "the hot air lifts you, %.1f m/s in a tenth of a second" % p.flight.vel.y)
	p.hull = 1e6
	var most := 0
	for i in 60 * 65:
		p.hull = 1e6
		v.update(1.0 / 60.0)
		most = maxi(most, v._spat.size())
	ok(most > 5 and v.fury <= 0.0 and v._spat.is_empty(), "it threw rocks, %d in the air at once, and calmed down" % most)
	# the heat never kills by itself
	p.hull = 30.0
	p.field = 0.0
	p.flight.altitude = v.lava() + 10.0
	for i in 60 * 6: v.update(1.0 / 60.0)
	ok(p.hull >= 4.0 and p.hull < 30.0, "the heat burns but does not kill: %.0f left" % p.hull)
	# out again
	var had := Galaxy.salvage
	p.flight.altitude = v.lava() + v.high * 0.5
	v.update(0.016)
	ok(Galaxy.salvage == had + Volcano.DIVE_PAY and Galaxy.taken[0].has("Volcano"), "in and out pays %d, once" % Volcano.DIVE_PAY)
	print("PASS volcano" if fails == 0 else "FAIL volcano")
	quit(fails)
