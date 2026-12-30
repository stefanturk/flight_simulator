class_name ShipSound
extends Node
## Engine, boost, wind, and water, mixed from what the flight model is doing.

var flight: Flight
var air := 1.0
var beam := false # your laser is on
var _loops := {}
var _splash := AudioStreamPlayer.new()
var _splashes: Array[AudioStream] = []
var _muffle: AudioEffectLowPassFilter
var _level := {}
var _shots := AudioStreamPlayer.new()
var _once := AudioStreamPlayer.new()
var _alarm := AudioStreamPlayer.new()
var _hits := AudioStreamPlayer.new()
var _tick := AudioStreamPlayer.new()
var _down := AudioStreamPlayer.new()
var _warn := AudioStreamPlayer.new()
var _bell := AudioStreamPlayer.new()
var world := WorldSound.new() # everything that is not you
var war: War
static var _master := 1.0 # 0 while the main screen shows, then comes up


func _ready() -> void:
	if AudioServer.get_bus_index(&"Outside") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Outside")
		AudioServer.add_bus_effect(AudioServer.bus_count - 1, AudioEffectLowPassFilter.new())
	_muffle = AudioServer.get_bus_effect(AudioServer.get_bus_index(&"Outside"), 0)
	for k: String in ["engine", "boost", "wind", "underwater", "roll", "laser"]:
		var path := "res://assets/sounds/%s.ogg" % k
		if not ResourceLoader.exists(path):
			path = "res://assets/sounds/%s.wav" % k
		var s: AudioStream = load(path).duplicate()
		if s is AudioStreamOggVorbis:
			s.loop = true
		elif s is AudioStreamWAV:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_end = int(s.get_length() * s.mix_rate)
		var p := AudioStreamPlayer.new()
		p.stream = s
		p.volume_linear = 0.0
		p.bus = &"Master" if k == "underwater" else &"Outside"
		add_child(p)
		p.play()
		_loops[k] = p
		_level[k] = 0.0
	for n in ["01", "05", "09"]:
		_splashes.append(load("res://assets/sounds/splash_%s.ogg" % n))
	add_child(_splash)
	_shots.stream = load("res://assets/sounds/gun.wav")
	_shots.max_polyphony = 6
	_shots.volume_linear = 0.35
	_alarm.stream = load("res://assets/sounds/stall.wav")
	_alarm.volume_linear = 0.05
	_alarm.pitch_scale = 0.7
	_hits.stream = load("res://assets/sounds/hit.wav")
	_hits.max_polyphony = 3
	_warn.volume_linear = 0.2
	_tick.stream = load("res://assets/sounds/tick.wav")
	_tick.max_polyphony = 3
	_tick.volume_linear = 0.32
	_down.stream = load("res://assets/sounds/down.wav")
	_down.max_polyphony = 3
	_down.volume_linear = 0.6
	_bell.stream = load("res://assets/sounds/bell.wav")
	_bell.max_polyphony = 4
	_bell.volume_linear = 0.5
	_loud(1.0)
	add_child(world)
	for p: AudioStreamPlayer in [_shots, _once, _alarm, _hits, _warn, _bell, _wheels, _tick, _down]:
		add_child(p)


static func _loud(v: float) -> void:
	_master = v
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.00001)))
	AudioServer.set_bus_mute(0, v <= 0.0)


## The main screen is silent. The first step of a flight brings everything back, gently.
func hush() -> void:
	_loud(0.0)


var _gun := ""

func shot(look: Dictionary) -> void:
	if _gun != look.sound:
		_gun = look.sound
		_shots.stream = load("res://assets/sounds/%s.wav" % _gun)
	_shots.volume_linear = clampf(look.loud, 0.0, 1.0)
	_shots.pitch_scale = float(look.pitch) * randf_range(0.94, 1.06)
	_shots.play()


func hit(much: float) -> void:
	_hits.pitch_scale = randf_range(0.85, 1.2) * (0.7 if much > 15.0 else 1.0)
	_hits.volume_linear = clampf(0.25 + much * 0.03, 0.0, 1.0)
	_hits.play()


## Your shot landed; `down`: that was the last one it needed.
func tick(down: bool) -> void:
	var p := _down if down else _tick
	p.pitch_scale = randf_range(0.96, 1.06)
	p.play()


## One note higher for every gate.
func chime(step: int) -> void:
	_bell.pitch_scale = pow(2.0, [0, 2, 4, 7, 9, 12, 14, 16, 19][clampi(step - 1, 0, 8)] / 12.0) * 0.75
	_bell.play()


## Your missiles have the target.
func locked() -> void:
	_bell.pitch_scale = 2.0
	_bell.play()


var _wheels := AudioStreamPlayer.new()

func _ground(what: String, loud: float) -> void:
	_wheels.stream = load("res://assets/sounds/%s.wav" % what)
	_wheels.volume_linear = loud
	_wheels.pitch_scale = randf_range(0.94, 1.06)
	_wheels.play()


func field() -> void:
	_wheels.stream = load("res://assets/sounds/shield.wav")
	_wheels.volume_linear = 0.45
	_wheels.pitch_scale = randf_range(0.9, 1.15)
	_wheels.play()


func wake() -> void:
	_play("wake", 0.9)


func rewind() -> void:
	world.clear()
	_play("rewind", 0.5)


func _play(what: String, loud: float) -> void:
	_once.stream = load("res://assets/sounds/%s.wav" % what)
	_once.volume_linear = loud
	_once.play()


const NAMES := {"gunfire": "gun_them", "ground": "crash", "huge": "blast_huge"}

## What happened around you this frame, and the lock and missile warnings.
func _battle(dead: bool) -> void:
	if still:
		war.fx.heard.clear()
		_warn.stop()
		return
	for h: Array in war.fx.heard:
		if h[0] == "hit": continue
		var far := war.me().distance_to(h[1])
		var loud := float(h[2])
		var what: String = NAMES.get(h[0], h[0]) if h[0] != "air" else ["explosion", "explosion_2", "explosion_3"].pick_random()
		if far > 1100.0 and what.begins_with("explosion") or far > 1600.0 and what == "crash": # only the low part carries
			what = "boom_far"
			loud *= 2.0
		if what == "gun_them": loud = minf(loud * 0.5, 0.9)
		if what == "splash":
			if loud > 0.7: world.play("flak", h[1], loud)
			what = ["splash_01", "splash_05", "splash_09"].pick_random()
		world.play(what, h[1], loud, h[3] if h.size() > 3 else Callable())
	war.fx.heard.clear()
	var want := ""
	if not dead:
		if not war.incoming().is_empty(): want = "warn_missile"
		elif war.locking > 0.25: want = "warn_lock"
	if want == "": _warn.stop()
	elif not _warn.playing:
		_warn.stream = load("res://assets/sounds/%s.wav" % want)
		_warn.play()


var still := false: # parked at a shop: only the shop itself makes a sound
	set(v):
		if v and not still: world.clear()
		still = v

func _set_level(k: String, v: float, dt: float, rate := 5.0) -> void:
	if still: v = 0.0
	_level[k] = lerpf(_level[k], v, 1.0 - exp(-rate * dt))
	(_loops[k] as AudioStreamPlayer).volume_linear = _level[k]


func update(dt: float) -> void:
	var speed := flight.vel.length()
	var fast := clampf(speed / 350.0, 0.0, 1.0)
	var wet := flight.mode == Flight.Mode.WATER
	var dead := flight.mode == Flight.Mode.WRECKED
	_set_level("engine", 0.0 if dead else 0.08 + 0.42 * flight.throttle, dt)
	if (flight.stall_warning or flight.stalled) and not dead:
		if not _alarm.playing: _alarm.play()
	elif _alarm.playing: _alarm.stop()
	(_loops.engine as AudioStreamPlayer).pitch_scale = 0.65 + 0.45 * flight.throttle + 0.25 * fast + 0.4 * flight.warp
	_set_level("boost", 1.0 if flight.slinging > 0.0 else 0.75 if flight.boosting else 0.5 * flight.warp, dt, 9.0)
	(_loops.boost as AudioStreamPlayer).pitch_scale = 0.9 + 0.35 * fast
	# space is quiet: only the hull carries the engines
	var gust := fast * fast * 0.7 + clampf(absf(flight.omega.z) * 0.08, 0.0, 0.35) + (0.25 if flight.braking and speed > 60.0 else 0.0) + (0.4 if flight.stalled else 0.0) + 0.3 * minf(flight.gale, 1.0)
	_set_level("wind", 0.0 if wet or dead else gust * clampf(air * 1.4, 0.0, 1.0), dt)
	(_loops.wind as AudioStreamPlayer).pitch_scale = 0.75 + 0.6 * fast
	_set_level("underwater", 0.7 if wet else 0.0, dt, 7.0)
	_muffle.cutoff_hz = lerpf(_muffle.cutoff_hz, 500.0 if wet else lerpf(2500.0, 20000.0, clampf(air * 3.0, 0.0, 1.0)), 1.0 - exp(-10.0 * dt))
	var rolling := flight.mode == Flight.Mode.LANDED
	_set_level("roll", clampf(speed / 60.0, 0.0, 0.6) if rolling else 0.0, dt, 12.0)
	(_loops.roll as AudioStreamPlayer).pitch_scale = 0.6 + clampf(speed / 90.0, 0.0, 1.0) * 0.7
	_set_level("laser", 0.42 if beam else 0.0, dt, 30.0)
	if _master < 1.0: _loud(minf(_master + dt / 1.6, 1.0))
	if war:
		_battle(dead)
		world.air = air
		world.update(dt, war.slid)
	for e in flight.events:
		if e == &"wreck": _play("explosion", 1.0)
		elif e == &"wing_off": _play("tear", 0.9)
		elif e == &"scrape": _play("tear", 0.2)
		elif e == &"sling": _play("missile", 0.9)
		elif e == &"gear": _ground("gear", 0.55)
		elif e == &"land": _ground("screech", clampf(flight.touch_speed / 95.0, 0.25, 0.9))
		if e in [&"splash_in", &"splash_out", &"skip"]:
			_splash.stream = _splashes.pick_random()
			_splash.pitch_scale = randf_range(0.6, 0.8)
			_splash.volume_linear = clampf(speed / 150.0, 0.3, 1.0)
			_splash.play()
