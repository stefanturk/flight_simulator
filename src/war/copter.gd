class_name Copter
extends RefCounted
## Helicopters: they hang low over the ground, turn their side to whoever they fight, and have a gunner in each door.
## The big ones with two rotors carry something: tanks for a raid, or loot. Built from simple shapes, once.

const NEAR := 380.0 # how far from you it likes to stay
const REACH := 1050.0
const ARC := 1.75 # how far each gunner can turn from straight out (radians): both can shoot at what is ahead
static var _shapes := {}


static func _egg(st: SurfaceTool, size: Vector3, at: Vector3) -> void:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 20
	s.rings = 12
	st.append_from(s, 0, Transform3D(Basis.from_scale(size), at))


static func _made(big: bool, part: String) -> Mesh:
	var key := part + str(big)
	if _shapes.has(key): return _shapes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var back := Basis(Vector3.RIGHT, PI / 2.0) # a tube along z
	match part:
		"hull":
			if big:
				_egg(st, Vector3(2.0, 2.0, 3.4), Vector3(0, 0, -5.6))
				Outposts._tube(st, 2.0, 2.0, -5.6, 6.0, Vector3.ZERO, back, 20)
				_egg(st, Vector3(2.0, 1.9, 3.2), Vector3(0, 0, 6.0))
				Outposts._box(st, Vector3(1.5, 2.6, 3.6), Vector3(0, 2.7, 6.4), Basis(Vector3.RIGHT, 0.16))
				Outposts._box(st, Vector3(1.3, 1.5, 2.6), Vector3(0, 2.1, -5.4))
				for s: float in [-1.0, 1.0]: Outposts._tube(st, 0.95, 0.8, 1.5, 7.0, Vector3(s * 2.0, 1.4, 0), back)
			else:
				_egg(st, Vector3(1.45, 1.55, 3.5), Vector3(0, 0, -1.2))
				_egg(st, Vector3(0.95, 0.75, 2.4), Vector3(0, 1.45, 0.2)) # engines under the rotor
				Outposts._tube(st, 0.75, 0.28, 1.2, 8.6, Vector3(0, 0.35, 0), back)
				Outposts._box(st, Vector3(0.18, 2.4, 1.2), Vector3(0, 1.3, 8.6), Basis(Vector3.RIGHT, 0.35))
				Outposts._box(st, Vector3(3.2, 0.14, 0.8), Vector3(0, 0.45, 7.2))
				Outposts._box(st, Vector3(5.2, 0.2, 1.1), Vector3(0, -0.3, 0.3)) # stub wings
		"dark":
			var z := -7.6 if big else -3.2
			_egg(st, Vector3(1.55, 1.1, 1.7) if big else Vector3(1.2, 1.0, 1.9), Vector3(0, 0.6, z)) # glass
			for s: float in [-1.0, 1.0]:
				var x := s * (2.02 if big else 1.38)
				Outposts._box(st, Vector3(0.12, 1.5, 1.9), Vector3(x, 0.15, -1.0)) # the open door
				_egg(st, Vector3(0.32, 0.55, 0.32), Vector3(x + s * 0.12, 0.05, -1.0)) # who stands in it
				Outposts._strut(st, Vector3(x + s * 0.2, 0.0, -1.0), Vector3(x + s * 2.0, -0.15, -1.3), 0.09)
				if not big:
					Outposts._tube(st, 0.32, 0.32, -0.9, 1.0, Vector3(s * 2.3, -0.65, 0.3), back)
					Outposts._strut(st, Vector3(s * 1.5, -2.0, -2.6), Vector3(s * 1.5, -2.0, 2.2), 0.09)
					for q: float in [-1.6, 1.2]: Outposts._strut(st, Vector3(s * 0.8, -1.1, q), Vector3(s * 1.5, -2.0, q), 0.07)
				else: for q: float in [-4.5, 5.0]: Outposts._tube(st, 0.55, 0.55, -0.25, 0.25, Vector3(s * 1.9, -2.0, q), Basis(Vector3.BACK, PI / 2.0))
		"rotor":
			var long := 7.8 if big else 7.0
			Outposts._tube(st, 0.35, 0.3, -0.7, 0.25)
			for i in (3 if big else 5):
				var turn := Basis(Vector3.UP, TAU * i / (3 if big else 5))
				Outposts._box(st, Vector3(0.42, 0.06, long), turn * Vector3(0, 0.05, -long * 0.5), turn * Basis(Vector3.BACK, 0.09))
		"tail":
			for i in 4: Outposts._box(st, Vector3(0.05, 1.25, 0.2), Basis(Vector3.RIGHT, i * PI / 2.0) * Vector3(0, 0.62, 0), Basis(Vector3.RIGHT, i * PI / 2.0))
	st.index()
	_shapes[key] = st.commit()
	return _shapes[key]


static func build(u: Unit, paint: Color, accent: Color) -> void:
	var big: bool = u.spec.has("carries")
	var hull := ShaderMaterial.new()
	hull.shader = load("res://src/ship/hull.gdshader")
	hull.set_shader_parameter(&"part_offset", Vector3.ZERO)
	hull.set_shader_parameter(&"paint", paint)
	hull.set_shader_parameter(&"paint2", paint.darkened(0.45))
	hull.set_shader_parameter(&"two_tone", 1.0)
	hull.set_shader_parameter(&"soot_on", 0.0)
	hull.set_shader_parameter(&"panel", 1.2)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.035, 0.04)
	dark.metallic = 0.5
	dark.roughness = 0.3
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color.BLACK
	glow.emission_enabled = true
	glow.emission = accent.lightened(0.25)
	glow.emission_energy_multiplier = 12.0
	var put := func(mesh: Mesh, m: Material, at: Vector3) -> MeshInstance3D:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		n.material_override = m
		n.position = at
		u.add_child(n)
		return n
	put.call(_made(big, "hull"), hull, Vector3.ZERO)
	put.call(_made(big, "dark"), dark, Vector3.ZERO)
	var lamp := BoxMesh.new()
	lamp.size = Vector3(0.22, 0.22, 0.5)
	for at: Vector3 in ([Vector3(-2.1, 0.9, -3.0), Vector3(2.1, 0.9, -3.0), Vector3(0, 4.1, 7.6)] if big else [Vector3(-2.65, -0.3, 0.3), Vector3(2.65, -0.3, 0.3), Vector3(0, 2.5, 9.1)]): put.call(lamp, glow, at)
	if big: u.rotors = [put.call(_made(true, "rotor"), dark, Vector3(0, 3.4, -5.6)), put.call(_made(true, "rotor"), dark, Vector3(0, 4.6, 6.6))]
	else: u.rotors = [put.call(_made(false, "rotor"), dark, Vector3(0, 2.75, 0.1)), put.call(_made(false, "tail"), dark, Vector3(0.25, 1.6, 8.9))]
	for n: MeshInstance3D in u.rotors: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func spin(u: Unit, dt: float) -> void:
	if u.rotors.size() < 2: return
	(u.rotors[0] as Node3D).rotate_object_local(Vector3.UP, 27.0 * dt)
	if u.spec.has("carries"): (u.rotors[1] as Node3D).rotate_object_local(Vector3.UP, -27.0 * dt)
	else: (u.rotors[1] as Node3D).rotate_object_local(Vector3.RIGHT, 41.0 * dt)


static func think(w: War, u: Unit, dt: float) -> void:
	spin(u, dt)
	var up := u.up(w.frame)
	var floor_y := maxf(u.ground if not is_nan(u.ground) else 0.0, 0.0)
	if w.player.campaign: floor_y += maxf(w.player.campaign.roof(u.pos), w.player.campaign.roof(u.pos + u.vel * 2.0))
	floor_y = maxf(floor_y, maxf(w.blocks.roof(u.pos), w.blocks.roof(u.pos + u.vel * 2.5)))
	if u.dropped_at > w.clock: u.dropped_at = -1.0 # gone back to before it let them out
	var home := w.frame.to_world(u.home[0], u.home[1], u.home[2])
	var goal := Vector3.ZERO
	var face := u.vel.slide(up)
	var high := floor_y + 75.0
	var fast: float = u.spec.fast
	if u.flees: # only wants to get away
		var gap := (u.pos - w.me()).slide(up).normalized()
		goal = (gap + up.cross(gap) * sin(u.phase * 0.35) * 0.6).normalized() * fast
		high = floor_y + 110.0 + 40.0 * sin(u.phase * 0.5)
	elif u.spec.has("carries") and u.cargo > 0 and u.dropped_at < 0.0:
		var flat := (home - u.pos).slide(up)
		goal = flat.normalized() * minf(flat.length() * 0.35, fast)
		high = floor_y + clampf(flat.length() * 0.25 - 40.0, 13.0, 120.0)
		if flat.length() < 70.0 and u.height < floor_y + 24.0 and u.vel.length() < 26.0:
			u.dropped_at = w.clock
			w.unload(u)
	elif u.hunting:
		var rel := w.place_of(u.target) - u.pos
		var way := rel.slide(up)
		var far := way.length()
		way = way / maxf(far, 1.0)
		var round_ := up.cross(way) * u.side
		goal = round_ * 34.0 * smoothstep(1100.0, 450.0, far) + way * clampf((far - NEAR) * 0.2, -32.0, fast)
		high = clampf(w.frame.radius * 0.0 + u.height + rel.dot(up) - 15.0, floor_y + 60.0, floor_y + 850.0)
		if far < 900.0: face = round_ # the side with a gun toward you
		if fmod(u.phase, 9.0) < dt: u.side = -u.side
		for i in 2: _door(w, u, i, dt)
	else:
		var flat := (home - u.pos).slide(up)
		var dir := flat.normalized() if flat.length() > 1.0 else Vector3.FORWARD
		goal = up.cross(dir) * u.side * 26.0 + dir * clampf((flat.length() - 260.0) * 0.12, -10.0, fast * 0.8)
	for o in w.units: # not into each other
		if o != u and o.alive and o.spec.move == "air" and o.pos.distance_squared_to(u.pos) < 2500.0: goal += (u.pos - o.pos).slide(up).normalized() * 20.0
	goal += up * clampf((high - u.height) * 0.6, -14.0, 30.0)
	var was := u.vel
	u.vel = u.vel.lerp(goal, 1.0 - exp(-0.85 * dt))
	if u.height < floor_y + 9.0: u.vel += up * maxf(12.0 - u.vel.dot(up), 0.0) * minf(dt * 6.0, 1.0)
	var push := (u.vel - was) / maxf(dt, 0.001)
	if face.length() < 1.0: face = -u.rot.z
	var lean := (up * 9.81 + push.slide(up) * 0.7 + u.vel.slide(up) * 0.045).normalized()
	face = face.slide(lean).normalized()
	u.rot = u.rot.orthonormalized().slerp(Basis.looking_at(face, lean), 1.0 - exp(-1.9 * dt)).orthonormalized()


## One of the two gunners. They hardly ever stop, and about half of it goes past you.
static func _door(w: War, u: Unit, i: int, dt: float) -> void:
	var s := -1.0 if i == 0 else 1.0
	u.door_wait[i] -= dt
	if u.door_wait[i] > 0.0 or w.blind(u): return
	var from := u.pos + u.rot * Vector3(s * 3.2, -0.1, -1.2)
	var aim := w._lead(from, u.vel, u.target, 640.0)
	if aim.length() > REACH or aim.angle_to(u.rot.x * s) > ARC: return
	if u.door_left[i] <= 0: u.door_left[i] = 18
	u.door_left[i] -= 1
	u.door_wait[i] = 0.105 if u.door_left[i] > 0 else randf_range(0.35, 0.8)
	var miss := 0.0085 / w.skill * w._shaky(u)
	w._fire(from, (aim.normalized() + Vector3(randfn(0, miss), randfn(0, miss), randfn(0, miss))).normalized() * 640.0 + u.vel, u.team, 3.0 if u.team != Unit.Team.YOU else 5.0 + u.level * 1.0, 0.0, 0.9)
