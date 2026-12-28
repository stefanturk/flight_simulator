extends "res://tests/test_campaign.gd"
## Two players in one process, linked over this computer's own network. Run: TEST=test_net tools/battles.sh

func _side(name_: String, seed_: int) -> Array:
	var branch := Node.new()
	branch.name = name_
	root.add_child(branch)
	set_multiplayer(MultiplayerAPI.create_default_interface(), branch.get_path())
	var n := Net.new()
	n.name = "Net"
	n.auto_find = false
	n.port = 47899
	branch.add_child(n)
	var w: Array = await _world(seed_, 60.0)
	return [n, w[0], w[1]]

func _both(a: Array, b: Array, secs: float) -> void:
	for i in int(secs * 60.0):
		for x: Array in [a, b]:
			x[1].hull = maxf(x[1].hull, 60.0) if not _real_hull else x[1].hull
			x[1].step(1.0 / 60.0)
			(x[0] as Net)._process(1.0 / 60.0)
		if i % 2 == 0: await process_frame
var _real_hull := false

func _initialize() -> void:
	await process_frame
	var a: Array = await _side("A", 7)
	var b: Array = await _side("B", 7)
	var na: Net = a[0]
	var nb: Net = b[0]
	var pa: Player = a[1]
	var pb: Player = b[1]
	var ca: Campaign = a[2]
	var cb: Campaign = b[2]
	na.attach(pa, ca)
	nb.attach(pb, cb)
	na.look()
	nb.join("127.0.0.1")
	for i in 120:
		if na.linked() and nb.linked(): break
		await create_timer(0.02).timeout
	ok(na.linked() and nb.linked() and na.host and nb.guest(), "two games link up, one hosts")
	await _both(a, b, 1.5)
	ok(na.friend != null and nb.friend != null, "each sees the other's plane")
	pb.autopilot = func(x: Player) -> void:
		Pilot._hold(x.flight, 700.0)
		x.flight.turn = 0.4
	await _both(a, b, 3.0)
	var truth := na._out(Vector3.ZERO)
	var mine := nb._out(Vector3(0, pb.flight.altitude, 0))
	var seen := na.friend.at
	var off := Vector3(mine[0] - seen[0], mine[1] - seen[1], mine[2] - seen[2]).length()
	ok(off < 14.0 and truth.size() == 3, "in the right place, %.1f m off at %.0f m/s" % [off, pb.flight.vel.length()])
	# the host's battle is the guest's battle
	var s := ca.sites[0]
	var s2 := cb.sites[0]
	_go(pa, ca, s, 3200.0)
	_go(pb, cb, s2, 3000.0)
	await _both(a, b, 4.0)
	ok(s.guards.size() > 0 and s2.guards.size() == s.guards.size() and s2.raiders.size() == s.raiders.size(), "both wake %s: %d defenders and %d raiders in each game" % [s2.title, s2.guards.size(), s2.raiders.size()])
	var worst := 0.0
	var n := 0
	for u in pa.war.units:
		var c := pb.war.tagged(u.tag)
		if u.tag >= 0 and u.alive and u.falling < 0.0 and c and c.alive:
			worst = maxf(worst, Vector3(u.at[0] - c.at[0], u.at[1] - c.at[1], u.at[2] - c.at[2]).length())
			n += 1
	ok(n >= 6 and worst < 30.0, "%d units in the same places, the worst %.1f m apart" % [n, worst])
	var one: Unit = null
	for u in s2.raiders: if u.alive and u.falling < 0.0: one = u
	var there := pa.war.tagged(one.tag)
	pb.war.hurt_unit(one, 20.0, 0)
	await _both(a, b, 0.3)
	ok(there.hp < float(there.spec.hp), "the guest's hit counts in the host's game (%.0f left)" % there.hp)
	pb.war.hurt_unit(one, 200.0, 0)
	await _both(a, b, 0.5)
	ok((not there.alive or there.falling >= 0.0) and (not one.alive or one.falling >= 0.0), "and so does the kill, in both")
	for w in Campaign.WAVES:
		for u in pa.war.alive(Unit.Team.RAIDERS): if u.wave > 0: pa.war.hurt_unit(u, 999.0, 0)
		if w < Campaign.WAVES - 1: ca.update(Campaign.BREATH + 0.1)
		await _both(a, b, 0.4)
		if w < Campaign.WAVES - 1: ok(s.wave == w + 2 and s2.wave == s.wave and cb._left(s2.raiders) == ca._left(s.raiders), "wave %d comes in both games, %d raiders" % [s2.wave, cb._left(s2.raiders)])
	await _both(a, b, 0.5)
	pa.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 700.0)
	pb.autopilot = func(x: Player) -> void:
		x.flight.mode = Flight.Mode.LANDED
		x.flight.vel = Vector3.ZERO
	_land(pb, cb, s2)
	await _both(a, b, 1.0)
	ok(s.state == "friend" and s2.state == "friend", "the guest lands and both make friends (%s, %s)" % [s.state, s2.state])
	# rewinding moves only you
	var before := pa.war.units.size()
	pa.rewind()
	await _both(a, b, 2.0)
	ok(pa.war.units.size() >= before - 2 and na.linked(), "going back in time leaves your friend's battle alone")
	# duel
	pb.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 700.0)
	pb.flight.mode = Flight.Mode.FLY
	pb.flight.vel = Vector3(0, 0, -130)
	pb.flight.altitude = 700.0
	na.set_duel(true)
	await _both(a, b, 0.5)
	ok(nb.duel and pa.war.hostile(0, na.friend.team), "a duel makes you enemies")
	_real_hull = true
	pb.hull = 100.0
	pa.war.hurt_unit(na.friend, 30.0, 0)
	await _both(a, b, 0.2)
	ok(pb.hull < 75.0, "a hit in a duel hurts them (%.0f left)" % pb.hull)
	# a missile between duellists: fired straight at them from behind, no flares
	pb.hull = 100.0
	pa.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 700.0)
	var f := na.friend
	var back := f.rot.z.normalized()
	var m := pa.war.launch(f.pos + back * 500.0, f.vel, -back, Unit.Team.YOU, f, false)
	na.missile(m)
	await _both(a, b, 0.2)
	var coming := pb.war.missiles.filter(func(x: War.Missile) -> bool: return x.at_you).size()
	await _both(a, b, 6.0)
	ok(coming == 1 and pb.hull < 95.0, "a duel missile chases the other player and hits (%d coming, hull %.0f)" % [coming, pb.hull])
	pb.hull = 100.0
	pb.flight.mode = Flight.Mode.FLY
	na.set_duel(false)
	await _both(a, b, 0.3)
	pb.hull = 100.0
	pa.war.hurt_unit(na.friend, 30.0, 0)
	await _both(a, b, 0.2)
	ok(pb.hull > 99.0, "but not between friends")
	var fire := func(x: Player) -> void:
		Pilot._hold(x.flight, 700.0)
		x.guns.firing = true
	pb.autopilot = fire
	pa.war.rounds.clear()
	var most := 0
	for i in 60:
		await _both(a, b, 0.017)
		most = maxi(most, pa.war.rounds.filter(func(r: Array) -> bool: return r[3] == Unit.Team.YOU and r[4] == 0.0).size())
	ok(most > 3, "your friend's shots are drawn in your game (%d at once)" % most)
	pb.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 700.0)
	nb.leave()
	for i in 60:
		if na.state == "off": break
		await create_timer(0.02).timeout
	ok(na.state == "off" and na.friend == null, "leaving is noticed")
	await _both(a, b, 1.0)
	ok(pa.flight.vel.is_finite() and pb.flight.vel.is_finite(), "and both fly on alone")
	# finding each other: a call from a lower number is answered by joining, a higher one is left to join us
	var c := Net.new()
	c.name = "Net"
	c.port = 47898
	var branch := Node.new()
	branch.name = "C"
	root.add_child(branch)
	set_multiplayer(MultiplayerAPI.create_default_interface(), branch.get_path())
	branch.add_child(c)
	c._id = 500
	c._call_in = 999.0 # listen only, nothing goes out on the network
	c.look()
	var caller := PacketPeerUDP.new()
	caller.set_dest_address("127.0.0.1", Net.CALL)
	for word: String in ["%s 900" % Net.HELLO, "rubbish", "%s 500" % Net.HELLO]: caller.put_packet(word.to_utf8_buffer())
	await create_timer(0.1).timeout
	c._process(0.016)
	ok(c.host and c.state == "looking", "keeps hosting for a higher number, rubbish and itself")
	caller.put_packet(("%s 100" % Net.HELLO).to_utf8_buffer())
	await create_timer(0.1).timeout
	c._process(0.016)
	ok(not c.host, "joins a lower number")
	c.leave()
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
