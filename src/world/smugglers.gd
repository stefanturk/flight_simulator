class_name Smugglers
extends Node3D
## The Crooked Parrot, a flying galleon, and the Night Market, a raft under patched balloons. Over a few worlds at a time, and elsewhere
## half an hour later. Hold the down arrow beside them and you hang in the air and trade.

const NEAR := 230.0

var player: Player
var kind := ""
var site := Campaign.Site.new() # what the shop sees
var at := [0.0, 1.0, 0.0]
var height := 900.0
var near := false
var trading := false
var _era := -1
var _busy := false
var _axes := Basis.IDENTITY
var _told := false
var _hailed := false
var _bought := 0
var _up := 0.0 # they leave when you shoot at them
var _t := 0.0
var _body: Node3D
var _sway: Array[Node3D] = []
var forced := ""


func setup(p: Player) -> void:
	player = p
	site.kind = "smuggler"
	await _arrive()


func _arrive() -> void:
	_era = Shop.era()
	_told = false
	_hailed = false
	_up = 0.0
	kind = forced if forced != "" else Goods.over(Galaxy.here)
	visible = false
	for n in get_children(): n.queue_free()
	_sway.clear()
	_body = null
	if player.war.warden: kind = ""
	if kind == "": return
	_busy = true
	site.form = kind
	site.title = "The Crooked Parrot" if kind == "ship" else "The Night Market"
	var c := player.campaign
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base")
	var rng := RandomNumberGenerator.new()
	rng.seed = Galaxy.here * 131 + _era * 17 + 3
	var from: Array = (towns[rng.randi() % towns.size()] as Campaign.Site).dir if not towns.is_empty() else [0.0, 1.0, 0.0]
	var a := rng.randf() * TAU
	var d := minf(rng.randf_range(3200.0, 6500.0), player.frame.radius * 0.7)
	at = Unit.spot(player.frame, from, sin(a) * d, cos(a) * d, 0.0)
	PlanetFrame._normalize(at)
	var up := Vector3(at[0], at[1], at[2])
	var side := up.cross(Vector3(0.31, 0.2, 0.93)).normalized().rotated(up, a)
	_axes = Basis(side, up, side.cross(up)).orthonormalized()
	var ask := PackedVector3Array()
	for i in 9:
		var q := Unit.spot(player.frame, at, sin(i * 0.8) * 90.0 * i, cos(i * 0.8) * 90.0 * i, 0.0)
		PlanetFrame._normalize(q)
		ask.append(Vector3(q[0], q[1], q[2]))
	var high := 0.0
	for h: float in await c._probe(ask): high = maxf(high, h)
	height = high + (620.0 if kind == "ship" else 480.0) + (700.0 if c.metro else 0.0)
	_body = Node3D.new()
	add_child(_body)
	if kind == "ship": _ship(rng)
	else: _raft(rng)
	_busy = false


func place() -> Vector3:
	var h := player.frame.radius + height + _up * _up * 14.0
	return player.frame.to_world(at[0] * h, at[1] * h, at[2] * h)


func open() -> bool:
	return kind != "" and not _busy and _body != null and _up == 0.0


func update(dt: float) -> void:
	_t += dt
	var p := player
	near = false
	if _busy or p.rewinding > 0.0: return
	if _body == null:
		if Shop.era() != _era: _arrive()
		return
	var where := place()
	var me := p.war.me()
	var far := where.distance_to(me)
	if Shop.era() != _era and far > 7000.0:
		_arrive()
		return
	visible = far < 26000.0
	_body.transform = Transform3D(p.frame.basis() * _axes * Basis.from_euler(Vector3(sin(_t * 0.31) * 0.035, 0, sin(_t * 0.43) * 0.05)), where + Vector3(0, sin(_t * 0.5) * 2.5, 0))
	for i in _sway.size(): _sway[i].rotation.z = sin(_t * 0.7 + i * 1.3) * 0.06
	if _up > 0.0:
		_up += dt
		if _up > 25.0:
			_body.queue_free()
			_body = null
			kind = ""
		return
	if far < 9000.0 and not _told:
		_told = true
		p.campaign.say("Black sails ahead.  Pirates, by the look of it" if kind == "ship" else "A lot of lanterns, hanging in the air where no town should be", 7.0)
	if p.flight.mode == Flight.Mode.WRECKED: return
	if far < 160.0 and _hits(_body.transform.affine_inverse() * me):
		p.flight.wreck("Flew into a pirate ship" if kind == "ship" else "Flew into the soup stall")
		return
	if far < 1500.0:
		for r: Array in p.guns.touches():
			if (r[0] as Vector3).distance_to(where) < 46.0:
				_up = 0.01
				p.campaign.say("\"No shooting in the shop!\"      They leave.  Look again in half an hour", 7.0)
				p.sound.chime(0)
				return
	near = far < NEAR and p.flight.mode == Flight.Mode.FLY and p.campaign.raid() == null
	if far < 900.0 and not _hailed and near == false:
		_hailed = true
		p.campaign.say("\"Ahoy!  Hold the down arrow beside us and stop.  We never met\"" if kind == "ship" else "\"Psst.  Hold the down arrow and stop here.  Everything fell off a spaceship\"", 8.0)
	if near: p.flight.hover = true
	elif not p.flight.hovering: p.flight.hover = int(Galaxy.upgrades.get("hover", 0)) > 0
	var was := trading
	trading = near and p.flight.hovering
	if was and not trading:
		if _bought > 0 and randf() < 0.25 and p.campaign.trouble() == "" and not (p.net and p.net.linked()):
			p.law.alarm(p, 1)
			p.campaign.say("Somebody told the police what you bought", 6.0)
		_bought = 0


func sold() -> void:
	_bought += 1


func _hits(l: Vector3) -> bool:
	if kind == "ship": return absf(l.x) < 10.0 and absf(l.z) < 36.0 and l.y > -13.0 and l.y < 8.0 or absf(l.x) < 2.0 and absf(l.z) < 24.0 and l.y < 44.0 and l.y > 0.0
	return absf(l.x) < 36.0 and absf(l.z) < 36.0 and l.y > -5.0 and l.y < 9.0 or Vector2(l.x, l.z).length() < 30.0 and l.y > 28.0 and l.y < 66.0


# ------------------------------------------------------------------ what they look like

static func _mat(c: Color, rough := 0.8, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = glow
	return m


static func _wood() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform vec3 tone : source_color = vec3(0.23, 0.12, 0.055);
varying vec3 p;
float h(float x) { return fract(sin(x * 91.7) * 43758.5); }
float n(vec2 x) { vec2 i = floor(x), f = fract(x); f = f * f * (3.0 - 2.0 * f); float a = dot(i, vec2(1.0, 57.0)); return mix(mix(h(a), h(a + 1.0), f.x), mix(h(a + 57.0), h(a + 58.0), f.x), f.y); }
void vertex() { p = VERTEX; }
void fragment() {
	float across = abs(NORMAL.y) > 0.0 ? p.y + p.x * 0.55 : p.x;
	float board = floor(across / 0.62), e = fract(across / 0.62);
	float along = p.z / 5.0 + h(board) * 7.0;
	float seam = smoothstep(0.0, 0.07, min(e, 1.0 - e)) * smoothstep(0.0, 0.012, min(fract(along), 1.0 - fract(along)));
	float grain = n(vec2(p.z * 0.9, across * 9.0)) * 0.6 + n(vec2(p.z * 3.0, across * 26.0)) * 0.4;
	ALBEDO = tone * (0.55 + 0.75 * h(board + floor(along) * 13.0)) * (0.55 + 0.8 * grain) * mix(0.25, 1.0, seam);
	ROUGHNESS = 0.82;
}"""
	return m


func _add(mesh: Mesh, m: Material, pos: Vector3, turn := Vector3.ZERO, size := Vector3.ONE, to: Node3D = null) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = pos
	n.rotation = turn
	n.scale = size
	var big := mesh.get_aabb().size * size
	if maxf(big.x, maxf(big.y, big.z)) < 3.5: # small things need no shadow, and nobody sees them from afar
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.visibility_range_end = 1400.0
	(to if to else _body).add_child(n)
	return n


static func _rod(r: float, long: float, thin := 1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.bottom_radius = r
	c.top_radius = r * thin
	c.height = long
	c.radial_segments = 10
	c.rings = 1
	return c


static func _ball(r := 1.0) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 24
	s.rings = 14
	return s


static func _sheet(at_: Callable, n: int, m: int) -> ArrayMesh: # a surface over u, v
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in m + 1:
		for i in n + 1:
			st.set_uv(Vector2(i / float(n), j / float(m)))
			st.add_vertex(at_.call(i / float(n), j / float(m)))
	for j in m:
		for i in n:
			var k := j * (n + 1) + i
			for q: int in [k, k + 1, k + n + 2, k, k + n + 2, k + n + 1]: st.add_index(q)
	st.generate_normals()
	return st.commit()


func _lantern(pos: Vector3, tone: Color, r := 0.7) -> void:
	_add(_ball(r), _mat(tone, 0.5, 0.5), pos).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _sign(text: String, pos: Vector3, turn: float, size: float, tone: Color) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = 96
	l.pixel_size = size / 96.0
	l.modulate = tone
	l.outline_modulate = Color(0.05, 0.02, 0.01)
	l.outline_size = 22
	l.double_sided = false
	l.position = pos
	l.rotation.y = turn
	_body.add_child(l)


func _ship(rng: RandomNumberGenerator) -> void: # bow toward -z, deck at y = 0
	var wood := _wood()
	var dark := _wood()
	dark.set_shader_parameter(&"tone", Vector3(0.10, 0.055, 0.03))
	# half as wide, keel depth, rail height, along the ship
	var wide := func(v: float) -> float: return 9.5 * pow(sin(clampf(v * 0.90 + 0.02, 0.0, 1.0) * PI * 0.62 + 0.02), 0.62)
	var rail := func(v: float) -> float: return 1.6 + 7.5 * pow(maxf(v - 0.62, 0.0) / 0.38, 1.4) + 4.5 * pow(maxf(0.22 - v, 0.0) / 0.22, 1.6)
	_add(_sheet(func(u: float, v: float) -> Vector3:
		var a := (u - 0.5) * PI
		var w: float = wide.call(v)
		var deep := 11.0 * pow(sin(clampf(v + 0.12, 0.0, 1.0) * PI * 0.72), 0.7)
		var top: float = rail.call(v)
		var y := lerpf(top, -deep, pow(cos(a), 0.62))
		return Vector3(signf(a) * w * pow(absf(sin(a)), 0.55), y, lerpf(-36.0, 34.0, v)), 28, 40), wood, Vector3.ZERO)
	_add(_sheet(func(u: float, v: float) -> Vector3: return Vector3((u - 0.5) * 2.0 * float(wide.call(v)) * 0.97, float(rail.call(v)) - 1.5, lerpf(-35.5, 34.0, v)), 6, 40), dark, Vector3.ZERO)
	var stern := BoxMesh.new()
	stern.size = Vector3(15.0, 12.0, 1.2)
	_add(stern, wood, Vector3(0, 3.0, 34.0))
	for i in 5: # warm windows at the back
		var pane := BoxMesh.new()
		pane.size = Vector3(1.9, 2.4, 0.3)
		_add(pane, _mat(Color(0.9, 0.42, 0.10), 0.3, 0.35), Vector3((i - 2) * 2.7, 4.6, 34.7))
	_sign("DEFINITELY NOT PIRATES", Vector3(0, 0.4, 34.75), 0.0, 1.15, Color(1.0, 0.8, 0.35))
	var brass := _mat(Color(0.75, 0.48, 0.14), 0.3)
	brass.metallic = 0.8
	for s: float in [-1.0, 1.0]:
		for i in 6: _add(_rod(0.55, 4.0, 0.8), brass, Vector3(s * 9.6, -1.6, -13.0 + i * 6.0), Vector3(0, 0, -s * PI * 0.5))
		for v: float in [0.06, 0.3, 0.5, 0.7, 0.95]: _lantern(Vector3(s * float(wide.call(v)), float(rail.call(v)) + 0.9, lerpf(-36.0, 34.0, v)), Color(1.0, 0.55, 0.18), 0.55)
	_add(_rod(0.5, 22.0, 0.4), dark, Vector3(0, 8.5, -44.0), Vector3(-1.15, 0, 0))
	# masts and black sails, bellied by a wind nobody else feels
	var cloth := ShaderMaterial.new()
	cloth.shader = Shader.new()
	cloth.shader.code = """shader_type spatial;
render_mode cull_disabled;
uniform float skull = 0.0;
float ball(vec2 p, vec2 c, vec2 r) { return length((p - c) / r) - 1.0; }
void fragment() {
	vec2 p = (UV - vec2(0.5, 0.46)) * vec2(3.4, 2.4);
	float weave = 0.85 + 0.15 * sin(UV.x * 420.0) * sin(UV.y * 300.0);
	float seam = smoothstep(0.0, 0.012, abs(fract(UV.x * 5.0) - 0.5));
	vec3 c = vec3(0.022, 0.02, 0.026) * weave * mix(0.5, 1.0, seam);
	if (skull > 0.5) {
		float head = min(ball(p, vec2(0.0, -0.12), vec2(0.52, 0.48)), max(abs(p.x) - 0.27, abs(p.y - 0.42) - 0.2));
		float holes = min(min(ball(p, vec2(-0.21, -0.08), vec2(0.15, 0.17)), ball(p, vec2(0.21, -0.08), vec2(0.15, 0.17))), ball(p, vec2(0.0, 0.18), vec2(0.06, 0.09)));
		float teeth = max(abs(fract(p.x * 9.0) - 0.5) - 0.06, abs(p.y - 0.48) - 0.12);
		vec2 q = p - vec2(0.0, 0.72);
		float bones = 1e3;
		for (float s = -1.0; s < 2.0; s += 2.0) { vec2 d = normalize(vec2(1.0, 0.36 * s)); float a = dot(q, d); bones = min(bones, max(abs(dot(q, vec2(-d.y, d.x))) - 0.055, abs(a) - 0.8)); for (float e = -1.0; e < 2.0; e += 2.0) bones = min(bones, length(q - d * 0.82 * e) - 0.11); }
		float on = max(step(head, 0.0) * step(0.0, holes) * step(0.0, teeth), step(bones, 0.0));
		on = max(on, step(length(p - vec2(-0.21, -0.08)), 0.0));
		c = mix(c, vec3(0.62, 0.58, 0.48) * weave, on);
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
	BACKLIGHT = vec3(0.05);
}"""
	var plain := cloth.duplicate() as ShaderMaterial
	cloth.set_shader_parameter(&"skull", 1.0)
	for m: Array in [[-18.0, 38.0], [2.0, 46.0], [20.0, 34.0]]:
		_add(_rod(0.75, m[1], 0.5), dark, Vector3(0, float(m[1]) * 0.5, m[0]))
		for i in 2:
			var w := (23.0 if i == 0 else 16.0) * float(m[1]) / 46.0
			var h := (16.0 if i == 0 else 11.0) * float(m[1]) / 46.0
			var y := (0.32 if i == 0 else 0.73) * float(m[1])
			var piv := Node3D.new()
			piv.position = Vector3(0, y + h * 0.5, m[0])
			_body.add_child(piv)
			_sway.append(piv)
			_add(_rod(0.28, w * 1.06), dark, Vector3.ZERO, Vector3(0, 0, PI * 0.5), Vector3.ONE, piv)
			_add(_sheet(func(u: float, v: float) -> Vector3: return Vector3((u - 0.5) * w * (1.0 + v * 0.12), -v * h, -sin(v * PI * 0.9) * sin(u * PI) * w * 0.24 - 0.5), 14, 10), cloth if i == 0 and m[0] == 2.0 else plain, Vector3.ZERO, Vector3.ZERO, Vector3.ONE, piv)
	_add(_sheet(func(u: float, v: float) -> Vector3: return Vector3(0.6 * sin(u * 7.0) * u, -v * 3.4 + 0.4 * u, u * 6.5), 12, 4), cloth, Vector3(0, 46.0, 2.0))
	# what keeps it up: two green rings nobody asks about
	for z: float in [-17.0, 17.0]:
		var ring := TorusMesh.new()
		ring.inner_radius = 5.2
		ring.outer_radius = 6.4
		_add(ring, _mat(Color(0.04, 0.55, 0.26), 0.4, 0.6), Vector3(0, -13.5, z)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the parrot. It is crooked
	var bird := Node3D.new()
	bird.position = Vector3(0, 10.5, -37.5)
	bird.rotation = Vector3(0.25, 0.0, 0.34)
	_body.add_child(bird)
	_sway.append(bird)
	var red := _mat(Color(0.75, 0.05, 0.03), 0.5)
	var green := _mat(Color(0.05, 0.42, 0.10), 0.5)
	var blue := _mat(Color(0.03, 0.14, 0.60), 0.5)
	var yellow := _mat(Color(0.95, 0.60, 0.05), 0.4)
	_add(_ball(), red, Vector3(0, 0, 0), Vector3(-0.3, 0, 0), Vector3(3.0, 4.2, 3.2), bird)
	_add(_ball(), red, Vector3(0, 5.0, -1.2), Vector3.ZERO, Vector3(2.3, 2.3, 2.4), bird)
	_add(_ball(), yellow, Vector3(0, 4.6, -3.5), Vector3(0.7, 0, 0), Vector3(0.9, 1.7, 1.2), bird)
	for s: float in [-1.0, 1.0]:
		_add(_ball(), green, Vector3(s * 2.8, 0.2, 0.6), Vector3(-0.2, 0, s * 0.25), Vector3(0.8, 3.7, 2.3), bird)
		_add(_ball(), blue, Vector3(s * 2.9, -2.0, 1.4), Vector3(-0.3, 0, s * 0.2), Vector3(0.6, 2.8, 1.5), bird)
		_add(_ball(), _mat(Color(0.95, 0.93, 0.85), 0.3), Vector3(s * 1.7, 5.4, -2.3), Vector3.ZERO, Vector3(0.85, 0.95, 0.85), bird)
	_add(_ball(), _mat(Color(0.01, 0.01, 0.01), 0.1), Vector3(2.0, 5.5, -3.0), Vector3.ZERO, Vector3.ONE * 0.42, bird)
	_add(_rod(1.05, 0.4), _mat(Color(0.02, 0.02, 0.02), 0.7), Vector3(-1.8, 5.45, -2.8), Vector3(PI * 0.5, 0.6, 0), Vector3.ONE, bird) # an eye patch
	_add(_ball(), blue, Vector3(0, -4.6, 3.2), Vector3(0.7, 0, 0), Vector3(0.9, 4.2, 0.6), bird)


func _raft(rng: RandomNumberGenerator) -> void:
	var wood := _wood()
	var tones := [Color(0.42, 0.09, 0.06), Color(0.62, 0.38, 0.10), Color(0.07, 0.25, 0.28), Color(0.25, 0.10, 0.28), Color(0.12, 0.26, 0.11), Color(0.50, 0.20, 0.25)]
	for i in 15: # planks, doors, half a hangar, whatever floats
		var a := i * 2.4
		var d := 7.6 * sqrt(i)
		var deck := BoxMesh.new()
		deck.size = Vector3(rng.randf_range(12, 19), 1.4, rng.randf_range(12, 19))
		_add(deck, wood, Vector3(cos(a) * d, rng.randf_range(-1.2, 0.6), sin(a) * d), Vector3(rng.randf_range(-0.03, 0.03), rng.randf() * TAU, rng.randf_range(-0.03, 0.03)))
		if i == 0: continue
		var tone: Color = tones[i % tones.size()]
		var stall := Node3D.new()
		stall.position = Vector3(cos(a) * d, 0.8, sin(a) * d)
		stall.rotation.y = -a + PI * 0.5
		_body.add_child(stall)
		for q: Vector2 in [Vector2(-3, -2.4), Vector2(3, -2.4), Vector2(-3, 2.4), Vector2(3, 2.4)]: _add(_rod(0.14, 5.0), wood, Vector3(q.x, 2.5, q.y), Vector3.ZERO, Vector3.ONE, stall)
		var roof := PrismMesh.new()
		roof.size = Vector3(6.2, 2.2, 7.6)
		_add(roof, _mat(tone, 0.9), Vector3(0, 5.9, 0), Vector3(0, PI * 0.5, 0), Vector3.ONE, stall)
		var table := BoxMesh.new()
		table.size = Vector3(5.4, 1.5, 1.4)
		_add(table, wood, Vector3(0, 0.8, 1.6), Vector3.ZERO, Vector3.ONE, stall)
		for k in 7: _add(_ball(), _mat(Color.from_hsv(rng.randf(), 0.65, 0.45), 0.4), Vector3(-2.2 + k * 0.72, 1.9, 1.6 + rng.randf_range(-0.3, 0.3)), Vector3.ZERO, Vector3.ONE * rng.randf_range(0.24, 0.42), stall)
		var lamp := _add(_ball(0.5), _mat(tone.lerp(Color(1, 0.8, 0.5), 0.5), 0.4, 0.5), Vector3(0, 4.2, 2.6), Vector3.ZERO, Vector3.ONE, stall)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rope := _mat(Color(0.20, 0.15, 0.09), 0.9)
	for i in 5: # patched balloons
		var a := TAU * i / 5.0
		var mid := Vector3(cos(a) * 18.0, 46.0 + (i % 2) * 7.0, sin(a) * 18.0)
		var patch := ShaderMaterial.new()
		patch.shader = Shader.new()
		patch.shader.code = """shader_type spatial;
uniform vec3 one : source_color;
uniform vec3 two : source_color;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.99, 78.23))) * 43758.5); }
void fragment() {
	float gore = floor(UV.x * 12.0);
	vec2 q = floor(vec2(UV.x * 12.0, UV.y * 9.0)), f = fract(vec2(UV.x * 12.0, UV.y * 9.0));
	vec3 c = mod(gore, 2.0) < 0.5 ? one : two;
	float p = step(0.84, h(q));
	float in_ = step(0.14, f.x) * step(f.x, 0.86) * step(0.14, f.y) * step(f.y, 0.86);
	float stitch = step(0.5, fract((f.x + f.y) * 9.0)) * (step(0.10, f.x) * step(f.x, 0.90) * step(0.10, f.y) * step(f.y, 0.90) - in_);
	c = mix(c, vec3(h(q + 3.0), h(q + 5.0) * 0.7, h(q + 8.0) * 0.6) * 0.7, p * in_);
	c = mix(c, vec3(0.7, 0.65, 0.5), p * stitch);
	ALBEDO = c * (0.75 + 0.25 * smoothstep(0.0, 0.08, min(f.x, 1.0 - f.x)));
	ROUGHNESS = 0.75;
	BACKLIGHT = c * 0.25;
}"""
		patch.set_shader_parameter(&"one", tones[i])
		patch.set_shader_parameter(&"two", tones[(i + 1) % 6].lerp(Color(0.62, 0.55, 0.42), 0.7))
		var bag := _add(_ball(), patch, mid, Vector3(0, i, 0), Vector3(12.5, 15.0, 12.5))
		_sway.append(bag)
		for q in 4:
			var b := a + (q - 1.5) * 0.35
			var foot := Vector3(cos(b) * 27.0, 0.5, sin(b) * 27.0)
			var top := mid - Vector3(0, 13.0, 0)
			var way := top - foot
			_add(_rod(0.12, way.length()), rope, (top + foot) * 0.5, Basis(Quaternion(Vector3.UP, way.normalized())).get_euler())
	for i in 6: # strings of lanterns
		var a := Vector3(cos(i * 1.05) * 30.0, 9.0, sin(i * 1.05) * 30.0)
		var b := Vector3(cos(i * 1.05 + 2.1) * 30.0, 9.0, sin(i * 1.05 + 2.1) * 30.0)
		for k in 9:
			var v := (k + 0.5) / 9.0
			var hang := func(x: float) -> Vector3: return a.lerp(b, x) + Vector3(0, 5.7 - sin(x * PI) * 4.0, 0)
			var one: Vector3 = hang.call(k / 9.0)
			var two: Vector3 = hang.call((k + 1) / 9.0)
			_add(_rod(0.05, one.distance_to(two)), rope, (one + two) * 0.5, Basis(Quaternion(Vector3.UP, (two - one).normalized())).get_euler())
			_lantern(a.lerp(b, v) + Vector3(0, 5.0 - sin(v * PI) * 4.0, 0), [Color(1.0, 0.45, 0.12), Color(1.0, 0.2, 0.25), Color(0.3, 0.9, 0.6), Color(0.5, 0.45, 1.0)][(i + k) % 4], 0.6)
	for i in 4:
		var a := i * PI * 0.5
		_sign(["NOTHING TO SEE HERE", "SOUP", "NO REFUNDS", "ASK FOR BIG LENNY"][i], Vector3(sin(a) * 36.0, 5.5, cos(a) * 36.0), a, 3.0 if i != 1 else 5.0, [Color(1.0, 0.35, 0.6), Color(1.0, 0.8, 0.3), Color(0.4, 1.0, 0.7), Color(0.5, 0.8, 1.0)][i])
