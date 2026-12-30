extends SceneTree
## Run: godot --headless --path . -s tests/test_flight.gd
var fails := 0

func ok(cond: bool, what: String) -> void:
	print(("ok    " if cond else "FAIL  ") + what)
	if not cond: fails += 1

func fly(f: Flight, secs: float, each := Callable()) -> void:
	for i in int(secs * 60.0):
		if each.is_valid(): each.call(f)
		f.step(1.0 / 60.0, exp(-maxf(f.altitude, 0.0) / 4600.0))

func heading(f: Flight) -> float:
	return rad_to_deg(atan2(f.forward().x, -f.forward().z))

func _init() -> void:
	var f := Flight.new(); fly(f, 20.0)
	ok(absf(f.altitude - 1500.0) < 60.0 and f.vel.length() > 110.0, "hands off holds height: %.0f m change, %.0f m/s, wing angle %.1f" % [f.altitude - 1500.0, f.vel.length(), rad_to_deg(f.alpha)])
	f = Flight.new(); f.faster = true; fly(f, 7.0); ok(f.vel.length() > 230.0 and f.boosting, "shift reaches %.0f m/s with afterburner" % f.vel.length())
	fly(f, 4.0); ok(f.fuel == 0.0, "afterburner runs out"); f.faster = false; fly(f, 7.0); ok(f.fuel > 0.95, "and refills")
	f = Flight.new(); f.slower = true; fly(f, 4.0); ok(f.vel.length() < 95.0, "control slows to %.0f m/s" % f.vel.length())
	f = Flight.new(); f.altitude = 3000.0; f.slower = true; var saw := [false, false, 0.0]
	fly(f, 14.0, func(x: Flight) -> void:
		saw[0] = saw[0] or x.stall_warning; saw[1] = saw[1] or x.stalled; saw[2] = maxf(saw[2], -x.vel.y))
	ok(saw[0] and saw[1], "too slow: warning, then stall (fell at up to %.0f m/s)" % saw[2])
	f.slower = false; f.faster = true; f.pitch = 0.0; fly(f, 9.0); f.faster = false
	ok(not f.stalled and f.vel.length() > 90.0 and f.altitude > 300.0, "power and no pulling recovers it at %.0f m, %.0f m/s" % [f.altitude, f.vel.length()])
	f = Flight.new(); f.altitude = 3000.0; f.throttle = 0.2; f.vel = Vector3(0, 0, -72); saw = [false, 0.0]; f.pitch = 1.0
	fly(f, 1.0, func(x: Flight) -> void: saw[0] = saw[0] or x.stalled)
	ok(not saw[0], "pulling hard at 260 km/h does not stall")
	f = Flight.new(); f.altitude = 3000.0; f.throttle = 0.0; f.vel = Vector3(0, 0, -44); saw = [false, 0.0]; f.pitch = 1.0
	fly(f, 4.0, func(x: Flight) -> void:
		saw[0] = saw[0] or x.stalled; saw[1] = maxf(saw[1], absf(x.bank())))
	ok(saw[0] and saw[1] > 0.4, "pulling hard when slow stalls and drops a wing: %.0f degrees" % rad_to_deg(saw[1]))
	f = Flight.new(); var h0 := heading(f); f.turn = 1.0; fly(f, 5.0)
	var went := fposmod(heading(f) - h0, 360.0)
	ok(went > 90.0 and went < 300.0 and absf(f.altitude - 1500.0) < 90.0, "D turns right %.0f degrees in 5 s, height change %.0f" % [went, f.altitude - 1500.0])
	var v0 := f.vel.length(); f.pitch = 1.0; fly(f, 1.5); ok(f.g_load > 3.0, "pulling in the turn: %.1f g, speed %.0f to %.0f" % [f.g_load, v0, f.vel.length()])
	f.pitch = 0.0; f.turn = 0.0; fly(f, 4.0); ok(f.basis.y.y > 0.95, "levels after a turn")
	f = Flight.new(); f.pitch = 1.0; fly(f, 1.0); ok(f.forward().y > 0.35, "W pulls the nose up: %.2f" % f.forward().y)
	f = Flight.new(); f.barrel_roll(1.0); var most := [0.0]; fly(f, 4.0, func(x: Flight) -> void: most[0] = maxf(most[0], x._rolled))
	ok(f.basis.y.y > 0.93 and most[0] > 5.0, "one-tap roll goes round and comes back: height change %.0f m, off course %.1f degrees" % [f.altitude - 1500.0, heading(f)])
	f = Flight.new(); f.altitude = 6.0; f.vel = Vector3(0, -12, -140); f.basis = Basis.looking_at(f.vel); fly(f, 0.8)
	ok(&"skip" in f.events and f.mode == Flight.Mode.FLY, "flat and fast skips off the water")
	f = Flight.new(); f.altitude = 60.0; f.vel = Vector3(0, -110, -90); f.basis = Basis.looking_at(f.vel); fly(f, 2.0)
	ok(f.mode == Flight.Mode.WATER and f.altitude < -8.0, "nose-first dive goes under: %.0f m" % f.altitude)
	fly(f, 4.0, func(x: Flight) -> void: x.pitch = 1.0 if x.forward().y < 0.8 else 0.0)
	f.pitch = 0.0; f.faster = true; f.throttle = 1.0; f.fuel = 1.0; var top := [-1e9]; fly(f, 6.0, func(x: Flight) -> void: top[0] = maxf(top[0], x.altitude))
	ok(top[0] > 15.0 and f.mode != Flight.Mode.WRECKED, "powering up breaches: %.0f m above the sea" % top[0])
	f = Flight.new(); f.altitude = 8.0; f.vel = Vector3(0, -90, -60); fly(f, 1.0); ok(&"slap" in f.events and f.mode != Flight.Mode.WRECKED, "belly first into the sea hurts, and no more")
	f = Flight.new(); f.ground = 100.0; f.altitude = 103.0; f.vel = Vector3(0, -4, -75); f.throttle = 0.1; f.slower = true; fly(f, 8.0)
	ok(f.mode == Flight.Mode.LANDED and f.vel.length() < 3.0, "gentle touchdown rolls to a stop")
	ok(f.events.count(&"land") == 1 and f.gear_down and not f.backing, "wheels down, and braking does not roll on backward")
	f.slower = false; fly(f, 0.2); f.slower = true; f.turn = 1.0; h0 = heading(f); fly(f, 4.0)
	ok(f.vel.dot(f.forward()) < -5.0 and absf(wrapf(heading(f) - h0, -180.0, 180.0)) > 90.0, "Control again backs up at %.0f m/s and turns %.0f degrees" % [-f.vel.dot(f.forward()), absf(wrapf(heading(f) - h0, -180.0, 180.0))])
	f.turn = 0.0; f.slower = false; f.faster = true; f.pitch = 0.6
	fly(f, 6.0); ok(f.mode == Flight.Mode.FLY and f.altitude > 105.0, "power takes off again: %.0f m up" % (f.altitude - 100.0))
	f = Flight.new(); f.ground = 0.0; f.water = -50.0; f.altitude = 60.0; f.throttle = 0.18; f.vel = Vector3(0, -9, -84); f.pitch = 0.0
	fly(f, 16.0, func(x: Flight) -> void: x.pitch = -0.35 if x.vel.y > -7.0 and x.altitude > 4.0 else 0.0; x.slower = x.mode == Flight.Mode.LANDED)
	ok(f.mode == Flight.Mode.LANDED, "a rough keyboard approach still lands: mode %d, %s" % [f.mode, f.wreck_reason])
	f = Flight.new(); f.ground = 0.0; f.water = -50.0; f.altitude = 300.0; f.vel = Vector3(0, -120, -60); f.basis = Basis.looking_at(f.vel); fly(f, 6.0)
	ok(f.mode == Flight.Mode.WRECKED and f.altitude >= 1.0, "flying into the ground wrecks it")
	# a lost wing: it leans by itself, you can hold it level, turn both ways, and land
	for side: float in [-1.0, 1.0]:
		f = Flight.new(); f.tear_wing(side); fly(f, 6.0)
		var lean1 := f.bank()
		var hold := func(x: Flight) -> void: x.turn = signf(-x.bank()) if absf(x.bank()) > 0.12 else 0.0
		fly(f, 3.0, hold); var at1 := f.altitude; fly(f, 15.0, hold)
		ok(lean1 * side > 0.25 and absf(lean1) < 1.2 and absf(f.bank()) < 0.35 and absf(f.altitude - at1) < 150.0, "wing lost on side %+.0f: leans %.0f degrees, steering holds it at %.0f, height change %.0f m in 15 s" % [side, rad_to_deg(lean1), rad_to_deg(f.bank()), f.altitude - at1])
		f.turn = -side; var h1 := heading(f); fly(f, 5.0); var gone := absf(wrapf(heading(f) - h1, -180.0, 180.0))
		ok(gone > 15.0, "and it still turns away from that side: %.0f degrees in 5 s" % gone)
		f = Flight.new(); f.ground = 0.0; f.water = -50.0; f.altitude = 90.0; f.throttle = 0.2; f.vel = Vector3(0, -6, -92); f.tear_wing(side)
		fly(f, 25.0, func(x: Flight) -> void:
			hold.call(x); x.pitch = -0.35 if x.vel.y > -6.0 and x.altitude > 4.0 else 0.0; x.slower = x.vel.length() > 80.0 or x.mode == Flight.Mode.LANDED)
		ok(f.mode == Flight.Mode.LANDED, "and lands: %s" % f.wreck_reason)
	f = Flight.new(); f.altitude = 16000.0; f.throttle = 1.0; f.faster = true; fly(f, 12.0)
	ok(f.vel.length() > 4000.0, "cruise reaches %.0f m/s" % f.vel.length()); f.faster = false; fly(f, 4.0); ok(f.vel.length() < 520.0, "leaving cruise slows to %.0f m/s" % f.vel.length())
	# Skim: burning low over the sea never runs dry; high up it does
	var tank := []
	for high: float in [15.0, 600.0]:
		f = Flight.new(); f.can_skim = true; f.altitude = high; f.throttle = 1.0; f.faster = true
		fly(f, 9.0, func(x: Flight) -> void:
			x.altitude = high; x.vel.y = 0.0)
		tank.append(f.fuel)
	ok(tank[0] > 0.9 and tank[1] == 0.0, "skim keeps the afterburner full down low (%.2f) but not up high (%.2f)" % tank)
	# Sling: the same dive and pull-out, with and without it
	var fast := []
	for on: bool in [false, true]:
		f = Flight.new(); f.altitude = 3000.0; f.can_sling = on; f.pitch = -1.0
		fly(f, 3.6, func(x: Flight) -> void: x.pitch = -1.0 if x.forward().y > -0.7 else 0.0)
		f.pitch = 1.0
		fly(f, 3.0, func(x: Flight) -> void: x.pitch = 1.0 if x.forward().y < 0.0 else 0.0)
		f.pitch = 0.0
		var peak := [0.0]
		fly(f, 3.0, func(x: Flight) -> void: peak[0] = maxf(peak[0], x.vel.length()))
		fast.append(peak[0])
	ok(fast[1] > fast[0] + 60.0 and fast[1] < 480.0, "sling throws you out of a dive: %.0f m/s against %.0f" % [fast[1], fast[0]])
	f = Flight.new(); f.can_sling = true; f.turn = 1.0; fly(f, 6.0); ok(not &"sling" in f.events, "ordinary flying does not set it off")
	# damage: the more of it, the worse it flies
	var fell := []
	var drift := []
	var spun := []
	for d: float in [0.0, 0.35, 0.6, 0.9]:
		f = Flight.new(); f.damage = d; f.pull = 1.0; f.throttle = 1.0; fly(f, 20.0)
		fell.append(int(f.altitude - 1500.0)); drift.append(absf(heading(f)))
		f = Flight.new(); f.damage = d; f.pitch = 1.0; var w1 := f.vel.normalized(); fly(f, 1.5); spun.append(rad_to_deg(w1.angle_to(f.vel)))
	ok(fell[1] > -120 and drift[1] > 8.0 and drift[1] < 170.0, "a light hit pulls it off course (%.0f degrees in 20 s) but it holds height (%d m)" % [drift[1], fell[1]])
	ok(spun[1] < spun[0] and spun[2] < spun[1] and spun[3] < spun[2], "pulling up gets weaker with damage: %s degrees in 1.5 s" % str(spun.map(func(x: float) -> int: return int(x))))
	ok(fell[3] < -150 and fell[3] > -1450, "hit hard it sinks even at full power: %d m in 20 s, against %d m whole" % [fell[3], fell[0]])
	f = Flight.new(); f.damage = 0.9; f.pull = 1.0; fly(f, 6.0)
	var lean := absf(f.bank()); f.turn = -0.6; fly(f, 1.5)
	ok(lean > 0.2 and lean < 0.9 and f.bank() < 0.1, "nearly dead it leans %.0f degrees by itself, and A still brings it back" % rad_to_deg(lean))
	# agility: pulling and turning at an ordinary speed, without stalling
	f = Flight.new(); f.pitch = 1.0; var way0 := f.vel.normalized(); var most_a := [0.0, false, 0.0]
	fly(f, 2.0, func(x: Flight) -> void: most_a[0] = maxf(most_a[0], x.g_load); most_a[1] = most_a[1] or x.stalled)
	ok(rad_to_deg(way0.angle_to(f.vel)) > 65.0 and not most_a[1], "S bends the path %.0f degrees in 2 s, %.1f g, no stall" % [rad_to_deg(way0.angle_to(f.vel)), most_a[0]])
	f = Flight.new(); h0 = heading(f); f.turn = 1.0; fly(f, 4.0)
	went = fposmod(heading(f) - h0, 360.0)
	ok(went > 75.0 and went < 150.0 and absf(f.altitude - 1500.0) < 120.0, "D turns %.0f degrees in 4 s, height change %.0f m" % [went, f.altitude - 1500.0])
	# at a run the turn must bite at once, not lie on its side waiting
	f = Flight.new(); f.vel = Vector3(0, 0, -220); f.throttle = 0.8; h0 = heading(f); f.turn = 1.0; fly(f, 1.5)
	ok(heading(f) - h0 > 9.0, "fast, D has turned %.0f degrees after 1.5 s" % (heading(f) - h0))
	# steering vanes from the shop help climbs and turns, at speed too
	for key: String in ["pitch", "turn"]:
		var bent := []
		for vanes: float in [1.0, 1.36]:
			f = Flight.new(); f.vel = Vector3(0, 0, -200); f.nimble = vanes; f.set(key, 1.0); var from := f.vel.normalized(); fly(f, 1.2)
			bent.append(rad_to_deg(from.angle_to(f.vel)))
		ok(bent[1] > bent[0] * 1.12 and bent[1] < bent[0] * 1.8, "three sets of vanes, %s: %.0f degrees against %.0f" % [key, bent[1], bent[0]])
	# a full loop, just by holding S
	f = Flight.new(); f.pitch = 1.0; var seen := [false, false, 0.0]
	for i in 60 * 14:
		f.step(1.0 / 60.0, exp(-f.altitude / 4600.0))
		seen[0] = seen[0] or f.basis.y.y < -0.9; seen[1] = seen[1] or f.stalled
		if seen[0] and f.basis.y.y > 0.95 and f.forward().y > -0.2: break
		seen[2] += 1.0 / 60.0
	ok(seen[0] and f.basis.y.y > 0.95 and seen[2] < 11.0 and not seen[1], "holding S flies a whole loop in %.1f s, wings %.0f degrees off level at the end" % [seen[2], absf(rad_to_deg(f.bank()))])
	# half a loop, let go: it stays upside down and holds its height
	f = Flight.new(); f.pitch = 1.0
	for i in 600:
		f.step(1.0 / 60.0, 0.75)
		if f.basis.y.y < -0.97: break
	f.pitch = 0.0; fly(f, 1.5); var high0 := f.altitude; fly(f, 8.0)
	ok(f.basis.y.y < -0.9 and absf(f.altitude - high0) < 90.0, "upside down it stays upside down: %.2f, height change %.0f m in 8 s" % [f.basis.y.y, f.altitude - high0])
	f.turn = 1.0; var b0 := f.bank(); fly(f, 0.6); ok(absf(wrapf(f.bank() - b0, -PI, PI)) > 0.4, "D rolls it from there"); fly(f, 2.5); f.turn = 0.0; fly(f, 3.0); ok(f.basis.y.y > 0.95, "and it comes back upright")
	f = Flight.new(); f.roll = 1.0; fly(f, 0.45); f.roll = 0.0; fly(f, 0.5); var kept := f.bank(); fly(f, 1.0)
	ok(absf(kept) > 0.5 and absf(wrapf(f.bank() - kept, -PI, PI)) < 0.35, "let go in the middle of a roll and it stays: %.0f, then %.0f degrees" % [rad_to_deg(kept), rad_to_deg(f.bank())])
	var worst := 0.0
	for s in 6:
		f = Flight.new(); f.altitude = 9000.0; seed(s); fly(f, 60.0, func(x: Flight) -> void:
			if randf() < 0.05: x.pitch = randi_range(-1, 1); x.turn = randi_range(-1, 1); x.roll = randi_range(-1, 1); x.faster = randf() < 0.5; x.slower = randf() < 0.3)
		worst = maxf(worst, f.vel.length() if f.vel.is_finite() and f.basis.is_finite() else 1e9)
	ok(worst < 5200.0, "six minutes of random keys stay sane")
	var dips := {"shallow with W held": [Vector3(0, -16, -140), Vector3(0, -16, -140), -0.6], "a fast dive": [Vector3(0, -200, -300), Vector3(0, -200, -300), 0.0], "nose 40 degrees off": [Vector3(0, -90, -90), Vector3(0, -8, -90), 0.0], "upside down": [Vector3(0, -40, -110), Vector3(0, -40, -110), 0.0]}
	for k: String in dips:
		f = Flight.new(); f.ground = -400.0; f.water = 0.0; f.altitude = 25.0
		f.vel = dips[k][0]; f.pitch = dips[k][2]; f._p = f.pitch
		f.basis = Basis.looking_at(dips[k][1], Vector3.DOWN if k == "upside down" else Vector3.UP)
		var under := false
		for i in 120:
			f.step(1.0 / 60.0)
			under = under or f.mode == Flight.Mode.WATER
		ok(under and f.mode != Flight.Mode.WRECKED, "into the water, %s %s" % [k, f.wreck_reason])
	f = Flight.new(); f.ground = -400.0; f.water = 0.0; f.altitude = 5.0; f.vel = Vector3(0, -190, 0); f.basis = Basis.IDENTITY; fly(f, 0.5)
	ok(f.mode == Flight.Mode.WRECKED, "flat on its belly from high up still breaks it")
	# S and W do much the same whether you are slow or fast
	var rates := []
	for v: float in [65.0, 90.0, 130.0, 200.0, 300.0]:
		f = Flight.new(); f.altitude = 2500.0; f.throttle = clampf(v / 300.0, 0.2, 1.0); f.vel = Vector3(0, 0, -v); f.pitch = 1.0; f._p = 1.0
		var nose := f.forward(); var hung := [false]
		fly(f, 1.0, func(x: Flight) -> void: hung[0] = hung[0] or x.stalled)
		rates.append(rad_to_deg(nose.angle_to(f.forward())))
		ok(not hung[0], "S for a second at %.0f km/h: nose up %.0f degrees, path %.0f" % [v * 3.6, rates[-1], rad_to_deg(nose.angle_to(f.vel))])
	ok(rates.max() < rates.min() * 2.2, "within %.1f times of each other" % (rates.max() / rates.min()))
	# W and S have weight: a gentle start, full strength after about a second
	for key: float in [1.0, -1.0]:
		f = Flight.new(); f.altitude = 3000.0; f.vel = Vector3(0, 0, -100); f.pitch = key; var builds := []
		for part in 5: fly(f, 0.25); builds.append(absf(f._p))
		ok(builds[0] < 0.25 and builds[1] < 0.5 and builds[2] < 0.8 and builds[3] > 0.9, "%s builds up: %s" % ["S" if key > 0.0 else "W", str(builds.map(func(x: float) -> float: return snappedf(x, 0.01)))])
		f.pitch = 0.0; fly(f, 0.3); ok(f._p == 0.0, "and lets go in a third of a second")
		f = Flight.new(); f.altitude = 3000.0; f.throttle = 1.0; f.vel = Vector3(0, 0, -260); f.pitch = key; fly(f, 0.15); var early := absf(f._p); fly(f, 0.25)
		ok(early < 0.6 and absf(f._p) > 0.95, "at speed it answers much sooner: %.2f, then %.2f" % [early, absf(f._p)])
	# taking off with S held: no jump in where the nose points or how fast it turns
	f = Flight.new(); f.ground = 0.0; f.water = -50.0; f.altitude = 1.0; f.mode = Flight.Mode.LANDED; f.vel = Vector3(0, 0, -50); f.faster = true; f.throttle = 1.0; f.pitch = 1.0
	var jolt := [0.0, 0.0, f.forward(), 0.0, 0]
	fly(f, 5.0, func(x: Flight) -> void:
		x.pitch = 1.0 if x.forward().y < 0.35 else 0.0
		var by: float = rad_to_deg((jolt[2] as Vector3).angle_to(x.forward())) * 60.0
		jolt[0] = maxf(jolt[0], by); jolt[1] = maxf(jolt[1], absf(by - jolt[3])); jolt[3] = by; jolt[2] = x.forward())
	ok(f.mode == Flight.Mode.FLY and f.altitude > 60.0 and f.events.count(&"takeoff") == 1 and jolt[1] < 12.0, "takeoff is smooth: turns at most %.0f degrees a second, biggest jolt %.1f, %.0f m up" % [jolt[0], jolt[1], f.altitude])
	# a tapped roll always ends the right way up
	for side: float in [-1.0, 1.0]:
		for tilt: float in [180.0, 150.0, -150.0, 120.0, -120.0, 75.0, -75.0, 20.0]:
			f = Flight.new(); f.basis = Basis(Vector3.BACK, deg_to_rad(-tilt)); f.free = absf(tilt) > 90.0
			f.barrel_roll(side); var far := [0.0]; var last := [f.bank()]
			fly(f, 3.0, func(x: Flight) -> void:
				far[0] += wrapf(x.bank() - last[0], -PI, PI); last[0] = x.bank())
			var turned := absf(rad_to_deg(far[0]))
			ok(f.basis.y.y > 0.93 and (turned < 300.0 if absf(tilt) > 105.0 else turned > 200.0), "roll %s from %.0f degrees: round by %.0f, ends %.0f off level" % ["right" if side > 0 else "left", tilt, turned, absf(rad_to_deg(f.bank()))])
	print("PASS" if fails == 0 else "%d FAILED" % fails); quit(fails)
