class_name Layout
extends RefCounted
## The outline of a town: one oval, or two with a lagoon between them (twin cities). Some are long, some wide,
## and the biggest town of every world is its capital.

const TOWN_LINE := 60.0 # streets of a town are this far apart
const SAY := "capital"


## How far out a place is: 0 in the middle, 1 at the edge.
static func far(s: Campaign.Site, p: Vector2) -> float:
	var best := 1e9
	for l: Vector4 in s.lobes: best = minf(best, Vector2((p.x - l.x) / l.z, (p.y - l.y) / l.w).length())
	return best


## Which of the two halves a place belongs to.
static func half(s: Campaign.Site, p: Vector2) -> int:
	if s.lobes.size() < 2: return 0
	var a: Vector4 = s.lobes[0]
	var b: Vector4 = s.lobes[1]
	return int(Vector2((p.x - b.x) / b.z, p.y / b.w).length() < Vector2((p.x - a.x) / a.z, p.y / a.w).length())


## The outer edge on one side (-1 or 1), at a distance z along the runway.
static func reach(s: Campaign.Site, side: float, z: float) -> float:
	var best := 0.0
	for l: Vector4 in s.lobes:
		var t := (z - l.y) / l.w
		if absf(t) < 1.0: best = maxf(best, side * l.x + l.z * sqrt(1.0 - t * t))
	return best


## From where to where a straight street runs. along_z: a street beside the runway, at this x; or across, at this z.
static func span(s: Campaign.Site, at: float, along_z: bool, room: float, only := -1) -> Vector2:
	var o := Vector2(1e9, -1e9)
	for i in s.lobes.size():
		if only >= 0 and i != only: continue
		var l: Vector4 = s.lobes[i]
		var t := (at - (l.x if along_z else l.y)) / ((l.z if along_z else l.w) + room)
		if absf(t) >= 1.0: continue
		var long := ((l.w if along_z else l.z) + room) * sqrt(1.0 - t * t)
		var mid := l.y if along_z else l.x
		o = Vector2(minf(o.x, mid - long), maxf(o.y, mid + long))
	return o


static func size(s: Campaign.Site) -> float: # what it covers, in square metres
	var n := 0.0
	for l: Vector4 in s.lobes: n += PI * l.z * l.w
	return n


static func plain(s: Campaign.Site) -> void:
	var r := City.PAD if s.city else Town.EDGE
	s.lobes = [Vector4(0, 0, r, r)]


# ------------------------------------------------------------------ the water between twins

## Middle, half its width, half its length.
static func lagoon(s: Campaign.Site) -> Vector4:
	if s.lobes.size() < 2: return Vector4.ZERO
	return Vector4(s.lobes[1].x * 0.5, 0.0, 118.0 if s.city else 46.0, minf(s.lobes[0].w, s.lobes[1].w) * 0.8)


static func wide(l: Vector4, z: float) -> float:
	return l.z * sqrt(maxf(1.0 - pow(absf(z) / l.w, 4.0), 0.0))


static func wet(s: Campaign.Site, p: Vector2, room: float) -> bool:
	if s.lobes.size() < 2: return false
	var l := lagoon(s)
	return absf(p.y) < l.w + room and absf(p.x - l.x) < wide(l, clampf(absf(p.y) - room, 0.0, l.w)) + room


## Where streets cross the water, metres along the runway.
static func crossings(s: Campaign.Site) -> Array:
	if s.lobes.size() < 2: return []
	var l := lagoon(s)
	var all := [0.0, -384.0, 384.0, -768.0, 768.0] if s.city else [30.0, -150.0, 210.0]
	return all.filter(func(z: float) -> bool: return absf(z) < l.w - 60.0)


# ------------------------------------------------------------------ choosing

## The outlines for all the towns of a world. Its own dice, so that places and names stay the same.
static func choose(c: Campaign) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = c.world_seed * 53 + 21
	for s in c.sites: plain(s)
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form == "")
	if towns.is_empty(): return
	var big := towns.filter(func(s: Campaign.Site) -> bool: return s.city)
	var pick := big if not big.is_empty() else towns
	var cap: Campaign.Site = pick[0]
	for s: Campaign.Site in pick: if _room(c, s) > _room(c, cap): cap = s
	cap.capital = true
	await _shape(c, cap, rng, 1e12)
	for s: Campaign.Site in towns: if s != cap: await _shape(c, s, rng, size(cap) * (0.8 if s.city or not cap.city else 1.0))


static func _room(c: Campaign, s: Campaign.Site) -> float: # how far it can reach before it meets the slopes of the next town
	var best := c.frame.radius * 0.16
	for o in c.sites:
		if o != s and o.kind == "base" and not o.floats(): best = minf(best, c._apart(s.dir, o.dir) - bound(o) * 1.0 - minf(o.lobes[0].z, o.lobes[0].w) * 0.7 - 60.0)
	return best


static func bound(s: Campaign.Site) -> float:
	var r := 0.0
	for l: Vector4 in s.lobes: r = maxf(r, absf(l.x) + maxf(l.z, l.w))
	return r


static func _shape(c: Campaign, s: Campaign.Site, rng: RandomNumberGenerator, most: float) -> void:
	var b := City.PAD if s.city else Town.EDGE
	var twin := rng.randf() < (0.5 if s.capital else 0.22)
	var r := func(lo: float, hi: float) -> float: return b * rng.randf_range(lo, hi)
	var one: Vector2
	var two := Vector2.ZERO
	if s.city:
		if twin:
			one = Vector2(r.call(0.95, 1.10), r.call(1.05, 1.45)) if s.capital else Vector2(r.call(0.6, 0.75), r.call(0.8, 1.05))
			two = Vector2(r.call(0.70, 0.90), r.call(0.80, 1.20)) if s.capital else Vector2(r.call(0.5, 0.6), r.call(0.6, 0.8))
		else: one = Vector2(r.call(1.15, 1.40), r.call(1.60, 2.0)) if s.capital else Vector2(r.call(0.65, 1.0), r.call(0.8, 1.3))
	elif twin:
		one = Vector2(r.call(1.15, 1.40), r.call(1.40, 1.90)) if s.capital else Vector2(r.call(0.8, 1.0), r.call(0.9, 1.3))
		two = Vector2(r.call(0.90, 1.15), r.call(1.0, 1.5)) if s.capital else Vector2(r.call(0.7, 0.85), r.call(0.75, 1.0))
	else: one = Vector2(r.call(1.5, 1.9), r.call(1.9, 2.6)) if s.capital else Vector2(r.call(0.8, 1.3), r.call(0.85, 1.8))
	if twin: _twin(s, one, two)
	else: s.lobes = [Vector4(0, 0, one.x, one.y)]
	if size(s) > most: _grow(s, sqrt(most / size(s)))
	var room := _room(c, s)
	for go in 12: # no room for it: smaller, and then a plain one
		if bound(s) + minf(s.lobes[0].z, s.lobes[0].w) * 0.7 < room: break
		if go == 6 and s.lobes.size() > 1: s.lobes = [s.lobes[0]]
		if go == 11: plain(s)
		else: _grow(s, 0.9)
	if s.lobes.size() < 2: return
	# the second half goes to the side where the land is more even
	var ask := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.6, 0.0, 0.6]:
			for x: float in [0.8, 1.2]:
				var q := Unit.spot(c.frame, s.dir, side * s.lobes[1].x * x, z * s.lobes[1].w, 0.0)
				PlanetFrame._normalize(q)
				ask.append(Vector3(q[0], q[1], q[2]))
	var h := await c._probe(ask)
	var off := [0.0, 0.0]
	for i in 12: off[i / 6] += absf(h[i] - s.height)
	if off[0] < off[1]: s.lobes[1].x *= -1.0


static func _twin(s: Campaign.Site, one: Vector2, two: Vector2) -> void:
	s.lobes = [Vector4(0, 0, one.x, one.y)]
	# an odd number of streets apart, so that both use the same streets and the water lies between two of them
	var step := City.LOT if s.city else TOWN_LINE
	var m := int((one.x + two.x + (220.0 if s.city else 150.0)) / step)
	if m % 2 == 0: m += 1
	s.lobes.append(Vector4(m * step, 0, two.x, two.y))


static func _grow(s: Campaign.Site, k: float) -> void:
	var a := Vector2(s.lobes[0].z, s.lobes[0].w) * k
	var least := (City.PAD if s.city else Town.EDGE) * 0.55
	a = a.max(Vector2(least, least))
	if s.lobes.size() < 2: s.lobes = [Vector4(0, 0, a.x, a.y)]
	else: _twin(s, a, (Vector2(s.lobes[1].z, s.lobes[1].w) * k).max(Vector2(least, least) * 0.9))


## Level circles of ground that hold it all: [middle, radius]. more: how much wider than the streets.
static func pads(s: Campaign.Site, more: float) -> Array:
	var out := []
	for l: Vector4 in s.lobes:
		var short := minf(l.z, l.w)
		var long := maxf(l.z, l.w) - short
		var n := maxi(int(ceilf(long / (short * 0.7))), 0) # on each side of the middle
		for i in range(-n, n + 1):
			var d := long * i / maxf(n, 1.0)
			out.append([Vector2(l.x, l.y) + (Vector2(d, 0) if l.z > l.w else Vector2(0, d)), short + more])
	if s.lobes.size() > 1: # and under the lagoon
		var w := lagoon(s)
		for z: float in [-0.5, 0.5]: out.append([Vector2(w.x, z * w.w), w.w * 0.62])
	if s.run * 0.5 + 30.0 > s.lobes[0].w + more: out.append([Vector2.ZERO, s.run * 0.5 + 30.0])
	return out


# ------------------------------------------------------------------ building the lagoon

## Like Shape.quad, but the corners may come in either order.
static func _quad(sh: Builder.Shape, a: Vector3, b: Vector3, d: Vector3, e: Vector3, normal: Vector3, col: Color, u0: Vector2, u1: Vector2) -> void:
	var ok := (b - a).cross(d - a).dot(normal) > 0.0
	for q: Vector3 in ([a, d, b, a, e, d] if ok else [a, b, d, a, d, e]): sh.v.append(sh.move * q)
	for i in 6:
		sh.n.append(sh.move.basis * normal)
		sh.c.append(col)
	var ub := Vector2(u1.x, u0.y)
	var ue := Vector2(u0.x, u1.y)
	sh.uv.append_array(PackedVector2Array([u0, u1, ub, u0, ue, u1] if ok else [u0, ub, u1, u0, u1, ue]))


static func build(s: Campaign.Site, b: Builder, radius: float) -> void:
	if s.lobes.size() < 2: return
	var l := lagoon(s)
	var drop := func(x: float, z: float) -> float: return -(x * x + z * z) / (2.0 * radius)
	var at := func(x: float, z: float, y: float) -> Vector3: return Vector3(x, y + drop.call(x, z), z)
	var stone := Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5)
	var road := Builder.ink(Builder.STREET)
	var sh := Builder.Shape.new()
	var wet_ := SurfaceTool.new()
	wet_.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := int(l.w / 9.0)
	for i in range(-n, n):
		var z0 := l.w * i / n
		var z1 := l.w * (i + 1) / n
		var w0 := wide(l, z0)
		var w1 := wide(l, z1)
		for e in 6:
			var c := [at.call(l.x + w0 * (e / 3.0 - 1.0), z0, 0.9), at.call(l.x + w0 * ((e + 1) / 3.0 - 1.0), z0, 0.9), at.call(l.x + w1 * ((e + 1) / 3.0 - 1.0), z1, 0.9), at.call(l.x + w1 * (e / 3.0 - 1.0), z1, 0.9)]
			for q: int in [0, 1, 2, 0, 2, 3]:
				wet_.set_normal(Vector3.UP)
				wet_.add_vertex(c[q])
		for side: float in [-1.0, 1.0]: # the quay: a low wall, a walk and a step down to the street
			var a0 := l.x + side * w0
			var a1 := l.x + side * w1
			var out := Vector3(side, 0, 0)
			_quad(sh, at.call(a0, z0, 0.0), at.call(a1, z1, 0.0), at.call(a1, z1, 1.7), at.call(a0, z0, 1.7), -out, stone, Vector2(z0, 0), Vector2(z1, 1.7))
			_quad(sh, at.call(a0, z0, 1.7), at.call(a1, z1, 1.7), at.call(a1 + side * 5.0, z1, 1.7), at.call(a0 + side * 5.0, z0, 1.7), Vector3.UP, Builder.ink(Builder.PAVING), Vector2(z0, 0), Vector2(z1, 5.0))
			_quad(sh, at.call(a0 + side * 5.0, z0, -0.5), at.call(a1 + side * 5.0, z1, -0.5), at.call(a1 + side * 5.0, z1, 1.7), at.call(a0 + side * 5.0, z0, 1.7), out, stone, Vector2(z0, 0), Vector2(z1, 1.7))
	var half_ := 9.0 if s.city else 4.2
	for z: float in crossings(s):
		var w := wide(l, z) + 5.0
		var grand := s.city and z == 0.0
		var up := 24.0 if grand else (9.0 if s.city else 5.0)
		var ramp := 170.0 if grand else (60.0 if s.city else 26.0)
		for q in 2: # streets from both towns to the water
			var end := span(s, z, false, 0.0, q)
			var near := l.x + (-1.0 if (q == 0) == (l.x > 0.0) else 1.0) * w
			var from := (end.y if near > end.y else end.x) if end.x < end.y else near
			if absf(near - from) > 4.0 and (near > end.y or near < end.x): b.strip(sh, Vector2(from, z), Vector2(near, z), half_ * 2.0, 0.24, road, radius)
		var steps := 16
		var rows := [] # [x, height]
		for i in steps + 1:
			var t := i / float(steps) * 2.0 - 1.0
			var x := t * (w + ramp)
			var h := up * (smoothstep(w + ramp, w, absf(x)) if grand else 1.0 - pow(absf(t), 2.0))
			rows.append([l.x + x, 0.3 + h])
		if grand: # flat between the towers, so the ends of the ramps fall on the quays
			rows = []
			for i in 6: rows.append([l.x - w - ramp * (1.0 - i / 5.0), 0.3 + up * smoothstep(0.0, 1.0, i / 5.0)])
			var flat := rows.size()
			for i in 6: rows.append([l.x + w + ramp * (i / 5.0), 0.3 + up * smoothstep(1.0, 0.0, i / 5.0)])
			_deck(sh, b, rows.slice(0, flat), z, half_, 3.0, at, road, stone, true)
			_deck(sh, b, rows.slice(flat), z, half_, 3.0, at, road, stone, true)
			_span_bridge(s, b, l, w, z, up, half_, radius)
		else: _deck(sh, b, rows, z, half_, 1.6, at, road, stone, false)
	var g := MeshInstance3D.new()
	g.mesh = sh.done(b.material)
	s.node.add_child(g)
	var water := ShaderMaterial.new()
	water.shader = load("res://src/world/moat.gdshader")
	var m := MeshInstance3D.new()
	m.mesh = wet_.commit()
	m.material_override = water
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.node.add_child(m)


## A road on a bridge, through [x, height] points. solid: walls down to the ground, as a ramp has.
static func _deck(sh: Builder.Shape, _b: Builder, rows: Array, z: float, half_: float, thick: float, at: Callable, road: Color, stone: Color, solid: bool) -> void:
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var c: Array = rows[i + 1]
		_quad(sh, at.call(a[0], z - half_, a[1]), at.call(a[0], z + half_, a[1]), at.call(c[0], z + half_, c[1]), at.call(c[0], z - half_, c[1]), Vector3.UP, road, Vector2(-half_, a[0]), Vector2(half_, c[0]))
		for e: float in [-1.0, 1.0]:
			var q := z + e * half_
			var low0 := -0.5 if solid else float(a[1]) - thick
			var low1 := -0.5 if solid else float(c[1]) - thick
			_quad(sh, at.call(a[0], q, low0), at.call(c[0], q, low1), at.call(c[0], q, c[1] + 1.1), at.call(a[0], q, a[1] + 1.1), Vector3(0, 0, e), stone, Vector2(a[0], 0), Vector2(c[0], 4.0))
			_quad(sh, at.call(a[0], q, a[1]), at.call(c[0], q, c[1]), at.call(c[0], q, c[1] + 1.1), at.call(a[0], q, a[1] + 1.1), Vector3(0, 0, -e), stone, Vector2(a[0], 0), Vector2(c[0], 1.1))
		if not solid: _quad(sh, at.call(a[0], z - half_, a[1] - thick), at.call(a[0], z + half_, a[1] - thick), at.call(c[0], z + half_, c[1] - thick), at.call(c[0], z - half_, c[1] - thick), Vector3.DOWN, stone, Vector2(-half_, a[0]), Vector2(half_, c[0]))


## The great bridge of a twin city: two towers with cables. Fly under it, or bring it down.
static func _span_bridge(s: Campaign.Site, b: Builder, l: Vector4, w: float, z: float, up: float, half_: float, radius: float) -> void:
	var iron := Builder.ink(Builder.METAL)
	var lit := Builder.ink(Builder.METAL, 0, 1.0)
	var gap := w * 0.56 # each tower stands this far from the middle
	var tall := 150.0
	var sh := Builder.Shape.new()
	for e: float in [-1.0, 1.0]:
		sh.move = Transform3D(Basis.IDENTITY, Vector3(0, 0, e * (half_ + 3.0)))
		b.walls(sh, b.rect(3.4, 2.4), -14.0, tall, Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5))
		b.walls(sh, b.rect(3.8, 2.8), tall, tall + 3.0, lit)
		b.lid(sh, b.rect(3.8, 2.8), tall + 3.0, iron)
	sh.move = Transform3D.IDENTITY
	for y: float in [up - 5.0, tall * 0.62, tall - 8.0]:
		b.walls(sh, b.rect(2.4, half_ + 1.0), y, y + 4.5, iron)
		b.lid(sh, b.rect(2.4, half_ + 1.0), y + 4.5, iron)
	for e: float in [-1.0, 1.0]: # cables, both ways
		for side: float in [-1.0, 1.0]:
			for i in 7:
				var from := Vector3(0, tall - 4.0 - i * 5.0, e * (half_ + 1.2))
				var to := Vector3(side * (12.0 + (gap - 14.0) * (i + 1) / 7.0), up + 1.0, e * half_)
				for o: Vector3 in [Vector3(0, 0.35, 0), Vector3(0, 0, 0.35)]:
					var out := Vector3(0, 0, e) if o.y > 0.0 else Vector3.UP
					_quad(sh, from - o, to - o, to + o, from + o, out, iron, Vector2.ZERO, Vector2(1, 1))
					_quad(sh, from - o, to - o, to + o, from + o, -out, iron, Vector2.ZERO, Vector2(1, 1))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = sh.done(b.material)
	mm.instance_count = 2
	var pair := []
	for i in 2:
		var x := l.x + (i * 2 - 1) * gap
		var stand := Transform3D(Basis.IDENTITY, Vector3(x, -(x * x + z * z) / (2.0 * radius), z))
		mm.set_instance_transform(i, stand)
		var o := [x, z, 13.0, tall, 420.0, -1.0, mm, i, stand, 0.2]
		s.solids.append(o)
		pair.append(o)
		for j: int in [-1, 0]: s.lots[Vector2i(floori(x / City.LOT), j)] = s.solids.size() - 1
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	s.node.add_child(mi)
	# the deck between them hangs free, and falls when a tower goes
	var d := Builder.Shape.new()
	var flat := func(x: float, q: float, y: float) -> Vector3: return Vector3(x, y, q)
	_deck(d, b, [[-w, 0.3], [-w * 0.5, 0.3], [0.0, 0.3], [w * 0.5, 0.3], [w, 0.3]], 0.0, half_, 3.0, flat, Builder.ink(Builder.STREET), iron, false)
	var n := MeshInstance3D.new()
	n.mesh = d.done(b.material)
	var y := up - (l.x * l.x + z * z) / (2.0 * radius)
	n.position = Vector3(l.x, y, z)
	s.node.add_child(n)
	s.bridges.append({"a": Vector3(l.x - w, y - 3.0, z), "b": Vector3(l.x + w, y - 3.0, z), "one": pair[0], "two": pair[1], "node": n, "hp": 260.0, "fell": -1.0, "wide": half_, "road": true})
