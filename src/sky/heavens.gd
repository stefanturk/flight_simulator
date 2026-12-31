class_name Heavens
extends Node3D
## The great things in the sky: neighbour worlds, moons and rings. Every world has its own.
## They hang still over the planet, so flying round it brings others into view.

const FAR := 200000.0 # beyond all the air of the biggest world, so air.glsl covers them
const PAINT := { # land, high land, sea, rim: how a world of this kind looks from its neighbours
	"green": ["5a6b35", "8a7a4e", "0e2a4a", "7fb2ff"], "amber": ["8a5a2c", "d2a567", "3a2a1c", "ffcf8a"],
	"teal": ["1f5a55", "5f9a86", "0b3344", "7fe6e0"], "violet": ["5d3a63", "a782a6", "2a2350", "e3a5ff"],
	"pale": ["8f8f90", "cfcfd2", "5a6470", "dfe8f5"], "ember": ["6e2a1c", "b45a38", "1d2a3c", "ff9a70"],
	"ocean": ["41603c", "7d8a5a", "0a3a66", "8ccaff"], "quiet": ["3d3a48", "6c6680", "1d1a2c", "b89aff"]}
const GAS := [["b58a5e", "ead6b0", "ffe0b0"], ["6f8fa8", "cfe2ea", "bfe4ff"], ["8a5f86", "e0bccb", "f0c0ff"], ["a4553a", "e8b68a", "ffb890"], ["5c8f7c", "cfe6c8", "c0ffe6"]]
const EMPTY := [Galaxy.SECRET] # nothing hangs over this one
const GIANTS := {0: 11.0} # how wide the biggest one is, half its width in degrees; the others draw lots

var bodies: Array = [] # [node, where in the planet's space, material, ring or null, ring axis]
var _frame: PlanetFrame


## `ahead` is the way you look when you arrive: the biggest one is waiting there.
func setup(star: Galaxy.Star, frame: PlanetFrame, sun: Vector3) -> void:
	_frame = frame
	if star.number in EMPTY: return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7100 + star.number * 131
	var near := star.links.map(func(i: int) -> Galaxy.Star: return Galaxy.stars[i])
	var small := star.radius < 5000.0
	var wide: float = GIANTS.get(star.number, rng.randf_range(15.0, 19.0) if small else rng.randf_range(6.5, 13.0))
	# not in the sun's glare, and low enough to stand over the land
	var turn := rng.randf_range(-32.0, 32.0)
	var high := rng.randf_range(0.85, 1.45) * wide + 4.0
	for go in 12:
		if _way(turn, high).angle_to(sun) > deg_to_rad(wide + 24.0): break
		turn += 25.0
	var giant := star.number == 0 or rng.randf() < 0.55
	var ringed := wide < 14.0 and (star.number == 0 or rng.randf() < 0.5)
	_add(rng, _way(turn, high), wide * (0.5 if ringed else 1.0), giant, near[0] if near.size() > 0 else null, ringed)
	var moons := moons_of(star.number)
	for i in moons: # the first few stay near the biggest one, a crowd is spread over the whole sky
		var a := rng.randf_range(0.0, TAU)
		var out := wide * rng.randf_range(1.35, 2.6) + 1.0
		var w := _way(turn + cos(a) * out * 1.3, clampf(high + sin(a) * out * 0.6, 3.0, 80.0)) if i < 3 else _way(rng.randf_range(-180.0, 180.0), rng.randf_range(5.0, 80.0))
		if w.angle_to(sun) < deg_to_rad(12.0): w = _way(turn + 180.0 + i * 17.0, 30.0 + i * 3.0)
		_add(rng, w, rng.randf_range(0.35, 1.3) if i % 4 else rng.randf_range(1.3, 2.6), false, null, false)
	# the other neighbours, all round the sky: some you only see from the far side
	for i in range(1, mini(near.size(), 4)):
		var w := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		if w.angle_to(sun) > deg_to_rad(22.0) and w.angle_to(_way(turn, high)) > deg_to_rad(wide + 16.0): _add(rng, w, rng.randf_range(1.6, 3.2), rng.randf() < 0.3, near[i], rng.randf() < 0.3)
	step(sun, 11.0)


## From no moon at all to a sky full of them. Always the same for the same world.
static func moons_of(number: int) -> int:
	return [2, 0, 1, 5, 0, 3, 1, 8, 2, 0, 12, 4, 1][number % 13]


static func _way(turn: float, high: float) -> Vector3:
	return Vector3(0, 0, -1).rotated(Vector3.RIGHT, deg_to_rad(high)).rotated(Vector3.UP, deg_to_rad(turn))


func _add(rng: RandomNumberGenerator, way: Vector3, wide: float, gas: bool, of: Galaxy.Star, ringed: bool) -> void:
	var n := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 128 if wide > 4.0 else 48
	ball.rings = 64 if wide > 4.0 else 24
	n.mesh = ball
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load("res://src/sky/planet.gdshader")
	m.set_shader_parameter(&"seed", rng.randf_range(0.0, 40.0))
	if gas:
		var g: Array = GAS[rng.randi() % GAS.size()]
		m.set_shader_parameter(&"gas", 1.0)
		for i in 3: m.set_shader_parameter([&"low", &"high", &"rim"][i], Color(String(g[i])))
	else:
		var p: Array = PAINT.get(of.kind if of else "pale", PAINT.pale)
		m.set_shader_parameter(&"gas", 0.0 if of else -1.0)
		for i in 4: m.set_shader_parameter([&"low", &"high", &"deep", &"rim"][i], Color(String(p[i])))
		if of and of.city > 0: m.set_shader_parameter(&"cities", float(of.city))
	n.material_override = m
	add_child(n)
	var tilt := Basis.from_euler(Vector3(rng.randf_range(0.12, 0.42) * (1.0 if rng.randf() < 0.5 else -1.0), rng.randf_range(0, TAU), rng.randf_range(-0.45, 0.45)))
	n.basis = tilt * Basis.from_scale(Vector3.ONE * FAR * sin(deg_to_rad(wide)))
	var r: ShaderMaterial = null
	if ringed:
		var span := Vector2(rng.randf_range(1.25, 1.5), rng.randf_range(1.9, 2.35))
		var ring := MeshInstance3D.new()
		var flat := PlaneMesh.new()
		flat.size = Vector2.ONE * span.y * 2.0
		ring.mesh = flat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r = ShaderMaterial.new()
		r.shader = load("res://src/sky/planet_ring.gdshader")
		var tag := rng.randf_range(0.0, 9.0)
		for x: ShaderMaterial in [m, r]:
			x.set_shader_parameter(&"ring_span", span)
			x.set_shader_parameter(&"ring_seed", tag)
		m.set_shader_parameter(&"ringed", 1.0)
		ring.material_override = r
		n.add_child(ring)
	# kept in the planet's own space, as the sun is
	var home := Basis(_frame.dir_to_planet(n.basis.x.normalized()), _frame.dir_to_planet(n.basis.y.normalized()), _frame.dir_to_planet(n.basis.z.normalized()))
	bodies.append([n, _frame.dir_to_planet(way), m, r, home, n.basis.x.length()])


## Every frame, after the ground has turned under you.
func step(sun: Vector3, light: float, eye := Vector3.ZERO) -> void:
	for b: Array in bodies:
		var n: MeshInstance3D = b[0]
		var home: Basis = b[4]
		var turn := Basis(_frame.dir_to_world(home.x), _frame.dir_to_world(home.y), _frame.dir_to_world(home.z)).orthonormalized()
		n.basis = turn * Basis.from_scale(Vector3.ONE * float(b[5]))
		n.position = eye + position_of(b)
		(b[2] as ShaderMaterial).set_shader_parameter(&"sun_dir", sun)
		(b[2] as ShaderMaterial).set_shader_parameter(&"sunlight", light)
		if b[3]:
			(b[2] as ShaderMaterial).set_shader_parameter(&"ring_axis", turn.y)
			(b[3] as ShaderMaterial).set_shader_parameter(&"sun_dir", turn.transposed() * sun)
			(b[3] as ShaderMaterial).set_shader_parameter(&"sunlight", light)


var _sun2: MeshInstance3D

## The second sun of a world that has two.
func second(way: Vector3, light: Color, k: float, eye: Vector3) -> void:
	if _sun2 == null:
		_sun2 = MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = FAR * 0.011
		ball.height = FAR * 0.022
		_sun2.mesh = ball
		_sun2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_sun2.material_override = m
		add_child(_sun2)
	_sun2.position = eye + way * FAR
	var c := light.srgb_to_linear().lerp(Color.WHITE, 0.25) * 60.0 * k
	(_sun2.material_override as StandardMaterial3D).albedo_color = Color(c.r, c.g, c.b)


func position_of(b: Array) -> Vector3:
	return _frame.dir_to_world(b[1]) * FAR
