class_name Leviathan
extends Node3D
## A serpent half a kilometre long that circles a patch of deep sea, leaping out and diving back in.
## Six glowing sacs along its back keep it alive. Burst them all.
## Its whole path is worked out from the war clock, so going back in time and flying with a friend just work.

const LONG := 500.0
const SPEED := 62.0
const ROUND := 900.0
const SACS := [70.0, 130.0, 190.0, 250.0, 310.0, 370.0] # metres behind the nose
const DYING := 13.0
# metres behind the nose, half width, half height
const SHAPE := [[0.0, 3.0, 1.6], [6.0, 8.0, 4.5], [16.0, 12.0, 7.5], [30.0, 15.5, 10.5], [42.0, 14.0, 11.0], [58.0, 10.5, 10.5], [110.0, 15.0, 15.0], [220.0, 16.5, 16.5], [330.0, 12.5, 12.5], [430.0, 6.0, 6.5], [500.0, 0.6, 0.8]]

var campaign: Campaign
var site: Campaign.Site
var war: War
var sacs: Array[Unit] = []
var dead := false
var lag := 0.0 # how far a friend's clock is ahead of ours
var fade := -1.0 # seconds since the last sac burst
var spine := PackedVector3Array() # every 10 m, in site space
var _low := Vector3.ZERO
var _high := Vector3.ZERO
var _mat := ShaderMaterial.new()
var _body := MeshInstance3D.new()
var _splash := 0.0
var _spit := 5.0
var _burst := 0
var _said := false


## Where the body is at a distance along its path. Must match the shader exactly.
static func path(q: float, globe: float, sink := 0.0) -> Vector3:
	var a := q / ROUND
	var r := ROUND + 24.0 * sin(a * 11.0)
	return Vector3(r * cos(a), 45.0 + 190.0 * sin(a * 3.0) - r * r / (2.0 * globe) - sink, r * sin(a))


static func girth(z: float) -> Vector2:
	for i in SHAPE.size() - 1:
		if z <= SHAPE[i + 1][0]:
			var k: float = smoothstep(0.0, 1.0, (z - SHAPE[i][0]) / (SHAPE[i + 1][0] - SHAPE[i][0]))
			return Vector2(lerpf(SHAPE[i][1], SHAPE[i + 1][1], k), lerpf(SHAPE[i][2], SHAPE[i + 1][2], k))
	return Vector2.ZERO


func along() -> float: # how far the nose has come
	return fmod((war.clock + lag) * SPEED, TAU * ROUND)


func setup(c: Campaign, s: Campaign.Site) -> void:
	campaign = c
	site = s
	war = c.war
	var rng := RandomNumberGenerator.new()
	rng.seed = c.world_seed + 9
	var glow := Color.from_hsv(rng.randf_range(0.38, 0.55), 0.85, 1.0)
	_mat.shader = load("res://src/war/leviathan.gdshader")
	_mat.set_shader_parameter(&"globe", c.frame.radius)
	_mat.set_shader_parameter(&"glow", glow)
	var n := FastNoiseLite.new()
	n.frequency = 0.02
	n.fractal_octaves = 5
	var img := n.get_seamless_image(256, 256)
	img.generate_mipmaps()
	_mat.set_shader_parameter(&"noise_tex", ImageTexture.create_from_image(img))
	_body.mesh = _shape()
	_body.material_override = _mat
	_body.custom_aabb = AABB(Vector3(-1000, -900, -1000), Vector3(2000, 1300, 2000))
	add_child(_body)
	for i in SACS.size():
		var u := war.add("sac", Unit.Team.RAIDERS, c._spot(s, 0, 0, 0), Vector3.FORWARD, Color.BLACK, Color(1.0, 0.42, 0.08))
		u.site = s
		u.level = 3
		s.raiders.append(u)
		sacs.append(u)
	_place(0.0)


func _shape() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 150
	var sides := 28
	for i in rings + 1:
		var z := LONG * pow(float(i) / rings, 1.15)
		var g := girth(z)
		for j in sides + 1:
			var a := TAU * j / sides
			var p := Vector3(sin(a) * g.x, cos(a) * g.y, z)
			if z < 45.0 and p.y < 0.0: p.y *= 0.72 # a flat lower jaw
			var brow := exp(-pow((z - 24.0) / 7.0, 2.0)) * exp(-pow((absf(p.x) / maxf(g.x, 0.1) - 0.62) / 0.22, 2.0)) * (1.0 if p.y > 0.0 else 0.0)
			p.y += brow * 3.2
			var eye := 1.0 if absf(z - 21.0) < 3.4 and p.y > 0.0 and absf(absf(p.x) / maxf(g.x, 0.1) - 0.86) < 0.13 else 0.0
			st.set_color(Color(0, 0.5 + 0.5 * cos(a), eye))
			st.set_smooth_group(0)
			st.add_vertex(p)
	for i in rings:
		for j in sides:
			var a := i * (sides + 1) + j
			for k: int in [a, a + sides + 1, a + 1, a + 1, a + sides + 1, a + sides + 2]: st.add_index(k)
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	# fins: a tall sail along the back, side fins behind the head, and a fluke
	var fin := SurfaceTool.new()
	fin.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
		var no := (b - a).cross(c - a).normalized()
		for v: Vector3 in [a, b, c, a, c, d]:
			fin.set_color(Color(1, 0.9, 0))
			fin.set_normal(no)
			fin.add_vertex(v)
	for i in 104:
		var z0 := 52.0 + i * 4.2
		var z1 := z0 + 4.2
		var tall := func(z: float) -> float: return (9.0 * sin(PI * clampf((z - 52.0) / 437.0, 0.0, 1.0)) + 1.0) * (0.72 + 0.28 * absf(sin(z * 0.19)))
		quad.call(Vector3(0, girth(z0).y * 0.95, z0), Vector3(0, girth(z0).y + tall.call(z0), z0 + 5.0), Vector3(0, girth(z1).y + tall.call(z1), z1 + 5.0), Vector3(0, girth(z1).y * 0.95, z1))
	for side: float in [-1.0, 1.0]:
		for f: Array in [[88.0, 46.0, 26.0], [285.0, 27.0, 16.0], [455.0, 34.0, 20.0]]: # place, reach, breadth
			var g := girth(f[0]).x * 0.8
			for i in 6:
				var a0 := i / 6.0
				var a1 := (i + 1) / 6.0
				var lead := func(k: float) -> Vector3: return Vector3(side * (g + f[1] * k), -3.0 - 5.0 * k * k, f[0] + f[2] * 1.3 * k * k)
				var rear := func(k: float) -> Vector3: return lead.call(k) + Vector3(0, 0, f[2] * (1.0 - k * 0.93))
				quad.call(lead.call(a0), lead.call(a1), rear.call(a1), rear.call(a0))
	fin.commit(mesh)
	return mesh


## Moves the body and its sacs to where the clock says they are.
func _place(dt: float) -> void:
	var s := along()
	var sink := 0.0 if fade < 0.0 else 7.0 * fade * fade
	var globe := campaign.frame.radius
	_mat.set_shader_parameter(&"s", s)
	_mat.set_shader_parameter(&"sink", sink)
	_mat.set_shader_parameter(&"life", 1.0 if fade < 0.0 else clampf(1.0 - fade / 7.0, 0.0, 1.0) * (0.5 + 0.5 * sin(fade * 19.0)))
	spine.resize(int(LONG / 10.0) + 1)
	_low = Vector3.ONE * 1e9
	_high = -_low
	for i in spine.size():
		spine[i] = path(s - i * 10.0, globe, sink)
		_low = _low.min(spine[i])
		_high = _high.max(spine[i])
	if campaign.player.net and campaign.player.net.guest(): return
	var back := campaign._axes(site)
	for i in sacs.size():
		var u := sacs[i]
		if not is_instance_valid(u) or not u.alive: continue
		var q: float = s - SACS[i]
		var p := path(q, globe, sink)
		var t := (path(q + 2.0, globe, sink) - path(q - 2.0, globe, sink)).normalized()
		var side := t.cross(Vector3.UP).normalized()
		var g := girth(SACS[i])
		var way := -1.0 if i % 2 == 0 else 1.0
		p += side * way * g.x * 0.78 + side.cross(t) * g.y * 0.78
		var drop := (p.x * p.x + p.z * p.z) / (2.0 * globe)
		u.at = campaign._spot(site, p.x, p.z, p.y + drop)
		u._pv = back * t * SPEED
		u._pr = back


func local(p: Vector3) -> Vector3:
	return basis.transposed() * (p - position)


func touches(l: Vector3, grow: float) -> bool:
	if dead: return false
	var m := Vector3.ONE * (20.0 + grow)
	if l.x < _low.x - m.x or l.y < _low.y - m.y or l.z < _low.z - m.z or l.x > _high.x + m.x or l.y > _high.y + m.y or l.z > _high.z + m.z: return false
	for i in spine.size() - 1:
		var near := Geometry3D.get_closest_point_to_segment(l, spine[i], spine[i + 1])
		if near.distance_to(l) < girth(i * 10.0 + 5.0).y + grow: return true
	return false


func stops(b: Vector3) -> bool: return touches(local(b), 0.0)


func left() -> int:
	return sacs.filter(func(u: Variant) -> bool: return is_instance_valid(u) and u.alive).size()


func step(dt: float) -> void:
	if dead:
		visible = false
		return
	if left() > 0:
		fade = -1.0
		_said = false
	else:
		var last := 0.0
		for u in sacs: if is_instance_valid(u): last = maxf(last, u.died)
		fade = war.clock - last
		if not _said:
			_said = true
			campaign.say("The leviathan is dying", 7.0)
	_place(dt)
	var p := campaign.player
	var sea := p.flight.water - (position.y if absf(position.y) < 1.0 else 0.0)
	_splash -= dt
	if _splash <= 0.0 and position.length() < 9000.0:
		_splash = 0.16
		for i in spine.size() - 1: # white water wherever it goes in or comes out
			var a := position + basis * spine[i]
			var b := position + basis * spine[i + 1]
			if (a.y > sea) != (b.y > sea):
				war.fx.boom("splash", a.lerp(b, (sea - a.y) / (b.y - a.y)), 2.6 if i > 3 else 4.0)
		if fade >= 0.0 and randf() < 0.45: war.fx.boom("air", position + basis * spine[randi() % spine.size()], randf_range(1.0, 2.2))
	if fade > DYING:
		dead = true
		return
	_breathe(dt)
	if p.flight.mode == Flight.Mode.WRECKED or p.rewinding > 0.0: return
	if touches(local(war.me()), 2.5): p.flight.wreck("Hit the leviathan")


## Fans of slow burning globes from its mouth. Easy to dodge if you keep moving.
func _breathe(dt: float) -> void:
	var p := campaign.player
	if fade >= 0.0 or (p.net and p.net.guest()): return
	_spit -= dt
	if _spit > 0.0: return
	var from := position + basis * path(along() + 8.0, campaign.frame.radius)
	var target := war.me()
	var speed := p.flight.vel
	var can := war.you_can_be_seen()
	if p.net and p.net.linked() and is_instance_valid(p.net.friend) and p.net.friend.alive and (not can or p.net.friend.pos.distance_to(from) < target.distance_to(from)):
		target = p.net.friend.pos
		speed = p.net.friend.vel
		can = true
	var far := from.distance_to(target)
	if not can or far > 1900.0 or from.y < 15.0:
		_spit = 0.5
		return
	var way := (target + speed * (far / 330.0) - from).normalized()
	for i in 5:
		var d := way.rotated(Vector3.UP, (i - 2) * 0.05).rotated(way.cross(Vector3.UP).normalized(), randf_range(-0.03, 0.03))
		war._fire(from, d * 330.0, Unit.Team.RAIDERS, 9.0, 0.0, 4.5)
	_burst += 1
	_spit = 0.45 if _burst % 4 != 0 else 4.0
