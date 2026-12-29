class_name Secrets
extends Node3D
## Things nobody tells you about.

const CODE := [KEY_UP, KEY_UP, KEY_DOWN, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_LEFT, KEY_RIGHT, KEY_B, KEY_A]
const RING := 27.0 # the doughnut: middle of the dough
const DOUGH := 12.0
const LIGHTS := 300

var player: Player
signal fling(to: int)

# the other you, who did not go back in time
var echo := Node3D.new()
var _echo_path: Array = []
var _echo_at := -1.0
var _echo_time := 0.0
var _beside := 0.0
var _echo_paid := false
var _was_rewinding := false
# keys pressed lately
var _typed: Array = []
# lanterns
var _lights := MultiMeshInstance3D.new()
var _light_mat := ShaderMaterial.new()
var _light_site: Campaign.Site
var _among := 0.0
# the singer
var whale := MeshInstance3D.new()
var whale_state := "away"
var _whale_mat := ShaderMaterial.new()
var _whale_in := 40.0
var _whale_for := 0.0
var _whale_at := Vector3.ZERO
var _whale_way := Vector3.FORWARD
var _song := 0.0
var _listened := 0.0
# the slab
var slab := MeshInstance3D.new()
var slab_at: Array = []
var _slab_axes := Basis.IDENTITY
var _hum := 0.0
var flung := false
# the doughnut
var doughnut := Node3D.new()
var dough_at: Array = []
var _dough_axes := Basis.IDENTITY
var _dough_was := 0.0
var _tower_wait := 0.0
var _buzzed := 0
var _t := 0.0


func setup(p: Player) -> void:
	player = p
	_make_echo()
	_make_lights()
	_make_whale()
	var rng := RandomNumberGenerator.new()
	rng.seed = Galaxy.now().seed_ + 4242
	if p.frame.radius < 4000.0:
		var a := rng.randf() * TAU
		var h := 0.0
		var spot := Unit.spot(p.frame, [p.frame.ey[0], p.frame.ey[1], p.frame.ey[2]], cos(a) * 2300.0, sin(a) * 2300.0, 0.0)
		PlanetFrame._normalize(spot)
		var y := Vector3(spot[0], spot[1], spot[2])
		if p.campaign: h = maxf((await p.campaign._probe(PackedVector3Array([y])))[0], 0.0)
		slab_at = [y.x * (p.frame.radius + h + 30.0), y.y * (p.frame.radius + h + 30.0), y.z * (p.frame.radius + h + 30.0)]
		var x := y.cross(Vector3(0.3, 0.5, 0.81)).normalized()
		_slab_axes = Basis(x, y, x.cross(y))
		var box := BoxMesh.new()
		box.size = Vector3(32, 72, 8) # 1 : 4 : 9
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.004, 0.004, 0.005)
		m.roughness = 0.12
		m.metallic = 0.2
		slab.mesh = box
		slab.material_override = m
		add_child(slab)
	if p.skyway and not p.skyway.links.is_empty(): _make_doughnut(rng)


func key(code: Key) -> void:
	_typed.append(code)
	if _typed.size() > CODE.size(): _typed.pop_front()
	if _typed != CODE: return
	_typed.clear()
	var b := player.war.bombs
	b.ducks = not b.ducks
	b.left = War.carry("bomb")
	player.campaign.say("Quack." if b.ducks else "Bombs again.  Less fun, more bang", 6.0)
	player.war.fx.heard.append(["quack", player.war.me(), 1.5])


func update(dt: float, p: Player) -> void:
	_t += dt
	_step_echo(dt, p)
	if p.rewinding > 0.0: return
	_step_lights(dt, p)
	_step_whale(dt, p)
	_step_slab(dt, p)
	_step_doughnut(p)
	_step_tower(dt, p)


# ------------------------------------------------------------------ the other you

func _make_echo() -> void:
	add_child(echo)
	echo.visible = false
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/echo.gdshader")
	var body: Node3D = (load("res://assets/ship/ship.glb") as PackedScene).instantiate()
	echo.add_child(body)
	for n: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _step_echo(dt: float, p: Player) -> void:
	if p.rewinding > 0.0:
		if not _was_rewinding:
			_echo_path = p._replay
			echo.visible = false
		_was_rewinding = true
		return
	if _was_rewinding:
		_was_rewinding = false
		_echo_at = 0.0
		_echo_time = float(_echo_path[0][18]) + 0.5 # a little ahead of you
		_beside = 0.0
		_echo_paid = false
	if _echo_at < 0.0: return
	_echo_time += dt
	var i := int(_echo_at)
	while i < _echo_path.size() - 1 and float(_echo_path[i + 1][18]) <= _echo_time: i += 1
	_echo_at = i
	if i >= _echo_path.size() - 1:
		_echo_at = -1.0
		echo.visible = false
		p.war.fx.boom("air", echo.position, 0.8)
		p.war.fx.heard.append(["echo", echo.position, 1.2])
		return
	var a := _echo_pose(_echo_path[i])
	var b := _echo_pose(_echo_path[i + 1])
	echo.transform = a.interpolate_with(b, clampf((_echo_time - float(_echo_path[i][18])) / maxf(float(_echo_path[i + 1][18]) - float(_echo_path[i][18]), 0.001), 0.0, 1.0))
	echo.visible = true
	var d := echo.position.distance_to(p.war.me())
	if d < 90.0 and p.flight.mode == Flight.Mode.FLY: _beside += dt
	if _beside > 3.0 and not _echo_paid:
		_echo_paid = true
		var first: bool = not Galaxy.taken.get(Galaxy.SECRET + 1, {}).has("Echo")
		Galaxy.taken.get_or_add(Galaxy.SECRET + 1, {})["Echo"] = "friend"
		p.campaign.say("That is you, in the time you left behind.  You flew beside yourself" if first else "You again", 9.0)
		p.earn(100 if first else 15, "Two of you")
		p.sound.chime(9)


func _echo_pose(s: Array) -> Transform3D:
	var h: float = float(s[7]) + player.frame.radius
	var y: Array = s[1]
	var turn := Basis(Vector3(s[0][0], s[0][1], s[0][2]), Vector3(s[1][0], s[1][1], s[1][2]), Vector3(s[2][0], s[2][1], s[2][2]))
	return Transform3D((player.frame.basis() * turn * (s[5] as Basis)).orthonormalized(), player.frame.to_world(float(y[0]) * h, float(y[1]) * h, float(y[2]) * h))


# ------------------------------------------------------------------ lanterns

func _make_lights() -> void:
	_light_mat.shader = load("res://src/world/lantern.gdshader")
	var c := CylinderMesh.new()
	c.top_radius = 1.5
	c.bottom_radius = 1.05
	c.height = 3.2
	c.radial_segments = 8
	c.rings = 1
	c.cap_bottom = false
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = c
	mm.instance_count = LIGHTS
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in LIGHTS:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 420.0
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.5)), Vector3(cos(a) * r, 0, sin(a) * r)))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf()))
	_lights.multimesh = mm
	_lights.material_override = _light_mat
	_lights.custom_aabb = AABB(Vector3(-900, -10, -900), Vector3(1800, 1000, 1800))
	_lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lights.visible = false
	add_child(_lights)


func _step_lights(dt: float, p: Player) -> void:
	var s: Campaign.Site = null
	var best := 7000.0
	if p.sun_height < -0.03 and not p.war.locals_hostile and not p.campaign.raid():
		for x in p.campaign.sites:
			if x.kind != "base" or x.node == null or not x.state in ["won", "friend"]: continue
			var d := x.node.position.length()
			if d < best:
				best = d
				s = x
	_lights.visible = s != null
	if s == null: return
	_light_site = s
	_lights.transform = s.node.transform
	_light_mat.set_shader_parameter(&"clock", _t)
	var l := s.node.transform.affine_inverse() * p.war.me()
	if Vector2(l.x, l.z).length() < 480.0 and l.y > 40.0 and l.y < 800.0 and p.flight.mode == Flight.Mode.FLY:
		if _among == 0.0: p.campaign.say("The whole town is out tonight, letting lanterns go.  They are for you", 9.0)
		_among += dt
		if _among > 9.0 and not Galaxy.taken.get(Galaxy.here, {}).has("Lights"):
			Galaxy.taken.get_or_add(Galaxy.here, {})["Lights"] = "friend"
			p.earn(60, "Festival of lights")
			p.sound.chime(8)


# ------------------------------------------------------------------ the singer

func _make_whale() -> void:
	_whale_mat.shader = load("res://src/world/whale.gdshader")
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 60
	var n := 28
	var at := func(i: int, j: int) -> Vector3: # nose at z = -70, tail at 70
		var t := j / float(rows)
		var a := TAU * (i % n) / n
		var w := 15.5 * pow(sin(PI * pow(t, 0.62)), 0.6) + 0.05
		var h := w * lerpf(0.86, 0.75, t)
		var y := sin(a) * h
		if y < 0.0: y *= lerpf(1.18, 0.8, smoothstep(0.1, 0.6, t)) # the great throat
		return Vector3(cos(a) * w, y - 3.0 * smoothstep(0.35, 0.0, t) + 3.0 * smoothstep(0.5, 1.0, t), lerpf(-70.0, 70.0, t))
	for j in rows:
		for i in n:
			for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]: st.add_vertex(at.call(i + q.x, j + q.y))
	# a fin is a flat shape with a little thickness: [root front, root back, tip back, tip front]
	var fin := func(c: Array, thick: Vector3) -> void:
		var m := 8
		for side: float in [-1.0, 1.0]:
			for x in m:
				for y in m:
					for q: Vector2i in ([Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)] if side > 0.0 else [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]):
						var u := (x + q.x) / float(m)
						var v := (y + q.y) / float(m)
						var lead := (c[0] as Vector3).lerp(c[3], u) + (c[4] as Vector3) * 4.0 * u * (1.0 - u)
						var trail := (c[1] as Vector3).lerp(c[2], u) + (c[4] as Vector3) * 2.0 * u * (1.0 - u)
						st.add_vertex(lead.lerp(trail, v) + thick * side * sqrt(maxf(v * (1.0 - v), 0.0)) * (1.0 - 0.75 * u))
	for s: float in [-1.0, 1.0]:
		fin.call([Vector3(s * 12, -6, -34), Vector3(s * 12, -6, -20), Vector3(s * 47, -17, 6), Vector3(s * 45, -16, 0), Vector3(0, 0, -6)], Vector3(0, 2.6, 0)) # long arms
		fin.call([Vector3(0, 3, 60), Vector3(0, 3, 71), Vector3(s * 25, 4, 82), Vector3(s * 23, 4, 75), Vector3(0, 0, -5)], Vector3(0, 1.5, 0)) # the tail
	fin.call([Vector3(0, 10, 18), Vector3(0, 8, 33), Vector3(0, 16, 36), Vector3(0, 16, 32), Vector3(0, 0, -2)], Vector3(1.6, 0, 0))
	st.index()
	st.generate_normals()
	whale.mesh = st.commit()
	whale.material_override = _whale_mat
	whale.custom_aabb = AABB(Vector3(-70, -50, -100), Vector3(140, 100, 210))
	whale.visible = false
	add_child(whale)


func call_whale(p: Player) -> void:
	whale_state = "here"
	_whale_for = 0.0
	_listened = 0.0
	_whale_way = p.flight.vel.slide(Vector3.UP).normalized()
	_whale_at = p.war.me() + _whale_way * 1500.0 + _whale_way.cross(Vector3.UP) * 420.0 + Vector3(0, -160, 0)
	whale.visible = true
	_song = 1.5


func _step_whale(dt: float, p: Player) -> void:
	var f := p.flight
	if whale_state == "away":
		if f.altitude > 4500.0 and f.altitude < 20000.0 and f.mode == Flight.Mode.FLY and f.warp == 0.0 and not f.busy and not p.war.beast and not p.war.big: _whale_in -= dt
		if _whale_in <= 0.0: call_whale(p)
		return
	_whale_for += dt
	_whale_way = _whale_way.rotated(Vector3.UP, 0.02 * sin(_whale_for * 0.11) * dt)
	_whale_at += (_whale_way * 82.0 + Vector3(0, 5.0 * cos(_whale_for * 0.3), 0) - Vector3(f.vel.x, 0, f.vel.z)) * dt
	whale.transform = Transform3D(Basis.looking_at((_whale_way + Vector3(0, 0.07 * cos(_whale_for * 0.3), 0)).normalized()).scaled_local(Vector3.ONE * minf(_whale_for * 0.4 + 0.02, 1.0)), _whale_at)
	_whale_mat.set_shader_parameter(&"t", _whale_for)
	_whale_mat.set_shader_parameter(&"night", smoothstep(0.12, -0.05, p.sun_height))
	var d := _whale_at.distance_to(p.war.me())
	_song -= dt
	if _song <= 0.0 and d < 3400.0:
		_song = 11.0
		p.war.fx.heard.append(["whale", _whale_at, 3.0])
	if d > 9000.0 or _whale_for > 240.0 or f.warp > 0.0:
		whale_state = "away"
		whale.visible = false
		_whale_in = 500.0
		return
	var l := whale.transform.affine_inverse() * p.war.me()
	if Vector3(l.x / 17.0, l.y / 17.0, l.z / 71.0).length() < 1.0 and f.mode == Flight.Mode.FLY: # it is soft, and very patient
		f.vel = f.vel.length() * 0.8 * (p.war.me() - _whale_at).slide(_whale_way).normalized().slerp(_whale_way, 0.4)
		p.hurt(4.0, _whale_at)
	for r: Array in p.guns.touches():
		if (r[0] as Vector3).distance_to(_whale_at) < 35.0:
			p.campaign.say("The song stops", 6.0)
			_whale_for = 1e6
			return
	if d < 230.0:
		if _listened == 0.0: p.campaign.say("Something very old is singing.  Stay beside it", 7.0)
		_listened += dt
		if _listened > 14.0 and _listened - dt <= 14.0:
			var first: bool = not Galaxy.taken.get(Galaxy.SECRET + 1, {}).has("Song")
			Galaxy.taken.get_or_add(Galaxy.SECRET + 1, {})["Song"] = "friend"
			p.hull = 100.0
			f.damage = 0.0
			p.campaign.say("The song goes right through you.  Everything that was broken is whole", 10.0)
			p.earn(150 if first else 30, "Heard the song")
			p.war.fx.heard.append(["whale", p.war.me(), 1.0])


# ------------------------------------------------------------------ the slab

func _step_slab(dt: float, p: Player) -> void:
	if slab_at.is_empty() or flung: return
	slab.transform = Transform3D(p.frame.basis() * _slab_axes, p.frame.to_world(slab_at[0], slab_at[1], slab_at[2]))
	var d := slab.position.distance_to(p.war.me())
	slab.visible = d < 9000.0
	if d > 700.0 or p.flight.mode == Flight.Mode.WRECKED: return
	_hum -= dt
	if _hum <= 0.0:
		_hum = 5.2
		p.war.fx.heard.append(["choir", slab.position, 2.0])
	var l := slab.transform.affine_inverse() * p.war.me()
	if absf(l.x) < 19.0 and absf(l.y) < 39.0 and absf(l.z) < 9.0:
		flung = true
		var far := range(Galaxy.stars.size()).filter(func(i: int) -> bool: return i != Galaxy.here and i != Galaxy.SECRET and not i in Galaxy.now().links and not Galaxy.done.has(i))
		if far.is_empty(): far = range(Galaxy.COUNT).filter(func(i: int) -> bool: return i != Galaxy.here)
		p.campaign.say("It is full of stars", 6.0)
		p.earn(40, "It is full of stars")
		fling.emit(far[randi() % far.size()])


# ------------------------------------------------------------------ breakfast

func _make_doughnut(rng: RandomNumberGenerator) -> void:
	var l := player.skyway.links[0]
	var spot := l.long * rng.randf_range(0.35, 0.65)
	for go in 200: # out in the open, not where the road runs through a mountain
		var i := clampi(int(spot / l.step), 2, l.dirs.size() - 3)
		if range(-2, 3).all(func(q: int) -> bool: return l.land[i + q] < l.high[i + q] - 3.0): break
		spot = fposmod(spot + l.step, l.long)
	var a := player.skyway.along(l, spot)
	l.world.clear()
	var f := player.frame
	var at: Vector3 = a[0] + (a[2] as Vector3) * (RING + DOUGH + 16.0)
	var q := f.dir_to_planet(at + Vector3(0, f.radius, 0))
	dough_at = [float(q.x), float(q.y), float(q.z)]
	var up: Vector3 = a[2]
	var z := (a[1] as Vector3).slide(up).normalized()
	_dough_axes = f.basis().transposed() * Basis(up.cross(z).normalized(), up, z)
	add_child(doughnut)
	var torus := func(r: float, tube: float) -> TorusMesh:
		var t := TorusMesh.new()
		t.inner_radius = r - tube
		t.outer_radius = r + tube
		t.rings = 72
		t.ring_segments = 28
		return t
	var part := func(mesh: Mesh, c: Color, rough: float, z_: float) -> MeshInstance3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = rough
		var n := MeshInstance3D.new()
		n.mesh = mesh
		n.material_override = m
		n.rotation.x = PI / 2.0
		n.position.z = z_
		doughnut.add_child(n)
		return n
	part.call(torus.call(RING, DOUGH), Color(0.62, 0.33, 0.12), 0.85, 0.0)
	part.call(torus.call(RING, DOUGH * 0.97), Color(0.95, 0.22, 0.45), 0.22, 1.6)
	part.call(torus.call(RING, DOUGH * 0.97), Color(0.95, 0.22, 0.45), 0.22, -1.6)
	var stick := CapsuleMesh.new()
	stick.radius = 0.32
	stick.height = 2.6
	var sm := StandardMaterial3D.new()
	sm.vertex_color_use_as_albedo = true
	sm.roughness = 0.4
	stick.material = sm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = stick
	mm.instance_count = 420
	for i in mm.instance_count:
		var u := rng.randf() * TAU
		var v := rng.randf_range(0.35, PI - 0.35)
		var side := 1.0 if i % 2 else -1.0
		var out := Vector3(cos(u), sin(u), 0)
		var nm := out * cos(v) + Vector3(0, 0, side) * sin(v)
		var t := nm.cross(Vector3(0.31, 0.77, 0.55)).normalized().rotated(nm, rng.randf() * TAU)
		mm.set_instance_transform(i, Transform3D(Basis(t.cross(nm), t, nm), out * RING + nm * DOUGH * 0.97 + Vector3(0, 0, side * 1.75)))
		mm.set_instance_color(i, [Color(1, 0.85, 0.1), Color(0.1, 0.65, 1.0), Color(1, 1, 1), Color(0.3, 0.9, 0.3), Color(1.0, 0.4, 0.05)][rng.randi() % 5])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	doughnut.add_child(mi)


func _step_doughnut(p: Player) -> void:
	if dough_at.is_empty(): return
	doughnut.transform = Transform3D(p.frame.basis() * _dough_axes, p.frame.to_world(dough_at[0], dough_at[1], dough_at[2]))
	var l := doughnut.transform.affine_inverse() * p.war.me()
	doughnut.visible = l.length() < 16000.0
	if l.length() < 400.0 and p.flight.mode == Flight.Mode.FLY:
		var r := Vector2(l.x, l.y).length()
		if Vector2(r - RING, l.z).length() < DOUGH + 1.0:
			p.flight.wreck("Hit a doughnut")
		elif r < RING - DOUGH and _dough_was * l.z < 0.0 and absf(_dough_was) < 60.0:
			p.flight.fuel = 1.0
			if p.stunts.did(p, "Glazed", 15, 45.0): p.war.fx.heard.append(["yum", p.war.me(), 1.4])
			if not Galaxy.taken.get(Galaxy.here, {}).has("Dough"):
				Galaxy.taken.get_or_add(Galaxy.here, {})["Dough"] = "friend"
				p.earn(40, "Breakfast")
				p.campaign.say("Nobody knows who built it.  Nobody is complaining", 7.0)
	_dough_was = l.z


# ------------------------------------------------------------------ the tower

const TOLD := ["Tower:  negative, Ghost Rider, the pattern is full", "Tower:  that was my coffee", "Tower:  I am too old for this", "Tower:  do that once more and I will clap"]

func _step_tower(dt: float, p: Player) -> void:
	_tower_wait = maxf(_tower_wait - dt, 0.0)
	if _tower_wait > 0.0 or p.war.locals_hostile or p.flight.mode != Flight.Mode.FLY or p.flight.vel.length() < 110.0: return
	for s in p.campaign.sites:
		if s.node == null or s.tower == Vector3.ZERO: continue
		var l := s.node.transform.affine_inverse() * p.war.me()
		if Vector2(l.x - s.tower.x, l.z - s.tower.z).length() < 42.0 and l.y < s.tower.y + 14.0:
			_tower_wait = 25.0
			p.campaign.say(TOLD[_buzzed % TOLD.size()], 6.0)
			p.war.fx.heard.append(["radio", p.war.me(), 1.0])
			p.stunts.did(p, "Buzzed the tower", 12)
			_buzzed += 1
