class_name Builder
extends RefCounted
## Makes buildings from a seed. Each world has its own style: number of sides, curve, twist, and color.

var rng := RandomNumberGenerator.new()
var sides := 8
var twist := 0.0
var belly := 0.0
var wall := Color(0.5, 0.48, 0.45)
var trim := Color(0.1, 0.7, 0.8)
var material := ShaderMaterial.new()


func _init(world_seed: int, p_trim: Color) -> void:
	rng.seed = world_seed * 7 + 3
	sides = [4, 6, 8, 20, 3, 5][rng.randi() % 6]
	twist = rng.randf_range(-1.6, 1.6) if rng.randf() < 0.55 else 0.0
	belly = rng.randf_range(-0.35, 0.5)
	wall = Color.from_hsv(rng.randf_range(0.02, 0.15) if rng.randf() < 0.7 else rng.randf(), rng.randf_range(0.05, 0.3), rng.randf_range(0.38, 0.62))
	trim = p_trim
	material.shader = load("res://src/world/building.gdshader")
	material.set_shader_parameter(&"wall", wall)
	material.set_shader_parameter(&"trim", trim)


## One solid of revolution. rings: [height, radius, windows 0/1, glow 0/1]
func lathe(rings: Array, n: int, turn := 0.0, squash := 1.0, at := Vector3.ZERO, st: SurfaceTool = null) -> SurfaceTool:
	if st == null:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top: float = maxf(rings[-1][0], 1.0)
	var point := func(k: int, i: int) -> Vector3:
		var h: float = rings[k][0]
		var a: float = TAU * i / n + turn * h / top
		return at + Vector3(cos(a) * rings[k][1], h, sin(a) * rings[k][1] * squash)
	for k in rings.size() - 1:
		for i in n:
			var p: Array[Vector3] = [point.call(k, i), point.call(k, i + 1), point.call(k + 1, i + 1), point.call(k + 1, i)]
			var nm := (p[2] - p[0]).cross(p[1] - p[3])
			if nm.length() < 1e-6: continue
			nm = nm.normalized()
			var mid := (p[0] + p[2]) * 0.5 - at
			if nm.dot(Vector3(mid.x, 0, mid.z)) < 0.0 and absf(nm.y) < 0.95: nm = -nm
			var w0: float = TAU * maxf(rings[k][1], rings[k + 1][1]) / n
			var c := Color(rings[k][2], rings[k][3], 0)
			for j: int in [0, 1, 2, 0, 2, 3]: # clockwise from outside, or you would see the inside of the far wall
				var smooth_n := nm
				if n >= 16: smooth_n = (Vector3(p[j].x - at.x, 0, (p[j].z - at.z) / squash).normalized() + Vector3(0, nm.y, 0)).normalized()
				st.set_normal(smooth_n)
				st.set_color(c)
				st.set_uv(Vector2((i + (1 if j in [1, 2] else 0)) * w0, p[j].y - at.y))
				st.add_vertex(p[j])
	return st


func _done(st: SurfaceTool) -> ArrayMesh:
	var m := st.commit()
	m.surface_set_material(0, material)
	return m


## A tall tower: [mesh, radius, height]
func tower() -> Array:
	var h := rng.randf_range(70.0, 190.0)
	var r := h * rng.randf_range(0.075, 0.13)
	var rings := [[-14.0, r * 1.15, 0, 0]]
	var steps := 9
	for i in steps:
		var f := i / float(steps - 1)
		var rr := r * (1.0 - 0.55 * f + belly * sin(f * PI) * 0.6)
		rings.append([h * 0.92 * f, rr, 1, 0])
		if i in [3, 6]: rings.append([h * 0.92 * f + 0.8, rr * 1.06, 0, 1]); rings.append([h * 0.92 * f + 2.2, rr * 1.06, 0, 0]); rings.append([h * 0.92 * f + 2.3, rr, 1, 0])
	rings.append([h * 0.92 + 1.0, r * 0.42, 0, 0])
	rings.append([h, 0.5, 0, 0])
	rings.append([h * 1.22, 0.12, 0, 0])
	return [_done(lathe(rings, sides, twist)), r * 1.1, h]


## A wide hall or dome.
func hall() -> Array:
	var r := rng.randf_range(20.0, 34.0)
	var h := r * rng.randf_range(0.55, 0.95)
	var rings := [[-14.0, r, 0, 0], [0.0, r, 1, 0], [h * 0.38, r * 1.0, 0, 1], [h * 0.38 + 0.9, r * 1.02, 0, 0]]
	for i in 7:
		var a := (i + 1) / 7.0 * PI * 0.5
		rings.append([h * 0.38 + 1.0 + h * 0.62 * sin(a), maxf(r * cos(a), 0.05), 0, 0])
	return [_done(lathe(rings, maxi(sides, 6) if sides < 16 else 28)), r, h]


## Low blocks joined together.
func block() -> Array:
	var st: SurfaceTool = null
	var most := 0.0
	for i in 4:
		var r := rng.randf_range(7.0, 13.0)
		var h := rng.randf_range(12.0, 36.0)
		most = maxf(most, h)
		st = lathe([[-14.0, r, 0, 0], [0.0, r, 1, 0], [h, r, 0, 1], [h + 0.6, r * 1.03, 0, 0], [h + 1.4, r * 1.03, 0, 0], [h + 1.5, 0.1, 0, 0]], 4, 0.0, 1.0, Vector3(rng.randf_range(-13, 13), 0, rng.randf_range(-13, 13)), st)
	return [_done(st), 24.0, most]


## What is left of a building: broken slabs in a heap, about 1 m across at size 1.
func heap() -> ArrayMesh:
	var st: SurfaceTool = null
	for i in 26:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.95
		var r := rng.randf_range(0.10, 0.30)
		var h := (1.0 - d * 0.75) * rng.randf_range(0.10, 0.42)
		st = lathe([[-0.2, r, 0, 0], [h, r * rng.randf_range(0.6, 1.0), 0, 0], [h + 0.02, 0.01, 0, 0]], rng.randi_range(3, 5), rng.randf_range(-0.5, 0.5), rng.randf_range(0.4, 1.0), Vector3(cos(a) * d, 0, sin(a) * d), st)
	return _done(st)


## A slim mast with floating-looking discs.
func mast() -> Array:
	var h := rng.randf_range(45.0, 80.0)
	var rings := [[-14.0, 3.0, 0, 0], [0.0, 2.2, 0, 0]]
	for i in 3:
		var y := h * (0.42 + i * 0.22)
		rings.append_array([[y, 1.3, 0, 0], [y + 0.6, 8.0 - i * 2.0, 1, 0], [y + 3.8, 8.6 - i * 2.0, 0, 1], [y + 4.6, 7.0 - i * 2.0, 0, 0], [y + 5.6, 1.2, 0, 0]])
	rings.append([h * 1.1, 0.15, 0, 0])
	return [_done(lathe(rings, 20)), 5.0, h]


## The landing strip, bent to follow the round ground.
func runway(length: float, wide: float, radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 24
	var strip := func(x0: float, x1: float, y: float, z0: float, z1: float, c: Color) -> void:
		var v := [Vector3(x0, y - z0 * z0 / (2.0 * radius), z0), Vector3(x1, y - z0 * z0 / (2.0 * radius), z0), Vector3(x1, y - z1 * z1 / (2.0 * radius), z1), Vector3(x0, y - z1 * z1 / (2.0 * radius), z1)]
		for j: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_color(c)
			st.set_uv(Vector2(v[j].x, v[j].z + 500.0))
			st.add_vertex(v[j])
	for i in n:
		var z0 := lerpf(-length, length, i / float(n)) * 0.5
		var z1 := lerpf(-length, length, (i + 1) / float(n)) * 0.5
		strip.call(-wide * 0.5, wide * 0.5, 0.22, z0, z1, Color(0, 0, 1))
		for s: float in [-1.0, 1.0]: strip.call(s * wide * 0.5 - 0.5, s * wide * 0.5 + 0.5, 0.32, z0, lerpf(z0, z1, 0.3), Color(0, 1, 0))
		if i % 2 == 0: strip.call(-0.45, 0.45, 0.27, z0, z1, Color(0, 0.35, 0))
	var m := st.commit()
	m.surface_set_material(0, material)
	return m
