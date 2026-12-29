class_name Trinkets
extends Node3D
## What the illegal goods look like: things stuck to the plane, confetti, bubbles, and whatever comes out of the egg.

const HATCH := 1200.0 # seconds of flying

var player: Player
var _worn := {} # good -> node on the plane
var _pops: Array[CPUParticles3D] = []
var _bubbles: CPUParticles3D
var pip: Node3D = null
var _pip_at := Vector3(6, 3, 8)
var _pip_v := Vector3.ZERO
var _wings: Array[Node3D] = []
var _t := 0.0
var _chirp := 12.0
var _hatch_said := false


func setup(p: Player) -> void:
	player = p
	for i in 4:
		var c := CPUParticles3D.new()
		c.emitting = false
		c.one_shot = true
		c.explosiveness = 0.95
		c.amount = 90
		c.lifetime = 3.2
		c.local_coords = true
		var bit := QuadMesh.new()
		bit.size = Vector2(0.9, 0.55)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 0.5
		bit.material = m
		c.mesh = bit
		c.direction = Vector3.UP
		c.spread = 180.0
		c.gravity = Vector3(0, -7.0, 0)
		c.initial_velocity_min = 12.0
		c.initial_velocity_max = 46.0
		c.damping_min = 8.0
		c.damping_max = 16.0
		c.angular_velocity_min = -400.0
		c.angular_velocity_max = 400.0
		c.angle_max = 360.0
		c.particle_flag_rotate_y = true
		var g := Gradient.new()
		g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
		g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
		g.colors = PackedColorArray([Color(1, 0.15, 0.3), Color(1, 0.75, 0.05), Color(0.1, 0.75, 0.35), Color(0.1, 0.45, 1.0), Color(0.85, 0.2, 0.95)])
		c.color_initial_ramp = g
		c.visibility_aabb = AABB(Vector3.ONE * -120.0, Vector3.ONE * 240.0)
		add_child(c)
		_pops.append(c)


func confetti(at: Vector3) -> void:
	var c: CPUParticles3D = _pops.pop_front()
	_pops.append(c)
	c.position = at
	c.restart()


## Somebody was shot down by you.
func fell(at: Vector3) -> void:
	if Goods.has("glitter"): confetti(at)
	if Goods.has("chicken"): player.war.fx.heard.append(["quack", player.war.me() + Vector3(0, 2, -8), 0.9])


func _mat(c: Color, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _put(to: Node3D, mesh: Mesh, c: Color, at: Vector3, size := Vector3.ONE, turn := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = _mat(c)
	n.position = at
	n.scale = size
	n.rotation = turn
	to.add_child(n)
	return n


func _dress(what: String) -> Node3D:
	var n := Node3D.new()
	var ball := Smugglers._ball()
	match what:
		"gnome":
			n.position = Vector3(0, 0.62, -3.3)
			n.rotation.y = PI # faces the pilot. It watches
			n.scale = Vector3.ONE * 0.62
			_put(n, ball, Color(0.05, 0.16, 0.50), Vector3(0, 0.45, 0), Vector3(0.42, 0.5, 0.36))
			_put(n, ball, Color(0.85, 0.52, 0.38), Vector3(0, 1.08, -0.05), Vector3.ONE * 0.27)
			_put(n, ball, Color(0.85, 0.42, 0.30), Vector3(0, 1.08, -0.33), Vector3.ONE * 0.09)
			_put(n, ball, Color(0.88, 0.87, 0.82), Vector3(0, 0.82, -0.2), Vector3(0.27, 0.36, 0.16))
			_put(n, Smugglers._rod(0.33, 0.95, 0.03), Color(0.75, 0.04, 0.03), Vector3(0, 1.66, 0.04), Vector3.ONE, Vector3(0.14, 0, 0))
			for s: float in [-1.0, 1.0]:
				_put(n, ball, Color(0.01, 0.01, 0.01), Vector3(s * 0.1, 1.15, -0.29), Vector3.ONE * 0.04)
				_put(n, ball, Color(0.10, 0.06, 0.03), Vector3(s * 0.2, 0.02, -0.14), Vector3(0.17, 0.13, 0.28))
		"moustache":
			n.position = Vector3(0, -0.28, -7.0)
			for s: float in [-1.0, 1.0]:
				for i in 7:
					var k := i / 6.0
					_put(n, ball, Color(0.05, 0.028, 0.015), Vector3(s * (0.16 + k * 1.5), -0.16 * sin(k * PI) + 0.42 * k * k, 0.1 + k * 0.35), Vector3.ONE * lerpf(0.30, 0.06, k * k))
	player.ship.add_child(n)
	return n


func _make_pip() -> void:
	pip = Node3D.new()
	add_child(pip)
	var ball := Smugglers._ball()
	var fluff := Color(0.35, 0.75, 0.95)
	_put(pip, ball, fluff, Vector3.ZERO, Vector3(1.1, 1.0, 1.15))
	_put(pip, ball, Color(0.95, 0.90, 0.75), Vector3(0, -0.25, -0.35), Vector3(0.8, 0.75, 0.85))
	_put(pip, Smugglers._rod(0.24, 0.6, 0.05), Color(1.0, 0.5, 0.05), Vector3(0, 0.05, -1.3), Vector3.ONE, Vector3(-PI * 0.5, 0, 0))
	for s: float in [-1.0, 1.0]:
		_put(pip, ball, Color(0.95, 0.95, 0.95), Vector3(s * 0.42, 0.42, -0.82), Vector3.ONE * 0.32)
		_put(pip, ball, Color(0.01, 0.01, 0.01), Vector3(s * 0.45, 0.45, -1.05), Vector3.ONE * 0.17)
		var w := Node3D.new()
		w.position = Vector3(s * 0.9, 0.15, 0.1)
		pip.add_child(w)
		_put(w, ball, fluff.darkened(0.25), Vector3(s * 0.65, 0, 0.1), Vector3(0.85, 0.10, 0.5))
		_wings.append(w)
	for i in 3: _put(pip, ball, Color(1.0, 0.75, 0.2), Vector3((i - 1) * 0.16, 1.15 - absf(i - 1) * 0.1, 0.0), Vector3(0.07, 0.35, 0.07), Vector3(0.2, 0, -(i - 1) * 0.5))
	# goggles, because somebody has to be careful
	_put(pip, Smugglers._rod(1.0, 0.16), Color(0.12, 0.07, 0.04), Vector3(0, 0.42, 0.02), Vector3(0.98, 1.0, 1.02), Vector3(0.1, 0, 0))


func update(dt: float) -> void:
	_t += dt
	for c in _pops: c.position -= player.war.slid
	for g: String in ["gnome", "moustache"]:
		if Goods.has(g) and not _worn.has(g): _worn[g] = _dress(g)
		if not Goods.has(g) and _worn.has(g):
			(_worn[g] as Node3D).queue_free()
			_worn.erase(g)
	var flying := player.flight.mode in [Flight.Mode.FLY, Flight.Mode.WATER]
	if Goods.has("bubbles") and _bubbles == null: _make_bubbles()
	if _bubbles:
		_bubbles.position = player.war.me() + player.flight.basis * Vector3(0, 0, 9.0)
		_bubbles.emitting = Goods.has("bubbles") and player.flight.mode == Flight.Mode.FLY and player.rewinding <= 0.0
		_bubbles.initial_velocity_min = player.flight.vel.length() * 0.85
		_bubbles.initial_velocity_max = player.flight.vel.length()
		_bubbles.direction = -player.flight.vel.normalized() if player.flight.vel.length() > 1.0 else Vector3.BACK
	if not Goods.has("egg"):
		if pip: pip.visible = false
		return
	if Galaxy.played - Galaxy.egg < HATCH: return
	if pip == null: _make_pip()
	if not _hatch_said and not Galaxy.look.has("pip") and flying and player.campaign and player.campaign.said_for <= 0.0:
		_hatch_said = true
		Galaxy.look.pip = 1
		player.campaign.say("Crack!   The egg hatched.  It looks at you, then at the plane, and decides that you are its mother", 11.0)
		player.sound.chime(9)
		Galaxy.save()
	_fly_pip(dt)


func _fly_pip(dt: float) -> void:
	var f := player.flight
	pip.visible = f.mode != Flight.Mode.WRECKED
	var want := Vector3(7.5 + sin(_t * 0.7) * 3.0, 2.5 + sin(_t * 1.3) * 1.2, 1.0 + sin(_t * 0.45) * 5.0)
	if f.mode == Flight.Mode.LANDED: want = Vector3(sin(_t * 0.5) * 6.0, 2.6 + absf(sin(_t * 2.0)), -5.0 + cos(_t * 0.5) * 4.0)
	var pull := (want - _pip_at) * 9.0 - _pip_v * 3.2 - f.omega.cross(want) * 4.0
	_pip_v += pull * dt
	_pip_at += _pip_v * dt
	pip.transform = Transform3D(f.basis.orthonormalized() * Basis.from_euler(Vector3(-_pip_v.y * 0.03, sin(_t * 0.6) * 0.35, -_pip_v.x * 0.05)), player.war.me() + f.basis * _pip_at)
	for i in 2: _wings[i].rotation.z = (1.0 if i else -1.0) * sin(_t * 26.0) * 0.7
	_chirp -= dt
	if _chirp < 0.0:
		_chirp = randf_range(18.0, 50.0)
		player.war.fx.heard.append(["quack", pip.position, 0.3])


func _make_bubbles() -> void:
	_bubbles = CPUParticles3D.new()
	_bubbles.amount = 70
	_bubbles.lifetime = 1.6
	_bubbles.local_coords = true
	_bubbles.spread = 5.0
	_bubbles.gravity = Vector3(0, 3.0, 0)
	_bubbles.scale_amount_min = 0.3
	_bubbles.scale_amount_max = 1.2
	_bubbles.visibility_aabb = AABB(Vector3.ONE * -600.0, Vector3.ONE * 1200.0)
	var b := SphereMesh.new()
	b.radius = 0.55
	b.height = 1.1
	b.radial_segments = 12
	b.rings = 7
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
void fragment() { // only the rim of a bubble shows; dithered, because the air is drawn over anything see-through
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	if (rim * rim < fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584)))) ) discard;
	ALBEDO = 0.5 + 0.5 * cos(6.283 * (rim * 1.5 + vec3(0.0, 0.33, 0.67)));
	ROUGHNESS = 0.05;
	EMISSION = ALBEDO * 0.15;
}"""
	b.material = m
	_bubbles.mesh = b
	_bubbles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bubbles)
