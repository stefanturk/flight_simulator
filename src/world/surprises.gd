class_name Surprises
extends Node3D
## Things that happen while you wander: a golden raider that runs from you, something that likes to fly beside you
## at night, and a ship that sank before there were people.

const GOLD_PAY := 120
const SLOT := Vector3(34, 9, -46)

var player: Player
var gold: Unit
var _gold_in := 200.0
var _gold_for := 0.0
# the visitor
var saucer := Node3D.new()
var state := "away" # away, here, leaving
var rolls := 0
var _saucer_in := 35.0
var _here_for := 0.0
var _at := Vector3.ZERO
var _spin := 0.0
var _hinted := false
var _lamps: Array[MeshInstance3D] = []
# the drowned ship
var wreck := Node3D.new()
var wreck_at: Array = [] # planet space; empty when this world has no sea near
var wreck_met := false
var _wreck_axes := Basis.IDENTITY
var _groan := 0.0


func setup(p: Player, star: Galaxy.Star) -> void:
	player = p
	var rng := RandomNumberGenerator.new()
	rng.seed = star.seed_ * 31 + 5
	_gold_in = rng.randf_range(150.0, 260.0)
	_make_saucer()
	_make_wreck()
	wreck_met = Galaxy.taken.get(star.number, {}).has("Drowned")
	var f := p.frame
	var here := [f.ey[0], f.ey[1], f.ey[2]]
	var ask := PackedVector3Array()
	var spots := []
	for i in 40:
		var a := rng.randf() * TAU
		var d := minf(rng.randf_range(2500.0, 11000.0), f.radius * 0.6)
		var q := Unit.spot(f, here, cos(a) * d, sin(a) * d, 0.0)
		spots.append(q.duplicate())
		PlanetFrame._normalize(q)
		ask.append(Vector3(q[0], q[1], q[2]))
	var h := await p.campaign._probe(ask)
	for i in spots.size():
		if h[i] < -25.0:
			wreck_at = spots[i]
			var y := ask[i]
			var x := y.cross(Vector3(0.3, 0.5, 0.81)).normalized()
			_wreck_axes = Basis(x, y, x.cross(y))
			break


func _part(to: Node3D, mesh: Mesh, c: Color, at: Vector3, size: Vector3, glow := 0.0) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.35
	if glow > 0.0:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c * glow
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = at
	n.scale = size
	to.add_child(n)
	return n


func _make_saucer() -> void:
	add_child(saucer)
	saucer.visible = false
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	var hull := _part(saucer, ball, Color(0.55, 0.57, 0.6), Vector3.ZERO, Vector3(9.0, 1.5, 9.0)).material_override as StandardMaterial3D
	hull.metallic = 0.9
	hull.roughness = 0.22
	_part(saucer, ball, Color(0.4, 1.0, 0.75), Vector3(0, 1.1, 0), Vector3(3.2, 2.2, 3.2), 0.9)
	_part(saucer, ball, Color(0.4, 1.0, 0.75), Vector3(0, -1.1, 0), Vector3(2.4, 0.6, 2.4), 3.0)
	for i in 12:
		var a := TAU * i / 12.0
		_lamps.append(_part(saucer, ball, Color(1, 1, 1), Vector3(cos(a) * 7.4, 0.55, sin(a) * 7.4), Vector3.ONE * 0.42, 3.0))
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 1.0, 0.75)
	l.omni_range = 60.0
	l.light_energy = 5.0
	l.position.y = -3.0
	saucer.add_child(l)


func _make_wreck() -> void: # 150 m long, bow in the air
	add_child(wreck)
	wreck.visible = false
	var n := Relic.hull(150.0, 21.0, Color(0.25, 0.9, 1.0), true, 5)
	n.rotation = Vector3(0.42, 0.0, 0.22)
	n.position.y = 6.0
	wreck.add_child(n)


func update(dt: float, p: Player) -> void:
	if p.rewinding > 0.0: return
	_step_gold(dt, p)
	_step_saucer(dt, p)
	_step_wreck(dt, p)


# ------------------------------------------------------------------ the golden raider

func _step_gold(dt: float, p: Player) -> void:
	if not is_instance_valid(gold) or not gold in p.war.units: gold = null
	if gold:
		_gold_for += dt
		if gold.alive and gold.falling < 0.0 and (_gold_for > 130.0 or gold.pos.distance_to(p.war.me()) > 11000.0):
			p.war.drop(gold)
			gold = null
			p.campaign.say("The golden raider got away", 5.0)
		return
	if p.flight.mode != Flight.Mode.FLY or not p.campaign.calm_enough() or p.flight.warp > 0.0 or (p.net and p.net.linked()) or p.war.beast or p.war.big or p.war.warden: return
	_gold_in -= dt
	if _gold_in <= 0.0: call_gold(p)


func call_gold(p: Player) -> void:
	_gold_in = randf_range(300.0, 520.0)
	_gold_for = 0.0
	var way := p.flight.vel.slide(Vector3.UP).normalized()
	var at := p.war.me() + way * 1700.0
	at.y = maxf(p.flight.altitude, maxf(p.flight.ground, 0.0) + 500.0) + 60.0
	var d := p.frame.dir_to_planet(at + Vector3(0, p.frame.radius, 0))
	gold = p.war.add("gold", Unit.Team.RAIDERS, [float(d.x), float(d.y), float(d.z)], way, Color(1.0, 0.66, 0.10), Color(1.0, 0.9, 0.4))
	p.campaign.say("A golden raider, full of loot.  Catch it before it gets away", 8.0)
	p.sound.chime(9)


# ------------------------------------------------------------------ the visitor

func _step_saucer(dt: float, p: Player) -> void:
	var f := p.flight
	_spin += dt
	for i in _lamps.size(): (_lamps[i].material_override as StandardMaterial3D).albedo_color = Color.from_hsv(fposmod(_spin * 0.4 + i / 12.0, 1.0), 0.8, 1.0) * (4.0 if (i + int(_spin * 8.0)) % 3 == 0 else 0.8)
	if state == "away":
		if (p.sun_height < -0.04 or f.altitude > 12000.0) and f.mode == Flight.Mode.FLY and f.warp == 0.0 and not f.busy: _saucer_in -= dt
		if _saucer_in <= 0.0: come(p)
		return
	_at -= Vector3(f.vel.x, 0, f.vel.z) * dt
	if state == "leaving":
		_here_for += dt
		_at += Vector3(f.vel.x, 0, f.vel.z) * dt + Vector3(0.4, 1.0, -0.5) * _here_for * _here_for * 900.0 * dt
		saucer.position = _at
		if _here_for > 2.5:
			state = "away"
			saucer.visible = false
		return
	_here_for += dt
	if f.mode == Flight.Mode.WRECKED or _here_for > 80.0 or f.warp > 0.0:
		leave()
		return
	var flat := Basis.looking_at(f.vel.slide(Vector3.UP).normalized()) if f.vel.slide(Vector3.UP).length() > 5.0 else Basis.IDENTITY
	var slot := p.war.me() + flat * (SLOT + Vector3(sin(_spin * 0.9) * 4.0, sin(_spin * 1.7) * 2.0, 0))
	_at = (_at + Vector3(f.vel.x, 0, f.vel.z) * dt).lerp(slot, 1.0 - exp(-minf(_here_for, 3.0) * dt))
	_at.y = maxf(_at.y, maxf(f.ground, f.water) + 12.0)
	saucer.position = _at
	var tilt := f.basis.orthonormalized() if f.spin_dir != 0.0 or absf(f.omega.z) > 2.0 else flat * Basis(Vector3.FORWARD, 0.12 * sin(_spin))
	saucer.basis = saucer.basis.orthonormalized().slerp(tilt.orthonormalized(), 1.0 - exp(-6.0 * dt)).orthonormalized()
	for r: Array in p.guns.touches():
		if (r[0] as Vector3).distance_to(_at) < 14.0:
			p.campaign.say("It did not like that", 4.0)
			leave()
			return
	if &"barrel_roll" in f.events and _here_for > 2.0:
		rolls += 1
		p.war.fx.heard.append(["saucer", _at, 1.4])
		if rolls >= 3:
			gift(p)
			return
	if _here_for > 12.0 and not _hinted:
		_hinted = true
		p.campaign.say("It seems to copy you.  Try a few rolls  (left or right arrow)", 7.0)


func come(p: Player) -> void:
	state = "here"
	rolls = 0
	_here_for = 0.0
	_hinted = false
	_saucer_in = 420.0
	_at = p.war.me() + Vector3(260, 160, 500)
	saucer.visible = true
	p.campaign.say("Something is flying beside you", 5.0)
	p.war.fx.heard.append(["saucer", p.war.me() + Vector3(20, 5, 0), 1.2])


func leave() -> void:
	state = "leaving"
	_here_for = 0.0


func gift(p: Player) -> void:
	var g: Dictionary = Gear.FOUND.probe
	if not Galaxy.knows({"gear": g}) and not Galaxy.weapons.any(func(w: Dictionary) -> bool: return w.name == g.name):
		p.campaign.say("It likes you.  It draws you a picture of its  %s.   Great markets can build it" % Galaxy.learn({"gear": g.duplicate(), "cost": 360}), 10.0)
		p.earn(100, "A new friend")
	else:
		p.campaign.say("It is happy to see you again", 6.0)
		p.earn(50, "An old friend")
	leave()


# ------------------------------------------------------------------ the drowned ship

func _step_wreck(dt: float, p: Player) -> void:
	if wreck_at.is_empty(): return
	_groan = maxf(_groan - dt, 0.0)
	var at := p.frame.to_world(wreck_at[0], wreck_at[1], wreck_at[2])
	var far := at.distance_to(p.war.me())
	wreck.visible = far < 14000.0
	if not wreck.visible: return
	wreck.transform = Transform3D(p.frame.basis() * _wreck_axes * Basis(Vector3.BACK, sin(_spin * 0.3) * 0.02), at + Vector3(0, sin(_spin * 0.4) * 0.6, 0))
	if far < 700.0 and _groan == 0.0:
		_groan = 16.0
		p.war.fx.heard.append(["choir", at, 2.4])
	if far < 170.0 and not wreck_met:
		wreck_met = true
		Galaxy.taken.get_or_add(Galaxy.here, {})["Drowned"] = "friend"
		p.campaign.say("Older than the sea it lies in.   One light inside is still on", 8.0)
		p.earn(60, "The drowned ship")
	if p.flight.mode in [Flight.Mode.FLY, Flight.Mode.WATER] and far < 110.0:
		var l := (wreck.basis * Basis.from_euler(Vector3(0.42, 0.0, 0.22))).transposed() * (p.war.me() - wreck.position - wreck.basis.y * 6.0)
		if Vector3(l.x / 22.0, (l.y - 4.0) / 15.0, l.z / 76.0).length() < 1.0: p.flight.wreck("Hit a ship older than the sea")
