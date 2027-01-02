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
var _paint := ShaderMaterial.new()
var look: Dictionary = Gear.look(Gear.FIRST)
var _flashes: Array[MeshInstance3D] = []
var _flash := [0.0, 0.0]
const REACH := 1800.0 # of a laser (m)
const SENSE := [90.0, 220.0, 420.0, 700.0, 1100.0, 1700.0] # where the ground under the beam is measured
var beaming := false
var sense: Array = [] # like rounds, only to ask for the ground: [position, velocity, age, ground height or NAN]
var _beams: Array[MeshInstance3D] = []
var _hot := ShaderMaterial.new()
var _burn: OmniLight3D # where the beam lands
var _beam_long := REACH
var _beam_puff := 0.0
var _marks: Array = [] # points along the beam, for anything that looks at your rounds


func _ready() -> void:
	top_level = true
	var drop := SphereMesh.new() # stretched into darts, beams, and bolts
	drop.radius = 0.5
	drop.height = 1.0
	drop.radial_segments = 10
	drop.rings = 6
	_paint.shader = load("res://src/ship/tracer.gdshader")
	drop.material = _paint
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = drop
	for i in 2:
		var fl := MeshInstance3D.new()
		fl.mesh = drop
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fl.visible = false
		add_child(fl)
		_flashes.append(fl)
	var rod := CylinderMesh.new()
	rod.top_radius = 1.0
	rod.bottom_radius = 1.0
	rod.height = 1.0
	rod.radial_segments = 12
	rod.rings = 24
	rod.cap_top = false
	rod.cap_bottom = false
	_hot.shader = load("res://src/ship/laser.gdshader")
	rod.material = _hot
	for i in 2:
		var b := MeshInstance3D.new()
		b.mesh = rod
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.extra_cull_margin = 60.0
		b.visible = false
		add_child(b)
		_beams.append(b)
	_burn = OmniLight3D.new()
	_burn.omni_range = 45.0
	_burn.visible = false
	add_child(_burn)
	for i in SENSE.size(): sense.append([Vector3.ZERO, Vector3.ZERO, 0.0, NAN])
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
	speed = 1e5 if g.has("beam") else float(g.speed)
	cease()
	_hot.set_shader_parameter(&"tone", Vector3(g.color[0], g.color[1], g.color[2]))
	_burn.light_color = Color(g.color[0], g.color[1], g.color[2])
	heat = 0.0
	jammed = false
	spin = 0.0
	look = Gear.look(g)
	_paint.set_shader_parameter(&"tone", Vector3(g.color[0], g.color[1], g.color[2]))
	_paint.set_shader_parameter(&"bright", look.bright)
	_paint.set_shader_parameter(&"core", minf(look.core, 1.0))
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
	var charging := gear.has("charge")
	if charging: spin = move_toward(spin, 1.0 if firing and _wait <= 0.0 else 0.0, dt / float(gear.charge) * (1.0 if firing and _wait <= 0.0 else 1.6))
	else: spin = move_toward(spin, 1.0 if firing else 0.0, dt / maxf(float(gear.spin), 0.01) * (1.0 if firing else 0.7))
	var shots := 0
	var tone := Color.WHITE
	var beam := gear.has("beam")
	if beam: _shine(dt, ship, aim, water, ground_near)
	for b in _bolts:
		b[2] -= dt
		b[0] -= slide
		b[1] -= slide
	_bolts = _bolts.filter(func(b: Array) -> bool: return b[2] > 0.0)
	while not beam and firing and not jammed and _wait <= 0.0 and rounds.size() < 150 and shots < 3 and (not charging or spin >= 1.0):
		shots += 1
		_wait += float(gear.every) / (0.25 + 0.75 * spin if float(gear.spin) > 0.0 else 1.0)
		if charging: spin = 0.0
		_side = -_side
		var from := ship * Vector3(1.98 * _side, -0.16, -2.6)
		var to := ship.origin + aim * 900.0
		if gear.has("arc"): _spark(from, aim)
		for i in (0 if gear.has("arc") else int(gear.count)):
			var s: float = gear.spread
			var way := (_help((to - from).normalized(), from, ship_vel) + Vector3(randfn(0, s), randfn(0, s), randfn(0, s))).normalized()
			var wake: Fx.Trail = null
			if look.has("wake") and war:
				wake = war.fx.trail(0.9 * float(look.wake), 0.9 * float(look.wake) + 0.2, Color(gear.color[0], gear.color[1], gear.color[2], 0.55).lerp(Color(0.8, 0.8, 0.8, 0.55), 0.5), 1.0, 3.0)
				war.fx.feed(wake, from, 0.0)
			if gear.has("party"): tone = Color.from_hsv(randf(), 0.85, 1.0)
			rounds.append([from, way * speed + ship_vel, 0.0, NAN, wake, tone])
		heat += float(gear.heat)
		if gear.has("party"):
			_light.light_color = tone
			_paint.set_shader_parameter(&"tone", Vector3.ONE)
		if heat >= 1.0: jammed = true
		kick += float(gear.kick)
		_light.position = from
		_light.light_energy = 9.0 * float(look.flash)
		_flash[0 if _side < 0.0 else 1] = 1.0
		fired = true
	_light.light_energy *= exp(-30.0 * dt)
	for i in 2:
		_flash[i] = maxf(_flash[i] - dt * 22.0, 0.0)
		_flashes[i].visible = _flash[i] > 0.05 and float(look.flash) > 0.0
		if _flashes[i].visible:
			var fat: float = float(look.flash) * (0.5 + 0.5 * _flash[i]) * randf_range(0.8, 1.2)
			_flashes[i].transform = ship * Transform3D(Basis.from_scale(Vector3(0.55, 0.55, 2.4) * fat), Vector3(-1.98 if i == 0 else 1.98, -0.16, -2.6 - fat * 0.9))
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
		if gear.has("seek") and war and float(r[2]) > 0.12:
			var prey := _closest(r[0], (r[1] as Vector3).normalized(), 1300.0, 0.75)
			if prey:
				var v2: Vector3 = r[1]
				var to2 := prey.pos + prey.vel * ((prey.pos - (r[0] as Vector3)).length() / maxf(v2.length(), 1.0)) - (r[0] as Vector3)
				var off2 := v2.angle_to(to2)
				if off2 > 1e-3: r[1] = v2.rotated(v2.cross(to2).normalized(), minf(off2, float(gear.seek) * dt))
		var before: Vector3 = r[0]
		r[0] += r[1] * dt - slide
		r[2] += dt
		if gear.has("burst") and war and _pops(r[0]):
			hits += 1
			if r[4]: r[4].on = false
			continue
		if war and war.hits(before - slide, r[0], Unit.Team.YOU, float(gear.hurt) * power, float(gear.get("wide", 0.0)), true):
			hits += 1
			_land(r, before.lerp(r[0], 0.5))
			continue
		var g: float = r[3] if not is_nan(r[3]) else (ground_near if r[0].length() < 150.0 else -1e9)
		var floor_y := maxf(g, water)
		if before.y > water and r[0].y <= floor_y:
			var k := clampf((before.y - floor_y) / maxf(before.y - r[0].y, 0.01), 0.0, 1.0)
			var p := _puffs[_next]
			_next = (_next + 1) % _puffs.size()
			p.position = before.lerp(r[0], k)
			p.scale = Vector3.ONE * clampf(sqrt(float(gear.hurt) / 6.0), 0.7, 2.6)
			p.restart()
			_land(r, p.position)
			hits += 1
			continue
		if r[2] < minf(LIFE, float(gear.get("reach", 2300.0)) / speed):
			keep.append(r)
			if r[4]:
				var side := Vector3.ZERO
				if look.has("twist"):
					var d: Vector3 = ((r[1] as Vector3) - ship_vel).normalized()
					side = d.cross(Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT).normalized().rotated(d, float(r[2]) * 15.0 + (keep.size() - 1) * 2.1) * float(look.twist) * minf(float(r[2]) * 4.0, 1.0)
				war.fx.feed(r[4], r[0] + side, dt)
		elif r[4]: r[4].on = false
	rounds = keep
	var bolts := mini(_bolts.size(), 90)
	_mm.visible_instance_count = mini(rounds.size() + bolts, 160)
	for i in bolts: # lightning, piece by piece
		var q: Array = _bolts[_bolts.size() - 1 - i]
		var span: Vector3 = q[1] - q[0]
		var w: float = clampf(minf((q[0] as Vector3).distance_to(war.me()), (q[1] as Vector3).distance_to(war.me())) * 0.003, 0.05, 1.2) * float(q[3])
		_mm.set_instance_transform(_mm.visible_instance_count - 1 - i, Transform3D(Basis.looking_at(span.normalized(), Vector3.UP if absf(span.normalized().y) < 0.98 else Vector3.RIGHT) * Basis.from_scale(Vector3(w, w, span.length() * 1.08)), (q[0] + q[1]) * 0.5))
		_mm.set_instance_color(_mm.visible_instance_count - 1 - i, Color.WHITE)
	for i in _mm.visible_instance_count - bolts:
		var d: Vector3 = ((rounds[i][1] as Vector3) - ship_vel).normalized()
		var up := Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT
		var gone: float = float(rounds[i][2]) * speed
		var fat: float = maxf(float(look.wide), (rounds[i][0] as Vector3).length() * 0.0018) * (1.0 + 0.22 * sin(float(rounds[i][2]) * 55.0) if look.has("throb") else 1.0)
		var at: Vector3 = rounds[i][0]
		if look.has("twist"): at += d.cross(up).normalized().rotated(d, float(rounds[i][2]) * 15.0 + i * 2.1) * float(look.twist) * minf(float(rounds[i][2]) * 4.0, 1.0) # they wind round each other on the way
		_mm.set_instance_transform(i, Transform3D(Basis.looking_at(d, up) * Basis.from_scale(Vector3(fat, fat, maxf(minf(look.long, gone * 1.9), fat))), at))
		_mm.set_instance_color(i, rounds[i][5])
	return fired


## Nobody has to be perfectly accurate: a shot that would only just miss what you have marked turns toward it. The harder the
## weapon hits, the less it helps.
static func help_of(g: Dictionary) -> float:
	if g.has("seek") or g.has("arc"): return 0.0
	return float(g.get("help", 0.05 / pow(maxf(float(g.hurt) * sqrt(float(g.count)), 1.0), 0.35)))


func _help(way: Vector3, from: Vector3, ship_vel: Vector3) -> Vector3:
	if war == null or war.mark == null or war.mark.hidden: return way
	var to := war._lead(from, ship_vel, war.mark, speed, gear.drop).normalized()
	var off := way.angle_to(to)
	var most := help_of(gear)
	if off < 1e-5 or off > most * 2.0: return way
	return way.rotated(way.cross(to).normalized(), minf(off, most))


## 0 just after a shot, 1 when a weapon that has to cool is ready again.
func cooled() -> float:
	return clampf(1.0 - _wait / float(gear.every), 0.0, 1.0) if gear.has("charge") else 1.0


## Switches the laser off.
func cease() -> void:
	beaming = false
	_marks.clear()
	_burn.visible = false
	for b in _beams: b.visible = false


## Everything of yours that is in the air: rounds, or points along the laser.
func touches() -> Array:
	return rounds + _marks


## The laser: a straight line that burns the first thing it meets, twenty times a second.
func _shine(dt: float, ship: Transform3D, aim: Vector3, water: float, ground_near: float) -> void:
	if not firing or jammed:
		if beaming: cease()
		return
	if not beaming: _beam_long = REACH
	beaming = true
	var from := ship.origin
	for i in SENSE.size(): sense[i][0] = from + aim * float(SENSE[i])
	_beam_puff -= dt
	var ticks := 0
	while _wait <= 0.0 and ticks < 3:
		ticks += 1
		_wait += float(gear.every)
		heat += float(gear.heat)
		_beam_long = REACH
		_marks.clear()
		var a := from + aim * 6.0
		var wet := from.y < water
		var gone := 6.0
		var k := 0
		var low := ground_near # the ground between two measured places
		var low_at := 0.0
		while gone < REACH:
			gone += 24.0
			var b := from + aim * gone
			_marks.append([b])
			if war and war.hits(a, b, Unit.Team.YOU, float(gear.hurt) * power, 0.6, true):
				hits += 1
				_beam_long = gone - 10.0
				break
			while k < SENSE.size() and gone > float(SENSE[k]):
				if not is_nan(sense[k][3]): low = sense[k][3]
				low_at = SENSE[k]
				k += 1
			var g := low
			if k < SENSE.size() and not is_nan(sense[k][3]): g = lerpf(low, sense[k][3], (gone - low_at) / (float(SENSE[k]) - low_at))
			var floor_y := g if wet else maxf(g, water)
			if b.y <= floor_y:
				_beam_long = gone - 24.0 * clampf((floor_y - b.y) / maxf(a.y - b.y, 0.01), 0.0, 1.0)
				hits += 1
				if _beam_puff <= 0.0:
					_beam_puff = 0.09
					var p := _puffs[_next]
					_next = (_next + 1) % _puffs.size()
					p.position = from + aim * _beam_long
					p.scale = Vector3.ONE * 0.9
					p.restart()
				break
			a = b
		if heat >= 1.0: jammed = true
	var end := from + aim * _beam_long
	_hot.set_shader_parameter(&"heat", clampf(heat, 0.0, 1.0))
	for i in 2:
		var at := ship * Vector3(-1.98 if i == 0 else 1.98, -0.16, -2.6)
		var way := end - at
		var y := way.normalized()
		var x := y.cross(Vector3.UP if absf(y.y) < 0.98 else Vector3.RIGHT).normalized()
		_beams[i].transform = Transform3D(Basis(x, way, x.cross(y)), at + way * 0.5)
		_beams[i].visible = true
	_light.position = from + aim * 5.0
	_light.light_energy = 6.0
	_burn.visible = _beam_long < REACH - 1.0
	_burn.position = end - aim * 2.0
	_burn.light_energy = randf_range(9.0, 14.0)


var _bolts: Array = [] # [from, to, seconds left, width]

## The enemy closest to where this is pointing.
func _closest(from: Vector3, way: Vector3, reach: float, cone: float, but: Array = []) -> Unit:
	var best: Unit = null
	var least := 1e9
	for u in war.units:
		if not u.alive or u.falling >= 0.0 or u in but or u.hidden or not war.fair(u) or u.spec.move == "deep": continue
		var to := u.pos - from
		var far := to.length()
		if far > reach: continue
		var off := way.angle_to(to)
		if off > cone: continue
		var score := far * (1.0 + off * 2.0)
		if score < least:
			least = score
			best = u
	return best


func _fork(a: Vector3, b: Vector3, wide: float) -> void:
	var n := clampi(int(a.distance_to(b) / 16.0), 8, 18)
	var side := (b - a).normalized().cross(Vector3.UP).normalized()
	var over := side.cross((b - a).normalized())
	var last := a
	for i in range(1, n + 1):
		var p := a.lerp(b, pow(i / float(n), 1.5)) # short pieces close to you, so they stay thin
		if i < n: p += (side * randfn(0, 1) + over * randfn(0, 1)) * a.distance_to(b) * 0.022 * minf(i / 4.0, 1.0)
		_bolts.append([last, p, 0.07, wide])
		last = p


## Lightning: it finds what is in front of you and jumps on to two more.
func _spark(from: Vector3, aim: Vector3) -> void:
	if war == null: return
	var got: Array = []
	var at := from
	for go in 3:
		var u := _closest(at, aim, float(gear.arc) * (1.0 if go == 0 else 0.55), 0.24 if go == 0 else PI, got)
		if u == null: break
		_fork(at, u.pos, 1.0 - go * 0.25)
		war.hurt_unit(u, float(gear.hurt) * power * (1.0 - go * 0.25), Unit.Team.YOU)
		war.fx.boom("hit", u.pos, 0.8)
		hits += 1
		got.append(u)
		at = u.pos
	if got.is_empty(): _fork(from, from + aim * 170.0 + Vector3(randfn(0, 14), randfn(0, 14), randfn(0, 14)), 0.7)


## A shell bursts when an enemy is close enough.
func _pops(at: Vector3) -> bool:
	var reach := float(gear.burst)
	if not war.units.any(func(u: Unit) -> bool: return u.alive and u.falling < 0.0 and war.fair(u) and u.pos.distance_squared_to(at) < pow(reach * 0.62 + float(u.spec.r), 2.0)): return false
	_burst_at(at)
	return true


func _burst_at(at: Vector3) -> void:
	war.fx.boom("flak", at, 1.5)
	war.take_side(at, float(gear.burst))
	for u in war.units.duplicate():
		if not u.alive or u.falling >= 0.0 or not war.hostile(0, u.team): continue
		var far := maxf(u.pos.distance_to(at) - float(u.spec.r), 0.0)
		if far < float(gear.burst): war.hurt_unit(u, float(gear.hurt) * power * (1.0 - 0.55 * far / float(gear.burst)), Unit.Team.YOU)


## What the round does where it lands, beside its sparks or dust.
func _land(r: Array, at: Vector3) -> void:
	if r[4]: r[4].on = false
	if war == null: return
	match gear.get("family", "cannon"):
		"rail": war.fx.boom("ground", at, 0.55)
		"pulse": war.fx.boom("pop", at, 0.8)
		"flak": _burst_at(at)
