class_name Hammer
extends Node3D
## A gun as long as a town, hanging in the sky and pointing at Home. Its barrel is wide enough to fly through.
## The muzzle is at -Z. What it does follows from the war clock.

const MUZZLE := -840.0
const BACK := 760.0
const BORE := 60.0
const HEART := 430.0 # deep inside
const HIGH := 1020.0 # under the clouds
const FAR := 5200.0 # from Home
const EVERY := 32.0 # seconds from shot to shot
const LOAD := 8.0
const HOT := 2.6
const FUSE := 11.0

var act: Act
var war: War
var frame: PlanetFrame
var town: Campaign.Site
var spot: Array # planet space: right below its middle
var began := -1.0
var coolers: Array[Unit] = []
var guns: Array[Unit] = []
var heart: Unit
var you_inside := false
var over_at := -1.0
var shut := 0.0
var _beam: MeshInstance3D
var _charge: MeshInstance3D
var _lights: Array[OmniLight3D] = []
var _glow: StandardMaterial3D
var _inner: ShaderMaterial
var _shot := -1
var _blast := 0.0
var _splashed := false
var _smoke: Fx.Trail
var _iris: Node3D


static func outside(z: float) -> float: # how thick it is there
	if z > 640.0: return 170.0 - (z - 640.0) * 0.33
	if z > 300.0: return 170.0
	if z > 270.0: return 150.0
	if z > -560.0: return lerpf(100.0, 118.0, (z + 560.0) / 830.0)
	return 126.0


func setup(a: Act, s: Campaign.Site) -> void:
	act = a
	war = a.war
	frame = a.frame
	town = s
	var ask := PackedVector3Array()
	for i in 16:
		for k in 5:
			var w := Vector2.from_angle(TAU * i / 16.0) * (FAR - 900.0 + k * 450.0)
			var q := Unit.spot(frame, town.dir, w.x, w.y, 0.0)
			PlanetFrame._normalize(q)
			ask.append(Vector3(q[0], q[1], q[2]))
	var h := await a.campaign._probe(ask)
	var best := -1e12
	for i in 16: # over the sea if it can be, and away from other towns
		var score := 0.0
		for k in 5: score -= maxf(h[i * 5 + k], -5.0)
		var w := Vector2.from_angle(TAU * i / 16.0) * FAR
		var q := Unit.spot(frame, town.dir, w.x, w.y, 0.0)
		PlanetFrame._normalize(q)
		for o in a.campaign.sites: if o != town: score -= maxf(3200.0 - a.campaign._apart(o.dir, q), 0.0)
		if score > best:
			best = score
			spot = q
	_build()
	place()


func _build() -> void:
	var hull := ShaderMaterial.new()
	hull.shader = load("res://src/war/capital.gdshader")
	hull.set_shader_parameter(&"paint", Color(0.17, 0.18, 0.21))
	var plate: ShaderMaterial = hull.duplicate()
	plate.set_shader_parameter(&"paint", Color(0.075, 0.075, 0.085))
	_inner = hull.duplicate()
	_inner.set_shader_parameter(&"paint", Color(0.20, 0.17, 0.16))
	_glow = StandardMaterial3D.new()
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.albedo_color = Color(4.0, 0.9, 0.25)
	var look := {"Hull": hull, "Plate": plate, "Glow": _glow, "Inner": _inner}
	var all: Node3D = (load("res://assets/units/hammer.glb") as PackedScene).instantiate()
	for m: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false):
		var n := MeshInstance3D.new()
		n.mesh = m.mesh
		for i in n.mesh.get_surface_count(): n.set_surface_override_material(i, look[n.mesh.surface_get_material(i).resource_name])
		add_child(n)
	all.free()
	for i in 12: # rings of light down the barrel, to steer by
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = BORE - 2.2
		t.outer_radius = BORE - 0.4
		t.rings = 48
		t.ring_segments = 6
		ring.mesh = t
		ring.material_override = _glow
		ring.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0, -780.0 + i * 130.0))
		add_child(ring)
		if i % 3 == 1:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.55, 0.25)
			l.omni_range = 260.0
			l.light_energy = 6.0
			l.position = ring.position
			add_child(l)
			_lights.append(l)
	_iris = Node3D.new() # eight blades close the muzzle while its coolers work
	add_child(_iris)
	_iris.position.z = MUZZLE + 26.0
	for i in 8:
		var arm := Node3D.new()
		arm.rotation.z = TAU * i / 8.0
		_iris.add_child(arm)
		var b := MeshInstance3D.new()
		var w := PrismMesh.new()
		w.size = Vector3(54.0, 64.0, 5.0)
		b.mesh = w
		b.material_override = plate
		b.rotation.z = PI
		b.position = Vector3(0, 31.0, 0)
		arm.add_child(b)
	_beam = Ancient.beam(FAR * 1.5, 34.0, Color(1.0, 0.5, 0.2), 1.0)
	_beam.visible = false
	add_child(_beam)
	_beam.transform = Transform3D(Basis(Vector3.RIGHT, PI / 2.0), Vector3(0, 0, MUZZLE - FAR * 0.70))
	_charge = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	_charge.mesh = ball
	_charge.material_override = _glow
	_charge.position = Vector3(0, 0, MUZZLE - 30.0)
	add_child(_charge)


func wake() -> void:
	began = war.clock
	_shot = -1
	coolers.clear()
	guns.clear()
	var here := [float(town.dir[0]), float(town.dir[1]), float(town.dir[2])]
	for i in 3: coolers.append(act.add("cooler", here, Vector3.FORWARD, Unit.Team.RAIDERS, Color.BLACK, Color(0.3, 0.75, 1.0)))
	for i in 4:
		var u := act.add("deckgun" if i % 2 else "decklauncher", here, Vector3.FORWARD, Unit.Team.RAIDERS, Color(0.12, 0.12, 0.14))
		u.level = 2
		guns.append(u)
	heart = act.add("heart", here, Vector3.FORWARD, Unit.Team.RAIDERS, Color.BLACK, Color(1.0, 0.35, 0.08))
	heart.safe = true


func cooling() -> int:
	return coolers.filter(act.up).size()


## 0..1 while it loads, 2 while it fires, otherwise 0.
func charge() -> float:
	if began < 0.0 or over_at >= 0.0: return 0.0
	var k := fmod(war.clock - began, EVERY)
	if k > EVERY - HOT: return 2.0
	return clampf((k - (EVERY - HOT - LOAD)) / LOAD, 0.0, 1.0)


func local(p: Vector3) -> Vector3:
	return transform.affine_inverse() * p


## Seconds since the heart broke.
func fuse() -> float:
	return war.clock - over_at if over_at >= 0.0 else -1.0


func place() -> void:
	var t := maxf(fuse() - FUSE, 0.0)
	var drop := minf(9.0 * t * t, 90.0 * maxf(t - 5.0, 0.0) + 225.0)
	var bob := sin(war.clock * 0.25) * 6.0
	var c := act.world(Unit.spot(frame, spot, 0.0, 0.0, HIGH + bob - drop))
	var aim := act.campaign.place(town) - c
	var up := (c + Vector3(0, frame.radius, 0)).normalized()
	transform = Transform3D(Basis.looking_at(aim.normalized(), up), c)
	if t > 0.0: basis = Basis(basis.x, minf(t * 0.045, 0.5)) * Basis(basis.z, minf(t * 0.03, 0.3)) * basis
	for i in coolers.size(): if is_instance_valid(coolers[i]):
		var a := PI / 2.0 + TAU * i / 3.0
		act.carry(coolers[i], transform * (Vector3(cos(a), -sin(a), 0) * 288.0 + Vector3(0, 0, 470)), basis)
	for i in guns.size(): if is_instance_valid(guns[i]):
		var z: float = [-420.0, -80.0, 120.0, -260.0][i]
		var side: float = [0.0, 0.5, -0.5, 0.0][i]
		var way := Vector3(sin(side), cos(side), 0)
		act.carry(guns[i], transform * (way * (outside(z) + 22.0) + Vector3(0, 0, z)), basis * Basis(Vector3.BACK, -side))
	if is_instance_valid(heart): act.carry(heart, transform * Vector3(0, 0, HEART), basis)


func _rail(l: Vector3) -> bool: # the three great rails and fins
	for i in 3:
		var a := PI / 2.0 + TAU * i / 3.0
		var r := l.x * cos(a) - l.y * sin(a)
		var s := absf(l.x * sin(a) + l.y * cos(a))
		if r > 90.0 and r < 174.0 and s < 14.0 and l.z > -572.0 and l.z < 332.0: return true
		if r > 90.0 and r < 266.0 and s < 33.0 and l.z > 280.0 and l.z < 662.0: return true
	return false


func solid(l: Vector3, grow := 0.0) -> bool:
	if l.z < MUZZLE - grow or l.z > BACK + grow: return false
	var r := Vector2(l.x, l.y).length()
	return r > BORE - grow and r < outside(l.z) + grow or _rail(l)


func stops(b: Vector3) -> bool:
	var l := local(b)
	return absf(l.z) < 900.0 and (solid(l) or shut > 0.5 and Vector2(l.x, l.y).length() < BORE and absf(l.z - MUZZLE - 26.0) < 12.0)


func step(dt: float) -> void:
	place()
	var p := act.player
	var c := charge()
	var l := local(war.me())
	var r := Vector2(l.x, l.y).length()
	you_inside = l.z > MUZZLE and l.z < BACK and r < BORE and p.flight.mode != Flight.Mode.WRECKED
	var n := cooling() if began >= 0.0 else 3
	shut = move_toward(shut, 1.0 if n > 0 and c < 0.02 and over_at < 0.0 else 0.0, dt / 1.5) if began >= 0.0 else 1.0
	_iris.visible = shut > 0.02
	for arm: Node3D in _iris.get_children(): (arm.get_child(0) as Node3D).position.y = 31.0 + 62.0 * (1.0 - shut)
	if is_instance_valid(heart): heart.safe = n > 0 or not you_inside
	var pulse := 0.75 + 0.25 * sin(war.clock * (3.0 + 14.0 * minf(c, 1.0)))
	_glow.albedo_color = Color(4.0, 0.9, 0.25) * (0.35 + 1.4 * minf(c, 1.0)) * pulse
	for i in _lights.size(): _lights[i].light_energy = 5.0 + 30.0 * minf(c, 1.0) * pulse
	_charge.visible = c > 0.02 and c <= 1.0
	_charge.scale = Vector3.ONE * maxf(46.0 * minf(c, 1.0) * pulse, 0.1)
	_beam.visible = c > 1.5
	_beam.set_instance_shader_parameter(&"lit", 4.0)
	if began >= 0.0 and over_at < 0.0: _fire(c, l, r, dt)
	if p.flight.mode == Flight.Mode.WRECKED or p.rewinding > 0.0 or l.length() > 1100.0: return
	if solid(l, 2.5): p.flight.wreck("Hit the Hammer")
	elif shut > 0.4 and r < BORE and absf(l.z - MUZZLE - 26.0) < 7.0: p.flight.wreck("Hit the closed muzzle")
	elif is_instance_valid(heart) and heart.alive and you_inside and absf(l.z - HEART) < 16.0 and r < 18.0: p.flight.wreck("Hit the heart")


func _fire(c: float, l: Vector3, r: float, dt: float) -> void:
	var turn := floori((war.clock - began) / EVERY)
	if c > 0.0 and c < 1.5 and turn != _shot:
		_shot = turn
		act.campaign.say("The Hammer is loading.  Stay out of the barrel" if cooling() == 0 else "The Hammer is loading", 6.0)
		war.fx.heard.append(["alarm", transform * Vector3(0, 0, MUZZLE), 2.0])
	if c < 1.5: return
	var hit := act.campaign.place(town)
	if _blast <= 0.0:
		_blast = 0.24
		war.fx.shake = maxf(war.fx.shake, 0.5)
		var at := hit + Vector3(randf_range(-240, 240), 5, randf_range(-240, 240))
		war.fx.boom("ground", at, 3.4)
		war.fx.blaze(at, 30.0, 2.2)
		if randf() < 0.35 and town.node and not town.solids.is_empty(): act.campaign.fell(town, randi() % town.solids.size())
		if fmod(war.clock - began, EVERY) < EVERY - HOT + 0.4: war.fx.heard.append(["hammer", transform * Vector3(0, 0, MUZZLE), 3.0])
	_blast -= dt
	if r < 58.0 and l.z < BACK and l.z > MUZZLE - FAR * 1.4 and act.player.flight.mode != Flight.Mode.WRECKED and act.player.rewinding <= 0.0: act.player.flight.wreck("In front of the Hammer when it fired")


## The heart is gone: get out, and watch it come down.
func fall(dt: float) -> void:
	var t := fuse()
	place()
	_beam.visible = false
	_charge.visible = false
	_iris.visible = false
	var l := local(war.me())
	you_inside = l.z > MUZZLE and l.z < BACK and Vector2(l.x, l.y).length() < BORE
	var red := absf(sin(war.clock * 7.0))
	_glow.albedo_color = Color(5.0, 0.4, 0.1) * (0.3 + red) if t < FUSE else Color(0.03, 0.02, 0.02)
	for i in _lights: i.light_energy = 18.0 * red if t < FUSE else 0.0
	var p := act.player
	if p.flight.mode != Flight.Mode.WRECKED and p.rewinding <= 0.0 and position.y > -300.0:
		if solid(l, 2.5): p.flight.wreck("Hit the Hammer")
		elif t > FUSE and t < FUSE + 0.5 and you_inside: p.flight.wreck("Still inside when it blew up")
	_blast -= dt
	if _blast <= 0.0 and position.y > -200.0:
		_blast = lerpf(0.5, 0.13, clampf(t / FUSE, 0.0, 1.0)) if t < FUSE else 0.2
		var z := randf_range(MUZZLE, BACK)
		var a := randf() * TAU
		var in_ := you_inside and t < FUSE
		var rad := BORE - 5.0 if in_ else outside(z)
		if in_: z = clampf(l.z + randf_range(-320, 320), MUZZLE, BACK)
		war.fx.boom("huge" if not in_ and randf() < 0.3 else "air", transform * Vector3(cos(a) * rad, sin(a) * rad, z), 1.0 if in_ else randf_range(1.0, 2.4))
	if t > FUSE:
		if _smoke == null: _smoke = war.fx.trail(60.0, 14.0, Color(0.05, 0.045, 0.045, 0.85), 1.0, 5.0)
		if position.y > 0.0: war.fx.feed(_smoke, transform * Vector3(0, 0, HEART), dt)
	if hit_sea() and not _splashed:
		_splashed = true
		for i in 9:
			var at := transform * Vector3(0, 0, -800.0 + i * 190.0)
			at.y = maxf(p.flight.water, 0.0) + 4.0
			war.fx.boom("splash", at, 9.0)
			war.fx.fireball(at + Vector3(0, 20, 0), 90.0, 5, 1.4, 6.0, 10.0, Color(0.75, 0.8, 0.85, 0.8))
			if i % 2: war.fx.boom("huge", at + Vector3(0, 40, 0), 1.4)
		war.fx.heard.append(["hammer", position, 3.0])
		p._shake = 1.6
	elif not hit_sea(): _splashed = false


func hit_sea() -> bool:
	return fuse() > FUSE and position.y - 40.0 < 0.0


func _exit_tree() -> void:
	if _smoke: _smoke.on = false
	if war and war.giant == self: war.giant = null
