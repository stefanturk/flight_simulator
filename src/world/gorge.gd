class_name Gorge
extends Node3D
## A deep canyon more than twenty kilometres long, with a railway on its floor and old bridges across it.
## The ground itself is cut in terrain_gen.glsl; this finds the way and lays the line.

const STAR := 26
const POINTS := 94
const STRIDE := 240.0
const RIM := 205.0

## A railway that lies on the ground.
class Line extends Railway:
	func lay(b: Builder, f: PlanetFrame, l: Skyway.Link) -> void:
		frame = f
		_b = b
		for i in range(0, l.dirs.size() - 1, CHUNK): _chunk(l, i, mini(i + CHUNK, l.dirs.size() - 1))
		links.append(l)

var player: Player
var points: Array = [] # [direction, floor]
var line: Line
var link: Skyway.Link
var bridges: Array = [] # [node, planet place, axes, half length]
var deep := false # you are down in it


## False if there is no room for it.
func find(p: Player, c: Campaign) -> bool:
	player = p
	var rng := RandomNumberGenerator.new()
	rng.seed = Galaxy.here * 401 + 17
	var best := -1e12
	for go in 24:
		var f := PlanetFrame.new()
		f.radius = p.frame.radius
		f.ex = p.frame.ex.duplicate(); f.ey = p.frame.ey.duplicate(); f.ez = p.frame.ez.duplicate()
		var way := rng.randf() * TAU
		var off := rng.randf_range(9000.0, 26000.0)
		f.advance(cos(way) * off, sin(way) * off, 0.0)
		way = rng.randf() * TAU
		var a := rng.randf() * TAU
		var b := rng.randf() * TAU
		var dirs := PackedVector3Array()
		for i in POINTS:
			dirs.append(f.up_dir())
			var turn := way + 0.56 * sin(i * 0.33 + a) + 0.5 * sin(i * 0.14 + b) # it winds, and never comes back on itself
			f.advance(cos(turn) * STRIDE, sin(turn) * STRIDE, 0.0)
		var clear := 1e12
		for s in c.sites:
			for i in range(0, POINTS, 3): clear = minf(clear, c._apart(s.dir, [dirs[i].x, dirs[i].y, dirs[i].z]) - s.pad)
		var h := await c._probe(dirs)
		var wet := 0
		for i in POINTS: wet += int(h[i] < 4.0)
		var score := minf(clear, 3400.0) - wet * 90.0
		if score > best:
			best = score
			points = []
			for i in POINTS: points.append([dirs[i], maxf(h[i], 0.0)])
	print("  canyon: score %.0f" % best)
	if points.is_empty() or best < -3000.0: return false
	# an even floor, well below the land
	var low := PackedFloat32Array()
	for i in POINTS:
		var sum := 0.0
		var n := 0
		for j in range(maxi(i - 9, 0), mini(i + 10, POINTS)):
			sum += float(points[j][1])
			n += 1
		low.append(maxf(sum / n - 130.0, 12.0))
	for i in range(1, POINTS): low[i] = clampf(low[i], low[i - 1] - 14.0, low[i - 1] + 14.0)
	for i in POINTS: points[i][1] = low[i]
	p.terrain.set_gorge(points)
	_lay(c)
	_bridge(c, rng)
	return true


func _spline(u: float) -> Array: # direction and floor, u in points
	var i := clampi(int(u), 0, POINTS - 2)
	var t := u - i
	var q := func(k: int) -> Array: return points[clampi(k, 0, POINTS - 1)]
	return [(q.call(i)[0] as Vector3).cubic_interpolate(q.call(i + 1)[0], q.call(i - 1)[0], q.call(i + 2)[0], t).normalized(), lerpf(q.call(i)[1], q.call(i + 1)[1], t)]


func _lay(c: Campaign) -> void:
	link = Skyway.Link.new()
	var n := (POINTS - 5) * 6
	for i in n + 1:
		var x := _spline(2.0 + i / 6.0)
		link.dirs.append(x[0])
		link.high.append(float(x[1]) + 1.3)
		link.land.append(float(x[1]))
	link.step = STRIDE / 6.0
	link.long = link.step * n
	line = Line.new()
	add_child(line)
	line.lay(c.builder, c.frame, link)


func _bridge(c: Campaign, rng: RandomNumberGenerator) -> void:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.20, 0.11, 0.075)
	iron.metallic = 0.5
	iron.roughness = 0.75
	for i in range(14, POINTS - 8, 11):
		var u := i + rng.randf_range(-2.0, 2.0)
		var x := _spline(u)
		var fwd: Vector3 = ((_spline(u + 0.1)[0] as Vector3) - x[0]).normalized()
		var up: Vector3 = x[0]
		var half := 118.0
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		Outposts._box(st, Vector3(half * 2.0, 1.0, 9.0), Vector3.ZERO)
		for q: float in [-4.6, 4.6]:
			for y: float in [-8.0, 5.0]: Outposts._box(st, Vector3(half * 2.0, 0.9, 0.7), Vector3(0, y, q))
			var bays := 20
			for b in bays:
				var x0 := lerpf(-half, half, b / float(bays))
				var x1 := lerpf(-half, half, (b + 1) / float(bays))
				Outposts._strut(st, Vector3(x0, -8.0 if b % 2 else 5.0, q), Vector3(x1, 5.0 if b % 2 else -8.0, q), 0.38)
				Outposts._box(st, Vector3(0.5, 13.0, 0.5), Vector3(x0, -1.5, q))
		for b in 11: Outposts._box(st, Vector3(0.6, 0.6, 9.6), Vector3(lerpf(-half, half, b / 10.0), -8.0, 0))
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = iron
		add_child(m)
		var r := c.frame.radius + float(x[1]) + rng.randf_range(74.0, 118.0)
		bridges.append([m, [float(up.x) * r, float(up.y) * r, float(up.z) * r], Basis(fwd.cross(up).normalized(), up, -fwd), half])


## Point i of its middle, a little above the rim.
func place(i: int) -> Vector3:
	var d: Vector3 = points[i][0]
	var r := player.frame.radius + float(points[i][1]) + RIM + 40.0
	return player.frame.to_world(float(d.x) * r, float(d.y) * r, float(d.z) * r)


## [metres from its middle line, metres above its floor, metres along] for where you are.
func where() -> Array:
	var up := player.frame.up_dir()
	var best := 1e12
	var at := 0
	for i in range(0, POINTS, 2):
		var d := (points[i][0] as Vector3).distance_squared_to(up)
		if d < best:
			best = d
			at = i
	var pick := [1e12, 0.0, 0.0]
	for i in range(maxi(at - 2, 0), mini(at + 2, POINTS - 1)):
		var a: Vector3 = points[i][0]
		var ab: Vector3 = (points[i + 1][0] as Vector3) - a
		var t := clampf((up - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var far := up.distance_to(a + ab * t) * player.frame.radius
		if far < pick[0]: pick = [far, player.flight.altitude - lerpf(points[i][1], points[i + 1][1], t), (i + t) * STRIDE]
	return pick


func update() -> void:
	link.world.clear()
	line.update()
	var w0 := where()
	deep = float(w0[0]) < 260.0 and float(w0[1]) < RIM
	var b := player.frame.basis()
	var f := player.flight
	for x: Array in bridges:
		var w := player.frame.to_world(x[1][0], x[1][1], x[1][2])
		var n: Node3D = x[0]
		n.visible = w.length() < 12000.0
		if not n.visible: continue
		n.transform = Transform3D(b * x[2], w)
		if f.mode == Flight.Mode.WRECKED or w.distance_to(player.war.me()) > 300.0: continue
		var l := n.basis.transposed() * (player.war.me() - w)
		if absf(l.x) < float(x[3]) and absf(l.z) < 7.0 and l.y > -10.5 and l.y < 7.0: f.wreck("Hit a bridge")
