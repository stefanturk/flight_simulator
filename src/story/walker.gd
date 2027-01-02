class_name Walker
extends Node3D
## A machine as tall as a skyscraper that walks on four legs. Everything about its walk follows from how far it has come,
## and that follows from the war clock, so going back in time just works.

const HIP := 148.0
const THIGH := 96.0
const SHIN := 116.0
const STRIDE := 84.0
const FAST := 13.0
const SWING := 0.30 # the part of a step that a foot is in the air
const OFF := [0.0, 0.5, 0.75, 0.25] # which foot goes when
const HIPS := [Vector3(-46, -6, -34), Vector3(46, -6, -34), Vector3(-46, -6, 34), Vector3(46, -6, 34)]
const FEET := [Vector2(-82, -60), Vector2(82, -60), Vector2(-82, 62), Vector2(82, 62)] # across, along
const EYE := Vector3(0, 2, -60)
const RAY := 2600.0

var act: Act
var war: War
var frame: PlanetFrame
var town: Campaign.Site
var way := Vector2.UP # from the town to where it started
var start := 5000.0
var stop := 900.0
var knees: Array[Unit] = []
var guns: Array[Unit] = []
var heart: Unit
var dead_at := -1.0
var you_inside := false
var bodies := {}
var _walk: Array = [] # [clock, metres so far, speed]
var _land := {} # Vector2i(leg, step) -> height of the ground there
var _legs: Array = [] # [thigh, shin, knee, foot, glowing ring]
var _body := Node3D.new()
var _head: Node3D
var _beam: MeshInstance3D
var _aim := Vector3.DOWN
var _burn := 0.0
var _was := [-99, -99, -99, -99]
var _capsules: Array = [] # [from, to, radius] in the world
var _blast := 0.0
var _smoke: Fx.Trail
var _lamp := OmniLight3D.new()


## Picks the side it comes from, and measures the ground for every step.
func setup(a: Act, s: Campaign.Site) -> void:
	act = a
	war = a.war
	frame = a.frame
	town = s
	stop = s.pad + 420.0
	start = stop + 4300.0
	var best := -1e12
	for from in range(0, 12, 4):
		var ask := PackedVector3Array()
		for i in range(from, from + 4):
			for k in 24: ask.append(_dir(Vector2.from_angle(TAU * i / 12.0) * lerpf(stop, start, k / 23.0)))
		var h := await a.campaign._probe(ask)
		for i in 4:
			var score := 0.0
			for k in 24:
				var y := h[i * 24 + k]
				if y < 2.0: score -= 60.0
				if k > 0: score -= absf(y - h[i * 24 + k - 1]) * 0.6
			if score > best:
				best = score
				way = Vector2.from_angle(TAU * (from + i) / 12.0)
	var keys: Array[Vector2i] = []
	for leg in 4: for n in range(-1, int((start - stop) / STRIDE) + 4): keys.append(Vector2i(leg, n))
	for from in range(0, keys.size(), PlanetTerrain.PROBES):
		var part := keys.slice(from, from + PlanetTerrain.PROBES)
		var ask := PackedVector3Array()
		for k in part: ask.append(_dir(_print(k.x, k.y)))
		var h := await a.campaign._probe(ask)
		for i in part.size(): _land[part[i]] = maxf(h[i], -30.0)
	_build()
	_walk = [[war.clock, 0.0, 0.0]]
	place()


func _dir(p: Vector2) -> Vector3:
	var q := Unit.spot(frame, town.dir, p.x, p.y, 0.0)
	PlanetFrame._normalize(q)
	return Vector3(q[0], q[1], q[2])


## Where a foot stands during its step n, seen from the town.
func _print(leg: int, n: int) -> Vector2:
	var s := (n - float(OFF[leg]) + 0.35) * STRIDE - (FEET[leg] as Vector2).y
	return way * (start - s) + way.orthogonal() * (FEET[leg] as Vector2).x


func gone() -> float: # metres walked
	while _walk.size() > 1 and float(_walk[-1][0]) > war.clock + 0.001: _walk.pop_back()
	var w: Array = _walk[-1]
	return minf(float(w[1]) + float(w[2]) * maxf(war.clock - float(w[0]), 0.0), start - stop)


func pace(v: float) -> void:
	_walk.append([war.clock, gone(), v])


func _build() -> void:
	var hull := ShaderMaterial.new()
	hull.shader = load("res://src/war/capital.gdshader")
	hull.set_shader_parameter(&"paint", Color(0.33, 0.20, 0.15))
	var plate: ShaderMaterial = hull.duplicate()
	plate.set_shader_parameter(&"paint", Color(0.13, 0.13, 0.14))
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(5.0, 0.75, 0.2)
	bodies = {"Hull": hull, "Plate": plate, "Glow": glow}
	var parts := {}
	var all: Node3D = (load("res://assets/units/walker.glb") as PackedScene).instantiate()
	for m: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false): parts[String(m.name)] = m.mesh
	all.free()
	var make := func(what: String, to: Node3D) -> MeshInstance3D:
		var n := MeshInstance3D.new()
		n.mesh = parts[what]
		for i in n.mesh.get_surface_count(): n.set_surface_override_material(i, bodies[n.mesh.surface_get_material(i).resource_name])
		to.add_child(n)
		return n
	add_child(_body)
	make.call("Body", _body)
	_head = make.call("Head", _body)
	_head.position = EYE + Vector3(0, 0, 6)
	for i in 4:
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 12.0
		t.outer_radius = 15.5
		ring.mesh = t
		ring.material_override = glow
		add_child(ring)
		_legs.append([make.call("Thigh", self), make.call("Shin", self), make.call("Knee", self), make.call("Foot", self), ring])
	_beam = Ancient.beam(RAY, 7.0, Color(1.0, 0.28, 0.10), 1.0)
	_beam.visible = false
	add_child(_beam)
	_lamp.light_color = Color(1.0, 0.4, 0.15)
	_lamp.omni_range = 260.0
	_lamp.light_energy = 8.0
	_body.add_child(_lamp)
	_lamp.position = Vector3(0, -45, 0)


## The fight begins: its joints and guns can be hit now.
func wake() -> void:
	knees.clear()
	guns.clear()
	var here := [float(town.dir[0]), float(town.dir[1]), float(town.dir[2])]
	for i in 4:
		var u := act.add("knee", here, Vector3.FORWARD)
		u.wave = 1 # the town helps, but it is your fight
		_more(u, 380.0)
		knees.append(u)
	for i in 4:
		var u := act.add("deckgun", here, Vector3.FORWARD, Unit.Team.RAIDERS, Color(0.16, 0.12, 0.10))
		u.level = 2
		guns.append(u)
	heart = act.add("heart", here, Vector3.FORWARD, Unit.Team.RAIDERS, Color.BLACK, Color(1.0, 0.32, 0.08))
	_more(heart, 620.0)
	heart.safe = true
	heart.visible = false
	pace(FAST)
	for i in 3: # it does not come alone
		var at := way * (start - 500.0 - 160.0 * i) + way.orthogonal() * (i - 1) * 420.0
		var d := _dir(at)
		var u := act.add("stalker", [float(d.x), float(d.y), float(d.z)], Vector3.FORWARD, Unit.Team.RAIDERS, Color(0.33, 0.20, 0.15), Color(1.0, 0.4, 0.15))
		u.level = 2
		var to := _dir(way * (stop + 260.0) + way.orthogonal() * (i - 1) * 420.0)
		u.home = [float(to.x) * frame.radius, float(to.y) * frame.radius, float(to.z) * frame.radius]
		u.spec = u.spec.duplicate()
		u.spec.drive = FAST + 2.0
	for i in 2:
		var u := act.add_near("fighter", _body.position + Vector3(-300.0 + 600.0 * i, 420.0, 0), Vector3.FORWARD)
		u.level = 2


static func _more(u: Unit, hp: float) -> void:
	u.spec = u.spec.duplicate()
	u.spec.hp = hp
	u.hp = hp


func whole() -> int:
	return knees.filter(act.up).size()


## Seconds since its last leg gave way, or -1.
func down() -> float:
	if knees.is_empty() or whole() > 0: return -1.0
	var last := 0.0
	for k in knees: if is_instance_valid(k): last = maxf(last, k.died)
	return maxf(war.clock - last, 0.0)


func _set_leg(i: int, hip: Vector3, foot: Vector3, out: Vector3) -> Vector3:
	var to := foot - hip
	var far := clampf(to.length(), 30.0, THIGH + SHIN - 2.0)
	var d := to.normalized()
	var a := (THIGH * THIGH - SHIN * SHIN + far * far) / (2.0 * far)
	var h := sqrt(maxf(THIGH * THIGH - a * a, 0.0))
	var side := out.slide(d).normalized()
	var knee := hip + d * a + side * h
	foot = hip + d * far
	var axis := side.cross(d).normalized()
	var limb := func(n: Node3D, p: Vector3, q: Vector3) -> void:
		var y := (p - q).normalized()
		n.transform = Transform3D(Basis(axis, y, axis.cross(y)).orthonormalized(), p)
	limb.call(_legs[i][0], hip, knee)
	limb.call(_legs[i][1], knee, foot)
	(_legs[i][2] as Node3D).transform = Transform3D(Basis(axis, (hip - foot).normalized(), axis.cross((hip - foot).normalized())).orthonormalized(), knee)
	(_legs[i][4] as Node3D).transform = Transform3D(Basis(Quaternion(Vector3.UP, axis)), knee)
	(_legs[i][4] as Node3D).visible = knees.is_empty() or act.up(knees[i])
	_capsules.append([hip, knee, 10.0])
	_capsules.append([knee, foot, 8.5])
	return knee


func place() -> void:
	var s := gone()
	var middle := way * (start - s)
	var up := frame.dir_to_world(_dir(middle)).normalized()
	var ahead := (frame.dir_to_world(_dir(middle - way * 40.0)) - frame.dir_to_world(_dir(middle))).slide(up).normalized()
	var rot := Basis.looking_at(ahead, up)
	var feet := []
	var ground := 0.0
	var fallen := down()
	var k := smoothstep(0.0, 3.2, fallen) if fallen >= 0.0 else 0.0
	for i in 4:
		var p := s / STRIDE + float(OFF[i])
		var n := floori(p)
		var f := p - n
		var lame: bool = not knees.is_empty() and not act.up(knees[i])
		var g := smoothstep(0.0, 1.0, (f - 1.0 + SWING) / SWING) if f > 1.0 - SWING else 0.0
		var a: float = _land.get(Vector2i(i, n), 0.0)
		var b: float = _land.get(Vector2i(i, n + 1), a)
		var at := _print(i, n).lerp(_print(i, n + 1), g)
		var h := lerpf(a, b, g)
		ground += h * 0.25
		at += way.orthogonal() * signf((FEET[i] as Vector2).x) * 55.0 * k
		var q := Unit.spot(frame, town.dir, at.x, at.y, h + (0.0 if lame else 36.0 * sin(PI * g)))
		feet.append(frame.to_world(q[0], q[1], q[2]))
		if n != _was[i]: # a foot comes down
			if _was[i] > -90 and absi(n - int(_was[i])) == 1: _stomp(feet[i])
			_was[i] = n
	var tip := Vector2.ZERO
	for i in knees.size(): if not act.up(knees[i]): tip += Vector2(signf(HIPS[i].x), signf(HIPS[i].z))
	var bob := sin(s / STRIDE * TAU * 2.0) * 3.0
	var c := Unit.spot(frame, town.dir, middle.x, middle.y, ground + lerpf(HIP + bob - tip.length() * 7.0, 17.0, k))
	var lean := Basis(rot.z, -tip.x * 0.07) * Basis(rot.x, tip.y * 0.07) if k == 0.0 else Basis(rot.z, 0.10 * k)
	var body := Transform3D(lean * rot, frame.to_world(c[0], c[1], c[2]))
	_body.transform = body
	_capsules.clear()
	for i in 4:
		var hip: Vector3 = body * HIPS[i]
		var out := (rot * Vector3(signf(HIPS[i].x), 0.55 + 1.2 * k, signf(HIPS[i].z) * 0.75)).normalized()
		var knee := _set_leg(i, hip, (feet[i] as Vector3) + up * 9.0, out)
		(_legs[i][3] as Node3D).transform = Transform3D(rot, feet[i])
		if i < knees.size() and is_instance_valid(knees[i]): _carry(knees[i], knee, rot)
	for i in guns.size(): if is_instance_valid(guns[i]): _carry(guns[i], body * ([Vector3(0, 48, 6), Vector3(0, 25, 46), Vector3(-27, 25, -8), Vector3(27, 25, -8)][i] as Vector3), body.basis)
	if is_instance_valid(heart): _carry(heart, body * Vector3(0, 52.0 + 8.0 * k, -14.0), body.basis)


func _carry(u: Unit, p: Vector3, rot: Basis) -> void:
	var r := p + Vector3(0, frame.radius, 0)
	var d := frame.dir_to_planet(r.normalized())
	var far := r.length()
	u.at = [float(d.x) * far, float(d.y) * far, float(d.z) * far]
	u._pr = frame.basis().transposed() * rot
	u.pos = p
	if not u.alive: u.position = p


func _stomp(p: Vector3) -> void:
	var far := p.distance_to(war.me())
	war.fx.fireball(p + Vector3(0, 6, 0), 26.0, 3, 1.6, 4.0, 1.5, Campaign.RUBBLE_DUST)
	war.fx.heard.append(["stomp", p, 2.4])
	war.fx.shake = maxf(war.fx.shake, minf(70.0 / maxf(far, 60.0), 0.9))


## Rounds stop at its body.
func stops(b: Vector3) -> bool:
	var l := _body.transform.affine_inverse() * b
	return absf(l.x) < 31.0 and absf(l.y) < 24.0 and absf(l.z) < 60.0


func _touches(p: Vector3) -> bool:
	var l := _body.transform.affine_inverse() * p
	if absf(l.x) < 36.0 and l.y > -22.0 and l.y < 46.0 and absf(l.z) < 64.0: return true
	for c: Array in _capsules:
		if Geometry3D.get_closest_point_to_segment(p, c[0], c[1]).distance_to(p) < float(c[2]) + 2.5: return true
	return false


func step(dt: float) -> void:
	place()
	var p := act.player
	var fallen := down()
	if is_instance_valid(heart):
		heart.safe = fallen < 2.8
		heart.visible = heart.alive and fallen > 1.5
	if fallen >= 0.0 and fallen < 3.4:
		_blast -= dt
		if _blast <= 0.0:
			_blast = 0.35
			war.fx.fireball(_body.position + Vector3(randf_range(-90, 90), -10, randf_range(-90, 90)), 34.0, 3, 1.6, 5.0, 2.0, Campaign.RUBBLE_DUST)
			war.fx.boom("ground", _body.position + Vector3(randf_range(-60, 60), 0, randf_range(-60, 60)), 1.6)
	_look(dt, fallen)
	if p.flight.mode in [Flight.Mode.WRECKED, Flight.Mode.LANDED] or p.rewinding > 0.0: return
	if _touches(war.me()): p.flight.wreck("Hit the walking machine")


## Its eye follows you, slowly. First a thin line to warn you, then it burns.
func _look(dt: float, fallen: float) -> void:
	var from := _body.transform * (EYE + Vector3(0, -1, -34))
	var to := war.me() - from
	var calm := knees.is_empty() or fallen >= 0.0 or not war.you_can_be_seen() or to.length() > 2400.0 or to.normalized().dot(-_body.basis.z) < -0.15
	var t := fmod(war.clock, 11.0)
	var hot := 0.0 if calm else (0.5 if t > 5.0 and t <= 7.6 else (1.0 if t > 7.6 else 0.0))
	if _aim == Vector3.DOWN: _aim = -_body.basis.z
	var turn := 0.75 if hot < 1.0 else 0.20 # you can fly out of it
	var want := to.normalized() if not calm else (-_body.basis.z - _body.basis.y * 0.15).normalized()
	var ang := _aim.angle_to(want)
	if ang > 0.001: _aim = _aim.slerp(want, minf(turn * dt / ang, 1.0)).normalized()
	_head.global_basis = Basis.looking_at(_aim, _body.basis.y) if absf(_aim.dot(_body.basis.y)) < 0.98 else _head.global_basis
	_beam.visible = hot > 0.0
	_burn = maxf(_burn - dt, 0.0)
	if hot <= 0.0: return
	var thin := 0.10 if hot < 1.0 else 1.0
	_beam.transform = Transform3D(Basis(Quaternion(Vector3.UP, _aim)) * Basis.from_scale(Vector3(thin, 1, thin)), from + _aim * RAY * 0.5)
	_beam.set_instance_shader_parameter(&"lit", 1.4 if hot < 1.0 else 3.2)
	if hot < 1.0: return
	var along := to.dot(_aim)
	if along > 0.0 and along < RAY and (to - _aim * along).length() < 11.0 and _burn <= 0.0:
		_burn = 1.1
		act.player.hurt(30.0, from)
	if _aim.y < -0.02: # where it meets the ground
		var hit := from + _aim * ((from.y - maxf(act.player.flight.ground, 0.0)) / -_aim.y)
		if hit.distance_to(from) < RAY and randf() < dt * 9.0: war.fx.boom("ground", hit, 1.3)


## It is finished: burning from end to end.
func burn(dt: float, for_: float) -> void:
	place()
	_beam.visible = false
	_lamp.visible = false
	for l: Array in _legs: l[4].visible = false
	bodies.Glow.albedo_color = Color(5.0, 0.75, 0.2) * maxf(1.0 - for_ / 2.0, 0.02)
	for h: String in ["Hull", "Plate"]: bodies[h].set_shader_parameter(&"paint", Color(0.33, 0.20, 0.15).lerp(Color(0.025, 0.022, 0.02), clampf(for_ / 3.0, 0.0, 1.0)))
	_blast -= dt
	if _blast <= 0.0 and for_ < 4.5:
		_blast = 0.3
		var at := _body.transform * Vector3(randf_range(-30, 30), randf_range(0, 40), randf_range(-60, 60))
		war.fx.boom("huge" if randf() < 0.3 else "ground", at, 0.7 if randf() < 0.3 else 2.4)
		war.fx.blaze(at, 40.0, 2.6)
	if _smoke == null: _smoke = war.fx.trail(22.0, 13.0, Color(0.04, 0.035, 0.035, 0.85), 0.8, 5.0)
	war.fx.feed(_smoke, _body.position + Vector3(randf_range(-6, 6), 40, randf_range(-6, 6)), dt)


func _exit_tree() -> void:
	if _smoke: _smoke.on = false
	if war and war.giant == self: war.giant = null
