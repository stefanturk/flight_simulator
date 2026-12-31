extends SceneTree
## Every world's sky, scorch marks, and that the shaders compile. Run: TEST=test_sky tools/battles.sh
var fails := 0
func ok(yes: bool, what: String) -> void:
	print("ok    " if yes else "FAIL  ", what)
	if not yes: fails += 1

func _initialize() -> void:
	for f: String in ["res://src/sky/planet.gdshader", "res://src/sky/planet_ring.gdshader", "res://addons/tidewater/shaders/sky.gdshader", "res://src/film.gdshader", "res://src/ship/vapour.gdshader", "res://addons/tidewater/shaders/water.gdshader"]:
		var s: Shader = load(f)
		ok(s.get_shader_uniform_list().size() > (0 if "vapour" in f else 3), "%s compiles" % f.get_file())
	ok((load("res://src/main.gd") as GDScript).can_instantiate(), "main.gd loads")
	Galaxy.make()
	var counts := []
	var worst := 180.0
	var frame := PlanetFrame.new()
	for s in Galaxy.stars:
		frame.radius = s.radius
		var sun := TidewaterSky.sun_direction_from_time(s.hour)
		var h := Heavens.new()
		get_root().add_child(h)
		h.setup(s, frame, sun)
		counts.append(h.bodies.size())
		if h.bodies.is_empty():
			ok(s.number == Galaxy.SECRET, "%s has an empty sky" % s.title)
			continue
		var big := h.position_of(h.bodies[0]).normalized()
		worst = minf(worst, rad_to_deg(big.angle_to(sun)))
		if big.y < 0.05 or big.z > 0.3: ok(false, "%s: the biggest is not in view: %s" % [s.title, big])
		for i in 20: frame.advance(100.0, 300.0, 500.0)
		h.step(sun, 11.0)
		if not (h.bodies[0][0] as Node3D).transform.is_finite(): ok(false, "%s is broken" % s.title)
		h.free()
	ok(worst > 18.0, "the biggest is never in the glare: at least %.0f degrees from the sun" % worst)
	print("      bodies: ", counts)
	var c := Scorch.new()
	get_root().add_child(c)
	await process_frame
	frame.radius = 40000.0
	c.add(frame, Vector3(200, 60, -300), 1.0, 10.0)
	c.add(frame, Vector3(200, -50, -900), 1.0, 10.0)
	ok(c.count() == 1, "a blast burns the ground but not the sea")
	var d: Decal = c.get_children().filter(func(x: Decal) -> bool: return x.visible)[0]
	var was := d.position
	frame.advance(0.0, -100.0, 60.0)
	c.update(frame, 12.0)
	ok((d.position - was).length() > 99.0 and (d.position - was).length() < 101.0, "it stays on the ground as you fly on")
	for i in 80: c.add(frame, Vector3(i * 60.0 - 2000.0, 90, 500), 1.0, 20.0 + i)
	ok(c.count() == Scorch.MANY, "never more than %d" % c.count())
	c.update(frame, 5.0)
	ok(c.count() == 0, "going back in time takes them away")
	print("FAIL" if fails else "PASS")
	quit(fails)
