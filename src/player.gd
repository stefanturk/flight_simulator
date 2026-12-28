class_name Player
extends Node3D
## Keyboard, chase camera, and the link between the flight model and the planet.

var flight := Flight.new()
var ship := Ship.new()
var sound := ShipSound.new()
var frame: PlanetFrame
var terrain: PlanetTerrain
var ocean: TidewaterOcean
var cam: Camera3D
var air_scale := 4600.0
## Test pilot: called each frame instead of the keyboard when set.
var autopilot := Callable()
var time := 0.0
var lap := 0.0 # metres flown over the ground

var _look := Basis.IDENTITY
var _back := 17.0
## Up arrow lifts the nose; flip it for aeroplane style.
static var flip_pitch := false
var _shake := 0.0
var _probe_from := Vector3.ZERO
var _cam_ground := -1e9
var _start_up := Vector3.UP


func _ready() -> void:
	ship.flight = flight
	add_child(ship)
	sound.flight = flight
	add_child(sound)
	_look = flight.basis
	_start_up = frame.up_dir()


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if not k.pressed or k.echo or autopilot.is_valid():
		return
	match k.physical_keycode:
		KEY_Q: flight.barrel_roll(-1.0)
		KEY_E: flight.barrel_roll(1.0)
		KEY_I: flip_pitch = not flip_pitch


func _held(a: Key, b: Key = KEY_NONE) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) or (b != KEY_NONE and Input.is_physical_key_pressed(b)) else 0.0


func _read_keys() -> void:
	flight.pitch = (_held(KEY_UP) - _held(KEY_DOWN)) * (-1.0 if flip_pitch else 1.0)
	flight.turn = _held(KEY_D, KEY_RIGHT) - _held(KEY_A, KEY_LEFT)
	# one button for speed: wings fold and the engines burn; high up it becomes cruise by itself
	flight.boost = _held(KEY_W) > 0.0
	flight.wings_open = not flight.boost
	flight.cruise = flight.boost and flight.altitude > 6000.0
	flight.brake = _held(KEY_S) > 0.0


func step(delta: float) -> void:
	time += delta
	if autopilot.is_valid():
		autopilot.call(self)
	else:
		_read_keys()
	_read_ground()
	flight.water = ocean.get_wave_height(Vector3.ZERO)
	# small steps keep fast flight steady when a frame runs long
	var left := minf(delta, 0.1)
	while left > 0.0:
		var dt := minf(left, 1.0 / 60.0)
		flight.step(dt, exp(-maxf(flight.altitude, 0.0) / air_scale))
		frame.advance(flight.vel.x * dt, flight.vel.z * dt, flight.altitude)
		lap += Vector2(flight.vel.x, flight.vel.z).length() * dt * frame.radius / (frame.radius + flight.altitude)
		left -= dt
	ship.update(delta)
	sound.air = exp(-maxf(flight.altitude, 0.0) / air_scale)
	sound.update(delta)
	_move_camera(delta)
	_ask_ground()


## Called when the game has moved the planet to a new starting place.
func placed() -> void:
	_start_up = frame.up_dir()
	lap = 0.0
	flight.ground = -1e9


## Angle from the starting point, in degrees (0 again after a full lap).
func away() -> float:
	return rad_to_deg(_start_up.angle_to(frame.up_dir()))


func _dir_at(x: float, z: float) -> Vector3:
	var r := frame.radius
	return Vector3(frame.ey[0] * r + frame.ex[0] * x + frame.ez[0] * z, frame.ey[1] * r + frame.ex[1] * x + frame.ez[1] * z, frame.ey[2] * r + frame.ex[2] * x + frame.ez[2] * z).normalized()


func _ask_ground() -> void:
	# answers come about three frames later, so look that far ahead
	var x := flight.vel.x * 0.05
	var z := flight.vel.z * 0.05
	terrain.request_probes(PackedVector3Array([_dir_at(x, z), _dir_at(x + 6.0, z), _dir_at(x, z + 6.0), _dir_at(cam.position.x, cam.position.z)]))


func _read_ground() -> void:
	var p := terrain.get_probes()
	if p.size() < 4:
		return
	flight.ground = p[0]
	flight.ground_normal = Vector3(p[0] - p[1], 6.0, p[0] - p[2]).normalized()
	_cam_ground = p[3]


func _move_camera(dt: float) -> void:
	var speed := flight.vel.length()
	var fast := clampf((speed - 100.0) / 300.0, 0.0, 1.0)
	# follow the nose, but only part of the bank, so the horizon stays readable and rolls look big
	var fwd := flight.forward()
	var up := flight.basis.y if flight.spin <= 0.0 else _look.y
	var level := Vector3.UP if absf(fwd.y) < 0.96 else _look.y
	up = up.lerp(level, 0.62 * (1.0 - smoothstep(0.7, 0.96, absf(fwd.y))))
	if up.length() < 0.1 or absf(up.normalized().dot(fwd)) > 0.99:
		up = _look.y
	_look = _look.orthonormalized().slerp(Basis.looking_at(fwd, up), 1.0 - exp(-7.5 * dt)).orthonormalized()
	_back = lerpf(_back, 15.5 + fast * 3.5 + (3.0 if flight.boosting else 0.0) - (2.0 if flight.brake else 0.0), 1.0 - exp(-3.0 * dt))
	_shake = lerpf(_shake, (0.05 if flight.boosting else 0.0) + (0.6 if &"crash" in flight.events else 0.0) + (0.25 if &"splash_in" in flight.events or &"skip" in flight.events else 0.0), 1.0 - exp(-7.0 * dt))
	var pos := ship.position + _look * Vector3(0, 3.6, _back)
	pos += _look * Vector3(sin(time * 61.0), sin(time * 47.0 + 1.0), 0) * _shake
	pos.y = maxf(pos.y, _cam_ground + 2.0)
	var wave := ocean.get_wave_height(Vector3(pos.x, 0, pos.z))
	# never sit in the surface: stay clearly above it, or clearly under once the ship is deep
	if flight.altitude > flight.water - 2.5:
		pos.y = maxf(pos.y, wave + 1.6)
	elif pos.y > wave - 1.2 and _cam_ground < wave - 4.0:
		pos.y = wave - 1.2
	var aim := ship.position + _look * Vector3(0, 1.8, -14.0)
	cam.position = pos
	cam.basis = Basis.looking_at(aim - pos, _look.y)
	cam.fov = lerpf(cam.fov, 62.0 + fast * 14.0 + (7.0 if flight.boosting else 0.0) + flight.warp * 12.0, 1.0 - exp(-3.0 * dt))
	flight.events.clear()
