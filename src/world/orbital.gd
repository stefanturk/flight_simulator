class_name Orbital
extends RefCounted
## Something enormous built of simple solids: the same list makes what you see and what you hit.
## It comes in pieces, each with a place of its own, so it can turn, and come apart.

class Piece:
	var node := Node3D.new()
	var solids: Array = []
	var home := Transform3D.IDENTITY # its place in the whole, and its middle
	var reach := 0.0
	var spin := 0.0 # turns about z, radians a second
	var push := Vector3.ZERO # which way it goes when the whole thing breaks
	var tumble := Vector3.RIGHT
	var trail: Fx.Trail
	var down := -1.0 # clock when it hit the ground
	var tools := {} # while it is being built: material -> SurfaceTool

var pieces: Array[Piece] = []
var reach := 0.0
var mats := {} # name -> Material


func piece(at := Vector3.ZERO, spin := 0.0) -> Piece:
	var p := Piece.new()
	p.home.origin = at
	p.spin = spin
	pieces.append(p)
	return p


## Call when a piece is complete.
func finish(p: Piece) -> void:
	var mesh := ArrayMesh.new()
	for m: String in p.tools:
		var st: SurfaceTool = p.tools[m]
		st.set_material(mats[m])
		st.commit(mesh)
	var n := MeshInstance3D.new()
	n.mesh = mesh
	p.node.add_child(n)
	p.reach = 0.0
	for s: Array in p.solids: p.reach = maxf(p.reach, (s[1] as Vector3).length() + (s[2] as Vector3).length())
	reach = maxf(reach, p.home.origin.length() + p.reach)
	p.tools.clear()


func _tool(p: Piece, m: String) -> SurfaceTool:
	if not p.tools.has(m):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		p.tools[m] = st
	return p.tools[m]


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, soft: Array = []) -> void:
	var swap := (b - a).cross(c - a).dot(n) > 0.0 # Godot wants clockwise fronts
	var order := [0, 2, 1] if swap else [0, 1, 2]
	var v := [a, b, c]
	for i: int in order:
		st.set_normal(soft[i] if not soft.is_empty() else n)
		st.add_vertex(v[i])


## A long solid along z, from size a to size b (half widths and half heights). sides: 8 for cut corners, more for round.
func beam(p: Piece, m: String, at: Vector3, long: float, a: Vector2, b: Vector2, turn := Basis.IDENTITY, round_ := false, solid := true) -> void:
	var st := _tool(p, m)
	var n := 24 if round_ else 8
	var ring := func(s: Vector2) -> PackedVector2Array:
		var out := PackedVector2Array()
		if round_: for i in n: out.append(Vector2.from_angle(TAU * i / n) * s)
		else:
			var q := minf(s.x, s.y) * 0.36
			for c: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]:
				var x := Vector2(c.x * s.x, c.y * (s.y - q))
				var y := Vector2(c.x * (s.x - q), c.y * s.y)
				out.append_array([x, y] if c.x * c.y > 0.0 else [y, x])
		return out
	var ra: PackedVector2Array = ring.call(a)
	var rb: PackedVector2Array = ring.call(b)
	var put := func(q: Vector2, z: float) -> Vector3: return at + turn * Vector3(q.x, q.y, z)
	for i in n:
		var j := (i + 1) % n
		var v := [put.call(ra[i], -long * 0.5), put.call(ra[j], -long * 0.5), put.call(rb[j], long * 0.5), put.call(rb[i], long * 0.5)]
		var mid := ra[i] + ra[j]
		var nn: Vector3 = ((v[2] - v[0]) as Vector3).cross(v[3] - v[1]).normalized()
		if nn.dot(turn * Vector3(mid.x, mid.y, 0)) < 0.0: nn = -nn
		if nn.length() < 0.5: continue
		var soft := []
		if round_: soft = [turn * Vector3(ra[i].x, ra[i].y, 0).normalized(), turn * Vector3(ra[j].x, ra[j].y, 0).normalized()]
		_tri(st, v[0], v[1], v[2], nn, [soft[0], soft[1], soft[1]] if round_ else [])
		_tri(st, v[0], v[2], v[3], nn, [soft[0], soft[1], soft[0]] if round_ else [])
		_tri(st, put.call(Vector2.ZERO, -long * 0.5), v[0], v[1], -turn.z)
		_tri(st, put.call(Vector2.ZERO, long * 0.5), v[3], v[2], turn.z)
	if solid: p.solids.append(["beam", at, Vector3(maxf(a.x, b.x), maxf(a.y, b.y), long * 0.5), turn.transposed(), a, b, round_])


func box(p: Piece, m: String, at: Vector3, half: Vector3, turn := Basis.IDENTITY, solid := true) -> void:
	beam(p, m, at, half.z * 2.0, Vector2(half.x, half.y), Vector2(half.x, half.y), turn, false, solid)


func rod(p: Piece, m: String, a: Vector3, b: Vector3, r: float, r2 := -1.0, solid := true) -> void:
	var way := (b - a).normalized()
	var turn := Basis.looking_at(-way, Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT)
	beam(p, m, (a + b) * 0.5, a.distance_to(b), Vector2(r, r), Vector2(r, r) if r2 < 0.0 else Vector2(r2, r2), turn, true, solid)


## Part of a ring round z, with a square section: from..to in radians.
func arc(p: Piece, m: String, r: float, half: Vector2, from: float, to: float, solid := true, z := 0.0) -> void:
	var st := _tool(p, m)
	var n := maxi(int((to - from) / TAU * 96.0), 2)
	var cut := minf(half.x, half.y) * 0.4
	var sec := [Vector2(-half.x + cut, -half.y), Vector2(half.x - cut, -half.y), Vector2(half.x, -half.y + cut), Vector2(half.x, half.y - cut), Vector2(half.x - cut, half.y), Vector2(-half.x + cut, half.y), Vector2(-half.x, half.y - cut), Vector2(-half.x, -half.y + cut)]
	var put := func(q: Vector2, a: float) -> Vector3: return Vector3(cos(a) * (r + q.x), sin(a) * (r + q.x), z + q.y)
	for i in n:
		var a := lerpf(from, to, i / float(n))
		var b := lerpf(from, to, (i + 1) / float(n))
		var mid := (a + b) * 0.5
		for k in 8:
			var q: Vector2 = sec[k]
			var w: Vector2 = sec[(k + 1) % 8]
			var o := (w - q).orthogonal().normalized()
			if o.dot(q + w) < 0.0: o = -o
			var nn := Vector3(cos(mid) * o.x, sin(mid) * o.x, o.y)
			_tri(st, put.call(q, a), put.call(w, a), put.call(w, b), nn)
			_tri(st, put.call(q, a), put.call(w, b), put.call(q, b), nn)
	if to - from < TAU - 0.01:
		for e: float in [from, to]:
			var nn := Vector3(-sin(e), cos(e), 0) * (-1.0 if e == from else 1.0)
			for k in range(1, 7): _tri(st, put.call(sec[0], e), put.call(sec[k], e), put.call(sec[k + 1], e), nn)
	if solid: p.solids.append(["arc", Vector3(0, 0, z), Vector3(r + half.x, r + half.x, half.y), r, half, from, to])


## A shallow bowl that opens toward -y.
func bowl(p: Piece, inner: String, outer: String, r: float, deep: float, thick: float) -> void:
	var rings := 14
	var sides := 72
	for face in 2:
		var st := _tool(p, inner if face == 0 else outer)
		var put := func(i: int, j: int) -> Vector3:
			var q := r * i / rings
			return Vector3(cos(TAU * j / sides) * q, -deep * q * q / (r * r) + face * thick, sin(TAU * j / sides) * q)
		var up := func(v: Vector3) -> Vector3:
			var x := Vector3(2.0 * deep * v.x / (r * r), 1.0, 2.0 * deep * v.z / (r * r)).normalized()
			return -x if face == 0 else x
		for i in rings:
			for j in sides:
				var v := [put.call(i, j), put.call(i + 1, j), put.call(i + 1, j + 1), put.call(i, j + 1)]
				var s := [up.call(v[0]), up.call(v[1]), up.call(v[2]), up.call(v[3])]
				_tri(st, v[0], v[1], v[2], s[1], [s[0], s[1], s[2]])
				if i > 0: _tri(st, v[0], v[2], v[3], s[1], [s[0], s[2], s[3]])
	p.solids.append(["bowl", Vector3(0, -deep * 0.5, 0), Vector3(r, deep * 0.5 + thick, r), r, deep, thick])


# ------------------------------------------------------------------ hitting it

static func inside(s: Array, p: Vector3, grow := 0.0) -> bool:
	match String(s[0]):
		"beam":
			var l := (s[3] as Basis) * (p - (s[1] as Vector3))
			var h: Vector3 = s[2]
			if absf(l.z) > h.z + grow or absf(l.x) > h.x + grow or absf(l.y) > h.y + grow: return false
			var q := (s[4] as Vector2).lerp(s[5], clampf(l.z / (h.z * 2.0) + 0.5, 0.0, 1.0)) + Vector2(grow, grow)
			if s[6]: return Vector2(l.x / q.x, l.y / q.y).length_squared() < 1.0
			return absf(l.x) < q.x and absf(l.y) < q.y
		"arc":
			if absf(p.z - (s[1] as Vector3).z) > (s[4] as Vector2).y + grow or absf(Vector2(p.x, p.y).length() - float(s[3])) > (s[4] as Vector2).x + grow: return false
			return fposmod(atan2(p.y, p.x) - float(s[5]), TAU) < float(s[6]) - float(s[5]) + 0.001
		"bowl":
			var r2 := p.x * p.x + p.z * p.z
			var r := float(s[3])
			if r2 > (r + grow) * (r + grow): return false
			var y := -float(s[4]) * r2 / (r * r)
			return p.y > y - grow and p.y < y + float(s[5]) + grow
	return false


## Which piece is solid at this place in the world? `whole` is where the thing is.
func at(whole: Transform3D, p: Vector3, grow := 0.0) -> Piece:
	if whole.origin.distance_squared_to(p) > pow(reach * 4.0 + grow, 2.0): return null
	for x in pieces:
		if not x.node.visible: continue
		var t := whole * x.node.transform
		if t.origin.distance_squared_to(p) > pow(x.reach + grow, 2.0): continue
		var l := t.basis.transposed() * (p - t.origin)
		for s: Array in x.solids: if inside(s, l, grow): return x
	return null


## Does it stand between two places? For what you can see, and for missiles.
func cut(whole: Transform3D, a: Vector3, b: Vector3) -> bool:
	for x in pieces:
		if not x.node.visible: continue
		var t := whole * x.node.transform
		if not Blocks._close(a, b, t.origin, x.reach): continue
		var u := t.basis.transposed() * (a - t.origin)
		var v := t.basis.transposed() * (b - t.origin)
		for s: Array in x.solids:
			var h: Vector3 = s[2]
			var p := u
			var q := v
			var mid: Vector3 = s[1]
			if s[0] == "beam": # in its own directions the box round it fits
				p = (s[3] as Basis) * (u - mid)
				q = (s[3] as Basis) * (v - mid)
				mid = Vector3.ZERO
			var round_it := AABB(mid - h, h * 2.0)
			var from: Variant = p if round_it.has_point(p) else round_it.intersects_segment(p, q)
			if from == null: continue
			var to: Variant = q if round_it.has_point(q) else round_it.intersects_segment(q, p)
			if to == null: to = from
			var k0 := p.distance_to(from) / maxf(p.distance_to(q), 0.01)
			var k1 := p.distance_to(to) / maxf(p.distance_to(q), 0.01)
			var n := clampi(int((k1 - k0) * u.distance_to(v) / 14.0), 1, 40)
			for i in n + 1: if inside(s, u.lerp(v, lerpf(k0, k1, i / float(n)))): return true
	return false
