extends SceneTree
## Giant trees you can fly under, and rays that live in the sea and are solid. Run: TEST=test_life tools/battles.sh
const W := preload("res://tests/test_war.gd")
var fails := 0

func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	fails += int(not c)

func _initialize() -> void:
	await process_frame
	var l := Landmarks.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var tree := l._shape("canopy", rng, StandardMaterial3D.new())
	var hit := func(q: Vector3) -> bool: return tree[1].any(func(p: Array) -> bool: return Landmarks.inside(p, q, 1.8))
	var blocked := 0
	var tried := 0
	for y in range(8, 72, 4):
		for r in range(18, 70, 4):
			for a in 12:
				tried += 1
				blocked += int(hit.call(Vector3(cos(a * TAU / 12) * r, y, sin(a * TAU / 12) * r)))
	ok(blocked == 0, "all clear under a giant tree: %d of %d places blocked" % [blocked, tried])
	ok(hit.call(Vector3(3, 40, 3)), "but the trunk is solid")
	ok(hit.call(Vector3(4, 104, 0)) and hit.call(Vector3(20, 103, 10)) and hit.call(Vector3(0, 103, -20)), "and so is the treetop")
	# everything you can see is solid: every point of the skin is close to the solid shape, for every kind
	for kind: String in Landmarks.KINDS:
		var s := l._shape(kind, rng, StandardMaterial3D.new())
		var v: PackedVector3Array = (s[0] as Mesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var loose := 0
		for i in range(0, v.size(), 7): loose += int(not s[1].any(func(p: Array) -> bool: return Landmarks.inside(p, v[i], 6.0)))
		ok(loose < v.size() / 7 / 50, "%s: the solid shape follows what you see (%d of %d points off by over 6 m)" % [kind, loose, v.size() / 7])
	l.free()
	# rays
	var p := Player.new()
	p.frame = PlanetFrame.new()
	var land := W.FlatGround.new()
	land.level = -200.0
	p.terrain = land
	p.ocean = W.CalmSea.new()
	p.cam = Camera3D.new()
	for n: Node in [land, p.cam, p]: root.add_child(n)
	var sky := SkyLife.new()
	root.add_child(sky)
	sky.setup(p.frame, Galaxy.stars[0] if not Galaxy.stars.is_empty() else Galaxy.Star.new())
	p.sky_life = sky
	p.flight.altitude = 800.0
	p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 800.0)
	for i in 240: p.step(1.0 / 60.0)
	var rays := sky.groups.filter(func(g: SkyLife.Group) -> bool: return g.ray)
	ok(rays.size() == 3 and not rays.any(func(g: SkyLife.Group) -> bool: return g.node.visible), "no rays in the sky")
	p.flight.altitude = -40.0
	p.flight.vel = Vector3(0, 0, -40)
	p.flight.basis = Basis.IDENTITY
	p.autopilot = func(x: Player) -> void: x.flight.pitch = clampf((-40.0 - x.flight.altitude) * 0.05 - x.flight.vel.y * 0.05, -1, 1)
	for i in 240: p.step(1.0 / 60.0)
	var seen := rays.filter(func(g: SkyLife.Group) -> bool: return g.node.visible)
	ok(seen.size() >= 2 and seen.all(func(g: SkyLife.Group) -> bool: return g.height < -10.0), "%d groups swim near you under water, at %s m" % [seen.size(), str(seen.map(func(g: SkyLife.Group) -> int: return int(g.height)))])
	var g: SkyLife.Group = seen[0]
	var at := (g.node.transform * g.node.multimesh.get_instance_transform(0)).origin
	p.frame.advance(at.x, at.z + 30.0, 0.0)
	p.flight.altitude = at.y + 1.0
	p.flight.vel = Vector3(0, 0, -50)
	p.flight.basis = Basis.IDENTITY
	p.hull = 100.0
	var longest := 0
	var now := 0
	for i in 120:
		p.step(1.0 / 60.0)
		now = now + 1 if SkyLife.touching(g, p.war.me()) >= 0 else 0
		longest = maxi(longest, now)
	ok(p.hull < 100.0 and p.hull > 60.0 and p.flight.mode != Flight.Mode.WRECKED, "swimming into one bumps you and does not kill you (hull %.0f)" % p.hull)
	ok(longest < 40, "and you do not pass through it (%d frames touching)" % longest)
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
