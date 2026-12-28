extends SceneTree
## Battles without graphics. Run: godot --headless --path . -s tests/test_war.gd
## Flat ground and calm sea stand in for the real ones, so the graphics chip is never used.

class FlatGround extends PlanetTerrain:
	var level := 0.0
	func request_probes(_d: PackedVector3Array) -> void: pass
	func get_probes() -> PackedFloat32Array:
		_n += 1
		var a := PackedFloat32Array()
		a.resize(PROBES)
		a.fill(level + (_n % 2) * 0.001) # never the same twice, so every answer is read
		return a
	func hit_tree(_a: Basis, _h: float, _g: float, _s: Vector3) -> Array: return []
	func _exit_tree() -> void: pass
	func set_pads(_l: Array) -> void: pass
	var _n := 0

class CalmSea extends TidewaterOcean:
	func _init() -> void: pass
	func _ready() -> void: pass
	func _process(_d: float) -> void: pass
	func get_wave_height(_p: Vector3, _a = null, _b = null) -> float: return 0.0

const FIGHTS := {
	"air": [-200.0, 900.0, [["fighter", -600, -2200], ["fighter", -200, -2200], ["fighter", 200, -2200], ["heavy", 0, -2800]]],
	"base": [60.0, 760.0, [["tank", -160, -1500], ["tank", 0, -1500], ["launcher", -260, -1750], ["artillery", 120, -1850]]],
	"sea": [-200.0, 500.0, [["gunboat", -500, -1500], ["gunboat", 400, -1500], ["submarine", 100, -1000]]]}


## Straight, level flight on both sides: your guns and a boat's guns should both connect.
func _gunnery() -> int:
	var bad := 0
	for what: String in ["you hit a crossing fighter", "a gunboat hits you flying straight"]:
		seed(5)
		var p := Player.new()
		p.frame = PlanetFrame.new()
		var land := FlatGround.new()
		land.level = -200.0
		p.terrain = land
		p.ocean = CalmSea.new()
		p.cam = Camera3D.new()
		p.flight.altitude = 500.0
		root.add_child(p.cam)
		root.add_child(p)
		p.autopilot = func(x: Player) -> void: Pilot._hold(x.flight, 500.0)
		await process_frame
		var here := [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]]
		var mine := what.begins_with("you")
		var u := p.war.add("fighter" if mine else "gunboat", 1, Unit.spot(p.frame, here, 0 if mine else 200, -500 if mine else -1700, 510.0 if mine else 0.0), Vector3(0.12, 0, -1), Color.GRAY, Color.CYAN)
		u.hp = 1e6
		var least := 100.0
		for i in 60 * (8 if mine else 18):
			if mine: # it flies on straight, you point at the lead mark
				u.mood = "patrol"
				u.hunting = false
				u.phase = 0.5
				p.flight.vel = Vector3(0, 0, -130)
				var to := p.war.lead_for(u, Guns.SPEED)
				p.look_yaw = atan2(-to.x, -to.z)
				p.look_pitch = asin(to.normalized().y)
				p.guns.firing = i > 30
			p.step(1.0 / 60.0)
			least = minf(least, p.hull)
		var good := p.guns.hits > 15 if mine else least < 97.0
		bad += int(not good)
		print("%s %s: %d hits, your hull at worst %.0f" % ["ok   " if good else "FAIL ", what, p.guns.hits, least])
		p.ocean.free()
		land.free()
		p.queue_free()
		await process_frame
	return bad


func _initialize() -> void:
	var fails := 0
	for what: String in FIGHTS:
		seed(3)
		var set_: Array = FIGHTS[what]
		var p := Player.new()
		p.frame = PlanetFrame.new()
		var land := FlatGround.new()
		land.level = set_[0]
		p.terrain = land
		p.ocean = CalmSea.new()
		p.cam = Camera3D.new()
		p.flight.altitude = set_[1]
		root.add_child(p.cam)
		root.add_child(p)
		p.autopilot = Pilot.get_pilot("fight", p)
		await process_frame
		var here := [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]]
		for e: Array in set_[2]:
			var air: bool = Unit.KINDS[e[0]].move == "air"
			p.war.add(e[0], Unit.Team.LOCALS, Unit.spot(p.frame, here, e[1], e[2], set_[1] if air else maxf(set_[0], 0.0)), Vector3.BACK, Color.GRAY, Color.CYAN)
		var tally := {"downed": 0, "deaths": 0, "hurt": 0.0, "shots": 0, "missiles": 0, "last": 100.0}
		p.war.killed.connect(func(_u: Unit, mine: bool) -> void: tally.downed += int(mine))
		var sane := true
		var shots := 0
		for i in 60 * 60:
			var had := p.guns.rounds.size()
			var r0 := p.war.rounds.size()
			var m0 := p.war.missiles.size()
			p.step(1.0 / 60.0)
			tally.shots += maxi(p.war.rounds.size() - r0, 0)
			tally.missiles += maxi(p.war.missiles.size() - m0, 0)
			shots += int(p.guns.rounds.size() > had)
			tally.hurt += maxf(tally.last - p.hull, 0.0)
			tally.last = p.hull
			if p.flight.mode == Flight.Mode.WRECKED and p.dead_for > 1.0:
				tally.deaths += 1
				p.rewind()
			if i % 150 == 100 and OS.get_cmdline_user_args().has("log"):
				print("  -- %.0f s: you %.0f up, %.0f m/s, hull %.0f, nose %.2f, rounds %d, mark %s, aim off %.2f, turn %.1f pitch %.1f bank %.1f fired %d hits %d" % [p.time, p.flight.altitude, p.flight.vel.length(), p.hull, p.flight.forward().y, p.war.rounds.size(), p.war.mark.kind if p.war.mark else "none", p.aim.angle_to(p.war.lead_for(p.war.mark, 950.0)) if p.war.mark else 9.0, p.flight.turn, p.flight.pitch, p.flight.bank(), shots, p.guns.hits])
				for u in p.war.alive(): print("     %s %s hunting %s, %.0f m off, %.0f up, ground %.0f, lock %.1f gun %.1f missile %.1f hp %.0f" % [u.kind, u.mood, u.hunting, u.pos.distance_to(p.war.me()), u.height, u.ground, u.lock, u.wait_gun, u.wait_missile, u.hp])
			for u in p.war.units: sane = sane and u.pos.is_finite() and u.vel.is_finite()
		var good: bool = sane and p.guns.hits + tally.downed > 0 and tally.hurt > 0.0
		fails += int(not good)
		print("%s %s: you hit %d times and downed %d of %d, took %.0f damage, died %d times, places sane %s, enemy rounds %d, missiles both sides %d" % ["ok   " if good else "FAIL ", what, p.guns.hits, tally.downed, set_[2].size(), tally.hurt, tally.deaths, sane, tally.shots, tally.missiles])
		p.ocean.free()
		land.free()
		p.queue_free()
		await process_frame
	fails += await _gunnery()
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
