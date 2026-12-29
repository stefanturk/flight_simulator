class_name Blocks
extends RefCounted
## Everything solid that is neither ground, house nor enemy: giant rocks and trees, the old gates, the halo, the hollow
## moon, the space lift, bridges and pylons. Shots stop there, and nobody sees through it.

const FAR := 9000.0

class Grove: # one group of giant things, in its own space
	var things: Array = [] # [middle, reach, turned back and scaled down, parts, size, foot, how high, how wide]
	var reach := 0.0

var war: War
var _groves: Array = [] # [turn back, where, Grove]
var _odd: Array = [] # [turn back, where, reach, does it stop a line from a to b?]
var _known := {} # Landmarks.Cluster -> Grove
var _size := {} # number of a shape -> [reach, height, width]


func _init(w: War) -> void:
	war = w


## Once a step: what is near, and where it is now.
func gather() -> void:
	_groves.clear()
	_odd.clear()
	var p := war.player
	var b := p.frame.basis()
	var me := war.me()
	if p.landmarks:
		var lm := p.landmarks
		for key: Vector3i in lm._cells:
			var c: Landmarks.Cluster = lm._cells[key]
			if c == null or c.node == null: continue
			var at := p.frame.to_world(c.at[0], c.at[1], c.at[2])
			if at.distance_squared_to(me) > FAR * FAR: continue
			if not _known.has(c): _known[c] = _learn(lm, c)
			_groves.append([(b * c.axes).transposed(), at, _known[c]])
		if _known.size() > 200: _known.clear()
	if p.gates and not p.gates._rings.is_empty():
		for i in Gates.COUNT:
			_add(b * p.gates.axes[i], p.frame.to_world(p.gates.at[i][0], p.gates.at[i][1], p.gates.at[i][2]), Gates.OUT + 5.0, me, _gate.bind(i))
	if p.halo: _add(b * p.halo.axes, p.frame.to_world(p.halo.at[0] * (p.frame.radius + p.halo.height), p.halo.at[1] * (p.frame.radius + p.halo.height), p.halo.at[2] * (p.frame.radius + p.halo.height)), Halo.R + 600.0, me, _walk.bind(45.0, func(l: Vector3) -> bool: return Halo.solid(l)))
	if p.hollow: _add(b * p.hollow.axes, p.frame.to_world(p.hollow.at[0] * (p.frame.radius + p.hollow.height), p.hollow.at[1] * (p.frame.radius + p.hollow.height), p.hollow.at[2] * (p.frame.radius + p.hollow.height)), 4000.0, me, _walk.bind(40.0, func(l: Vector3) -> bool: return p.hollow.solid(l)))
	if p.lift: _add(b * p.lift.axes, p.frame.to_world(p.lift.at[0], p.lift.at[1], p.lift.at[2]), SpaceLift.HIGH, me, _pole.bind(Vector3(0, -5, 0), Vector3(0, SpaceLift.HIGH - 160.0, 0), 5.0))
	if p.gorge:
		for x: Array in p.gorge.bridges:
			var half := float(x[3])
			_add(b * x[2], p.frame.to_world(x[1][0], x[1][1], x[1][2]), half + 10.0, me, func(a: Vector3, c: Vector3) -> bool: return AABB(Vector3(-half, -9.0, -6.0), Vector3(half * 2.0, 11.0, 12.0)).intersects_segment(a, c) != null)
	if p.cable and p.cable.near:
		var t := Transform3D(b * p.campaign._axes(p.cable.site), p.campaign.place(p.cable.site))
		for i in range(1, p.cable.tops.size() - 1):
			var top: Vector3 = p.cable.tops[i]
			_add(t.basis, t.origin, 6000.0, me, _pole.bind(Vector3(top.x, -200.0, top.z), top, 2.6))
	if p.oddity and p.oddity.kind != "banana": _add(b, p.frame.to_world(p.oddity.at[0], p.oddity.at[1], p.oddity.at[2]), Oddity.BALL, me, func(_a: Vector3, _b: Vector3) -> bool: return true)


func _add(turn: Basis, at: Vector3, reach: float, me: Vector3, stops_: Callable) -> void:
	if at.distance_to(me) < FAR + reach: _odd.append([turn.transposed(), at, reach, stops_])


func _learn(lm: Landmarks, c: Landmarks.Cluster) -> Grove:
	var g := Grove.new()
	for t: Array in c.things:
		var n: int = t[0]
		if not _size.has(n):
			var box := [0.0, 0.0, 0.0]
			for part: Array in lm.shapes[n][1]:
				for i in (part[0] as Array).size():
					var q: Vector3 = part[0][i]
					var r := float(part[1][i])
					box = [maxf(box[0], q.length() + r), maxf(box[1], q.y + r * 0.5), maxf(box[2], Vector2(q.x, q.z).length() + r)]
			_size[n] = box
		var k: float = t[3]
		var foot := Vector3(t[1], t[5], t[2])
		var mid := foot + Vector3(0, float(_size[n][1]) * 0.5 * k, 0)
		var reach := sqrt(pow(float(_size[n][1]) * 0.55, 2.0) + pow(float(_size[n][2]), 2.0)) * k + 5.0
		g.things.append([mid, reach, Basis(Vector3.UP, t[4]).transposed(), lm.shapes[n][1], k, foot, float(_size[n][1]) * k, float(_size[n][2]) * k])
		g.reach = maxf(g.reach, mid.length() + reach)
	return g


static func _close(a: Vector3, b: Vector3, p: Vector3, r: float) -> bool: # does the line pass within r of p?
	var way := b - a
	var k := clampf((p - a).dot(way) / maxf(way.length_squared(), 1e-6), 0.0, 1.0)
	return (a + way * k).distance_squared_to(p) < r * r


## Is there anything solid on the straight line from a to b?
func cut(a: Vector3, b: Vector3) -> bool:
	for g: Array in _groves:
		var grove: Grove = g[2]
		if not _close(a, b, g[1], grove.reach): continue
		var back: Basis = g[0]
		var p := back * (a - (g[1] as Vector3))
		var q := back * (b - (g[1] as Vector3))
		for t: Array in grove.things:
			if not _close(p, q, t[0], t[1]): continue
			var turn: Basis = t[2]
			var u := turn * (p - (t[5] as Vector3)) / float(t[4])
			var v := turn * (q - (t[5] as Vector3)) / float(t[4])
			for part: Array in t[3]: if _through(part, u, v): return true
	for o: Array in _odd:
		if not _close(a, b, o[1], o[2]): continue
		var back: Basis = o[0]
		if (o[3] as Callable).call(back * (a - (o[1] as Vector3)), back * (b - (o[1] as Vector3))): return true
	return false


## How high the giant rocks and trees stand here, above sea level. Planes keep above them.
func roof(at: Vector3) -> float:
	var most := 0.0
	for g: Array in _groves:
		if at.distance_squared_to(g[1]) > pow((g[2] as Grove).reach + 60.0, 2.0): continue
		var l := (g[0] as Basis) * (at - (g[1] as Vector3))
		for t: Array in (g[2] as Grove).things:
			var foot: Vector3 = t[5]
			if Vector2(l.x - foot.x, l.z - foot.z).length_squared() < pow(float(t[7]) + 45.0, 2.0): most = maxf(most, foot.y + float(t[6]))
	return most


## Does a line pass through one swept part? The same shapes as in Landmarks.inside().
static func _through(part: Array, a: Vector3, b: Vector3) -> bool:
	var path: Array = part[0]
	var radii: Array = part[1]
	var foot: Vector3 = path[0]
	var axis: Vector3 = (path[-1] as Vector3) - foot
	var long := axis.length()
	if float(radii.max()) > long: # a treetop: flat, wide
		axis /= long
		var ha := (a - foot).dot(axis)
		var hb := (b - foot).dot(axis)
		if maxf(ha, hb) < 0.0 or minf(ha, hb) > long: return false
		var k0 := 0.0
		var k1 := 1.0
		if absf(hb - ha) > 1e-4:
			var x := clampf(-ha / (hb - ha), 0.0, 1.0)
			var y := clampf((long - ha) / (hb - ha), 0.0, 1.0)
			k0 = minf(x, y)
			k1 = maxf(x, y)
		var flat := (b - a) - axis * (hb - ha) # also ask where it comes closest to the middle
		var near := clampf(-((a - foot) - axis * ha).dot(flat) / maxf(flat.length_squared(), 1e-6), k0, k1)
		for k: float in [k0, near, k1]:
			var q := a.lerp(b, k)
			var h := clampf((q - foot).dot(axis), 0.0, long)
			var off := (q - foot - axis * (q - foot).dot(axis)).length()
			for i in path.size() - 1:
				var h0 := ((path[i] as Vector3) - foot).dot(axis)
				var h1 := ((path[i + 1] as Vector3) - foot).dot(axis)
				if h >= h0 - 0.01 and h <= h1 + 0.01 and off < lerpf(radii[i], radii[i + 1], clampf((h - h0) / maxf(h1 - h0, 1e-4), 0.0, 1.0)) * 0.95: return true
		return false
	for i in path.size() - 1:
		var x := Geometry3D.get_closest_points_between_segments(a, b, path[i], path[i + 1])
		if x[0].distance_to(x[1]) < (float(radii[i]) + float(radii[i + 1])) * 0.475: return true
	return false


func _gate(a: Vector3, b: Vector3, i: int) -> bool:
	return _walk(a, b, 9.0, func(l: Vector3) -> bool: return war.player.gates.solid(i, l), Gates.OUT + 5.0)


static func _pole(a: Vector3, b: Vector3, foot: Vector3, top: Vector3, r: float) -> bool:
	var x := Geometry3D.get_closest_points_between_segments(a, b, foot, top)
	return x[0].distance_to(x[1]) < r


## Step by step along a line. Only the piece within `reach` of the middle is walked.
static func _walk(a: Vector3, b: Vector3, pace: float, solid: Callable, reach := 1e9) -> bool:
	var way := b - a
	var long := way.length()
	var from := 0.0
	var to := long
	if reach < 1e8 and long > 1e-3:
		var mid := -a.dot(way) / long
		from = clampf(mid - reach, 0.0, long)
		to = clampf(mid + reach, 0.0, long)
	var n := mini(int((to - from) / pace) + 1, 260)
	for i in n + 1:
		if solid.call(a + way * (lerpf(from, to, i / float(n)) / maxf(long, 1e-3))): return true
	return false
