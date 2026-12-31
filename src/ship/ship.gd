class_name Ship
extends Node3D
## How the ship looks: folding wings, engines, wing vapour, and spray. Flying itself is in flight.gd.

const FOLD := deg_to_rad(42.0)

var flight: Flight
var model: Node3D
var _wings := []
var _gear := []
var _plumes: Array[MeshInstance3D] = []
var _glow: ShaderMaterial
var _heat := 1.0
var _light: OmniLight3D
var _gear_out := 0.0
var _trails := [[], []]
var _trail_mesh := ImmediateMesh.new()
var _vapour: Array[MeshInstance3D] = [] # over each wing in a hard pull
var _vapour_mat := ShaderMaterial.new()
var _vapour_now := 0.0
var _spray: GPUParticles3D
var _lamp: SpotLight3D
var _lamp_on := 0.0
var kit := Kit.new()
var _skins: Array = [] # [material, Hull or Accent]
var _tint := Color(1, 1, 1)
var _rainbow := false
var daylight := 1.0
var _smoke: GPUParticles3D
var _spray_mat: ParticleProcessMaterial


func _ready() -> void:
	model = (load("res://assets/ship/ship.glb") as PackedScene).instantiate()
	add_child(model)
	var hull_sh := load("res://src/ship/hull.gdshader")
	_glow = ShaderMaterial.new()
	_glow.shader = load("res://src/ship/nozzle.gdshader")
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var nm := String(m.name)
		if nm == "Probe" or nm.begins_with("WingRail") or nm.begins_with("TipLamp") or nm.begins_with("Collar") or nm.begins_with("Intake"): m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # too small to see
		var old := m.mesh.surface_get_material(0)
		var kind := old.resource_name if old else ""
		if kind in ["Hull", "Accent"]:
			var sm := ShaderMaterial.new()
			sm.shader = hull_sh
			sm.set_shader_parameter(&"part_offset", m.position)
			sm.set_shader_parameter(&"paint", Color(0.40, 0.42, 0.44))
			sm.set_shader_parameter(&"paint2", Color(0.27, 0.29, 0.315))
			sm.set_shader_parameter(&"matte", 1.0)
			if kind == "Accent":
				sm.set_shader_parameter(&"paint", Color(0.62, 0.16, 0.04))
				sm.set_shader_parameter(&"two_tone", 0.0)
			m.material_override = sm
			_skins.append([sm, kind])
		elif kind == "Glow":
			m.material_override = _glow
			var pl := MeshInstance3D.new()
			var cy := CylinderMesh.new()
			cy.top_radius = 0.30
			cy.bottom_radius = 0.05
			cy.height = 1.0
			cy.radial_segments = 20
			cy.cap_top = false
			cy.cap_bottom = false
			pl.mesh = cy
			pl.material_override = ShaderMaterial.new()
			pl.material_override.shader = load("res://src/ship/plume.gdshader")
			pl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			pl.set_meta(&"x", -1.42 if nm.ends_with("L") else 1.42)
			add_child(pl)
			_plumes.append(pl)
		if nm.begins_with("Wing") or nm.begins_with("Tip"):
			_wings.append([m, 1.0 if nm.ends_with("R") else -1.0])
		if nm.begins_with("Gear"):
			_gear.append([m, m.position])
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.6, 8.0)
	_light.light_color = Color(0.5, 0.75, 1.0)
	_light.omni_range = 14.0
	add_child(_light)
	_make_vapour()
	var tm := MeshInstance3D.new()
	tm.mesh = _trail_mesh
	tm.top_level = true
	tm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = load("res://src/war/ribbon.gdshader") # shows against the sky as well
	mat.render_priority = 10
	tm.material_override = mat
	tm.custom_aabb = AABB(Vector3(-900, -900, -900), Vector3(1800, 1800, 1800))
	add_child(tm)
	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(0, -0.5, -6.2)
	_lamp.rotation.x = deg_to_rad(-13.0)
	_lamp.light_color = Color(0.82, 0.95, 1.0)
	_lamp.spot_range = 150.0
	_lamp.spot_angle = 33.0
	_lamp.spot_attenuation = 0.7
	_lamp.visible = false
	add_child(_lamp)
	kit.ship = self
	add_child(kit)
	wear()
	_make_spray()
	_smoke = Wreck.puffs(60, 1.3, [[0.0, Color(1.0, 0.5, 0.2, 0.8)], [0.15, Color(0.06, 0.05, 0.05, 0.75)], [1.0, Color(0.2, 0.2, 0.2, 0)]], 0.0, 0.7, 5.0, Vector2(0, 2), 180.0, Vector3(0, 2, 0), false)
	_smoke.emitting = false
	add_child(_smoke)


var _shape := ""

## Puts on the plane, paint and engine colour you chose in a shop.
func wear() -> void:
	if _shape != Hangar.now():
		_shape = Hangar.now()
		Hangar.dress(model, _shape)
	var p := Style.worn()
	for s: Array in _skins:
		var m: ShaderMaterial = s[0]
		m.set_shader_parameter(&"pattern", p.get("pattern", 0))
		if p.is_empty(): continue
		var c: Array = p.colours
		if s[1] == "Accent": c = [c[1], c[1], c[1]]
		for i in 3: m.set_shader_parameter(["c1", "c2", "c3"][i], Color(String(c[i])))
		m.set_shader_parameter(&"finish", p.finish)
	var g := int(Galaxy.look.get("glow", -1))
	_rainbow = g >= 0 and Style.GLOWS[g][1] == ""
	_shine(Color(0.12, 0.35, 1.0) if g < 0 or _rainbow else Color(String(Style.GLOWS[g][1])))
	_tint = Color.WHITE if g < 0 else _tint


func _shine(c: Color) -> void:
	for pl in _plumes: pl.material_override.set_shader_parameter(&"tint", Vector3(c.r, c.g, c.b))
	_light.light_color = c.lerp(Color.WHITE, 0.25)
	_tint = c.lerp(Color.WHITE, 0.45)


func _make_spray() -> void:
	_spray = GPUParticles3D.new()
	_spray.top_level = true
	_spray.amount = 1400
	_spray.lifetime = 0.6
	_spray.local_coords = false
	_spray.emitting = false
	_spray.visibility_aabb = AABB(Vector3(-400, -60, -400), Vector3(800, 160, 800))
	_spray_mat = ParticleProcessMaterial.new()
	_spray_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	_spray_mat.emission_box_extents = Vector3(3.5, 0.3, 7.0)
	_spray_mat.gravity = Vector3(0, -14, 0)
	_spray_mat.spread = 9.0
	_spray_mat.scale_min = 0.15
	_spray_mat.scale_max = 0.6
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 3.0))
	var gt := CurveTexture.new()
	gt.curve = grow
	_spray_mat.scale_curve = gt
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.3))
	fade.set_color(1, Color(1, 1, 1, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	_spray_mat.color_ramp = ft
	_spray.process_material = _spray_mat
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var sm := StandardMaterial3D.new()
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.vertex_color_use_as_albedo = true
	sm.render_priority = 10 # after the sea, which would paint over it
	sm.roughness = 1.0
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	var gt2 := GradientTexture2D.new()
	gt2.gradient = g
	gt2.fill = GradientTexture2D.FILL_RADIAL
	gt2.fill_from = Vector2(0.5, 0.5)
	gt2.fill_to = Vector2(0.5, 0.02)
	gt2.width = 64
	gt2.height = 64
	sm.albedo_texture = gt2
	q.material = sm
	_spray.draw_pass_1 = q
	add_child(_spray)


func lose_wing(side: float) -> void:
	for w in _wings:
		if w[1] == side:
			(w[0] as Node3D).visible = false
	_smoke.position = Vector3(side * 1.9, 0.1, 0.6)
	_smoke.emitting = true


func whole() -> void:
	for w in _wings:
		(w[0] as Node3D).visible = true
	_smoke.emitting = false
	for t: Array in _trails:
		t.clear()


func update(dt: float) -> void:
	basis = flight.basis
	position = Vector3(0, flight.altitude, 0)
	for w in _wings:
		(w[0] as Node3D).rotation.y = -w[1] * flight.sweep * FOLD
	_gear_out = move_toward(_gear_out, 1.0 if flight.gear_down else 0.0, dt * 1.1)
	for g in _gear:
		(g[0] as Node3D).position = g[1] + Vector3.UP * (1.0 - _gear_out) * 0.75
		(g[0] as Node3D).visible = _gear_out > 0.02
	var power := 1.0 if flight.boosting or flight.slinging > 0.0 else maxf(0.6 * flight.warp, 0.03 + 0.42 * flight.throttle * flight.throttle)
	_heat = lerpf(_heat, 0.4 + power * 9.0, 1.0 - exp(-9.0 * dt))
	_glow.set_shader_parameter(&"heat", _heat)
	_light.light_energy = _heat * 0.5
	if _rainbow: _shine(Color.from_hsv(fmod(Time.get_ticks_msec() / 2500.0, 1.0), 0.9, 1.0))
	for pl in _plumes:
		var length := lerpf(pl.scale.y, 0.5 + power * 6.5, 1.0 - exp(-10.0 * dt))
		pl.transform = Transform3D(Basis(Vector3.RIGHT, -PI / 2.0) * Basis.from_scale(Vector3(1, length, 1)), Vector3(pl.get_meta(&"x"), 0.02, 6.5 + length * 0.5))
		(pl.material_override as ShaderMaterial).set_shader_parameter(&"power", power)
	# headlights come on by themselves under water
	_lamp_on = move_toward(_lamp_on, 1.0 if flight.mode == Flight.Mode.WATER else 0.0, dt * 1.5)
	_lamp.visible = _lamp_on > 0.01
	_lamp.light_energy = 60.0 * _lamp_on
	var at := to_global(_lamp.position)
	var way := -_lamp.global_basis.z
	TidewaterUnderwaterEffect.publish({"lamp_pos": Vector4(at.x, at.y, at.z, _lamp_on * 20.0), "lamp_dir": Vector4(way.x, way.y, way.z, cos(deg_to_rad(33.0)))})
	kit.update(dt)
	_update_trails(dt)
	_update_vapour(dt)
	_update_spray()


func _make_vapour() -> void:
	_vapour_mat.shader = load("res://src/ship/vapour.gdshader")
	_vapour_mat.render_priority = 9
	for side: float in [-1.0, 1.0]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for layer in 6:
			for i in 6:
				for j in 8:
					for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var u := (i + q.x) / 6.0
						var v := (j + q.y) / 8.0
						st.set_uv(Vector2(u, v))
						st.set_uv2(Vector2(layer / 5.0, 0.0))
						st.set_normal(Vector3.UP)
						st.add_vertex(Vector3(side * u * 4.6, 0.05 + layer * 0.07 + sin(v * PI) * (0.18 + 0.085 * layer) * (1.0 - u * 0.6), -1.6 * (1.0 - u) + 0.9 * u + v * (4.4 - u * 0.8) + layer * 0.06))
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = _vapour_mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = Vector3(side * 1.75, 0.14, 0.9)
		m.visible = false
		add_child(m)
		_vapour.append(m)


func _update_vapour(dt: float) -> void:
	var want := clampf((absf(flight.g_load) - 5.0) / 7.0, 0.0, 1.0) * clampf(flight.vel.length() / 110.0 - 0.6, 0.0, 1.0)
	if flight.mode != Flight.Mode.FLY or flight.altitude > 14000.0: want = 0.0
	_vapour_now = lerpf(_vapour_now, want, 1.0 - exp(-(9.0 if want > _vapour_now else 5.0) * dt))
	_vapour_mat.set_shader_parameter(&"amount", _vapour_now)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_vapour[i].visible = _vapour_now > 0.03 and flight.lost_wing != side
		_vapour[i].rotation.y = -side * flight.sweep * FOLD


func _update_trails(dt: float) -> void:
	# the ship stays put and the world slides past, so old points slide back
	var slide := Vector3(flight.vel.x, 0, flight.vel.z) * dt
	var strength := clampf((flight.g_load - 2.2) / 3.0, 0.0, 1.0) * clampf(flight.vel.length() / 120.0 - 0.4, 0.0, 1.0)
	if absf(flight.omega.z) > 2.6:
		strength = maxf(strength, 0.8)
	if flight.altitude > 14000.0 or flight.mode != Flight.Mode.FLY:
		strength = 0.0
	if flight.lost_wing != 0.0: strength = 0.0
	_trail_mesh.clear_surfaces()
	var eye := get_viewport().get_camera_3d().global_position if get_viewport() and get_viewport().get_camera_3d() else Vector3.ZERO
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var tip := Vector3(side * 1.75, 0.14, 0.9) + Basis(Vector3.UP, -side * flight.sweep * FOLD) * Vector3(side * 4.85 * Hangar.span(_shape), 0.1, 1.5)
		var tr: Array = _trails[i]
		for pt in tr:
			pt[0] -= slide
			pt[1] -= dt * 1.1
		while not tr.is_empty() and (tr[0][1] <= 0.0 or tr.size() > 110):
			tr.pop_front()
		tr.append([to_global(tip), 1.0, strength])
		if tr.size() < 3:
			continue
		_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in tr.size():
			var pt: Array = tr[k]
			var a: float = maxf(pt[1], 0.0) * pt[2] * 0.5 * daylight
			var wdt: float = 0.04 + (1.0 - pt[1]) * 0.30
			var from: Vector3 = tr[maxi(k - 1, 0)][0]
			var side_ := (tr[mini(k + 1, tr.size() - 1)][0] - from as Vector3).cross(pt[0] - eye).normalized() * wdt * 1.6
			for e: float in [0.0, 1.0]:
				_trail_mesh.surface_set_color(Color(_tint, minf(a * 1.1, 0.5) * smoothstep(0.0, 0.05, 1.0 - float(pt[1]))))
				_trail_mesh.surface_set_uv(Vector2(k * 1.5, e))
				_trail_mesh.surface_set_uv2(Vector2.ZERO)
				_trail_mesh.surface_add_vertex(pt[0] + side_ * (1.0 - e * 2.0))
		_trail_mesh.surface_end()


func _update_spray() -> void:
	var h := flight.altitude - flight.water
	var speed := flight.vel.length()
	var over_sea := flight.ground < flight.water - 1.0
	var k := clampf(1.0 - h / 16.0, 0.0, 1.0) * clampf(speed / 90.0 - 0.3, 0.0, 1.0)
	_spray.emitting = over_sea and k > 0.02 and h > -4.0
	if _spray.emitting:
		_spray.amount_ratio = clampf(k * 1.3, 0.1, 1.0)
		_spray.position = Vector3(0, flight.water + 0.2, 0) - flight.vel.normalized().slide(Vector3.UP) * -9.0
		_spray.rotation.y = atan2(-flight.vel.x, -flight.vel.z)
		# particles are born standing on the sea, which is moving back past the ship
		var v := Vector3(-flight.vel.x * 0.55, 4.0 + k * 9.0, -flight.vel.z * 0.55) # dragged along by the air behind the ship
		_spray_mat.direction = v.normalized()
		_spray_mat.initial_velocity_min = v.length() * 0.85
		_spray_mat.initial_velocity_max = v.length() * 1.05
