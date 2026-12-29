class_name Wards
extends RefCounted
## What keeps a town safe: a wall with towers, a moat, or a force field that shots cannot pass but you can.
## Gaps are left for the runway, the skyway and the railway.

const MORE := 64.0 # this far outside the streets
const MORE_CITY := 52.0
const HIGH := 24.0
const THICK := 5.0
const WET := 40.0
const RAIL := -90.0 # where the railway leaves, metres along the runway
const RAIL_CITY := -192.0
const SAY := {"wall": "a walled town", "moat": "a town behind a moat", "shield": "under a force field.  Shots cannot pass it, but you can"}

static var _water: ShaderMaterial


## The ring is an oval round the streets: half as wide, half as long.
static func oval(s: Campaign.Site) -> Vector2:
	return Vector2(s.lobes[0].z, s.lobes[0].w) + Vector2.ONE * (MORE_CITY if s.city else MORE)


static func edge(s: Campaign.Site) -> float:
	var o := oval(s)
	return maxf(o.x, o.y)


## Metres outside the ring, or inside it when less than 0.
static func out(s: Campaign.Site, p: Vector2) -> float:
	var o := oval(s)
	var k := (p / o).length()
	return p.length() * (1.0 - 1.0 / k) if k > 0.05 else -minf(o.x, o.y)


static func field(s: Campaign.Site) -> float:
	return edge(s) + 90.0


## Is this part of the ring left open?
static func gap(s: Campaign.Site, x: float, z: float) -> bool:
	if absf(x) < 48.0: return true
	return absf(z - (0.0 if s.city else 30.0)) < 15.0 or absf(z - (RAIL_CITY if s.city else RAIL)) < 11.0


## Is the force field on? Only while somebody is fighting here.
static func on(s: Campaign.Site, c: Campaign) -> bool:
	if c.only_ward == "shield": return true
	return s.ward == "shield" and s.state != "won" and (c.war.locals_hostile and s.state != "friend" or c._left(s.raiders) > 0)


static func build(s: Campaign.Site, b: Builder, radius: float) -> void:
	if s.ward == "": return
	var r := edge(s)
	var n := int(TAU * r / 13.0)
	var sh := Builder.Shape.new()
	var drop := func(p: Vector2) -> float: return -p.length_squared() / (2.0 * radius)
	var o := oval(s)
	var ring := func(i: float, far: float) -> Vector2: return Vector2.from_angle(TAU * i / n) * (o + Vector2.ONE * (far - r))
	if s.ward == "shield":
		var m := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = field(s)
		ball.height = ball.radius
		ball.is_hemisphere = true
		ball.radial_segments = 96
		ball.rings = 32
		m.mesh = ball
		var mat := ShaderMaterial.new()
		mat.shader = load("res://src/world/field.gdshader")
		mat.set_shader_parameter(&"r", ball.radius)
		m.material_override = mat
		m.scale = _field_scale(s)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.node.add_child(m)
		s.dome = m
		for i in 8: # the masts that hold it
			var p: Vector2 = Vector2.from_angle(TAU * (i + 0.5) / 8.0) * o
			sh.move = Transform3D(Basis.IDENTITY, Vector3(p.x, drop.call(p), p.y))
			b.walls(sh, b.ngon(8, 5.0), -8.0, 5.0, Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5))
			b.lid(sh, b.ngon(8, 5.0), 5.0, Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5))
			b.walls(sh, b.ngon(8, 1.3), 5.0, 30.0, Builder.ink(Builder.METAL))
			b.walls(sh, b.ngon(8, 2.3), 30.0, 33.0, Builder.ink(Builder.METAL, 0, 1.0))
			b.lid(sh, b.ngon(8, 2.3), 33.0, Builder.ink(Builder.METAL))
			s.posts.append(p)
		sh.move = Transform3D.IDENTITY
	elif s.ward == "wall":
		var stone := Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5)
		var was := true
		for i in n:
			var mid: Vector2 = ring.call(i + 0.5, r)
			var open := gap(s, mid.x, mid.y)
			if not open:
				var p := PackedVector2Array([ring.call(i, r + THICK * 0.5), ring.call(i + 1, r + THICK * 0.5), ring.call(i + 1, r - THICK * 0.5), ring.call(i, r - THICK * 0.5)])
				if Geometry2D.is_polygon_clockwise(p) != Geometry2D.is_polygon_clockwise(b.rect(1, 1)): p.reverse()
				sh.move = Transform3D(Basis.IDENTITY, Vector3(0, drop.call(mid), 0))
				b.walls(sh, p, -30.0, HIGH, stone)
				b.lid(sh, p, HIGH, stone)
			if open != was or not open and i % 12 == 0:
				var at: Vector2 = ring.call(i, r)
				if not gap(s, at.x * 1.0, at.y) or open != was:
					sh.move = Transform3D(Basis.IDENTITY, Vector3(at.x, drop.call(at), at.y))
					b.walls(sh, b.ngon(8, 6.0), -30.0, HIGH + 7.0, stone)
					b.walls(sh, b.ngon(8, 6.6), HIGH + 7.0, HIGH + 9.0, Builder.ink(Builder.METAL, 0, 0.8))
					b.lid(sh, b.ngon(8, 6.6), HIGH + 9.0, stone)
					s.posts.append(at)
			was = open
		sh.move = Transform3D.IDENTITY
	else:
		var stone := Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5)
		var wet := SurfaceTool.new()
		wet.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in n:
			var mid: Vector2 = ring.call(i + 0.5, r + WET * 0.5)
			if gap(s, mid.x, mid.y): continue
			var ends := [i, i + 1]
			var c: Array[Vector2] = [ring.call(i, r), ring.call(i + 1, r), ring.call(i + 1, r + WET), ring.call(i, r + WET)]
			for q: int in [0, 2, 1, 0, 3, 2]:
				wet.set_normal(Vector3.UP)
				wet.add_vertex(Vector3(c[q].x, drop.call(c[q]) + 0.9, c[q].y))
			var banks := [[r - 2.5, r], [r + WET, r + WET + 2.5]]
			for x: Array in banks: _block(sh, b, [ring.call(ends[0], x[1]), ring.call(ends[1], x[1]), ring.call(ends[1], x[0]), ring.call(ends[0], x[0])], drop.call(mid), 1.8, stone)
			for e: int in [0, 1]: # an end wall beside each gap
				var next: Vector2 = ring.call(i + 0.5 + (1.0 if e else -1.0), r + WET * 0.5)
				if gap(s, next.x, next.y): _block(sh, b, [ring.call(ends[e] + 0.09, r + WET), ring.call(ends[e] - 0.09, r + WET), ring.call(ends[e] - 0.09, r), ring.call(ends[e] + 0.09, r)], drop.call(mid), 1.8, stone)
		if _water == null:
			_water = ShaderMaterial.new()
			_water.shader = load("res://src/world/moat.gdshader")
		var w := MeshInstance3D.new()
		w.mesh = wet.commit()
		w.material_override = _water
		w.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.node.add_child(w)
	if sh.v.is_empty(): return
	var g := MeshInstance3D.new()
	g.mesh = sh.done(b.material)
	s.node.add_child(g)


static func _block(sh: Builder.Shape, b: Builder, c: Array, y: float, top: float, col: Color) -> void:
	var p := PackedVector2Array(c)
	if Geometry2D.is_polygon_clockwise(p) != Geometry2D.is_polygon_clockwise(b.rect(1, 1)): p.reverse()
	sh.move = Transform3D(Basis.IDENTITY, Vector3(0, y, 0))
	b.walls(sh, p, -6.0, top, col)
	b.lid(sh, p, top, col)
	sh.move = Transform3D.IDENTITY


static func _field_scale(s: Campaign.Site) -> Vector3:
	var o := (oval(s) + Vector2.ONE * 90.0) / field(s)
	return Vector3(o.x, 1.0, o.y)


## A shot from a to b, in the town's own space. Does the wall or the force field stop it?
static func stops(s: Campaign.Site, c: Campaign, a: Vector3, b: Vector3) -> bool:
	if s.ward == "shield":
		if s.dome == null or not on(s, c): return false
		var r := field(s)
		a /= _field_scale(s)
		b /= _field_scale(s)
		if (a.length() > r) == (b.length() > r): return false
		var hit := b.normalized() * r
		(s.dome.material_override as ShaderMaterial).set_shader_parameter(&"hit", hit)
		s.dome_hit = 1.0
		return true
	if s.ward != "wall": return false
	var da := out(s, Vector2(a.x, a.z))
	var db := out(s, Vector2(b.x, b.z))
	if da * db > 0.0 and minf(absf(da), absf(db)) > THICK * 0.5: return false
	var p := a.lerp(b, clampf(da / (da - db), 0.0, 1.0) if absf(da - db) > 0.01 else 0.0)
	return p.y + Vector2(p.x, p.z).length_squared() / (2.0 * c.frame.radius) < HIGH and not gap(s, p.x, p.z)


## What you can fly into. Returns what to say, or "".
static func bumps(s: Campaign.Site, l: Vector3, radius: float) -> String:
	if s.ward == "": return ""
	var y := l.y + Vector2(l.x, l.z).length_squared() / (2.0 * radius)
	var far := absf(out(s, Vector2(l.x, l.z)))
	if s.ward == "wall" and y < HIGH + 1.0 and y > -5.0 and far < THICK * 0.5 + 2.5 and not gap(s, l.x, l.z): return "Hit the city wall"
	if far < 12.0 and y < 34.0:
		for p: Vector2 in s.posts: if p.distance_to(Vector2(l.x, l.z)) < (8.5 if s.ward == "wall" else 4.0): return "Hit a tower of the wall" if s.ward == "wall" else "Hit a field mast"
	return ""


static func update(s: Campaign.Site, c: Campaign, dt: float) -> void:
	if s.dome == null: return
	s.dome_up = move_toward(s.dome_up, 1.0 if on(s, c) else 0.0, dt * 0.6)
	s.dome_hit = maxf(s.dome_hit - dt * 1.6, 0.0)
	s.dome.visible = s.dome_up > 0.01
	var m := s.dome.material_override as ShaderMaterial
	m.set_shader_parameter(&"up", s.dome_up)
	m.set_shader_parameter(&"hit_on", s.dome_hit)
