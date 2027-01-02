extends SceneTree
## Mountains hide things, and everything around you sounds from where it is. Run: TEST=test_sight tools/battles.sh
const W := preload("res://tests/test_war.gd")
var fails := 0

## A wall of rock across the way, 900 to 1200 m ahead of where you begin.
class Ridge extends W.FlatGround:
	var top := 1400.0
	var r := 1.0
	var got := PackedFloat32Array()
	func request_probes(d: PackedVector3Array) -> void:
		_n += 1
		got = PackedFloat32Array()
		for i in PROBES:
			var z := d[mini(i, d.size() - 1)].z * r
			got.append((top if z < -900.0 and z > -1200.0 else -200.0) + (_n % 2) * 0.001)
	func get_probes() -> PackedFloat32Array: return got

func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	fails += int(not c)

func _initialize() -> void:
	await process_frame
	seed(4)
	var p := Player.new()
	p.frame = PlanetFrame.new()
	var land := Ridge.new()
	land.r = p.frame.radius
	p.terrain = land
	p.ocean = W.CalmSea.new()
	p.cam = Camera3D.new()
	p.flight.altitude = 700.0
	for n: Node in [land, p.cam, p]: root.add_child(n)
	p.autopilot = func(x: Player) -> void: # hangs in the air, so the ridge stays where it is
		x.flight.vel = Vector3(0, 0, -1)
		x.flight.altitude = 700.0
		x.flight.basis = Basis.IDENTITY
		x.hull = 100.0
	await process_frame
	var here := [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]]
	var run := func(secs: float) -> void:
		for i in int(secs * 60.0): p.step(1.0 / 60.0)
	var tank := p.war.add("launcher", Unit.Team.RAIDERS, Unit.spot(p.frame, here, 0.0, -2000.0, 700.0), Vector3(0, 0, 1), Color.BLACK, Color.RED)
	tank.spec = tank.spec.duplicate()
	tank.spec["move"] = "fixed" # stays there
	tank.hp = 1e6
	run.call(1.0)
	ok(tank.hidden and p.war.mark == null, "behind a mountain: no lock and no mark")
	p.war.next_mark()
	ok(p.war.mark == null, "Q does not find it either")
	tank.kind = "launcher"
	var lock_seen := 0.0
	for i in 300:
		p.war._try_missile(tank, p.war.me() - tank.pos, 2000.0, 1.0 / 60.0, 1.0)
		lock_seen = maxf(lock_seen, tank.lock)
	ok(p.war.blind(tank) and lock_seen == 0.0 or tank.target != null, "and it cannot lock on to you")
	land.top = 100.0
	run.call(4.0)
	ok(not tank.hidden and p.war.mark == tank and p.war.lock >= 1.0, "without the mountain you lock on")
	land.top = 1400.0
	run.call(0.6)
	ok(tank.hidden and p.war.mark == tank and p.war.lock < 1.0, "it slips behind the mountain: the lock goes first")
	run.call(1.5)
	ok(p.war.mark == null, "and then the mark")
	# a missile does not go through rock
	var m := p.war.launch(tank.pos, Vector3.ZERO, Vector3(0, 0, 1), Unit.Team.RAIDERS, null, true)
	var hull := p.hull
	var nearest := 1e9
	for i in 600:
		p.step(1.0 / 60.0)
		if not m in p.war.missiles: break
		nearest = minf(nearest, m.pos.length() if absf(m.pos.y) < 1.0 else Vector2(m.pos.x, m.pos.z).length())
	ok(not m in p.war.missiles and nearest > 800.0 and p.hull == hull, "their missile hits the mountain, %.0f m short of you" % nearest)
	# ---- sound
	var w := p.sound.world
	ok(WorldSound.shift(Vector3(0, 0, -500), Vector3(0, 0, 150)) > 1.15 and WorldSound.shift(Vector3(0, 0, -500), Vector3(0, 0, -150)) < 0.87, "coming is higher, going is lower")
	p.war.drop(tank)
	land.top = -200.0
	var cops: Array[Unit] = []
	for i in 6:
		var u := p.war.add("police", Unit.Team.POLICE, Unit.spot(p.frame, here, -900.0 + i * 300.0, -1300.0, 800.0), Vector3(0, 0, 1), Color.BLACK, Color.RED)
		cops.append(u)
	run.call(1.2)
	var on := w._loops.filter(func(v: WorldSound.Voice) -> bool: return v.kind.begins_with("siren") and v.gain > 0.2)
	ok(on.size() >= 2 and on.size() <= 4, "%d sirens from 6 police planes" % on.size())
	var right := on.all(func(v: WorldSound.Voice) -> bool: return is_instance_valid(v.id) and v.p.position.distance_to((v.id as Unit).pos) < 12.0)
	ok(right, "each at its own plane")
	for u in cops: p.war.drop(u)
	run.call(1.5)
	ok(w._loops.all(func(v: WorldSound.Voice) -> bool: return not v.kind.begins_with("siren") or v.id == null and not v.p.playing), "gone with them")
	for i in 60: p.war.fx.heard.append(["train", Vector3(randf() * 900.0, 700.0, -300.0), 1.0])
	for what: String in ["airraid", "whale", "flak", "splash", "gunfire", "ground", "huge", "air", "pop", "falling", "missile", "horn", "alarm", "burst"]: p.war.fx.heard.append([what, Vector3(100, 700, -900), 1.0])
	run.call(2.0)
	ok(w._late.is_empty(), "sixty horns and every kind of bang at once are no trouble")
	p.sound.hush()
	ok(AudioServer.is_bus_mute(0), "the main screen is silent")
	run.call(2.0)
	ok(not AudioServer.is_bus_mute(0) and AudioServer.get_bus_volume_db(0) > -0.1, "and flying is not")
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
