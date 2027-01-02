class_name Weather
extends Node3D
## Weather that comes and goes: rain, thunderstorms, fog, snow, dust storms, tornadoes and falling stars.
## Bad weather has its own place: fronts some kilometres wide that drift over the planet, so you can see them coming and fly round them.
## Where they are follows from the world and the hour of the real clock, so two friends on one world share it.

# cover: least cloud cover (or most, when negative), haze, sun, wet: how much falls, gale: wind, bolts: lightning, murk: how well it hides you
const KINDS := {
	"fair": {},
	"clear": {"cover": -0.16, "haze": 0.7},
	"rain": {"cover": 0.62, "haze": 3.0, "grey": 0.8, "sun": 0.74, "wet": 0.6, "gale": 0.25, "murk": 0.3, "say": "Rain is coming in"},
	"storm": {"cover": 0.74, "haze": 3.5, "grey": 1.0, "sun": 0.70, "wet": 1.0, "gale": 0.8, "bolts": 1.0, "murk": 0.5, "say": "A thunderstorm is rolling in"},
	"fog": {"cover": 0.45, "haze": 11.0, "grey": 0.9, "sun": 0.85, "murk": 1.0, "say": "Fog.   They lose sight of you sooner"},
	"snow": {"cover": 0.66, "haze": 5.0, "grey": 0.95, "sun": 0.95, "wet": 0.9, "gale": 0.2, "murk": 0.5, "falls": "snow", "say": "It is starting to snow"},
	"dust": {"cover": 0.2, "haze": 13.0, "grey": 0.6, "brown": 1.0, "sun": 0.8, "wet": 0.8, "gale": 1.0, "murk": 0.9, "falls": "dust", "say": "A dust storm.   Hold on to the stick"},
	"stars": {"cover": -0.12, "haze": 0.7, "say": "Stars are falling.   Fly over the glowing ones to pick them up"},
}
const SLOT := 600.0 # seconds each kind of open sky lasts
const BLEND := 60.0 # seconds until a change is nearly complete
const LIFE := 1500.0 # seconds from the birth of a front to its end
const OPEN := ["fair", "clear", "stars"] # skies that belong to the whole world, not to a front
const STONE_PAY := 25
const EYE_PAY := 40

class Meteor:
	var dir: Array
	var h := NAN
	var asked := false
	var t := 0.0
	var time := 5.0
	var back := Vector3.UP
	var node: MeshInstance3D
	var trail: Fx.Trail
	var precious := false

static var forced := "" # for pictures and tests
var player: Player
var star: Galaxy.Star
var storm := Storm.new()
var kind := "fair"
var sky_kind := "fair"
var cover := 0.47
var haze := 1.0
var sun := 1.0
var gale := 0.0
var murk := 0.0
var grey := 0.0 # the blue goes out of the light
var brown := 0.0
var snow := 0.0 # lying on the ground
var wet := 0.0
var _now := {"cover": 0.47, "haze": 1.0, "sun": 1.0, "wet": 0.0, "gale": 0.0, "bolts": 0.0, "murk": 0.0, "grey": 0.0, "brown": 0.0}
var fronts: Array = [] # [{kind, dir, wide, strong}]: see fronts_at
var inside := 0.0 # how deep you are in the front around you
var front := {} # the one you are in
var _look_again := 0.0
var _slot := -1
var _twist_slot := -1
var _clock := 0.0
var _way := Vector3(1, 0, 0.4).normalized()
var meteors: Array[Meteor] = []
var stones: Array = [] # [dir, height, node, seconds left]
var _next_star := 2.0
var _asked: Array[Meteor] = []
var twister: Node3D
var twist_at: Array = []
var twist_h := 0.0
var twist_left := 0.0
var _twist_way := Vector2.RIGHT
var _twist_mat: ShaderMaterial
var _junk: MultiMeshInstance3D
var _rode := 0.0
var _rode_from := 0.0 # how high you were when it caught you
var _paid_eye := false
var _roar := AudioStreamPlayer.new()
static var _hot: StandardMaterial3D
static var _gem: StandardMaterial3D
static var _ball: SphereMesh
static var _beam: CylinderMesh


func setup(p: Player, s: Galaxy.Star) -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE # its sounds stop with the game
	player = p
	star = s
	p.storm = storm
	add_child(storm)
	storm.setup(p)
	_now.cover = s.clouds
	var roar: AudioStreamWAV = (load("res://assets/sounds/twister.wav") as AudioStreamWAV).duplicate()
	roar.loop_mode = AudioStreamWAV.LOOP_FORWARD
	roar.loop_end = int(roar.get_length() * roar.mix_rate)
	_roar.stream = roar
	_roar.volume_linear = 0.0
	add_child(_roar)
	_pick()
	_blend(1000.0) # already here when you arrive
	snow = 1.0 if kind == "snow" else 0.0
	wet = float(_now.wet) if not KINDS[kind].has("falls") else 0.0
	_ground()


## The place on the planet this far from you, in a direction of the world around you.
func _toward(angle: float, far: float) -> Array:
	var d := player.frame.dir_to_planet(Vector3(sin(angle) * far, player.frame.radius, cos(angle) * far))
	var q := [float(d.x), float(d.y), float(d.z)]
	PlanetFrame._normalize(q)
	return q


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"weather_snow", 0.0)
	RenderingServer.global_shader_parameter_set(&"weather_wet", 0.0)


## How likely each kind is on this world.
static func odds(s: Galaxy.Star) -> Dictionary:
	var o := {"fair": 4.0, "clear": 2.0, "rain": 2.0, "storm": 1.6, "fog": 1.0, "stars": 1.0}
	match s.kind:
		"amber": o.merge({"dust": 3.0, "rain": 0.4, "storm": 0.6}, true)
		"ember": o.merge({"dust": 1.5, "stars": 2.0, "rain": 0.7}, true)
		"pale": o.merge({"snow": 3.5, "rain": 0.0, "storm": 0.3, "stars": 2.0}, true)
		"ocean": o.merge({"storm": 2.6, "fog": 1.6}, true)
		"teal": o.merge({"rain": 3.0, "fog": 2.0}, true)
		"quiet": o.merge({"snow": 0.8}, true)
		_: o.merge({"snow": 1.0}, true)
	return o


static func kind_at(s: Galaxy.Star, slot: int) -> String:
	if s.storm: return "storm"
	return _draw_lot(s, slot, true)


## Where the weather is now. A front is born, grows, drifts along and fades, and then the next one comes somewhere else.
static func fronts_at(s: Galaxy.Star, time: float) -> Array:
	var out := []
	if s.storm or s.clouds <= 0.0: return out
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + s.number
	var many := rng.randi_range(1, 2) if s.radius < 5000.0 else rng.randi_range(4, 7)
	for i in many:
		var t := time / LIFE + float(i) / many
		var born := floori(t)
		var age := t - born
		rng.seed = hash([s.number, i, born])
		var at := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var axis := at.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
		var wide := minf(rng.randf_range(7000.0, 13000.0), s.radius * 0.6)
		at = at.rotated(axis, (age - 0.5) * LIFE * rng.randf_range(4.0, 12.0) / s.radius)
		out.append({"kind": _draw_lot(s, hash([i, born]), false), "dir": at, "wide": wide, "strong": smoothstep(0.0, 0.14, age) * smoothstep(1.0, 0.86, age)})
	return out


static func _draw_lot(s: Galaxy.Star, slot: int, open: bool) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([s.number, slot])
	var o := odds(s)
	for k: String in o.keys(): if (k in OPEN) != open: o.erase(k)
	var sum := 0.0
	for k: String in o: sum += o[k]
	var x := rng.randf() * sum
	for k: String in o:
		x -= o[k]
		if x < 0.0: return k
	return o.keys()[0]


func _pick() -> bool: # true when it changed
	var was := kind
	if forced != "": kind = "storm" if forced == "tornado" else forced
	elif not Galaxy.keep: kind = "storm" if star.storm else "fair"
	else:
		_slot = int(Time.get_unix_time_from_system() / SLOT)
		sky_kind = kind_at(star, _slot)
		_find()
		kind = String(front.kind) if inside > 0.3 else sky_kind
	return kind != was


## Which front are you in, and how deep?
func _find() -> void:
	fronts = fronts_at(star, Time.get_unix_time_from_system())
	inside = 0.0
	front = {}
	var up := player.frame.up_dir()
	for x: Dictionary in fronts:
		var s: float = x.strong * smoothstep(x.wide, x.wide * 0.55, up.angle_to(x.dir) * star.radius)
		if s > inside:
			inside = s
			front = x


## For air.glsl: the four nearest, in the world around you.
func in_the_air() -> Array:
	var f := player.frame
	var up := f.up_dir()
	var near := fronts.filter(func(x: Dictionary) -> bool: return x.strong > 0.02 and float(KINDS[x.kind].get("cover", 0.0)) > 0.0)
	near.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.dir.dot(up) > b.dir.dot(up))
	return near.slice(0, 4).map(func(x: Dictionary) -> Array:
		var r := f.radius + storm.base
		return [f.to_world(x.dir.x * r, x.dir.y * r, x.dir.z * r), x.wide, lerpf(star.clouds, maxf(float(KINDS[x.kind].cover), star.clouds), x.strong), x.strong * float(KINDS[x.kind].get("wet", 0.35))])


func _goal(k: Dictionary) -> Dictionary:
	var c := float(k.get("cover", 0.0))
	return {"cover": star.clouds if c == 0.0 else (maxf(c, star.clouds) if c > 0.0 else maxf(star.clouds + c, 0.0)), "haze": k.get("haze", 1.0), "sun": k.get("sun", 1.0), "wet": k.get("wet", 0.0), "gale": k.get("gale", 0.0), "bolts": k.get("bolts", 0.0), "murk": k.get("murk", 0.0), "grey": k.get("grey", 0.0), "brown": k.get("brown", 0.0)}


func _blend(dt: float) -> void:
	var k: Dictionary = KINDS[kind]
	var goal := _goal(k)
	if not fronts.is_empty(): # the open sky, and as much of the front as you are in
		goal = _goal(KINDS[sky_kind])
		if inside > 0.0:
			k = KINDS[front.kind]
			var deep := _goal(k)
			for x: String in goal: if x != "cover": goal[x] = lerpf(float(goal[x]), float(deep[x]), inside) # its clouds are drawn where it is
	var f := 1.0 - exp(-dt * 3.0 / BLEND)
	for x: String in goal: _now[x] = lerpf(_now[x], float(goal[x]), f)
	cover = _now.cover
	haze = _now.haze
	sun = _now.sun
	gale = _now.gale
	murk = _now.murk
	grey = _now.grey
	brown = _now.brown
	storm.falls = String(k.get("falls", "rain")) if float(k.get("wet", 0.0)) > 0.0 else storm.falls
	storm.much = float(_now.wet) if float(_now.wet) > 0.02 else 0.0
	storm.bolts = float(_now.bolts)


func _ground() -> void:
	RenderingServer.global_shader_parameter_set(&"weather_snow", snow)
	RenderingServer.global_shader_parameter_set(&"weather_wet", wet)


func update(dt: float, moved: Vector3) -> void:
	_clock += dt
	if _pick() and KINDS[kind].has("say") and player.campaign and player.campaign.said_for <= 0.0 and player.campaign.raid() == null:
		player.campaign.say(KINDS[kind].say, 6.0)
	_blend(dt)
	snow = move_toward(snow, 1.0 if kind == "snow" else 0.0, dt / 55.0)
	wet = move_toward(wet, float(_now.wet) if storm.falls == "rain" else 0.0, dt / (12.0 if storm.falls == "rain" and storm.much > 0.0 else 50.0))
	_ground()
	storm.update(dt, moved)
	# ---- wind: gusts that push and shake, strongest under the clouds
	var f := player.flight
	var thick := clampf(1.0 - (f.altitude - storm.base * 1.5) / storm.base, 0.0, 1.0)
	var gust := maxf(sin(_clock * 0.71) * sin(_clock * 0.23 + 1.0) + 0.25 * sin(_clock * 2.3), 0.0)
	f.gale = gale * thick
	f.push = _way.rotated(Vector3.UP, sin(_clock * 0.05)) * gust * 5.0 * gale * thick
	_step_twister(dt)
	_step_stars(dt, moved)


# ------------------------------------------------------------------ tornadoes

const TOP := 260.0

func _make_twister() -> void:
	twister = Node3D.new()
	add_child(twister)
	var high := storm.base * 1.12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 48
	var n := 40
	for j in rows:
		for i in n:
			for q: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j + 1), Vector2i(i + 1, j), Vector2i(i, j), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]:
				var v := q.y / float(rows)
				var r := wide(v)
				var a := TAU * q.x / n
				st.set_uv(Vector2(q.x / float(n), v))
				st.set_normal(Vector3(cos(a), -0.2, sin(a)).normalized())
				st.add_vertex(Vector3(cos(a) * r, v * high, sin(a) * r))
	_twist_mat = ShaderMaterial.new()
	_twist_mat.shader = load("res://src/world/twister.gdshader")
	for inner in 2: # a dense core and a ragged cloak round it
		var m := MeshInstance3D.new()
		m.mesh = st.commit() if inner == 0 else (twister.get_child(0) as MeshInstance3D).mesh
		m.material_override = _twist_mat
		m.set_instance_shader_parameter(&"cloak", float(inner))
		m.scale = Vector3(1, 1, 1) if inner == 0 else Vector3(1.7, 0.96, 1.7)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.extra_cull_margin = 200.0
		twister.add_child(m)
	# planks, rocks and trees going round
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 0.35, 2.6)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = 260
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in mm.instance_count: mm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU).scaled(Vector3.ONE * rng.randf_range(0.4, 2.2)), Vector3.ZERO))
	_junk = MultiMeshInstance3D.new()
	_junk.multimesh = mm
	var jm := ShaderMaterial.new()
	jm.shader = load("res://src/world/twister_junk.gdshader")
	_junk.material_override = jm
	_junk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_junk.custom_aabb = AABB(Vector3(-300, -20, -300), Vector3(600, 700, 600))
	twister.add_child(_junk)
	var dust := Wreck.puffs(90, 3.0, [[0.0, Color(0.30, 0.26, 0.21, 0.0)], [0.2, Color(0.30, 0.26, 0.21, 0.55)], [1.0, Color(0.36, 0.33, 0.29, 0)]], 40.0, 8.0, 34.0, Vector2(8, 26), 80.0, Vector3(0, 3, 0), false)
	dust.local_coords = true
	twister.add_child(dust)


## The funnel: narrow on the ground, opening into the clouds. v from 0 to 1.
static func wide(v: float) -> float:
	return 16.0 + 26.0 * v + (TOP - 42.0) * pow(v, 4.5)


## Starts one some way ahead of you, clear of the towns.
func twist(far := 3200.0) -> void:
	var f := player.flight
	var a := atan2(f.vel.x, f.vel.z)
	for go in 12:
		var b := a + randf_range(-0.6, 0.6) * (1.0 + go * 0.4)
		var q := _toward(b, far)
		twist_at = q
		if player.campaign == null or player.campaign.sites.all(func(s: Campaign.Site) -> bool: return player.campaign._apart(q, s.dir) > s.pad + 1200.0): break
	twist_h = maxf(f.ground, 0.0)
	twist_left = 130.0
	_twist_way = Vector2.from_angle(randf() * TAU)
	_paid_eye = false
	_rode = 0.0
	if twister == null: _make_twister()
	if player.campaign: player.campaign.say("Tornado!   Fly into it and it carries you to the top.  Afterburner breaks you out", 6.0)


func twist_place() -> Vector3:
	var r := player.frame.radius + twist_h
	return player.frame.to_world(twist_at[0] * r, twist_at[1] * r, twist_at[2] * r)


func _step_twister(dt: float) -> void:
	if kind in ["storm", "dust"] and gale > 0.6 and twist_left <= 0.0 and player.flight.mode == Flight.Mode.FLY and player.flight.altitude < storm.base * 1.5 and dt > 0.0:
		if forced == "tornado" and _twist_slot != 0:
			_twist_slot = 0
			twist(1700.0)
		elif Galaxy.keep and _twist_slot != _slot and randf() < dt / 60.0:
			_twist_slot = _slot
			twist()
	if twist_left <= 0.0:
		if twister: twister.visible = false
		if _roar.playing: _roar.stop()
		return
	twist_left -= dt
	var at := twist_place()
	var here := Unit.spot(player.frame, twist_at, _twist_way.x * 13.0 * dt, _twist_way.y * 13.0 * dt, 0.0)
	PlanetFrame._normalize(here)
	twist_at = here
	_twist_way = _twist_way.rotated(sin(_clock * 0.3) * 0.25 * dt)
	var grown := clampf(minf((130.0 - twist_left) / 7.0, twist_left / 9.0), 0.0, 1.0)
	twister.visible = true
	twister.position = at
	var up := (at + Vector3(0, player.frame.radius, 0)).normalized()
	twister.basis = Basis(Quaternion(Vector3.UP, up)).scaled(Vector3(lerpf(0.25, 1.0, grown), 1.0, lerpf(0.25, 1.0, grown)))
	_twist_mat.set_shader_parameter(&"grown", grown)
	_twist_mat.set_shader_parameter(&"day", (storm.daylight.x + storm.daylight.y + storm.daylight.z) / 3.0)
	var me := player.war.me()
	var far := Vector2(me.x - at.x, me.z - at.z).length()
	if not _roar.playing: _roar.play()
	_roar.volume_linear = clampf(1.0 - far / 2600.0, 0.0, 1.0) ** 2 * 0.8 * grown * (0.0 if player.parked else 1.0)
	# ---- what it does to you
	var f := player.flight
	var high := storm.base * 1.12
	var y := me.y - at.y
	if f.mode == Flight.Mode.FLY and y < high * 1.05 and y > -5.0 and far < 750.0:
		var r := wide(clampf(y / high, 0.0, 1.0)) + 20.0
		var k := clampf(1.0 - (far - r) / (650.0 - minf(r, 300.0)), 0.0, 1.0) * grown
		var inward := Vector3(at.x - me.x, 0, at.z - me.z).normalized()
		var round_ := inward.cross(Vector3.UP)
		f.push += (inward * 17.0 + round_ * 24.0) * k * k
		f.gale = maxf(f.gale, k * 1.6)
		if far < r + (220.0 if _rode > 0.0 and not f.boosting else 120.0): # close round it the air rises too, and it holds on to you
			if not f.boosting: # it carries you round; the afterburner breaks you out
				var flow := round_ * 95.0 + inward * clampf((far - r - 25.0) * 0.9, -40.0, 90.0)
				var ease_ := 1.0 - exp(-4.0 * dt)
				f.vel = Vector3(lerpf(f.vel.x, flow.x, ease_), lerpf(f.vel.y, maxf(f.vel.y, 62.0), ease_), lerpf(f.vel.z, flow.z, ease_))
			f.push += Vector3.UP * (30.0 if f.vel.y < 62.0 else 9.8)
			f.fuel = minf(f.fuel + dt * 0.5, 1.0)
			if _rode == 0.0: _rode_from = y
			_rode += dt
			if far < r and randf() < dt * 1.5 and player.hull > 40.0: player.hurt(2.0, me + round_ * 20.0) # planks; never enough to bring you down
			if not _paid_eye and _rode > 2.5 and y > _rode_from + 250.0: # it may throw you out before the top
				_paid_eye = true
				player.war.refill()
				player.earn(EYE_PAY, "Rode a tornado")
				player.sound.chime(9)
	# ---- and to anybody else
	for u in player.war.units.duplicate():
		if u.alive and u.falling < 0.0 and not u.remote and u.spec.move in ["air", "land", "sea"] and u.team != Unit.Team.LOCALS and Vector2(u.pos.x - at.x, u.pos.z - at.z).length() < 70.0: player.war.hurt_unit(u, 60.0 * dt, Unit.Team.RAIDERS)


# ------------------------------------------------------------------ falling stars

func _looks() -> void:
	if _hot: return
	_hot = StandardMaterial3D.new()
	_hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hot.albedo_color = Color(30.0, 17.0, 7.0)
	_gem = StandardMaterial3D.new()
	_gem.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_gem.albedo_color = Color(0.6, 2.6, 4.2)
	_ball = SphereMesh.new()
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 12
	_ball.rings = 6
	_beam = CylinderMesh.new()
	_beam.top_radius = 0.15
	_beam.bottom_radius = 0.7
	_beam.height = 160.0
	_beam.radial_segments = 8


func fall(far: float, angle: float, precious := false) -> void:
	_looks()
	var m := Meteor.new()
	m.dir = _toward(angle, far)
	m.back = Vector3(randf_range(-0.9, 0.9), 1.0, randf_range(-0.9, 0.9)).normalized()
	m.time = randf_range(4.0, 6.0)
	m.precious = precious
	meteors.append(m)


func wanted_probes(most: int) -> Array[Vector3]:
	_asked.clear()
	var out: Array[Vector3] = []
	for m in meteors:
		if is_nan(m.h) and out.size() < most:
			out.append(Vector3(m.dir[0], m.dir[1], m.dir[2]))
			_asked.append(m)
	return out


func got_probes(p: PackedFloat32Array, from: int) -> void:
	for i in _asked.size():
		if from + i < p.size(): _asked[i].h = maxf(p[from + i], 0.0)
	_asked.clear()


func _spot(dir: Array, h: float) -> Vector3:
	var r := player.frame.radius + h
	return player.frame.to_world(dir[0] * r, dir[1] * r, dir[2] * r)


func _step_stars(dt: float, _moved: Vector3) -> void:
	if kind == "stars" and player.flight.altitude < 9000.0:
		_next_star -= dt
		if _next_star <= 0.0:
			_next_star = randf_range(1.0, 4.5)
			var ahead := atan2(player.flight.vel.x, player.flight.vel.z) + randf_range(-1.0, 1.0)
			fall(randf_range(900.0, 5500.0), ahead, randf() < 0.45 and stones.size() < 4)
	var fx := player.war.fx
	for i in range(meteors.size() - 1, -1, -1):
		var m := meteors[i]
		if is_nan(m.h): continue
		m.t += dt
		if m.node == null:
			m.node = MeshInstance3D.new()
			m.node.mesh = _ball
			m.node.material_override = _hot
			m.node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m.node)
			m.trail = fx.trail(13.0, 3.0, Color(0.85, 0.66, 0.5, 0.75), 3.0, 7.0)
		var end := _spot(m.dir, m.h)
		var at := end + m.back * (m.time - m.t) * 1100.0
		m.node.position = at
		m.node.scale = Vector3.ONE * clampf(at.distance_to(player.cam.position) * 0.0022, 3.5, 14.0)
		fx.feed(m.trail, at, dt)
		if m.t < m.time: continue
		m.trail.on = false
		m.node.queue_free()
		meteors.remove_at(i)
		var sea := m.h < 1.0
		fx.boom("splash" if sea else "ground", end, 3.5)
		if not sea:
			fx.boom("huge", end, 0.45)
			fx.rubble(end, 1.6)
			fx.blaze(end, 25.0, 1.3)
		if m.precious and not sea: _leave(m.dir, m.h)
	var me := player.war.me()
	for i in range(stones.size() - 1, -1, -1):
		var s: Array = stones[i]
		s[3] -= dt
		var at := _spot(s[0], s[1])
		var n: Node3D = s[2]
		n.position = at
		n.basis = Basis(Quaternion(Vector3.UP, (at + Vector3(0, player.frame.radius, 0)).normalized()))
		var got := Vector2(at.x - me.x, at.z - me.z).length() < 70.0 and absf(me.y - at.y) < 130.0 and player.flight.mode != Flight.Mode.WRECKED and player.rewinding <= 0.0
		if got:
			player.earn(STONE_PAY, "Star stone")
			player.sound.chime(7)
		if got or s[3] <= 0.0:
			n.queue_free()
			stones.remove_at(i)


func _leave(dir: Array, h: float) -> void:
	var n := Node3D.new()
	for part: Array in [[_ball, 2.4, 1.5], [_beam, 1.0, 80.0]]:
		var m := MeshInstance3D.new()
		m.mesh = part[0]
		m.scale = Vector3.ONE * float(part[1])
		m.position.y = part[2]
		m.material_override = _gem
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(m)
	add_child(n)
	stones.append([dir, h, n, 150.0])


## For the display.
func marks() -> Array:
	return stones.map(func(s: Array) -> Array: return [_spot(s[0], s[1]) + Vector3(0, 12, 0), "Star stone"]) # for the radar and the planet map
