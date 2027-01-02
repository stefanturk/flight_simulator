class_name Legs
extends RefCounted
## Walking machines: a gun turret on four legs. The small ones are as tall as a house, the big ones as tall as a church.
## Built from simple shapes, once. The feet stand still on the ground while the body moves over them.

const HIGH := 8.0 # of the body over the ground, at scale 1
const THIGH := 5.6
const SHIN := 6.4
const STEP := 6.0
const HIPS := [Vector3(-2.0, 0, -1.9), Vector3(2.0, 0, -1.9), Vector3(-2.0, 0, 1.9), Vector3(2.0, 0, 1.9)]
const FEET := [Vector3(-5.2, 0, -4.2), Vector3(5.2, 0, -4.2), Vector3(-5.2, 0, 4.2), Vector3(5.2, 0, 4.2)]
const OFF := [0.0, 0.5, 0.75, 0.25] # which foot goes when
static var _shapes := {}


static func _made(part: String) -> Mesh:
	if _shapes.has(part): return _shapes[part]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ahead := Basis(Vector3.RIGHT, -PI / 2.0) # a tube along -z
	match part:
		"hull":
			Outposts._box(st, Vector3(3.6, 1.5, 5.0), Vector3.ZERO)
			Outposts._box(st, Vector3(2.8, 1.0, 1.6), Vector3(0, -0.15, -3.0), Basis(Vector3.RIGHT, 0.4))
			Outposts._box(st, Vector3(2.4, 0.5, 3.6), Vector3(0, 0.95, 0.2))
			for s: float in [-1.0, 1.0]: Outposts._box(st, Vector3(0.5, 1.9, 3.4), Vector3(s * 2.0, -0.1, 0.0), Basis(Vector3.BACK, s * 0.22))
		"dark":
			for h: Vector3 in HIPS: Outposts._tube(st, 0.85, 0.85, -0.7, 0.7, h, Basis(Vector3.BACK, PI / 2.0))
			Outposts._tube(st, 0.5, 0.35, 2.2, 3.4, Vector3(0, 0.3, 0), Basis(Vector3.RIGHT, PI / 2.0))
		"thigh":
			Outposts._tube(st, 0.5, 0.62, -THIGH, 0.0)
			Outposts._box(st, Vector3(0.9, THIGH * 0.6, 1.1), Vector3(0, -THIGH * 0.45, 0))
		"shin":
			Outposts._tube(st, 0.24, 0.5, -SHIN, 0.0)
			Outposts._tube(st, 0.72, 0.72, -0.55, 0.55, Vector3.ZERO, Basis(Vector3.BACK, PI / 2.0))
			Outposts._tube(st, 1.1, 0.5, -SHIN - 0.1, -SHIN + 0.6)
		"turret":
			Outposts._tube(st, 1.35, 1.1, 0.0, 1.0)
			Outposts._box(st, Vector3(1.9, 0.9, 2.3), Vector3(0, 0.75, 0.2))
		"barrel":
			for s: float in [-0.45, 0.45]:
				Outposts._tube(st, 0.2, 0.16, 0.0, 4.0, Vector3(s, 0, -0.6), ahead)
				Outposts._tube(st, 0.3, 0.3, 3.5, 4.1, Vector3(s, 0, -0.6), ahead)
	st.index()
	_shapes[part] = st.commit()
	return _shapes[part]


static func build(u: Unit, paint: Color, accent: Color) -> void:
	var hull := ShaderMaterial.new()
	hull.shader = load("res://src/ship/hull.gdshader")
	hull.set_shader_parameter(&"part_offset", Vector3.ZERO)
	hull.set_shader_parameter(&"paint", paint)
	hull.set_shader_parameter(&"paint2", paint.darkened(0.45))
	hull.set_shader_parameter(&"two_tone", 1.0)
	hull.set_shader_parameter(&"soot_on", 0.0)
	hull.set_shader_parameter(&"panel", 1.3)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.05, 0.055, 0.06)
	dark.metallic = 0.6
	dark.roughness = 0.4
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color.BLACK
	glow.emission_enabled = true
	glow.emission = accent.lightened(0.25)
	glow.emission_energy_multiplier = 12.0
	var body := Node3D.new()
	body.scale = Vector3.ONE * float(u.spec.legs)
	u.add_child(body)
	u.rotors = [body]
	var put := func(to: Node3D, mesh: Mesh, m: Material, at := Vector3.ZERO) -> MeshInstance3D:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		n.material_override = m
		n.position = at
		to.add_child(n)
		return n
	var trunk := Node3D.new()
	trunk.position.y = HIGH
	body.add_child(trunk)
	put.call(trunk, _made("hull"), hull)
	put.call(trunk, _made("dark"), dark)
	var lamp := BoxMesh.new()
	lamp.size = Vector3(1.5, 0.22, 0.2)
	put.call(trunk, lamp, glow, Vector3(0, 0.25, -3.75))
	u.turret = put.call(trunk, _made("turret"), hull, Vector3(0, 1.1, 0.3))
	u.barrel = put.call(u.turret, _made("barrel"), dark, Vector3(0, 0.75, -0.4))
	for i in 4:
		u.rotors.append(put.call(body, _made("thigh"), hull))
		u.rotors.append(put.call(body, _made("shin"), dark))
	walk(u, 0.0)


## Moves the legs on by as far as the body has come.
static func walk(u: Unit, dt: float) -> void:
	if u.rotors.size() < 9: return
	var k := float(u.spec.legs)
	u.walked += u.vel.length() * dt / k
	var bob := 0.18 * sin(u.walked / STEP * TAU * 2.0)
	((u.rotors[0] as Node3D).get_child(0) as Node3D).position.y = HIGH + bob
	for i in 4:
		var f := fposmod(u.walked / STEP + float(OFF[i]), 1.0)
		var stand := 0.72 # the part of a step that a foot is on the ground
		var foot: Vector3 = FEET[i]
		if f < stand: foot.z += STEP * (f - stand * 0.5) # the ground slides back under the body
		else:
			var g := (f - stand) / (1.0 - stand)
			foot.z += STEP * stand * (0.5 - smoothstep(0.0, 1.0, g))
			foot.y += 1.7 * sin(PI * g)
		var hip: Vector3 = (HIPS[i] as Vector3) + Vector3(0, HIGH + bob, 0)
		var to := foot - hip
		var far := clampf(to.length(), 2.0, THIGH + SHIN - 0.1)
		var d := to.normalized()
		var a := (THIGH * THIGH - SHIN * SHIN + far * far) / (2.0 * far)
		var out := (Vector3(signf(foot.x), 1.1, signf(HIPS[i].z) * 0.6)).slide(d).normalized()
		var knee := hip + d * a + out * sqrt(maxf(THIGH * THIGH - a * a, 0.0))
		_limb(u.rotors[1 + i * 2], hip, knee, out)
		_limb(u.rotors[2 + i * 2], knee, foot, out)


static func _limb(n: Node3D, from: Vector3, to: Vector3, out: Vector3) -> void:
	var y := (from - to).normalized()
	var z := out.slide(y).normalized()
	n.transform = Transform3D(Basis(y.cross(z), y, z), from)
