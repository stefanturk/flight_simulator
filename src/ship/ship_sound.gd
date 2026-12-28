class_name ShipSound
extends Node
## Engine, boost, wind, and water, mixed from what the flight model is doing.

var flight: Flight
var air := 1.0
var _loops := {}
var _splash := AudioStreamPlayer.new()
var _splashes: Array[AudioStream] = []
var _muffle: AudioEffectLowPassFilter
var _level := {}


func _ready() -> void:
	if AudioServer.get_bus_index(&"Outside") < 0:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, &"Outside")
		AudioServer.add_bus_effect(AudioServer.bus_count - 1, AudioEffectLowPassFilter.new())
	_muffle = AudioServer.get_bus_effect(AudioServer.get_bus_index(&"Outside"), 0)
	for k: String in ["engine", "boost", "wind", "underwater"]:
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


func _set_level(k: String, v: float, dt: float, rate := 5.0) -> void:
	_level[k] = lerpf(_level[k], v, 1.0 - exp(-rate * dt))
	(_loops[k] as AudioStreamPlayer).volume_linear = _level[k]


func update(dt: float) -> void:
	var speed := flight.vel.length()
	var fast := clampf(speed / 350.0, 0.0, 1.0)
	var wet := flight.mode == Flight.Mode.WATER
	var landed := flight.mode == Flight.Mode.LANDED
	_set_level("engine", 0.10 if landed else 0.32 + 0.2 * fast, dt)
	(_loops.engine as AudioStreamPlayer).pitch_scale = 0.8 + 0.5 * fast + 0.4 * flight.warp
	_set_level("boost", 0.75 if flight.boosting else 0.5 * flight.warp, dt, 9.0)
	(_loops.boost as AudioStreamPlayer).pitch_scale = 0.9 + 0.35 * fast
	# space is quiet: only the hull carries the engines
	var gust := fast * fast * 0.7 + (0.35 if flight.spin > 0.0 else 0.0) + (0.25 if flight.brake and speed > 60.0 else 0.0)
	_set_level("wind", 0.0 if wet else gust * clampf(air * 1.4, 0.0, 1.0), dt)
	(_loops.wind as AudioStreamPlayer).pitch_scale = 0.75 + 0.6 * fast
	_set_level("underwater", 0.7 if wet else 0.0, dt, 7.0)
	_muffle.cutoff_hz = lerpf(_muffle.cutoff_hz, 500.0 if wet else lerpf(2500.0, 20000.0, clampf(air * 3.0, 0.0, 1.0)), 1.0 - exp(-10.0 * dt))
	for e in flight.events:
		if e in [&"splash_in", &"splash_out", &"skip"]:
			_splash.stream = _splashes.pick_random()
			_splash.pitch_scale = randf_range(0.6, 0.8)
			_splash.volume_linear = clampf(speed / 150.0, 0.3, 1.0)
			_splash.play()
