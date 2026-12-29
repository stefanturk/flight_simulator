class_name Storm
extends Node3D
## What falls from the clouds (rain, snow, dust), thunder, and lightning. High up near the clouds it may strike you.
## weather.gd turns it up and down; on a few worlds it never ends.
## A strike hurts, but it fills your missiles, flares and afterburner.

const BOLTS := 3
const WARN := 1.5
const HURT := 26.0

var player: Player
var frame: PlanetFrame
var base := 1300.0 # where the clouds begin
var daylight := Vector3.ONE
var flash := 0.0 # how bright the sky is lit just now
var strikes := 0
var much := 1.0 # how hard it rains, 0 to 1
var bolts := 1.0 # how much lightning
var falls := "rain"
var charge := -1.0 # seconds until it hits you
var _wait := 3.0
var _bolts: Array[MeshInstance3D] = []
var _ages: Array[float] = []
var _next := 0
var _light := DirectionalLight3D.new()
var _rain := MultiMeshInstance3D.new()
var _mat := ShaderMaterial.new()
var _fall := Vector3.ZERO
var _thunder: Array = [] # [seconds until heard, loudness]
var _voice: Array[AudioStreamPlayer] = []
var _voice_n := 0
var _patter := AudioStreamPlayer.new()
var _paint := StandardMaterial3D.new()
var _spot := Vector3.ZERO


func setup(p: Player) -> void:
	player = p
	frame = p.frame
	base = 1300.0 * AirEffect.scale_height(frame.radius) / 4619.0
	_paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.albedo_color = Color(7.0, 7.5, 11.0)
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in BOLTS:
		var m := MeshInstance3D.new()
		m.visible = false
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(m)
		_bolts.append(m)
		_ages.append(9.0)
	_light.light_color = Color(0.72, 0.78, 1.0)
	_light.shadow_enabled = false
	_light.visible = false
	_light.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(_light)
	# streaks in a box that moves with the camera and wraps around
	var streak := BoxMesh.new()
	streak.size = Vector3(0.014, 1.7, 0.014)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = streak
	mm.instance_count = 4200
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in mm.instance_count: mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf(), rng.randf(), rng.randf())))
	_mat.shader = load("res://src/world/rain.gdshader")
	_rain.multimesh = mm
	_rain.material_override = _mat
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.custom_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	add_child(_rain)
	for i in 3:
		var v := AudioStreamPlayer.new()
		v.stream = load("res://assets/sounds/thunder.wav")
		add_child(v)
		_voice.append(v)
	var s: AudioStreamWAV = (load("res://assets/sounds/rain.wav") as AudioStreamWAV).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	_patter.stream = s
	_patter.volume_linear = 0.0
	add_child(_patter)
	_patter.play()


## A jagged ribbon from the clouds to a point, with a few branches.
func _shape(from: Vector3, to: Vector3) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var far := ((from + to) * 0.5 - player.cam.position).length()
	_branch(st, from, to, clampf(far * 0.0045, 1.0, 22.0), 0)
	return st.commit()


func _branch(st: SurfaceTool, from: Vector3, to: Vector3, wide: float, deep: int) -> void:
	var n := 18 if deep == 0 else 8
	var long := from.distance_to(to)
	var way := (to - from) / maxf(long, 0.1)
	var a := way.cross(Vector3(0.3, 0.2, 0.9)).normalized()
	var b := way.cross(a)
	var last := from
	for i in range(1, n + 1):
		var f := float(i) / n
		var p := from.lerp(to, f)
		if i < n: p += (a * randfn(0, 1) + b * randfn(0, 1)) * long * 0.028
		var w := wide * (1.0 if deep == 0 else 1.0 - f * 0.9)
		var side := (p - last).cross((p + last) * 0.5 - player.cam.position).normalized() * w * 0.5
		for v: Vector3 in [last - side, last + side, p + side, last - side, p + side, p - side]: st.add_vertex(v)
		if deep < 2 and i > 2 and i < n - 2 and randf() < 0.22:
			_branch(st, p, p + (way + a * randf_range(-0.9, 0.9) + b * randf_range(-0.9, 0.9)).normalized() * long * randf_range(0.12, 0.3), wide * 0.45, deep + 1)
		last = p


func strike(to: Vector3, from := Vector3.INF) -> void:
	if from == Vector3.INF: from = to + Vector3(randf_range(-300, 300), base + 250.0 - to.y, randf_range(-300, 300))
	var m := _bolts[_next]
	m.mesh = _shape(from, to)
	m.material_override = _paint
	m.position = Vector3.ZERO
	_ages[_next] = 0.0
	_next = (_next + 1) % BOLTS
	strikes += 1
	var far := (to - player.war.me()).length()
	flash = maxf(flash, clampf(1.3 - far / 9000.0, 0.25, 1.0))
	_spot = to
	_thunder.append([far / 900.0, clampf(1.1 - far / 8000.0, 0.15, 1.0)]) # sound is slow, but not that slow here


func update(dt: float, moved: Vector3) -> void:
	var f := player.flight
	flash = maxf(flash - dt * 3.2, 0.0)
	var lit := flash * (0.6 + 0.4 * sin(player.time * 90.0))
	_light.visible = lit > 0.03
	_light.light_energy = lit * 1.6
	if _light.visible: _light.basis = Basis.looking_at((-(_spot + Vector3(0, base * 1.2, 0))).normalized() if _spot.length() > 10.0 else Vector3.DOWN, Vector3.RIGHT)
	for i in BOLTS:
		_ages[i] += dt
		_bolts[i].position -= moved
		_bolts[i].visible = _ages[i] < 0.09 or (_ages[i] > 0.14 and _ages[i] < 0.30)
	for i in range(_thunder.size() - 1, -1, -1):
		_thunder[i][0] -= dt
		if _thunder[i][0] <= 0.0:
			var v := _voice[_voice_n]
			_voice_n = (_voice_n + 1) % _voice.size()
			v.volume_linear = float(_thunder[i][1]) * 0.9
			v.pitch_scale = randf_range(0.8, 1.15)
			v.play()
			_thunder.remove_at(i)
	# rain falls below the clouds, not under water or in space
	var cam := player.cam.position
	var wet := clampf((base * 1.25 - cam.y) / 300.0, 0.0, 1.0) * (1.0 if cam.y > f.water else 0.0) * much
	var drop: Vector3 = {"snow": Vector3(7, -7, 3), "dust": Vector3(38, -2, 16)}.get(falls, Vector3(6, -42, 3))
	_rain.visible = wet > 0.02
	_rain.position = cam
	_fall += drop * dt - moved
	_fall = Vector3(fposmod(_fall.x, 90.0), fposmod(_fall.y, 90.0), fposmod(_fall.z, 90.0))
	var v := drop - (f.vel if f.mode != Flight.Mode.WRECKED else Vector3.ZERO)
	_mat.set_shader_parameter(&"offset", _fall - Vector3(fposmod(cam.x, 90.0), fposmod(cam.y, 90.0), fposmod(cam.z, 90.0)))
	_mat.set_shader_parameter(&"way", v.normalized())
	_mat.set_shader_parameter(&"stretch", clampf(v.length() / 60.0, 0.8, 2.6) * {"snow": 0.07, "dust": 0.5}.get(falls, 1.0))
	_mat.set_shader_parameter(&"thick", {"snow": 2.5, "dust": 1.3}.get(falls, 1.0))
	_mat.set_shader_parameter(&"much", wet)
	_mat.set_shader_parameter(&"tone", {"snow": Color(1.7, 1.75, 1.85), "dust": Color(0.62, 0.45, 0.28)}.get(falls, Color(0.88, 0.95, 1.08)) * ((daylight.x + daylight.y + daylight.z) / 3.0 + 0.05) * (4.2 + flash * 4.0))
	_patter.volume_linear = lerpf(_patter.volume_linear, 0.14 * wet if falls == "rain" else 0.0, 1.0 - exp(-3.0 * dt))
	if bolts < 0.3:
		charge = -1.0
		return
	_wait -= dt
	if _wait <= 0.0:
		_wait = randf_range(1.2, 6.0)
		var a := randf() * TAU
		if randf() < 0.7: a = atan2(-f.vel.x, -f.vel.z) + PI + randf_range(-0.8, 0.8) # mostly where you are looking
		var d := randf_range(900.0, 6500.0)
		var p := Vector3(sin(a) * d, 0, cos(a) * d)
		p.y = -(p.x * p.x + p.z * p.z) / (2.0 * frame.radius)
		strike(p)
	_reach_for_you(dt)


## Near the clouds a charge builds. Dive away in time, or take the hit and the power with it.
func _reach_for_you(dt: float) -> void:
	var f := player.flight
	var able := f.mode != Flight.Mode.WRECKED and player.rewinding <= 0.0 and f.altitude > base * 0.72 and f.altitude < base * 3.2
	if not able:
		charge = -1.0
		return
	if charge < 0.0:
		if randf() < dt / 14.0: charge = WARN
		return
	charge -= dt
	if charge > 0.0: return
	charge = -1.0
	strike(player.war.me(), player.war.me() + Vector3(randf_range(-200, 200), 700, randf_range(-200, 200)))
	player.hurt(minf(HURT, player.hull - 5.0), player.war.me() + Vector3.UP * 50.0) # never the last blow
	player.war.refill()
	f.fuel = 1.0
	if player.campaign: player.campaign.say("Struck by lightning.  Everything is charged", 4.0)
