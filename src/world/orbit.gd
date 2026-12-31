class_name Orbit
extends Node3D
## What goes round a world above its clouds. Over some worlds the raiders keep something enormous up there: break its parts one by
## one and it comes apart and burns all the way down. Over others there are liners and freighters, and a harbour where you can stop and trade.
## Where everything is follows from the war clock, so going back in time just works.

const FOES := {5: ["wheel", "The Grindstone"], 3: ["carrier", "The Broodmother"], 6: ["carrier", "The Hive"], 11: ["wheel", "The Millwheel"],
	14: ["mirror", "The Second Sun"], 16: ["mirror", "The Burning Glass"], 20: ["mirror", "The White Eye"], 23: ["carrier", "The Iron Moon"]}
const HARBOURS := [2, 8, 9, 15, 18, 21, 26, 27]
const LANES := [0, 2, 8, 9, 12, 15, 17, 18, 21, 24, 26, 27] # liners and freighters
const HINT := {"wheel": "Break the six reactors on its rim", "carrier": "Break its three hangars, then its four engines", "mirror": "It burns whatever is below.  Break the six motors that aim it"}
const PART := {"reactor": ["reactor", "reactors"], "hangar": ["hangar", "hangars"], "thruster": ["engine", "engines"], "motor": ["motor", "motors"]}
const PAY := {"wheel": 380, "carrier": 460, "mirror": 420}
const NUMBER := 90 # in the list of what you have destroyed, see Outposts
const BACK := 7 # days until they have built another
const SPEED := 46.0
const WAKE := 5500.0
const FUSE := 7.0
const NEST := 5 # fighters a carrier keeps in the air
static var forced := "" # for pictures and tests

class Round: # one way round the planet, in planet space
	var u := [1.0, 0.0, 0.0]
	var v := [0.0, 1.0, 0.0]
	var h := 5000.0
	var speed := 0.0
	func at(f: PlanetFrame, clock: float) -> Array:
		var a := speed * clock / (f.radius + h)
		var c := cos(a) * (f.radius + h)
		var s := sin(a) * (f.radius + h)
		return [u[0] * c + v[0] * s, u[1] * c + v[1] * s, u[2] * c + v[2] * s]
	func place(f: PlanetFrame, clock: float) -> Transform3D: # nose along the way, belly down
		var p := at(f, clock)
		var o := f.to_world(p[0], p[1], p[2])
		var a := speed * clock / (f.radius + h)
		var way := f.dir_to_world(Vector3(v[0], v[1], v[2]) * cos(a) - Vector3(u[0], u[1], u[2]) * sin(a))
		return Transform3D(Basis.looking_at(way, (o + Vector3(0, f.radius, 0)).normalized()), o)

class Boat:
	var way: Round
	var body: Orbital
	var node: Node3D
	var where := Transform3D.IDENTITY
	var hp := BOAT_HP
	var dead := -1.0
	var puff := 0.0

const BOAT_HP := 420.0 # the liners and freighters; the harbour stands
const BOAT_BACK := 300.0

var player: Player
var war: War
var frame: PlanetFrame
var kind := ""
var title := ""
var ring: Round
var body: Orbital
var where := Transform3D.IDENTITY
var gone := false
var _scar_was: Array = []
var _scar_in := 2.0
var awake := false
var broke_at := -1.0
var boats: Array[Boat] = []
var harbour: Boat
var site := Campaign.Site.new() # what the shop sees
var near := false
var trading := false
var _root := Node3D.new()
var _parts: Array = [] # [kind, piece, place in it] of everything that can be shot
var _units: Array[Unit] = []
var _brood: Array[Unit] = []
var _next := 0.0
var _woke := 0.0
var _paid := false
var _told := -1
var _beam: MeshInstance3D
var _spot: MeshInstance3D
var _burnt := 0
var _burn := 0.0
var _boom := 0.0
var _scorch := 0.0
var _harmed := -9.0
var _hailed := false


func setup(p: Player) -> void:
	player = p
	war = p.war
	frame = p.frame
	war.orbit = self
	var star := Galaxy.here
	var towns := p.campaign.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form != "sunken" and not s.remote)
	if p.campaign.warden or towns.is_empty(): return
	var k := AirEffect.scale_height(frame.radius) / 4619.0
	var over := AirEffect.cloud_top(frame.radius)
	var rng := RandomNumberGenerator.new()
	rng.seed = star * 977 + 41
	if FOES.has(star) or forced in PAY:
		kind = forced if forced in PAY else String(FOES[star][0])
		title = String(FOES[star][1]) if FOES.has(star) else "The Test Piece"
		var when: Dictionary = Galaxy.razed.get(star, {})
		gone = forced == "" and when.has(NUMBER) and Powers.day - int(when[NUMBER]) < BACK
		ring = _way(rng, (towns[0] as Campaign.Site).dir, maxf(5200.0 * k + 250.0, over + 500.0), SPEED, 5200.0)
		if not gone:
			body = Orbital.new()
			body.mats = _paints(Color(0.25, 0.255, 0.275), Color(1.0, 0.2, 0.07))
			call("_make_" + kind)
			add_child(_root)
			for x in body.pieces: _root.add_child(x.node)
	if star in LANES or forced == "lanes":
		for i in (3 if star == 0 else 6):
			var b := Boat.new()
			b.way = _way(rng, (towns[i % towns.size()] as Campaign.Site).dir, maxf(5000.0 * k + 200.0, over + 250.0) + i * 330.0 * k, rng.randf_range(24.0, 40.0), rng.randf_range(1500.0, 9000.0))
			_launch(b, ["liner", "freighter", "tanker"][i % 3], rng)
			boats.append(b)
	if star in HARBOURS or forced == "lanes":
		harbour = Boat.new()
		harbour.way = _way(rng, (towns[-1] as Campaign.Site).dir, maxf(4700.0 * k + 150.0, over + 120.0), 0.0, 3500.0)
		_launch(harbour, "harbour", rng)
		boats.append(harbour)
		site.kind = "harbour"
		site.title = "%s High Harbour" % Galaxy.now().title


## A way round that starts `off` metres before a town and passes almost over it, clear of moons and rings.
func _way(rng: RandomNumberGenerator, over: Array, h: float, speed: float, off: float) -> Round:
	var best := -1e12
	var pick: Round
	var big := []
	if player.hollow: big.append([player.hollow.at, frame.radius + float(player.hollow.height), 4300.0])
	if player.lift: big.append([[player.lift.at[0] / frame.radius, player.lift.at[1] / frame.radius, player.lift.at[2] / frame.radius], frame.radius + h, 1800.0])
	for b in boats: big.append([null, b, 2200.0])
	off = minf(off, frame.radius * 0.9)
	for go in 40:
		var r := Round.new()
		r.h = h + go * 12.0
		r.speed = speed
		var a := rng.randf() * TAU
		var side := rng.randf_range(-1800.0, 1800.0)
		var from := Unit.spot(frame, over, sin(a) * off + cos(a) * side, cos(a) * off - sin(a) * side, 0.0)
		PlanetFrame._normalize(from)
		var way := [0.0, 0.0, 0.0]
		var d := 0.0
		for i in 3:
			way[i] = float(over[i]) - from[i]
			d += way[i] * from[i]
		for i in 3: way[i] -= from[i] * d
		PlanetFrame._normalize(way)
		r.u = from
		r.v = way
		var room := 1e9
		for x: Array in big:
			for i in (40 if speed > 0.0 else 1):
				var t := i * TAU / 40.0 * (frame.radius + r.h) / maxf(speed, 1.0)
				var p := r.at(frame, t)
				var q: Array = (x[1] as Boat).way.at(frame, t) if x[0] == null else [x[0][0] * x[1], x[0][1] * x[1], x[0][2] * x[1]]
				room = minf(room, Vector3(p[0] - q[0], p[1] - q[1], p[2] - q[2]).length() - float(x[2]))
		if minf(room, 0.0) - go * 0.001 > best:
			best = minf(room, 0.0) - go * 0.001
			pick = r
		if best > -0.5: break
	return pick


func _launch(b: Boat, what: String, rng: RandomNumberGenerator) -> void:
	b.body = Orbital.new()
	var hull: Color = {"liner": Color(0.62, 0.63, 0.65), "freighter": Color(0.27, 0.28, 0.30), "tanker": Color(0.40, 0.37, 0.33), "harbour": Color(0.50, 0.51, 0.54)}[what]
	b.body.mats = _paints(hull, player.campaign.accent, false)
	call("_make_" + what, b.body, rng)
	b.node = Node3D.new()
	add_child(b.node)
	for x in b.body.pieces:
		x.node.transform = x.home
		b.node.add_child(x.node)
		for m: GeometryInstance3D in x.node.find_children("*", "GeometryInstance3D", true, false): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ------------------------------------------------------------------ how they look

static func _lit(c: Color, much: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r * much, c.g * much, c.b * much)
	return m


static func _paints(hull: Color, glow: Color, hostile := true) -> Dictionary:
	var h := ShaderMaterial.new()
	h.shader = load("res://src/war/capital.gdshader")
	h.set_shader_parameter(&"paint", hull)
	h.set_shader_parameter(&"glow", glow)
	h.set_shader_parameter(&"marks", 0.986)
	var dark: ShaderMaterial = h.duplicate()
	dark.set_shader_parameter(&"paint", hull.darkened(0.55))
	var trim: ShaderMaterial = h.duplicate()
	trim.set_shader_parameter(&"paint", Color(0.42, 0.10, 0.05) if hostile else glow.darkened(0.45).lerp(Color(0.30, 0.31, 0.33), 0.62))
	var gold := ShaderMaterial.new()
	gold.shader = load("res://src/world/mirror.gdshader")
	return {"hull": h, "dark": dark, "trim": trim, "gold": gold, "glow": _lit(glow, 2.6), "flame": _lit(Color(0.45, 0.75, 1.0) if not hostile else Color(1.0, 0.35, 0.12), 3.2), "lamp": _lit(Color(1.0, 0.86, 0.62), 1.7)}


## Clutter on a flat top: at the middle, half as wide and long, y is the deck. below: hang it under a belly instead.
static func _clutter(b: Orbital, p: Orbital.Piece, rng: RandomNumberGenerator, mid: Vector3, wide: float, long: float, many: int, tall := 14.0, below := false, free: Array = []) -> void:
	for i in many:
		var h := Vector3(rng.randf_range(3, 15), rng.randf_range(2, tall), rng.randf_range(4, 26))
		var at := mid + Vector3(rng.randf_range(-1, 1) * maxf(wide - h.x, 0.0), h.y * (-0.8 if below else 0.8), rng.randf_range(-1, 1) * maxf(long - h.z, 0.0))
		if free.any(func(q: Vector3) -> bool: return absf(q.x - at.x) < 34.0 + h.x and absf(q.z - at.z) < 34.0 + h.z): continue
		b.box(p, "hull" if i % 4 else "dark", at, h, Basis.IDENTITY, tall > 20.0)


func _make_wheel() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	const R := 760.0
	var turn := 0.045
	for i in 3: # the rim comes in three
		var p := body.piece(Vector3.ZERO, turn)
		var a := TAU * i / 3.0 - PI / 6.0
		body.arc(p, "hull", R, Vector2(62, 88), a, a + TAU / 3.0)
		body.arc(p, "dark", R - 66.0, Vector2(12, 52), a, a + TAU / 3.0, false)
		body.arc(p, "trim", R + 60.0, Vector2(9, 30), a, a + TAU / 3.0, false)
		for z: float in [-72.0, 72.0]: body.arc(p, "lamp", R - 62.0, Vector2(2.4, 2.4), a, a + TAU / 3.0, false, z)
		for k in 2:
			var w := a + TAU / 12.0 + k * TAU / 6.0
			var out := Vector3(cos(w), sin(w), 0)
			var across := Basis(Vector3(-sin(w), cos(w), 0), out, Vector3(-sin(w), cos(w), 0).cross(out))
			body.beam(p, "dark", out * R * 0.5 + out * 30.0, R - 130.0, Vector2(26, 20), Vector2(36, 26), Basis.looking_at(-out, Vector3.BACK)) # a spoke
			body.box(p, "trim", out * (R - 6.0), Vector3(66, 74, 104), across)
			_parts.append(["reactor", p, Transform3D(across, out * (R + 96.0))])
			var g := a + TAU / 6.0 * (k + 0.02)
			var o2 := Vector3(cos(g), sin(g), 0)
			var b2 := Basis(Vector3(-sin(g), cos(g), 0), o2, Vector3(-sin(g), cos(g), 0).cross(o2))
			_parts.append(["deckgun" if k == 0 else "decklauncher", p, Transform3D(b2, o2 * (R + 63.0))])
		for n in 34: # houses and pipes on the rim
			var w := a + rng.randf() * TAU / 3.0
			var out := Vector3(cos(w), sin(w), 0)
			body.box(p, "hull" if n % 3 else "dark", out * (R + rng.randf_range(50, 68)) + Vector3(0, 0, rng.randf_range(-70, 70)), Vector3(rng.randf_range(5, 26), rng.randf_range(4, 14), rng.randf_range(4, 14)), Basis(Vector3(-sin(w), cos(w), 0), out, Vector3(-sin(w), cos(w), 0).cross(out)), false)
		p.push = Vector3(cos(a + TAU / 6.0), sin(a + TAU / 6.0), 0) * 26.0
		p.tumble = Vector3(sin(i * 2.0), cos(i * 3.0), 0.4).normalized()
		body.finish(p)
	var hub := body.piece(Vector3.ZERO, turn)
	body.beam(hub, "hull", Vector3(0, 0, -170), 260.0, Vector2(60, 60), Vector2(120, 120), Basis.IDENTITY, true)
	body.beam(hub, "hull", Vector3(0, 0, 0), 90.0, Vector2(150, 150), Vector2(150, 150), Basis.IDENTITY, true)
	body.beam(hub, "hull", Vector3(0, 0, 200), 320.0, Vector2(120, 120), Vector2(74, 74), Basis.IDENTITY, true)
	body.beam(hub, "trim", Vector3(0, 0, 40), 26.0, Vector2(160, 160), Vector2(160, 160), Basis.IDENTITY, true, false)
	body.rod(hub, "dark", Vector3(0, 0, -290), Vector3(0, 0, -560), 9.0, 2.0)
	body.beam(hub, "flame", Vector3(0, 0, 361), 4.0, Vector2(58, 58), Vector2(58, 58), Basis.IDENTITY, true, false)
	hub.tumble = Vector3(0.6, 0.2, 1.0).normalized()
	body.finish(hub)


func _make_carrier() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6
	var guns := [Vector3(-150, 92, -330), Vector3(150, 92, -330), Vector3(-150, 92, 250), Vector3(150, 92, 250), Vector3(0, 70, -640)]
	var bow := body.piece(Vector3(0, 0, -480))
	body.beam(bow, "hull", Vector3(0, 0, -170), 420.0, Vector2(60, 26), Vector2(210, 70))
	body.beam(bow, "hull", Vector3(0, 0, 190), 300.0, Vector2(210, 70), Vector2(240, 92))
	body.beam(bow, "trim", Vector3(0, 0, -390), 34.0, Vector2(44, 18), Vector2(66, 30))
	var mid := body.piece(Vector3(0, 0, 20))
	body.box(mid, "hull", Vector3(0, 0, 0), Vector3(240, 92, 350))
	for s: float in [-1.0, 1.0]: body.box(mid, "dark", Vector3(s * 252.0, -8, 0), Vector3(26, 40, 330))
	var stern := body.piece(Vector3(0, 0, 580))
	body.beam(stern, "hull", Vector3(0, 0, 0), 420.0, Vector2(240, 92), Vector2(190, 120))
	body.box(stern, "hull", Vector3(0, 150, -60), Vector3(62, 60, 100)) # the bridge
	body.box(stern, "dark", Vector3(0, 226, -70), Vector3(104, 20, 44))
	body.box(stern, "lamp", Vector3(0, 226, -115), Vector3(88, 5, 2), Basis.IDENTITY, false)
	body.rod(stern, "dark", Vector3(0, 240, -40), Vector3(0, 380, -40), 4.0, 1.0)
	for i in 3: # the hangars: lit holes in the belly, each with a door frame
		var p: Orbital.Piece = [bow, mid, mid][i]
		var at: Vector3 = [Vector3(0, -88, 170), Vector3(0, -92, -170), Vector3(0, -92, 170)][i]
		body.box(p, "trim", at, Vector3(96, 12, 104))
		body.box(p, "glow", at + Vector3(0, -11.4, 0), Vector3(76, 2, 84), Basis.IDENTITY, false)
		_parts.append(["hangar", p, Transform3D(Basis(Vector3.BACK, PI), at + Vector3(0, -34, 0))])
	for i in 4:
		var at := Vector3([-118.0, 118.0, -118.0, 118.0][i], [52.0, 52.0, -52.0, -52.0][i], 0)
		body.beam(stern, "dark", at + Vector3(0, 0, 240), 90.0, Vector2(44, 44), Vector2(58, 58), Basis.IDENTITY, true)
		body.beam(stern, "flame", at + Vector3(0, 0, 286), 4.0, Vector2(50, 50), Vector2(50, 50), Basis.IDENTITY, true, false)
		_parts.append(["thruster", stern, Transform3D(Basis.IDENTITY, at + Vector3(signf(at.x) * 72.0, signf(at.y) * 42.0, 226))])
	for i in guns.size():
		var p := bow if guns[i].z < -330.1 or i < 2 else mid
		_parts.append([["deckgun", "decklauncher", "decklauncher", "deckgun", "deckgun"][i], p, Transform3D(Basis.IDENTITY, guns[i] - p.home.origin)])
	_clutter(body, bow, rng, Vector3(0, 90, 220), 190, 110, 30, 12, false, guns.map(func(g: Vector3) -> Vector3: return g - bow.home.origin))
	_clutter(body, mid, rng, Vector3(0, 92, 0), 210, 330, 70, 16, false, guns.map(func(g: Vector3) -> Vector3: return g - mid.home.origin))
	_clutter(body, mid, rng, Vector3(0, -92, 0), 210, 330, 40, 9, true, [Vector3(0, 0, -170), Vector3(0, 0, 170), Vector3(60, 0, -170), Vector3(-60, 0, -170), Vector3(60, 0, 170), Vector3(-60, 0, 170)])
	_clutter(body, stern, rng, Vector3(0, 112, 80), 170, 110, 24, 14)
	bow.push = Vector3(-4, 3, -30)
	stern.push = Vector3(6, -2, 26)
	bow.tumble = Vector3(1, 0.1, 0.3).normalized()
	mid.tumble = Vector3(0.2, 0.1, 1).normalized()
	stern.tumble = Vector3(-1, 0.2, 0.3).normalized()
	for p in body.pieces: body.finish(p)


func _make_mirror() -> void:
	var dish := body.piece()
	const R := 640.0
	body.bowl(dish, "gold", "hull", R, 170.0, 9.0)
	for i in 12: # ribs on its back
		var w := TAU * i / 12.0
		var d := Vector3(cos(w), 0, sin(w))
		for k in 3: # they follow its curve
			var q0 := R * (0.12 + k * 0.29)
			var q1 := R * (0.12 + (k + 1) * 0.29)
			body.rod(dish, "dark", d * q0 + Vector3(0, 17.0 - 170.0 * q0 * q0 / (R * R), 0), d * q1 + Vector3(0, 17.0 - 170.0 * q1 * q1 / (R * R), 0), 10.0 - k * 1.5, -1.0, false)
	for i in 6:
		var w := TAU * i / 6.0
		var d := Vector3(cos(w), 0, sin(w))
		var turn := Basis(d.cross(Vector3.UP).normalized(), Vector3.UP, -d).orthonormalized()
		body.box(dish, "trim", d * (R + 16.0) + Vector3(0, -166, 0), Vector3(58, 30, 30), turn)
		_parts.append(["motor", dish, Transform3D(Basis.IDENTITY, d * (R + 24.0) + Vector3(0, -112, 0))])
	var head := body.piece()
	body.rod(head, "hull", Vector3(0, 6, 0), Vector3(0, 210, 0), 58.0, 40.0)
	body.beam(head, "hull", Vector3(0, 250, 0), 240.0, Vector2(90, 46), Vector2(120, 40))
	body.box(head, "dark", Vector3(0, 306, 40), Vector3(34, 22, 50))
	for s: float in [-1.0, 1.0]: # sun wings
		body.rod(head, "dark", Vector3(s * 90, 250, 0), Vector3(s * 260, 250, 0), 7.0)
		body.box(head, "gold", Vector3(s * 430, 250, 0), Vector3(176, 3, 74))
		_parts.append(["deckgun", head, Transform3D(Basis.IDENTITY, Vector3(s * 70, 292, -80))])
	_parts.append(["decklauncher", head, Transform3D(Basis.IDENTITY, Vector3(0, 292, -104))])
	body.rod(head, "dark", Vector3(0, -4, 0), Vector3(0, -330, 0), 10.0, 6.0)
	body.beam(head, "glow", Vector3(0, -345, 0), 40.0, Vector2(26, 26), Vector2(10, 10), Basis(Vector3.RIGHT, PI / 2.0), true)
	for s: float in [-1.0, 1.0]: _parts.append(["deckgun", head, Transform3D(Basis(Vector3.BACK, PI), Vector3(s * 30, -210, 0))])
	head.push = Vector3(0, 22, 0)
	dish.push = Vector3(8, -6, 0)
	dish.tumble = Vector3(1, 0, 0.35).normalized()
	head.tumble = Vector3(0.3, 0.2, 1).normalized()
	for p in body.pieces: body.finish(p)
	_beam = Ancient.beam(1.0, 1.0, Color(1.0, 0.72, 0.34), 1.0)
	add_child(_beam)


func _make_liner(b: Orbital, rng: RandomNumberGenerator) -> void:
	var p := b.piece()
	b.beam(p, "hull", Vector3(0, 0, -200), 170.0, Vector2(12, 8), Vector2(46, 34))
	b.beam(p, "hull", Vector3(0, 0, 30), 290.0, Vector2(46, 34), Vector2(50, 36))
	b.beam(p, "hull", Vector3(0, 0, 215), 80.0, Vector2(50, 36), Vector2(34, 24))
	for i in 3: b.box(p, "hull", Vector3(0, 40 + i * 12, 40 + i * 22), Vector3(38 - i * 8, 7, 110 - i * 26))
	for i in 5: for s: float in [-1.0, 1.0]: b.box(p, "lamp", Vector3(s * 49.5, -18 + i * 9, 30), Vector3(0.7, 1.3, 128), Basis.IDENTITY, false)
	for s: float in [-1.0, 1.0]:
		b.box(p, "trim", Vector3(s * 92, 4, 150), Vector3(50, 3.5, 40), Basis(Vector3.BACK, s * 0.2))
		b.beam(p, "dark", Vector3(s * 138, 14, 160), 110.0, Vector2(12, 12), Vector2(16, 16), Basis.IDENTITY, true)
		b.beam(p, "flame", Vector3(s * 138, 14, 216), 2.0, Vector2(13, 13), Vector2(13, 13), Basis.IDENTITY, true, false)
	b.beam(p, "flame", Vector3(0, 0, 256), 2.0, Vector2(26, 17), Vector2(26, 17), Basis.IDENTITY, true, false)
	_clutter(b, p, rng, Vector3(0, 36, -90), 26, 40, 8, 4)
	b.finish(p)


func _make_freighter(b: Orbital, rng: RandomNumberGenerator) -> void:
	var p := b.piece()
	b.box(p, "dark", Vector3(0, 0, 0), Vector3(12, 12, 250))
	b.beam(p, "hull", Vector3(0, 10, -270), 80.0, Vector2(22, 16), Vector2(38, 30))
	b.box(p, "lamp", Vector3(0, 27, -296), Vector3(20, 2.5, 8), Basis.IDENTITY, false)
	b.beam(p, "hull", Vector3(0, 0, 270), 90.0, Vector2(40, 40), Vector2(52, 46))
	for i in 7:
		for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]:
			if rng.randf() < 0.14: continue
			b.box(p, ["trim", "hull", "dark", "hull"][rng.randi() % 4], Vector3(q.x * 32, q.y * 30, -186 + i * 62), Vector3(24, 22, 28))
	for q: Vector2 in [Vector2(-1, 1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, -1)]: b.beam(p, "flame", Vector3(q.x * 26, q.y * 22, 317), 3.0, Vector2(15, 15), Vector2(15, 15), Basis.IDENTITY, true, false)
	b.finish(p)


func _make_tanker(b: Orbital, rng: RandomNumberGenerator) -> void:
	var p := b.piece()
	b.box(p, "dark", Vector3(0, 44, 0), Vector3(9, 7, 230))
	for i in 4: # tanks, each three rings thick in the middle
		var z := -156.0 + i * 96.0
		b.beam(p, "hull", Vector3(0, 0, z - 28), 28.0, Vector2(22, 22), Vector2(46, 46), Basis.IDENTITY, true)
		b.beam(p, "hull" if i % 2 else "trim", Vector3(0, 0, z), 28.0, Vector2(46, 46), Vector2(46, 46), Basis.IDENTITY, true)
		b.beam(p, "hull", Vector3(0, 0, z + 28), 28.0, Vector2(46, 46), Vector2(22, 22), Basis.IDENTITY, true)
	b.beam(p, "hull", Vector3(0, 26, -236), 56.0, Vector2(14, 10), Vector2(30, 24))
	b.box(p, "lamp", Vector3(0, 40, -240), Vector3(14, 2, 10), Basis.IDENTITY, false)
	b.beam(p, "dark", Vector3(0, 14, 236), 70.0, Vector2(30, 34), Vector2(46, 40))
	b.beam(p, "flame", Vector3(0, 14, 273), 3.0, Vector2(30, 28), Vector2(30, 28), Basis.IDENTITY, true, false)
	_clutter(b, p, rng, Vector3(0, 50, 0), 8, 200, 12, 5)
	b.finish(p)


func _make_harbour(b: Orbital, rng: RandomNumberGenerator) -> void:
	var p := b.piece()
	var flat := Basis(Vector3.RIGHT, PI / 2.0) # rings lie level
	b.rod(p, "hull", Vector3(0, -260, 0), Vector3(0, 250, 0), 46.0, 34.0)
	for i in 5:
		var y := -170.0 + i * 78.0
		var r: float = [70.0, 120.0, 150.0, 104.0, 62.0][i]
		b.beam(p, "hull", Vector3(0, y, 0), 26.0, Vector2(r, r), Vector2(r * 0.9, r * 0.9), flat, true)
		b.beam(p, "lamp", Vector3(0, y - 2, 0), 5.0, Vector2(r + 0.8, r + 0.8), Vector2(r + 0.8, r + 0.8), flat, true, false)
	for i in 4: # arms with docks, and a ship at some of them
		var w := TAU * i / 4.0
		var d := Vector3(cos(w), 0, sin(w))
		b.rod(p, "dark", d * 130 + Vector3(0, -14, 0), d * 430 + Vector3(0, -14, 0), 11.0)
		b.box(p, "trim", d * 446 + Vector3(0, -14, 0), Vector3(34, 16, 70), Basis(Vector3.UP, -w))
		for k in 5: b.box(p, "glow", d * (170 + k * 56) + Vector3(0, -1, 0), Vector3(3, 1.4, 3), Basis.IDENTITY, false)
		if i % 2 == 0: b.beam(p, "hull", d * 446 + Vector3(0, 34, 0), 190.0, Vector2(12, 10), Vector2(26, 20), Basis(Vector3.UP, -w))
	b.rod(p, "dark", Vector3(0, 250, 0), Vector3(0, 400, 0), 6.0, 1.5)
	for i in 26: # masts and huts on the decks
		var a := rng.randf() * TAU
		b.box(p, "hull" if i % 3 else "dark", Vector3(cos(a), 0, sin(a)) * rng.randf_range(56, 128) + Vector3(0, 3, 0), Vector3(rng.randf_range(4, 11), rng.randf_range(4, 17), rng.randf_range(4, 11)), Basis(Vector3.UP, a), false)
	b.finish(p)
	var wheel := b.piece(Vector3(0, 120, 0))
	b.arc(wheel, "hull", 300.0, Vector2(17, 24), 0.0, TAU)
	b.arc(wheel, "lamp", 282.0, Vector2(1.4, 14), 0.0, TAU, false)
	for i in 4:
		var w := TAU * i / 4.0
		b.rod(wheel, "dark", Vector3(cos(w), sin(w), 0) * 34, Vector3(cos(w), sin(w), 0) * 286, 7.0)
	wheel.home.basis = flat
	wheel.spin = 0.03
	b.finish(wheel)


# ------------------------------------------------------------------ the fight

func place() -> Vector3:
	return where.origin


func up(u: Variant) -> bool:
	return is_instance_valid(u) and u in war.units and (u as Unit).alive


func left(what := "") -> int:
	var n := 0
	for u in _units: if up(u) and PART.has(u.kind) and (what == "" or u.kind == what): n += 1
	return n


func whole() -> bool: # still up there
	return kind != "" and not gone and broke_at < 0.0


func fighting() -> bool:
	return awake and broke_at < 0.0 and where.origin.distance_to(war.me()) < 9000.0


func open() -> bool:
	return whole()


## The part to go for now.
func aim() -> String:
	if kind == "carrier": return "hangar" if left("hangar") > 0 else "thruster"
	return "reactor" if kind == "wheel" else "motor"


func line() -> String:
	if not fighting():
		return "%s      It is coming down!" % title if broke_at >= 0.0 and war.clock - broke_at < 40.0 else ""
	var n := left(aim())
	return "%s      %d %s left" % [title, n, PART[aim()][int(n != 1)]]


func marks() -> Array:
	if kind == "" or gone or broke_at >= 0.0: return []
	var far := where.origin.distance_to(war.me())
	if not awake: return [[where.origin, title]] if far < 16000.0 and player.flight.altitude > ring.h * 0.45 else []
	var best: Unit = null
	for u in _units: if up(u) and u.kind == aim() and (best == null or u.pos.distance_to(war.me()) < best.pos.distance_to(war.me())): best = u
	return [[best.pos, String(PART[best.kind][0]).capitalize()]] if best else []


func _carry(u: Unit, t: Transform3D) -> void:
	var r := t.origin + Vector3(0, frame.radius, 0)
	var far := r.length()
	var d := frame.dir_to_planet(r / far)
	u.at = [float(d.x) * far, float(d.y) * far, float(d.z) * far]
	u._pr = frame.basis().transposed() * t.basis
	u.pos = t.origin
	if not u.alive:
		u.position = t.origin
		u.basis = t.basis


func _wake() -> void:
	awake = true
	_woke = war.clock
	_next = war.clock + 9.0
	_burnt = 0
	for x: Array in _parts:
		var u := war.add(x[0], Unit.Team.RAIDERS, ring.at(frame, war.clock), Vector3.FORWARD, Color(0.12, 0.12, 0.135), Campaign.RAIDER_GLOW)
		u.level = 2
		u.ask = false
		if x[0] == "thruster": u.safe = true
		_units.append(u)
	_mount()
	_scar_was = Galaxy.scar_of("orbit")
	if Galaxy.reopen("orbit", _units, war.clock): player.campaign.say.call_deferred("%s.   It still has the holes you made" % title, 7.0)
	for i in 3: _hatch(where.origin + where.basis * Vector3(-500.0 + i * 500.0, 340.0, -300.0))
	_told = left(aim())
	player.campaign.say("%s.   %s" % [title, HINT[kind]], 9.0)
	war.fx.heard.append(["alarm", where.origin, 2.0])


func _hatch(p: Vector3) -> void:
	var d := frame.dir_to_planet(p + Vector3(0, frame.radius, 0))
	var u := war.add("fighter", Unit.Team.RAIDERS, [float(d.x), float(d.y), float(d.z)], -where.basis.z, Campaign.RAIDER, Campaign.RAIDER_GLOW)
	u.level = 2
	_brood.append(u)


func _sleep(keep := false) -> void:
	if not keep: Galaxy.set_scar("orbit", _scar_was)
	elif not _units.is_empty(): Galaxy.scar("orbit", _units)
	_scorch = 0.0
	for u: Variant in _units + _brood: if is_instance_valid(u) and u in war.units: war.drop(u)
	_units.clear()
	_brood.clear()
	awake = false


func _mount() -> void:
	for i in _units.size():
		if not is_instance_valid(_units[i]): continue
		var p: Orbital.Piece = _parts[i][1]
		_carry(_units[i], where * p.node.transform * (_parts[i][2] as Transform3D))
		_units[i].ride = -where.basis.z * ring.speed


func update(dt: float) -> void:
	for b in boats:
		b.where = b.way.place(frame, war.clock)
		if b.dead >= 0.0: _breaking(b, dt)
		b.node.visible = b.where.origin.length() < 60000.0 and (b.dead < 0.0 or war.clock - b.dead < 9.0)
		b.node.transform = b.where
		for x in b.body.pieces: if x.spin != 0.0: x.node.basis = x.home.basis * Basis(Vector3.BACK, war.clock * x.spin)
	if harbour: _trade(dt)
	if body: _giant(dt)
	if player.flight.mode == Flight.Mode.WRECKED or player.rewinding > 0.0 or player.flight.altitude < 500.0: return
	var me := war.me()
	for b in boats:
		if b.dead < 0.0 and b.where.origin.distance_to(me) < b.body.reach + 20.0 and b.body.at(b.where, me, 2.5): player.flight.wreck("Hit the harbour" if b == harbour else "Hit a ship as long as a street")
	if body and body.at(where, me, 2.5): player.flight.wreck("Hit %s" % title)


func _giant(dt: float) -> void:
	where = ring.place(frame, war.clock)
	_root.transform = where
	if awake and war.clock < _woke - 0.001: # gone back to before it woke
		_sleep()
	if broke_at >= 0.0 and (war.clock < broke_at - 0.001 or left() > 0): # and to before it broke
		broke_at = -1.0
		gone = false
		(Galaxy.razed.get(Galaxy.here, {}) as Dictionary).erase(NUMBER)
	_brood = _brood.filter(func(v: Variant) -> bool: return is_instance_valid(v) and v in war.units)
	var t := war.clock - broke_at if broke_at >= 0.0 else 0.0
	for p in body.pieces: _move_piece(p, t)
	if broke_at >= 0.0:
		_fall(t, dt)
		return
	var far := where.origin.distance_to(war.me())
	_root.visible = far < 70000.0
	if not awake:
		if _beam: _beam.visible = false
		if far < WAKE and player.flight.mode == Flight.Mode.FLY and not player.campaign.trouble("orbit") in ["battle", "story", "raid"] and not (player.story and player.story.fresh()): _wake()
		return
	if far > 14000.0:
		_sleep(true)
		Galaxy.save()
		return
	_mount()
	_scar_in -= dt
	if _scar_in <= 0.0:
		_scar_in = 2.0
		Galaxy.scar("orbit", _units)
	var n := left(aim())
	for u in _units: if up(u) and u.kind == "thruster": u.safe = left("hangar") > 0
	if n != _told:
		if n < _told and n > 0: player.campaign.say("%d %s left" % [n, PART[aim()][int(n != 1)]], 4.0)
		elif kind == "carrier" and aim() == "thruster" and n == 4: player.campaign.say("Nothing more comes out.  Now the four engines at the back", 7.0)
		_told = n
	if kind == "carrier" and left("hangar") > 0 and war.clock > _next:
		_next = war.clock + 13.0
		if _brood.filter(up).size() < NEST:
			var doors := range(_units.size()).filter(func(i: int) -> bool: return _units[i].kind == "hangar" and up(_units[i]))
			_hatch(_units[doors[randi() % doors.size()]].pos - where.basis.y * 60.0)
	elif war.clock < _next - 14.0: _next = war.clock + 5.0
	if kind == "mirror": _shine(dt, n)
	if n == 0: _break()


## The mirror's light: straight down, or onto the nearest town.
func _shine(dt: float, n: int) -> void:
	var from := where * Vector3(0, -345, 0)
	var down := -(from + Vector3(0, frame.radius, 0)).normalized()
	var town: Campaign.Site = null
	var best := ring.h * 1.3
	for s in player.campaign.sites:
		var d := player.campaign.place(s).distance_to(from)
		if s.kind == "base" and s.form != "sunken" and d < best:
			best = d
			town = s
	var weak := n / 6.0
	var to := from + down * ring.h
	if town: to = player.campaign.place(town)
	var jolt := (1.0 - weak) * 900.0 # fewer motors, worse aim
	to += where.basis * Vector3(sin(war.clock * 0.7) * (120.0 + jolt), 0, cos(war.clock * 0.53) * (120.0 + jolt))
	var way := to - from
	var long := way.length()
	way /= long
	var width := lerpf(9.0, 26.0, weak)
	_beam.visible = true
	_beam.transform = Transform3D(Basis(way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.BACK).normalized() * width, way * long, way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.BACK).cross(way).normalized() * width), (from + to) * 0.5)
	_beam.set_instance_shader_parameter(&"lit", 2.2 + 0.4 * sin(war.clock * 9.0))
	_burn -= dt
	if _burn <= 0.0 and to.length() < 20000.0:
		_burn = 1.1
		war.fx.blaze(to, 14.0, 2.4)
		if town and town.node and not town.solids.is_empty() and _burnt < 5 and randf() < 0.12: # never the whole town
			_burnt += 1
			player.campaign.fell(town, randi() % town.solids.size())
	var me := war.me()
	var along := (me - from).dot(way)
	if along > 0.0 and along < long and (me - from - way * along).length() < width + 4.0 and player.flight.mode == Flight.Mode.FLY and player.rewinding <= 0.0 and war.clock > _scorch:
		_scorch = war.clock + 0.3
		player.hurt(11.0, me + Vector3.UP * 8.0)


func _break() -> void:
	Galaxy.heal("orbit")
	broke_at = war.clock
	if _beam: _beam.visible = false
	for u: Variant in _units: if up(u): war._gone(u)
	for u: Variant in _brood: if is_instance_valid(u): u.leaving = true
	player.campaign.say({"wheel": "It is tearing itself apart.  GET CLEAR", "carrier": "It cannot hold its height.  GET CLEAR", "mirror": "The light swings back onto its own maker.  GET CLEAR"}[kind], 7.0)
	(Galaxy.razed.get_or_add(Galaxy.here, {}) as Dictionary)[NUMBER] = Powers.day
	Galaxy.save()
	for p in body.pieces: p.down = -1.0


func _move_piece(p: Orbital.Piece, t: float) -> void:
	var turn := Basis(Vector3.BACK, p.spin * (war.clock if broke_at < 0.0 else broke_at)) if p.spin != 0.0 else Basis.IDENTITY
	p.node.transform = Transform3D(turn, p.home.origin)
	var f := t - FUSE
	if f <= 0.0: return
	var drop := 3.2 * f * f if f < 20.0 else 1280.0 + 128.0 * (f - 20.0)
	p.node.basis = Basis(p.tumble, minf(f * f * 0.004, 0.5) + maxf(f - 11.0, 0.0) * 0.045) * turn
	p.node.position += turn * p.push * f + Vector3(0, -drop, 0)


func _fall(t: float, dt: float) -> void:
	_boom -= dt
	var fx := war.fx
	if t < FUSE:
		if _boom <= 0.0:
			_boom = lerpf(0.42, 0.10, t / FUSE)
			var p := body.pieces[randi() % body.pieces.size()]
			var s: Array = p.solids[randi() % p.solids.size()]
			fx.boom("huge" if randf() < 0.25 else "air", where * p.node.transform * ((s[1] as Vector3) if s[0] != "arc" else _on_arc(s)), randf_range(0.9, 2.2))
		return
	if not _paid:
		_paid = true
		player.earn(PAY[kind], "%s is down" % title)
		player.campaign.peace = 0.0
	if t - dt < FUSE and dt > 0.0:
		for i in 6: fx.boom("huge", where * Vector3(randf_range(-1, 1) * 300, randf_range(-60, 60), randf_range(-1, 1) * 500))
		player._shake = 1.2
	for p in body.pieces:
		var c := where * p.node.position
		var low := maxf(player.flight.ground if c.length() < 9000.0 else 0.0, 0.0)
		var h := (c + Vector3(0, frame.radius, 0)).length() - frame.radius
		if h < low - p.reach * 0.5 - 120.0 or t > 150.0:
			p.node.visible = false
			if p.trail: p.trail.on = false
			p.trail = null
			continue
		p.node.visible = true
		if p.trail == null: p.trail = fx.trail(70.0, 11.0, Color(0.06, 0.05, 0.05, 0.85), 2.0, 4.0)
		fx.feed(p.trail, c, dt)
		if _boom <= 0.0 and h > low:
			var s: Array = p.solids[randi() % p.solids.size()]
			fx.boom("air", where * p.node.transform * ((s[1] as Vector3) if s[0] != "arc" else _on_arc(s)), randf_range(1.2, 2.8))
		if h < low + 60.0 and p.down < 0.0:
			p.down = war.clock
			var foot := c + (c + Vector3(0, frame.radius, 0)).normalized() * (low - h)
			for i in 5:
				var at := foot + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * p.reach * 0.6
				fx.boom("ground" if low > 0.5 else "splash", at, 7.0)
				fx.boom("huge", at + Vector3(0, 30, 0))
				if low > 0.5: fx.blaze(at, 60.0, 3.0)
			fx.heard.append(["blast_huge", foot, 3.0])
			player._shake = maxf(player._shake, clampf(4000.0 / maxf(foot.distance_to(war.me()), 1.0), 0.0, 1.3))
	if _boom <= 0.0: _boom = 0.35


static func _on_arc(s: Array) -> Vector3:
	var a := randf_range(s[5], s[6])
	return Vector3(cos(a), sin(a), 0) * float(s[3])


# ------------------------------------------------------------------ the harbour

func _trade(dt: float) -> void:
	var p := player
	var far := harbour.where.origin.distance_to(war.me())
	var was := near
	near = far < 620.0 and p.flight.mode == Flight.Mode.FLY and not p.law.wanted and p.campaign.trouble() == ""
	if far < 6000.0 and not _hailed:
		_hailed = true
		p.campaign.say("%s.   Hold the down arrow beside it and stop.  Everything is for sale up here" % site.title, 8.0)
	p.flight.hold = near or p.smugglers != null and p.smugglers.near
	if near: p.flight.hover = true
	elif was and not p.flight.hovering: p.flight.hover = int(Galaxy.upgrades.get("hover", 0)) > 0
	trading = near and p.flight.hovering
	if trading: p.repair(dt * 5.0)


# ------------------------------------------------------------------ what it is for others: solid

func _all() -> Array:
	var out := []
	if body and _root.visible: out.append([body, where])
	for b in boats: if b.dead < 0.0: out.append([b.body, b.where])
	return out


## A round of this team is here: did it hit something up here?
func stops(b: Vector3, team := -1, much := 0.0) -> bool:
	if body and body.at(where, b): return true
	for x in boats:
		if x.dead < 0.0 and x.where.origin.distance_to(b) < x.body.reach and x.body.at(x.where, b):
			if team == Unit.Team.YOU and absf(war.clock - _harmed) > 4.0:
				_harmed = war.clock
				player.law.harm(player)
			if team == Unit.Team.YOU and x != harbour:
				x.hp -= much
				if x.hp <= 0.0: _lose(x, b)
			return true
	return false


## A liner or freighter is shot to pieces.
func _lose(x: Boat, at: Vector3) -> void:
	x.dead = war.clock
	x.puff = 0.0
	war.fx.boom("huge", at, 0.9)
	player.law.did(player, "liner", _mend.bind(x))


func _mend(x: Boat) -> void:
	x.dead = -1.0
	x.hp = BOAT_HP


## It rolls over and sinks out of its lane, burning from end to end, and then the rest goes.
func _breaking(x: Boat, dt: float) -> void:
	var t := war.clock - x.dead
	if t < 0.0 or t > BOAT_BACK:
		_mend(x)
		return
	if t > 9.0: return
	x.where.origin -= x.where.basis.y * t * t * 5.0
	x.where.basis = x.where.basis * Basis.from_euler(Vector3(-t * 0.035, 0, t * 0.05))
	x.puff -= dt
	if x.puff > 0.0 or dt <= 0.0: return
	x.puff = 0.22 if t < 8.4 else 9.0
	var long := x.body.reach
	if t < 8.4: war.fx.boom("air", x.where * Vector3(randf_range(-0.08, 0.08) * long, randf_range(-0.05, 0.05) * long, randf_range(-0.8, 0.8) * long), randf_range(1.5, 3.2))
	else: for i in 3: war.fx.boom("huge", x.where * Vector3(0, 0, (i - 1) * 0.55 * long), 1.0)


func cut(a: Vector3, b: Vector3) -> bool:
	for x: Array in _all():
		var t: Transform3D = x[1]
		if Blocks._close(a, b, t.origin, (x[0] as Orbital).reach) and (x[0] as Orbital).cut(t, a, b): return true
	return false


## Is there a ship within this far of a place?
func fills(p: Vector3, room: float) -> bool:
	return _all().any(func(x: Array) -> bool: return (x[1] as Transform3D).origin.distance_to(p) < (x[0] as Orbital).reach + room and (x[0] as Orbital).at(x[1], p, room) != null)


## Which way a plane should turn to stay clear, or zero.
func shove(p: Vector3, v: Vector3) -> Vector3:
	for x: Array in _all():
		var t: Transform3D = x[1]
		if t.origin.distance_to(p) > (x[0] as Orbital).reach + 300.0: continue
		for ahead: float in [0.5, 1.6]:
			var hit := (x[0] as Orbital).at(t, p + v * ahead, 45.0)
			if hit:
				var c := t * hit.node.position
				var off := p - c
				return (off.normalized() * 0.5 + t.basis.y * (1.0 if off.dot(t.basis.y) >= 0.0 else -1.0)).normalized()
	return Vector3.ZERO


## For pictures and tests: puts you at a place beside the giant (or the harbour), flying along with it.
func bring(at: Vector3, speed := 130.0, to_harbour := false) -> void:
	var under := frame.dir_to_planet(((harbour.way if to_harbour else ring).place(frame, war.clock).origin + Vector3(0, frame.radius, 0)).normalized())
	frame.go_to([under.x, under.y, under.z])
	for i in 5:
		var t := (harbour.way if to_harbour else ring).place(frame, war.clock)
		var w := t * at
		frame.advance(w.x, w.z, player.flight.altitude)
		player.flight.altitude = (t * at).y
	var t := (harbour.way if to_harbour else ring).place(frame, war.clock)
	player.flight.altitude = ((t * at) + Vector3(0, frame.radius, 0)).length() - frame.radius
	player.flight.basis = Basis.looking_at((t.origin - war.me()).normalized() if speed == 0.0 else -t.basis.z)
	player.flight.vel = player.flight.forward() * maxf(speed, 60.0)
	player.flight.mode = Flight.Mode.FLY
	player._look = player.flight.basis


func _exit_tree() -> void:
	if war and war.orbit == self: war.orbit = null
