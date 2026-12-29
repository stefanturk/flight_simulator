class_name Skyway
extends Node3D
## Raised highways between the towns, on tall legs over hills and water. You can fly under them, and land on them.
## Points are kept in planet space; each stretch of road is a mesh in its own small space, so nothing shakes.

const STEP := 110.0
const HALF := 7.6 # from the middle to the barrier
const CLEAR := 26.0
const SLOPE := 0.12
const CHUNK := 10
const SEEN := 15000.0

class Link:
	var a: Campaign.Site
	var b: Campaign.Site
	var dirs := PackedVector3Array()
	var high := PackedFloat32Array() # the road's height above the sea
	var land := PackedFloat32Array()
	var long := 0.0
	var step := STEP
	var chunks := [] # [node, planet place, basis]
	var cursor := 0 # the point nearest to you
	var near := 1e9 # metres to you
	var world := {} # the points around you in world space, made new every frame
	var ups := {}

var frame: PlanetFrame
var links: Array[Link] = []
var on_it := false # you are over the road, so it is your ground
var deck := 0.0
var here: Link # the road you are close to
var across := 0.0 # metres right of its middle line
var under := false
var _look := 0
var _b: Builder


func setup(c: Campaign) -> void:
	frame = c.frame
	_b = c.builder
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form == "")
	if towns.size() < 2: return
	var linked := [towns.pop_front()]
	while not towns.is_empty():
		var best := 1e12
		var pair := []
		for a: Campaign.Site in linked:
			for b: Campaign.Site in towns:
				var d := c._apart(a.dir, b.dir)
				if d < best:
					best = d
					pair = [a, b]
		towns.erase(pair[1])
		linked.append(pair[1])
		if best > 2500.0: await _lay(c, pair[0], pair[1], best)


## Where the road leaves a town: the end of a real street, on the side of the other town.
static func gate(c: Campaign, s: Campaign.Site, to: Campaign.Site) -> Array:
	var ax := c._axes(s)
	var side := signf((Vector3(to.dir[0], to.dir[1], to.dir[2]) - Vector3(s.dir[0], s.dir[1], s.dir[2])).dot(ax.x) + 1e-6)
	var p := Unit.spot(c.frame, s.dir, side * (978.0 if s.city else 294.0), 0.0 if s.city else 30.0, 0.0)
	PlanetFrame._normalize(p)
	return [Vector3(p[0], p[1], p[2]), ax.x * side]


func _lay(c: Campaign, a: Campaign.Site, b: Campaign.Site, far: float) -> void:
	var l := Link.new()
	l.a = a
	l.b = b
	var g0 := gate(c, a, b)
	var g1 := gate(c, b, a)
	var pull := clampf(far * 0.3, 500.0, 4000.0) / frame.radius
	var fine := PackedVector3Array()
	var run := PackedFloat32Array([0.0])
	for i in 601:
		var t := i / 600.0
		var p: Vector3 = (g0[0] as Vector3).bezier_interpolate(g0[0] + g0[1] * pull, g1[0] + g1[1] * pull, g1[0], t).normalized()
		if i > 0: run.append(run[-1] + p.distance_to(fine[-1]) * frame.radius)
		fine.append(p)
	l.long = run[-1]
	var n := maxi(int(l.long / STEP), 8)
	l.step = l.long / n
	var j := 0
	for i in n + 1:
		var want := l.long * i / n
		while j < 599 and run[j + 1] < want: j += 1
		l.dirs.append(fine[j].lerp(fine[j + 1], clampf((want - run[j]) / maxf(run[j + 1] - run[j], 1e-3), 0.0, 1.0)).normalized())
	for i in range(0, n + 1, PlanetTerrain.PROBES):
		var ask := l.dirs.slice(i, mini(i + PlanetTerrain.PROBES, n + 1))
		var h := await c._probe(ask)
		for q in ask.size(): l.land.append(h[q])
	for i in n + 1:
		var end := minf(i, n - i) * l.step
		l.high.append(maxf(l.land[i], 0.0) + minf(CLEAR, 0.35 + end * 0.05))
	l.high[0] = a.height + 0.35
	l.high[n] = b.height + 0.35
	for i in range(1, n + 1): l.high[i] = maxf(l.high[i], l.high[i - 1] - SLOPE * l.step)
	for i in range(n - 1, -1, -1): l.high[i] = maxf(l.high[i], l.high[i + 1] - SLOPE * l.step)
	for go in 4:
		var old := l.high.duplicate()
		for i in range(1, n): l.high[i] = maxf((old[i - 1] + old[i] * 2.0 + old[i + 1]) * 0.25, l.land[i] + 3.0 if i > 2 and i < n - 2 else -1e9)
	for i in range(0, n, CHUNK): _chunk(l, i, mini(i + CHUNK, n))
	links.append(l)


func _face(s: Builder.Shape, a: Vector3, b: Vector3, d: Vector3, e: Vector3, out: Vector3, col: Color, u0: Vector2, u1: Vector2) -> void:
	var nm := (b - a).cross(e - a).normalized()
	if nm.dot(out) >= 0.0: s.quad(a, b, d, e, nm, col, u0, u1)
	else: s.quad(b, a, e, d, -nm, col, Vector2(u1.x, u0.y), Vector2(u0.x, u1.y))


func _chunk(l: Link, i0: int, i1: int) -> void:
	var mid := (i0 + i1) / 2
	var up := l.dirs[mid]
	var fwd := (l.dirs[i1] - l.dirs[i0]).slide(up).normalized()
	var axes := Basis(fwd.cross(up), up, -fwd)
	var low := 1e9
	for i in range(i0, i1 + 1): low = minf(low, l.high[i])
	var r := frame.radius + low - 30.0 # the wall shader darkens what is near y = 0
	var o := [float(up.x) * r, float(up.y) * r, float(up.z) * r]
	var at := []
	var rights := []
	var ups := []
	for i in range(i0, i1 + 1):
		var d := l.dirs[i]
		var h := frame.radius + l.high[i]
		at.append(axes.transposed() * Vector3(float(d.x) * h - o[0], float(d.y) * h - o[1], float(d.z) * h - o[2]))
		var t := (l.dirs[mini(i + 1, l.dirs.size() - 1)] - l.dirs[maxi(i - 1, 0)]).normalized()
		rights.append(axes.transposed() * t.cross(d).normalized())
		ups.append(axes.transposed() * d)
	var s := Builder.Shape.new()
	var stone := Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5)
	var strip := [ # across and up, from where to where, which way it faces, what it is made of
		[Vector2(-HALF, 0), Vector2(HALF, 0), Vector2(0, 1), Builder.ink(Builder.STREET)],
		[Vector2(-3.4, -2.6), Vector2(3.4, -2.6), Vector2(0, -1), stone]]
	for q: float in [-1.0, 1.0]:
		strip.append([Vector2(q * HALF, 0), Vector2(q * HALF, 1.0), Vector2(-q, 0), stone])
		strip.append([Vector2(q * HALF, 1.0), Vector2(q * (HALF + 0.5), 1.0), Vector2(0, 1), Builder.ink(Builder.METAL)])
		strip.append([Vector2(q * (HALF + 0.5), 1.0), Vector2(q * (HALF + 0.5), -0.8), Vector2(q, 0), stone])
		strip.append([Vector2(q * (HALF + 0.54), 0.12), Vector2(q * (HALF + 0.54), 0.42), Vector2(q, 0), Builder.ink(Builder.METAL, 0, 1.0)])
		strip.append([Vector2(q * (HALF + 0.5), -0.8), Vector2(q * 3.4, -2.6), Vector2(q * 0.5, -1), stone])
	for k in at.size() - 1:
		var y0 := (i0 + k) * l.step
		for x: Array in strip:
			var p := []
			for m in 2:
				for e: int in [0, 1]: p.append(at[k + m] + rights[k + m] * (x[e] as Vector2).x + ups[k + m] * (x[e] as Vector2).y)
			var out: Vector3 = rights[k] * (x[2] as Vector2).x + ups[k] * (x[2] as Vector2).y
			var wide := (x[0] as Vector2).distance_to(x[1])
			var road: bool = x[3].b > 0.58 and x[3].b < 0.62
			_face(s, p[0], p[1], p[3], p[2], out, x[3], Vector2(-HALF if road else 0.0, y0), Vector2(HALF if road else wide, y0 + l.step))
	for k in at.size() - 1: # legs
		var i := i0 + k
		var tall := l.high[i] - l.land[i]
		if i % 2 == 1 or tall < 7.0: continue
		_leg(s, at[k] - ups[k] * 2.6, rights[k], ups[k], tall + 6.0)
	var n := MeshInstance3D.new()
	n.mesh = s.done(_b.material)
	add_child(n)
	l.chunks.append([n, o, axes, i0])


## A leg that spreads toward the ground, with a wide head under the road.
func _leg(s: Builder.Shape, top: Vector3, right: Vector3, up: Vector3, tall: float) -> void:
	var fwd := up.cross(right)
	var col := Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5)
	var part := func(y0: float, y1: float, w0: Vector2, w1: Vector2) -> void:
		var c := [Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, -1)]
		for i in 4:
			var a: Vector2 = c[i]
			var b: Vector2 = c[(i + 1) % 4]
			var pt := func(q: Vector2, y: float, w: Vector2) -> Vector3: return top + up * y + right * q.x * w.x + fwd * q.y * w.y
			var m := a + b
			_face(s, pt.call(a, y0, w0), pt.call(b, y0, w0), pt.call(b, y1, w1), pt.call(a, y1, w1), right * m.x + fwd * m.y, col, Vector2(0, y0), Vector2(w0.x * 2.0, y1))
	part.call(-1.6, 0.0, Vector2(2.0, 1.5), Vector2(6.4, 1.9))
	part.call(-tall, -1.6, Vector2(2.4 + tall * 0.014, 1.9 + tall * 0.014), Vector2(2.1, 1.6))


## A point of the road in world space.
func point(l: Link, i: int) -> Vector3:
	i = clampi(i, 0, l.dirs.size() - 1)
	if l.world.has(i): return l.world[i]
	var d := l.dirs[i]
	var r := frame.radius + l.high[i]
	var w := frame.to_world(float(d.x) * r, float(d.y) * r, float(d.z) * r)
	l.world[i] = w
	return w


## [place, forward, up, right] some metres along the road.
func along(l: Link, u: float) -> Array:
	var i := clampi(int(u / l.step), 0, l.dirs.size() - 2)
	var a := point(l, i)
	var b := point(l, i + 1)
	var p := a.lerp(b, u / l.step - i)
	var f := (b - a).normalized()
	var up := (p + Vector3(0, frame.radius, 0)).normalized()
	return [p, f, up, f.cross(up).normalized()]


## Before the ship moves: is it over the road? Then the road is its ground.
func hold(p: Player) -> void:
	on_it = false
	under = false
	here = null
	_look -= 1
	var me := p.war.me()
	for l in links:
		l.world.clear()
		if _look <= 0:
			var best := 1e12
			var up := frame.up_dir()
			for i in range(0, l.dirs.size(), 4):
				var d := l.dirs[i].distance_squared_to(up)
				if d < best:
					best = d
					l.cursor = i
		for go in 8: # the nearest point moves with you
			var i := l.cursor
			var d0 := point(l, i).distance_squared_to(me)
			if i > 0 and point(l, i - 1).distance_squared_to(me) < d0: l.cursor -= 1
			elif i < l.dirs.size() - 1 and point(l, i + 1).distance_squared_to(me) < d0: l.cursor += 1
			else: break
		l.near = point(l, l.cursor).distance_to(me)
		if l.near > 700.0: continue
		for i in range(maxi(l.cursor - 1, 0), mini(l.cursor + 1, l.dirs.size() - 1)):
			var a := point(l, i)
			var b := point(l, i + 1)
			var flat := Vector2(b.x - a.x, b.z - a.z)
			var t := -(a.x * flat.x + a.z * flat.y) / maxf(flat.length_squared(), 1.0)
			if t < 0.0 or t >= 1.0: continue
			var q := a.lerp(b, t)
			var right := (b - a).cross(Vector3.UP).normalized()
			across = -(q.x * right.x + q.z * right.z)
			here = l
			deck = q.y
			var over := me.y - q.y
			if absf(across) < HALF + 0.6 and over > -1.2: on_it = true
			elif absf(across) < HALF + 4.0 and over < -4.0 and l.land[i] < l.high[i] - 9.0: under = true
			_touch(p, l, i, t, over, right)
	if _look <= 0: _look = 40
	if on_it:
		p.flight.ground = deck
		p.flight.ground_normal = Vector3.UP


## Barriers, the road from below, and the legs are solid.
func _touch(p: Player, l: Link, i: int, t: float, over: float, right: Vector3) -> void:
	var f := p.flight
	if f.mode == Flight.Mode.WRECKED: return
	var side := absf(across)
	if on_it:
		if f.mode == Flight.Mode.LANDED and side > HALF - 3.2: # the barrier keeps you on the road
			var out := right * signf(across)
			if f.vel.dot(out) > 0.0: f.vel -= out * f.vel.dot(out) * 1.2
			p.frame.advance(-out.x * (side - HALF + 3.2), -out.z * (side - HALF + 3.2), f.altitude)
		return
	if side < HALF + 3.0 and over < 0.5 and over > -4.5: f.wreck("Hit the skyway")
	elif over <= -4.5 and side < 4.0:
		for k in [i, i + 1]:
			if k % 2 == 1 or l.high[k] - l.land[k] < 7.0: continue
			if Vector2(point(l, k).x, point(l, k).z).length() < 4.6: f.wreck("Hit a leg of the skyway")


func update() -> void:
	var b := frame.basis()
	for l in links:
		for c: Array in l.chunks:
			var o: Array = c[1]
			var w := frame.to_world(o[0], o[1], o[2])
			(c[0] as Node3D).visible = w.length() < SEEN
			if c[0].visible: (c[0] as Node3D).transform = Transform3D(b * c[2], w)


## Does a shot from a to b hit the road?
func struck(a: Vector3, b: Vector3) -> bool:
	for l in links:
		if l.near > 3000.0: continue
		var k := int(maxf(b.distance_to(point(l, l.cursor)), 1.0) / l.step) + 2
		for i in range(maxi(l.cursor - k, 0), mini(l.cursor + k, l.dirs.size() - 1)):
			var p := point(l, i)
			if absf(p.x - b.x) > 130.0 or absf(p.z - b.z) > 130.0: continue
			var q := Geometry3D.get_closest_points_between_segments(a, b, p, point(l, i + 1))
			var d := q[0] - q[1]
			if Vector2(d.x, d.z).length() < HALF and absf(d.y + 1.0) < 1.8: return true
	return false
