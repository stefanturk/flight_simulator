class_name Halo
extends Node3D
## A ring twelve kilometres across that stands in the ground of some worlds. Somebody built it, long ago.
## Fly through it, along it, or through the light at its heart, which gives you something the first time.

const R := 6000.0
const THICK := 240.0
const WIDE := 450.0 # half the width of the band
const RIM := 130.0 # how far the edges stand up on the inside
const HEART := 90.0

var frame: PlanetFrame
var at := [0.0, 1.0, 0.0]
var axes := Basis.IDENTITY
var height := 2300.0
var opened := false
var _mat := ShaderMaterial.new()
var _heart := MeshInstance3D.new()
var _light := OmniLight3D.new()
signal reached


func setup(f: PlanetFrame, star: Galaxy.Star) -> void:
	frame = f
	var rng := RandomNumberGenerator.new()
	rng.seed = star.seed_ + 501
	var a := rng.randf_range(-0.5, 0.5)
	var d := minf(15000.0, frame.radius * 0.35)
	var y := frame.dir_to_planet(Vector3(sin(a) * d, frame.radius, -cos(a) * d).normalized())
	at = [y.x, y.y, y.z]
	var z := frame.dir_to_planet(Vector3(sin(a + 0.5), 0, -cos(a + 0.5))).slide(y).normalized()
	axes = Basis(y.cross(z).normalized(), y, z)
	opened = Galaxy.taken.get(star.number, {}).has("Halo")
	var glow := Color.from_hsv(rng.randf_range(0.45, 0.62), 0.7, 1.0)
	_mat.shader = load("res://src/world/halo.gdshader")
	_mat.set_shader_parameter(&"flora", star.flora)
	_mat.set_shader_parameter(&"rock_tint", star.rock)
	_mat.set_shader_parameter(&"glow", glow)
	_mat.set_shader_parameter(&"rock", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
	var n := FastNoiseLite.new()
	n.seed = star.seed_
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = 0.012
	n.fractal_octaves = 5
	var img := n.get_seamless_image(512, 512)
	img.generate_mipmaps()
	_mat.set_shader_parameter(&"noise_tex", ImageTexture.create_from_image(img))
	var mi := MeshInstance3D.new()
	mi.mesh = _ring()
	mi.material_override = _mat
	add_child(mi)
	var ball := SphereMesh.new()
	ball.radius = 26.0
	ball.height = 52.0
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(glow.r * 2.0 + 0.4, glow.g * 2.0 + 0.4, glow.b * 2.0 + 0.4)
	hot.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hot.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball.material = hot
	_heart.mesh = ball
	_heart.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heart.visible = not opened
	add_child(_heart)
	for i in 3: # turning hoops around the light
		var t := TorusMesh.new()
		t.inner_radius = 48.0 + i * 15.0
		t.outer_radius = 51.0 + i * 15.0
		t.rings = 64
		var iron := StandardMaterial3D.new()
		iron.albedo_color = Color(0.3, 0.31, 0.33)
		iron.metallic = 0.7
		iron.roughness = 0.35
		iron.emission_enabled = true
		iron.emission = glow
		iron.emission_energy_multiplier = 0.25
		t.material = iron
		var h := MeshInstance3D.new()
		h.mesh = t
		h.name = "Hoop%d" % i
		_heart.add_child(h)


func _ring() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# the band's outline: [distance from the centre, across, inner face?, light strip?]
	var line := [[R, -WIDE + 60.0, 1.0, 0.0], [R, WIDE - 60.0, 1.0, 0.0], [R - RIM, WIDE - 25.0, 0.0, 0.0], [R - RIM, WIDE, 0.0, 1.0], [R + THICK * 0.6, WIDE + 30.0, 0.0, 0.0], [R + THICK, WIDE * 0.6, 0.0, 0.0], [R + THICK, -WIDE * 0.6, 0.0, 0.0], [R + THICK * 0.6, -WIDE - 30.0, 0.0, 0.0], [R - RIM, -WIDE, 0.0, 0.0], [R - RIM, -WIDE + 25.0, 0.0, 1.0]]
	var steps := 256
	for i in steps:
		var a0 := TAU * i / steps
		var a1 := TAU * (i + 1) / steps
		for j in line.size():
			var p: Array = line[j]
			var q: Array = line[(j + 1) % line.size()]
			var side := Vector2(q[0] - p[0], q[1] - p[1])
			var n2 := Vector2(-side.y, side.x).normalized() # away from the metal
			var long := side.length()
			var inner: float = 1.0 if j == 0 else 0.0
			var strip: float = p[3]
			var v := []
			for c: Array in [[p, a0, 0.0], [q, a0, long], [q, a1, long], [p, a1, 0.0]]:
				var o := Vector3(sin(c[1]), cos(c[1]), 0)
				v.append([o * float(c[0][0]) + Vector3(0, 0, c[0][1]), (o * n2.x + Vector3(0, 0, n2.y)).normalized(), Vector2(c[1] * R, (c[0][1] if j == 0 else c[2] + j * 700.0))])
			var face: Vector3 = (v[1][0] - v[0][0]).cross(v[2][0] - v[0][0])
			for k: int in ([0, 1, 2, 0, 2, 3] if face.dot(v[0][1]) < 0.0 else [0, 2, 1, 0, 3, 2]):
				st.set_normal(v[k][1])
				st.set_uv(v[k][2])
				st.set_color(Color(inner, strip, 0))
				st.add_vertex(v[k][0])
	return st.commit()


## Is this point (in the ring's own space) inside the metal?
static func solid(l: Vector3, grow := 0.0) -> bool:
	var r := Vector2(l.x, l.y).length()
	var z := absf(l.z)
	if z > WIDE + 30.0 + grow or r > R + THICK + grow: return false
	return r > R - grow or (r > R - RIM - grow and z > WIDE - 60.0 - grow)


func update(dt: float, player: Player) -> void:
	var r := frame.radius + height
	position = frame.to_world(at[0] * r, at[1] * r, at[2] * r)
	basis = frame.basis() * axes
	_mat.set_shader_parameter(&"night", clampf(0.5 - player.sun_height * 5.0, 0.0, 1.0))
	for i in 3: (_heart.get_child(i) as Node3D).rotate_object_local(Vector3(1.0, 0.3 * i, 0.2).normalized(), dt * (0.5 + i * 0.22))
	var me := Vector3(0, player.flight.altitude, 0)
	var l := basis.transposed() * (me - position)
	if l.length() > R + 1500.0 or player.flight.mode == Flight.Mode.WRECKED or player.rewinding > 0.0: return
	if solid(l, 2.5): player.flight.wreck("Hit the halo")
	elif not opened and l.length() < HEART:
		opened = true
		_heart.visible = false
		player.war.fx.boom("flak", me + player.flight.vel * 0.3, 3.0)
		reached.emit()
