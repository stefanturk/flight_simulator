class_name Cableway
extends Node3D
## Cable cars from a mountain town down to the valley. Everything is kept in the town's own space.

const GAP := 150.0 # between cabins
const PACE := 11.0
const SIDE := 5.0 # half the distance between the two ropes
const HANG := 5.2

var site: Campaign.Site
var player: Player
var tops := PackedVector3Array() # where the rope lies on each pylon
var runs := PackedFloat32Array([0.0]) # metres of rope up to each pylon
var long := 0.0
var clock := 0.0
var dead := {} # cabin -> when it was hit
var near := false
var _mm := MultiMesh.new()


## Finds the way down, then builds it. False if this mountain has no valley.
func setup(p: Player, s: Campaign.Site) -> bool:
	player = p
	site = s
	var c := p.campaign
	var axes := c._axes(s)
	var out := 2600.0 * clampf(p.frame.radius / 40000.0, 0.35, 1.0)
	var ask := PackedVector3Array()
	for i in 16:
		var a := TAU * i / 16.0 + 0.2
		var q := Unit.spot(p.frame, s.dir, cos(a) * out, sin(a) * out, 0.0)
		PlanetFrame._normalize(q)
		ask.append(Vector3(q[0], q[1], q[2]))
	var h := await c._probe(ask)
	var pick := -1
	for i in 16:
		var a := TAU * i / 16.0 + 0.2
		if h[i] < 6.0 or absf(sin(a)) > 0.80: continue # not into the sea, nor across the runway
		if pick < 0 or h[i] < h[pick]: pick = i
	if pick < 0 or h[pick] > s.height - 60.0: return false
	var way := Vector2.from_angle(TAU * pick / 16.0 + 0.2)
	var n := 28
	ask.clear()
	for i in n + 1:
		var at := way * lerpf(345.0, out, i / float(n))
		var q := Unit.spot(p.frame, s.dir, at.x, at.y, 0.0)
		PlanetFrame._normalize(q)
		ask.append(Vector3(q[0], q[1], q[2]))
	h = await c._probe(ask)
	var high := PackedFloat32Array()
	for i in n + 1: high.append(maxf(h[i], 0.0) + (9.0 if i in [0, n] else 34.0))
	for go in 3: # ropes do not zigzag
		for i in range(1, n): high[i] = maxf(high[i], (high[i - 1] + high[i + 1]) * 0.5 - 12.0)
	var feet := []
	for i in range(0, n + 1, 2):
		var d := ask[i]
		var r := p.frame.radius
		var up := d * (r + high[i]) - axes.y * (r + s.height)
		tops.append(axes.transposed() * up)
		feet.append(high[i] - maxf(h[i], -4.0))
		if i > 0: runs.append(runs[-1] + tops[-1].distance_to(tops[-2]))
	long = runs[-1]
	_build(feet)
	return true


func _build(feet: Array) -> void:
	var b := player.campaign.builder
	var st: SurfaceTool = null
	var culture := player.campaign.culture
	for i in tops.size():
		var up := (tops[i] + Vector3(0, player.frame.radius, 0)).normalized()
		var t: float = feet[i] + 4.0
		if i == 0 or i == tops.size() - 1: # the stations
			st = culture._turn([[-t, 15.0, 0, 0], [-t + 5.0, 15.0, 1, 0], [-1.0, 14.0, 0, 1], [0.0, 17.0, 0, 0, 1], [3.0, 13.0, 0, 0, 1], [5.0, 0.1, 0, 0]], 8, tops[i] + up * 4.0, st)
			continue
		st = culture._turn([[-t, 3.4, 0, 0], [-t * 0.4, 2.0, 0, 0], [-0.5, 1.4, 0, 1], [0.6, 1.4, 0, 0, 1], [2.4, 0.1, 0, 0]], 4, tops[i], st)
	for q: float in [-1.0, 1.0]: # ropes, and the arms that carry them
		for i in tops.size() - 1:
			for k in 6: st = _rod(st, point(i, k / 6.0, q), point(i, (k + 1) / 6.0, q), 0.17)
		for i in range(1, tops.size() - 1): st = _rod(st, tops[i] - Vector3(0, 0.6, 0), point(i, 0.0, q * 1.15), 0.55)
	var mesh := culture._end(st)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	var cs := culture._turn([[-HANG - 2.6, 1.5, 0, 0], [-HANG - 2.4, 1.9, 0, 0, 1], [-HANG - 1.2, 2.0, 1, 0], [-HANG + 0.2, 1.9, 0, 1], [-HANG + 0.4, 1.8, 0, 0, 1], [-HANG + 0.9, 0.2, 0, 0], [0.2, 0.12, 0, 0], [0.4, 0.05, 0, 0]], 8)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = culture._end(cs)
	_mm.instance_count = int(long * 2.0 / GAP)
	var n := MultiMeshInstance3D.new()
	n.multimesh = _mm
	n.custom_aabb = AABB(Vector3(-4500, -4000, -4500), Vector3(9000, 5000, 9000))
	add_child(n)


func _rod(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> SurfaceTool:
	var way := (b - a).normalized()
	var side := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var up := side.cross(way)
	for i in 4:
		var o0: Vector3 = side * [1, 0, -1, 0][i] + up * [0, 1, 0, -1][i]
		var o1: Vector3 = side * [0, -1, 0, 1][i] + up * [1, 0, -1, 0][i]
		for v: Array in [[a, o0], [a, o1], [b, o1], [a, o0], [b, o1], [b, o0]]:
			st.set_normal(v[1])
			st.set_color(Color(0, 0, 1))
			st.set_uv(Vector2.ZERO)
			st.add_vertex((v[0] as Vector3) + (v[1] as Vector3) * r)
	return st


## A place on the rope: from pylon i toward the next, on the left (-1) or the right (1).
func point(i: int, t: float, q: float) -> Vector3:
	i = clampi(i, 0, tops.size() - 2)
	var a := tops[i]
	var b := tops[i + 1]
	var side := (b - a).cross(Vector3.UP).normalized() * SIDE * q
	return a.lerp(b, t) + side - Vector3(0, 4.0 * t * (1.0 - t) * a.distance_to(b) * 0.022, 0)


## Cabin k now, going up on one rope and down on the other.
func cabin(k: int) -> Vector3:
	var u := fposmod(clock * PACE + k * GAP, long * 2.0)
	var q := 1.0
	if u > long:
		u = long * 2.0 - u
		q = -1.0
	var i := 0
	while i < runs.size() - 2 and runs[i + 1] < u: i += 1
	return point(i, (u - runs[i]) / maxf(runs[i + 1] - runs[i], 1.0), q)


func update(dt: float) -> void:
	clock += dt
	transform = Transform3D(player.frame.basis() * player.campaign._axes(site), player.campaign.place(site))
	var me := transform.affine_inverse() * player.war.me()
	near = me.length() < 9000.0
	visible = me.length() < 16000.0
	if not near: return
	var f := player.flight
	var now := player.war.clock
	for k in _mm.instance_count:
		if dead.has(k) and (now < float(dead[k]) or now - float(dead[k]) > 40.0):
			dead.erase(k)
		var p := cabin(k)
		var gone := now - float(dead[k]) if dead.has(k) else 0.0
		if gone > 7.0:
			_mm.set_instance_transform(k, Folk.NOWHERE)
			continue
		var sway := Basis(Vector3.RIGHT, sin(clock * 0.9 + k) * 0.05 + gone * 1.4)
		_mm.set_instance_transform(k, Transform3D(sway, p - Vector3(0, 4.9 * gone * gone, 0)))
		if gone == 0.0 and f.mode == Flight.Mode.FLY and me.distance_to(p - Vector3(0, HANG + 1.0, 0)) < 5.0:
			_hit(k)
			player.hurt(16.0, player.war.me() + f.vel.normalized() * 4.0)
	if f.mode != Flight.Mode.FLY or f.altitude < 0.0: return
	for i in tops.size() - 1: # pylons, up to a little above the arms
		var d := Vector2(me.x - tops[i].x, me.z - tops[i].z).length()
		if i > 0 and d < 3.6 and me.y < tops[i].y + 1.5: f.wreck("Hit a pylon")
		elif i == 0 and d < 17.0 and me.y < tops[i].y + 6.0: f.wreck("Hit the cable station")


func _hit(k: int) -> void:
	dead[k] = player.war.clock
	var at := transform * (cabin(k) - Vector3(0, HANG, 0))
	player.war.fx.boom("air", at, 0.8)
	player.war.fx.heard.append(["burst", at, 1.0])
	player.law.did(player, "cabin", func() -> void:
		dead.erase(k), site)


## Your shot from a to b.
func struck(a: Vector3, b: Vector3) -> bool:
	if not near: return false
	var back := transform.affine_inverse()
	var p := back * a
	var q := back * b
	for k in _mm.instance_count:
		if dead.has(k): continue
		var c := cabin(k) - Vector3(0, HANG + 1.0, 0)
		if c.distance_squared_to(q) > 6400.0 or Geometry3D.get_closest_point_to_segment(c, p, q).distance_to(c) > 3.2: continue
		player.law.harm(player)
		_hit(k)
		return true
	return false


## A bomb went off here.
func blast(at: Vector3, wide: float) -> void:
	if not near: return
	var p := transform.affine_inverse() * at
	for k in _mm.instance_count: if not dead.has(k) and cabin(k).distance_to(p) < wide * 0.7: _hit(k)
