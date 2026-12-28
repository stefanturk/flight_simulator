class_name ReefMeshes
extends RefCounted
## Four kinds of growth for the sea floor, each about 1 tall. Vertex red = glowing tip, green = exposed.


static func _tube(st: SurfaceTool, pts: Array, r0: float, r1: float, sides: int, tip_from: float) -> void:
	var n := pts.size() - 1
	for i in n:
		for s in sides:
			var q := []
			for c in [[i, s], [i + 1, s], [i + 1, s + 1], [i, s + 1]]:
				var f := float(c[0]) / n
				var dir: Vector3 = (pts[mini(c[0] + 1, n)] - pts[maxi(c[0] - 1, 0)]).normalized()
				var side := dir.cross(Vector3(0.2, 0.1, 1.0)).normalized()
				var a: float = TAU * c[1] / sides
				var o := side * cos(a) + dir.cross(side) * sin(a)
				q.append([pts[c[0]] + o * lerpf(r0, r1, f), o, Color(smoothstep(tip_from, 1.0, f), f, 0)])
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(q[k][1])
				st.set_color(q[k][2])
				st.add_vertex(q[k][0])


static func _open() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func kelp() -> Mesh:
	var st := _open()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for b in 7:
		var a := TAU * b / 7.0 + rng.randf()
		var foot := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.02, 0.11)
		var tall := rng.randf_range(0.6, 1.0)
		var side := Vector3(-sin(a), 0, cos(a))
		for k in 7:
			var f0 := k / 7.0
			var f1 := (k + 1) / 7.0
			var at := func(f: float) -> Vector3: return foot + Vector3(sin(f * 7.0 + b) * 0.02, f * tall, cos(f * 6.0 + b) * 0.02)
			var w := func(f: float) -> float: return 0.026 * sin(PI * clampf(f * 0.93 + 0.07, 0.0, 1.0)) + 0.004
			var c0: Vector3 = at.call(f0)
			var c1: Vector3 = at.call(f1)
			for p in [[c0 - side * w.call(f0), f0], [c1 - side * w.call(f1), f1], [c1 + side * w.call(f1), f1], [c0 - side * w.call(f0), f0], [c1 + side * w.call(f1), f1], [c0 + side * w.call(f0), f0]]:
				st.set_normal((Vector3(cos(a), 0.3, sin(a))).normalized())
				st.set_color(Color(smoothstep(0.75, 1.0, p[1]) * 0.7, p[1], 0))
				st.add_vertex(p[0])
	st.index() # shared corners are worked out once
	return st.commit()


static func branches() -> Mesh:
	var st := _open()
	var rng := RandomNumberGenerator.new()
	rng.seed = 8
	var grow := func(self_ref: Callable, from: Vector3, dir: Vector3, long: float, r: float, depth: int) -> void:
		var mid := from + dir * long * 0.5 + Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * long * 0.10
		var to := from + dir * long
		_tube(st, [from, mid, to] if depth == 3 else [from, to], r, r * 0.7, 3, 0.3 if depth == 0 else 2.0)
		if depth == 0:
			return
		for i in 3:
			var d := (dir + Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.1, 0.6), rng.randf_range(-1, 1)) * 0.85).normalized()
			self_ref.call(self_ref, to, d, long * 0.72, r * 0.7, depth - 1)
	for i in 3:
		var a := TAU * i / 3.0
		grow.call(grow, Vector3(cos(a), 0, sin(a)) * 0.05, Vector3(cos(a) * 0.5, 1.0, sin(a) * 0.5).normalized(), 0.33, 0.045, 3)
	st.index() # shared corners are worked out once
	return st.commit()


static func tubes() -> Mesh:
	var st := _open()
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for i in 11:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.26
		var tall := rng.randf_range(0.35, 1.0) * (1.0 - d)
		var foot := Vector3(cos(a) * d, 0, sin(a) * d)
		var lean := Vector3(cos(a), 0, sin(a)) * d * 0.7
		var pts := []
		for k in 4:
			var f := k / 3.0
			pts.append(foot + lean * f * f + Vector3(0, tall * f, 0))
		_tube(st, pts, 0.035, 0.062, 7, 0.66)
	st.index() # shared corners are worked out once
	return st.commit()


static func fan() -> Mesh:
	var st := _open()
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	for leaf in 5:
		var a := TAU * leaf / 5.0 + rng.randf_range(-0.3, 0.3)
		var b := Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, rng.randf_range(0.2, 0.6))
		var s := rng.randf_range(0.65, 1.0)
		var foot := Vector3(sin(a), 0, cos(a)) * 0.08
		for i in 10:
			for k in 3:
				var q := []
				for c in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
					var t: float = (c[0] / 10.0 - 0.5) * 2.1
					var r: float = c[1] / 3.0 * s * (0.86 + 0.14 * cos(c[0] * 2.4))
					var p := Vector3(sin(t) * r * 0.75, cos(t) * r, sin(c[0] * 1.6) * 0.045 * r)
					q.append([foot + b * p, c[1] / 3.0])
				for j in [0, 1, 2, 0, 2, 3]:
					st.set_normal(b * Vector3(sin(i * 1.6) * 0.3, 0.2, 1.0).normalized())
					st.set_color(Color(smoothstep(0.75, 1.0, q[j][1]), q[j][1], 0))
					st.add_vertex(q[j][0])
	st.index() # shared corners are worked out once
	return st.commit()
