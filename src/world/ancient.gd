class_name Ancient
extends RefCounted
## Stone rings for the old gates and the Warden. A ring lies around the z axis.


static func stone(glow: Color, cell := 11.0, tint := Color(0.36, 0.35, 0.38)) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/ancient.gdshader")
	m.set_shader_parameter(&"rock", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
	m.set_shader_parameter(&"bumps", load("res://assets/textures/rock_face_03_nor_gl_2k.jpg"))
	m.set_shader_parameter(&"glow", glow)
	m.set_shader_parameter(&"stone", tint)
	m.set_shader_parameter(&"cell", cell)
	return m


## One curved block of a ring, with bevelled edges. r0, r1: inner and outer radius. deep: half its thickness.
static func block(st: SurfaceTool, r0: float, r1: float, deep: float, a0: float, a1: float, shade: float, steps := 6) -> void:
	var e := minf(r1 - r0, deep * 2.0) * 0.13
	# corners of the cross-section: [radius, z], going round
	var c := [[r0 + e, -deep], [r1 - e, -deep], [r1, -deep + e], [r1, deep - e], [r1 - e, deep], [r0 + e, deep], [r0, deep - e], [r0, -deep + e]]
	var writes := [1.0, 0.0, 1.0, 0.0, 1.0, 0.0, 1.0, 0.0]
	var put := func(p: Vector3, n: Vector3, uv: Vector2, w: float) -> void:
		st.set_color(Color(w, shade, 0))
		st.set_uv(uv)
		st.set_normal(n)
		st.set_tangent(Plane(n.cross(Vector3(0.2, 0.9, 0.4)).normalized(), 1.0))
		st.add_vertex(p)
	var at := func(i: int, a: float) -> Vector3: return Vector3(cos(a) * float(c[i][0]), sin(a) * float(c[i][0]), c[i][1])
	var mid := (r0 + r1) * 0.5
	for i in 8:
		var j := (i + 1) % 8
		var d := Vector2(float(c[j][0]) - float(c[i][0]), float(c[j][1]) - float(c[i][1]))
		var flat := Vector2(d.y, -d.x).normalized() # out of the section: radius, z
		if flat.dot(Vector2((float(c[i][0]) + float(c[j][0])) * 0.5 - mid, (float(c[i][1]) + float(c[j][1])) * 0.5)) < 0.0: flat = -flat
		for s in steps:
			var b0 := lerpf(a0, a1, float(s) / steps)
			var b1 := lerpf(a0, a1, float(s + 1) / steps)
			var q := [[i, b0], [i, b1], [j, b1], [j, b0]]
			var way := cos((b0 + b1) * 0.5) * flat.x
			var face := Vector3(way, sin((b0 + b1) * 0.5) * flat.x, flat.y)
			var turn: Vector3 = ((at.call(j, b1) as Vector3) - at.call(i, b0)).cross((at.call(i, b1) as Vector3) - at.call(i, b0))
			for k: int in ([0, 1, 2, 0, 2, 3] if turn.dot(face) > 0.0 else [0, 2, 1, 0, 3, 2]):
				var a: float = q[k][1]
				var n := Vector3(cos(a) * flat.x, sin(a) * flat.x, flat.y)
				put.call(at.call(q[k][0], a), n, Vector2(a * mid, 0.0 if q[k][0] == i else d.length()), writes[i])
	for end in 2: # the broken ends
		var a := a0 if end == 0 else a1
		var n := Vector3(sin(a), -cos(a), 0) * (1.0 if end == 0 else -1.0)
		for i in range(1, 7):
			var t := [at.call(0, a), at.call(i, a), at.call(i + 1, a)]
			var turn: Vector3 = ((t[2] as Vector3) - t[0]).cross((t[1] as Vector3) - t[0])
			for k: int in ([0, 1, 2] if turn.dot(n) > 0.0 else [0, 2, 1]): put.call(t[k], n, Vector2.ZERO, 0.0)


## A bar of light along y. point: how thin the far end is, 0 for a needle.
static func beam(long: float, wide: float, glow: Color, point := 0.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.height = long
	c.top_radius = wide * point
	c.bottom_radius = wide
	c.cap_top = false
	c.cap_bottom = false
	c.radial_segments = 20
	c.rings = 1
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/beam.gdshader")
	m.set_shader_parameter(&"glow", glow)
	c.material = m
	var n := MeshInstance3D.new()
	n.mesh = c
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n
