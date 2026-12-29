class_name Strange
extends RefCounted
## Plants from nowhere on Earth. Every world but home grows its own two of the ten kinds below, shaped by
## the world's own numbers, so no two worlds look alike. A plant is 1 tall here and stands on y = 0.
## Vertex colour: red = glows, green = open to the sky, blue = 0 stem, 1 flesh.

const KINDS := ["cap", "bladder", "coil", "tower", "plates", "whips", "blades", "trumpet", "puff", "pads"]
## Smallest and largest (m), then what is solid: stem radius, crown from, crown to, crown radius (parts of the height).
const SIZE := {
	"cap": [16.0, 49.0, 0.045, 0.66, 0.98, 0.36], "bladder": [13.0, 39.0, 0.0, 0.45, 1.0, 0.26],
	"coil": [16.0, 47.0, 0.05, 0.62, 1.0, 0.16], "tower": [13.0, 52.0, 0.13, 0.0, 0.0, 0.0],
	"plates": [16.0, 49.0, 0.05, 0.28, 0.98, 0.24], "whips": [16.0, 44.0, 0.05, 0.60, 0.98, 0.26],
	"blades": [9.0, 26.0, 0.18, 0.0, 0.0, 0.0], "trumpet": [12.0, 36.0, 0.05, 0.62, 1.0, 0.24],
	"puff": [12.0, 36.0, 0.0, 0.50, 1.0, 0.24], "pads": [10.0, 31.0, 0.08, 0.25, 0.95, 0.30]}
const SOFT := ["bladder", "puff"] # these burst instead of breaking you, and fill the afterburner
const NAMES := {"cap": "a giant cap", "coil": "a coil tree", "tower": "a honey tower", "plates": "a shelf tree",
	"whips": "a whip tree", "blades": "blade leaves", "trumpet": "a trumpet tree", "pads": "a pad tree"}

var kind := ""
var wide := 1.0 # stretched sideways, this world's own
var near: Mesh
var far: Mesh
var mat: ShaderMaterial


## The two kinds of a world. No two worlds have the same pair.
static func pair(number: int) -> Array:
	if number <= 0: return []
	var all := []
	for i in KINDS.size(): for j in range(i + 1, KINDS.size()): all.append([KINDS[i], KINDS[j]])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5150
	for i in range(all.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: Array = all[i]
		all[i] = all[j]
		all[j] = t
	return all[(number - 1) % all.size()]


static func grow(number: int, flora: Vector3) -> Array[Strange]:
	var out: Array[Strange] = []
	var i := 0
	for k: String in pair(number):
		var s := Strange.new()
		s.kind = k
		var rng := RandomNumberGenerator.new()
		rng.seed = number * 131 + i * 17 + 5
		s.wide = rng.randf_range(0.8, 1.35)
		var shape_seed := rng.randi()
		s.near = _shape(k, shape_seed, s.wide, false)
		s.far = _shape(k, shape_seed, s.wide, true)
		s.mat = ShaderMaterial.new()
		s.mat.shader = load("res://src/terrain/strange.gdshader")
		s.mat.set_shader_parameter(&"grain", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
		# colours: the flesh stands apart from this world's leaves, the glow apart from the flesh
		var leaf := Color(clampf(flora.x * 0.10, 0, 1), clampf(flora.y * 0.14, 0, 1), clampf(flora.z * 0.05, 0, 1))
		var hue := fposmod(number * 0.618 + i * 0.41, 1.0) # spread over the whole wheel, world after world
		if absf(angle_difference(hue * TAU, leaf.h * TAU)) < 0.75: hue = fposmod(hue + 0.33, 1.0)
		if hue > 0.56 and hue < 0.74: hue = fposmod(hue + 0.24, 1.0) # dark blue looks like a hole in the picture
		var flesh := Color.from_hsv(hue, rng.randf_range(0.34, 0.56), rng.randf_range(0.58, 0.74))
		var second := Color.from_hsv(fposmod(hue + rng.randf_range(-0.12, 0.12), 1.0), rng.randf_range(0.10, 0.34), rng.randf_range(0.68, 0.86))
		var glow := Color.from_hsv(fposmod(hue + rng.randf_range(0.3, 0.7), 1.0), rng.randf_range(0.45, 0.75), 1.0)
		var stem := Color.from_hsv(fposmod(leaf.h + rng.randf_range(-0.08, 0.08), 1.0), rng.randf_range(0.18, 0.38), rng.randf_range(0.48, 0.70))
		var dims: Array = SIZE[k]
		for p: Array in [[&"flesh", flesh], [&"second", second], [&"glow", glow], [&"stem", stem], [&"size_min", dims[0]], [&"size_max", dims[1]],
				[&"spots", rng.randf()], [&"stripes", rng.randf()], [&"limp", {"whips": 1.0, "bladder": 0.8, "puff": 0.8, "tower": 0.0, "pads": 0.12}.get(k, 0.3)],
				[&"thin", {"tower": 0.0, "pads": 0.15, "bladder": 1.0, "puff": 1.0}.get(k, 0.6)]]:
			s.mat.set_shader_parameter(p[0], p[1])
		out.append(s)
		i += 1
	return out


func size_of(z: float) -> float:
	return lerpf(SIZE[kind][0], SIZE[kind][1], z)


## What a point `out` metres from the stem and `up` metres above the foot touches: "", "stem" or "crown".
func touch(z: float, out: float, up: float, near_by: float) -> String:
	var tall := size_of(z)
	var d: Array = SIZE[kind]
	if up < -4.0 or up > tall + near_by: return ""
	if d[2] > 0.0 and out < d[2] * wide * tall + near_by: return "stem"
	if d[5] > 0.0 and up > d[3] * tall - near_by * 0.5 and up < d[4] * tall + near_by * 0.5 and out < d[5] * wide * tall + near_by: return "crown"
	return ""


# ------------------------------------------------------------------ shapes

static func _put(st: SurfaceTool, rings: Array, sides: int) -> void: # rings of [points, colour]
	for i in rings.size() - 1:
		for j in sides:
			var k := (j + 1) % sides
			for c: Array in [[i, j], [i + 1, k], [i, k], [i, j], [i + 1, j], [i + 1, k]]:
				st.set_smooth_group(0)
				st.set_color(rings[c[0]][1])
				st.add_vertex(rings[c[0]][0][c[1]])


## A bent tube. look(f) gives the colour along it.
static func _tube(st: SurfaceTool, path: Array, radii: Array, sides: int, look: Callable) -> void:
	var rings := []
	var side := Vector3.ZERO
	for i in path.size():
		var way: Vector3 = (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO: side = way.cross(Vector3(0.31, 0.2, 0.93)).normalized()
		side = (side - way * side.dot(way)).normalized()
		var other := way.cross(side)
		var ring := []
		for j in sides:
			var a := TAU * j / sides
			ring.append(path[i] + (side * cos(a) + other * sin(a)) * float(radii[i]))
		rings.append([ring, look.call(float(i) / (path.size() - 1))])
	_put(st, rings, sides)


## Something round, turned about its own upright: rows of [radius, height, colour]. Ribs make it wavy.
static func _turned(st: SurfaceTool, at: Transform3D, rows: Array, sides: int, ribs := 0, deep := 0.0) -> void:
	var rings := []
	for r: Array in rows:
		var ring := []
		for j in sides:
			var a := TAU * j / sides
			var w: float = r[0] * (1.0 + deep * cos(a * ribs))
			ring.append(at * Vector3(cos(a) * w, r[1], sin(a) * w))
		rings.append([ring, r[2]])
	_put(st, rings, sides)


static func _ball(st: SurfaceTool, o: Vector3, r: float, tall: float, sides: int, glow: float) -> void:
	var rows := []
	var n := maxi(sides / 2, 3)
	for i in n + 1:
		var a := PI * i / n
		rows.append([maxf(sin(a) * r, 0.0005), -cos(a) * r * tall, Color(glow * (0.35 + 0.65 * i / n), 0.45 + 0.55 * i / n, 1)])
	_turned(st, Transform3D(Basis.IDENTITY, o), rows, sides)


static func _shape(k: String, seed_: int, w: float, low: bool) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var bark := func(f: float) -> Color: return Color(0, 0.35 + 0.5 * f, 0)
	var up := func(p: Vector3) -> Transform3D: return Transform3D(Basis.IDENTITY, p)
	match k:
		"cap": # one great mushroom, small ones round its foot
			var droop := rng.randf_range(0.02, 0.16)
			var dome := rng.randf_range(0.16, 0.30)
			for c in (1 if low else 4):
				var s := 1.0 if c == 0 else rng.randf_range(0.22, 0.45)
				var a := rng.randf() * TAU
				var o := Vector3.ZERO if c == 0 else Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.14, 0.26) * w
				var bend := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.05 * s
				var path := []
				var radii := []
				var n := 3 if low else 8
				for i in n + 1:
					var f := float(i) / n
					path.append(o + bend * sin(f * PI) + Vector3(0, f * (1.0 - dome) * s, 0))
					radii.append((0.030 + 0.045 * pow(1.0 - f, 4.0) + 0.02 * pow(f, 6.0)) * s * w)
				_tube(st, path, radii, 5 if low else 10, bark)
				var y := (1.0 - dome) * s
				var r := 0.38 * s * w
				var rows := [[0.03 * s, y + 0.01 * s, Color(0.7, 0.2, 1)], [r * 0.55, y + 0.015 * s, Color(1.0, 0.25, 1)], [r * 0.96, y - droop * 0.55 * s, Color(0.55, 0.4, 1)]] # gills
				for i in range(0, 4 if low else 9):
					var f := float(i) / (3 if low else 8)
					rows.append([maxf(r * cos(f * PI * 0.5) * (1.0 + 0.04 * sin(f * 9.0)), 0.001), y - droop * s * (1.0 - f) * (1.0 - f) + dome * s * sin(f * PI * 0.5), Color(0.0, 0.65 + 0.35 * f, 1)])
				_turned(st, up.call(Vector3.ZERO if c == 0 else o), rows, 9 if low else 22, 7, 0.025)
		"bladder": # thin stalks, each holding up a bag of gas
			var many := 3 if low else 7
			for c in many:
				var a := c * 2.4 + rng.randf()
				var lean := 0.0 if c == 0 else rng.randf_range(0.12, 0.24)
				var tall := 0.80 if c == 0 else rng.randf_range(0.42, 0.74)
				var tip := Vector3(cos(a) * lean * w, tall, sin(a) * lean * w)
				var path := []
				for i in (3 if low else 7):
					var f := float(i) / (2 if low else 6)
					path.append(Vector3(tip.x * f * f, tall * f, tip.z * f * f))
				_tube(st, path, path.map(func(_p: Vector3) -> float: return 0.010), 3 if low else 5, bark)
				var r := (0.155 if c == 0 else rng.randf_range(0.07, 0.13)) * sqrt(w)
				_ball(st, tip + Vector3(0, r * 0.9, 0), r, 1.2, 7 if low else 14, 0.55)
		"coil": # ferns still rolled up
			var turns := rng.randf_range(1.5, 2.3)
			for c in (2 if low else 5):
				var a := c * TAU / 5.0 * 2.0 + rng.randf_range(-0.3, 0.3)
				var s := 1.0 if c == 0 else rng.randf_range(0.45, 0.8)
				var out := Vector3(cos(a), 0, sin(a))
				var o := Vector3.ZERO if c == 0 else out * 0.05 * w
				var r := 0.16 * s * w
				var path := []
				var radii := []
				var n := 20 if low else 34
				for i in n + 1:
					var f := float(i) / n
					if f < 0.45:
						var g := f / 0.45
						path.append(o + Vector3(0, g * (1.0 * s - r), 0) - out * sin(g * PI) * 0.05 * s)
					else:
						var g := (f - 0.45) / 0.55
						var q := g * TAU * turns
						var far_ := r * pow(1.0 - g, 0.8) + 0.004
						path.append(o + Vector3(0, s - r, 0) + out * (r - cos(q) * far_) + Vector3(0, sin(q) * far_, 0))
					radii.append(lerpf(0.030, 0.010, f) * s * w)
				_tube(st, path, radii, 3 if low else 8, func(f: float) -> Color: return Color(smoothstep(0.55, 1.0, f), 0.4 + 0.6 * f, smoothstep(0.3, 0.6, f)))
		"tower": # ribbed columns with lit bands of holes
			var ribs := rng.randi_range(5, 9)
			var bands := rng.randf_range(3.0, 6.0)
			for c in (1 if low else 4):
				var a := rng.randf() * TAU
				var s := 1.0 if c == 0 else rng.randf_range(0.25, 0.6)
				var o := Vector3.ZERO if c == 0 else Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.10, 0.2) * w
				var rows := []
				var n := 8 if low else 22
				for i in n + 1:
					var f := float(i) / n
					var b := sin(f * PI * bands)
					rows.append([maxf(0.115 * w * s * (0.75 + 0.25 * b * b) * (1.0 - pow(f, 5.0)) * (1.0 - 0.25 * f), 0.001), f * s, Color(pow(1.0 - b * b, 3.0) * 0.8 if i > 1 and i < n - 1 else 0.0, 0.4 + 0.6 * f, 1)])
				_turned(st, up.call(o), rows, 7 if low else ribs * 3, 0 if low else ribs, 0.13)
		"plates": # shelves up a bare trunk
			var path := []
			var radii := []
			var n := 3 if low else 9
			for i in n + 1:
				var f := float(i) / n
				path.append(Vector3(sin(f * 4.0) * 0.02, f * 0.95, cos(f * 3.0) * 0.02))
				radii.append(lerpf(0.05, 0.014, f) * w)
			_tube(st, path, radii, 5 if low else 9, bark)
			var many := rng.randi_range(5, 8)
			for i in many:
				var f := float(i) / (many - 1)
				var r := lerpf(0.27, 0.08, f * f) * w * rng.randf_range(0.85, 1.05)
				var y := lerpf(0.30, 0.97, f)
				var tilt := Basis(Vector3(cos(i * 2.4), 0, sin(i * 2.4)), rng.randf_range(0.03, 0.2))
				var at := Transform3D(tilt, Vector3(0, y, 0))
				_turned(st, at, [[0.01, -0.012, Color(0.2, 0.2, 1)], [r * 0.8, 0.0, Color(0.35, 0.3, 1)], [r, 0.022, Color(1.0, 0.8, 1)], [r * 0.82, 0.020, Color(0.0, 0.9, 1)], [0.01, -0.002, Color(0, 0.6, 1)]], 5 if low else 20, 0 if low else 5, 0.06)
		"whips": # a fountain of hanging lines
			var path := []
			var radii := []
			for i in 6:
				var f := i / 5.0
				path.append(Vector3(sin(f * 2.0) * 0.04, f * 0.82, 0))
				radii.append(lerpf(0.055, 0.03, f) * w)
			_tube(st, path, radii, 5 if low else 9, bark)
			var head: Vector3 = path[-1]
			for c in (8 if low else 26):
				var a := c * 2.39996
				var out := rng.randf_range(0.13, 0.30) * w
				var high := rng.randf_range(0.05, 0.17)
				var drop := rng.randf_range(0.25, 0.62)
				var line := []
				var thick := []
				var n := 4 if low else 9
				for i in n + 1:
					var f := float(i) / n
					line.append(head + Vector3(cos(a), 0, sin(a)) * out * sin(f * PI * 0.5) + Vector3(0, high * sin(minf(f * 2.6, PI * 0.5)) - drop * f * f, 0))
					thick.append(lerpf(0.011, 0.005, f) * (1.7 if low else 1.0) + (0.010 if i == n else 0.0))
				_tube(st, line, thick, 3 if low else 4, func(f: float) -> Color: return Color(smoothstep(0.7, 1.0, f), 0.5 + 0.5 * f, 1))
		"blades": # a rosette of huge leaves
			var many := 7 if low else 17
			var curl := rng.randf_range(0.2, 0.9)
			for c in many:
				var a := c * 2.39996
				var f0 := float(c) / many
				var long := lerpf(1.0, 0.65, f0)
				var tip := lerpf(0.25, 1.15, f0) # how far it leans out
				var out := Vector3(cos(a), 0, sin(a))
				var side := Vector3(-sin(a), 0, cos(a))
				var n := 3 if low else 8
				for i in n:
					var q := []
					for e: int in [i, i + 1]:
						var f := float(e) / n
						var lean := tip * (0.55 + curl * f * 0.6)
						var mid := out * sin(lean) * f * long * w * 0.8 + Vector3(0, cos(lean * 0.8) * f * long, 0)
						var half := 0.055 * w * sin(PI * clampf(f * 0.86 + 0.14, 0.0, 1.0)) * (1.6 if low else 1.0) + 0.001
						q.append([mid - side * half, mid - out * 0.02 * (1.0 - f), mid + side * half, Color(smoothstep(0.7, 1.0, f) * 0.8, 0.3 + 0.7 * f, 1)])
					for e in 2: # two halves, folded along the middle
						for v: Array in [[0, e], [1, e + 1], [0, e + 1], [0, e], [1, e], [1, e + 1]]:
							st.set_smooth_group(0)
							st.set_color(q[v[0]][3])
							st.add_vertex(q[v[0]][v[1]])
		"trumpet": # open horns
			for c in (2 if low else 5):
				var a := c * 2.39996 + rng.randf()
				var lean := 0.03 if c == 0 else rng.randf_range(0.12, 0.22)
				var tall := 0.84 if c == 0 else rng.randf_range(0.5, 0.76)
				var out := Vector3(cos(a), 0, sin(a))
				var path := []
				var radii := []
				var n := 3 if low else 8
				for i in n + 1:
					var f := float(i) / n
					path.append(out * lean * w * f * f + Vector3(0, tall * f, 0))
					radii.append((0.032 - 0.014 * f) * w)
				_tube(st, path, radii, 4 if low else 7, bark)
				var y := (Vector3.UP + out * lean * 2.2).normalized()
				var x := y.cross(Vector3(0.36, 0.48, 0.8)).normalized()
				var at := Transform3D(Basis(x, y, x.cross(y)), path[-1])
				var r := 0.14 * w * (1.0 if c == 0 else 0.75)
				_turned(st, at, [[0.018 * w, 0.0, Color(0, 0.4, 1)], [r * 0.35, 0.07, Color(0, 0.6, 1)], [r * 0.6, 0.13, Color(0.1, 0.8, 1)], [r, 0.165, Color(0.5, 1, 1)], [r * 0.95, 0.160, Color(0.6, 1, 1)], [r * 0.45, 0.10, Color(1.0, 0.5, 1)], [0.004, 0.03, Color(1.0, 0.3, 1)]], 7 if low else 16, 5, 0.09)
		"puff": # seed heads the size of a house
			for c in (1 if low else 3):
				var a := rng.randf() * TAU
				var s := 1.0 if c == 0 else rng.randf_range(0.45, 0.7)
				var o := Vector3.ZERO if c == 0 else Vector3(cos(a), 0, sin(a)) * 0.13 * w
				var r := 0.23 * s * w
				var mid := o + Vector3(0, s - r, 0)
				_tube(st, [o, o + Vector3(0.015, (s - r) * 0.5, 0.01), mid], [0.016 * s, 0.012 * s, 0.010 * s], 3 if low else 6, bark)
				_ball(st, mid, r * 0.22, 1.0, 5 if low else 9, 0.3)
				var many := 26 if low else (110 if c == 0 else 50)
				for i in many:
					var y := 1.0 - 2.0 * (i + 0.5) / many
					var q := i * 2.39996
					var out := Vector3(cos(q) * sqrt(1.0 - y * y), y, sin(q) * sqrt(1.0 - y * y))
					var side := out.cross(Vector3(0.36, 0.48, 0.8)).normalized()
					var t := r * (0.13 if not low else 0.24)
					for e in 2: # a stalk with a tuft: two crossed slivers
						var across := side if e == 0 else side.cross(out)
						for v: Array in [[mid + out * r * 0.2, 0.0], [mid + out * r + across * t, 1.0], [mid + out * r * 0.93 - across * t, 1.0]]:
							st.set_smooth_group(-1)
							st.set_color(Color(float(v[1]) * 0.9, 0.5 + 0.5 * maxf(out.y, 0.0), 1))
							st.add_vertex(v[0])
		"pads": # flat fleshy discs growing out of each other
			var queue := [[Vector3.ZERO, Vector3.UP, 0.21, 0]]
			var made := 0
			while not queue.is_empty() and made < (5 if low else 17):
				var p: Array = queue.pop_front()
				made += 1
				var way: Vector3 = p[1]
				var r: float = p[2]
				var across := way.cross(Vector3(cos(made * 1.9), 0.1, sin(made * 1.9))).normalized()
				var o: Vector3 = p[0] + way * r * 0.92
				var at := Transform3D(Basis(across * w, way, across.cross(way) * 0.26), o)
				var rows := []
				var n := 4 if low else 8
				for i in n + 1:
					var g := PI * i / n
					rows.append([maxf(sin(g) * r * 0.72, 0.001), -cos(g) * r, Color(smoothstep(0.82, 1.0, float(i) / n) * (0.8 if p[3] > 1 else 0.0), 0.45 + 0.55 * o.y, 1)])
				_turned(st, at, rows, 6 if low else 12)
				if p[3] < 4:
					for b in (2 if made < 4 or rng.randf() < 0.6 else 1):
						var turn := (0.75 if b == 0 else -0.75) * rng.randf_range(0.4, 1.0)
						var new_way := (way.rotated(across.cross(way).normalized(), turn) + Vector3(0, 0.75, 0)).normalized()
						queue.append([o + new_way * r * 0.80, new_way, r * rng.randf_range(0.70, 0.86), int(p[3]) + 1])
	st.generate_normals()
	st.index()
	var mesh := st.commit()
	# exactly 1 tall, so the numbers in SIZE hold
	var top := mesh.get_aabb().end.y
	if absf(top - 1.0) > 0.02:
		var arrays := mesh.surface_get_arrays(0)
		var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i in v.size(): v[i].y /= top
		arrays[Mesh.ARRAY_VERTEX] = v
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
