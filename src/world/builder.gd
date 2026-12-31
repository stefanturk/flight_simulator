class_name Builder
extends RefCounted
## Makes the buildings of a town from a seed. Each world has its own footprint, wall colours, and way of stacking floors.
## Colours of a mesh carry what it is made of: r = kind of window / 4, g = glow, b = surface / 15, a = which wall colour.

enum { PLASTER, CONCRETE, TILES, IRON, CLAY, SLATE, GRAVEL, ASPHALT, PAVING, STREET, RUNWAY, METAL, GLASS, LAMP, CAR, HEAD }
enum { NONE, HOLES, RIBBON, CURTAIN, SHOP }
const FLOOR := 3.4
const BAY := 3.2

var rng := RandomNumberGenerator.new()
var sides := 8
var turn_ := 0.0 # how far each part of a tower is turned from the one below
var fins := true
var coat := 0.0
var wall := Color(0.5, 0.48, 0.45)
var trim := Color(0.1, 0.7, 0.8)
var skin := PLASTER
var tower_win := RIBBON
var tiled := CLAY
var material := ShaderMaterial.new()


## A mesh in the making.
class Shape:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var move := Transform3D.IDENTITY

	## Corners run right then up, as seen from outside.
	func quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, normal: Vector3, col: Color, u0: Vector2, u1: Vector2) -> void:
		for q: Vector3 in [a, d, b, a, e, d]: v.append(move * q)
		var nn := move.basis * normal
		for i in 6: n.append(nn); c.append(col)
		uv.append_array(PackedVector2Array([u0, u1, Vector2(u1.x, u0.y), u0, Vector2(u0.x, u1.y), u1]))

	func tri(a: Vector3, b: Vector3, d: Vector3, normal: Vector3, col: Color) -> void:
		if (b - a).cross(d - a).dot(normal) > 0.0:
			var t := b
			b = d
			d = t
		var side := Vector3.UP.cross(normal).normalized() if absf(normal.y) < 0.95 else Vector3.RIGHT
		var up := normal.cross(side)
		for q: Vector3 in [a, b, d]:
			v.append(move * q)
			n.append(move.basis * normal)
			c.append(col)
			uv.append(Vector2(q.dot(side), q.dot(up)))

	## Rings of the same number of points, joined smoothly, and closed at both ends.
	func shell(rings: Array, col: Color) -> void:
		var many: int = rings[0].size()
		var mids := []
		for r: PackedVector3Array in rings:
			var o := Vector3.ZERO
			for q in r: o += q / many
			mids.append(o)
		var norm := func(i: int, k: int) -> Vector3:
			var r: PackedVector3Array = rings[i]
			var x := (r[(k + 1) % many] - r[(k + many - 1) % many]).cross(rings[mini(i + 1, rings.size() - 1)][k] - rings[maxi(i - 1, 0)][k]).normalized()
			return -x if x.dot(r[k] - mids[i]) < 0.0 else x
		for i in rings.size() - 1:
			for k in many:
				var l := (k + 1) % many
				for t: Array in [[[i, k], [i, l], [i + 1, l]], [[i, k], [i + 1, l], [i + 1, k]]]:
					var p := [rings[t[0][0]][t[0][1]], rings[t[1][0]][t[1][1]], rings[t[2][0]][t[2][1]]]
					var o := [norm.call(t[0][0], t[0][1]), norm.call(t[1][0], t[1][1]), norm.call(t[2][0], t[2][1])]
					var order := [0, 2, 1] if (p[1] - p[0]).cross(p[2] - p[0]).dot(o[0] + o[1] + o[2]) > 0.0 else [0, 1, 2]
					for q: int in order:
						v.append(move * (p[q] as Vector3))
						n.append(move.basis * (o[q] as Vector3))
						c.append(col)
						uv.append(Vector2(p[q].z, p[q].y))
		for e in 2:
			var r: PackedVector3Array = rings[-e]
			var way: Vector3 = (mids[0] - mids[1] if e == 0 else mids[-1] - mids[-2]).normalized()
			for k in range(1, many - 1): tri(r[0], r[k], r[k + 1], way, col)

	func done(m: Material) -> ArrayMesh:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_NORMAL] = n
		a[Mesh.ARRAY_COLOR] = c
		a[Mesh.ARRAY_TEX_UV] = uv
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(0, m)
		return mesh


static var _tex: Array[Texture2DArray] = []

func _init(world_seed: int, p_trim: Color) -> void:
	rng.seed = world_seed * 7 + 3
	sides = [4, 4, 4, 6, 8, 20, 3][rng.randi() % 7]
	turn_ = rng.randf_range(0.12, 0.5) * (1.0 if rng.randf() < 0.5 else -1.0) if rng.randf() < 0.4 else 0.0
	fins = rng.randf() < 0.65
	skin = [PLASTER, CONCRETE, TILES][rng.randi() % 3]
	tower_win = [RIBBON, CURTAIN, HOLES, RIBBON][rng.randi() % 4]
	tiled = CLAY if rng.randf() < 0.55 else SLATE
	var earthy := rng.randf() < 0.7
	wall = Color.from_hsv(rng.randf_range(0.03, 0.13) if earthy else rng.randf(), rng.randf_range(0.08, 0.26) if earthy else rng.randf_range(0.02, 0.06), rng.randf_range(0.48, 0.62))
	trim = p_trim
	if _tex.is_empty():
		for part in ["color", "shape"]:
			var imgs: Array[Image] = []
			for i in 9: imgs.append((load("res://assets/walls/%02d_%s.png" % [i, part]) as Texture2D).get_image())
			var arr := Texture2DArray.new()
			arr.create_from_images(imgs)
			_tex.append(arr)
	material.shader = load("res://src/world/building.gdshader")
	material.set_shader_parameter(&"wall", wall)
	material.set_shader_parameter(&"wall2", Color.from_hsv(fposmod(wall.h + rng.randf_range(-0.06, 0.06), 1.0), minf(wall.s * 1.7, 0.32), wall.v * 0.74))
	material.set_shader_parameter(&"trim", trim)
	material.set_shader_parameter(&"scan_color", _tex[0])
	material.set_shader_parameter(&"scan_shape", _tex[1])


func _done(st: SurfaceTool) -> ArrayMesh:
	var m := st.commit()
	m.surface_set_material(0, material)
	return m


static func ink(surface: int, win := NONE, glow := 0.0, tone := 0.0) -> Color:
	return Color(win / 4.0, glow, surface / 15.0, tone)


# ------------------------------------------------------------------ parts

## A footprint, in the order that makes walls face outward.
func ngon(n: int, r: float, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := -TAU * (i + 0.5) / n + turn
		out.append(Vector2(cos(a), sin(a)) * r)
	return out


func rect(hx: float, hz: float, at := Vector2.ZERO, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p: Vector2 in [Vector2(-hx, hz), Vector2(hx, hz), Vector2(hx, -hz), Vector2(-hx, -hz)]: out.append(at + p.rotated(turn))
	return out


## The same footprint with its corners cut off.
func cut(p: PackedVector2Array, much: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in p.size():
		var before := p[(i - 1 + p.size()) % p.size()]
		var after := p[(i + 1) % p.size()]
		out.append(p[i].lerp(before, much))
		out.append(p[i].lerp(after, much))
	return out


func grown(p: PackedVector2Array, by: float) -> PackedVector2Array: # by: metres outward
	var mid := Vector2.ZERO
	for q in p: mid += q / p.size()
	var out := PackedVector2Array()
	for q in p: out.append(q + (q - mid).normalized() * by)
	return out


func scaled(p: PackedVector2Array, k: float, turn := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in p: out.append((q * k).rotated(turn))
	return out


func walls(s: Shape, p: PackedVector2Array, y0: float, y1: float, col: Color, base := INF) -> void:
	if base == INF: base = y0
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var long := a.distance_to(b)
		var u := long
		if col.r > 0.0: u = maxf(roundf(long / BAY), 1.0) * BAY # whole windows only
		var nm := Vector3(-(b.y - a.y), 0, b.x - a.x).normalized()
		s.quad(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), nm, col, Vector2(i * 64.0 * BAY, y0 - base), Vector2(i * 64.0 * BAY + u, y1 - base))


func lid(s: Shape, p: PackedVector2Array, y: float, col: Color) -> void:
	for i in range(1, p.size() - 1):
		s.tri(Vector3(p[0].x, y, p[0].y), Vector3(p[i].x, y, p[i].y), Vector3(p[i + 1].x, y, p[i + 1].y), Vector3.UP, col)


func slab(s: Shape, p: PackedVector2Array, y0: float, y1: float, col: Color, under := false) -> void:
	walls(s, p, y0, y1, col)
	lid(s, p, y1, col)
	if under:
		for i in range(1, p.size() - 1):
			s.tri(Vector3(p[0].x, y0, p[0].y), Vector3(p[i].x, y0, p[i].y), Vector3(p[i + 1].x, y0, p[i + 1].y), Vector3.DOWN, col)


## A flat roof behind a low wall, with the machines that stand on real roofs.
func flat_roof(s: Shape, p: PackedVector2Array, y: float, col: Color, busy := 5) -> void:
	var high := y + 1.1
	var inner := grown(p, -0.45)
	walls(s, p, y, high, col)
	for i in p.size():
		var j := (i + 1) % p.size()
		var a := Vector3(p[i].x, high, p[i].y)
		var b := Vector3(p[j].x, high, p[j].y)
		var c := Vector3(inner[j].x, high, inner[j].y)
		var d := Vector3(inner[i].x, high, inner[i].y)
		s.tri(a, b, c, Vector3.UP, ink(METAL))
		s.tri(a, c, d, Vector3.UP, ink(METAL))
		var nm := Vector3(b.z - a.z, 0, a.x - b.x).normalized()
		s.quad(c - Vector3(0, 1.0, 0), d - Vector3(0, 1.0, 0), d, c, nm, col, Vector2.ZERO, Vector2(c.distance_to(d), 1.0))
	lid(s, inner, y + 0.1, ink(GRAVEL))
	var r := INF
	for q in p: r = minf(r, q.length())
	r *= 0.62
	for i in busy:
		var at := Vector2(rng.randf_range(-r, r), rng.randf_range(-r, r)) * 0.8
		match rng.randi() % 4:
			0, 1: # cooling units on feet, with a fan on top
				var w := rng.randf_range(0.8, 1.7)
				var tall := rng.randf_range(1.2, 2.2)
				slab(s, rect(w, w * 0.7, at), y + 0.4, y + 0.4 + tall, ink(IRON, NONE, 0.0, 0.5))
				lid(s, _moved(ngon(8, w * 0.5), at), y + 0.45 + tall, ink(ASPHALT))
			2: # a pipe with a cap
				slab(s, _moved(ngon(6, 0.35), at), y, y + rng.randf_range(1.6, 3.4), ink(METAL))
			3: # a duct
				slab(s, rect(rng.randf_range(2.0, 3.5), 0.45, at, rng.randi_range(0, 1) * PI * 0.5), y + 0.3, y + 1.1, ink(METAL))


func _moved(p: PackedVector2Array, by: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in p: out.append(q + by)
	return out


## Upright ribs between the windows.
func ribs(s: Shape, p: PackedVector2Array, y0: float, y1: float, every: int, deep: float, col: Color) -> void:
	for i in p.size():
		var a := p[i]
		var b := p[(i + 1) % p.size()]
		var bays := int(maxf(roundf(a.distance_to(b) / BAY), 1.0))
		var along := (b - a).normalized()
		var out := Vector2(-along.y, along.x)
		if out.dot(a + b) < 0.0: out = -out
		for k in range(0, bays + 1, every):
			var m := a.lerp(b, k / float(bays))
			walls(s, PackedVector2Array([m - along * 0.22 - out * 0.1, m - along * 0.22 + out * deep, m + along * 0.22 + out * deep, m + along * 0.22 - out * 0.1]), y0, y1, col)


# ------------------------------------------------------------------ buildings: [mesh, radius, height, how much it narrows]

func tower() -> Array:
	var s := Shape.new()
	var floors := rng.randi_range(17, 38)
	var r := clampf(floors * FLOOR * 0.15, 11.0, 17.0)
	var plan := rect(r * 0.82, r * rng.randf_range(0.56, 0.8)) if sides == 4 else ngon(maxi(sides, 3), r)
	if sides == 3: plan = cut(ngon(3, r * 1.15), 0.24)
	elif sides == 4 and rng.randf() < 0.5: plan = cut(plan, 0.14)
	var body := ink(skin, tower_win)
	var plain := ink(skin)
	var pale := ink(CONCRETE, NONE, 0.0, 0.5)
	walls(s, plan, -14.0, 0.0, ink(CONCRETE))
	var foot := scaled(plan, 1.22)
	walls(s, foot, -14.0, 0.0, ink(CONCRETE))
	walls(s, foot, 0.0, FLOOR * 2.0, ink(CONCRETE, SHOP))
	slab(s, grown(foot, 0.7), FLOOR * 2.0, FLOOR * 2.0 + 0.6, pale, true)
	flat_roof(s, foot, FLOOR * 2.0 + 0.6, pale, 0)
	var y := FLOOR * 2.0 + 0.6
	var part: Array = [[1.0], [0.62, 0.38], [0.5, 0.3, 0.2]][rng.randi() % 3 if floors > 22 else rng.randi() % 2]
	var k := 1.0
	var a := 0.0
	for i in part.size():
		var here := scaled(plan, k, a)
		var up := maxi(int(floors * float(part[i])), 3) * FLOOR
		walls(s, here, y, y + up, body)
		if fins: ribs(s, here, y, y + up + 0.6, 2, 0.75, ink(CONCRETE, NONE, 0.0, 0.5) if skin != CONCRETE else plain)
		y += up
		slab(s, grown(here, 0.5), y, y + 0.5, pale, true)
		walls(s, grown(here, 0.53), y + 0.18, y + 0.34, ink(METAL, NONE, 1.0)) # a thin line of light at every step
		y += 0.5
		if i < part.size() - 1:
			flat_roof(s, here, y, plain, 3)
			k *= 0.80
			a += turn_
			var core := scaled(plan, k * 0.94, a)
			walls(s, core, y, y + FLOOR, ink(IRON, NONE, 0.0, 0.5)) # a floor of machines
			y += FLOOR
			slab(s, grown(core, 0.8), y, y + 0.4, pale, true)
			y += 0.4
		else:
			flat_roof(s, here, y, plain, 5)
	var hut := scaled(plan, k * 0.45, a)
	walls(s, hut, y, y + 5.5, ink(IRON, NONE, 0.0, 0.5))
	flat_roof(s, hut, y + 5.5, pale, 2)
	for i in rng.randi_range(1, 3): # aerials with a red lamp
		var at := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * r * k * 0.22
		var tall := rng.randf_range(7.0, 20.0) if i == 0 else rng.randf_range(3.0, 7.0)
		slab(s, _moved(ngon(5, 0.16), at), y + 5.5, y + 5.5 + tall, ink(METAL))
		slab(s, _moved(ngon(5, 0.30), at), y + 5.5 + tall, y + 6.1 + tall, ink(LAMP, NONE, 0.5))
	return [s.done(material), r * 0.98, y + 6.0, 1.0 - k * 0.9]


## Homes: a slab of flats with balconies.
func flats() -> Array:
	var s := Shape.new()
	var floors := rng.randi_range(4, 11)
	var hx := BAY * rng.randi_range(3, 4)
	var hz := rng.randf_range(6.0, 7.5)
	var tone := 0.0 if rng.randf() < 0.6 else 1.0
	var coat_ := [PLASTER, PLASTER, CONCRETE][rng.randi() % 3] as int
	var plan := rect(hx, hz)
	walls(s, plan, -14.0, 0.0, ink(CONCRETE))
	walls(s, plan, 0.0, FLOOR, ink(CONCRETE, SHOP, 0.0, 0.5))
	slab(s, grown(plan, 0.25), FLOOR, FLOOR + 0.25, ink(CONCRETE, NONE, 0.0, 0.5), true)
	var top := FLOOR * floors
	walls(s, plan, FLOOR + 0.0, top, ink(coat_, HOLES, 0.0, tone), 0.0)
	var bays := int(roundf(hx * 2.0 / BAY))
	for side: float in [-1.0, 1.0]:
		for b in bays:
			if b % 3 == 1 and side > 0.0: continue
			if b % 2 == 0 and side < 0.0: continue
			for f in range(1, floors):
				var x := -hx + (b + 0.5) * BAY
				var y := f * FLOOR + 0.05
				var z := side * (hz + 0.7)
				slab(s, rect(1.45, 0.75, Vector2(x, z)), y, y + 0.18, ink(CONCRETE, NONE, 0.0, 0.5), true)
				var rail := rect(1.45, 0.75, Vector2(x, z))
				walls(s, rail, y + 0.18, y + 1.1, ink(METAL, NONE, 0.0, 0.5) if (b + f) % 5 else ink(coat_, NONE, 0.0, tone))
	flat_roof(s, plan, top, ink(coat_, NONE, 0.0, tone), 6)
	var hut := rect(2.2, 2.6, Vector2(hx * 0.4, 0))
	walls(s, hut, top, top + 3.2, ink(coat_, NONE, 0.0, tone))
	flat_roof(s, hut, top + 3.2, ink(CONCRETE), 0)
	return [s.done(material), (hx + hz) * 0.54, top + 1.5, 0.0]


## A family home with a pitched roof.
func house() -> Array:
	var s := Shape.new()
	var hx: float = BAY * [1.5, 2.0, 2.0][rng.randi() % 3]
	var hz := rng.randf_range(3.6, 4.6)
	var top := FLOOR * rng.randi_range(1, 2)
	var tone := [0.0, 0.0, 1.0][rng.randi() % 3] as float
	_gabled(s, hx, hz, top, rng.randf_range(0.62, 0.95), ink(PLASTER, HOLES, 0.0, tone), ink(tiled))
	if rng.randf() < 0.6: # a wing to one side
		s.move = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(hx * 0.35, 0, hz * 0.7))
		_gabled(s, hz * 0.95, 2.6, FLOOR, 0.7, ink(PLASTER, HOLES, 0.0, tone), ink(tiled))
		s.move = Transform3D.IDENTITY
	var c := Vector2(-hx * 0.5, hz * 0.25)
	slab(s, rect(0.45, 0.45, c), top, top + hz * 0.8 + 1.5, ink(CONCRETE, NONE, 0.0, 1.0))
	return [s.done(material), (hx + hz) * 0.5, top + hz * 0.75, 0.35]


func _gabled(s: Shape, hx: float, hz: float, top: float, pitch: float, col: Color, roof: Color) -> void:
	var plan := rect(hx, hz)
	walls(s, plan, -8.0, 0.0, ink(CONCRETE))
	walls(s, plan, 0.0, top, col)
	var ridge := top + hz * pitch
	var bare := col
	bare.r = 0.0
	for e: float in [-1.0, 1.0]: s.tri(Vector3(e * hx, top, -hz), Vector3(e * hx, top, hz), Vector3(e * hx, ridge, 0), Vector3(e, 0, 0), bare)
	var over := 0.55
	var ex := hx + over
	var ez := hz + over
	var low := top - over * pitch
	var slope := Vector2(ez, ridge - low).length()
	for z: float in [-1.0, 1.0]:
		var nm := Vector3(0, ez, z * (ridge - low)).normalized()
		var up := Vector3(0, 0.16, 0)
		s.quad(Vector3(-ex * z, low, z * ez) + up, Vector3(ex * z, low, z * ez) + up, Vector3(ex * z, ridge, 0) + up, Vector3(-ex * z, ridge, 0) + up, nm, roof, Vector2(0, 0), Vector2(ex * 2.0, slope))
		s.quad(Vector3(ex * z, low, z * ez), Vector3(-ex * z, low, z * ez), Vector3(-ex * z, ridge, 0), Vector3(ex * z, ridge, 0), -nm, ink(CONCRETE), Vector2(0, 0), Vector2(ex * 2.0, slope))
		s.quad(Vector3(-ex * z, low, z * ez), Vector3(ex * z, low, z * ez), Vector3(ex * z, low, z * ez) + up, Vector3(-ex * z, low, z * ez) + up, Vector3(0, 0, z), ink(METAL), Vector2.ZERO, Vector2(ex * 2.0, 0.16))


## A hangar with a round iron roof and tall doors.
func hangar() -> Array:
	var s := Shape.new()
	var hx := rng.randf_range(11.0, 14.0)
	var hz := rng.randf_range(15.0, 19.0)
	var low := 4.5
	var rise := hx * 0.62
	walls(s, rect(hx, hz), -14.0, 0.0, ink(CONCRETE))
	walls(s, rect(hx, hz), 0.0, low, ink(IRON))
	var n := 14
	var at := func(i: int) -> Vector2: return Vector2(-cos(PI * i / n) * hx, low + sin(PI * i / n) * rise)
	var gone := 0.0
	for i in n:
		var a: Vector2 = at.call(i)
		var b: Vector2 = at.call(i + 1)
		var nm := Vector3(-(b.y - a.y), b.x - a.x, 0).normalized()
		var step := a.distance_to(b)
		# seen from outside, "up" the roof is toward the ridge on both sides
		if i < n / 2: s.quad(Vector3(a.x, a.y, -hz - 0.4), Vector3(a.x, a.y, hz + 0.4), Vector3(b.x, b.y, hz + 0.4), Vector3(b.x, b.y, -hz - 0.4), nm, ink(IRON), Vector2(0, gone), Vector2(hz * 2.0, gone + step))
		else: s.quad(Vector3(b.x, b.y, hz + 0.4), Vector3(b.x, b.y, -hz - 0.4), Vector3(a.x, a.y, -hz - 0.4), Vector3(a.x, a.y, hz + 0.4), nm, ink(IRON), Vector2(0, gone), Vector2(hz * 2.0, gone + step))
		gone += step
		for e: float in [-1.0, 1.0]:
			s.tri(Vector3(0, low, e * hz), Vector3(a.x, a.y, e * hz), Vector3(b.x, b.y, e * hz), Vector3(0, 0, e), ink(IRON, NONE, 0.0, 0.5))
			slab(s, rect(0.18, 0.12, Vector2(a.x * 0.98, e * (hz + 0.1))), low, maxf(a.y - 0.3, low + 0.01), ink(METAL))
	for e: float in [-1.0, 1.0]: # sliding doors
		for i in 4:
			var x := (i - 1.5) * hx * 0.36
			walls(s, rect(hx * 0.175, 0.15, Vector2(x, e * (hz + 0.12 + 0.12 * (i % 2)))), 0.0, low + rise * 0.55, ink(METAL, NONE, 0.0, 0.5))
	for i in 5: slab(s, _moved(ngon(8, 0.7), Vector2(0, (i - 2) * hz * 0.38)), low + rise - 0.3, low + rise + 0.9, ink(METAL))
	return [s.done(material), (hx + hz) * 0.52, low + rise, 0.35]


## A great ribbed dome with a ring of windows.
func dome() -> Array:
	var s := Shape.new()
	var r := rng.randf_range(14.0, 18.0)
	var n := 24
	walls(s, ngon(n, r), -14.0, 0.0, ink(CONCRETE))
	walls(s, ngon(n, r), 0.0, FLOOR * 2.0, ink(CONCRETE, SHOP))
	slab(s, ngon(n, r + 0.9), FLOOR * 2.0, FLOOR * 2.0 + 0.7, ink(CONCRETE, NONE, 0.0, 0.5), true)
	walls(s, ngon(n, r + 0.93), FLOOR * 2.0 + 0.25, FLOOR * 2.0 + 0.42, ink(METAL, NONE, 1.0))
	var base := FLOOR * 2.0 + 0.7
	var rows := 9
	for j in rows:
		var a0 := PI * 0.5 * j / rows
		var a1 := PI * 0.5 * (j + 1) / rows
		var p := ngon(n, r * cos(a0) * 0.98)
		var q := ngon(n, maxf(r * cos(a1) * 0.98, 0.02))
		var y0 := base + r * 0.72 * sin(a0)
		var y1 := base + r * 0.72 * sin(a1)
		for i in n:
			var k := (i + 1) % n
			var a := Vector3(p[i].x, y0, p[i].y)
			var b := Vector3(p[k].x, y0, p[k].y)
			var c := Vector3(q[k].x, y1, q[k].y)
			var d := Vector3(q[i].x, y1, q[i].y)
			var nm := -(b - a).cross(d - a).normalized()
			if nm.dot(a + c) < 0.0: nm = -nm
			var wide := a.distance_to(b)
			s.quad(a, b, c, d, nm, ink(GLASS if i % 4 == 1 and j > 0 and j < 7 else METAL, NONE, 0.0, 0.0 if i % 2 else 0.5), Vector2(0, j * 2.6), Vector2(wide, j * 2.6 + 2.6))
	return [s.done(material), r * 1.0, base + r * 0.72, 0.5]


## Tanks for fuel, side by side.
func tanks() -> Array:
	var s := Shape.new()
	var tall := rng.randf_range(9.0, 14.0)
	for i in 3:
		var at := Vector2(cos(i * TAU / 3.0), sin(i * TAU / 3.0)) * 6.4
		var p := _moved(ngon(20, 5.0), at)
		walls(s, p, -14.0, tall, ink(METAL, NONE, 0.0, 0.0 if i else 1.0))
		for y in range(3, int(tall), 3): walls(s, _moved(ngon(20, 5.08), at), y, y + 0.2, ink(METAL, NONE, 0.0, 0.5))
		var q := _moved(ngon(20, 0.4), at)
		for j in 20:
			var k := (j + 1) % 20
			var a := Vector3(p[j].x, tall, p[j].y)
			var b := Vector3(p[k].x, tall, p[k].y)
			var d := Vector3(q[j].x, tall + 1.3, q[j].y)
			var nm := (b - a).cross(d - a).normalized()
			if nm.y < 0.0: nm = -nm
			s.quad(a, b, Vector3(q[k].x, tall + 1.3, q[k].y), d, nm, ink(METAL), Vector2.ZERO, Vector2(1.5, 5))
	return [s.done(material), 10.6, tall + 1.0, 0.0]


## The control tower beside the runway.
func mast() -> Array:
	var s := Shape.new()
	var h := rng.randf_range(34.0, 48.0)
	walls(s, ngon(8, 3.4), -14.0, h, ink(CONCRETE))
	for i in 8: slab(s, _moved(rect(0.2, 0.2), ngon(8, 3.5)[i]), 0.0, h, ink(CONCRETE, NONE, 0.0, 0.5))
	slab(s, ngon(8, 6.4), h, h + 0.6, ink(CONCRETE, NONE, 0.0, 0.5), true)
	walls(s, ngon(8, 6.3), h + 1.5, h + 1.62, ink(METAL))
	for i in 8: slab(s, _moved(rect(0.05, 0.05), ngon(8, 6.3)[i]), h + 0.6, h + 1.6, ink(METAL))
	walls(s, ngon(8, 4.9), h + 0.6, h + 0.6 + FLOOR, ink(METAL, CURTAIN, 0.0, 0.5))
	slab(s, ngon(8, 5.6), h + 0.6 + FLOOR, h + 1.3 + FLOOR, ink(METAL, NONE, 0.0, 0.5), true)
	walls(s, ngon(8, 5.63), h + 0.8 + FLOOR, h + 0.95 + FLOOR, ink(METAL, NONE, 1.0))
	var y := h + 1.3 + FLOOR
	slab(s, _moved(ngon(5, 0.14), Vector2(1.5, 1.0)), y, y + 9.0, ink(METAL))
	slab(s, _moved(ngon(5, 0.3), Vector2(1.5, 1.0)), y + 9.0, y + 9.6, ink(LAMP, NONE, 0.5))
	slab(s, _moved(ngon(10, 1.3), Vector2(-1.6, -0.8)), y, y + 1.6, ink(PLASTER, NONE, 0.0, 0.5))
	return [s.done(material), 5.0, y, 0.0]


# ------------------------------------------------------------------ small things

func lamp() -> ArrayMesh:
	var s := Shape.new()
	slab(s, ngon(5, 0.11), 0.0, 8.0, ink(METAL))
	slab(s, rect(0.06, 0.9, Vector2(0, 0.8)), 7.9, 8.0, ink(METAL), true)
	slab(s, rect(0.16, 0.42, Vector2(0, 1.7)), 7.78, 7.98, ink(LAMP), true)
	return s.done(material)


## A row of rounded rings, one behind the other: [z, half width, bottom, top].
func _hull(s: Shape, rows: Array, col: Color, square := 0.5, n := 14) -> void:
	var rings := []
	for r: Array in rows:
		var ring := PackedVector3Array()
		for k in n:
			var a := TAU * (k + 0.5) / n
			ring.append(Vector3(signf(cos(a)) * pow(absf(cos(a)), square) * float(r[1]), (float(r[2]) + float(r[3])) * 0.5 + signf(sin(a)) * pow(absf(sin(a)), square) * (float(r[3]) - float(r[2])) * 0.5, r[0]))
		rings.append(ring)
	s.shell(rings, col)


func _wheel(s: Shape, x: float, z: float, r: float, wide: float) -> void:
	var out := signf(x)
	var o := Vector3(x + out * wide * 0.5, r, z)
	for i in 14:
		var p := Vector3(0, cos(i * TAU / 14), sin(i * TAU / 14))
		var q := Vector3(0, cos((i + 1) * TAU / 14), sin((i + 1) * TAU / 14))
		s.tri(o, o + p * r, o + q * r, Vector3(out, 0, 0), ink(ASPHALT))
		s.tri(o + Vector3(out * 0.012, 0, 0), o + p * r * 0.62 + Vector3(out * 0.012, 0, 0), o + q * r * 0.62 + Vector3(out * 0.012, 0, 0), Vector3(out, 0, 0), ink(METAL, NONE, 0.0, 0.5 if i % 2 else 0.0))
		var back := Vector3(-out * wide, 0, 0)
		s.tri(o + p * r, o + q * r, o + q * r + back, (p + q).normalized(), ink(ASPHALT))
		s.tri(o + p * r, o + q * r + back, o + p * r + back, (p + q).normalized(), ink(ASPHALT))
		s.tri(o + Vector3(-out * wide * 0.25, 0.05, 0), o + Vector3(-out * wide * 0.25, 0.05, 0) + p * r * 1.24, o + Vector3(-out * wide * 0.25, 0.05, 0) + q * r * 1.24, Vector3(out, 0, 0), ink(GLASS)) # the arch


func car(lit := false) -> ArrayMesh:
	var s := Shape.new()
	if lit: _lights(s, 0.60, 2.13)
	_hull(s, [[-2.2, 0.60, 0.40, 0.60], [-2.12, 0.80, 0.30, 0.69], [-1.7, 0.90, 0.24, 0.77], [-0.9, 0.93, 0.22, 0.85], [0.5, 0.94, 0.22, 0.90], [1.6, 0.92, 0.25, 0.92], [2.1, 0.82, 0.32, 0.86], [2.2, 0.66, 0.44, 0.76]], ink(CAR), 0.42)
	_hull(s, [[-1.02, 0.64, 0.78, 0.86], [-0.42, 0.75, 0.78, 1.24], [-0.05, 0.75, 0.78, 1.38], [0.8, 0.75, 0.78, 1.39], [1.35, 0.71, 0.78, 1.22], [1.85, 0.62, 0.78, 0.92]], ink(GLASS), 0.62)
	_hull(s, [[-0.22, 0.52, 1.30, 1.345], [-0.05, 0.60, 1.31, 1.415], [0.75, 0.60, 1.31, 1.425], [1.0, 0.52, 1.28, 1.36]], ink(CAR), 0.6)
	for x: float in [-1.0, 1.0]:
		slab(s, rect(0.10, 0.07, Vector2(x * 0.98, -0.62)), 0.88, 1.0, ink(CAR), true)
		slab(s, rect(0.02, 0.05, Vector2(x * 0.735, 0.42)), 0.88, 1.34, ink(CAR)) # between the doors
		for z: float in [-1.36, 1.36]: _wheel(s, x * 0.80, z, 0.34, 0.24)
	slab(s, rect(0.42, 0.02, Vector2(0, -2.19)), 0.38, 0.50, ink(GLASS)) # the grille
	lid(s, rect(0.86, 2.05), 0.03, ink(ASPHALT)) # it is dark underneath
	return s.done(material)


## The same car from far away: its outline, its glass and no more.
func far_car() -> ArrayMesh:
	var s := Shape.new()
	_hull(s, [[-2.2, 0.62, 0.36, 0.62], [-1.7, 0.90, 0.22, 0.77], [1.6, 0.92, 0.22, 0.91], [2.2, 0.68, 0.40, 0.78]], ink(CAR), 0.42, 6)
	_hull(s, [[-1.02, 0.64, 0.78, 0.86], [-0.05, 0.72, 0.78, 1.40], [0.8, 0.72, 0.78, 1.41], [1.85, 0.62, 0.78, 0.92]], ink(GLASS), 0.62, 6)
	for x: float in [-1.0, 1.0]: slab(s, rect(0.06, 1.75, Vector2(x * 0.84, 0)), 0.0, 0.40, ink(ASPHALT)) # its wheels and the dark between them
	return s.done(material)


## A small light beside the runway.
func edge_light() -> ArrayMesh:
	var s := Shape.new()
	slab(s, ngon(8, 0.22), 0.0, 0.06, ink(METAL))
	slab(s, ngon(6, 0.07), 0.06, 0.34, ink(METAL, NONE, 0.0, 1.0))
	slab(s, ngon(8, 0.13), 0.34, 0.50, ink(LAMP))
	return s.done(material)


## What stands on a pavement: 0 bench and bin, 1 a planter, 2 a shelter where people wait.
func furniture(kind: int) -> ArrayMesh:
	var s := Shape.new()
	match kind:
		0:
			for i in 4: slab(s, rect(0.055, 0.95, Vector2(-0.18 + i * 0.13, 0)), 0.44, 0.48, ink(CLAY), true)
			for i in 3: slab(s, rect(0.02, 0.95, Vector2(0.30 + i * 0.02, 0)), 0.56 + i * 0.13, 0.65 + i * 0.13, ink(CLAY), true)
			for z: float in [-0.8, 0.8]:
				slab(s, rect(0.24, 0.03, Vector2(0.05, z)), 0.0, 0.44, ink(METAL, NONE, 0.0, 0.5))
				slab(s, rect(0.02, 0.03, Vector2(0.36, z)), 0.0, 0.92, ink(METAL, NONE, 0.0, 0.5))
			slab(s, _moved(ngon(10, 0.24), Vector2(0.1, 1.7)), 0.0, 0.85, ink(METAL, NONE, 0.0, 0.5))
			slab(s, _moved(ngon(10, 0.27), Vector2(0.1, 1.7)), 0.85, 0.92, ink(METAL))
		1:
			slab(s, rect(0.6, 1.5), 0.0, 0.55, ink(CONCRETE, NONE, 0.0, 0.5))
			slab(s, rect(0.5, 1.4), 0.55, 0.57, ink(GRAVEL))
		2:
			for z: float in [-1.7, 1.7]: slab(s, rect(0.05, 0.05, Vector2(0.75, z)), 0.0, 2.5, ink(METAL, NONE, 0.0, 0.5))
			slab(s, rect(0.02, 1.65, Vector2(0.75, 0)), 0.25, 2.3, ink(GLASS))
			slab(s, rect(0.65, 0.02, Vector2(0.1, 1.72)), 0.25, 2.3, ink(GLASS))
			slab(s, rect(0.95, 1.95, Vector2(0.0, 0)), 2.5, 2.62, ink(METAL), true)
			slab(s, rect(0.1, 1.9, Vector2(-0.93, 0)), 2.44, 2.50, ink(LAMP), true)
			slab(s, rect(0.2, 1.3, Vector2(0.5, 0)), 0.42, 0.48, ink(CLAY), true)
	return s.done(material)


## Headlamps in front (-z) and red ones behind.
func _lights(s: Shape, y: float, z: float) -> void:
	for x: float in [-0.62, 0.62]:
		s.quad(Vector3(x + 0.2, y - 0.08, -z - 0.03), Vector3(x - 0.2, y - 0.08, -z - 0.03), Vector3(x - 0.2, y + 0.08, -z - 0.03), Vector3(x + 0.2, y + 0.08, -z - 0.03), Vector3(0, 0, -1), ink(HEAD), Vector2.ZERO, Vector2.ONE)
		s.quad(Vector3(x - 0.2, y - 0.08, z + 0.03), Vector3(x + 0.2, y - 0.08, z + 0.03), Vector3(x + 0.2, y + 0.08, z + 0.03), Vector3(x - 0.2, y + 0.08, z + 0.03), Vector3(0, 0, 1), ink(HEAD, NONE, 0.0, 1.0), Vector2.ZERO, Vector2.ONE)


func truck() -> ArrayMesh:
	var s := Shape.new()
	slab(s, rect(1.2, 1.0, Vector2(0, -4.6)), 0.5, 2.9, ink(CAR), true)
	slab(s, rect(1.02, 0.1, Vector2(0, -5.62)), 1.7, 2.6, ink(GLASS))
	slab(s, rect(1.28, 3.9, Vector2(0, 0.6)), 1.0, 3.7, ink(METAL, NONE, 0.0, 1.0), true)
	walls(s, rect(1.3, 3.92, Vector2(0, 0.6)), 1.5, 1.62, ink(METAL, NONE, 1.0))
	for x: float in [-1.05, 1.05]:
		for z: float in [-4.6, -1.0, 2.4, 3.6]:
			var o := Vector3(x + signf(x) * 0.24, 0.5, z)
			for i in 10: s.tri(o, o + Vector3(0, cos(i * TAU / 10), sin(i * TAU / 10)) * 0.5, o + Vector3(0, cos((i + 1) * TAU / 10), sin((i + 1) * TAU / 10)) * 0.5, Vector3(signf(x), 0, 0), ink(ASPHALT))
	_lights(s, 0.9, 5.65)
	return s.done(material)


# ------------------------------------------------------------------ round shapes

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
			var c := Color(rings[k][2], rings[k][3], coat / 15.0, 0.0)
			for j: int in [0, 1, 2, 0, 2, 3]: # clockwise from outside, or you would see the inside of the far wall
				var smooth_n := nm
				if n >= 16: smooth_n = (Vector3(p[j].x - at.x, 0, (p[j].z - at.z) / squash).normalized() + Vector3(0, nm.y, 0)).normalized()
				st.set_normal(smooth_n)
				st.set_color(c)
				st.set_uv(Vector2((i + (1 if j in [1, 2] else 0)) * w0, p[j].y - at.y))
				st.add_vertex(p[j])
	return st


## What is left of a building: broken slabs in a heap, about 1 m across at size 1.
func heap() -> ArrayMesh:
	var st: SurfaceTool = null
	coat = 1.0
	for i in 26:
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * 0.95
		var r := rng.randf_range(0.10, 0.30)
		var h := (1.0 - d * 0.75) * rng.randf_range(0.10, 0.42)
		st = lathe([[-0.2, r, 0, 0], [h, r * rng.randf_range(0.6, 1.0), 0, 0], [h + 0.02, 0.01, 0, 0]], rng.randi_range(3, 5), rng.randf_range(-0.5, 0.5), rng.randf_range(0.4, 1.0), Vector3(cos(a) * d, 0, sin(a) * d), st)
	coat = 0.0
	return _done(st)


## The landing strip, bent to follow the round ground. Its paint and lamps are drawn by the shader.
func runway(length: float, wide: float, radius: float) -> ArrayMesh:
	var s := Shape.new()
	strip(s, Vector2(0, -length * 0.5), Vector2(0, length * 0.5), wide + 6.0, 0.22, ink(RUNWAY, NONE, 0.0, length / 2550.0), radius) # the paint needs to know how long it is
	return s.done(material)


## A flat band on the round ground from a to b. UV = metres from its middle line, metres along.
func strip(s: Shape, a: Vector2, b: Vector2, wide: float, y: float, col: Color, radius: float) -> void:
	var long := a.distance_to(b)
	var n := int(ceilf(long / 28.0))
	var way := (b - a) / long
	var side := Vector2(-way.y, way.x) * wide * 0.5
	var at := func(p: Vector2) -> Vector3: return Vector3(p.x, y - p.length_squared() / (2.0 * radius), p.y)
	for i in n:
		var p := a + way * long * i / n
		var q := a + way * long * (i + 1) / n
		var u := Vector2(-wide * 0.5, long * i / n)
		var w := Vector2(wide * 0.5, long * (i + 1) / n)
		s.quad(at.call(p - side), at.call(p + side), at.call(q + side), at.call(q - side), Vector3.UP, col, Vector2(-u.x, u.y), Vector2(-w.x, w.y))
