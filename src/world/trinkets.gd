class_name Trinkets
extends Node3D
## What the illegal goods look like: things stuck to the plane, sparks, plasma, and whatever comes out of the pod.

const HATCH := 1200.0 # seconds of flying

var player: Player
var _worn := {} # good -> node on the plane
var _pops: Array[CPUParticles3D] = []
var _wake: CPUParticles3D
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
		bit.size = Vector2(1.6, 0.16)
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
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
		g.colors = PackedColorArray([Color(0.6, 1.6, 4.0), Color(1.5, 2.6, 4.0), Color(0.3, 0.9, 3.6), Color(2.6, 3.2, 4.0), Color(0.5, 0.6, 3.8)])
		c.color_initial_ramp = g
		c.visibility_aabb = AABB(Vector3.ONE * -120.0, Vector3.ONE * 240.0)
		add_child(c)
		_pops.append(c)


func sparks(at: Vector3) -> void:
	var c: CPUParticles3D = _pops.pop_front()
	_pops.append(c)
	c.position = at
	c.restart()


## Somebody was shot down by you.
func fell(at: Vector3) -> void:
	if Goods.has("ions"): sparks(at)
	if Goods.has("horn"): player.war.fx.heard.append(["horn", player.war.me() + Vector3(0, 2, -8), 0.9])


func _mat(c: Color, rough := 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m


func _glow(n: MeshInstance3D, c: Color) -> void:
	var m := n.material_override as StandardMaterial3D
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c * 4.0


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
		"idol": # a small stone figure with lit eyes
			n.position = Vector3(0, 0.55, -3.3)
			n.scale = Vector3.ONE * 0.62
			var stone := Color(0.10, 0.11, 0.12)
			_put(n, Smugglers._rod(0.42, 1.0, 0.7), stone, Vector3(0, 0.4, 0))
			_put(n, Smugglers._rod(0.30, 0.9, 1.35), stone, Vector3(0, 1.3, 0))
			_put(n, ball, stone, Vector3(0, 1.8, 0), Vector3(0.42, 0.22, 0.36))
			for s: float in [-1.0, 1.0]:
				_glow(_put(n, ball, stone, Vector3(s * 0.15, 1.42, -0.33), Vector3(0.09, 0.05, 0.05)), Color(0.4, 1.0, 0.8))
				_put(n, Smugglers._rod(0.09, 0.9), stone, Vector3(s * 0.44, 0.7, -0.1), Vector3.ONE, Vector3(0.35, 0, 0))
		"mask": # a black plate over the nose with one red eye
			n.position = Vector3(0, -0.05, -6.7)
			_put(n, ball, Color(0.012, 0.012, 0.015), Vector3.ZERO, Vector3(0.62, 0.55, 0.9))
			_glow(_put(n, ball, Color.RED, Vector3(0, 0.12, -0.80), Vector3(0.34, 0.06, 0.12)), Color(1.0, 0.08, 0.03))
	player.ship.add_child(n)
	return n


func _make_pip() -> void:
	pip = Node3D.new()
	add_child(pip)
	var ball := Smugglers._ball()
	var shell := Color(0.09, 0.10, 0.12)
	_put(pip, ball, shell, Vector3.ZERO, Vector3(0.75, 0.75, 1.0))
	_glow(_put(pip, ball, shell, Vector3(0, 0, -0.72), Vector3.ONE * 0.36), Color(0.35, 1.0, 0.85)) # its eye
	for s: float in [-1.0, 1.0]:
		var w := Node3D.new()
		pip.add_child(w)
		_put(w, ball, shell, Vector3(s * 1.15, 0, 0.25), Vector3(0.75, 0.05, 0.32))
		_glow(_put(w, ball, shell, Vector3(s * 1.8, 0, 0.35), Vector3(0.10, 0.06, 0.22)), Color(0.35, 1.0, 0.85))
		_wings.append(w)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.95
	ring.outer_radius = 1.06
	_glow(_put(pip, ring, shell, Vector3.ZERO, Vector3.ONE, Vector3(PI * 0.5, 0, 0)), Color(0.12, 0.5, 0.45))


func update(dt: float) -> void:
	_t += dt
	for c in _pops: c.position -= player.war.slid
	for g: String in ["idol", "mask"]:
		if Goods.has(g) and not _worn.has(g): _worn[g] = _dress(g)
		if not Goods.has(g) and _worn.has(g):
			(_worn[g] as Node3D).queue_free()
			_worn.erase(g)
	var flying := player.flight.mode in [Flight.Mode.FLY, Flight.Mode.WATER]
	if Goods.has("wake") and _wake == null: _make_wake()
	if _wake:
		_wake.position = player.war.me() + player.flight.basis * Vector3(0, 0, 9.0)
		_wake.emitting = Goods.has("wake") and player.flight.mode == Flight.Mode.FLY and player.rewinding <= 0.0
		_wake.initial_velocity_min = player.flight.vel.length() * 0.85
		_wake.initial_velocity_max = player.flight.vel.length()
		_wake.direction = -player.flight.vel.normalized() if player.flight.vel.length() > 1.0 else Vector3.BACK
	if not Goods.has("pod"):
		if pip: pip.visible = false
		return
	if Galaxy.played - Galaxy.egg < HATCH: return
	if pip == null: _make_pip()
	if not _hatch_said and not Galaxy.look.has("pip") and flying and player.campaign and player.campaign.said_for <= 0.0:
		_hatch_said = true
		Galaxy.look.pip = 1
		player.campaign.say("The pod is open.   Something small and very old looks at you, and decides to stay", 11.0)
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
	for i in 2: _wings[i].rotation.z = (1.0 if i else -1.0) * sin(_t * 1.7) * 0.35
	_chirp -= dt
	if _chirp < 0.0:
		_chirp = randf_range(18.0, 50.0)
		player.war.fx.heard.append(["saucer", pip.position, 0.25])


func _make_wake() -> void:
	_wake = CPUParticles3D.new()
	_wake.amount = 70
	_wake.lifetime = 1.6
	_wake.local_coords = true
	_wake.spread = 5.0
	_wake.gravity = Vector3(0, 3.0, 0)
	_wake.scale_amount_min = 0.3
	_wake.scale_amount_max = 1.2
	_wake.visibility_aabb = AABB(Vector3.ONE * -600.0, Vector3.ONE * 1200.0)
	var b := SphereMesh.new()
	b.radius = 0.55
	b.height = 1.1
	b.radial_segments = 12
	b.rings = 7
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
void fragment() { // beads of plasma, brightest at the rim
	float rim = 1.0 - abs(dot(NORMAL, VIEW));
	if (0.25 + rim < fract(52.98 * fract(dot(FRAGCOORD.xy, vec2(0.0671, 0.00584)))) ) discard;
	ALBEDO = vec3(0.0);
	EMISSION = mix(vec3(0.35, 0.10, 1.0), vec3(0.3, 0.9, 1.0), rim) * (0.5 + 2.0 * rim);
}"""
	b.material = m
	_wake.mesh = b
	_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_wake)
