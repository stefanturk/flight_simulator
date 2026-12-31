class_name Smugglers
extends Node3D
## The Black Tern, a blockade runner, and the Night Market, decks of dead ships under old lift cells. Over a few worlds at a time, and elsewhere
## half an hour later. Hold the down arrow beside them and you hang in the air and trade.

const NEAR := 230.0

var player: Player
var kind := ""
var site := Campaign.Site.new() # what the shop sees
var at := [0.0, 1.0, 0.0]
var height := 900.0
var near := false
var trading := false
var _era := -1
var _busy := false
var _axes := Basis.IDENTITY
var _told := false
var _hailed := false
var _bought := 0
var _shape: Orbital.Piece # what you can fly into
var _up := 0.0 # they leave when you shoot at them
var _t := 0.0
var _body: Node3D
var _sway: Array[Node3D] = []
var forced := ""


func setup(p: Player) -> void:
	player = p
	site.kind = "smuggler"
	await _arrive()


func _arrive() -> void:
	_era = Shop.era()
	_told = false
	_hailed = false
	_up = 0.0
	kind = forced if forced != "" else Goods.over(Galaxy.here)
	visible = false
	for n in get_children(): n.queue_free()
	_sway.clear()
	_body = null
	if player.war.warden: kind = ""
	if kind == "": return
	_busy = true
	site.form = kind
	site.title = "The Black Tern" if kind == "ship" else "The Night Market"
	var c := player.campaign
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base")
	var rng := RandomNumberGenerator.new()
	rng.seed = Galaxy.here * 131 + _era * 17 + 3
	var from: Array = (towns[rng.randi() % towns.size()] as Campaign.Site).dir if not towns.is_empty() else [0.0, 1.0, 0.0]
	var a := rng.randf() * TAU
	var d := minf(rng.randf_range(3200.0, 6500.0), player.frame.radius * 0.7)
	at = Unit.spot(player.frame, from, sin(a) * d, cos(a) * d, 0.0)
	PlanetFrame._normalize(at)
	var up := Vector3(at[0], at[1], at[2])
	var side := up.cross(Vector3(0.31, 0.2, 0.93)).normalized().rotated(up, a)
	_axes = Basis(side, up, side.cross(up)).orthonormalized()
	var ask := PackedVector3Array()
	for i in 9:
		var q := Unit.spot(player.frame, at, sin(i * 0.8) * 90.0 * i, cos(i * 0.8) * 90.0 * i, 0.0)
		PlanetFrame._normalize(q)
		ask.append(Vector3(q[0], q[1], q[2]))
	var high := 0.0
	for h: float in await c._probe(ask): high = maxf(high, h)
	height = high + (620.0 if kind == "ship" else 480.0) + (700.0 if c.metro else 0.0)
	_body = Node3D.new()
	add_child(_body)
	if kind == "ship": _ship(rng)
	else: _raft(rng)
	_busy = false


func place() -> Vector3:
	var h := player.frame.radius + height + _up * _up * 14.0
	return player.frame.to_world(at[0] * h, at[1] * h, at[2] * h)


func open() -> bool:
	return kind != "" and not _busy and _body != null and _up == 0.0


func update(dt: float) -> void:
	_t += dt
	var p := player
	near = false
	if _busy or p.rewinding > 0.0: return
	if _body == null:
		if Shop.era() != _era: _arrive()
		return
	var where := place()
	var me := p.war.me()
	var far := where.distance_to(me)
	if Shop.era() != _era and far > 7000.0:
		_arrive()
		return
	visible = far < 26000.0
	_body.transform = Transform3D(p.frame.basis() * _axes * Basis.from_euler(Vector3(sin(_t * 0.31) * 0.035, 0, sin(_t * 0.43) * 0.05)), where + Vector3(0, sin(_t * 0.5) * 2.5, 0))
	for i in _sway.size(): _sway[i].rotation.z = sin(_t * 0.7 + i * 1.3) * 0.06
	if _up > 0.0:
		_up += dt
		if _up > 25.0:
			_body.queue_free()
			_body = null
			kind = ""
		return
	if far < 9000.0 and not _told:
		_told = true
		p.campaign.say("A dark ship ahead, showing no lights and no name" if kind == "ship" else "Lights ahead, hanging in the air where no town should be", 7.0)
	if p.flight.mode == Flight.Mode.WRECKED: return
	if far < 160.0 and _hits(_body.transform.affine_inverse() * me):
		p.flight.wreck("Flew into the Black Tern" if kind == "ship" else "Flew into the Night Market")
		return
	if far < 1500.0:
		for r: Array in p.guns.touches():
			if (r[0] as Vector3).distance_to(where) < 46.0:
				_up = 0.01
				p.campaign.say("\"We are leaving\"      They are gone.  Look again in half an hour", 7.0)
				p.sound.chime(0)
				return
	near = far < NEAR and p.flight.mode == Flight.Mode.FLY and p.campaign.raid() == null
	if far < 900.0 and not _hailed and near == false:
		_hailed = true
		p.campaign.say("\"Black Tern to pilot.  Hold the down arrow beside us and stop.  We were never here\"" if kind == "ship" else "\"Hold the down arrow and stop here.  Nobody asks where anything came from\"", 8.0)
	p.flight.hold = near
	if near: p.flight.hover = true
	elif not p.flight.hovering: p.flight.hover = int(Galaxy.upgrades.get("hover", 0)) > 0
	var was := trading
	trading = near and p.flight.hovering
	if was and not trading:
		if _bought > 0 and randf() < 0.25 and p.campaign.trouble() == "" and not (p.net and p.net.linked()):
			p.law.alarm(p, 1)
			p.campaign.say("Somebody told the police what you bought", 6.0)
		_bought = 0


func sold() -> void:
	_bought += 1


func _hits(l: Vector3) -> bool:
	return _shape != null and _shape.solids.any(func(x: Array) -> bool: return Orbital.inside(x, l, 1.5))


# ------------------------------------------------------------------ what they look like

static func _mat(c: Color, rough := 0.8, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


func _add(mesh: Mesh, m: Material, pos: Vector3, turn := Vector3.ZERO, size := Vector3.ONE, to: Node3D = null) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = pos
	n.rotation = turn
	n.scale = size
	var big := mesh.get_aabb().size * size
	if maxf(big.x, maxf(big.y, big.z)) < 3.5: # small things need no shadow, and nobody sees them from afar
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visibility_range_end = 1400.0
	(to if to else _body).add_child(n)
	return n


static func _rod(r: float, long: float, thin := 1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r * thin
	c.height = long
	c.radial_segments = 10
	c.rings = 1
	return c


static func _ball(r := 1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 14
	return s


func _lantern(pos: Vector3, tone: Color, r := 0.7) -> void:
	_add(_ball(r), _mat(tone, 0.5, 0.5), pos).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _sign(text: String, pos: Vector3, turn: float, size: float, tone: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = size / 96.0
	l.modulate = tone
	l.outline_modulate = Color(0.05, 0.02, 0.01)
	l.outline_size = 22
	l.double_sided = false
	l.position = pos
	l.rotation.y = turn
	_body.add_child(l)


func _show(o: Orbital, p: Orbital.Piece) -> void:
	o.finish(p)
	_shape = p
	_body.add_child(p.node)


## The Black Tern: a blockade runner, all engine and cargo, painted to be missed. Bow toward -z, 74 m.
func _ship(rng: RandomNumberGenerator) -> void:
	var o := Orbital.new()
	o.mats = Orbit._paints(Color(0.20, 0.21, 0.24), Color(1.0, 0.52, 0.16), false)
	o.mats.glow = Orbit._lit(Color(1.0, 0.52, 0.16), 1.1)
	var p := o.piece()
	o.beam(p, "hull", Vector3(0, 0, -22.0), 30.0, Vector2(1.6, 1.0), Vector2(7.0, 4.0)) # the long nose
	o.beam(p, "hull", Vector3(0, 0, 6.0), 26.0, Vector2(7.0, 4.0), Vector2(8.5, 5.0))
	o.beam(p, "dark", Vector3(0, 0.4, 24.0), 12.0, Vector2(8.0, 4.4), Vector2(6.0, 3.4))
	o.beam(p, "hull", Vector3(0, 5.6, 4.0), 13.0, Vector2(2.2, 0.8), Vector2(3.4, 2.4)) # the bridge
	o.box(p, "glow", Vector3(0, 6.3, -2.2), Vector3(1.9, 0.35, 0.5), Basis.IDENTITY, false)
	for q: float in [-1.0, 1.0]:
		o.beam(p, "hull", Vector3(q * 15.0, -1.2, 10.0), 20.0, Vector2(8.0, 0.5), Vector2(8.0, 0.9), Basis(Vector3.BACK, -q * 0.22)) # drooping wings
		o.beam(p, "dark", Vector3(q * 22.5, -3.0, 12.0), 30.0, Vector2(1.6, 1.8), Vector2(3.0, 3.2)) # engine pods
		o.rod(p, "glow", Vector3(q * 22.5, -3.0, 26.6), Vector3(q * 22.5, -3.0, 27.4), 2.3, -1.0, false)
		o.rod(p, "dark", Vector3(q * 4.0, 0.2, 29.0), Vector3(q * 4.0, 0.2, 33.0), 2.6, 3.2)
		o.rod(p, "glow", Vector3(q * 4.0, 0.2, 32.6), Vector3(q * 4.0, 0.2, 33.3), 2.6, -1.0, false)
		o.rod(p, "dark", Vector3(q * 3.0, -2.6, -40.0), Vector3(q * 3.4, -2.6, -14.0), 0.35, 0.8, false) # guns under the nose
		for k in 5: # cargo nobody has a paper for
			o.box(p, "dark" if k % 2 else "hull", Vector3(q * (10.4 + 0.3 * (k % 2)), 1.4 + (k % 2) * 0.5, -4.0 + k * 4.6), Vector3(1.9, 1.5, 2.0), Basis(Vector3.UP, rng.randf_range(-0.06, 0.06)))
			o.box(p, "glow", Vector3(q * 12.5, 1.6, -4.0 + k * 4.6), Vector3(0.08, 0.2, 0.5), Basis.IDENTITY, false)
	o.rod(p, "dark", Vector3(0, 7.5, 14.0), Vector3(0, 19.0, 16.0), 0.35, 0.1, false)
	o.rod(p, "dark", Vector3(2.0, 7.0, 12.0), Vector3(3.0, 14.0, 13.0), 0.25, 0.1, false)
	_show(o, p)
	var dish := Node3D.new()
	dish.position = Vector3(-3.0, 9.0, 12.0)
	_body.add_child(dish)
	_sway.append(dish)
	_add(_ball(), _mat(Color(0.12, 0.125, 0.14), 0.4), Vector3.ZERO, Vector3(0.9, 0, 0), Vector3(2.4, 0.5, 2.4), dish)
	for i in 8: _lantern(Vector3((1.0 if i % 2 else -1.0) * 7.8, 3.6, -8.0 + i * 3.8), Color(1.0, 0.45, 0.12), 0.28)
	_sign("NO NAMES", Vector3(-8.72, 2.2, 14.0), -PI * 0.5, 1.6, Color(1.0, 0.62, 0.25))


## The Night Market: decks cut out of dead ships, held up by old lift cells and lit from underneath.
func _raft(rng: RandomNumberGenerator) -> void:
	var o := Orbital.new()
	o.mats = Orbit._paints(Color(0.36, 0.345, 0.34), Color(1.0, 0.35, 0.65), false)
	o.mats.glow = Orbit._lit(Color(1.0, 0.30, 0.60), 0.45)
	var p := o.piece()
	var tones := [Color(1.0, 0.32, 0.55), Color(0.25, 0.85, 1.0), Color(1.0, 0.62, 0.18), Color(0.55, 0.40, 1.0), Color(0.35, 1.0, 0.65)]
	for i in 13:
		var a := i * 2.4
		var d := 8.4 * sqrt(i)
		var at_ := Vector3(cos(a) * d, rng.randf_range(-1.6, 1.0), sin(a) * d)
		var turn := Basis(Vector3.UP, rng.randf() * TAU)
		o.box(p, "hull" if i % 3 else "dark", at_, Vector3(rng.randf_range(6.5, 9.5), 0.9, rng.randf_range(6.5, 9.5)), turn)
		o.box(p, "dark", at_ - Vector3(0, 2.0, 0), Vector3(2.0, 1.6, 5.0), turn, false)
		if i == 0: continue
		var tone: Color = tones[i % tones.size()]
		var stall := Node3D.new() # a cut-open cargo box with a lit counter
		stall.position = at_ + Vector3(0, 0.9, 0)
		stall.rotation.y = -a + PI * 0.5
		_body.add_child(stall)
		var dark := _mat(Color(0.07, 0.07, 0.08), 0.5)
		var wall := BoxMesh.new()
		wall.size = Vector3(7.0, 4.6, 0.3)
		_add(wall, dark, Vector3(0, 2.3, -2.4), Vector3.ZERO, Vector3.ONE, stall)
		var side := BoxMesh.new()
		side.size = Vector3(0.3, 4.6, 5.0)
		for q: float in [-3.4, 3.4]: _add(side, dark, Vector3(q, 2.3, 0), Vector3.ZERO, Vector3.ONE, stall)
		var roof := BoxMesh.new()
		roof.size = Vector3(7.8, 0.3, 6.6)
		_add(roof, dark, Vector3(0, 4.8, 0.4), Vector3(0.09, 0, 0), Vector3.ONE, stall)
		var tube := BoxMesh.new()
		tube.size = Vector3(7.4, 0.16, 0.16)
		_add(tube, _mat(tone, 0.4, 1.6), Vector3(0, 4.55, 3.6), Vector3.ZERO, Vector3.ONE, stall)
		var counter := BoxMesh.new()
		counter.size = Vector3(5.8, 1.3, 1.2)
		_add(counter, _mat(Color(0.20, 0.20, 0.22), 0.35), Vector3(0, 0.7, 2.0), Vector3.ZERO, Vector3.ONE, stall)
		for k in 6: _add(_ball(), _mat(tones[(i + k) % 5].darkened(0.25), 0.25, 0.5 if k % 2 else 0.0), Vector3(-2.3 + k * 0.9, 1.65, 2.0), Vector3.ZERO, Vector3(0.28, rng.randf_range(0.2, 0.5), 0.28), stall)
	for i in 5: # lift cells: pressure tanks with something bright inside
		var a := TAU * i / 5.0
		var mid := Vector3(cos(a) * 20.0, 44.0 + (i % 2) * 7.0, sin(a) * 20.0)
		o.rod(p, "hull", mid - Vector3(0, 10.0, 0), mid + Vector3(0, 10.0, 0), 6.5, 6.5)
		o.rod(p, "dark", mid + Vector3(0, 10.0, 0), mid + Vector3(0, 14.0, 0), 6.5, 2.0)
		o.rod(p, "dark", mid - Vector3(0, 14.0, 0), mid - Vector3(0, 10.0, 0), 2.0, 6.5)
		for y: float in [-7.0, 0.0, 7.0]: o.rod(p, "glow", mid + Vector3(0, y - 0.14, 0), mid + Vector3(0, y + 0.14, 0), 6.62, -1.0, false)
		for q in 3:
			var b := a + (q - 1) * 0.45
			o.rod(p, "dark", Vector3(cos(b) * 26.0, 0.5, sin(b) * 26.0), mid - Vector3(0, 13.5, 0), 0.22, -1.0, false)
	_show(o, p)
	for i in 3: # enough light to see the stalls by
		var l := OmniLight3D.new()
		l.light_color = tones[i].lerp(Color(1.0, 0.85, 0.7), 0.5)
		l.light_energy = 5.0
		l.omni_range = 46.0
		l.position = Vector3(cos(i * TAU / 3.0) * 15.0, 13.0, sin(i * TAU / 3.0) * 15.0)
		_body.add_child(l)
	for i in 6: # strings of lamps
		var a := Vector3(cos(i * 1.05) * 30.0, 14.0, sin(i * 1.05) * 30.0)
		var b := Vector3(cos(i * 1.05 + 2.1) * 30.0, 14.0, sin(i * 1.05 + 2.1) * 30.0)
		for k in 9: _lantern(a.lerp(b, (k + 0.5) / 9.0) - Vector3(0, sin((k + 0.5) / 9.0 * PI) * 4.0, 0), tones[(i + k) % 5], 0.42)
	for i in 4:
		var a := i * PI * 0.5
		_sign(["NIGHT MARKET", "PARTS", "NO QUESTIONS", "REPAIRS"][i], Vector3(sin(a) * 37.0, 8.5, cos(a) * 37.0), a, 4.0, tones[i])
