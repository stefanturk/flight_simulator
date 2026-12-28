class_name SkyLife
extends Node3D
## Flocks of birds, and on some worlds giant rays that glide between the clouds. They mean no harm,
## and birds scatter when you come close.

class Group:
	var at := [0.0, 1.0, 0.0]
	var way := Vector3.FORWARD # planet space
	var turn := 0.0
	var speed := 15.0
	var above := 120.0
	var ground := NAN
	var height := 0.0
	var fright := 0.0
	var node: MultiMeshInstance3D
	var mat: ShaderMaterial
	var giant := false

const FAR := 3200.0
var frame: PlanetFrame
var groups: Array[Group] = []
var _rng := RandomNumberGenerator.new()
var _asked: Array[Group] = []


func setup(f: PlanetFrame, star: Galaxy.Star) -> void:
	frame = f
	_rng.seed = star.seed_ + 77
	var hue := Color.from_hsv(_rng.randf(), 0.35, 0.55)
	var bird := _bird()
	for i in 5: _add(bird, false, 26 + _rng.randi() % 20, hue if star.number > 0 else Color(0.13, 0.12, 0.12))
	if star.number == 0 or _rng.randf() < 0.55:
		var ray := _ray()
		for i in 2: _add(ray, true, 1 + _rng.randi() % 3, Color.from_hsv(_rng.randf(), 0.4, 0.28))


func _add(mesh: Mesh, giant: bool, count: int, color: Color) -> void:
	var g := Group.new()
	g.giant = giant
	g.speed = 24.0 if giant else _rng.randf_range(13.0, 19.0)
	g.above = _rng.randf_range(480.0, 900.0) if giant else _rng.randf_range(70.0, 260.0)
	g.mat = ShaderMaterial.new()
	g.mat.shader = load("res://src/world/wing.gdshader")
	g.mat.set_shader_parameter(&"back", color)
	g.mat.set_shader_parameter(&"belly", color.lerp(Color(0.85, 0.83, 0.8), 0.65))
	g.mat.set_shader_parameter(&"beat", 0.9 if giant else 9.0)
	g.mat.set_shader_parameter(&"lift", 26.0 if giant else 0.55)
	g.mat.set_shader_parameter(&"wander", 5.0 if giant else 1.3)
	g.mat.set_shader_parameter(&"glow", Color.from_hsv(_rng.randf(), 0.6, 1.0))
	g.mat.set_shader_parameter(&"glow_on", 0.5 if giant else 0.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	for i in count: # a loose arrow, the leader in front
		var row := (i + 1) / 2
		var s := -1.0 if i % 2 == 0 else 1.0
		var gap := 150.0 if giant else 3.6
		var p := Vector3(s * row * gap, 0, row * gap * 0.8) + Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.7, 0.7), _rng.randf_range(-1, 1)) * gap * 0.45
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * _rng.randf_range(0.75, 1.2)), p))
	g.node = MultiMeshInstance3D.new()
	g.node.multimesh = mm
	g.node.material_override = g.mat
	g.node.visible = false
	if not giant: g.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.node.custom_aabb = AABB(Vector3.ONE * -700.0, Vector3.ONE * 1400.0) if giant else AABB(Vector3.ONE * -160.0, Vector3.ONE * 320.0)
	add_child(g.node)
	groups.append(g)


## Somewhere ahead of you, not in plain sight right away.
func _place(g: Group, vel: Vector3, first: bool) -> void:
	var a := _rng.randf_range(-1.1, 1.1) + atan2(-vel.x, -vel.z)
	var d := _rng.randf_range(350.0 if first else 1700.0, 2600.0)
	var b := frame.basis().transposed()
	var up := (Vector3(-sin(a) * d, frame.radius, -cos(a) * d)).normalized()
	var p := b * up
	g.at = [p.x, p.y, p.z]
	g.way = (b * Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))).slide(p).normalized()
	g.turn = _rng.randf_range(-0.05, 0.05)
	g.ground = NAN
	g.fright = 0.0
	g.node.visible = false


func wanted_probes(most: int) -> Array[Vector3]:
	_asked.clear()
	var out: Array[Vector3] = []
	for g in groups:
		if out.size() >= most: break
		out.append((Vector3(g.at[0], g.at[1], g.at[2]) + g.way * 60.0 / frame.radius).normalized())
		_asked.append(g)
	return out


func got_probes(p: PackedFloat32Array, from: int) -> void:
	for i in _asked.size():
		if from + i >= p.size(): return
		var g := _asked[i]
		var h := maxf(p[from + i], 0.0)
		if is_nan(g.ground): g.height = h + g.above
		g.ground = h


func update(dt: float, player: Player) -> void:
	var b := frame.basis()
	var me := Vector3(0, player.flight.altitude, 0)
	for g in groups:
		var up := Vector3(g.at[0], g.at[1], g.at[2])
		g.way = g.way.rotated(up, g.turn * dt).slide(up).normalized()
		for i in 3: g.at[i] += float(g.way[i]) * g.speed * dt / frame.radius
		PlanetFrame._normalize(g.at)
		if not is_nan(g.ground): g.height = lerpf(g.height, g.ground + g.above, 1.0 - exp(-0.35 * dt))
		var r := frame.radius + g.height
		var p := frame.to_world(g.at[0] * r, g.at[1] * r, g.at[2] * r)
		var far := Vector2(p.x, p.z).length()
		if far > FAR * (1.6 if g.giant else 1.0) or g.at == [0.0, 1.0, 0.0] and is_nan(g.ground):
			_place(g, player.flight.vel, player.time < 1.0)
			continue
		g.node.visible = not is_nan(g.ground)
		g.node.transform = Transform3D(Basis.looking_at(b * g.way, b * up), p)
		if not g.giant:
			g.fright = move_toward(g.fright, 1.0 if p.distance_to(me) < 130.0 else 0.0, dt * (2.5 if p.distance_to(me) < 130.0 else 0.2))
			g.mat.set_shader_parameter(&"fright", g.fright * 2.5)


# ------------------------------------------------------------------ shapes

func _sheet(st: SurfaceTool, rows: Array) -> void: # rows of [points], neighbours joined; each point [position, color]
	for i in rows.size() - 1:
		for j in rows[i].size() - 1:
			var q := [rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]]
			var n: Vector3 = (q[2][0] - q[0][0]).cross(q[1][0] - q[3][0]).normalized()
			if n.y < 0.0: n = -n
			for k: int in ([0, 1, 2, 0, 2, 3] if (q[1][0] - q[0][0]).cross(q[2][0] - q[0][0]).y < 0.0 else [0, 2, 1, 0, 3, 2]):
				st.set_normal(n)
				st.set_color(q[k][1])
				st.add_vertex(q[k][0])


func _bird() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# wing outline from the body out: [how far, front, back]
	var wing := [[0.0, -0.34, 0.26], [0.30, -0.36, 0.14], [0.62, -0.26, 0.12], [1.0, 0.02, 0.10]]
	for s: float in [-1.0, 1.0]:
		var rows := []
		for w: Array in wing: rows.append([[Vector3(s * w[0], 0.03, w[1]), Color(w[0], 0, 0)], [Vector3(s * w[0], 0.0, w[2]), Color(w[0], 0, 0)]])
		_sheet(st, rows)
	_sheet(st, [[[Vector3(-0.07, 0.02, -0.40), Color.BLACK], [Vector3(-0.09, 0.0, 0.25), Color.BLACK], [Vector3(-0.17, 0, 0.62), Color.BLACK]], [[Vector3(0, 0.10, -0.56), Color.BLACK], [Vector3(0, 0.12, 0.2), Color.BLACK], [Vector3(0, 0.02, 0.55), Color.BLACK]], [[Vector3(0.07, 0.02, -0.40), Color.BLACK], [Vector3(0.09, 0.0, 0.25), Color.BLACK], [Vector3(0.17, 0, 0.62), Color.BLACK]]])
	return st.commit()


func _ray() -> Mesh: # about 130 m from tip to tip
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := []
	for i in 29:
		var x := (i / 28.0) * 2.0 - 1.0
		var u := absf(x)
		var front := -34.0 * (1.0 - pow(u, 1.7)) + 8.0 * u - (6.0 if u < 0.16 and u > 0.05 else 0.0)
		var rear := 30.0 * pow(1.0 - u, 0.85) + 11.0 * u
		var row := []
		for j in 11:
			var f := j / 10.0
			row.append([Vector3(x * 65.0, sin(PI * pow(f, 0.7)) * 9.0 * pow(1.0 - u, 1.6), lerpf(front, rear, f)), Color(u, 0, 0)])
		rows.append(row)
	_sheet(st, rows)
	var tail := []
	for i in 13:
		var f := i / 12.0
		tail.append([[Vector3(-2.2 * (1.0 - f) - 0.15, 0, 28.0 + f * 85.0), Color(0, f, 0)], [Vector3(2.2 * (1.0 - f) + 0.15, 0, 28.0 + f * 85.0), Color(0, f, 0)]])
	_sheet(st, tail)
	st.index()
	return st.commit()
