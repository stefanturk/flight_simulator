class_name Capital
extends Node3D
## The raiders' great ship. Four shield generators hold its hatches shut. Break them, fly in through one end,
## shoot the core, and be out of the other end before it goes up.
## Everything that matters is read from its units and the war clock, so going back in time just works.

const BOW := -560.0
const STERN := 540.0
const CORE_Z := 60.0
const TUNNEL := 36.0
const FUSE := 12.0
# along the ship: place, half width, top, bottom
const SHAPE := [[-560.0, 46.0, 44.0, -44.0], [-500.0, 62.0, 50.0, -52.0], [-300.0, 110.0, 60.0, -70.0], [-290.0, 128.0, 60.0, -70.0], [100.0, 190.0, 74.0, -95.0], [112.0, 206.0, 74.0, -95.0], [420.0, 232.0, 82.0, -80.0], [540.0, 206.0, 60.0, -60.0]]
# the bridge and its base: centre, half size
const TOWERS := [[Vector3(0, 96, 390), Vector3(62, 20, 70)], [Vector3(0, 136, 405), Vector3(30, 26, 38)], [Vector3(0, 170, 398), Vector3(54, 9, 20)]]

var campaign: Campaign
var site: Campaign.Site
var war: War
var gens: Array[Unit] = []
var core: Unit
var dead := false
var open := 0.0
var fuse := -1.0
var you_inside := false
var _halves: Array[Node3D] = []
var _doors: Array = []
var _inner: ShaderMaterial
var _light := OmniLight3D.new()
var _spin: Array[Node3D] = []
var _next_boom := 0.0
var _said := false
var _after := 0.0
var _trails: Array = []
var _ring_node := MeshInstance3D.new()
var _ring_mat := StandardMaterial3D.new()
var _blasts := 0


static func section(z: float) -> Vector3: # half width, top, bottom
	if z <= SHAPE[0][0]: return Vector3(SHAPE[0][1], SHAPE[0][2], SHAPE[0][3])
	for i in SHAPE.size() - 1:
		var a: Array = SHAPE[i]
		var b: Array = SHAPE[i + 1]
		if z <= b[0]:
			var k: float = (z - a[0]) / (b[0] - a[0])
			return Vector3(lerpf(a[1], b[1], k), lerpf(a[2], b[2], k), lerpf(a[3], b[3], k))
	return Vector3(SHAPE[-1][1], SHAPE[-1][2], SHAPE[-1][3])


static func tunnel(z: float) -> float: # it widens into a chamber around the core
	var k := clampf(1.0 - absf(z - CORE_Z) / 150.0, 0.0, 1.0)
	return TUNNEL + 27.0 * k * k * (3.0 - 2.0 * k)


static func in_hull(l: Vector3, grow := 0.0) -> bool:
	for t: Array in TOWERS:
		var q := (l - (t[0] as Vector3)).abs() - (t[1] as Vector3)
		if maxf(q.x, maxf(q.y, q.z)) < grow: return true
	if l.z < BOW - grow or l.z > STERN + grow: return false
	var s := section(l.z)
	if l.y > s.y + grow or l.y < s.z - grow: return false
	var side := s.x * (1.0 - 0.28 * maxf(l.y, 0.0) / s.y - 0.4 * maxf(-l.y, 0.0) / -s.z)
	return absf(l.x) < side + grow


static func in_tunnel(l: Vector3, room := 0.0) -> bool:
	return Vector2(l.x, l.y).length() < tunnel(l.z) - room


func local(p: Vector3) -> Vector3:
	return basis.transposed() * (p - position)


## Does solid ship stand in this round's way?
func stops(b: Vector3) -> bool:
	if dead: return false
	var l := local(b)
	if absf(l.z) > 640.0 or absf(l.x) > 240.0 or absf(l.y) > 190.0: return false
	if open < 0.8 and Vector2(l.x, l.y).length() < TUNNEL and (absf(l.z - BOW) < 12.0 or absf(l.z - STERN) < 12.0): return true
	return in_hull(l) and not in_tunnel(l)


## Which way a plane should go to stay clear of it, or zero.
func shove(p: Vector3) -> Vector3:
	if dead: return Vector3.ZERO
	var l := local(p)
	if absf(l.z) > 720.0 or absf(l.x) > 340.0 or absf(l.y) > 270.0: return Vector3.ZERO
	return basis * Vector3(l.x / 240.0, l.y / 110.0 + 0.2, 0.0).normalized()


## Puts it where it belongs, each frame before anything else.
func locate() -> void:
	transform = Transform3D(campaign.frame.basis() * campaign._axes(site), campaign.place(site))


func intro() -> String:
	return "Break its four shield generators"


func setup(c: Campaign, s: Campaign.Site) -> void:
	campaign = c
	site = s
	war = c.war
	_build()
	var put := func(kind: String, p: Vector3) -> Unit:
		var drop := (p.x * p.x + p.z * p.z) / (2.0 * c.frame.radius)
		var u := war.add(kind, Unit.Team.RAIDERS, c._spot(s, p.x, p.z, p.y + drop), Vector3.FORWARD, Color(0.13, 0.13, 0.145), Campaign.RAIDER_GLOW)
		u._pr = c._axes(s)
		u.site = s
		u.level = 3
		s.raiders.append(u)
		return u
	for x: float in [-1.0, 1.0]:
		gens.append(put.call("generator", Vector3(x * 105.0, section(250.0).y + 7.0, 250.0)))
		gens.append(put.call("generator", Vector3(x * 62.0, section(-60.0).z - 7.0, -60.0)))
		put.call("deckgun", Vector3(x * 48.0, section(-400.0).y, -400.0))
		put.call("deckgun", Vector3(x * 120.0, section(80.0).y, 80.0))
		put.call("decklauncher", Vector3(x * 40.0, section(-180.0).y, -180.0))
	core = put.call("core", Vector3(0, 0, CORE_Z))
	core.safe = true
	for m in core.find_children("Ring*", "", true, false): _spin.append(m)
	for i in 4: put.call("fighter", Vector3(-500.0 + i * 330.0, 330.0 + i * 30.0, -500.0))


## Puts you at a place around the ship, flying along it toward the bow. For tests and pictures.
func bring(at: Vector3, speed: float) -> void:
	var p := campaign.player
	for i in 4: # moving the planet turns the ship a little, so close in on it
		campaign.update(0.0)
		var w := position + basis * at
		p.frame.advance(w.x, w.z, 0.0)
		p.flight.altitude = w.y
	campaign.update(0.0)
	p.flight.altitude = (position + basis * at).y
	p.flight.basis = Basis.looking_at((-basis.z).slide(Vector3.UP).normalized())
	p.flight.vel = -p.flight.basis.z * speed
	p.flight.mode = Flight.Mode.FLY
	p._look = p.flight.basis


# ------------------------------------------------------------------ shape

func _ring(z: float) -> PackedVector2Array:
	var s := section(z)
	var c := PackedVector2Array([Vector2(s.x, 0), Vector2(s.x * 0.72, s.y), Vector2(-s.x * 0.72, s.y), Vector2(-s.x, 0), Vector2(-s.x * 0.6, s.z), Vector2(s.x * 0.6, s.z)])
	var out := PackedVector2Array()
	for i in 6: # eight points to a side, so corners stay sharp
		for j in 8: out.append(c[i].lerp(c[(i + 1) % 6], j / 8.0))
	return out


func _build() -> void:
	var hull := ShaderMaterial.new()
	hull.shader = load("res://src/war/capital.gdshader")
	_inner = hull.duplicate()
	_inner.set_shader_parameter(&"inside", 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for half in 2:
		var root := Node3D.new()
		add_child(root)
		_halves.append(root)
		var from := BOW if half == 0 else CORE_Z
		var to := CORE_Z if half == 0 else STERN
		var zs: Array[float] = []
		for i in 21: zs.append(lerpf(from, to, i / 20.0))
		for s: Array in SHAPE:
			if s[0] > from and s[0] < to: zs.append(s[0])
		zs.sort()
		var out := SurfaceTool.new()
		var inn := SurfaceTool.new()
		out.begin(Mesh.PRIMITIVE_TRIANGLES)
		inn.begin(Mesh.PRIMITIVE_TRIANGLES)
		var tri := func(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
			if (b - a).cross(c - a).dot(n) > 0.0: # Godot wants clockwise fronts
				var t := b
				b = c
				c = t
			for v: Vector3 in [a, b, c]:
				st.set_normal(n)
				st.add_vertex(v)
		for i in zs.size() - 1:
			var a := _ring(zs[i])
			var b := _ring(zs[i + 1])
			var ra := tunnel(zs[i])
			var rb := tunnel(zs[i + 1])
			for j in 48:
				var k := (j + 1) % 48
				var p := [Vector3(a[j].x, a[j].y, zs[i]), Vector3(a[k].x, a[k].y, zs[i]), Vector3(b[k].x, b[k].y, zs[i + 1]), Vector3(b[j].x, b[j].y, zs[i + 1])]
				var n: Vector3 = (p[2] - p[0]).cross(p[3] - p[1]).normalized()
				if n.dot(Vector3(a[j].x + a[k].x, a[j].y + a[k].y, 0)) < 0.0: n = -n
				tri.call(out, p[0], p[1], p[2], n)
				tri.call(out, p[0], p[2], p[3], n)
				var u := Vector2.from_angle(TAU * j / 48.0)
				var w := Vector2.from_angle(TAU * k / 48.0)
				var q := [Vector3(u.x * ra, u.y * ra, zs[i]), Vector3(w.x * ra, w.y * ra, zs[i]), Vector3(w.x * rb, w.y * rb, zs[i + 1]), Vector3(u.x * rb, u.y * rb, zs[i + 1])]
				var m := -Vector3(u.x + w.x, u.y + w.y, 0).normalized()
				tri.call(inn, q[0], q[1], q[2], m)
				tri.call(inn, q[0], q[2], q[3], m)
		for z: float in [from, to]: # the ends, with the tunnel's mouth cut out
			var a := _ring(z)
			var n := Vector3(0, 0, -1.0 if z == from else 1.0)
			for j in 48:
				var k := (j + 1) % 48
				var u := a[j].normalized() * tunnel(z)
				var w := a[k].normalized() * tunnel(z)
				tri.call(out, Vector3(a[j].x, a[j].y, z), Vector3(a[k].x, a[k].y, z), Vector3(w.x, w.y, z), n)
				tri.call(out, Vector3(a[j].x, a[j].y, z), Vector3(w.x, w.y, z), Vector3(u.x, u.y, z), n)
		out.set_material(hull)
		inn.set_material(_inner)
		var mesh := out.commit()
		inn.commit(mesh)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		root.add_child(mi)
		# clutter on the decks, belly, and flanks
		var spots: Array[Transform3D] = []
		for i in 330:
			var z := rng.randf_range(from + 15.0, to - 15.0)
			var s := section(z)
			var where := rng.randi() % 4
			var x := rng.randf_range(-0.66, 0.66) * s.x
			var size := Vector3(rng.randf_range(3, 20), rng.randf_range(1.5, 6), rng.randf_range(4, 34))
			if where < 3:
				var y := s.y if where < 2 else s.z
				if where == 2: x *= 0.85
				var free := true
				for g: Vector2 in [Vector2(105, 250), Vector2(62, -60), Vector2(48, -400), Vector2(120, 80), Vector2(40, -180)]:
					if absf(absf(x) - g.x) < 17.0 + size.x * 0.5 and absf(z - g.y) < 17.0 + size.z * 0.5: free = false
				if free: spots.append(Transform3D(Basis.from_scale(size), Vector3(x, y, z)))
			else:
				var sgn := 1.0 if rng.randf() < 0.5 else -1.0
				spots.append(Transform3D(Basis.from_scale(Vector3(rng.randf_range(4, 9), rng.randf_range(3, 11), rng.randf_range(20, 90))), Vector3(sgn * s.x * 0.985, rng.randf_range(-4, 4), z)))
		if half == 1:
			for t: Array in TOWERS: spots.append(Transform3D(Basis.from_scale((t[1] as Vector3) * 2.0), t[0]))
			for x: float in [-26.0, 0.0, 26.0]: spots.append(Transform3D(Basis.from_scale(Vector3(1.4, 60, 1.4)), Vector3(x, 200, 402)))
		var box := BoxMesh.new()
		box.material = hull
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = box
		mm.instance_count = spots.size()
		for i in spots.size(): mm.set_instance_transform(i, spots[i])
		var many := MultiMeshInstance3D.new()
		many.multimesh = mm
		root.add_child(many)
		# two sliding plates close each mouth
		var end := BOW if half == 0 else STERN
		for sgn: float in [-1.0, 1.0]:
			var d := MeshInstance3D.new()
			var plate := BoxMesh.new()
			plate.size = Vector3(TUNNEL + 1.0, TUNNEL * 2.0 + 2.0, 5.0)
			plate.material = hull
			d.mesh = plate
			root.add_child(d)
			_doors.append([d, sgn, end])
	var flame := StandardMaterial3D.new()
	flame.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame.albedo_color = Color(3.4, 0.75, 0.22)
	for x: float in [-125.0, -78.0, 78.0, 125.0]:
		var e := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 17.0
		c.bottom_radius = 17.0
		c.height = 3.0
		c.material = flame
		e.mesh = c
		e.rotation.x = PI / 2.0
		e.position = Vector3(x, 0, STERN + 1.0)
		_halves[1].add_child(e)
	# the shock ring, flat around the ship
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.70, 0.90, 0.96, 1.0])
	grad.colors = PackedColorArray([Color.BLACK, Color.BLACK, Color(0.35, 0.35, 0.35), Color.WHITE, Color.BLACK])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 512
	tex.height = 512
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_ring_mat.albedo_texture = tex
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ring_mat.render_priority = 9
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(1, 1)
	sheet.material = _ring_mat
	_ring_node.mesh = sheet
	_ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_node.rotation = Vector3(0.12, 0, 0.16)
	_ring_node.position = Vector3(0, 0, CORE_Z)
	_ring_node.visible = false
	add_child(_ring_node)
	_light.light_color = Color(1.0, 0.45, 0.2)
	_light.omni_range = 230.0
	_light.light_energy = 14.0
	_light.position = Vector3(0, 0, CORE_Z)
	add_child(_light)


# ------------------------------------------------------------------ each frame

func _left() -> int:
	var n := 0
	for g in gens:
		if is_instance_valid(g) and g.alive: n += 1
	return n


func step(dt: float) -> void:
	var p := campaign.player
	if dead:
		_fall_apart(dt)
		return
	var left := _left()
	var alive := is_instance_valid(core) and core.alive
	if left == 0 and open == 0.0 and alive: campaign.say("The hatches are opening.  Fly in and shoot the core", 9.0)
	open = move_toward(open, 1.0 if left == 0 else 0.0, dt / 2.5)
	for d: Array in _doors:
		d[0].visible = open < 0.98 # the plates fold away to the sides
		d[0].scale.x = maxf(1.0 - open, 0.02)
		d[0].position = Vector3(d[1] * TUNNEL * (0.5 + open * 0.5), 0, d[2] + (4.0 if d[2] < 0.0 else -4.0))
	for i in _spin.size(): _spin[i].rotate_object_local(Vector3.UP if i == 0 else Vector3.RIGHT, dt * (0.9 + i * 0.5))
	var l := local(war.me())
	you_inside = l.z > BOW and l.z < STERN and in_tunnel(l)
	if alive:
		core.safe = left > 0 or (not you_inside and Vector2(l.x, l.y).length() > 200.0)
		fuse = -1.0
		_said = false
	else:
		fuse = war.clock - core.died if is_instance_valid(core) else fuse + dt
	_inner.set_shader_parameter(&"alarm", 1.0 if fuse >= 0.0 else 0.0)
	_light.light_energy = 14.0 if alive else 26.0 * (0.4 + 0.6 * absf(sin(war.clock * 8.0)))
	if fuse >= 0.0:
		if not _said:
			_said = true
			campaign.say("The core is breaking up.  GET OUT", FUSE)
		_next_boom -= dt
		if _next_boom <= 0.0:
			_next_boom = lerpf(0.5, 0.12, clampf(fuse / FUSE, 0.0, 1.0))
			var z := randf_range(BOW, STERN)
			var a := randf() * TAU
			var r := tunnel(z) - 3.0 if you_inside else section(z).x * 0.9
			war.fx.boom("air", position + basis * Vector3(cos(a) * r, sin(a) * (r if you_inside else section(z).y), z), randf_range(0.5, 1.1))
		if fuse > FUSE:
			_blow(l)
			return
	if p.flight.mode == Flight.Mode.WRECKED or p.rewinding > 0.0: return
	if l.length() > 900.0: return
	var why := ""
	if in_hull(l, 2.5) and not in_tunnel(l, 3.5): why = "Hit the great ship"
	elif open < 0.75 and Vector2(l.x, l.y).length() < TUNNEL and (absf(l.z - BOW) < 6.0 or absf(l.z - STERN) < 6.0): why = "Hit the closed hatch"
	elif alive and Vector2(l.x, l.y).length() < 60.0 and l.distance_to(Vector3(0, 0, CORE_Z)) < 16.0: why = "Hit the core"
	if why != "": p.flight.wreck(why)


func _blow(l: Vector3) -> void:
	dead = true
	_after = 0.0
	_light.light_energy = 60.0
	you_inside = false
	var fx := war.fx
	_blasts = 0
	fx.boom("huge", position + basis * Vector3(0, 20, CORE_Z))
	_ring_node.visible = true
	for u: Variant in site.raiders:
		if is_instance_valid(u) and u.alive and u.spec.move == "fixed": war._gone(u)
		if is_instance_valid(u) and u.spec.move == "fixed":
			u.visible = false
			if u.smoke: u.smoke.on = false
			u.smoke = null
	for i in 2: _trails.append(fx.trail(26.0, 9.0, Color(0.05, 0.045, 0.045, 0.85), 1.0))
	campaign.player._shake = 1.4
	if campaign.player.flight.mode != Flight.Mode.WRECKED and in_hull(l, 45.0): campaign.player.flight.wreck("Caught in the explosion")


## The two halves break apart and go down burning.
func _fall_apart(dt: float) -> void:
	_after += dt
	_light.light_energy *= exp(-1.6 * dt)
	# blasts run from the core out to both ends
	while _blasts < 10 and _after > 0.16 + _blasts * 0.24:
		var way := -1.0 if _blasts % 2 == 0 else 1.0
		var z := CORE_Z + way * (_blasts / 2 + 1) * 105.0
		var side := Vector3(randf_range(-1, 1) * section(z).x * 0.8, randf_range(-50, 60), z)
		war.fx.boom("huge", position + basis * side)
		_blasts += 1
	_ring_node.scale = Vector3.ONE * (60.0 + 2600.0 * (1.0 - exp(-0.9 * _after)))
	_ring_mat.albedo_color = Color(3.0, 1.5, 0.7) * clampf(1.0 - _after / 2.4, 0.0, 1.0)
	_ring_node.visible = _after < 2.4
	if not _halves[0].visible: return
	for i in 2:
		var h := _halves[i]
		var s := -1.0 if i == 0 else 1.0
		h.position += Vector3(s * 3.0, -minf(6.5 * _after, 95.0), s * 24.0) * dt
		h.rotate_object_local(Vector3.RIGHT, s * 0.07 * minf(_after * 0.4, 1.0) * dt)
		h.rotate_object_local(Vector3.BACK, 0.05 * minf(_after * 0.4, 1.0) * dt)
		var broken := position + basis * (h.position + h.basis * Vector3(0, 0, CORE_Z + s * 60.0))
		war.fx.feed(_trails[i], broken, dt)
		if randf() < dt * 2.5: war.fx.boom("air", position + basis * (h.position + h.basis * Vector3(randf_range(-80, 80), 20, CORE_Z + s * randf_range(0, 480))), randf_range(1.0, 2.6))
	if _halves[0].position.y < -site.height - 60.0:
		for i in 2:
			war.fx.boom("ground", position + basis * Vector3(0, -site.height + 25.0, CORE_Z + (i - 0.5) * 500.0), 7.0)
			war.fx.boom("huge", position + basis * Vector3(0, -site.height + 25.0, CORE_Z + (i - 0.5) * 500.0))
			_trails[i].on = false
			_halves[i].visible = false
