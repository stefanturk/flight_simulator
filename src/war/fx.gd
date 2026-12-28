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

const SOOT := [[0.0, Color(0.07, 0.06, 0.055, 0.9)], [0.3, Color(0.09, 0.085, 0.08, 0.8)], [0.6, Color(0.16, 0.155, 0.15, 0.45)], [1.0, Color(0.24, 0.24, 0.24, 0)]]
const SPARK := [[0.0, Color(1, 0.75, 0.4, 1)], [1.0, Color(1, 0.25, 0.03, 0)]]
const FOAM := [[0.0, Color(0.9, 0.95, 1, 0.8)], [1.0, Color(1, 1, 1, 0)]]
const DUST := [[0.0, Color(0.30, 0.25, 0.18, 0.7)], [1.0, Color(0.36, 0.32, 0.26, 0)]]


func _ready() -> void:
	_pool("air", 6, func() -> Array: return [
		Wreck.puffs(26, 2.4, SOOT, 2.8, 3.0, 13.0, Vector2(3, 15), 180.0, Vector3(0, 2, 0), true),
		Wreck.puffs(46, 1.2, SPARK, 6.0, 0.18, 0.04, Vector2(18, 70), 180.0, Vector3(0, -10, 0), true, true)])
	_pool("ground", 5, func() -> Array: return [
		Wreck.puffs(34, 3.4, SOOT, 2.6, 3.5, 18.0, Vector2(4, 22), 75.0, Vector3(0, 5, 0), true),
		Wreck.puffs(60, 1.4, SPARK, 6.0, 0.18, 0.04, Vector2(18, 62), 80.0, Vector3(0, -14, 0), true, true),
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


func boom(kind: String, at: Vector3, size := 1.0, turn := 0.0) -> void:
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
	for x in _live: x[0].visible = false
	_live.clear()


func update(dt: float, slide: Vector3, cam: Vector3) -> void:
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
