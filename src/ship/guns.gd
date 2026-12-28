class_name Guns
extends Node3D
## Two cannons that fire where you look. Rounds are real: they fly, drop, and hit ground and sea.

const SPEED := 950.0
const LIFE := 2.2

var firing := false
var rounds: Array = [] # [position, velocity, age, ground height or NAN]
var hits := 0
var _wait := 0.0
var _side := 1.0
var _mm := MultiMesh.new()
var _light: OmniLight3D
var _puffs: Array[GPUParticles3D] = []
var _next := 0
var war: War
var gear: Dictionary = Gear.FIRST
var speed := SPEED
var heat := 0.0
var jammed := false # too hot to fire
var spin := 0.0
var kick := 0.0 # push on the ship from the last shot (m/s)
var power := 1.0
var _paint: StandardMaterial3D


func _ready() -> void:
	top_level = true
	var box := BoxMesh.new()
	box.size = Vector3(0.10, 0.10, 9.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(9.0, 4.4, 1.3)
	m.render_priority = 11
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	box.material = m
	_paint = m
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = box
	_mm.instance_count = 160
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-3000, -3000, -3000), Vector3(6000, 6000, 6000))
	add_child(mi)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.7, 0.35)
	_light.omni_range = 16.0
	add_child(_light)
	for i in 10:
		var p := Wreck.puffs(16, 0.9, [[0.0, Color(0.8, 0.75, 0.7, 0.7)], [1.0, Color(0.6, 0.58, 0.55, 0)]], 0.0, 0.8, 6.0, Vector2(6, 22), 24.0, Vector3(0, -14, 0), true)
		p.emitting = false
		p.local_coords = true
		add_child(p)
		_puffs.append(p)


func use(g: Dictionary) -> void:
	gear = g
	speed = g.speed
	heat = 0.0
	jammed = false
	spin = 0.0
	_paint.albedo_color = Color(float(g.color[0]) * 9.0, float(g.color[1]) * 9.0, float(g.color[2]) * 9.0)
	_light.light_color = Color(g.color[0], g.color[1], g.color[2])


## Where rounds will be soon, so the ground there can be measured.
func wanted_probes(most: int) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for r in rounds:
		if out.size() < most:
			out.append(r[0] + r[1] * 0.05)
	return out


## Returns true when a round was fired this frame.
func update(dt: float, ship: Transform3D, aim: Vector3, ship_vel: Vector3, water: float, ground_near: float) -> bool:
	var slide := Vector3(ship_vel.x, 0, ship_vel.z) * dt
	var fired := false
	_wait = maxf(_wait - dt, -dt)
	kick = 0.0
	heat = maxf(heat - dt * 0.42, 0.0)
	if jammed and heat < 0.25: jammed = false
	spin = move_toward(spin, 1.0 if firing else 0.0, dt / maxf(float(gear.spin), 0.01) * (1.0 if firing else 0.7))
	var shots := 0
	while firing and not jammed and _wait <= 0.0 and rounds.size() < 150 and shots < 3:
		shots += 1
		_wait += float(gear.every) / (0.25 + 0.75 * spin if float(gear.spin) > 0.0 else 1.0)
		_side = -_side
		var from := ship * Vector3(1.98 * _side, -0.16, -2.6)
		var to := ship.origin + aim * 900.0
		for i in int(gear.count):
			var s: float = gear.spread
			var way := ((to - from).normalized() + Vector3(randfn(0, s), randfn(0, s), randfn(0, s))).normalized()
			rounds.append([from, way * speed + ship_vel, 0.0, NAN])
		heat += float(gear.heat)
		if gear.has("party"):
			var c := Color.from_hsv(randf(), 0.85, 1.0)
			_paint.albedo_color = c * 9.0
			_light.light_color = c
		if heat >= 1.0: jammed = true
		kick += float(gear.kick)
		_light.position = from
		_light.light_energy = 9.0 * float(gear.size)
		fired = true
	_light.light_energy *= exp(-30.0 * dt)
	for p in _puffs:
		p.position -= slide
	var keep := []
	var bend := war != null and Galaxy.has("bend")
	for r in rounds:
		r[1] += Vector3(0, -9.81 * float(gear.drop), 0) * dt
		if r[0].y < water: r[1] *= exp(-5.0 * dt)
		if bend and war.mark:
			var to := war.mark.pos - (r[0] as Vector3)
			var v: Vector3 = r[1]
			to += war.mark.vel * (to.length() / maxf(v.length(), 1.0))
			var off := v.angle_to(to)
			if off < 0.6 and off > 1e-4: r[1] = v.rotated(v.cross(to).normalized(), minf(off, 1.1 * dt))
		var before: Vector3 = r[0]
		r[0] += r[1] * dt - slide
		r[2] += dt
		if war and war.hits(before - slide, r[0], Unit.Team.YOU, float(gear.hurt) * power, float(gear.get("wide", 0.0)), true):
			hits += 1
			continue
		var g: float = r[3] if not is_nan(r[3]) else (ground_near if r[0].length() < 150.0 else -1e9)
		var floor_y := maxf(g, water)
		if before.y > water and r[0].y <= floor_y:
			var k := clampf((before.y - floor_y) / maxf(before.y - r[0].y, 0.01), 0.0, 1.0)
			var p := _puffs[_next]
			_next = (_next + 1) % _puffs.size()
			p.position = before.lerp(r[0], k)
			p.restart()
			hits += 1
			continue
		if r[2] < minf(LIFE, 2300.0 / speed):
			keep.append(r)
	rounds = keep
	_mm.visible_instance_count = mini(rounds.size(), 160)
	for i in _mm.visible_instance_count:
		var d: Vector3 = ((rounds[i][1] as Vector3) - ship_vel).normalized()
		var up := Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT
		_mm.set_instance_transform(i, Transform3D(Basis.looking_at(d, up) * Basis.from_scale(Vector3(gear.size, gear.size, clampf(speed / 950.0, 0.5, 3.0))), rounds[i][0]))
	return fired
