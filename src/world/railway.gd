class_name Railway
extends Skyway
## Railways on long low viaducts, and the trains on them: one line between two towns, and in some towns a line that runs in a circle.
## Trains stop at the stations. Shoot one up and it comes off the rails; another one runs a while later.

class Train:
	var link: Skyway.Link
	var u := 0.0 # metres along, of its front
	var way := 1.0
	var speed := 0.0
	var top := 62.0
	var wait := 0.0
	var hp := HP
	var dead := -1.0
	var cars: Array[MeshInstance3D] = []
	var at: Array[Vector3] = []
	var side := 1.0
	var honk := 5.0
	var burst := 0
	var home: Campaign.Site # for one that runs in a circle

const HP := 90.0
const CARS := 7
const GAP := 25.0
const BACK_AFTER := 80.0

var player: Player
var trains: Array[Train] = []
var circles := {} # link -> its town
var _head: ArrayMesh
var _car: ArrayMesh
var _glass: StandardMaterial3D # lit at night


func _init() -> void:
	half = 3.4
	clear = 11.0
	slope = 0.11
	calm = 330.0
	word = "railway"


func start(p: Player) -> void:
	player = p
	var c := p.campaign
	frame = c.frame
	_b = c.builder
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form == "")
	var best := 1e12
	var pair := []
	for i in towns.size():
		for j in i:
			var d := c._apart(towns[i].dir, towns[j].dir)
			# rather between two towns that no road joins
			if p.skyway and p.skyway.links.any(func(l: Link) -> bool: return l.a in [towns[i], towns[j]] and l.b in [towns[i], towns[j]]): d += 40000.0
			if d > 2500.0 and d < minf(best, Skyway.LONGEST + 40000.0) and c._apart(towns[i].dir, towns[j].dir) < Skyway.LONGEST:
				best = d
				pair = [towns[i], towns[j]]
	if not pair.is_empty(): await _lay(c, pair[0], pair[1], c._apart(pair[0].dir, pair[1].dir))
	for s: Campaign.Site in towns:
		if s.circle: await _ring(c, s)
	_make_cars(c)
	for l in links:
		for i in (2 if l.long > 9000.0 and not circles.has(l) else 1):
			var t := Train.new()
			t.link = l
			t.home = circles.get(l)
			t.u = l.long * (0.3 + 0.5 * i)
			t.way = 1.0 if i == 0 else -1.0
			if t.home: t.top = 30.0
			for k in CARS:
				var m := MeshInstance3D.new()
				m.mesh = _head if k == 0 or k == CARS - 1 else _car
				add_child(m)
				t.cars.append(m)
				t.at.append(Vector3(0, -1e6, 0))
			trains.append(t)


func _end(c: Campaign, s: Campaign.Site, to: Campaign.Site) -> Array:
	var ax := c._axes(s)
	var side := signf((Vector3(to.dir[0], to.dir[1], to.dir[2]) - Vector3(s.dir[0], s.dir[1], s.dir[2])).dot(ax.x) + 1e-6)
	var p := Unit.spot(c.frame, s.dir, side * (Layout.reach(s, side, Wards.RAIL_CITY) + 19.0 if s.city else Layout.reach(s, side, Wards.RAIL) + 54.0), Wards.RAIL_CITY if s.city else Wards.RAIL, 0.0)
	PlanetFrame._normalize(p)
	return [Vector3(p[0], p[1], p[2]), ax.x * side]


## A line round a town, low where planes come in to land and high where the roads leave.
func _ring(c: Campaign, s: Campaign.Site) -> void:
	var l := Link.new()
	l.a = s
	l.b = s
	var r := maxf(s.pad, Wards.edge(s)) + 250.0
	var n := int(TAU * r / 40.0)
	n += n % 2
	l.step = TAU * r / n
	l.long = l.step * n
	var lift := PackedFloat32Array()
	for i in n + 1:
		var a := TAU * i / n
		var p := Unit.spot(c.frame, s.dir, cos(a) * r, sin(a) * r, 0.0)
		PlanetFrame._normalize(p)
		l.dirs.append(Vector3(p[0], p[1], p[2]))
		lift.append(lerpf(20.0, 4.0, smoothstep(0.5, 0.85, absf(sin(a)))))
	await _raise(c, l, lift)
	var top := maxf(l.high[0], l.high[n])
	l.high[0] = top
	l.high[n] = top
	_even(l)
	for i in range(0, n, CHUNK): _chunk(l, i, mini(i + CHUNK, n))
	circles[l] = s
	links.append(l)


func _strips(l: Link, i: int) -> Array:
	var stone := Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5)
	var iron := Builder.ink(Builder.METAL)
	var out := [
		[Vector2(-half, 0), Vector2(half, 0), Vector2(0, 1), Builder.ink(Builder.GRAVEL)],
		[Vector2(-1.6, -2.4), Vector2(1.6, -2.4), Vector2(0, -1), stone]]
	for q: float in [-1.0, 1.0]:
		out.append([Vector2(q * half, 0), Vector2(q * half, 0.5), Vector2(-q, 0), stone])
		out.append([Vector2(q * half, 0.5), Vector2(q * (half + 0.4), 0.5), Vector2(0, 1), iron])
		out.append([Vector2(q * (half + 0.4), 0.5), Vector2(q * (half + 0.4), -0.7), Vector2(q, 0), stone])
		out.append([Vector2(q * (half + 0.4), -0.7), Vector2(q * 1.6, -2.4), Vector2(q * 0.5, -1), stone])
		for e: float in [-0.12, 0.12]: out.append([Vector2(q * 0.9 + e, 0), Vector2(q * 0.9 + e, 0.28), Vector2(signf(e), 0), iron])
		out.append([Vector2(q * 0.9 - 0.12, 0.28), Vector2(q * 0.9 + 0.12, 0.28), Vector2(0, 1), iron])
		if not l.a == l.b and (i == 0 or i == l.dirs.size() - 2): # a station: platforms under a long roof
			out.append([Vector2(q * (half + 0.4), 1.1), Vector2(q * (half + 6.0), 1.1), Vector2(0, 1), Builder.ink(Builder.PAVING)])
			out.append([Vector2(q * (half + 0.4), -0.7), Vector2(q * (half + 0.4), 1.1), Vector2(-q, 0), stone])
			out.append([Vector2(q * (half + 6.0), -6.0), Vector2(q * (half + 6.0), 7.5), Vector2(q, 0), Builder.ink(Builder.GLASS)])
			out.append([Vector2(q * (half + 6.0), 1.1), Vector2(q * (half + 6.0), 7.5), Vector2(-q, 0), Builder.ink(Builder.GLASS)])
			out.append([Vector2(q * (half + 6.5), 7.5), Vector2(0, 9.5), Vector2(q * 0.2, 1), iron])
			out.append([Vector2(q * (half + 6.5), 7.4), Vector2(0, 9.4), Vector2(-q * 0.2, -1), Builder.ink(Builder.METAL, 0, 0.6)])
	return out


# ------------------------------------------------------------------ the trains

func _make_cars(c: Campaign) -> void:
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.72, 0.72, 0.70)
	body.metallic = 0.45
	body.roughness = 0.32
	var band := StandardMaterial3D.new()
	band.albedo_color = c.accent.lerp(Color(0.25, 0.25, 0.25), 0.25)
	band.metallic = 0.3
	band.roughness = 0.4
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.02, 0.025, 0.03)
	glass.roughness = 0.08
	glass.emission_enabled = true
	glass.emission = Color(1.0, 0.72, 0.4)
	glass.emission_energy_multiplier = 0.0
	_glass = glass
	var lamp := StandardMaterial3D.new()
	lamp.albedo_color = Color.BLACK
	lamp.emission_enabled = true
	lamp.emission = Color(1.0, 0.92, 0.75)
	lamp.emission_energy_multiplier = 14.0
	# [z, half width, bottom, top] from the front
	var plain := [[-11.8, 1.45, 0.75, 3.95], [-11.6, 1.62, 0.6, 4.1], [11.6, 1.62, 0.6, 4.1], [11.8, 1.45, 0.75, 3.95]]
	var nose := [[-14.6, 0.12, 0.85, 1.15], [-14.3, 0.55, 0.65, 1.55], [-13.2, 1.0, 0.55, 2.15], [-11.4, 1.35, 0.5, 2.95], [-9.0, 1.55, 0.5, 3.7], [-6.0, 1.62, 0.6, 4.1], [11.6, 1.62, 0.6, 4.1], [11.8, 1.45, 0.75, 3.95]]
	_car = _loft(plain, body)
	_side(_car, -10.6, 10.6, glass, band)
	_head = _loft(nose, body)
	_side(_head, -4.6, 10.6, glass, band)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q: float in [-1.0, 1.0]: Outposts._box(st, Vector3(0.34, 0.2, 0.5), Vector3(q * 0.62, 1.35, -13.65))
	st.commit(_head)
	_head.surface_set_material(_head.get_surface_count() - 1, lamp)
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	Outposts._box(st, Vector3(1.9, 0.75, 0.12), Vector3(0, 3.14, -10.3), Basis(Vector3.RIGHT, 0.98 - PI / 2.0))
	st.commit(_head)
	_head.surface_set_material(_head.get_surface_count() - 1, glass)


func _loft(rows: Array, m: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
	var pt := func(r: Array, i: int) -> Vector3:
		var a := TAU * i / n
		var x := signf(cos(a)) * pow(absf(cos(a)), 0.5)
		var y := signf(sin(a)) * pow(absf(sin(a)), 0.5)
		return Vector3(x * float(r[1]), lerpf(r[2], r[3], y * 0.5 + 0.5), r[0])
	for k in rows.size() - 1:
		for i in n:
			for q: Vector2i in [Vector2i(k, i), Vector2i(k + 1, i), Vector2i(k + 1, i + 1), Vector2i(k, i), Vector2i(k + 1, i + 1), Vector2i(k, i + 1)]:
				st.set_smooth_group(0 if q.x > 0 else 1)
				st.add_vertex(pt.call(rows[q.x], q.y % n))
	for e: int in [0, rows.size() - 1]:
		var mid := Vector3(0, (float(rows[e][2]) + float(rows[e][3])) * 0.5, rows[e][0])
		for i in n:
			st.set_smooth_group(2)
			var a: Vector3 = pt.call(rows[e], i)
			var b: Vector3 = pt.call(rows[e], (i + 1) % n)
			for v: Vector3 in ([mid, a, b] if e == 0 else [mid, b, a]): st.add_vertex(v)
	st.generate_normals()
	var out := st.commit()
	out.surface_set_material(0, m)
	return out


func _side(mesh: ArrayMesh, z0: float, z1: float, glass: Material, band: Material) -> void:
	for x: Array in [[glass, 2.55, 3.3, 1.625], [band, 1.35, 1.75, 1.64]]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for q: float in [-1.0, 1.0]: Outposts._box(st, Vector3(0.06, x[2] - x[1], z1 - z0), Vector3(q * float(x[3]), (float(x[1]) + float(x[2])) * 0.5, (z0 + z1) * 0.5))
		st.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, x[0])


func run(dt: float) -> void:
	for l in links: l.world.clear()
	update()
	if _glass: _glass.emission_energy_multiplier = 0.9 * smoothstep(0.16, -0.06, player.sun_height)
	var me := player.war.me()
	var now := player.war.clock
	for t in trains:
		var l := t.link
		var gone := maxf(now - t.dead, 0.0) if t.dead >= 0.0 else 0.0
		if t.dead > now: # gone back to before it was hit
			t.dead = -1.0
			t.hp = HP
		if t.dead >= 0.0 and gone > BACK_AFTER:
			t.dead = -1.0
			t.hp = HP
			t.speed = 0.0
			t.u = 0.0 if t.home else (GAP * CARS if t.way > 0.0 else l.long - GAP * CARS)
			gone = 0.0
		if t.dead < 0.0:
			if t.home:
				t.speed = move_toward(t.speed, t.top, 3.0 * dt)
				t.u = fposmod(t.u + t.speed * dt, l.long)
			elif t.wait > 0.0:
				t.wait -= dt
				t.speed = 0.0
			else:
				var left := l.long - t.u if t.way > 0.0 else t.u
				t.speed = minf(move_toward(t.speed, t.top, 3.5 * dt), sqrt(maxf(left - 6.0, 0.0) * 7.0) + 0.6)
				t.u += t.way * t.speed * dt
				if left < 6.5: # the last car becomes the first
					t.way = -t.way
					t.u += t.way * GAP * (CARS - 1)
					t.wait = 9.0
		var middle := point(l, clampi(int(t.u / l.step), 0, l.dirs.size() - 1))
		var seen := middle.length() < 9000.0
		if seen and t.dead < 0.0 and middle.distance_to(me) < 900.0:
			t.honk -= dt
			if t.honk <= 0.0:
				t.honk = randf_range(16.0, 38.0)
				player.war.fx.heard.append(["train", t.at[0] if t.at[0].y > -1e5 else middle, 1.5, func() -> Vector3: return t.at[0] if t.dead < 0.0 and t.at[0].y > -1e5 else Vector3.INF])
		for k in CARS:
			var m := t.cars[k]
			m.visible = seen and gone < 45.0
			if not m.visible:
				t.at[k] = Vector3(0, -1e6, 0)
				continue
			var u := t.u - t.way * GAP * k
			var a := along(l, _wrap(t, u + t.way * 8.0))
			var b := along(l, _wrap(t, u - t.way * 8.0))
			var up: Vector3 = (a[2] + b[2]).normalized()
			var fwd: Vector3 = ((a[0] as Vector3) - b[0]).normalized()
			if fwd.length() < 0.5: fwd = a[1] * t.way
			var pos: Vector3 = ((a[0] as Vector3) + b[0]) * 0.5 + up * 0.28
			var rot := Basis.looking_at(fwd if k < CARS - 1 else -fwd, up)
			if t.dead >= 0.0: _tumble(t, k, gone, l, u, pos, rot, fwd, up, m)
			else: m.transform = Transform3D(rot, pos)
			t.at[k] = m.position
			if gone == 0.0 and player.flight.mode == Flight.Mode.FLY:
				var q := rot.transposed() * (me - pos)
				if absf(q.z) < 14.0 and absf(q.x) < 4.5 and q.y > -1.0 and q.y < 6.0: player.flight.wreck("Hit a train")


func _wrap(t: Train, u: float) -> float:
	return fposmod(u, t.link.long) if t.home else clampf(u, 0.0, t.link.long)


## Off the rails: the cars fold up, slide on, and go over the edge.
func _tumble(t: Train, k: int, gone: float, l: Link, u: float, pos: Vector3, rot: Basis, fwd: Vector3, up: Vector3, m: MeshInstance3D) -> void:
	var g := maxf(gone - k * 0.13, 0.0)
	var i := clampi(int(_wrap(t, u) / l.step), 0, l.dirs.size() - 1)
	var deep := maxf(l.high[i] - maxf(l.land[i], 0.0) - 1.0, 0.0)
	var slide := minf(g, 2.6)
	var out := (1.0 if k % 2 else -1.0) * t.side * minf(g * 5.5, 11.0 + k)
	var over := maxf(g - 0.75, 0.0)
	var drop := minf(4.9 * over * over, deep)
	var side := fwd.cross(up)
	pos += fwd * t.speed * (slide - slide * slide * 0.19) * 0.6 + side * out - up * drop
	var turn := minf(g, 2.2)
	m.transform = Transform3D(Basis(up, turn * 0.32 * (1.0 if k % 2 else -1.0)) * Basis(fwd, turn * 0.6 * signf(out)) * rot, pos)
	if t.burst == k and g > 0.9:
		t.burst += 1
		var fx := player.war.fx
		fx.boom("ground", pos, 1.5)
		fx.blaze(pos, 26.0, 1.1)
		fx.fireball(pos + up * 3.0, randf_range(9.0, 15.0), 2, 1.2, 2.5, 7.0)


func derail(t: Train) -> void:
	t.dead = player.war.clock
	t.side = 1.0 if randf() < 0.5 else -1.0
	t.burst = 0
	player.war.fx.boom("huge", t.at[0], 0.4)
	player.law.did(player, "train", func() -> void:
		t.dead = -1.0
		t.hp = HP, t.link.a)


## Your shot flies from a to b. Did it hit a train?
func shot(a: Vector3, b: Vector3, much: float, wide := 0.0) -> bool:
	for t in trains:
		if t.dead >= 0.0 or t.at[0].y < -1e5 and t.at[CARS - 1].y < -1e5: continue
		for k in CARS:
			var mid := t.at[k] + Vector3(0, 2.3, 0)
			if (mid - b).length_squared() > 90000.0: continue
			var z := t.cars[k].basis.z * 10.0
			var near := Geometry3D.get_closest_points_between_segments(a, b, mid - z, mid + z)
			if near[0].distance_to(near[1]) < 2.7 + wide * 0.5:
				t.hp -= much
				player.law.harm(player)
				if t.hp <= 0.0: derail(t)
				return true
	return false


func blast(at: Vector3, wide: float) -> void:
	for t in trains:
		if t.dead < 0.0 and t.at.any(func(p: Vector3) -> bool: return p.distance_to(at) < wide * 0.7): derail(t)
