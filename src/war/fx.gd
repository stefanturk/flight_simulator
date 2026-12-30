class_name Fx
extends Node3D
## Explosions, splashes, flak bursts, and smoke trails, made once and used again and again.
## The world slides under the ship, so everything here is moved by slide() each frame.

class Trail:
	var pts: Array = [] # [position, age, how far along]
	var width := 1.0
	var grow := 3.0
	var life := 4.0
	var color := Color(0.8, 0.8, 0.8, 0.5)
	var hot := 0.0
	var on := true
	var far := 0.0
	var wait := 0.0

var trails: Array[Trail] = []
var heard: Array = [] # [what, distance], read by the sound each frame
var _pools := {}
var _next := {}
var _live: Array = [] # [node, seconds left]
var _mesh := ImmediateMesh.new()
var _lights: Array[OmniLight3D] = []
var _light_n := 0
var shake := 0.0 # how hard the last blasts shook you, read by the camera
var burns: Array = [] # [place, size], what burnt the ground, read by scorch.gd
var bangs: Array = [] # [place, size], read by the film for its shock waves
var _balls: Array[MeshInstance3D] = []
var _ball: Array = [] # for each ball: [age, life, size at the end, drift, delay], or empty
var _ball_n := 0
var _blazes: Array[GPUParticles3D] = []
var _blaze_left := []
var _rubble: Array[GPUParticles3D] = []
var _rubble_n := 0
var _pyres: Array[GPUParticles3D] = [] # fire on planes that are going down

const SOOT := [[0.0, Color(0.07, 0.06, 0.055, 0.9)], [0.3, Color(0.09, 0.085, 0.08, 0.8)], [0.6, Color(0.16, 0.155, 0.15, 0.45)], [1.0, Color(0.24, 0.24, 0.24, 0)]]
const SPARK := [[0.0, Color(1, 0.75, 0.4, 1)], [1.0, Color(1, 0.25, 0.03, 0)]]
const FOAM := [[0.0, Color(0.9, 0.95, 1, 0.8)], [1.0, Color(1, 1, 1, 0)]]
const DUST := [[0.0, Color(0.30, 0.25, 0.18, 0.7)], [1.0, Color(0.36, 0.32, 0.26, 0)]]


func _ready() -> void:
	_pool("air", 6, func() -> Array: return [
		Wreck.puffs(16, 3.4, SOOT, 1.6, 4.0, 17.0, Vector2(3, 13), 180.0, Vector3(0, 1.5, 0), true),
		Wreck.puffs(70, 1.7, SPARK, 22.0, 0.34, 0.05, Vector2(22, 95), 180.0, Vector3(0, -10, 0), true, true)])
	_pool("ground", 5, func() -> Array: return [
		Wreck.puffs(34, 3.4, SOOT, 2.6, 3.5, 18.0, Vector2(4, 22), 75.0, Vector3(0, 5, 0), true),
		Wreck.puffs(70, 1.7, SPARK, 22.0, 0.30, 0.04, Vector2(18, 62), 80.0, Vector3(0, -14, 0), true, true),
		Wreck.puffs(30, 3.0, DUST, 0.0, 3.0, 15.0, Vector2(12, 32), 89.0, Vector3(0, -2, 0), true)])
	_pool("huge", 7, func() -> Array: # only for ships the size of a town
		var fire := Wreck.puffs(26, 5.5, [[0.0, Color(0.10, 0.08, 0.07, 1.0)], [0.35, Color(0.08, 0.07, 0.065, 0.95)], [0.7, Color(0.12, 0.115, 0.11, 0.6)], [1.0, Color(0.2, 0.2, 0.2, 0)]], 5.0, 95.0, 300.0, Vector2(20, 95), 180.0, Vector3(0, 5, 0), true)
		var bits := Wreck.puffs(70, 3.4, SPARK, 7.0, 5.0, 0.6, Vector2(110, 330), 180.0, Vector3(0, -16, 0), true, true)
		for g: GPUParticles3D in [fire, bits]:
			(g.process_material as ParticleProcessMaterial).emission_sphere_radius = 55.0
			g.visibility_aabb = AABB(Vector3(-700, -700, -700), Vector3(1400, 1400, 1400))
		return [fire, bits])
	_pool("splash", 6, func() -> Array: return [Wreck.puffs(60, 1.9, FOAM, 0.0, 0.9, 5.5, Vector2(6, 30), 20.0, Vector3(0, -15, 0), true)])
	_pool("flak", 10, func() -> Array: return [Wreck.puffs(9, 2.6, [[0.0, Color(0.03, 0.03, 0.03, 0.95)], [0.5, Color(0.07, 0.07, 0.07, 0.6)], [1.0, Color(0.15, 0.15, 0.15, 0)]], 1.6, 2.4, 9.0, Vector2(1, 9), 180.0, Vector3.ZERO, true)])
	_pool("hit", 12, func() -> Array: return [Wreck.puffs(12, 0.45, SPARK, 5.0, 0.22, 0.03, Vector2(8, 34), 180.0, Vector3(0, -8, 0), true, true)])
	_pool("dust", 8, func() -> Array: return [Wreck.puffs(12, 1.1, DUST, 0.0, 0.8, 5.0, Vector2(5, 18), 26.0, Vector3(0, -12, 0), true)])
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 40
	sphere.rings = 22
	var fire := ShaderMaterial.new()
	fire.shader = load("res://src/war/fireball.gdshader")
	sphere.material = fire
	for i in 42:
		var b := MeshInstance3D.new()
		b.mesh = sphere
		b.visible = false
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.custom_aabb = AABB(Vector3.ONE * -1.6, Vector3.ONE * 3.2)
		b.set_instance_shader_parameter(&"seed", i * 1.37)
		add_child(b)
		_balls.append(b)
		_ball.append([])
	for i in 7: # fires that stay where something came down
		var g := Wreck.puffs(46, 3.6, SOOT, 3.4, 1.6, 11.0, Vector2(4, 9), 13.0, Vector3(1.2, 3.0, 0.4), false)
		(g.process_material as ParticleProcessMaterial).emission_sphere_radius = 2.2
		g.local_coords = true
		g.emitting = false
		add_child(g)
		_blazes.append(g)
		_blaze_left.append(0.0)
	var brick := BoxMesh.new()
	brick.size = Vector3(1.0, 0.7, 1.4)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.26, 0.245, 0.23)
	stone.roughness = 1.0
	brick.material = stone
	for i in 5:
		var g := Wreck.puffs(44, 3.4, [[0.0, Color.WHITE], [1.0, Color.WHITE]], 0.0, 1.0, 0.8, Vector2(9, 34), 62.0, Vector3(0, -17, 0), true, true)
		g.draw_pass_1 = brick
		(g.process_material as ParticleProcessMaterial).particle_flag_rotate_y = true
		(g.process_material as ParticleProcessMaterial).angular_velocity_min = -260.0
		(g.process_material as ParticleProcessMaterial).angular_velocity_max = 260.0
		(g.process_material as ParticleProcessMaterial).emission_sphere_radius = 5.0
		g.local_coords = true
		g.emitting = false
		add_child(g)
		_rubble.append(g)
	for i in 5:
		var g := Wreck.puffs(40, 0.9, SOOT, 5.0, 1.6, 4.6, Vector2(26, 40), 8.0, Vector3.ZERO, false)
		g.local_coords = true
		g.emitting = false
		add_child(g)
		_pyres.append(g)
	for i in 5:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.62, 0.28)
		l.visible = false
		add_child(l)
		_lights.append(l)
	var m := MeshInstance3D.new()
	m.mesh = _mesh
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3(-9000, -9000, -9000), Vector3(18000, 18000, 18000))
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/war/ribbon.gdshader")
	mat.render_priority = 10
	m.material_override = mat
	add_child(m)


func _pool(kind: String, count: int, make: Callable) -> void:
	_pools[kind] = []
	_next[kind] = 0
	for i in count:
		var n := Node3D.new()
		for p: GPUParticles3D in make.call():
			p.local_coords = true
			p.emitting = false
			n.add_child(p)
		n.visible = false
		add_child(n)
		_pools[kind].append(n)


## A few balls of fire that roll out, rise, and turn to smoke.
func fireball(at: Vector3, size: float, many: int, spread := 1.0, life := 2.6, rise := 5.0, dust := Color(0, 0, 0, 0)) -> void:
	for i in many:
		var k := _ball_n
		_ball_n = (_ball_n + 1) % _balls.size()
		var way := Vector3(randfn(0, 1), randfn(0.2, 0.8), randfn(0, 1)).normalized() if i > 0 else Vector3.ZERO
		_ball[k] = [0.0, life * randf_range(0.75, 1.15), size * (1.0 if i == 0 else randf_range(0.45, 0.8)), way * size * spread * 1.1 + Vector3.UP * rise, 0.0 if i == 0 else randf_range(0.0, 0.16)]
		_balls[k].position = at + way * size * 0.35 * spread
		_balls[k].rotation = Vector3(randf(), randf(), randf()) * TAU
		_balls[k].visible = false
		_balls[k].set_instance_shader_parameter(&"dust", dust)
		_balls[k].set_instance_shader_parameter(&"heat_of", 1.0 - dust.a)


## Blocks thrown out of a building.
func rubble(at: Vector3, size: float) -> void:
	var g := _rubble[_rubble_n]
	_rubble_n = (_rubble_n + 1) % _rubble.size()
	g.position = at
	g.scale = Vector3.ONE * size
	g.restart()


## A fire that keeps burning on the ground.
func blaze(at: Vector3, secs: float, size := 1.0) -> void:
	var k := 0
	for i in _blazes.size(): if _blaze_left[i] < _blaze_left[k]: k = i
	_blaze_left[k] = secs
	_blazes[k].position = at
	_blazes[k].scale = Vector3.ONE * size
	_blazes[k].restart()
	_blazes[k].emitting = true


## Fire streaming off planes on their way down: call every frame with where they are.
func pyres(list: Array) -> void: # [place, way it flies, size]
	for i in _pyres.size():
		var g := _pyres[i]
		g.emitting = i < list.size()
		if i >= list.size(): continue
		var up: Vector3 = -(list[i][1] as Vector3)
		var side := up.cross(Vector3(0.3, 0.2, 0.9)).normalized()
		g.transform = Transform3D(Basis(side, up, side.cross(up)).scaled(Vector3.ONE * float(list[i][2])), list[i][0])


func boom(kind: String, at: Vector3, size := 1.0, turn := 0.0) -> void:
	match kind:
		"air": fireball(at, 13.0 * size, 5)
		"ground": fireball(at + Vector3.UP * 2.0 * size, 11.0 * size, 5, 0.9, 3.0, 9.0)
		"huge": fireball(at, 85.0 * size, 4, 1.0, 4.5, 8.0)
		"pop": fireball(at, 6.0 * size, 2, 1.0, 1.3)
	if kind == "ground" and burns.size() < 24: burns.append([at, size])
	if kind in ["air", "ground", "huge", "pop"]:
		var hard: float = size * {"huge": 6.0, "pop": 0.3}.get(kind, 1.0)
		shake = maxf(shake, minf(hard * 90.0 / maxf(at.distance_to(ear), 25.0), 1.6))
		bangs.append([at, minf(hard, 4.0)])
	if not _pools.has(kind):
		heard.append([kind, at, size])
		return
	var pool: Array = _pools[kind]
	var n: Node3D = pool[_next[kind]]
	_next[kind] = (_next[kind] + 1) % pool.size()
	n.position = at
	n.scale = Vector3.ONE * size
	n.rotation = Vector3(0, turn, 0)
	n.visible = true
	var longest := 0.0
	for p: GPUParticles3D in n.get_children():
		p.restart()
		longest = maxf(longest, p.lifetime)
	_live = _live.filter(func(x: Array) -> bool: return x[0] != n)
	_live.append([n, longest * 1.15])
	if kind in ["air", "ground", "flak", "huge"]:
		var l := _lights[_light_n]
		_light_n = (_light_n + 1) % _lights.size()
		l.position = at + Vector3.UP * 3.0
		l.omni_range = 90.0 * size if kind != "huge" else 700.0
		l.light_energy = {"flak": 6.0, "huge": 60.0}.get(kind, 22.0)
		l.visible = true
	heard.append([kind, at, size])


func trail(width: float, life: float, color: Color, hot := 0.0, grow := 3.0) -> Trail:
	var t := Trail.new()
	t.width = width
	t.life = life
	t.color = color
	t.hot = hot
	t.grow = grow
	trails.append(t)
	return t


func feed(t: Trail, at: Vector3, dt: float) -> void:
	t.wait -= dt
	if t.pts.is_empty() or t.wait <= 0.0:
		t.wait = 0.05
		if not t.pts.is_empty(): t.far += at.distance_to(t.pts[-1][0])
		t.pts.append([at, 0.0, t.far])
	else: # the newest point rides along with whatever makes the smoke
		t.pts[-1][0] = at


func clear() -> void:
	trails.clear()
	for i in _balls.size():
		_balls[i].visible = false
		_ball[i] = []
	for i in _blazes.size():
		_blazes[i].emitting = false
		_blaze_left[i] = 0.0
	pyres([])
	for x in _live: x[0].visible = false
	_live.clear()


var ear := Vector3.ZERO

func update(dt: float, slide: Vector3, cam: Vector3) -> void:
	ear = cam
	for i in _balls.size():
		var b: Array = _ball[i]
		if b.is_empty(): continue
		var n := _balls[i]
		n.position -= slide
		if b[4] > 0.0:
			b[4] -= dt
			continue
		b[0] += dt / float(b[1])
		if b[0] >= 1.0:
			n.visible = false
			_ball[i] = []
			continue
		n.visible = true
		var k: float = b[0]
		n.position += (b[3] as Vector3) * dt * (0.25 + 1.3 * exp(-k * 7.0))
		n.scale = Vector3.ONE * float(b[2]) * (0.22 + 0.62 * (1.0 - exp(-k * 13.0)) + 0.42 * k)
		n.set_instance_shader_parameter(&"age", k)
	for i in _blazes.size():
		if _blaze_left[i] <= 0.0: continue
		_blaze_left[i] -= dt
		_blazes[i].position -= slide
		if _blaze_left[i] <= 0.0: _blazes[i].emitting = false
	for g in _rubble: g.position -= slide
	for x in _live:
		x[0].position -= slide
		x[1] -= dt
		if x[1] <= 0.0: x[0].visible = false
	_live = _live.filter(func(x: Array) -> bool: return x[1] > 0.0)
	for l in _lights:
		if l.visible:
			l.position -= slide
			l.light_energy *= exp(-5.0 * dt)
			l.visible = l.light_energy > 0.1
	_mesh.clear_surfaces()
	var keep: Array[Trail] = []
	for t in trails:
		for p in t.pts:
			p[0] -= slide
			p[1] += dt
		while not t.pts.is_empty() and t.pts[0][1] > t.life:
			t.pts.pop_front()
		if t.on or t.pts.size() > 1: keep.append(t)
		var n := t.pts.size()
		if n < 3: continue
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for i in n:
			var p: Array = t.pts[i]
			var at: Vector3 = p[0]
			var way: Vector3 = (t.pts[mini(i + 1, n - 1)][0] - t.pts[maxi(i - 1, 0)][0])
			var side := way.cross(at - cam)
			var len2 := side.length()
			side = side / len2 if len2 > 1e-4 else Vector3.UP
			var k: float = p[1] / t.life
			var wide := t.width * (1.0 + k * t.grow)
			var c := t.color
			c.a *= (1.0 - k) * (1.0 - k) * clampf(i * 0.34, 0.0, 1.0)
			var heat := t.hot * clampf(1.0 - p[1] * 6.0, 0.0, 1.0) if t.on else 0.0
			for s: float in [0.0, 1.0]:
				_mesh.surface_set_color(c)
				_mesh.surface_set_uv(Vector2(p[2], s))
				_mesh.surface_set_uv2(Vector2(heat, 0))
				_mesh.surface_add_vertex(at + side * wide * (s - 0.5))
		_mesh.surface_end()
	trails = keep
