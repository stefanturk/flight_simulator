class_name Flight
extends RefCounted
## Arcade flight with a trick to it, after the glide-and-boost feel Stefan asked for.
## Wings open: floaty, turns hard, slow. Wings folded: fast and sinking. Boost is a short burst that
## refills while gliding. Water pushes up and drags; hit it flat and fast and you skip.
## No nodes in here, so tests can fly it without a window.

enum Mode { FLY, WATER, LANDED }

const GRAVITY := 13.0
const GLIDE_SPEED := 75.0 # open wings carry the full weight from here
const BOOST_TIME := 4.0

var basis := Basis.IDENTITY
var vel := Vector3(0, 0, -110.0)
var altitude := 1500.0
var ground := -1e9 # height of the ground below (m above sea level)
var ground_normal := Vector3.UP
var water := 0.0 # wave height below

# input, -1..1
var pitch := 0.0
var turn := 0.0
var roll := 0.0
var boost := false
var brake := false
var cruise := false
var wings_open := true

# state for camera, sound, and effects
var mode := Mode.FLY
var sweep := 0.0 # 0 open, 1 folded
var fuel := 1.0
var boosting := false
var cruising := false
var warp := 0.0 # 0..1, cruise engine spin-up
var spin := 0.0 # barrel roll time left
var spin_dir := 0.0
var g_load := 1.0
var events: Array[StringName] = []

var _p := 0.0
var _t := 0.0
var _r := 0.0
var _cooldown := 0.0


func forward() -> Vector3:
	return -basis.z


func barrel_roll(dir: float) -> void:
	if spin <= 0.0 and mode == Mode.FLY:
		spin = 0.62
		spin_dir = dir
		vel += basis.x * dir * 26.0
		events.append(&"barrel_roll")


## Ground speed limit of the cruise engine: grows with height, so diving brings you out of it.
func cruise_limit() -> float:
	return clampf((altitude - 5000.0) / 10000.0, 0.0, 1.0) * 5000.0


func step(dt: float, air_density := 1.0) -> void:
	_cooldown = maxf(_cooldown - dt, 0.0)
	# key presses ramp up, let go eases out
	_p = move_toward(_p, pitch, dt * (4.5 if pitch != 0.0 else 6.0))
	_t = move_toward(_t, turn, dt * (4.0 if turn != 0.0 else 5.5))
	_r = move_toward(_r, roll, dt * 6.0)
	sweep = move_toward(sweep, 0.0 if wings_open else 1.0, dt * 2.6)
	if mode == Mode.LANDED:
		_step_landed(dt)
		return

	var speed := vel.length()
	var fwd := forward()
	var in_water := altitude < water - 0.6
	var dens := maxf(air_density, 0.0)
	var open := 1.0 - sweep

	# ---- steering
	# air needs speed to steer; under water the thrusters do it, so slow still turns
	var bite := clampf(speed / 60.0, 0.8 if in_water else 0.35, 1.0)
	var agility := lerpf(1.35, 0.8, sweep) * bite * lerpf(1.0, 0.45, warp) * (0.7 if in_water else 1.0)
	var want := Vector3(_p * 1.25, 0.0, -_r * 2.9) * agility
	# turning banks the ship and pulls it round, like a real wing
	var right := basis.x
	var bank := atan2(-right.y, basis.y.y) # positive: right wing down
	if absf(_r) < 0.05 and spin <= 0.0:
		var target := _t * 1.15
		var upright := clampf(1.0 - absf(fwd.y) * 1.1, 0.0, 1.0)
		want.z += -(wrapf(target - bank, -PI, PI)) * 3.2 * upright * (1.0 if absf(_t) > 0.05 or absf(bank) < 1.2 else 0.25)
	if spin > 0.0:
		spin -= dt
		want.z = -spin_dir * TAU / 0.62
	basis = (basis * Basis.from_euler(want * dt)).orthonormalized()
	# a banked wing turns the nose toward the low side
	var pull := sin(bank) * 0.62 * bite * clampf(dens, 0.0, 1.0) * lerpf(1.0, 0.6, sweep) * (1.0 - absf(fwd.y))
	if spin <= 0.0:
		# the rudder also turns level with the horizon, so a turn never digs the nose in
		basis = (Basis(Vector3.UP, -(pull + _t * 0.3 * agility) * dt) * basis).orthonormalized()
	fwd = forward()
	# too little lift (folded or slow) lets the nose sink toward a shallow dive, unless you hold it up
	if not in_water and not boosting and absf(_p) < 0.05 and spin <= 0.0 and fwd.y > -0.34:
		var carried := clampf(speed * speed / (GLIDE_SPEED * GLIDE_SPEED), 0.0, 1.0)
		var sink := (sweep * 0.14 + (1.0 - carried) * 0.2) * clampf((fwd.y + 0.34) * 4.0, 0.0, 1.0) * clampf(dens, 0.0, 1.0) * (1.0 - warp)
		var axis := fwd.cross(Vector3.DOWN)
		if axis.length() > 0.05:
			basis = (Basis(axis.normalized(), sink * dt) * basis).orthonormalized()
			fwd = forward()

	# ---- engine
	var limit := cruise_limit()
	cruising = cruise and limit > 50.0 and not in_water
	boosting = boost and fuel > 0.0 and not cruising
	if boosting:
		fuel = maxf(fuel - dt / BOOST_TIME, 0.0)
		if fuel == 0.0:
			events.append(&"boost_empty")
	elif not boost or cruising:
		fuel = minf(fuel + dt / lerpf(5.0, 9.0, sweep), 1.0)
	warp = move_toward(warp, 1.0 if cruising else 0.0, dt * (0.5 if cruising else 1.2))
	var acc := fwd * 9.0
	if boosting:
		acc += fwd * lerpf(62.0, 95.0, sweep) * (0.75 if in_water else 1.0)
	if brake:
		acc -= vel * 0.9

	# ---- air or water
	if in_water:
		var depth := water - altitude
		acc += Vector3.UP * minf(8.0 + depth * 0.5, 22.0) # wants back up
		acc -= vel * (0.42 + speed * 0.0042) * lerpf(1.25, 0.8, sweep)
		vel = vel.lerp(fwd * vel.dot(fwd), 1.0 - exp(-1.7 * dt))
	else:
		var lift := clampf(speed * speed / (GLIDE_SPEED * GLIDE_SPEED), 0.0, 1.0) * lerpf(1.0, 0.42, sweep)
		var fall := GRAVITY * (1.0 - lift * maxf(basis.y.y, 0.0) * clampf(dens * 1.5, 0.0, 1.0))
		# thin air holds nothing up, but there is little weight left either once in space
		fall *= clampf(1.0 - (altitude - 20000.0) / 30000.0, 0.0, 1.0)
		acc += Vector3.DOWN * fall * (1.0 - warp)
		acc -= vel * speed * lerpf(0.00100, 0.00034, sweep) * dens
		# the wings turn sideways motion into forward motion; in space the thrusters do it, slower
		var grip := lerpf(2.6, 1.25, sweep) * clampf(dens, 0.35, 1.0) + warp * 3.0
		var along := maxf(vel.dot(fwd), 0.0)
		var keep := fwd * lerpf(along, speed, 0.86)
		vel = vel.lerp(keep, 1.0 - exp(-grip * bite * dt))
	if warp > 0.0:
		var target := lerpf(speed, maxf(limit, 200.0), 1.0 - exp(-0.9 * warp * dt))
		vel = vel.normalized() * target if cruising else vel
	elif vel.length() > 420.0:
		# coming out of cruise
		vel *= exp(-1.6 * dt)
	var before := vel
	vel += acc * dt
	g_load = lerpf(g_load, 1.0 + (vel - before).dot(basis.y) / dt / GRAVITY + absf(_p) * speed * 0.02, 1.0 - exp(-6.0 * dt))

	altitude += vel.y * dt
	_touch(in_water)


func _touch(was_in_water: bool) -> void:
	var speed := vel.length()
	# ---- water surface
	if ground < water - 0.5:
		if not was_in_water and altitude < water - 0.6:
			var angle := rad_to_deg(asin(clampf(-vel.y / maxf(speed, 1.0), -1.0, 1.0)))
			if angle < 13.0 and speed > 85.0 and _cooldown <= 0.0:
				vel.y = absf(vel.y) * 0.55 + 7.0
				vel *= 0.93
				altitude = water - 0.5
				_cooldown = 0.25
				events.append(&"skip")
			else:
				vel *= lerpf(0.55, 0.92, clampf(angle / 60.0, 0.0, 1.0) * 0.5 + sweep * 0.5)
				events.append(&"splash_in")
		elif was_in_water and altitude > water - 0.6 and vel.y > 0.0:
			events.append(&"splash_out")
	mode = Mode.WATER if altitude < water - 0.6 else Mode.FLY
	# ---- ground
	var floor_y := ground + 1.0
	if altitude < floor_y:
		altitude = floor_y
		var into := -vel.dot(ground_normal)
		var gentle := into < 16.0 and speed < 75.0 and ground_normal.y > 0.8 and basis.y.dot(ground_normal) > 0.55
		if gentle and ground > water - 0.5:
			mode = Mode.LANDED
			events.append(&"land")
			vel = Vector3.ZERO if speed < 25.0 else vel.slide(ground_normal) * 0.6
		elif into > 0.0:
			# no dying yet: scrape along and lose speed
			vel = vel.slide(ground_normal) * clampf(1.0 - into / 160.0, 0.35, 0.95) + ground_normal * (6.0 + into * 0.18)
			var out := vel.normalized()
			if out.dot(forward()) < 0.95:
				var up := basis.y if absf(out.dot(basis.y)) < 0.95 else basis.z
				basis = basis.slerp(Basis.looking_at(out, up), 0.35).orthonormalized()
			events.append(&"crash" if into > 45.0 else &"scrape")


func _step_landed(dt: float) -> void:
	fuel = minf(fuel + dt / 1.5, 1.0)
	boosting = false
	warp = 0.0
	cruising = false
	vel *= exp(-3.0 * dt)
	vel = vel.slide(Vector3.UP)
	altitude = ground + 1.0
	var fwd := forward().slide(ground_normal).normalized()
	fwd = fwd.rotated(ground_normal, -_t * 1.2 * dt)
	basis = basis.slerp(Basis.looking_at(fwd, ground_normal), 1.0 - exp(-7.0 * dt)).orthonormalized()
	if boost and fuel > 0.2:
		mode = Mode.FLY
		altitude += 1.5
		# lift the nose so the first burst climbs away from the ground
		basis = (Basis(basis.x, deg_to_rad(18.0)) * basis).orthonormalized()
		vel = ground_normal * 24.0 + fwd * 45.0
		fuel -= 0.12
		_cooldown = 0.5
		events.append(&"takeoff")
