class_name Volcano
extends Node3D
## One great volcano on some worlds. The mountain and its crater are part of the ground (terrain_gen.glsl, terrain.gdshader);
## this finds a place for it, and adds the ash cloud, the heat, and the eruptions. A bomb in the crater wakes it up.

const FLOOR := 0.70 # the lava lies this high up the mountain, as in terrain_gen.glsl
const BASE := 120.0
const DIVE_PAY := 80

var player: Player
var _heard := false # once is enough
var at := [] # planet space, on the sphere
var high := 0.0
var fury := 0.0 # seconds of eruption left
var _next := 140.0
var _bombs_in := 0.0
var _spat: Array = [] # [place, speed, trail, age]
var _plume: MultiMeshInstance3D
var _mat := ShaderMaterial.new()
var _lamp := OmniLight3D.new()
var _low := -1.0 # seconds since you were down in the crater
var _told := false


static func wanted(star: Galaxy.Star) -> bool:
	return star.radius > 30000.0 and not star.warden and (star.number == 0 or star.kind == "ember" or star.number % 4 == 1)


## Picks a place on land, far from every town, and tells the ground about it. Call before any ground is made.
func find(p: Player, c: Campaign, star: Galaxy.Star) -> bool:
	player = p
	var f := p.frame
	high = clampf(f.radius * 0.0118, 460.0, 1180.0) # the rim stays under the clouds
	var rng := RandomNumberGenerator.new()
	rng.seed = star.seed_ * 17 + 3
	var here: Array = c.sites[0].dir if not c.sites.is_empty() else [f.ey[0], f.ey[1], f.ey[2]]
	var best := -1e9
	for round_no in 3:
		var ask := PackedVector3Array()
		var spots := []
		for i in 24:
			var a := rng.randf() * TAU
			var d := rng.randf_range(9500.0, 24000.0)
			var q := Unit.spot(f, here, cos(a) * d, sin(a) * d, 0.0)
			PlanetFrame._normalize(q)
			spots.append(q)
			ask.append(Vector3(q[0], q[1], q[2]))
		var h := await c._probe(ask)
		for i in spots.size():
			var clear := 1e9
			for s in c.sites: clear = minf(clear, (Vector3(s.dir[0], s.dir[1], s.dir[2]) - ask[i]).length() * f.radius)
			if clear < high * 3.0 + 2600.0 or h[i] < -15.0 or h[i] > 420.0: continue
			var good := -clear - absf(h[i] - BASE) * 8.0
			if good > best:
				best = good
				at = [spots[i][0] * f.radius, spots[i][1] * f.radius, spots[i][2] * f.radius]
		if not at.is_empty(): break
	if at.is_empty(): return false
	p.terrain.set_volcano(Vector3(at[0], at[1], at[2]) / f.radius, high)
	_build()
	_next = rng.randf_range(60.0, 150.0)
	_told = Galaxy.taken.get(Galaxy.here, {}).has("Volcano")
	return true


func _build() -> void:
	_mat.shader = load("res://src/world/plume.gdshader")
	_mat.set_shader_parameter(&"tall", high * 2.5)
	_mat.set_shader_parameter(&"wide", high * 0.17)
	var q := QuadMesh.new()
	q.material = _mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = 64
	for i in 64: mm.set_instance_transform(i, Transform3D.IDENTITY)
	_plume = MultiMeshInstance3D.new()
	_plume.multimesh = mm
	_plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_plume.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_plume.custom_aabb = AABB(Vector3(-6, -1, -6) * high, Vector3(12, 6, 12) * high)
	add_child(_plume)
	_lamp.light_color = Color(1.0, 0.36, 0.08)
	_lamp.omni_range = high * 0.9
	_lamp.light_energy = 60.0
	_lamp.omni_attenuation = 1.4
	add_child(_lamp)


func lava() -> float:
	return BASE + high * FLOOR


func wake(why := "") -> void:
	if fury <= 0.0:
		if why != "" or not _heard and position.length() < 14000.0:
			player.campaign.say(why if why != "" else "The volcano is erupting", 6.0)
			_heard = true
		player.war.fx.heard.append(["huge", position + _up() * lava() * 0.2, 5.0])
	fury = 26.0
	_bombs_in = 0.0
	_next = randf_range(170.0, 300.0)


func _up() -> Vector3:
	return (position + Vector3(0, player.frame.radius, 0)).normalized()


func update(dt: float) -> void:
	var f := player.frame
	position = f.to_world(at[0], at[1], at[2])
	var up := _up()
	var side := up.cross(f.basis() * Vector3(0.31, 0.2, 0.93)).normalized()
	basis = Basis(side, up, side.cross(up))
	player.terrain.place_volcano(position, basis)
	visible = player.flight.altitude > -5.0
	_plume.position.y = lava() + 10.0
	_lamp.position.y = lava() + 90.0
	fury = maxf(fury - dt, 0.0)
	_mat.set_shader_parameter(&"fury", clampf(fury / 4.0, 0.0, 1.0))
	_lamp.light_energy = 50.0 + 25.0 * sin(player.time * 3.1) * sin(player.time * 1.7) + (120.0 if fury > 0.0 else 0.0)
	var me := player.war.me() - position
	var tall := me.dot(up)
	var off := (me - up * tall).length()
	var far := me.length()
	_next -= dt
	if _next <= 0.0 and far < 16000.0: wake()
	elif _next <= 0.0: _next = 60.0
	_step_spat(dt, up)
	if fury > 0.0:
		_bombs_in -= dt
		if _bombs_in <= 0.0 and far < 16000.0:
			_bombs_in = randf_range(0.12, 0.5)
			var a := randf() * TAU
			var out := (basis.x * cos(a) + basis.z * sin(a)) * randf_range(25.0, 125.0) + up * randf_range(150.0, 260.0)
			_spat.append([position + up * (lava() + 40.0), out, player.war.fx.trail(randf_range(4.0, 9.0), 3.0, Color(0.09, 0.08, 0.08, 0.85), 7.0, 2.4), 0.0])
			if randf() < 0.3: player.war.fx.boom("huge" if randf() < 0.15 else "ground", position + up * (lava() + 25.0) + basis.x * randf_range(-90, 90) + basis.z * randf_range(-90, 90), 1.4)
	# your bombs and missiles: into the lake with them
	var mouth := high * 0.13
	for b in player.war.bombs.falling: _poke(b.pos, up, mouth)
	for m in player.war.missiles: if m.team == Unit.Team.YOU: _poke(m.pos, up, mouth)
	if player.flight.mode != Flight.Mode.FLY or player.rewinding > 0.0: return
	# rising air over the lake, and heat close to it
	var over := tall - lava()
	var core := smoothstep(high * 0.34, high * 0.05, off)
	if core > 0.0 and over > 0.0 and over < high * 1.7:
		player.flight.vel += up * 34.0 * core * (1.0 - over / (high * 1.7)) * dt
		player._shake = maxf(player._shake, 0.10 * core)
	if off < mouth and over < 34.0:
		if player.hull > 6.0: player.hurt(minf(16.0 * dt, player.hull - 5.0), player.war.me() - up * 20.0) # hot, but never the last blow
	if off < high * 0.15 and over < high * 0.115: _low = 0.0 # below the rim
	elif _low >= 0.0:
		_low += dt
		if over > high * 0.2 or off > high * 0.24:
			_low = -1.0
			if not _told:
				_told = true
				Galaxy.taken[Galaxy.here] = Galaxy.taken.get(Galaxy.here, {})
				Galaxy.taken[Galaxy.here]["Volcano"] = "found"
				player.earn(DIVE_PAY, "Through the volcano")
				player.sound.chime(9)
			else: player.stunts.did(player, "Through the volcano", 12, 60.0)


func _poke(p: Vector3, up: Vector3, mouth: float) -> void:
	var r := p - position
	var y := r.dot(up)
	if absf(y - lava()) < 35.0 and (r - up * y).length() < mouth: wake("You woke it up")


func _step_spat(dt: float, up: Vector3) -> void:
	var keep := []
	for s: Array in _spat:
		s[1] += -up * 22.0 * dt
		s[0] += s[1] * dt - player.war.slid
		s[3] += dt
		player.war.fx.feed(s[2], s[0], dt)
		var r: Vector3 = s[0] - position
		var y := r.dot(up)
		var land := BASE + high * pow(maxf(1.0 - (r - up * y).length() / (high * 3.0), 0.0), 2.1)
		if y < land and s[3] > 1.0:
			s[2].on = false
			player.war.fx.boom("ground", s[0], 1.5)
			if s[0].distance_to(player.war.me()) < 50.0: player.hurt(14.0, s[0])
			for u in player.war.units: if u.alive and u.pos.distance_to(s[0]) < 60.0: player.war.hurt_unit(u, 60.0, Unit.Team.LOCALS)
			continue
		if s[0].distance_to(player.war.me()) < 9.0:
			s[2].on = false
			player.war.fx.boom("ground", s[0], 1.0)
			player.hurt(22.0, s[0])
			continue
		keep.append(s)
	_spat = keep
