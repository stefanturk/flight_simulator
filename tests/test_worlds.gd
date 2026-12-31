extends SceneTree
## Tunnels, the depth of the seas, and second suns. Run: TEST=test_worlds tools/battles.sh
const Flat := preload("res://tests/test_war.gd")
var fails := 0
func ok(yes: bool, what: String) -> void:
	print("ok    " if yes else "FAIL  ", what)
	if not yes: fails += 1

func _initialize() -> void:
	Galaxy.make()
	# the seas
	var worst := 0.0
	var last := 0.0
	var falls := true
	for k: float in [0.1, 1.0, 5.0, 9.0]:
		last = 1.0
		for i in 900:
			var h := -float(i)
			var d := PlanetTerrain.deep(h, k)
			falls = falls and d < last
			last = d
			worst = maxf(worst, absf(PlanetTerrain.plain(d, k) - h))
	ok(falls and worst < 0.05, "a deeper sea can be turned back into the plain one, wrong by %.3f m at most" % worst)
	ok(PlanetTerrain.deep(-34.0, 9.0) == -34.0 and PlanetTerrain.deep(50.0, 9.0) == 50.0, "coasts and land stay as they are")
	print("      a town at 82 m now lies at: ", Culture.SUNKEN.map(func(i: int) -> int: return int(PlanetTerrain.deep(-82.0, Galaxy.stars[i].sea_deep))))
	var glsl := FileAccess.get_file_as_string("res://src/terrain/terrain_gen.glsl")
	ok(glsl.contains("pc.strip.y * (x * x / (x + 25.0) + 160.0 * smoothstep(95.0, 175.0, x))"), "the shader uses the same sum")
	# the suns
	ok(Galaxy.stars.filter(func(s: Galaxy.Star) -> bool: return s.twin != Color.BLACK).size() == Galaxy.TWINS.size(), "%d worlds have two suns" % Galaxy.TWINS.size())
	# a road through a hill
	var p := Player.new()
	p.frame = PlanetFrame.new()
	p.frame.radius = 20000.0
	var land := Flat.FlatGround.new()
	land.level = 160.0
	p.terrain = land
	p.ocean = Flat.CalmSea.new()
	p.cam = Camera3D.new()
	root.add_child(p.cam)
	root.add_child(p)
	await process_frame
	p.set_process(false)
	var way := Skyway.new()
	way.frame = p.frame
	way._b = Builder.new(9, Color(0.1, 0.7, 0.8))
	root.add_child(way)
	var l := Skyway.Link.new()
	var up := p.frame.up_dir()
	var north := p.frame.dir_to_planet(Vector3(0, 0, -1)).normalized()
	for i in 21:
		var a := (i - 4) * 110.0 / 20000.0
		l.dirs.append((up * cos(a) + north * sin(a)).normalized())
		l.high.append(60.0)
		l.land.append(59.0 if i < 8 or i > 14 else 160.0)
	l.long = 2200.0
	way._find_tunnels(l)
	way.links.append(l)
	for i in range(0, 20, 10): way._chunk(l, i, i + 10)
	ok(l.bored.count(1) == 8 and l.bored[7] == 1 and l.bored[14] == 1, "the tunnel runs from where the road skims the ground to where it does again: %d stretches" % l.bored.count(1))
	p.skyway = way
	var fly := func(x: float, h: float, secs: float) -> Array:
		p.frame.go_to([float(up.x), float(up.y), float(up.z)])
		p.frame.advance(x, 0.0, 0.0)
		p.flight.mode = Flight.Mode.FLY
		p.flight.wreck_reason = ""
		way._look = 0
		var most := 0
		for i in int(secs * 60.0):
			p.frame.advance(0.0, -1.5, h)
			p.flight.altitude = h
			p.flight.ground = 160.0
			way.hold(p)
			if way.inside: most += 1
			if way.inside and p.flight.ground > 61.0: most = -9999
			if p.flight.mode == Flight.Mode.WRECKED: break
		return [most, p.flight.mode, p.flight.wreck_reason]
	var got: Array = fly.call(0.0, 67.0, 22.0)
	ok(got[1] == Flight.Mode.FLY and got[0] > 500, "you can fly right through: %s" % [got])
	ok(not way.inside, "and out at the other end")
	got = fly.call(9.0, 67.0, 22.0)
	ok(got[1] == Flight.Mode.FLY and got[0] > 500, "off the middle too: %s" % [got])
	got = fly.call(14.0, 67.0, 22.0)
	ok(got[1] == Flight.Mode.WRECKED, "its wall is hard: %s" % [got])
	got = fly.call(0.0, 76.5, 22.0)
	ok(got[1] == Flight.Mode.WRECKED, "and so is its roof: %s" % [got])
	got = fly.call(0.0, 190.0, 22.0)
	ok(got[1] == Flight.Mode.FLY and got[0] == 0, "over the hill nothing happens")
	p.frame.go_to([float(l.dirs[10].x), float(l.dirs[10].y), float(l.dirs[10].z)])
	way._look = 0
	p.flight.altitude = 66.0
	way.hold(p)
	ok(way.inside and absf(way.bore_at(Vector3(3, 70, 12)) - 60.0) < 1.0 and is_nan(way.bore_at(Vector3(3, 170, 12))), "the camera knows that it is in there: %.1f" % way.bore_at(Vector3(3, 70, 12)))
	ok(p.war.in_tunnel() and not p.war.you_can_be_seen(), "and nobody sees you in it")
	ok(way.holes().size() == 2, "only its two ends are cut out of the hill: %d" % way.holes().size())
	var src: String = (load("res://src/terrain/terrain.gdshader") as Shader).code
	ok(src.contains("shader_type spatial;") and src.contains("7.0 + 9.0 * sqrt"), "the ground is cut along the same arch")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
