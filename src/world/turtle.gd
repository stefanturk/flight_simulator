class_name Turtle
extends Wonder
## An island that breathes: a sea turtle with a town on its back. It drifts, looks around, blinks, and sings now and then.
## The town's own space: y = 0 is the street, the sea is UP metres below.

const UP := 92.0
const RIM := 505.0 # half as wide as the shell at its edge
const NECK := Vector3(0, -62, -430)

var _mat := ShaderMaterial.new()
var _head := Node3D.new()
var _lids: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _t := 0.0
var _sing := 20.0
var _look := 0.0
var _want := 0.0
var _want_for := 3.0
var _foam: MeshInstance3D


## How far the shell reaches at a height below the streets.
static func hull(y: float) -> float:
	if y > -4.0: return Places.DECK
	if y > -78.0: return lerpf(Places.DECK + 4.0, RIM, pow(clampf((-y - 4.0) / 74.0, 0.0, 1.0), 0.72))
	return RIM * sqrt(maxf(1.0 - pow((-y - 78.0) / 120.0, 2.0), 0.0))


func setup(c_: Campaign, s: Campaign.Site) -> void:
	super(c_, s)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.title)
	_mat.shader = load("res://src/world/turtle.gdshader")
	_mat.set_shader_parameter(&"rock", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
	var rings := [] # the shell, from the deck down, and the belly
	for i in 13:
		var y := -4.0 - 74.0 * i / 12.0
		rings.append(Vector3(hull(y), y + 3.0, 1.0))
	rings.append_array([Vector3(RIM + 9.0, -82.0, 1.0), Vector3(RIM + 2.0, -92.0, 1.0), Vector3(RIM - 40.0, -98.0, 0.0)])
	for i in 7: rings.append(Vector3(maxf(hull(-104.0 - 92.0 * i / 6.0) - 45.0, 0.1), -104.0 - 92.0 * i / 6.0, 0.0))
	rings[-1].x = 0.1
	_skin(self, func(u: float, v: float) -> Vector3:
		var k := v * (rings.size() - 1)
		var q: Vector3 = (rings[int(k)] as Vector3).lerp(rings[mini(int(k) + 1, rings.size() - 1)], fposmod(k, 1.0) if k < rings.size() - 1 else 0.0)
		var wavy := 1.0 + 0.018 * sin(u * TAU * 11.0) * smoothstep(0.35, 0.6, v) * smoothstep(0.8, 0.6, v)
		return Vector3(cos(u * TAU) * q.x * wavy, q.y, -sin(u * TAU) * q.x * wavy), 120, (rings.size() - 1) * 2, func(v: float) -> float: return (rings[int(v * (rings.size() - 1))] as Vector3).z)
	# neck and head
	_head.position = NECK
	add_child(_head)
	var spine := [[Vector3(0, -10, 60), 78.0, 62.0], [Vector3(0, -4, -20), 72.0, 58.0], [Vector3(0, 8, -90), 62.0, 52.0], [Vector3(0, 20, -150), 66.0, 54.0], [Vector3(0, 27, -205), 82.0, 60.0], [Vector3(0, 27, -255), 80.0, 58.0], [Vector3(0, 19, -300), 60.0, 46.0], [Vector3(0, 8, -332), 34.0, 28.0], [Vector3(0, 0, -346), 1.0, 1.0]]
	_limb(_head, spine)
	for e: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 11.5
		ball.height = 23.0
		var black := StandardMaterial3D.new()
		black.albedo_color = Color(0.02, 0.014, 0.008)
		black.roughness = 0.03
		ball.material = black
		eye.mesh = ball
		eye.position = Vector3(e * 66.0, 48.0, -262.0)
		_head.add_child(eye)
		var gold := MeshInstance3D.new() # a ring of gold round the black
		var ring := TorusMesh.new()
		ring.inner_radius = 8.6
		ring.outer_radius = 12.6
		var g := StandardMaterial3D.new()
		g.albedo_color = Color(0.62, 0.40, 0.08)
		g.metallic = 0.4
		g.roughness = 0.25
		ring.material = g
		gold.mesh = ring
		gold.position = eye.position + Vector3(e * 3.4, 0.6, -0.6)
		gold.rotation = Vector3(0, 0, PI * 0.5 + e * 0.12)
		_head.add_child(gold)
		var lid := Node3D.new()
		lid.position = eye.position
		_head.add_child(lid)
		_skin(lid, func(u: float, v: float) -> Vector3: return Vector3(cos(u * TAU) * sin(v * PI * 0.5), cos(v * PI * 0.5), sin(u * TAU) * sin(v * PI * 0.5)) * 13.4, 20, 8, func(_v: float) -> float: return 0.0)
		_lids.append(lid)
	# flippers and a tail
	for i in 4:
		var front := i < 2
		var e := -1.0 if i % 2 == 0 else 1.0
		var leg := Node3D.new()
		leg.position = Vector3(e * (380.0 if front else 330.0), -96.0, -270.0 if front else 330.0)
		leg.rotation.y = -e * (0.45 if front else -0.7)
		add_child(leg)
		var long := 330.0 if front else 190.0
		_limb(leg, [[Vector3(-e * 60, 0, 0), 70.0, 34.0], [Vector3(e * long * 0.2, -4, 0), 84.0, 27.0], [Vector3(e * long * 0.5, -10, 24), 88.0, 18.0], [Vector3(e * long * 0.78, -14, 66), 62.0, 11.0], [Vector3(e * long, -16, 110), 24.0, 5.0], [Vector3(e * long * 1.04, -16, 122), 1.0, 1.0]], true)
		_legs.append(leg)
	var tail := Node3D.new()
	tail.position = Vector3(0, -98, 480)
	add_child(tail)
	_limb(tail, [[Vector3(0, 0, -40), 52.0, 30.0], [Vector3(0, -4, 40), 34.0, 20.0], [Vector3(0, -8, 110), 13.0, 9.0], [Vector3(0, -8, 150), 0.5, 0.5]])
	_palms(rng)
	_foam = MeshInstance3D.new() # white water where the sea meets it
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 160:
		for q: Vector2i in [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0)]:
			var a := TAU * (i + q.x) / 160.0
			st.set_uv(Vector2((i + q.x) / 4.0, q.y))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(cos(a), 0, sin(a)) * (RIM - 6.0 + q.y * 46.0) + Vector3(0, -UP + 0.9, 0))
	_foam.mesh = st.commit()
	var white := ShaderMaterial.new()
	white.shader = Shader.new()
	white.shader.code = """shader_type spatial;
render_mode cull_disabled, shadows_disabled;
float h(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	float wash = 0.5 + 0.5 * sin(TIME * 0.7 + UV.x * 0.9);
	float a = n(vec2(UV.x * 5.0, UV.y * 4.0 - TIME * 0.35)) * 0.6 + n(vec2(UV.x * 15.0, UV.y * 11.0 - TIME * 0.6)) * 0.4;
	if (a < 0.40 + UV.y * (0.55 - 0.22 * wash)) discard;
	ALBEDO = vec3(0.72, 0.76, 0.76);
	ROUGHNESS = 0.6;
}"""
	_foam.material_override = white
	_foam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_foam)


## A closed skin over a grid: at(u, v), u goes round.
func _skin(host: Node3D, at: Callable, n: int, m: int, shell: Callable) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in m + 1:
		for i in n + 1:
			st.set_color(Color(shell.call(minf(j / float(m), 0.999)), 0, 0))
			st.add_vertex(at.call((i % n) / float(n), j / float(m)))
	for j in m:
		for i in n:
			var k := j * (n + 1) + i
			for q: int in [k, k + 1, k + n + 2, k, k + n + 2, k + n + 1]: st.add_index(q)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat
	host.add_child(mi)


## A soft limb along points: [middle, half as wide, half as tall].
func _limb(host: Node3D, path: Array, sideways := false) -> void:
	var at := func(u: float, v: float) -> Vector3:
		var k := v * (path.size() - 1)
		var i := mini(int(k), path.size() - 2)
		var f := k - i
		var q := func(j: int) -> Array: return path[clampi(j, 0, path.size() - 1)]
		var mid: Vector3 = (q.call(i)[0] as Vector3).cubic_interpolate(q.call(i + 1)[0], q.call(i - 1)[0], q.call(i + 2)[0], f)
		var w := maxf(cubic_interpolate(q.call(i)[1], q.call(i + 1)[1], q.call(i - 1)[1], q.call(i + 2)[1], f), 0.3)
		var h := maxf(cubic_interpolate(q.call(i)[2], q.call(i + 1)[2], q.call(i - 1)[2], q.call(i + 2)[2], f), 0.3)
		return mid + (Vector3(0, sin(u * TAU) * h, cos(u * TAU) * w) if sideways else Vector3(cos(u * TAU) * w, sin(u * TAU) * h, 0))
	# round the right way, whichever way the path runs
	var way: Vector3 = (path[-1][0] as Vector3) - (path[0][0] as Vector3)
	var flip := way.x < 0.0 if sideways else way.z > 0.0
	_skin(host, (func(u: float, v: float) -> Vector3: return at.call(1.0 - u if flip else u, v)), 28, (path.size() - 1) * 5, func(_v: float) -> float: return 0.0)


func _palms(rng: RandomNumberGenerator) -> void: # a jungle on the slopes of the shell
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = PlanetTerrain._make_cards(1)
	mm.instance_count = 420
	for i in mm.instance_count:
		var a := rng.randf() * TAU
		if absf(cos(a)) < 0.20: a += 0.5 # the runway ends stay open
		var y := -5.0 - 58.0 * rng.randf()
		var r := hull(y)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(9.0, 24.0)), Vector3(cos(a) * r, y + 1.0, sin(a) * r)))
		mm.set_instance_custom_data(i, Color([5.0, 6.0, 7.0, 8.0, 9.0][rng.randi() % 5], 0, 0.5, rng.randf()))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = PlanetTerrain.plant_material("#define CROWN\n#define TOWN", 1, Galaxy.now().soft_flora())
	mi.custom_aabb = AABB(Vector3(-RIM, -90, -RIM), Vector3(RIM * 2.0, 130, RIM * 2.0))
	add_child(mi)


func _in_head(p: Vector3) -> bool:
	var l := _head.transform.affine_inverse() * p
	if l.z > 40.0 or l.z < -345.0: return false
	var k := smoothstep(-345.0, -290.0, l.z)
	return Vector2(l.x / (76.0 * k + 0.1), (l.y - 16.0) / (54.0 * k + 0.1)).length() < 1.0


func bump(p: Vector3) -> String:
	var far := Vector2(p.x, p.z).length()
	if p.y < -4.0 and far < hull(p.y): return "Flew into the side of an island.  It blinked"
	return "Flew into a very large turtle.  It hardly noticed" if _in_head(p) else ""


func shot(_a: Vector3, b: Vector3, _much: float, team: int) -> bool:
	if _in_head(b):
		_want_for = 5.0 # it looks your way
		_want = clampf(atan2(-_mine().x, -_mine().z), -0.5, 0.5)
		if team == Unit.Team.YOU and _sing > 6.0: _sing = 0.5
		return true
	return b.y < -4.0 and b.y > -UP and Vector2(b.x, b.z).length() < hull(b.y)


func _mine() -> Vector3: # where you are
	return site.node.transform.affine_inverse() * c.war.me()


func step(dt: float) -> void:
	_t += dt
	_want_for -= dt
	var me := _mine()
	if _want_for < 0.0:
		_want_for = randf_range(5.0, 11.0)
		_want = clampf(atan2(-me.x, -(me.z + 430.0)), -0.55, 0.55) if me.length() < 2500.0 and randf() < 0.7 else randf_range(-0.4, 0.4)
	_look = lerpf(_look, _want, 1.0 - exp(-0.5 * dt))
	_head.rotation = Vector3(sin(_t * 0.23) * 0.05, _look, sin(_t * 0.17) * 0.03)
	_head.position = NECK + Vector3(0, sin(_t * 0.31) * 7.0, sin(_t * 0.13) * 14.0)
	var blink := pow(maxf(sin(_t * 0.53), 0.0), 60.0)
	for i in 2: _lids[i].rotation.z = lerpf(0.75 if i else -0.75, -0.9 if i else 0.9, blink)
	for i in 4:
		var beat := sin(_t * 0.85 + (0.0 if i < 2 else 1.7))
		var e := -1.0 if i % 2 == 0 else 1.0
		_legs[i].rotation = Vector3(beat * 0.10, -e * (0.45 if i < 2 else -0.7) + e * beat * 0.42, e * (0.05 + 0.16 * cos(_t * 0.85)))
	_sing -= dt
	if _sing < 0.0:
		_sing = randf_range(35.0, 80.0)
		if me.length() < 5000.0: c.war.fx.heard.append(["whale", site.node.transform * (_head.transform * Vector3(0, 10, -250)), 2.0])
