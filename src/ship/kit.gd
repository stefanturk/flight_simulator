class_name Kit
extends Node3D
## What you bought in towns, bolted to the plane where you can see it: gun turret, steering vanes, armour, field emitters.

const GUN := 0.75 # size of the turret

var ship: Ship
var turret := Node3D.new()
var bubble := MeshInstance3D.new()
var _skin := ShaderMaterial.new()
var _parts := {} # upgrade -> [what appears with each level]
var _hit := 0.0
var fired := 0.0 # the turret has just shot: its barrels glow red
var _hot := StandardMaterial3D.new()
var _spark := OmniLight3D.new()
var _way := Vector3.UP

const SHADER := "shader_type spatial;
render_mode unshaded, blend_add, cull_back, shadows_disabled;
uniform float hit = 0.0; uniform float bright = 0.25; uniform vec3 way = vec3(0.0, 1.0, 0.0); varying vec3 at;
void vertex(){ at = normalize(VERTEX); }
void fragment(){
	float rim = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.5);
	float near = max(dot(at, way), 0.0);
	vec2 g = vec2(atan(at.x, at.z) * 7.0, asin(clamp(at.y, -1.0, 1.0)) * 7.0), s = vec2(1.0, 1.732);
	vec2 a = mod(g, s) - s * 0.5, b = mod(g + s * 0.5, s) - s * 0.5, h = abs(dot(a, a) < dot(b, b) ? a : b); // six-sided cells
	float cell = smoothstep(0.43, 0.49, max(h.x, dot(h, vec2(0.5, 0.866))));
	float ring = smoothstep(0.16, 0.0, abs(acos(clamp(dot(at, way), -1.0, 1.0)) - (1.0 - hit) * 2.6));
	ALBEDO = vec3(0.25, 0.65, 1.6) * bright * hit * (rim * 0.16 + near * near * near * (0.03 + cell * 0.8) + ring * (0.05 + cell * 0.45));
}"


func _ready() -> void:
	var grey := _paint(Color(0.24, 0.255, 0.27), 0.6, 0.3)
	var dark := _paint(Color(0.07, 0.075, 0.08), 0.45, 0.7)
	var cyan := StandardMaterial3D.new()
	cyan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cyan.albedo_color = Color(0.10, 0.34, 0.62)
	# a gun turret on the back, tall enough to see from behind; each level brings more barrels
	var steel := _paint(Color(0.25, 0.265, 0.28), 0.5, 0.45)
	var ring := CylinderMesh.new()
	ring.top_radius = 0.66 * GUN
	ring.bottom_radius = 0.80 * GUN
	ring.height = 0.34 * GUN
	var foot := _put(self, ring, dark, Vector3(0, 0.75 + 0.17 * GUN, 1.3))
	add_child(turret)
	turret.position = Vector3(0, 0.75 + 0.47 * GUN, 1.3)
	var gun := Node3D.new() # the turret itself turns, so the size sits one step further in
	gun.scale = Vector3.ONE * GUN
	turret.add_child(gun)
	var ball := SphereMesh.new()
	ball.radius = 0.60
	ball.height = 0.98
	_put(gun, ball, steel, Vector3.ZERO)
	var eye := SphereMesh.new()
	eye.radius = 0.12
	eye.height = 0.24
	_put(gun, eye, cyan, Vector3(0, 0.30, -0.44))
	var guns := []
	_hot.albedo_color = Color(0.13, 0.13, 0.14)
	_hot.metallic = 0.5
	_hot.roughness = 0.45
	_hot.emission_enabled = true
	_hot.emission = Color(1.0, 0.06, 0.02)
	_hot.emission_energy_multiplier = 0.0
	_spark.light_color = Color(1.0, 0.15, 0.06)
	_spark.omni_range = 9.0
	_spark.light_energy = 0.0
	_spark.position = Vector3(0, 0.1, -2.3)
	gun.add_child(_spark)
	for level in 3:
		var set_ := []
		for x: float in [-1.0, 1.0]:
			var at := Vector3(x * [0.24, 0.50, 0.50][level], [0.06, 0.20, -0.10][level], -1.05)
			var tube := CylinderMesh.new()
			tube.top_radius = 0.055
			tube.bottom_radius = 0.085
			tube.height = 1.9
			set_.append(_put(gun, tube, _hot, at, Vector3(-PI / 2.0, 0, 0)))
			var tip := CylinderMesh.new()
			tip.top_radius = 0.095
			tip.bottom_radius = 0.095
			tip.height = 0.26
			set_.append(_put(gun, tip, _hot, at + Vector3(0, 0, -0.95), Vector3(-PI / 2.0, 0, 0)))
		guns.append(set_)
	_parts["gunner"] = [[turret, foot] + guns[0], guns[1], guns[2]]
	# steering vanes beside the nose
	var vanes := []
	for i in 3:
		var pair := []
		for s: float in [-1.0, 1.0]:
			var fin := PrismMesh.new()
			fin.left_to_right = 1.0 if s < 0.0 else 0.0
			fin.size = Vector3(1.25 - i * 0.2, 0.95 - i * 0.15, 0.06)
			pair.append(_put(self, fin, grey, Vector3(s * (1.35 - i * 0.05), 0.12 + (i % 2) * 0.24, -3.9 + i * 1.35), Vector3(-PI / 2.0, 0, 0)))
		vanes.append(pair)
	_parts["nimble"] = vanes
	# plates along the flanks and back
	var plates := []
	for i in 4:
		var pair := []
		for s: float in [-1.0, 1.0]:
			var slab := BoxMesh.new()
			slab.size = Vector3(0.07, 0.42, 1.25)
			pair.append(_put(self, slab, dark, Vector3(s * (1.02 if i < 1 else 1.42), 0.22, -2.6 + i * 1.42), Vector3(0, 0, s * 0.5)))
		plates.append(pair)
	_parts["armour"] = plates
	# glowing emitters for the force field
	var lamps := []
	for i in 3:
		var pair := []
		for s: float in [-1.0, 1.0]:
			var bulb := CapsuleMesh.new()
			bulb.radius = 0.07
			bulb.height = 0.55
			pair.append(_put(self, bulb, cyan, Vector3(s * 0.62, 0.62, -0.4 + i * 1.5), Vector3(PI / 2.0, 0, 0)))
		lamps.append(pair)
	_parts["shield"] = lamps
	var round_ := SphereMesh.new()
	round_.radius = 1.0
	round_.height = 2.0
	bubble.mesh = round_
	bubble.scale = Vector3(8.2, 3.6, 9.4)
	var sh := Shader.new()
	sh.code = SHADER
	_skin.shader = sh
	_skin.render_priority = 12
	bubble.material_override = _skin
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bubble.visible = false
	add_child(bubble)
	fit()


func _paint(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _put(to: Node3D, mesh: Mesh, m: Material, at: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = at
	n.rotation = turn
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	to.add_child(n)
	return n


func fit() -> void:
	for k: String in _parts:
		var has := int(Galaxy.upgrades.get(k, 0))
		for i in (_parts[k] as Array).size():
			for n: Node3D in _parts[k][i]: n.visible = i < has


## The field takes a hit from this side (world direction).
func flash(from: Vector3) -> void:
	_hit = 1.0
	_way = (ship.basis.transposed() * from).normalized()
	_skin.set_shader_parameter(&"way", (_way / bubble.scale).normalized())


func update(dt: float) -> void:
	_hit = maxf(_hit - dt * 2.4, 0.0)
	fired = maxf(fired - dt * 7.0, 0.0)
	_hot.emission_energy_multiplier = fired * 9.0
	_spark.light_energy = fired * 5.0
	bubble.visible = _hit > 0.0
	_skin.set_shader_parameter(&"hit", _hit)
	_skin.set_shader_parameter(&"bright", lerpf(0.035, 0.42, ship.daylight))
