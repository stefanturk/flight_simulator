class_name StarMap
extends SubViewport
## The galaxy, in three dimensions. The arrow keys fly you round it, W and S move closer and away, and a click picks a world.
## The words on top are drawn by hud.gd, which asks where on the screen each world is.

const ARMS := 3
const DUST := 5200
const GAS := 420

var cam := Camera3D.new()
var turn := 0.0
var tilt := 0.62
var _looked := -1
var _swing := Vector2.ZERO # still to turn
var far := 1.15
var at := Vector3.ZERO # what you look at
var pick := 0
var _far_to := 1.15
var _orbs: Array[MeshInstance3D] = []
var _halos: Array[MeshInstance3D] = []
var _lanes := MeshInstance3D.new()
var _mark := MeshInstance3D.new()
var _here := MeshInstance3D.new()
var _t := 0.0


static func size_of(s: Galaxy.Star) -> float:
	return 0.011 + 0.017 * sqrt(s.radius / 100000.0)


func _init() -> void:
	own_world_3d = true
	transparent_bg = false
	msaa_3d = Viewport.MSAA_4X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.0025, 0.0035, 0.009)
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 1.1
	env.environment = e
	add_child(env)
	cam.near = 0.01
	cam.far = 40.0
	cam.fov = 50.0
	add_child(cam)
	_dust()
	for s in Galaxy.stars: _orb(s)
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	lm.vertex_color_use_as_albedo = true
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_lanes.material_override = lm
	add_child(_lanes)
	for x: Array in [[_mark, Color(1.6, 1.6, 1.7)], [_here, Color(0.5, 2.2, 1.4)]]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.93
		ring.outer_radius = 1.0
		ring.rings = 64
		ring.ring_segments = 6
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = x[1]
		(x[0] as MeshInstance3D).mesh = ring
		(x[0] as MeshInstance3D).material_override = m
		add_child(x[0])


static func _quad() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/dust.gdshader")
	q.material = m
	return q


func _dust() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _quad()
	mm.instance_count = DUST + GAS + 900 + 40
	var count := [0] # shared with put()
	var put := func(p: Vector3, size: float, c: Color) -> void:
		mm.set_instance_transform(count[0], Transform3D(Basis.from_scale(Vector3.ONE * size), p))
		mm.set_instance_color(count[0], c)
		count[0] += 1
	for i in DUST + GAS:
		var gas := i >= DUST
		var r := pow(rng.randf(), 0.62) * 1.35 + 0.02
		var arm := rng.randi() % ARMS
		var off := (rng.randfn(0.0, 0.26) if not gas else rng.randfn(0.0, 0.14)) * (0.6 + 0.5 / (r + 0.35))
		var a := TAU * arm / ARMS + 2.9 * log(r + 0.12) + 0.35 + off
		if not gas and rng.randf() < 0.22: a = rng.randf() * TAU
		var p := Vector3(cos(a) * r, rng.randfn(0.0, 0.035) * (1.0 + 2.2 * exp(-r * 5.0)), -sin(a) * r)
		var warm := exp(-r * 3.2)
		var c := Color(0.55, 0.70, 1.0).lerp(Color(1.0, 0.72, 0.42), clampf(warm * 1.5 + rng.randf() * 0.25, 0.0, 1.0))
		if gas:
			c = c.lerp(Color(0.9, 0.30, 0.55) if rng.randf() < 0.3 else Color(0.25, 0.35, 0.95), 0.55 * (1.0 - warm))
			put.call(p, rng.randf_range(0.16, 0.42), Color(c, rng.randf_range(0.018, 0.045)))
		else: put.call(p, rng.randf_range(0.0035, 0.009) * (2.0 if rng.randf() < 0.04 else 1.0), Color(c, rng.randf_range(0.2, 0.85)))
	for i in 900: # far beyond it all
		var d := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		put.call(d * 16.0, rng.randf_range(0.03, 0.09), Color(0.8, 0.88, 1.0, rng.randf_range(0.15, 0.8)))
	for i in 40: # the core
		var k := i / 39.0
		put.call(Vector3(rng.randfn(), rng.randfn() * 0.6, rng.randfn()) * 0.045, lerpf(0.55, 0.06, k), Color(1.0, 0.70 + 0.2 * k, 0.40 + 0.4 * k, lerpf(0.022, 0.24, k)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.custom_aabb = AABB(Vector3.ONE * -20.0, Vector3.ONE * 40.0)
	add_child(mi)


func _orb(s: Galaxy.Star) -> void:
	var ball := SphereMesh.new()
	ball.radial_segments = 48
	ball.rings = 24
	ball.radius = 1.0
	ball.height = 2.0
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/orb.gdshader")
	var f := s.soft_flora()
	m.set_shader_parameter(&"land", Color(0.20 * f.x, 0.30 * f.y, 0.12 * f.z))
	m.set_shader_parameter(&"rock", Color(0.42 * s.rock.x, 0.37 * s.rock.y, 0.31 * s.rock.z))
	m.set_shader_parameter(&"sea", Color(clampf(0.16 - s.sea.x * 0.5, 0.01, 0.2), clampf(0.24 - s.sea.y * 1.6, 0.05, 0.3), clampf(0.38 - s.sea.z * 3.0, 0.08, 0.45)))
	var a := s.air / maxf(s.air.x, maxf(s.air.y, s.air.z))
	m.set_shader_parameter(&"air", Color(0.35, 0.55, 1.0) if s.air == Vector3.ONE else Color(a.x, a.y, a.z))
	m.set_shader_parameter(&"level", 0.47 - s.sea_bias * 0.45)
	m.set_shader_parameter(&"cloudy", s.clouds)
	m.set_shader_parameter(&"lights", 1.6 if s.number == Metro.STAR else 0.25 + 0.3 * s.city)
	m.set_shader_parameter(&"seed", s.number * 1.37)
	var n := MeshInstance3D.new()
	n.mesh = ball
	n.material_override = m
	n.position = s.pos
	n.scale = Vector3.ONE * size_of(s)
	add_child(n)
	_orbs.append(n)
	if s.halo:
		var t := TorusMesh.new()
		t.inner_radius = 1.55
		t.outer_radius = 1.68
		t.ring_segments = 6
		var gold := StandardMaterial3D.new()
		gold.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		gold.albedo_color = Color(0.8, 0.72, 0.55)
		t.material = gold
		var r := MeshInstance3D.new()
		r.mesh = t
		r.rotation = Vector3(0.5, 0, 0.35)
		n.add_child(r)
	var glow := MeshInstance3D.new() # a haze in the colour of whoever owns it
	glow.mesh = _quad()
	glow.position = s.pos
	add_child(glow)
	_halos.append(glow)


## Call when the map opens, and when something on it has changed.
func refresh() -> void:
	for s in Galaxy.stars:
		var there := not s.links.is_empty()
		var open := Routes.is_open(s.number)
		_orbs[s.number].visible = there
		_halos[s.number].visible = there
		(_orbs[s.number].material_override as ShaderMaterial).set_shader_parameter(&"shut", 0.0 if open else (0.8 if Routes.known(s.number) else 1.0))
		_orbs[s.number].scale = Vector3.ONE * size_of(s) * (1.0 if Routes.known(s.number) else 0.55)
		var c := Powers.color(Powers.owner(s.number))
		if not open: c = Color(0.4, 0.5, 0.7)
		_tint(_halos[s.number], Color(c, 0.30 if open else 0.06), size_of(s) * 5.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s in Galaxy.stars:
		for n in s.links:
			if n < s.number: continue
			var o := Galaxy.stars[n]
			var a := Routes.is_open(s.number)
			var b := Routes.is_open(o.number)
			if not a and not b and not (Routes.known(s.number) and Routes.known(o.number)): continue
			var c := Color(0.5, 0.75, 1.0, 0.34) if a and b else Color(0.6, 0.6, 0.75, 0.07)
			if Galaxy.here in [s.number, n]: c = Color(0.45, 1.0, 0.8, 0.85) if a and b else Color(1.0, 0.7, 0.35, 0.28)
			_lane(st, s.pos, o.pos, c, 0.0016 if a and b else 0.0010)
	for w: Dictionary in Powers.wars:
		for n: int in Galaxy.stars[w.star].links:
			if Powers.owner(n) == w.by:
				_lane(st, Galaxy.stars[n].pos, Galaxy.stars[w.star].pos, Color(Powers.color(w.by), 0.8), 0.0022)
				break
	_lanes.mesh = st.commit()


static func _lane(st: SurfaceTool, a: Vector3, b: Vector3, c: Color, wide: float) -> void:
	var way := (b - a).normalized()
	a += way * 0.036
	b -= way * 0.036
	var x := way.cross(Vector3.UP).normalized() * wide
	var y := way.cross(x).normalized() * wide
	st.set_color(c)
	for q: Array in [[x, y], [y, -x], [-x, -y], [-y, x]]:
		for p: Vector3 in [a + q[0], b + q[0], b + q[1], a + q[0], b + q[1], a + q[1]]: st.add_vertex(p)


static func _tint(n: MeshInstance3D, c: Color, size: float) -> void:
	n.scale = Vector3.ONE * size
	var m := (n.mesh as QuadMesh)
	var st := SurfaceTool.new()
	if n.has_meta(&"c") and n.get_meta(&"c") == c: return
	n.set_meta(&"c", c)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(c)
	for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_uv(q)
		st.add_vertex(Vector3(q.x - 0.5, q.y - 0.5, 0))
	var mat: Material = m.material if m else (n.mesh as ArrayMesh).surface_get_material(0)
	st.set_material(mat)
	n.mesh = st.commit()


func open(star: int) -> void:
	pick = star
	refresh()
	at = Galaxy.stars[star].pos * 0.8
	var p := Galaxy.stars[star].pos
	turn = atan2(p.x, p.z) + 0.35 # from outside, with the core behind it
	tilt = 0.50
	far = 2.4 # and it glides in
	_far_to = 0.86
	_looked = -1
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	step(0.0)


func shut() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED


## How far to swing round, so that no other world stands in front of the one you picked.
func _clear_view() -> Vector2:
	var p := Galaxy.stars[pick].pos
	var mid := p.lerp(Vector3.ZERO, smoothstep(0.4, 2.2, _far_to))
	var best := 1e9
	var out := Vector2.ZERO
	for a: float in [0.0, 0.15, -0.15, 0.3, -0.3, 0.5, -0.5, 0.8, -0.8, 1.2, -1.2]:
		for b: float in [0.0, 0.2, -0.2, 0.4]:
			var t := clampf(tilt + b, -1.35, 1.45)
			var from := mid + (Basis(Vector3.UP, turn + a) * Basis(Vector3.RIGHT, -t)).z * _far_to
			var cost := absf(a) + absf(b) * 1.2
			for s in Galaxy.stars:
				if s.number == pick or s.links.is_empty(): continue
				var near := Geometry3D.get_closest_point_to_segment(s.pos, from, p)
				var room := size_of(s) * 1.25 + size_of(Galaxy.stars[pick]) * clampf(from.distance_to(s.pos) / maxf(from.distance_to(p), 0.01), 0.0, 1.0)
				if near.distance_to(s.pos) < room and from.distance_to(s.pos) < from.distance_to(p): cost += 5.0
			if cost < best - 0.001:
				best = cost
				out = Vector2(a, t - tilt)
	return out


## go: how the arrow keys are held; near: W and S, or the wheel.
func step(dt: float, go := Vector2.ZERO, near := 0.0) -> void:
	_t += dt
	turn += go.x * 1.5 * dt
	tilt = clampf(tilt + go.y * 1.1 * dt, -1.35, 1.45)
	_far_to = clampf(_far_to * exp(near * dt * 1.6), 0.16, 2.8)
	var k := 1.0 - exp(-5.0 * dt)
	if pick != _looked:
		_looked = pick
		_swing = _clear_view()
	if go != Vector2.ZERO: _swing = Vector2.ZERO
	turn += _swing.x * k
	tilt += _swing.y * k
	_swing *= 1.0 - k
	far = lerpf(far, _far_to, k)
	at = at.lerp(Galaxy.stars[pick].pos.lerp(Vector3.ZERO, smoothstep(0.4, 2.2, _far_to)), k)
	var b := Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, -tilt)
	cam.transform = Transform3D(b, at + b.z * far)
	cam.v_offset = -0.13 * far # the words are at the bottom
	for x: Array in [[_mark, pick, 1.9 + 0.08 * sin(_t * 4.0)], [_here, Galaxy.here, 1.5]]:
		var s := Galaxy.stars[x[1]]
		(x[0] as Node3D).transform = Transform3D((b * Basis(Vector3.RIGHT, PI / 2.0)).scaled_local(Vector3.ONE * size_of(s) * float(x[2])), s.pos)
	_mark.visible = pick != Galaxy.here


func zoom(by: float) -> void:
	_far_to = clampf(_far_to * by, 0.16, 2.8)


## Where a world is on a screen this big, and how large: [place, radius], or [] when it is behind you.
func spot(star: int, screen: Vector2) -> Array:
	var p := Galaxy.stars[star].pos
	if cam.is_position_behind(p): return []
	var c := cam.unproject_position(p) * screen / Vector2(size)
	var r := size_of(Galaxy.stars[star]) / maxf(cam.global_position.distance_to(p), 0.02) / tan(deg_to_rad(cam.fov * 0.5)) * screen.y * 0.5
	return [c, r]


## The world under the mouse, or -1.
func under(mouse: Vector2, screen: Vector2) -> int:
	var best := 1e9
	var out := -1
	for s in Galaxy.stars:
		if s.links.is_empty(): continue
		var x := spot(s.number, screen)
		if x.is_empty(): continue
		var d := (x[0] as Vector2).distance_to(mouse)
		if d < maxf(float(x[1]) * 1.4, screen.y * 0.028) and d < best:
			best = d
			out = s.number
	return out


## The next world that way on the screen: A and D.
func beside(way: float, screen: Vector2) -> int:
	var row := []
	for s in Galaxy.stars:
		if s.links.is_empty() or not Routes.known(s.number): continue
		var p := cam.global_transform.affine_inverse() * s.pos
		row.append([p.x / maxf(absf(p.z), 0.05) if p.z < 0.0 else signf(p.x) * 99.0 + p.x, s.number])
	row.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] or a[0] == b[0] and a[1] < b[1])
	for i in row.size(): if row[i][1] == pick: return row[posmod(i + int(way), row.size())][1]
	return pick
