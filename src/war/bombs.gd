class_name Bombs
extends Node3D
## Guided bombs. Option lets one go: it falls, and steers itself onto whatever enemy on the ground or sea is near where it would land.

class Bomb:
	var pos: Vector3
	var vel: Vector3
	var goal: Unit
	var age := 0.0
	var node: Node3D
	var ask: Array = [Vector3.ZERO, Vector3.ZERO, 0.0, NAN] # as guns ask: where, how fast, -, height of the ground there

const RELOAD := 8.0
const CATCH := 750.0 # how far from its natural fall it can still reach
const HURT := 150.0
const WIDE := 48.0

var war: War
var left := float(War.carry("bomb"))
var falling: Array[Bomb] = []
var aim: Unit # what the next one would go for
var spot := Vector3.INF # where the next one would come down
var ducks := false
var _mesh: ArrayMesh
var _duck: ArrayMesh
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
		if not u.alive or u.falling >= 0.0 or u.safe or u.hidden or u.spec.move not in ["land", "still", "sea", "deep"] or not war.fair(u): continue
		var t := fall_time(here.y - u.pos.y, f.vel.y)
		var off := Vector2(u.pos.x + u.vel.x * t - f.vel.x * t, u.pos.z + u.vel.z * t - f.vel.z * t).length()
		if off < minf(best, 60.0 + t * t * 22.0): # low down there is no time to steer
			best = off
			aim = u


func drop() -> void:
	var f := war.player.flight
	if left < 1.0 or f.mode != Flight.Mode.FLY or not war.you_can_be_seen(): return
	look()
	left -= 1.0
	_side = -_side
	var b := Bomb.new()
	b.pos = war.me() + f.basis * Vector3(_side, -1.4, 0.0)
	b.vel = f.vel - f.basis.y * 4.0
	b.goal = aim
	b.node = MeshInstance3D.new()
	(b.node as MeshInstance3D).mesh = _toy() if ducks else _mesh
	add_child(b.node)
	falling.append(b)
	war.fx.heard.append(["quack" if ducks else "bomb_fall", b.pos, 0.8])


func _toy() -> ArrayMesh:
	if _duck: return _duck
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 20
	ball.rings = 10
	for x: Array in [[Color(1.0, 0.72, 0.03), [[Vector3.ZERO, Vector3(1.0, 0.75, 1.35)], [Vector3(0, 0.5, 1.15), Vector3(0.42, 0.4, 0.5)], [Vector3(0, 1.15, -0.8), Vector3.ONE * 0.65]]], [Color(1.0, 0.25, 0.02), [[Vector3(0, 1.05, -1.45), Vector3(0.38, 0.1, 0.34)]]], [Color(0.01, 0.01, 0.01), [[Vector3(0.35, 1.35, -1.31), Vector3.ONE * 0.12], [Vector3(-0.35, 1.35, -1.31), Vector3.ONE * 0.12]]]]:
		var st := SurfaceTool.new()
		for q: Array in x[1]: st.append_from(ball, 0, Transform3D(Basis.from_scale(q[1]), q[0]))
		_duck = st.commit(_duck) if _duck else st.commit()
		var m := StandardMaterial3D.new()
		m.albedo_color = x[0]
		m.roughness = 0.35
		_duck.surface_set_material(_duck.get_surface_count() - 1, m)
	return _duck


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
		var bottom := b.goal.pos.y + 1.0 if b.goal else maxf(land, war.player.flight.water)
		if b.goal:
			var t := maxf(fall_time(b.pos.y - bottom, b.vel.y), 0.05)
			var need := (b.goal.pos + b.goal.vel * t - b.pos) / t
			var change := Vector3(need.x - b.vel.x, 0, need.z - b.vel.z)
			b.vel += change.limit_length(75.0 * dt) if t > 0.25 else change * minf(dt * 12.0, 1.0)
		b.vel.y -= 9.81 * dt
		var a := b.pos - moved
		b.pos += b.vel * dt - moved
		var way := b.vel.normalized()
		b.node.transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT), b.pos)
		var hit := b.pos.y <= bottom or b.age > 40.0
		if war.player.campaign and war.player.campaign.struck(a, b.pos, HURT * 3.0, Unit.Team.YOU): hit = true
		if war.player.skyway and war.player.skyway.struck(a, b.pos): hit = true
		if war.player.rail and war.player.rail.struck(a, b.pos): hit = true
		if b.goal and b.age > 0.5 and not is_nan(b.ask[3]) and b.pos.y < land - 2.0 and b.pos.distance_to(b.goal.pos) > 45.0: hit = true # a hill in between
		if war.blocks.cut(a, b.pos): hit = true
		if hit: _burst(b)
		else: keep.append(b)
	falling = keep


func _burst(b: Bomb) -> void:
	b.node.queue_free()
	var wet: bool = b.goal != null and b.goal.spec.move in ["sea", "deep"] or b.goal == null and (b.ask[3] if not is_nan(b.ask[3]) else war.player.flight.ground) < war.player.flight.water - 1.0
	war.fx.boom("splash" if wet else "ground", b.pos, 2.4)
	if not wet:
		war.fx.rubble(b.pos, 1.6)
		war.fx.blaze(b.pos, 20.0, 1.3)
	war.fx.heard.append(["bomb", b.pos, 2.5])
	if ducks: war.fx.heard.append(["quack", b.pos, 3.0])
	war.take_side(b.pos, WIDE, b.goal)
	war.fx.shake = maxf(war.fx.shake, 0.7 * clampf(1.0 - b.pos.distance_to(war.me()) / 700.0, 0.0, 1.0))
	for u in war.units.duplicate():
		if not u.alive or u.falling >= 0.0 or not war.hostile(0, u.team) or u.spec.move == "fixed": continue
		var near := maxf(u.pos.distance_to(b.pos) - float(u.spec.half), 0.0)
		if near < WIDE: war.hurt_unit(u, HURT * (1.0 - 0.7 * near / WIDE), Unit.Team.YOU)
	if Style.has("cluster"): # four more, in a ring around it
		for i in 4:
			var c := b.pos + Vector3(62.0, 0, 0).rotated(Vector3.UP, i * PI / 2.0 + 0.6)
			war.fx.boom("splash" if wet else "ground", c, 1.5)
			for u in war.units.duplicate():
				if not u.alive or u.falling >= 0.0 or not war.hostile(0, u.team) or u.spec.move == "fixed": continue
				var near := maxf(u.pos.distance_to(c) - float(u.spec.half), 0.0)
				if near < 40.0: war.hurt_unit(u, HURT * 0.6 * (1.0 - 0.7 * near / 40.0), Unit.Team.YOU)
			if war.player.campaign and not wet: war.player.campaign.struck(c + Vector3(-20, 5, 0), c + Vector3(20, 5, 0), HURT * 0.6, Unit.Team.YOU)
	if war.player.folk: war.player.folk.blast(b.pos, WIDE)
	if war.player.rail: war.player.rail.blast(b.pos, WIDE)
	if war.player.campaign and not wet:
		for i in 4: war.player.campaign.struck(b.pos + Vector3(0, 4, 0), b.pos + Vector3(0, 4, 0) + Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2.0) * 26.0, HURT, Unit.Team.YOU)
		if war.player.fires: war.player.fires.spark(b.pos, 85.0)
	var close := b.pos.distance_to(war.me()) # let go too low and you catch your own blast
	if close < 45.0: war.player.hurt(24.0 * (1.0 - close / 60.0), b.pos)
