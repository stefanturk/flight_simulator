class_name SeaLife
extends Node3D
## Everything that swims or drifts near a diving ship. Costs nothing while you are in the air.

var frame: PlanetFrame
var _parts := [] # [node, material, box]


func _ready() -> void:
	_add("PLANKTON", _speck(), 900, Vector3(90, 60, 90), 0.16, 5.0, 2.6, Color(0.25, 0.9, 0.8), Color(0.45, 0.6, 1.0))
	_add("FISH", _fish(), 18 * 55, Vector3(320, 100, 320), 2.1, 20.0, 1.3, Color(0.1, 0.75, 1.0), Color(1.0, 0.45, 0.1))
	_add("JELLY", _jelly(), 70, Vector3(300, 120, 300), 3.4, 12.0, 2.2, Color(0.15, 0.6, 1.0), Color(0.95, 0.2, 0.75))
	_add("WHALE", _whale(), 5, Vector3(900, 260, 900), 62.0, 46.0, 1.6, Color(0.1, 0.9, 0.85), Color(0.35, 0.5, 1.0))


func _add(kind: String, mesh: Mesh, count: int, box: Vector3, size: float, shy: float, glow: float, a: Color, b: Color) -> void:
	var sh := Shader.new()
	var clear := kind in ["JELLY", "PLANKTON"]
	sh.code = (load("res://src/sea/swimmers.gdshader") as Shader).code.replace("BLEND;", ("blend_mix, depth_draw_never;" if clear else "depth_draw_opaque;")).replace("shader_type spatial;", "shader_type spatial;\n#define %s" % kind)
	var m := ShaderMaterial.new()
	m.shader = sh
	m.render_priority = 5 if clear else 0
	for kv in [["box", box], ["size", size], ["shy", shy], ["glow", glow], ["glow_a", a], ["glow_b", b]]:
		m.set_shader_parameter(kv[0], kv[1])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(kind)
	for i in count:
		mm.set_instance_transform(i, Transform3D())
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), (i + rng.randf() * 0.9) / count))
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-1e4, -1e4, -1e4), Vector3(2e4, 2e4, 2e4))
	add_child(n)
	_parts.append([n, m, box])


func update(cam: Vector3, ship: Vector3, ground: float) -> void:
	visible = cam.y < 3.0
	if not visible:
		return
	for p in _parts:
		var m: ShaderMaterial = p[1]
		var box: Vector3 = p[2]
		m.set_shader_parameter(&"travel", Vector3(fposmod(frame.travel_x, box.x), 0, fposmod(frame.travel_z, box.z)))
		m.set_shader_parameter(&"cam_at", cam)
		m.set_shader_parameter(&"ship_at", ship)
		m.set_shader_parameter(&"floor_y", ground)


func _speck() -> Mesh:
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	return q


## A tapered body along z from -0.5 (nose) to 0.5 (tail). rings: [z, half width, half height, y]
static func _body(st: SurfaceTool, rings: Array, sides: int) -> void:
	for i in rings.size() - 1:
		for s in sides:
			var q := []
			for c in [[i, s], [i + 1, s], [i + 1, s + 1], [i, s + 1]]:
				var r: Array = rings[c[0]]
				var a: float = TAU * c[1] / sides
				q.append([Vector3(cos(a) * r[1], sin(a) * r[2] + r[3], r[0]), Vector3(cos(a) * r[2], sin(a) * r[1], 0).normalized()])
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[k][1])
				st.set_color(Color(0, 1, 0))
				st.add_vertex(q[k][0])


static func _fin(st: SurfaceTool, pts: Array, col: Color) -> void:
	var n: Vector3 = (pts[1] - pts[0]).cross(pts[2] - pts[0]).normalized()
	for i in range(1, pts.size() - 1):
		for p in [pts[0], pts[i], pts[i + 1]]:
			st.set_normal(n)
			st.set_color(Color(col.r if p != pts[0] else 0.0, 1, col.b if p != pts[0] else 0.0))
			st.add_vertex(p)


func _fish() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_body(st, [[-0.5, 0.005, 0.01, 0.0], [-0.36, 0.05, 0.09, 0.0], [-0.12, 0.075, 0.15, 0.0], [0.12, 0.055, 0.11, 0.0], [0.34, 0.015, 0.03, 0.0]], 8)
	_fin(st, [Vector3(0, 0, 0.31), Vector3(0, 0.17, 0.5), Vector3(0, 0.0, 0.42), Vector3(0, -0.17, 0.5)], Color(1, 1, 0))
	_fin(st, [Vector3(0, 0.12, -0.12), Vector3(0, 0.25, 0.08), Vector3(0, 0.09, 0.16)], Color(0.6, 1, 0))
	st.index()
	return st.commit()


func _whale() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_body(st, [[-0.5, 0.012, 0.012, -0.01], [-0.46, 0.055, 0.045, -0.008], [-0.38, 0.088, 0.075, -0.005], [-0.26, 0.108, 0.098, 0.0], [-0.12, 0.112, 0.104, 0.0], [0.02, 0.098, 0.092, 0.004], [0.16, 0.070, 0.068, 0.008], [0.28, 0.042, 0.045, 0.01], [0.38, 0.020, 0.026, 0.01], [0.45, 0.008, 0.012, 0.01]], 22)
	for s: float in [-1.0, 1.0]:
		_fin(st, [Vector3(s * 0.085, -0.045, -0.20), Vector3(s * 0.20, -0.075, -0.13), Vector3(s * 0.33, -0.10, -0.01), Vector3(s * 0.30, -0.10, 0.02), Vector3(s * 0.17, -0.075, -0.06), Vector3(s * 0.08, -0.05, -0.10)], Color(0.2, 1, 1))
		_fin(st, [Vector3(0, 0.01, 0.40), Vector3(s * 0.08, 0.012, 0.45), Vector3(s * 0.17, 0.014, 0.52), Vector3(s * 0.09, 0.012, 0.50), Vector3(0, 0.01, 0.485)], Color(0.2, 1, 0))
	_fin(st, [Vector3(0, 0.07, 0.10), Vector3(0, 0.12, 0.17), Vector3(0, 0.05, 0.20)], Color(0.2, 1, 0))
	st.index()
	return st.commit()


func _jelly() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [[0.02, 0.62], [0.22, 0.58], [0.38, 0.45], [0.48, 0.26], [0.52, 0.08], [0.46, 0.0]]
	for i in prof.size() - 1:
		for s in 20:
			var q := []
			for c in [[i, s], [i + 1, s], [i + 1, s + 1], [i, s + 1]]:
				var a: float = TAU * c[1] / 20.0
				var r: Array = prof[c[0]]
				var p := Vector3(cos(a) * r[0], r[1], sin(a) * r[0])
				q.append([p, Vector3(p.x, maxf(r[1] - 0.05, 0.02) * 0.9, p.z).normalized()])
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[k][1])
				st.add_vertex(q[k][0])
	for t in 11:
		var a := TAU * t / 11.0
		var inner := t % 3 == 0
		var r := 0.12 if inner else 0.42
		var long := 1.9 if inner else 1.3 + 0.5 * sin(t * 5.0)
		var wide := 0.075 if inner else 0.016
		var side := Vector3(-sin(a), 0, cos(a)) * wide
		for k in 9:
			var y0 := -0.06 - long * k / 9.0
			var y1 := -0.06 - long * (k + 1) / 9.0
			var w0 := 1.0 - k / 10.0
			var w1 := 1.0 - (k + 1) / 10.0
			var c0 := Vector3(cos(a) * r, y0, sin(a) * r)
			var c1 := Vector3(cos(a) * r, y1, sin(a) * r)
			for p: Vector3 in [c0 - side * w0, c1 - side * w1, c1 + side * w1, c0 - side * w0, c1 + side * w1, c0 + side * w0]:
				st.set_normal(Vector3(cos(a), 0, sin(a)))
				st.add_vertex(p)
	st.index()
	return st.commit()
