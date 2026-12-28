class_name Wreck
extends Node3D
## The ship coming apart: its real parts (the body torn in three), each flying, burning, bouncing,
## and sinking on its own, with a fireball, flash, and smoke.

class Piece:
	var node: Node3D
	var vel: Vector3
	var spin: Vector3
	var size := 1.0
	var floor_y := -1e9
	var wet := false
	var still := false
	var trail: Fx.Trail

var pieces: Array[Piece] = []
var water := 0.0
var smoke: Fx
var age := 0.0
var _flash: OmniLight3D
static var _soft: GradientTexture2D

const GROUPS := {"Wing": "wing", "Tip": "wing", "Glove": "glove", "Gun": "glove", "Nacelle": "engine", "Intake": "engine", "Nozzle": "engine", "Glow": "engine", "Fin": "fin", "FinTip": "fin", "Stab": "stab", "Gear": "gear", "Canopy": "canopy", "Spine": "body2", "Chin": "body0"}


## Breaks the ship. only = -1 or 1 tears off just that wing.
static func from_ship(ship: Ship, vel: Vector3, spin: Vector3, ground: float, water_y: float, only := 0.0) -> Wreck:
	var w := Wreck.new()
	w.water = water_y
	var groups := {}
	for m: MeshInstance3D in ship.model.find_children("*", "MeshInstance3D", true, false):
		if not m.visible:
			continue
		var nm := String(m.name)
		var side := "L" if nm.ends_with("L") else ("R" if nm.ends_with("R") else "")
		var kind := nm.trim_suffix(side) if side != "" else nm
		if nm == "Body":
			if only == 0.0:
				var cuts := _tear_body(m.mesh)
				for i in cuts.size():
					groups.get_or_add("body%d" % i, []).append([m, cuts[i]])
			continue
		var g: String = GROUPS.get(kind, "")
		if g == "": # smaller parts go with the big one they are named after
			g = "body1"
			for part: String in GROUPS: if kind.begins_with(part): g = GROUPS[part]
		var key := g + side
		if only != 0.0 and key != "wing" + ("L" if only < 0.0 else "R"):
			continue
		groups.get_or_add(key, []).append([m, m.mesh])
	var burnt := StandardMaterial3D.new()
	burnt.albedo_color = Color(0.03, 0.027, 0.025)
	burnt.roughness = 0.95
	burnt.cull_mode = BaseMaterial3D.CULL_FRONT # the inside of a torn shell
	for key: String in groups:
		var p := Piece.new()
		p.node = Node3D.new()
		w.add_child(p.node)
		var box := AABB()
		var first := true
		for e in groups[key]:
			var bb: AABB = (e[0] as MeshInstance3D).global_transform * (e[1] as Mesh).get_aabb()
			box = bb if first else box.merge(bb)
			first = false
		p.node.position = box.get_center()
		p.size = clampf(box.size.length() * 0.16, 0.2, 0.9)
		for e in groups[key]:
			var src: MeshInstance3D = e[0]
			for inside in 2:
				var c := MeshInstance3D.new()
				c.mesh = e[1]
				var over := src.material_override
				c.material_override = burnt if inside == 1 or key.begins_with("engine") and String(src.name).begins_with("Glow") else over
				p.node.add_child(c)
				c.transform = Transform3D(Basis.IDENTITY, -box.get_center()) * src.global_transform
		var out := p.node.position - ship.position
		var push := 0.0 if only != 0.0 else randf_range(7.0, 24.0)
		p.vel = vel + (out.normalized() + Vector3(randf_range(-0.4, 0.4), randf_range(0.1, 0.8), randf_range(-0.4, 0.4))) * push + spin.cross(out) * 0.6
		p.spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * (5.0 if only != 0.0 else 9.0) / (0.5 + p.size)
		p.floor_y = ground
		w.pieces.append(p)
	return w


## Splits a mesh along the ship at ragged lines.
static func _tear_body(mesh: Mesh) -> Array[Mesh]:
	var faces := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = faces[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = faces[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = faces[Mesh.ARRAY_INDEX]
	var parts := [[PackedVector3Array(), PackedVector3Array()], [PackedVector3Array(), PackedVector3Array()], [PackedVector3Array(), PackedVector3Array()]]
	for i in range(0, idx.size(), 3):
		var mid := (v[idx[i]] + v[idx[i + 1]] + v[idx[i + 2]]) / 3.0
		var z := mid.z + sin(atan2(mid.y, mid.x) * 5.0) * 0.35
		var k := 0 if z < -2.6 else (1 if z < 2.0 else 2)
		for j in 3:
			parts[k][0].append(v[idx[i + j]])
			parts[k][1].append(n[idx[i + j]])
	var out: Array[Mesh] = []
	for p in parts:
		var m := ArrayMesh.new()
		if not p[0].is_empty():
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = p[0]
			a[Mesh.ARRAY_NORMAL] = p[1]
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		out.append(m)
	return out


static func soft_dot() -> GradientTexture2D:
	if _soft == null:
		var g := Gradient.new()
		g.set_color(0, Color.WHITE)
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		_soft = GradientTexture2D.new()
		_soft.gradient = g
		_soft.fill = GradientTexture2D.FILL_RADIAL
		_soft.fill_from = Vector2(0.5, 0.5)
		_soft.fill_to = Vector2(0.5, 0.02)
		_soft.width = 64
		_soft.height = 64
	return _soft


## Puffs: colors = [time, color] steps; glow multiplies the color for fire.
static func puffs(count: int, life: float, colors: Array, glow: float, size0: float, size1: float, speed: Vector2, spread: float, gravity: Vector3, once: bool, spark := false) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = count
	g.lifetime = life
	g.one_shot = once
	g.explosiveness = 0.92 if once else 0.0
	g.local_coords = false
	g.visibility_aabb = AABB(Vector3(-250, -120, -250), Vector3(500, 400, 500))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 2.2 if once else 0.35
	m.direction = Vector3.UP
	m.spread = spread
	m.initial_velocity_min = speed.x
	m.initial_velocity_max = speed.y
	m.damping_min = 1.5
	m.damping_max = 4.0
	m.gravity = gravity
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.scale_min = 0.6
	m.scale_max = 1.3
	var c := Curve.new()
	c.max_value = maxf(size0, size1)
	c.add_point(Vector2(0, size0))
	c.add_point(Vector2(1, size1))
	var ct := CurveTexture.new()
	ct.curve = c
	m.scale_curve = ct
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array(colors.map(func(x: Array) -> float: return x[0]))
	grad.colors = PackedColorArray(colors.map(func(x: Array) -> Color: return x[1]))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	m.color_ramp = gt
	g.process_material = m
	var q := QuadMesh.new()
	if spark:
		var s := StandardMaterial3D.new()
		s.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		s.billboard_keep_scale = true
		s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		s.alpha_scissor_threshold = 0.4
		s.vertex_color_use_as_albedo = true
		s.albedo_texture = soft_dot()
		s.render_priority = 12
		s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		s.albedo_color = Color(glow, glow, glow)
		q.material = s
	else:
		var s := ShaderMaterial.new()
		s.shader = load("res://src/ship/puff.gdshader")
		s.set_shader_parameter(&"fire", glow)
		s.render_priority = 11 # after the sea, which would paint over it
		q.material = s
	g.draw_pass_1 = q
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g


func explode(at: Vector3, vel: Vector3, in_sea: bool) -> void:
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.62, 0.28)
	_flash.omni_range = 120.0
	_flash.light_energy = 26.0
	_flash.position = at + Vector3.UP * 3.0
	add_child(_flash)
	var fx: Array[GPUParticles3D] = []
	if in_sea:
		fx.append(puffs(150, 2.6, [[0.0, Color(0.9, 0.95, 1, 0.8)], [1.0, Color(1, 1, 1, 0)]], 0.0, 1.2, 9.0, Vector2(12, 46), 28.0, Vector3(0, -16, 0), true))
	var soot := [[0.0, Color(0.07, 0.06, 0.055, 0.9)], [0.3, Color(0.09, 0.085, 0.08, 0.85)], [0.6, Color(0.16, 0.155, 0.15, 0.5)], [1.0, Color(0.24, 0.24, 0.24, 0)]]
	fx.append(puffs(22 if in_sea else 60, 2.0 if in_sea else 3.4, soot, 2.6, 3.0 if in_sea else 4.0, 9.0 if in_sea else 19.0, Vector2(4, 12 if in_sea else 24), 82.0, Vector3(0, 5, 0), true))
	fx.append(puffs(90, 1.5, [[0.0, Color(1, 0.75, 0.4, 1)], [1.0, Color(1, 0.25, 0.03, 0)]], 6.0, 0.16, 0.04, Vector2(18, 62), 85.0, Vector3(0, -12, 0), true, true))
	if not in_sea: # dust thrown out along the ground, and a fire that stays
		fx.append(puffs(60, 3.0, [[0.0, Color(0.30, 0.25, 0.18, 0.7)], [1.0, Color(0.36, 0.32, 0.26, 0)]], 0.0, 3.0, 16.0, Vector2(12, 34), 89.0, Vector3(0, -2, 0), true))
		var stay := puffs(70, 5.0, soot, 1.5, 2.2, 15.0, Vector2(3, 7), 16.0, Vector3(1.2, 3.0, 0.4), false)
		fx.append(stay)
	for f in fx:
		f.position = at
		(f.process_material as ParticleProcessMaterial).direction = (Vector3.UP * 26.0 + vel.slide(Vector3.UP) * 0.25).normalized()
		add_child(f)
		f.emitting = true
	# the biggest parts keep burning
	var big := pieces.duplicate()
	big.sort_custom(func(a: Piece, b: Piece) -> bool: return a.size > b.size)
	for i in mini(6, big.size()):
		var p: Piece = big[i]
		if smoke: p.trail = smoke.trail(0.7 + p.size, 2.8, Color(0.055, 0.05, 0.048, 0.8), 0.8, 4.0)


## Where the parts are, on average, for the camera to watch.
func middle() -> Vector3:
	var m := Vector3.ZERO
	var w := 0.0
	for p in pieces:
		m += p.node.position * p.size
		w += p.size
	return m / maxf(w, 0.01)


## slide: how far the world moved under us this frame (while the ship still flies on).
func update(dt: float, slide := Vector3.ZERO) -> void:
	age += dt
	if _flash:
		_flash.light_energy = 26.0 * exp(-age * 4.0) + (3.0 * (0.7 + 0.3 * sin(age * 23.0)) if age < 14.0 else 0.0)
	for p in pieces:
		p.node.position -= slide
		if p.trail: smoke.feed(p.trail, p.node.position + (Vector3(0, randf(), 0) if p.still else Vector3.ZERO), dt)
		if p.trail and p.still and age > 12.0:
			p.trail.on = false
			p.trail = null
		if p.still:
			continue
		var pos := p.node.position
		if pos.y < water:
			if not p.wet:
				p.wet = true
				p.vel *= 0.35
				if p.trail: p.trail.on = false
				p.trail = null
			p.vel += Vector3(0, -2.4, 0) * dt
			p.vel *= exp(-1.1 * dt)
			p.spin *= exp(-1.3 * dt)
		else:
			p.vel += Vector3(0, -9.81, 0) * dt
			p.vel *= exp(-p.vel.length() * 0.0022 / p.size * dt)
		pos += p.vel * dt
		if pos.y < p.floor_y + p.size:
			pos.y = p.floor_y + p.size
			if p.vel.y < 0.0:
				p.vel.y *= -0.32
				p.vel *= Vector3(0.72, 1.0, 0.72)
				p.spin = p.spin * 0.6 + Vector3(p.vel.z, 0, -p.vel.x) / maxf(p.size, 0.3) * 0.12
			if p.vel.length() < 1.2:
				p.still = true
		p.node.position = pos
		var a := p.spin.length()
		if a > 0.01:
			p.node.basis = (Basis(p.spin / a, a * dt) * p.node.basis).orthonormalized()
