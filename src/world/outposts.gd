class_name Outposts
extends Node3D
## What the raiders have built on this world: radar dishes on the heights, fuel depots and signal towers. They take a lot of bombing,
## pay well, and losing them hurts the raiders: without radar they come later, without fuel fewer of them, without signals no heavies.
## Destroyed ones are rebuilt after a few days.

class Post:
	var kind := "dish"
	var dir := [0.0, 1.0, 0.0]
	var height := 0.0
	var unit: Unit
	var guards: Array[Unit] = []
	var spin: Node3D
	var gone := false

const PLAN := ["dish", "depot", "dish", "relay"]
const NAMES := {"dish": "Radar dish", "depot": "Fuel depot", "relay": "Signal tower"}
const NEWS := {"dish": "The raiders are blind.  They will come later", "depot": "The raiders are short of fuel.  Fewer will come", "relay": "The raiders cannot call their heavies"}
const SIZE := {"dish": [13.0, 34.0], "depot": [26.0, 17.0], "relay": [5.0, 64.0]} # what you can fly into: radius and height
const REBUILT := 4 # days

var player: Player
var posts: Array[Post] = []
static var _meshes := {}
static var _steel: StandardMaterial3D
static var _white: StandardMaterial3D
static var _lamp: StandardMaterial3D


func setup(p: Player) -> void:
	player = p
	p.war.killed.connect(_killed)
	var c := p.campaign
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form != "sunken")
	if towns.is_empty() or c.warden: return
	var rng := RandomNumberGenerator.new()
	rng.seed = c.world_seed * 313 + 5
	var small := p.frame.radius < 12000.0
	for n in (2 if small else PLAN.size()):
		var tries := []
		var ask := PackedVector3Array()
		for i in 20:
			var s: Campaign.Site = towns[(n + (0 if i < 14 else i)) % towns.size()] # each near a town of its own, if the land allows
			var a := rng.randf() * TAU
			var d := rng.randf_range(1500.0, 2600.0) if small else rng.randf_range(2600.0, 6500.0)
			var q := Unit.spot(p.frame, s.dir, sin(a) * d, cos(a) * d, 0.0)
			PlanetFrame._normalize(q)
			tries.append(q)
			var e := Unit.spot(p.frame, q, 28.0, 20.0, 0.0)
			PlanetFrame._normalize(e)
			ask.append(Vector3(q[0], q[1], q[2]))
			ask.append(Vector3(e[0], e[1], e[2]))
		var h := await c._probe(ask)
		var best := -1e9
		var x := Post.new()
		x.kind = PLAN[n]
		for i in tries.size():
			var steep := absf(h[i * 2] - h[i * 2 + 1])
			var score := (h[i * 2] * 0.12 if x.kind != "depot" else 0.0) - steep * 4.0
			if h[i * 2] < 8.0: score -= 5000.0
			for s in c.sites: if c._apart(tries[i], s.dir) < (1200.0 if small else 2300.0): score -= 3000.0
			for o in posts: if c._apart(tries[i], o.dir) < 1500.0: score -= 2000.0
			if score > best:
				best = score
				x.dir = tries[i]
				x.height = minf(h[i * 2], h[i * 2 + 1])
		if best < -900.0: continue
		var when: Dictionary = Galaxy.razed.get(Galaxy.here, {})
		x.gone = when.has(posts.size()) and Powers.day - int(when[posts.size()]) < REBUILT
		posts.append(x)


func place(x: Post) -> Vector3:
	var r := player.frame.radius + x.height
	return player.frame.to_world(x.dir[0] * r, x.dir[1] * r, x.dir[2] * r)


## Is there still one of these working?
func works(kind: String) -> bool:
	return posts.any(func(x: Post) -> bool: return x.kind == kind and not x.gone)


## Were there any, and have you destroyed them all?
func lost(kind: String) -> bool:
	return not works(kind) and posts.any(func(x: Post) -> bool: return x.kind == kind)


func _wake(x: Post) -> void:
	var at := Unit.spot(player.frame, x.dir, 0, 0, x.height)
	var u := player.war.add(x.kind, Unit.Team.RAIDERS, at, Vector3.FORWARD, Campaign.RAIDER, Campaign.RAIDER_GLOW)
	x.unit = u
	_dress(x, u)
	for i in 2:
		var g := player.war.add(["launcher", "artillery"][i], Unit.Team.RAIDERS, Unit.spot(player.frame, x.dir, 62.0 - i * 124.0, 30.0, x.height), Vector3.FORWARD, Campaign.RAIDER, Campaign.RAIDER_GLOW)
		x.guards.append(g)


func _sleep(x: Post) -> void:
	for u: Variant in [x.unit] + x.guards: # some may be gone already
		if is_instance_valid(u) and u in player.war.units: player.war.drop(u)
	x.unit = null
	x.spin = null
	x.guards.clear()


func _killed(u: Unit, by_you: bool) -> void:
	for i in posts.size():
		var x := posts[i]
		if x.unit != u: continue
		x.gone = true
		var at := u.pos
		var fx := player.war.fx
		for k in (7 if x.kind == "depot" else 3):
			fx.fireball(at + Vector3(randf_range(-18, 18), randf_range(4, 26), randf_range(-18, 18)), randf_range(16.0, 34.0), 3, 1.4, 2.5, 9.0)
		fx.boom("ground", at + Vector3(0, 8, 0), 3.2)
		fx.rubble(at, 2.4)
		fx.heard.append(["blast_huge" if x.kind == "depot" else "collapse", at, 2.5])
		if x.spin: x.spin.rotation = Vector3(0.9, x.spin.rotation.y, 0.35)
		if by_you: player.campaign.say("%s destroyed.   %s" % [NAMES[x.kind], NEWS[x.kind]], 7.0)
		(Galaxy.razed.get_or_add(Galaxy.here, {}) as Dictionary)[i] = Powers.day
		Galaxy.save()


func update(dt: float) -> void:
	var me := player.war.me()
	for i in posts.size():
		var x := posts[i]
		var p := place(x)
		var far := p.distance_to(me)
		if x.unit == null:
			if far < 9000.0 and not x.gone: _wake(x)
			continue
		if far > 12500.0:
			_sleep(x)
			continue
		if x.gone and x.unit.alive: # you went back to before it fell
			x.gone = false
			if x.spin: x.spin.rotation = Vector3.ZERO
			(Galaxy.razed.get(Galaxy.here, {}) as Dictionary).erase(i)
		if x.spin and not x.gone: x.spin.rotation.y += dt * 0.5
		var f := player.flight
		if x.gone or f.mode != Flight.Mode.FLY: continue
		var size: Array = SIZE[x.kind]
		var up := me.y - p.y
		if up > -5.0 and up < float(size[1]) and Vector2(me.x - p.x, me.z - p.z).length() < float(size[0]) + 3.0: f.wreck("Hit a %s" % String(NAMES[x.kind]).to_lower())


# ------------------------------------------------------------------ how they look

static func _tube(st: SurfaceTool, r0: float, r1: float, y0: float, y1: float, at := Vector3.ZERO, turn := Basis.IDENTITY, sides := 14) -> void:
	var c := CylinderMesh.new()
	c.bottom_radius = r0
	c.top_radius = r1
	c.height = y1 - y0
	c.radial_segments = sides
	c.rings = 1
	st.append_from(c, 0, Transform3D(turn, at) * Transform3D(Basis.IDENTITY, Vector3(0, (y0 + y1) * 0.5, 0)))


static func _box(st: SurfaceTool, size: Vector3, at: Vector3, turn := Basis.IDENTITY) -> void:
	var b := BoxMesh.new()
	b.size = size
	st.append_from(b, 0, Transform3D(turn, at))


static func _strut(st: SurfaceTool, a: Vector3, b: Vector3, r: float) -> void:
	var y := (b - a).normalized()
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	_tube(st, r, r, 0.0, a.distance_to(b), a, Basis(x, y, x.cross(y)), 6)


static func _bowl(st: SurfaceTool, r: float, deep: float) -> void: # opens toward -z, both sides
	var n := 36
	var rows := 8
	for side: float in [1.0, -1.0]:
		for j in rows:
			for i in n:
				var p := []
				for q: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i + 1, j + 1), Vector2i(i, j + 1)]:
					var t := q.y / float(rows)
					var a := TAU * q.x / n
					var nm := Vector3(-cos(a) * t * deep * 2.0 / r, -sin(a) * t * deep * 2.0 / r, -1.0).normalized() * side
					p.append([Vector3(cos(a) * r * t, sin(a) * r * t, -deep * t * t + (0.0 if side > 0.0 else 0.35)), nm])
				for k: int in ([0, 1, 2, 0, 2, 3] if side > 0.0 else [0, 2, 1, 0, 3, 2]):
					st.set_normal(p[k][1])
					st.add_vertex(p[k][0])


static func _parts(kind: String) -> Array: # [[mesh, turns with the dish]]
	if _meshes.has(kind): return _meshes[kind]
	if _steel == null:
		_steel = StandardMaterial3D.new()
		_steel.albedo_color = Color(0.17, 0.17, 0.18)
		_steel.metallic = 0.5
		_steel.roughness = 0.55
		_white = StandardMaterial3D.new()
		_white.albedo_color = Color(0.55, 0.54, 0.50)
		_white.roughness = 0.62
		_lamp = StandardMaterial3D.new()
		_lamp.albedo_color = Color.BLACK
		_lamp.emission_enabled = true
		_lamp.emission = Campaign.RAIDER_GLOW
		_lamp.emission_energy_multiplier = 12.0
	var out := []
	var make := func(fill: Callable, m: Material, turns: bool) -> void:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		fill.call(st)
		var mesh := st.commit()
		mesh.surface_set_material(0, m)
		out.append([mesh, turns])
	match kind:
		"dish":
			make.call(func(st: SurfaceTool) -> void:
				_tube(st, 9.0, 8.0, -8.0, 4.0, Vector3.ZERO, Basis.IDENTITY, 24)
				_tube(st, 4.2, 3.2, 4.0, 15.0, Vector3.ZERO, Basis.IDENTITY, 20)
				_box(st, Vector3(9, 6, 7), Vector3(14, 1.5, 6)), _white, false)
			make.call(func(st: SurfaceTool) -> void: _bowl(st, 15.0, 5.0), _white, true)
			make.call(func(st: SurfaceTool) -> void:
				_box(st, Vector3(7, 4, 5), Vector3(0, -3, 3.5))
				for i in 12: _strut(st, Vector3(cos(TAU * i / 12), sin(TAU * i / 12), 0) * 3.0 + Vector3(0, 0, 1.4), Vector3(cos(TAU * i / 12) * 14.0, sin(TAU * i / 12) * 14.0, -3.9), 0.2)
				for i in 3: _strut(st, Vector3(cos(TAU * i / 3 + 0.5) * 11.0, sin(TAU * i / 3 + 0.5) * 11.0, -2.8), Vector3(0, 0, -12.0), 0.17)
				_box(st, Vector3(1.8, 1.8, 2.4), Vector3(0, 0, -12.4)), _steel, true)
			make.call(func(st: SurfaceTool) -> void: _box(st, Vector3(0.9, 0.9, 0.9), Vector3(0, 0, -14.0)), _lamp, true)
		"depot":
			make.call(func(st: SurfaceTool) -> void:
				for i in 4:
					var at := Vector3(-13.0 + 26.0 * (i % 2), 0, -13.0 + 26.0 * (i / 2))
					_tube(st, 9.5, 9.5, -8.0, 12.0, at, Basis.IDENTITY, 28)
					_tube(st, 9.5, 1.0, 12.0, 14.5, at, Basis.IDENTITY, 28)
				_box(st, Vector3(8, 9, 6), Vector3(0, 1.5, 30)), _white, false)
			make.call(func(st: SurfaceTool) -> void:
				for i in 4:
					var at := Vector3(-13.0 + 26.0 * (i % 2), 0, -13.0 + 26.0 * (i / 2))
					for y: float in [3.0, 7.5, 12.0]: _tube(st, 9.75, 9.75, y - 0.2, y + 0.2, at, Basis.IDENTITY, 28)
					_strut(st, at + Vector3(0, 13, 0), Vector3(0, 13, 0), 0.5)
				_strut(st, Vector3(0, 13, 0), Vector3(0, 0, 28), 0.6), _steel, false)
			make.call(func(st: SurfaceTool) -> void: for i in 4: _box(st, Vector3(0.9, 0.9, 0.9), Vector3(-13.0 + 26.0 * (i % 2), 15.2, -13.0 + 26.0 * (i / 2))), _lamp, false)
		"relay":
			make.call(func(st: SurfaceTool) -> void:
				var wide := func(y: float) -> float: return lerpf(5.5, 0.9, y / 62.0)
				for j in 10:
					var y0 := j * 6.2
					var y1 := y0 + 6.2
					for i in 4:
						var a := Vector3(1, 0, 1).rotated(Vector3.UP, i * PI / 2.0)
						var b := a.rotated(Vector3.UP, PI / 2.0)
						var w0: float = wide.call(y0)
						var w1: float = wide.call(y1)
						_strut(st, a * w0 + Vector3(0, y0, 0), a * w1 + Vector3(0, y1, 0), 0.26)
						_strut(st, a * w0 + Vector3(0, y0, 0), b * w1 + Vector3(0, y1, 0), 0.15)
						_strut(st, a * w1 + Vector3(0, y1, 0), b * w1 + Vector3(0, y1, 0), 0.15), _steel, false)
			make.call(func(st: SurfaceTool) -> void:
				_box(st, Vector3(16, 8, 16), Vector3(0, -2.5, 0))
				for i in 5: _tube(st, 1.9, 1.9, -0.5, 0.5, Vector3(0, 34.0 + i * 5.0, 0) + Vector3(2.6, 0, 0).rotated(Vector3.UP, i * 1.9), Basis(Vector3.UP, i * 1.9) * Basis(Vector3.BACK, PI / 2.0), 18), _white, false)
			make.call(func(st: SurfaceTool) -> void: for y: float in [21.0, 42.0, 63.0]: _box(st, Vector3(1.1, 1.1, 1.1), Vector3(0, y, 0)), _lamp, false)
	_meshes[kind] = out
	return out


func _dress(x: Post, u: Unit) -> void:
	x.spin = null
	if x.kind == "dish":
		x.spin = Node3D.new()
		x.spin.position = Vector3(0, 19.0, 0)
		u.add_child(x.spin)
	for part: Array in _parts(x.kind):
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		if part[1]:
			mi.rotation.x = 0.35 # looks up a little
			x.spin.add_child(mi)
		else: u.add_child(mi)
