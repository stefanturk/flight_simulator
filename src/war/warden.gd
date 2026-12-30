class_name Warden
extends Node3D
## The old machine: three stone rings as big as towns, turning round a black eye. Two seals ride on each ring.
## Break all six and the eye opens. Its beams sweep the sky, and there are more of them the more seals you break.
## Every movement is worked out from the war clock, so going back in time and flying with a friend just work.

const RINGS := [[560.0, 660.0, 38.0], [385.0, 465.0, 32.0], [230.0, 295.0, 26.0]] # inner, outer, half thickness
const TURN := [[0.050, 0.037, 0.3], [-0.064, 0.055, 1.7], [0.085, -0.071, 3.9]] # about up, about sideways, start
const PARTS := 8
const EYE := 82.0
const REACH := 3400.0
const WIDE := 11.0
const DYING := 10.0
const BEAMS := 5
const SWEEP := [[0.105, 0.00, 0.10], [0.105, 3.14, 0.10], [-0.083, 1.2, 0.42], [-0.083, 4.34, -0.42], [0.071, 2.4, 0.75]] # rate, start, tilt

var campaign: Campaign
var site: Campaign.Site
var war: War
var seals: Array[Unit] = []
var eye: Unit
var dead := false
var lag := 0.0
var sleeper := false # the one in the core
var fade := -1.0 # seconds since the eye went out
var _stone: ShaderMaterial
var _parts: Array = [[], [], []]
var _beams: Array[MeshInstance3D] = []
var _ball := MeshInstance3D.new()
var _look := ShaderMaterial.new()
var _lamp := OmniLight3D.new()
var _burn := 0.0 # no second beam wound for a moment
var _missile := 6.0
var _shot := 3.0
var _spiral := 0.0
var _said := 0
var _boom := 0.0


func setup(c: Campaign, s: Campaign.Site) -> void:
	campaign = c
	site = s
	war = c.war
	var glow := Color(1.0, 0.34, 0.10) if sleeper else Color(0.62, 0.42, 1.0)
	_stone = Ancient.stone(glow, 26.0, Color(0.20, 0.17, 0.16) if sleeper else Color(0.30, 0.29, 0.34))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 3:
		for k in PARTS:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for q in 2: # two blocks each, not quite even
				var a := TAU * (k + q * 0.5) / PARTS
				var slip := rng.randf_range(-4.0, 4.0)
				Ancient.block(st, RINGS[i][0] + slip, RINGS[i][1] + slip, RINGS[i][2] + rng.randf_range(-3.0, 0.0), a + 0.006, a + TAU * 0.5 / PARTS - 0.006, rng.randf(), 8)
			var m := MeshInstance3D.new()
			m.mesh = st.commit()
			m.material_override = _stone
			m.set_instance_shader_parameter(&"lit", 2.0)
			add_child(m)
			_parts[i].append(m)
	var ball := SphereMesh.new()
	ball.radius = EYE
	ball.height = EYE * 2.0
	ball.radial_segments = 72
	ball.rings = 36
	_look.shader = load("res://src/war/eye.gdshader")
	_look.set_shader_parameter(&"glow", glow)
	_ball.mesh = ball
	_ball.material_override = _look
	add_child(_ball)
	_lamp.light_color = glow
	_lamp.omni_range = 900.0
	_lamp.light_energy = 12.0
	add_child(_lamp)
	for i in BEAMS:
		var b := Ancient.beam(REACH - EYE, WIDE, Color(1.0, 0.30, 0.08) if sleeper else Color(0.75, 0.25, 1.0), 1.0)
		b.visible = false
		add_child(b)
		_beams.append(b)
	for i in 6:
		var u := war.add("seal", Unit.Team.RAIDERS, c._spot(s, 0, 0, 0), Vector3.FORWARD, Color.BLACK, Color(1.0, 0.55, 0.15))
		u.site = s
		u.level = 4
		s.raiders.append(u)
		seals.append(u)
	eye = war.add("eye", Unit.Team.RAIDERS, c._spot(s, 0, 0, 0), Vector3.FORWARD, Color.BLACK, glow)
	eye.site = s
	eye.level = 5
	eye.safe = true
	if sleeper:
		for u: Unit in seals + [eye]: u.hp *= 1.6
	s.raiders.append(eye)
	if c.player.sound.is_inside_tree(): c.player.sound.wake()
	_place()


func now() -> float: return war.clock + lag


## How ring i lies at a moment. Its own z is the axis it is round.
static func lie(i: int, t: float) -> Basis:
	return Basis(Vector3.UP, t * TURN[i][0] + TURN[i][2]) * Basis(Vector3.RIGHT, t * TURN[i][1] + TURN[i][2] * 1.7) * Basis(Vector3.BACK, t * 0.06 * (1.0 if i != 1 else -1.0))


static func seal_at(k: int, t: float) -> Vector3:
	var i := k / 2
	var r: float = float(RINGS[i][1]) + 24.0
	return lie(i, t) * Vector3(r if k % 2 == 0 else -r, 0, 0)


static func ray(k: int, t: float) -> Vector3:
	var a: float = t * SWEEP[k][0] + SWEEP[k][1]
	return Vector3(cos(a), sin(a * 0.7 + k) * 0.35 + float(SWEEP[k][2]) * 0.6, sin(a)).normalized()


## 0 = off, 0..1 = only a warning line, 1 = burning.
func heat(k: int) -> float:
	if fade >= 0.0: return 0.0
	if k < 2: return clampf((war.clock - eye.born) / 4.0, 0.0, 1.0)
	var gone: Array[float] = []
	for u in seals: if not u.alive: gone.append(u.died)
	gone.sort()
	var need := (k - 1) * 2 # the third beam comes with the second broken seal, and so on
	return 0.0 if gone.size() < need else clampf((war.clock - gone[need - 1]) / 4.0, 0.0, 1.0)


func unbroken() -> int:
	return seals.filter(func(u: Variant) -> bool: return is_instance_valid(u) and u.alive).size()


func _place() -> void:
	var t := now()
	var f := maxf(fade, 0.0)
	for i in 3:
		var b := lie(i, t if fade < 0.0 else t - f * 0.7)
		for k in PARTS:
			var m: MeshInstance3D = _parts[i][k]
			var mid := Vector3(cos(TAU * (k + 0.5) / PARTS), sin(TAU * (k + 0.5) / PARTS), 0)
			var off := mid * f * f * (5.0 + (k * 7 % 5)) + Vector3(0, 0, f * f * ((k * 3 % 7) - 3.0))
			var own := Basis(mid.cross(Vector3.BACK), f * f * 0.012 * (1.0 + k % 3))
			var c := mid * (float(RINGS[i][0]) + float(RINGS[i][1])) * 0.5
			var o := b * (c - own * c + off) # each part turns about its own middle
			o.y -= f * f * 9.0
			m.transform = Transform3D(b * own, o)
			if fade >= 0.0 or f == 0.0: m.set_instance_shader_parameter(&"lit", (2.0 if fade < 0.0 else 2.0 * maxf(1.0 - f / 3.0, 0.0)))
	for k in BEAMS:
		var h := heat(k)
		var n := _beams[k]
		n.visible = h > 0.0
		if h <= 0.0: continue
		var d := ray(k, t)
		n.position = d * (EYE + (REACH - EYE) * 0.5)
		var thin := 0.12 if h < 1.0 else 1.0
		n.basis = Basis(Quaternion(Vector3.UP, d)) * Basis.from_scale(Vector3(thin, 1, thin)) if d.y > -0.999 else Basis.IDENTITY
		n.set_instance_shader_parameter(&"lit", 1.2 + 0.7 * sin(war.clock * 30.0) if h < 1.0 else 3.0)
	var back := campaign._axes(site)
	if not (campaign.player.net and campaign.player.net.guest()):
		var r := campaign.frame.radius + site.height
		for k in 7:
			var u: Unit = seals[k] if k < 6 else eye
			if not is_instance_valid(u) or not u.alive: continue
			var p := seal_at(k, t) if k < 6 else Vector3.ZERO
			var o := back * p # straight, not along the ground: it hangs high above a small world
			u.at = [site.dir[0] * r + o.x, site.dir[1] * r + o.y, site.dir[2] * r + o.z]
			u._pv = back * (seal_at(k, t + 0.1) - p) * 10.0 if k < 6 else Vector3.ZERO
			u._pr = back
	var wake := 1.0 if unbroken() == 0 else 0.0
	_look.set_shader_parameter(&"open", wake)
	_look.set_shader_parameter(&"life", clampf(1.0 - f / 2.0, 0.0, 1.0))
	_look.set_shader_parameter(&"hurt", eye.flash if is_instance_valid(eye) and fade < 0.0 else 0.0)
	_look.set_shader_parameter(&"look", local(war.me()).normalized())
	_lamp.light_energy = (12.0 + 20.0 * wake) * clampf(1.0 - f / 2.0, 0.0, 1.0)
	_ball.scale = Vector3.ONE * maxf(1.0 - smoothstep(6.5, 9.0, f), 0.01)


func local(p: Vector3) -> Vector3:
	return basis.transposed() * (p - position)


func touches(l: Vector3, grow: float) -> bool:
	if dead or fade > 1.0: return false
	var far := l.length()
	if far > 720.0 + grow: return false
	if far < EYE + grow: return true
	var t := now()
	for i in 3:
		var q := lie(i, t).transposed() * l
		var r := Vector2(q.x, q.y).length()
		if absf(q.z) < float(RINGS[i][2]) + grow and r > float(RINGS[i][0]) - grow and r < float(RINGS[i][1]) + grow: return true
	return false


func stops(b: Vector3) -> bool: return touches(local(b), 0.0)


## Is this point in a burning beam?
func burns(l: Vector3, grow := 3.0) -> bool:
	for k in BEAMS:
		if heat(k) < 1.0: continue
		var d := ray(k, now())
		var along := l.dot(d)
		if along > EYE and along < REACH and (l - d * along).length() < WIDE + grow: return true
	return false


func step(dt: float) -> void:
	if dead:
		visible = false
		return
	var n := unbroken()
	eye.safe = n > 0
	fade = -1.0 if eye.alive else war.clock - eye.died
	var stage := 2 if fade >= 0.0 else (1 if n == 0 else 0)
	if stage > _said:
		campaign.say("The eye is open.  Shoot it" if stage == 1 else ("The Sleeper" if sleeper else "The Warden") + " is coming apart", 7.0)
		if campaign.player.sound.is_inside_tree(): campaign.player.sound.wake()
	_said = stage
	_place()
	var p := campaign.player
	if fade >= 0.0:
		_boom -= dt
		if _boom <= 0.0:
			_boom = 0.55
			var i := randi() % 3
			var k := randi() % PARTS
			var mid := Vector3(cos(TAU * (k + 0.5) / PARTS), sin(TAU * (k + 0.5) / PARTS), 0) * float(RINGS[i][0])
			var spot: Vector3 = (_parts[i][k] as Node3D).transform * mid
			war.fx.boom("air" if fade < 6.0 else "huge", position + basis * spot, randf_range(1.5, 3.0) if fade < 6.0 else 0.8)
	if fade > DYING:
		dead = true
		war.fx.boom("huge", position, 1.6)
		return
	_attack(dt)
	_burn = maxf(_burn - dt, 0.0)
	if p.flight.mode == Flight.Mode.WRECKED or p.rewinding > 0.0: return
	var l := local(war.me())
	if touches(l, 2.5): p.flight.wreck("Hit the Sleeper" if sleeper else "Hit the Warden")
	elif _burn <= 0.0 and burns(l):
		_burn = 1.2
		p.hurt(34.0, position)


## Missiles from the seals; once the eye is open, turning fans of slow light.
func _attack(dt: float) -> void:
	var p := campaign.player
	if fade >= 0.0 or (p.net and p.net.guest()) or not war.you_can_be_seen(): return
	var far := position.distance_to(war.me())
	if far > 3600.0: return
	if unbroken() > 0:
		_missile -= dt
		if _missile > 0.0 or war.jam > 0.0 or p.flight.mode == Flight.Mode.WATER: return
		_missile = 8.5
		var best: Unit = null
		for u in seals:
			if u.alive and (best == null or u.pos.distance_to(war.me()) < best.pos.distance_to(war.me())): best = u
		var out := (best.pos - position).normalized()
		var m := war.launch(best.pos + out * 34.0, best.vel, out, Unit.Team.RAIDERS, null, true)
		if p.net: p.net.missile(m)
		return
	_shot -= dt
	if _shot > 0.0 or far > 2200.0: return
	_shot = 0.34
	_spiral += 0.42
	var to := (war.me() + p.flight.vel * (far / 300.0) - position).normalized()
	var side := to.cross(Vector3.UP).normalized()
	for i in 4: # a widening, turning cross: slip between the arms
		var a := _spiral + i * PI / 2.0
		var d := (to + (side * cos(a) + side.cross(to) * sin(a)) * 0.13).normalized()
		war._fire(position + d * (EYE + 14.0), d * 300.0, Unit.Team.RAIDERS, 10.0, 0.0, 5.5)
