class_name Culture
extends RefCounted
## How the people of each world build. Nine ways, each in the world's own colours, on the ground, on peaks, in the sky, or under the sea.

const STYLE := ["old", "domes", "hives", "pagodas", "saucers", "shards", "onions", "drums", "ziggurats", "pagodas", "domes", "saucers", "hives", "onions", "shards", "drums", "saucers", "ziggurats", "onions", "old", "domes", "pagodas", "ziggurats", "drums", "shards", "hives", "saucers", "shards", "old"]
const CLOUD := [1, 5, 8, 12, 16, 18, 21, 24, 27]
const SUNKEN := [2, 4, 6, 9, 10, 13, 17, 20, 26]
const PEAK := [3, 5, 11, 14, 15, 16, 19, 20, 22, 23]
const CAVE := [22, 6, 11] # a town inside a hollow mountain
const TURTLE := [26, 4] # a town on something that swims
const GREEN := [3, 14, 16, 21] # trees on every roof
const PODS := ["saucers", "domes", "shards", "onions"] # their cars hover

var b: Builder
var style := "old"
var mat := ShaderMaterial.new()
var _coat := 0.0


static func of(number: int) -> String:
	return STYLE[clampi(number, 0, STYLE.size() - 1)]


static func police(number: int) -> Color:
	return Color.from_hsv(fposmod(0.62 + number * 0.29, 1.0), 0.9, 1.0) if number > 0 else Color(0.12, 0.35, 1.0)


func _init(builder: Builder, star: Galaxy.Star) -> void:
	b = builder
	style = of(star.number)
	mat.shader = load("res://src/world/culture.gdshader")
	var n := star.number
	var hue := fposmod(n * 0.382 + 0.07, 1.0)
	var wall := {"domes": Color.from_hsv(hue, 0.10, 0.86), "hives": Color.from_hsv(0.04 + 0.05 * (n % 3), 0.50, 0.46), "pagodas": Color.from_hsv(hue, 0.42, 0.44), "saucers": Color.from_hsv(hue, 0.06, 0.88),
		"shards": Color.from_hsv(hue, 0.42, 0.40), "onions": Color.from_hsv(hue, 0.26, 0.76), "drums": Color.from_hsv(hue, 0.22, 0.34), "ziggurats": Color.from_hsv(0.09 + 0.03 * (n % 4), 0.30, 0.58)}.get(style, Color(0.6, 0.58, 0.55)) as Color
	var roof := {"pagodas": Color.from_hsv(fposmod(hue + 0.5, 1.0), 0.60, 0.24), "onions": Color.from_hsv(fposmod(hue + 0.38, 1.0), 0.70, 0.50), "saucers": Color.from_hsv(fposmod(hue + 0.45, 1.0), 0.62, 0.55), "domes": Color.from_hsv(fposmod(hue + 0.2, 1.0), 0.45, 0.62), "drums": Color.from_hsv(fposmod(hue + 0.3, 1.0), 0.65, 0.42)}.get(style, wall.darkened(0.35)) as Color
	if roof.h > 0.55 and roof.h < 0.76: roof.h = fposmod(roof.h + 0.36, 1.0) # strong blue looks like plastic
	roof.s *= 0.72
	mat.set_shader_parameter(&"wall", wall)
	mat.set_shader_parameter(&"ivy", 1.0 if n in GREEN else 0.0)
	mat.set_shader_parameter(&"flora", star.soft_flora())
	mat.set_shader_parameter(&"roof", roof)
	mat.set_shader_parameter(&"trim", b.trim)
	mat.set_shader_parameter(&"gloss", {"shards": 0.9, "saucers": 0.55, "onions": 0.45, "drums": 0.4}.get(style, 0.1))
	mat.set_shader_parameter(&"round_win", 1.0 if style in ["domes", "hives", "saucers", "onions"] else 0.0)
	var skin := {"hives": "aerial_rocks_02", "ziggurats": "rock_face_03", "shards": "rock_face_03"}.get(style, "") as String
	var all := DirAccess.get_files_at("res://assets/textures") if skin != "" else PackedStringArray()
	mat.set_shader_parameter(&"grain", load("res://assets/walls/0%d_color.png" % (n % 9)))
	for f in all: if f.begins_with(skin) and "diff" in f and not f.ends_with(".import"): mat.set_shader_parameter(&"grain", load("res://assets/textures/" + f))


func _end(st: SurfaceTool) -> ArrayMesh:
	var m := st.commit()
	m.surface_set_material(0, mat)
	return m


## rings: [height, radius, window wall, glow, second colour]
func _turn(rings: Array, n: int, at := Vector3.ZERO, st: SurfaceTool = null, twist := 0.0) -> SurfaceTool:
	for i in rings.size() - 1: # each stretch in its own colour
		var a: Array = rings[i]
		b.coat = 15.0 if a.size() > 4 and a[4] > 0 else 0.0
		st = b.lathe([a, rings[i + 1]], n, 0.0, 1.0, at, st)
	b.coat = 0.0
	return st


func _dome(r: float, tall: float, at := Vector3.ZERO, st: SurfaceTool = null, n := 20) -> SurfaceTool:
	var rings := [[-3.0, r, 0, 0], [0.0, r, 1, 0]]
	for i in 8:
		var a := (i + 1) / 8.0 * PI * 0.5
		rings.append([tall * sin(a), maxf(r * cos(a), 0.05), 1 if i < 5 else 0, 0, 0 if i < 5 else 1])
	return _turn(rings, n, at, st)


## The seat of a world's government: steps, a ring of columns before tall windows, four gabled entrances,
## a great ribbed dome of gold plates with small windows in it, a lantern on top, and four thin towers.
const RIBS := 16
static var golds: Array[ShaderMaterial] = [] # the palaces' own materials, which campaign.gd tells when it gets dark
func palace(r: float, h: float) -> Array:
	var rings := [[-14.0, r, 0, 0], [h * 0.02, r, 0, 0], [h * 0.02, r * 0.98, 0, 0], [h * 0.04, r * 0.98, 0, 0], [h * 0.04, r * 0.96, 0, 0], [h * 0.06, r * 0.96, 0, 0], [h * 0.06, r * 0.84, 1, 0],
		[h * 0.235, r * 0.84, 0, 0], [h * 0.235, r * 0.92, 0, 0], [h * 0.25, r * 0.92, 0, 1], [h * 0.255, r * 0.94, 0, 0], [h * 0.27, r * 0.94, 0, 0], [h * 0.28, r * 0.70, 0, 0], [h * 0.29, r * 0.60, 1, 0],
		[h * 0.395, r * 0.60, 0, 0], [h * 0.395, r * 0.67, 0, 0], [h * 0.405, r * 0.67, 0, 1], [h * 0.41, r * 0.69, 0, 0], [h * 0.42, r * 0.69, 0, 0], [h * 0.42, r * 0.60, 0, 0]]
	var st := _turn(rings, 48)
	st = _turn([[h * 0.665, r * 0.13, 0, 0, 1], [h * 0.68, r * 0.13, 0, 0], [h * 0.68, r * 0.075, 1, 1], [h * 0.755, r * 0.075, 0, 0], [h * 0.755, r * 0.135, 0, 0, 1], [h * 0.77, r * 0.135, 0, 0, 1],
		[h * 0.79, r * 0.115, 0, 0, 1], [h * 0.815, r * 0.07, 0, 0, 1], [h * 0.84, r * 0.02, 0, 0, 1], [h * 0.90, r * 0.012, 0, 0, 1], [h * 0.91, r * 0.032, 0, 0, 1], [h * 0.92, r * 0.012, 0, 0, 1], [h, 0.12, 0, 0]], 16, Vector3.ZERO, st)
	for i in 4:
		var p := Vector3(1, 0, 0).rotated(Vector3.UP, PI * (0.25 + 0.5 * i)) * r * 0.9
		st = _turn([[-10.0, r * 0.10, 0, 0], [h * 0.35, r * 0.08, 0, 0], [h * 0.355, r * 0.13, 0, 1], [h * 0.365, r * 0.13, 0, 0], [h * 0.365, r * 0.09, 1, 0], [h * 0.40, r * 0.09, 0, 0], [h * 0.40, r * 0.14, 0, 0, 1],
			[h * 0.41, r * 0.14, 0, 0, 1], [h * 0.43, r * 0.105, 0, 0, 1], [h * 0.46, r * 0.045, 0, 0, 1], [h * 0.50, 0.15, 0, 0, 1]], 16, p, st)
	var m := st.commit()
	var s := Builder.Shape.new()
	var stone := Color(0, 0, 0, 0)
	var bright := Color(0, 0, 1, 1) # plain polished gold
	for row: Array in [[40, 0.895, 0.06, 0.235, 0.020], [24, 0.645, 0.28, 0.395, 0.015], [8, 0.115, 0.68, 0.755, 0.011]]: # columns: how many, how far out, from, to, how thick
		for i: int in row[0]:
			s.move = Transform3D(Basis(Vector3.UP, TAU * (i + 0.5) / int(row[0])), Vector3.ZERO)
			var at := Vector2(0, r * float(row[1]))
			var w: float = r * float(row[4])
			var tall: float = h * (float(row[3]) - float(row[2]))
			b.slab(s, b.rect(w * 1.3, w * 1.3, at), h * float(row[2]), h * float(row[2]) + tall * 0.04, stone)
			b.walls(s, b._moved(b.ngon(10, w), at), h * float(row[2]), h * float(row[3]), stone)
			b.slab(s, b.rect(w * 1.35, w * 1.35, at), h * float(row[3]) - tall * 0.05, h * float(row[3]), stone, true)
	for i in 4: # the entrances
		s.move = Transform3D(Basis(Vector3.UP, PI * 0.5 * i), Vector3.ZERO)
		var wide := r * 0.24
		var out := r * 0.985
		var eaves := h * 0.20
		for k in 6: b.slab(s, b.rect(wide * 1.05, r * 0.05, Vector2(0, out + r * (0.06 - 0.02 * k))), -4.0, h * 0.06 * (k + 1) / 6.0, stone)
		for k in 6: b.walls(s, b._moved(b.ngon(10, r * 0.021), Vector2(wide * (k / 2.5 - 1.0) * 0.92, out)), h * 0.06, eaves, stone)
		b.slab(s, b.rect(wide, r * 0.075, Vector2(0, out - r * 0.045)), eaves, eaves + h * 0.016, stone, true)
		var y := eaves + h * 0.016
		var top := y + h * 0.035
		var z := out + r * 0.03
		var back := r * 0.84
		var slope := Vector3(h * 0.035, wide, 0).normalized()
		s.tri(Vector3(-wide, y, z), Vector3(wide, y, z), Vector3(0, top, z), Vector3(0, 0, 1), stone)
		s.quad(Vector3(wide, y, z), Vector3(wide, y, back), Vector3(0, top, back), Vector3(0, top, z), slope, Color(0, 0, 1, 0), Vector2.ZERO, Vector2(z - back, wide))
		s.quad(Vector3(-wide, y, back), Vector3(-wide, y, z), Vector3(0, top, z), Vector3(0, top, back), Vector3(-slope.x, slope.y, 0), Color(0, 0, 1, 0), Vector2.ZERO, Vector2(z - back, wide))
	s.move = Transform3D.IDENTITY
	_gold_dome(s, r * 0.64, h * 0.42, h * 0.255, r * 0.11, bright)
	for i in 8: # small windows low in the dome
		s.move = Transform3D(Basis(Vector3.UP, TAU * (i * 2 + 0.5) / RIBS), Vector3.ZERO)
		var foot := h * 0.42 + h * 0.255 * 0.24
		b.slab(s, b.rect(r * 0.042, r * 0.09, Vector2(0, r * 0.565)), foot, foot + h * 0.035, Color(0.0, 0, 0, 0))
		b.walls(s, b.rect(r * 0.026, r * 0.004, Vector2(0, r * 0.657)), foot + h * 0.006, foot + h * 0.029, Color(0, 0, 0, 0.5)) # a = 0.5: one lit pane
		s.move = s.move * Transform3D(Basis.IDENTITY, Vector3(0, foot + h * 0.035, 0))
		var e := r * 0.05
		var up := h * 0.014
		for q: float in [-1.0, 1.0]:
			var a := Vector3(q * e, 0, r * 0.665)
			var c := Vector3(q * e, 0, r * 0.47)
			var n := Vector3(q * up, e, 0).normalized()
			if q > 0.0: s.quad(a, c, Vector3(0, up, c.z), Vector3(0, up, a.z), n, bright, Vector2.ZERO, Vector2.ONE)
			else: s.quad(c, a, Vector3(0, up, a.z), Vector3(0, up, c.z), n, bright, Vector2.ZERO, Vector2.ONE)
		s.tri(Vector3(-e, 0, r * 0.665), Vector3(e, 0, r * 0.665), Vector3(0, up, r * 0.665), Vector3(0, 0, 1), stone)
	s.move = Transform3D.IDENTITY
	var gold := mat.duplicate() as ShaderMaterial # always pale stone under gold, so you know it when you see it
	gold.set_shader_parameter(&"wall", (mat.get_shader_parameter(&"wall") as Color).lerp(Color(0.80, 0.77, 0.70), 0.72))
	gold.set_shader_parameter(&"roof", Color(0.90, 0.60, 0.22))
	gold.set_shader_parameter(&"gloss", 0.2)
	gold.set_shader_parameter(&"regal", 1.0)
	gold.set_shader_parameter(&"round_win", 0.0)
	golds.append(gold)
	if golds.size() > 12: golds.pop_front() # from worlds left behind
	m.surface_set_material(0, gold)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s.done(gold).surface_get_arrays(0))
	m.surface_set_material(1, gold)
	return [m, r * 0.92, h, 0.7]


## A smooth dome in plates, with raised ribs that run together at the top.
func _gold_dome(s: Builder.Shape, r: float, y0: float, tall: float, top: float, bright: Color) -> void:
	const UP := 16
	const ROUND := RIBS * 4
	var line: Array[Vector2] = [] # how far out and how high
	var end := acos(pow(top / r, 1.0 / 0.88))
	for k in UP + 1:
		var a := end * k / UP
		line.append(Vector2(r * pow(cos(a), 0.88), y0 + tall * sin(a) / sin(end)))
	var normal: Array[Vector2] = []
	var along: Array[float] = [0.0]
	for k in UP + 1:
		var d := line[mini(k + 1, UP)] - line[maxi(k - 1, 0)]
		normal.append(Vector2(d.y, -d.x).normalized())
		if k > 0: along.append(along[-1] + line[k].distance_to(line[k - 1]))
	var add := func(p: Array, n: Array, uv: Array, col: Color) -> void: # corners right then up, seen from outside
		for q: int in [0, 2, 1, 0, 3, 2]:
			s.v.append(p[q]); s.n.append(n[q]); s.uv.append(uv[q]); s.c.append(col)
	var turned := func(v: Vector2, a: float) -> Vector3: return Vector3(sin(a) * v.x, v.y, cos(a) * v.x)
	for k in UP:
		for i in ROUND:
			var a := TAU * i / ROUND
			var c := TAU * (i + 1) / ROUND
			add.call([turned.call(line[k], a), turned.call(line[k], c), turned.call(line[k + 1], c), turned.call(line[k + 1], a)], [turned.call(normal[k], a), turned.call(normal[k], c), turned.call(normal[k + 1], c), turned.call(normal[k + 1], a)],
				[Vector2(i * 1.4, along[k]), Vector2((i + 1) * 1.4, along[k]), Vector2((i + 1) * 1.4, along[k + 1]), Vector2(i * 1.4, along[k + 1])], Color(0, 0, 1, 0))
		for i in RIBS:
			var a := TAU * i / RIBS
			var side := Vector3(cos(a), 0, -sin(a))
			var w0 := r * 0.022 * sqrt(line[k].x / r)
			var w1 := r * 0.022 * sqrt(line[k + 1].x / r)
			var out0: Vector3 = turned.call(normal[k], a)
			var out1: Vector3 = turned.call(normal[k + 1], a)
			var p0: Vector3 = turned.call(line[k], a)
			var p1: Vector3 = turned.call(line[k + 1], a)
			var rise := r * 0.026
			var uv := [Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)]
			var l0 := p0 - side * w0 * 0.6 + out0 * rise
			var r0 := p0 + side * w0 * 0.6 + out0 * rise
			var l1 := p1 - side * w1 * 0.6 + out1 * rise
			var r1 := p1 + side * w1 * 0.6 + out1 * rise
			add.call([l0, r0, r1, l1], [out0, out0, out1, out1], uv, bright)
			add.call([r0, p0 + side * w0 - out0, p1 + side * w1 - out1, r1], [(side + out0 * 0.5).normalized(), side, side, (side + out1 * 0.5).normalized()], uv, bright)
			add.call([p0 - side * w0 - out0, l0, l1, p1 - side * w1 - out1], [-side, (out0 * 0.5 - side).normalized(), (out1 * 0.5 - side).normalized(), -side], uv, bright)


## [mesh, radius, height, how much it narrows], the way Town and City want it.
func building(size: String, rng: RandomNumberGenerator) -> Array:
	var h: float = {"tower": rng.randf_range(42.0, 78.0), "flats": rng.randf_range(15.0, 26.0), "house": rng.randf_range(5.5, 8.5)}[size]
	var r: float = {"tower": rng.randf_range(10.0, 14.0), "flats": 11.0, "house": rng.randf_range(4.6, 6.0)}[size]
	var st: SurfaceTool = null
	var narrow := 0.2
	match style:
		"domes":
			if size == "house":
				h *= 0.8
				st = _dome(r, h)
			else:
				st = _dome(r, h * 0.45)
				var y := h * 0.32
				var rr := r * 0.78
				while y < h * 0.86:
					st = _turn([[y - 3.0, rr, 1, 0], [y + rr * 0.5, rr, 0, 1], [y + rr * 0.5 + 0.8, rr, 0, 0, 1], [y + rr * 1.1, rr * 0.62, 0, 0, 1], [y + rr * 1.4, 0.05, 0, 0, 1]], 20, Vector3.ZERO, st)
					y += rr * 0.95
					rr *= 0.86
				for i in 3:
					var a := i * TAU / 3.0 + rng.randf()
					st = _dome(r * 0.5, r * 0.55, Vector3(cos(a), 0, sin(a)) * r * 0.75, st, 14)
			narrow = 0.55
		"hives":
			var rings := [[-3.0, r, 0, 0]]
			var n := 5 if size == "house" else 13
			for i in n + 1: # ridges like a wasp nest
				var f := i / float(n)
				var rr := r * (1.0 - pow(f, 1.7) * 0.82) * (1.0 + 0.10 * sin(i * 2.4))
				rings.append([h * f, rr, 1 if i % 3 == 1 else 0, 0])
				if i < n: rings.append([h * (f + 0.35 / n), rr * 1.10, 0, 0, 1])
			rings.append([h + 0.6, 0.05, 0, 0])
			st = _turn(rings, 11)
			if size != "house":
				for i in 4:
					var a := i * 1.7 + rng.randf()
					var t := h * rng.randf_range(0.25, 0.55)
					st = _turn([[-2.0, r * 0.42, 0, 0], [t * 0.5, r * 0.40, 1, 0], [t * 0.8, r * 0.30, 0, 0, 1], [t, 0.1, 0, 0]], 9, Vector3(cos(a), 0, sin(a)) * r * 0.8, st)
			narrow = 0.6
		"pagodas":
			var floors: int = {"tower": 9, "flats": 4, "house": 1}[size]
			var up := h / (floors + 0.6)
			var rings := [[-3.0, r, 0, 0]]
			for i in floors:
				var rr := r * (0.80 - 0.52 * i / float(maxi(floors, 2)))
				var y := i * up
				rings.append_array([[y, rr, 1, 0], [y + up * 0.62, rr, 0, 0, 1], [y + up * 0.58, rr + r * 0.34, 0, 1], [y + up * 0.62, rr + r * 0.35, 0, 0, 1], [y + up * 0.80, rr + r * 0.10, 0, 0, 1], [y + up, rr * 0.88, 0, 0, 1]])
			rings.append_array([[h * 0.97, r * 0.10, 0, 0, 1], [h, 0.25, 0, 1], [h + up * 0.6, 0.05, 0, 0]])
			st = _turn(rings, 4 if size != "tower" else [4, 6, 8][rng.randi() % 3])
			narrow = 0.45
		"saucers":
			var stem := r * 0.26
			var rings := [[-3.0, r * 0.62, 0, 0], [1.2, r * 0.50, 0, 0], [h * 0.12 + 1.0, stem, 1 if size == "tower" else 0, 0]]
			var levels := 1 if size != "tower" else rng.randi_range(2, 3)
			for i in levels:
				var y := h * (0.72 if levels == 1 else lerpf(0.42, 0.80, i / float(levels - 1)))
				var rr := r * (1.15 if size != "tower" else 1.7 - 0.35 * i)
				var t := h * (0.22 if size != "tower" else 0.055)
				rings.append_array([[y - t * 0.8, stem, 0, 0], [y - t * 0.12, rr * 0.92, 0, 1], [y, rr, 1, 0], [y + t * 0.42, rr * 0.90, 0, 0, 1], [y + t * 0.85, rr * 0.45, 0, 0, 1], [y + t, stem, 1 if i < levels - 1 else 0, 0]])
			rings.append_array([[h * 1.02, stem * 0.4, 0, 0], [h * 1.12, 0.12, 0, 1], [h * 1.14, 0.05, 0, 0]])
			st = _turn(rings, 24)
			narrow = 0.0 if size != "tower" else -0.4
		"shards":
			var many := 1 if size == "house" else 5
			for i in many:
				var k := 1.0 if i == 0 else rng.randf_range(0.35, 0.72)
				var a := rng.randf() * TAU
				var rr := r * (0.72 if i == 0 else 0.42)
				st = _turn([[-3.0, rr * 0.8, 0, 0], [h * k * 0.3, rr, 1, 0], [h * k * 0.74, rr * 0.86, 0, 1], [h * k * 0.75, rr * 0.85, 0, 0, 1], [h * k, 0.1, 0, 0]], [5, 6][i % 2], Vector3(cos(a), 0, sin(a)) * (0.0 if i == 0 else r * 0.62), st)
			narrow = 0.35
		"onions":
			var y0 := h * (0.38 if size == "house" else 0.55)
			var w := r * (0.80 if size == "house" else 0.55)
			var o := minf(h - y0, r * 1.6)
			var rings := [[-3.0, w, 0, 0], [0.0, w, 1, 0], [y0 - 1.0, w * 0.9, 0, 1], [y0, w * 1.1, 0, 0, 1]]
			for x: Array in [[0.12, 1.42], [0.30, 1.62], [0.48, 1.35], [0.64, 0.78], [0.78, 0.30], [1.0, 0.05]]: rings.append([y0 + o * x[0], w * x[1], 0, 0, 1])
			st = _turn(rings, 20)
			if size != "house":
				for i in 4:
					var a := i * PI * 0.5 + 0.4
					var t := h * rng.randf_range(0.30, 0.48)
					st = _turn([[-2.0, w * 0.36, 0, 0], [0.0, w * 0.36, 1, 0], [t, w * 0.34, 0, 1], [t + 0.6, w * 0.46, 0, 0, 1], [t + w * 0.45, w * 0.55, 0, 0, 1], [t + w * 0.9, w * 0.2, 0, 0, 1], [t + w * 1.5, 0.05, 0, 0]], 14, Vector3(cos(a), 0, sin(a)) * r * 0.85, st)
			narrow = 0.1
		"drums":
			var many: int = {"tower": 3, "flats": 2, "house": 1}[size]
			for i in many:
				var t := h * (1.0 - 0.24 * i)
				var rr := r * (0.85 if many == 1 else 0.50)
				var a := i * TAU / many
				var rings := [[-3.0, rr, 0, 0], [0.0, rr, 1, 0]]
				var bands := maxi(int(t / 11.0), 1)
				for k in bands: rings.append_array([[t * (k + 0.86) / bands, rr, 0, 0, 1], [t * (k + 0.87) / bands, rr * 1.10, 0, 0, 1], [t * (k + 0.99) / bands, rr * 1.10, 0, 1], [t * (k + 1.0) / bands, rr, 1, 0]])
				rings.append_array([[t + 0.1, rr * 0.7, 0, 0, 1], [t + 3.0, rr * 0.5, 0, 0], [t + 3.1, 0.1, 0, 0]])
				st = _turn(rings, 20, Vector3(cos(a), 0, sin(a)) * (0.0 if many == 1 else r * 0.52), st)
			narrow = 0.1
		_: # ziggurats
			var steps: int = {"tower": 7, "flats": 4, "house": 2}[size]
			var rings := [[-3.0, r * 1.25, 0, 0]]
			for i in steps:
				var rr := r * 1.25 * (1.0 - 0.78 * i / float(steps))
				var y := h * i / float(steps)
				var y2 := h * (i + 1) / float(steps)
				rings.append_array([[y, rr, 1, 0], [y2 - 0.9, rr * 0.96, 0, 1], [y2 - 0.5, rr * 0.96, 0, 0, 1], [y2, rr * 0.95, 0, 0, 1]])
			rings.append_array([[h + 0.05, r * 0.14, 0, 1], [h + h * 0.10, 0.05, 0, 0]])
			st = _turn(rings, 4)
			narrow = 0.7
	var solid := r * {"saucers": 0.45 if size == "tower" else 1.0, "onions": 0.9, "ziggurats": 1.05}.get(style, 0.95) as float
	return [_end(st), solid, h, narrow]


## A car without wheels, for worlds that have moved on.
func pod(long := 4.4) -> ArrayMesh:
	var st := _turn([[0.35, 0.5, 0, 1], [0.45, 1.5, 0, 0], [0.85, 1.9, 0, 0, 1], [1.05, 1.75, 1, 0], [1.55, 0.9, 1, 0], [1.75, 0.05, 0, 0]], 14)
	var m := st.commit()
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in v.size(): v[i].z *= long / 3.8
	a[Mesh.ARRAY_VERTEX] = v
	var o := ArrayMesh.new()
	o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var paint := mat.duplicate() as ShaderMaterial
	paint.set_shader_parameter(&"painted", 1.0)
	paint.set_shader_parameter(&"gloss", 0.8)
	o.surface_set_material(0, paint)
	return o
