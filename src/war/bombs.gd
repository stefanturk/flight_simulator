class_name Bombs
extends Node3D
## Bombs. Option lets one go and it falls. If it would come down close to an enemy on the ground or sea, its fins nudge it the rest of the way.

class Bomb:
	var pos: Vector3
	var vel: Vector3
	var goal: Unit
	var age := 0.0
	var wing := false # let go by a wingman, and how good they are
	var good := 0
	var node: Node3D
	var ask: Array = [Vector3.ZERO, Vector3.ZERO, 0.0, NAN] # as guns ask: where, how fast, -, height of the ground there

const RELOAD := 8.0
const CATCH := 170.0 # how far from its natural fall it can still reach
const FINS := 14.0 # how hard it can steer, m/s2
const HURT := 220.0 # three times a missile: it is much harder to land one
const WIDE := 90.0 # a near miss this close still hurts

var war: War
var left := float(War.carry("bomb"))
var falling: Array[Bomb] = []
var aim: Unit # what the next one would go for
var spot := Vector3.INF # where the next one would come down
var rifts := false
var _mesh: ArrayMesh
var _rift: ArrayMesh
var _side := 1.0


func _ready() -> void:
	var st := SurfaceTool.new()
	var lie := Basis(Vector3.RIGHT, -PI / 2.0)
	var body := CapsuleMesh.new()
	body.radius = 0.24
	body.height = 2.4
	st.append_from(body, 0, Transform3D(lie, Vector3.ZERO))
	var fin := BoxMesh.new()
	fin.size = Vector3(1.0, 0.03, 0.45)
	for i in 2: st.append_from(fin, 0, Transform3D(Basis(Vector3.FORWARD, PI / 4.0 + PI / 2.0 * i), Vector3(0, 0, 1.0)))
	_mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.20, 0.23, 0.18)
	m.roughness = 0.6
	_mesh.surface_set_material(0, m)


func _floor() -> float:
	return maxf(war.player.flight.ground, war.player.flight.water)


static func fall_time(drop: float, climb: float) -> float: # seconds to fall `drop` metres
	return (climb + sqrt(maxf(climb * climb + 2.0 * 9.81 * maxf(drop, 0.0), 0.0))) / 9.81


## Where a bomb let go now would land, and whom it could reach from there.
func look() -> void:
	aim = null
	spot = Vector3.INF
	var f := war.player.flight
	if f.mode != Flight.Mode.FLY or not war.you_can_be_seen() or f.altitude - _floor() > 4000.0: return
	var here := war.me()
	var secs := fall_time(f.altitude - _floor(), f.vel.y)
	spot = Vector3(f.vel.x * secs, _floor(), f.vel.z * secs)
	var best := CATCH
	for u in war.units:
		if not u.alive or u.falling >= 0.0 or u.safe or u.hidden or (u.spec.move not in ["land", "still", "sea", "deep"] and u.spec.get("only", "") != "bomb") or not war.fair(u): continue
		var t := fall_time(here.y - u.pos.y, f.vel.y)
		var off := Vector2(u.pos.x + u.vel.x * t - f.vel.x * t, u.pos.z + u.vel.z * t - f.vel.z * t).length()
		if off < minf(best, 35.0 + t * t * FINS * 0.3): # low down there is no time to steer
			best = off
			aim = u


func drop() -> void:
	var f := war.player.flight
	if left < 1.0 or f.mode != Flight.Mode.FLY or not war.you_can_be_seen() and not (war.big and war.big.you_inside): return
	look()
	left -= 1.0
	_side = -_side
	var b := Bomb.new()
	b.pos = war.me() + f.basis * Vector3(_side, -1.4, 0.0)
	b.vel = f.vel - f.basis.y * 4.0
	b.goal = aim
	b.node = MeshInstance3D.new()
	(b.node as MeshInstance3D).mesh = _strange() if rifts else _mesh
	add_child(b.node)
	falling.append(b)
	war.fx.heard.append(["echo" if rifts else "bomb_fall", b.pos, 0.8])


## A wingman's bomb. It hurts nobody but enemies.
func drop_from(u: Unit, goal: Unit) -> void:
	var b := Bomb.new()
	b.pos = u.pos - u.rot.y * 1.6
	b.vel = u.vel
	b.goal = goal
	b.wing = true
	b.good = u.skill
	b.node = MeshInstance3D.new()
	(b.node as MeshInstance3D).mesh = _mesh
	add_child(b.node)
	falling.append(b)
	war.fx.heard.append(["bomb_fall", b.pos, 0.6])


func _strange() -> ArrayMesh: # a black ball in a ring of violet light
	if _rift: return _rift
	var ball := SphereMesh.new()
	ball.radius = 0.9
	ball.height = 1.8
	var ring := TorusMesh.new()
	ring.inner_radius = 1.25
	ring.outer_radius = 1.5
	for x: Array in [[ball, Color(0.01, 0.01, 0.015), 0.0], [ring, Color(0.6, 0.3, 1.0), 5.0]]:
		var st := SurfaceTool.new()
		st.append_from(x[0], 0, Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3.ZERO))
		_rift = st.commit(_rift) if _rift else st.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = (x[1] as Color) * maxf(x[2], 1.0)
		m.roughness = 0.08
		if x[2] > 0.0: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_rift.surface_set_material(_rift.get_surface_count() - 1, m)
	return _rift


func clear() -> void:
	for b in falling: b.node.queue_free()
	falling.clear()
	left = War.carry("bomb")


func step(dt: float, moved: Vector3) -> void:
	left = minf(left + dt / RELOAD * War.quick("bomb"), War.carry("bomb"))
	look()
	var keep: Array[Bomb] = []
	for b in falling:
		b.age += dt
		if b.goal and (not is_instance_valid(b.goal) or not b.goal.alive or b.goal.falling >= 0.0): b.goal = null
		b.ask[0] = b.pos
		b.ask[1] = b.vel
		var land: float = b.ask[3] if not is_nan(b.ask[3]) else war.player.flight.ground # under the bomb, not under you
		land -= (b.pos.x * b.pos.x + b.pos.z * b.pos.z) / (2.0 * war.frame.radius) # the ground curves away from you
		var bottom := b.goal.pos.y + 1.0 if b.goal else maxf(land, war.player.flight.water)
		if b.goal:
			var t := maxf(fall_time(b.pos.y - bottom, b.vel.y), 0.05)
			var need := (b.goal.pos + b.goal.vel * t - b.pos) / t
			var change := Vector3(need.x - b.vel.x, 0, need.z - b.vel.z)
			b.vel += change.limit_length(FINS * (2.0 if b.wing else 1.0) * dt)
		b.vel.y -= 9.81 * dt
		var a := b.pos - moved
		b.pos += b.vel * dt - moved
		var way := b.vel.normalized()
		b.node.transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT), b.pos)
		var hit := b.pos.y <= bottom or b.age > 40.0
		if war.player.campaign and war.player.campaign.struck(a, b.pos, 0.0 if b.wing else HURT * 3.0, Unit.Team.YOU): hit = true
		if war.player.skyway and war.player.skyway.struck(a, b.pos): hit = true
		if war.player.rail and war.player.rail.struck(a, b.pos): hit = true
		if b.goal and b.age > 0.5 and not is_nan(b.ask[3]) and b.pos.y < land - 2.0 and b.pos.distance_to(b.goal.pos) > 45.0: hit = true # a hill in between
		if war.blocks.cut(a, b.pos): hit = true
		if b.age > 0.5 and not hit: hit = _on_top(a, b)
		if hit: _burst(b)
		else: keep.append(b)
	falling = keep


## Has it come down on a great ship, a giant, or a gun that is part of one?
func _on_top(a: Vector3, b: Bomb) -> bool:
	for u in war.units:
		if u.alive and not u.safe and u.falling < 0.0 and u.spec.move == "fixed" and war.hostile(Unit.Team.YOU, u.team) and Geometry3D.get_closest_point_to_segment(u.pos, a, b.pos).distance_to(u.pos) < float(u.spec.r) + float(u.spec.half): return true
	if war.big_stops(b.pos): return true
	for x: Object in [war.beast, war.warden, war.giant]:
		if x and is_instance_valid(x) and x.stops(b.pos): return true
	return war.orbit != null and war.orbit.stops(b.pos, -1 if b.wing else Unit.Team.YOU, HURT)


## Parts of something bigger are only hurt by a bomb that lands right on them, not through its walls.
static func _spared(u: Unit, at: Vector3) -> bool:
	return u.spec.move == "fixed" and u.pos.distance_to(at) > float(u.spec.r) + float(u.spec.half) + 10.0


## How much of the damage is left, from 0 right under it to 1 at the edge of the blast.
static func fade(x: float) -> float:
	return pow(clampf(1.0 - x, 0.0, 1.0), 1.5)


func _burst(b: Bomb) -> void:
	b.node.queue_free()
	var wet: bool = b.goal != null and b.goal.spec.move in ["sea", "deep"] or b.goal == null and (b.ask[3] if not is_nan(b.ask[3]) else war.player.flight.ground) < war.player.flight.water - 1.0
	war.fx.boom("splash" if wet else "ground", b.pos, 3.4)
	war.fx.fireball(b.pos + Vector3.UP * 14.0, 28.0 if wet else 46.0, 4, 1.0, 3.6, 10.0) # a great ball rolling up over it
	if not wet:
		war.fx.rubble(b.pos, 2.6)
		war.fx.blaze(b.pos, 20.0, 2.0)
	war.fx.heard.append(["bomb", b.pos, 2.5])
	if rifts: war.fx.heard.append(["choir", b.pos, 3.0])
	if b.wing:
		war.by_wing = true
		war.cause = "bomb"
		for u in war.units.duplicate():
			if not u.alive or u.falling >= 0.0 or not war.hostile(Unit.Team.YOU, u.team) or u.team == Unit.Team.LOCALS and not war.locals_hostile or _spared(u, b.pos): continue
			var near := maxf(u.pos.distance_to(b.pos) - float(u.spec.half) - (float(u.spec.r) if u.spec.move == "fixed" else 0.0), 0.0)
			if near < WIDE: war.hurt_unit(u, HURT * (0.6 + 0.2 * b.good) * fade(near / WIDE), Unit.Team.YOU)
		if b.good > 1: # a master's bombs break up: four small ones in a ring
			for i in 4:
				var c := b.pos + Vector3(60.0, 0, 0).rotated(Vector3.UP, i * PI / 2.0 + 0.6)
				war.fx.boom("splash" if wet else "ground", c, 1.3)
				for u in war.units.duplicate():
					if u.alive and u.falling < 0.0 and war.hostile(Unit.Team.YOU, u.team) and not (u.team == Unit.Team.LOCALS and not war.locals_hostile) and not _spared(u, c) and u.pos.distance_to(c) < 45.0: war.hurt_unit(u, 70.0, Unit.Team.YOU)
		war.by_wing = false
		return
	war.take_side(b.pos, WIDE, b.goal)
	war.cause = "bomb"
	war.fx.shake = maxf(war.fx.shake, 0.7 * clampf(1.0 - b.pos.distance_to(war.me()) / 700.0, 0.0, 1.0))
	for u in war.units.duplicate():
		if not u.alive or u.falling >= 0.0 or not war.hostile(0, u.team) or _spared(u, b.pos): continue
		var near := maxf(u.pos.distance_to(b.pos) - float(u.spec.half) - (float(u.spec.r) if u.spec.move == "fixed" else 0.0), 0.0)
		if near < WIDE: war.hurt_unit(u, HURT * fade(near / WIDE), Unit.Team.YOU)
	if Style.has("cluster"): # four small ones in a ring around it: twice the damage in all
		for i in 4:
			var c := b.pos + Vector3(80.0, 0, 0).rotated(Vector3.UP, i * PI / 2.0 + 0.6)
			war.fx.boom("splash" if wet else "ground", c, 1.5)
			for u in war.units.duplicate():
				if not u.alive or u.falling >= 0.0 or not war.hostile(0, u.team) or _spared(u, c): continue
				var near := maxf(u.pos.distance_to(c) - float(u.spec.half) - (float(u.spec.r) if u.spec.move == "fixed" else 0.0), 0.0)
				if near < 55.0: war.hurt_unit(u, HURT * 0.25 * fade(near / 55.0), Unit.Team.YOU)
			if war.player.campaign and not wet: war.player.campaign.struck(c + Vector3(-20, 5, 0), c + Vector3(20, 5, 0), HURT * 0.25, Unit.Team.YOU)
	war.cause = "guns"
	if war.player.folk: war.player.folk.blast(b.pos, WIDE)
	if war.player.rail: war.player.rail.blast(b.pos, WIDE)
	if war.player.cable: war.player.cable.blast(b.pos, WIDE)
	if war.player.campaign and not wet:
		for i in 4: war.player.campaign.struck(b.pos + Vector3(0, 4, 0), b.pos + Vector3(0, 4, 0) + Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2.0) * 42.0, HURT, Unit.Team.YOU)
		if war.player.fires: war.player.fires.spark(b.pos, 85.0)
	var close := b.pos.distance_to(war.me()) # let go too low and you catch your own blast
	if close < 45.0: war.player.hurt(24.0 * (1.0 - close / 60.0), b.pos)
