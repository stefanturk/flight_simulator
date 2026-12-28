extends SceneTree
## Run: godot --headless --path . -s tests/test_flight.gd
## Checks the flying promises: glide, dive, boost, skip, dive under, breach, land, take off, cruise.
var fails := 0

func ok(cond: bool, what: String) -> void:
	print(("ok    " if cond else "FAIL  ") + what)
	if not cond: fails += 1

func fly(f: Flight, secs: float, each := Callable()) -> void:
	for i in int(secs * 60.0):
		if each.is_valid(): each.call(f)
		f.step(1.0 / 60.0, exp(-maxf(f.altitude, 0.0) / 4600.0))

func _init() -> void:
	var f := Flight.new(); fly(f, 20.0)
	ok(absf(f.altitude - 1500.0) < 400.0 and f.vel.length() > 60.0, "open wings glide: 20 s, height change %.0f m, %.0f m/s" % [f.altitude - 1500.0, f.vel.length()])
	var g := Flight.new(); g.wings_open = false; fly(g, 20.0)
	ok(g.altitude < f.altitude - 200.0 and g.vel.length() > f.vel.length() + 15.0, "folded wings sink faster and fly faster: %.0f m, %.0f m/s" % [g.altitude - 1500.0, g.vel.length()])
	f = Flight.new(); f.wings_open = false; f.boost = true; fly(f, 3.5)
	ok(f.vel.length() > 220.0, "boost reaches %.0f m/s" % f.vel.length())
	fly(f, 2.0); ok(f.fuel == 0.0, "boost runs out"); f.boost = false; f.wings_open = true; fly(f, 5.5); ok(f.fuel > 0.95, "boost refills while gliding")
	f = Flight.new(); f.turn = 1.0; var h0 := atan2(f.forward().x, -f.forward().z); fly(f, 3.0)
	ok(rad_to_deg(wrapf(atan2(f.forward().x, -f.forward().z) - h0, -PI, PI)) > 60.0, "right key turns right by %.0f degrees in 3 s" % rad_to_deg(wrapf(atan2(f.forward().x, -f.forward().z) - h0, -PI, PI)))
	f.turn = 0.0; fly(f, 3.0); ok(f.basis.y.y > 0.97, "levels itself after a turn")
	f = Flight.new(); f.pitch = 1.0; fly(f, 1.0); ok(f.forward().y > 0.4, "up key pulls the nose up")
	f = Flight.new(); f.barrel_roll(1.0); fly(f, 1.6); ok(f.basis.y.y > 0.9, "barrel roll ends upright")
	f = Flight.new(); f.altitude = 6.0; f.vel = Vector3(0, -12, -140); f.basis = Basis.looking_at(f.vel); f.step(1.0/60.0); fly(f, 0.8)
	ok(&"skip" in f.events, "flat and fast skips off the water")
	f = Flight.new(); f.altitude = 60.0; f.vel = Vector3(0, -110, -90); f.basis = Basis.looking_at(f.vel); f.wings_open = false; fly(f, 1.6)
	ok(f.mode == Flight.Mode.WATER and f.altitude < -8.0, "steep dive goes under: %.0f m" % f.altitude)
	fly(f, 4.0, func(x: Flight) -> void: x.pitch = 1.0 if x.forward().y < 0.8 else 0.0)
	ok(f.forward().y > 0.7, "nose comes up under water: %.2f" % f.forward().y); f.pitch = 0.0; f.boost = true; var top := [-1e9]; fly(f, 4.0, func(x: Flight) -> void: top[0] = maxf(top[0], x.altitude))
	ok(top[0] > 15.0, "boosting up breaches: %.0f m above the sea" % top[0])
	f = Flight.new(); f.ground = 100.0; f.altitude = 103.0; f.vel = Vector3(0, -4, -50); fly(f, 3.0)
	ok(f.mode == Flight.Mode.LANDED, "gentle touchdown lands"); f.boost = true; fly(f, 2.0); ok(f.mode == Flight.Mode.FLY and f.altitude > 120.0, "boost takes off")
	f = Flight.new(); f.ground = 0.0; f.water = -50.0; f.altitude = 300.0; f.vel = Vector3(0, -200, -60); f.basis = Basis.looking_at(f.vel); fly(f, 6.0)
	ok(f.altitude >= 1.0 and f.vel.is_finite(), "hard crash never ends under the ground")
	f = Flight.new(); f.altitude = 16000.0; f.cruise = true; fly(f, 12.0)
	ok(f.vel.length() > 4000.0, "cruise at height reaches %.0f m/s" % f.vel.length()); f.cruise = false; fly(f, 4.0); ok(f.vel.length() < 520.0, "leaving cruise slows to %.0f m/s" % f.vel.length())
	f = Flight.new(); seed(3); fly(f, 120.0, func(x: Flight) -> void:
		if randf() < 0.05: x.pitch = randi_range(-1, 1); x.turn = randi_range(-1, 1); x.roll = randi_range(-1, 1); x.boost = randf() < 0.5; x.wings_open = randf() < 0.5)
	ok(f.vel.is_finite() and f.basis.is_finite() and f.vel.length() < 600.0, "two minutes of random keys stay sane")
	print("PASS" if fails == 0 else "%d FAILED" % fails); quit(fails)
