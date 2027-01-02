class_name Flight
extends RefCounted
## Flight from real forces: lift depends on the angle between the wing and the air, so the ship
## stalls when it is slow or pulled too hard, carries momentum, and bleeds speed in turns.
## A light fly-by-wire helps with a keyboard: it coordinates turns and holds height hands-off.
## No nodes in here, so tests can fly it without a window.

enum Mode { FLY, WATER, LANDED, WRECKED }

const G := 9.81
const REF_SPEED := 110.0 # at this speed the wing carries the ship at ALPHA_1G
const ALPHA_1G := deg_to_rad(2.0)
const STALL := deg_to_rad(20.0)
const MOST_BANK := deg_to_rad(77.5)
const STEEP := 1.49 # steepest bank the turn is worked out for
const BITE := 0.65 # how much more the wing carries with the nose keys held, once there is speed
const BITE_TURN := 0.4 # the same in a turn
const THRUST := 22.0
const BURNER := 38.0
var burner := 1.0 # how much of it you have bought
var burn_time := 7.0
var tuned := 1.0 # engine work done in towns
var can_skim := false # flying very low refills the afterburner
var can_sling := false # a dive builds charge, pulling out lets it go
var sling := 0.0 # charge, 0 to 1
var slinging := 0.0 # seconds of push left
var skimming := false

var basis := Basis.IDENTITY
var vel := Vector3(0, 0, -130.0)
var omega := Vector3.ZERO # turning speed in ship axes (rad/s): x nose up, y nose left, z roll left
var altitude := 1500.0
var ground := -1e9 # height of the ground below (m above sea level)
var ground_normal := Vector3.UP
var water := 0.0 # wave height below

# input, -1..1
var pitch := 0.0 # + nose up
var turn := 0.0 # + right
var roll := 0.0 # + right, held
var faster := false
var slower := false

# state for camera, sound, and effects
var mode := Mode.FLY
var throttle := 0.55
var fuel_rate := 1.0 # rare parts, see style.gd
var star_drive := false
var fins := false
var hover := false # hover jets bought in a town
var hovering := false
var hold := false # stay where you are: there is somebody to trade with up here
var hover_under := 50.0 # the jets need the ground near: 10 m for each level
var gale := 0.0 # how rough the weather is
var push := Vector3.ZERO # what the wind does to you (m/s2)
var slide := 0.0 # sideways, only while hovering: + right
var sweep := 0.0 # 0 open, 1 folded: the wings fold by themselves with speed
var fuel := 1.0
var boosting := false
var braking := false
var cruising := false
var warp := 0.0
var spin_dir := 0.0 # one-tap roll in progress
var stalled := false
var free := false # you rolled or looped it yourself: it stays the way you left it, even upside down
var stall_warning := false
var alpha := 0.0
var g_load := 1.0
var damage := 0.0 # 0 whole, 1 finished: pulls to one side, then loses power, then lift
var pull := 0.0 # which wing took the hits, -1 left, 1 right
var power := 1.0 # what the damage leaves of the engines
var lost_wing := 0.0 # -1 left, 1 right
var wreck_reason := ""
var nimble := 1.0 # steering vanes bought in towns
var narrow := false # down in a canyon, where nobody wants to land
var gear_down := false # the wheels come out by themselves, low and slow
var backing := false # rolling backward on the ground
var busy := false # enemies are close: no cruising
var touch_speed := 0.0 # how fast the last landing was
var _held_brake := false
var events: Array[StringName] = []

var _p := 0.0
var shove := Vector3.ZERO # something on the ground pushes the plane along
var shove_turn := 0.0
var _calm := 1.0 # 0 just after W or S, 1 when the ship may level itself again
var _rise := 1.0 # 0 as the wheels leave the ground, 1 once the climb has settled
var _rise_from := 0.0
var _t := 0.0
var _r := 0.0
var _rolled := 0.0
var _goal := TAU # how far this roll goes
var _over := false # it began upside down
var _drop_side := 1.0
var _cooldown := 0.0
var _clock := 0.0


func forward() -> Vector3:
	return -basis.z


func bank() -> float: # + right wing down
	return atan2(-basis.x.y, basis.y.y)


func barrel_roll(dir: float) -> void:
	if spin_dir == 0.0 and mode == Mode.FLY and not stalled:
		spin_dir = dir
		_rolled = 0.0
		# a roll always ends the right way up: from upside down it goes only as far as that
		var steep := absf(forward().y) > 0.85
		_over = basis.y.y < -0.25 and not steep
		_goal = TAU if steep else (fposmod(-dir * bank(), TAU) if _over else TAU - dir * bank())
		events.append(&"barrel_roll")


func cruise_limit() -> float:
	return clampf((altitude - (900.0 if star_drive else 1500.0)) / 13500.0, 0.0, 1.0) * (7500.0 if star_drive else 5000.0)


func wreck(why: String) -> void:
	if mode == Mode.WRECKED:
		return
	mode = Mode.WRECKED
	wreck_reason = why
	boosting = false
	cruising = false
	warp = 0.0
	events.append(&"wreck")


## Something solid hit one side: the wing goes, and the ship leans that way until you steer against it.
func tear_wing(side: float) -> void:
	if lost_wing != 0.0:
		wreck("Hit a tree")
		return
	lost_wing = side
	vel *= 0.95
	omega.z += side * -1.2
	events.append(&"wing_off")


## Lift per unit of dynamic pressure, 1 = carries the ship at the reference speed.
static func lift_curve(a: float) -> float:
	var s := absf(a)
	var top := STALL / ALPHA_1G
	if s <= STALL:
		return a / ALPHA_1G
	# past the stall the flow lets go: lift falls away, then behaves like a flat plate
	var plate := sin(2.0 * minf(s, PI / 2.0)) * 2.0
	return signf(a) * lerpf(top, plate, smoothstep(STALL, STALL * 1.55, s))


func step(dt: float, air_density := 1.0) -> void:
	_clock += dt
	_cooldown = maxf(_cooldown - dt, 0.0)
	if mode == Mode.WRECKED:
		return
	# the nose has weight, most of all when slow: there W and S take a second to reach full strength, at speed a third of that
	var brisk := lerpf(1.0, 3.2, smoothstep(110.0, 240.0, vel.length()))
	var building := pitch != 0.0 and _p * pitch >= 0.0 and absf(pitch) > absf(_p)
	_p = move_toward(_p, pitch if _p * pitch >= 0.0 else 0.0, dt * ((0.45 + 1.5 * absf(_p)) * brisk if building else 4.0 * minf(brisk, 1.8)))
	_calm = 0.0 if absf(_p) > 0.05 else minf(_calm + dt / 1.2, 1.0)
	_t = move_toward(_t, turn, dt * (6.0 if turn != 0.0 else 7.0))
	_r = move_toward(_r, roll, dt * 4.0)
	_engine(dt)
	if hover and mode == Mode.LANDED and faster and vel.length() < 4.0: # straight up
		mode = Mode.FLY
		hovering = true
		altitude += 0.6
		vel = Vector3(0, 3.0, 0)
		events.append(&"hover")
	if mode == Mode.LANDED:
		hovering = false
		_step_landed(dt)
		return
	if hover and not hovering and mode == Mode.FLY and braking and (hold or altitude - maxf(ground, water) < hover_under) and vel.length() < 78.0 and absf(bank()) < 1.2 and lost_wing == 0.0 and air_density > 0.05:
		hovering = true
		events.append(&"hover")
	if mode != Mode.FLY or faster and hovering and Vector2(vel.x, vel.z).length() > 74.0: hovering = false # fast enough: the wings take over
	var in_water := altitude < water - 0.6
	if in_water:
		_step_water(dt)
	elif hovering: _step_hover(dt)
	else:
		_step_air(dt, maxf(air_density, 0.0))
		if _rise < 1.0: _lift_off(dt)
	altitude += vel.y * dt
	_touch(in_water)


func _engine(dt: float) -> void:
	var was_full := throttle >= 1.0
	if faster: throttle = minf(throttle + dt * 0.7, 1.0)
	if slower: throttle = maxf(throttle - dt * 0.8, 0.0)
	braking = slower and throttle <= 0.0
	cruising = faster and was_full and cruise_limit() > 460.0 and not busy and mode == Mode.FLY and lost_wing == 0.0
	power = 1.0 - 0.45 * smoothstep(0.35, 0.7, damage) - 0.4 * smoothstep(0.72, 0.92, damage)
	if damage > 0.5 and mode != Mode.LANDED and sin(_clock * 3.1) * sin(_clock * 7.7) > 0.45: power *= 0.4 # coughs
	boosting = faster and was_full and fuel > 0.0 and damage < 0.75 and not cruising and mode != Mode.LANDED
	if boosting:
		fuel = maxf(fuel - dt / burn_time, 0.0)
		if fuel == 0.0: events.append(&"boost_empty")
	elif not faster or cruising:
		fuel = minf(fuel + dt / 6.0 * fuel_rate, 1.0)
	warp = move_toward(warp, 1.0 if cruising else 0.0, dt * (0.5 if cruising else 1.2))
	var over := altitude - maxf(ground, water)
	var out := mode == Mode.LANDED or hovering and over < 170.0 or mode == Mode.FLY and ground > water - 0.5 and over < (170.0 if not gear_down else 220.0) and vel.length() < (118.0 if not gear_down else 135.0) * (0.6 if narrow else 1.0)
	if out != gear_down:
		gear_down = out
		events.append(&"gear")
	skimming = can_skim and mode == Mode.FLY and over < 28.0 and over > 0.0 and vel.length() > 90.0
	if skimming: fuel = minf(fuel + dt / 3.0, 1.0)
	slinging = maxf(slinging - dt, 0.0)
	if not can_sling or mode != Mode.FLY or lost_wing != 0.0:
		sling = 0.0
	elif stalled: # pulling too hard leaks it
		sling = maxf(sling - dt * 0.35, 0.0)
	elif forward().y < -0.42 and slinging == 0.0: # nose more than 25 degrees down
		sling = minf(sling + dt / 2.6, 1.0)
	elif forward().y > -0.06:
		if sling > 0.3:
			slinging = 0.5 + sling * 1.3
			events.append(&"sling")
		sling = 0.0


func _step_air(dt: float, dens: float) -> void:
	var speed := vel.length()
	var body := basis.transposed() * vel
	alpha = atan2(-body.y, -body.z)
	var beta := atan2(body.x, maxf(-body.z, 1.0))
	var q := dens * speed * speed / (REF_SPEED * REF_SPEED) # 1 at the reference speed
	sweep = move_toward(sweep, smoothstep(170.0, 260.0, speed), dt * 0.9)
	var air := smoothstep(0.02, 0.15, dens) # 0 in space: small jets steer, and no wing can stall
	var was := stalled
	stalled = air > 0.3 and warp < 0.2 and (absf(alpha) > STALL * (0.85 if was else 1.0))
	stall_warning = air > 0.3 and not stalled and warp < 0.2 and alpha > STALL * 0.93
	if stalled and not was:
		# the wing that is already lower, or slipping, lets go first
		_drop_side = signf(bank() * 0.6 + beta * 2.0 + omega.z * -0.4 + sin(_clock * 7.0) * 0.12)
		if _drop_side == 0.0: _drop_side = 1.0
		spin_dir = 0.0
		events.append(&"stall")

	# ---- turning
	var bite := clampf(sqrt(q) * 1.15, 0.10, 1.0)
	bite = lerpf(0.55, bite, air)
	var hurt := smoothstep(0.15, 0.9, damage)
	# flaps and nozzles help a hard pull or turn; really slow, there is nothing for them to push on
	var grip := smoothstep(85.0, 115.0, speed)
	var more := 1.0 + (maxf(BITE * absf(_p) * smoothstep(50.0, 80.0, speed), BITE_TURN * absf(_t) * grip) + (nimble - 1.0) * 1.5 * maxf(absf(_p), absf(_t)) * grip) * air * (1.0 - 0.7 * hurt) * (0.0 if stalled else 1.0)
	var hold := bite * (0.3 if stalled else 1.0) * (1.0 - 0.4 * hurt)
	var fwd := forward()
	var want := Vector3.ZERO
	# holding the stick back asks for more g. With speed in hand the ship stops just short of a stall;
	# only when it is really slow does nothing protect you
	# the nose keys do much the same at every speed: more help when slow, a calmer hand when fast
	var even := lerpf(1.4, 1.0, smoothstep(55.0, 110.0, speed)) * lerpf(1.0, 0.58, smoothstep(125.0, 265.0, speed))
	want.x = _p * nimble * even * minf(2.2 * hold * more, 21.0 * more * G / maxf(speed, 30.0) if air > 0.5 else 2.0)
	if not stalled and signf(want.x) == signf(alpha):
		var room := clampf((STALL * (0.98 - 0.42 * hurt) - absf(alpha) - maxf(omega.x * signf(alpha), 0.0) * 0.13 * (1.0 - smoothstep(95.0, 130.0, speed))) / (STALL * 0.45), 0.0, 1.0) # slow, it also looks at where the nose is going
		want.x *= lerpf(1.0, room, smoothstep(42.0, 56.0, speed) * air)
	var near := altitude - maxf(ground, water)
	if want.x < 0.0 and near < 60.0 and speed < 110.0 and basis.y.y > 0.5: want.x *= lerpf(0.22, 1.0, near / 60.0) # gentle hands for landing
	var flat := clampf(1.0 - absf(fwd.y) * 1.15, 0.0, 1.0)
	var b := bank()
	if absf(_r) > 0.05 or (spin_dir == 0.0 and basis.y.y < -0.1): free = true
	elif absf(_t) > 0.05 and absf(b) < 1.7 or absf(b) < 0.3 and flat > 0.6: free = false
	if absf(_r) > 0.05:
		want.z = -_r * 4.2 * hold * nimble
	elif spin_dir != 0.0:
		want.z = -spin_dir * 4.9 * hold
		if not _over: want.x += 0.42 * hold # pulling while rolling is what makes it a barrel and not a drill
		_rolled += maxf(-omega.z * spin_dir, 0.0) * dt
		if _rolled > _goal - 0.98: # let go a little early; momentum does the rest
			spin_dir = 0.0
			free = false
	else:
		var to := 0.0
		if absf(_t) > 0.05:
			# as steep as the wing can carry at this speed, a little less while sinking
			var most := acos(clampf(1.0 / maxf(0.62 * STALL / ALPHA_1G * q * more, 1.12), 0.0, 1.0))
			most = clampf(minf(most, MOST_BANK) + clampf((vel.y + 5.0) * 0.014, -0.4, 0.04), 0.35, MOST_BANK + 0.05)
			to = clampf(wrapf(_t * most - b, -PI, PI) * 3.6, -3.4, 3.4)
			# upside down or pointing straight up or down, A and D simply roll that way
			if absf(b) > 1.8: to = _t * 2.0
			to = lerpf(_t * 2.0, to, flat)
		elif not free: to = clampf(-b * 2.2, -3.0, 3.0) * flat
		elif absf(b) > 1.9: to = clampf(wrapf(PI - b, -PI, PI) * 1.4, -1.6, 1.6) * flat # wings level, upside down
		want.z = -to * hold * nimble
	if not stalled and spin_dir == 0.0 and absf(_r) < 0.05 and basis.y.y > (-0.1 if absf(_t) > 0.05 else 0.15):
		# fly-by-wire: a banked ship is pulled round level with the horizon
		var rate := -G * tan(clampf(b, -STEEP, STEEP)) / maxf(speed, 45.0) * flat
		want += basis.transposed() * Vector3(0, rate, 0) * hold
		# and pulls at once as hard as that turn needs
		if absf(_t) > 0.05 and _p >= 0.0:
			var need := minf(ALPHA_1G / maxf(q * more * cos(clampf(b, -STEEP, STEEP)), 0.05), STALL * 0.72)
			need *= 1.0 + clampf(-vel.y * 0.05, 0.0, 0.5) # sinking: pull harder before easing the bank
			want.x += clampf((need - alpha) * 6.0, 0.0, 1.2) * hold * flat * air * absf(_t) * (1.0 - _p)
	if not stalled and spin_dir == 0.0 and absf(_r) < 0.05 and absf(_p) < 0.05 and absf(fwd.y) < 0.3:
		# hands off it holds its height, upside down too
		var fall := 13.0 * smoothstep(0.68, 0.9, damage) # too torn to stay up
		want.x += clampf((-fall - vel.y) / maxf(speed, 30.0), -0.25, 0.25) * 1.5 * hold * air * clampf(basis.y.y * 3.0, -1.0, 1.0) * smoothstep(0.0, 1.0, _calm)
	# the tail turns the nose into the wind
	var vane := maxf(clampf(q, 0.0, 1.0), 0.45) * air
	want.y -= beta * 2.2 * vane
	if stalled:
		var past := clampf((absf(alpha) - STALL * 0.8) * 2.2, 0.0, 1.0)
		want.x -= signf(alpha) * (0.55 + past * 0.9) * vane
		want.z -= _drop_side * past * (1.5 + absf(_t) * 1.2)
		want.y -= _drop_side * past * 0.5 + _t * past * 0.6
		want += Vector3(sin(_clock * 43.0), sin(_clock * 31.0), sin(_clock * 57.0)) * 0.25 # buffet
	elif stall_warning:
		want += Vector3(sin(_clock * 47.0), 0.0, sin(_clock * 61.0)) * 0.10
	# rough air near the ground
	var low := clampf(1.0 - (altitude - maxf(ground, water)) / 900.0, 0.0, 1.0) * air
	want += Vector3(sin(_clock * 1.7) * sin(_clock * 0.61), 0.0, sin(_clock * 1.3 + 2.0) * sin(_clock * 0.83)) * 0.05 * low
	want += Vector3(sin(_clock * 5.3) * sin(_clock * 2.1), sin(_clock * 3.7) * 0.3, sin(_clock * 6.1 + 1.0) * sin(_clock * 1.7)) * 0.30 * gale * air * (1.0 - warp)
	if damage > 0.15:
		# the torn wing drags: it drops, and the nose follows it round
		want.z -= pull * smoothstep(0.15, 0.3, damage) * (0.45 + 0.75 * hurt) * hold
		want.y -= pull * hurt * 0.12 * bite
		want += Vector3(sin(_clock * 37.0), 0.0, sin(_clock * 29.0)) * 0.12 * smoothstep(0.4, 0.9, damage) * air
	if lost_wing != 0.0:
		want.z -= lost_wing * (0.4 + 1.05 * clampf(q, 0.0, 1.0)) # you can hold it level with A or D
		want.x -= 0.08
	var k := lerpf(0.5, 1.0, bite)
	omega.x = lerpf(omega.x, want.x, 1.0 - exp(-11.0 * k * dt))
	omega.y = lerpf(omega.y, want.y, 1.0 - exp(-4.5 * k * dt))
	omega.z = lerpf(omega.z, want.z, 1.0 - exp(-7.5 * k * dt))
	_rotate(dt)
	fwd = forward()

	# ---- forces
	var acc := Vector3.DOWN * G * clampf(1.0 - (altitude - 20000.0) / 30000.0, 0.0, 1.0) * (1.0 - warp)
	acc += fwd * ((throttle * THRUST + (BURNER * burner if boosting else 0.0)) * power * tuned + (75.0 if slinging > 0.0 else 0.0)) * lerpf(0.7, 1.0, air)
	acc += push * air * (1.0 - warp)
	var cl := lift_curve(alpha) * lerpf(1.0, 0.8, sweep) * (0.85 if lost_wing != 0.0 else 1.0) * (1.0 - 0.45 * smoothstep(0.6, 0.95, damage))
	if speed > 1.0:
		var way := vel / speed
		var up := (basis.y - way * basis.y.dot(way)).normalized()
		var lift := clampf(G * q * cl * more, -14.0 * more * G, 14.0 * more * G)
		acc += up * lift
		acc -= basis.x * clampf(beta, -0.6, 0.6) * q * G * 5.0
		var s := sin(alpha)
		var drag := 0.0005 * lerpf(1.0, 0.62, sweep) * dens * speed * speed
		drag += G * minf(q, 3.0) * (0.008 * cl * cl + (2.4 * s * s if stalled else 0.0))
		if braking: drag += 0.0011 * dens * speed * speed + 2.0 * air
		if lost_wing != 0.0: drag += 1.3 * q
		drag += 1.9 * smoothstep(0.65, 0.9, damage) * minf(q, 1.5) # torn skin
		acc -= way * minf(drag, speed * 4.0)
		g_load = lerpf(g_load, lift / G, 1.0 - exp(-8.0 * dt))
	# close to the ground the air under the wings cushions a slow, level ship
	var over := altitude - maxf(ground, water)
	if over < 38.0 and speed < 118.0 and vel.y < -2.5 and basis.y.y > 0.75 and not stalled:
		acc.y += (-2.5 - vel.y) * 5.0 * (1.0 - over / 38.0) * clampf(speed / 50.0, 0.0, 1.0)
	vel += acc * dt
	# in thin air small jets line the path up with the nose
	var jets := (1.0 - air) * 1.1 + warp * 3.0
	if jets > 0.0:
		vel = vel.lerp(forward() * vel.length(), 1.0 - exp(-jets * dt))
		if braking: vel *= exp(-0.5 * (1.0 - air) * dt)
	if cruising:
		vel = vel.normalized() * lerpf(vel.length(), maxf(cruise_limit(), 200.0), 1.0 - exp(-0.9 * warp * dt))
	elif vel.length() > 430.0:
		vel *= exp(-1.6 * dt)


## Standing on its jets: W and S rise and sink, A and D turn, Left and Right slide, Up flies on.
func _step_hover(dt: float) -> void:
	stalled = false
	stall_warning = false
	free = false
	spin_dir = 0.0
	warp = 0.0
	alpha = 0.0
	sweep = move_toward(sweep, 0.0, dt)
	throttle = 0.0
	g_load = 1.0
	var way := forward().slide(Vector3.UP).normalized()
	way = way.rotated(Vector3.UP, -_t * 1.1 * dt)
	var right := way.cross(Vector3.UP)
	var flat := Vector3(vel.x, 0, vel.z)
	var want := right * slide * 16.0
	if not faster: flat = flat.move_toward(want, (17.0 if flat.length() > 20.0 else 10.0) * dt)
	var over := altitude - maxf(ground, water)
	var climb := 0.0
	if faster: # up first, then away
		climb = 15.0 if over < 30.0 else 6.0
		if over > hover_under and not hold: climb = 0.0
		if over > minf(12.0, hover_under * 0.7): flat = flat.move_toward(way * 80.0, 34.0 * dt)
	elif slower and not hold and flat.length() < 14.0: climb = -minf(13.0, 1.6 + over * 0.45) # Down sets it down, softly
	if water > ground and over < 6.0: climb = maxf(climb, (4.0 - over) * 1.5) # it will not put you in the sea
	vel = Vector3(flat.x, lerpf(vel.y, climb, 1.0 - exp(-2.6 * dt)), flat.z)
	vel.y += sin(_clock * 1.9) * 0.25 * dt
	var nose_up := clampf(flat.dot(way) / 80.0, 0.0, 1.0) * 0.30
	var tilt := Basis.looking_at(way, Vector3.UP) * Basis(Vector3.RIGHT, nose_up) * Basis(Vector3.BACK, -slide * 0.16 + sin(_clock * 1.3) * 0.012)
	basis = basis.orthonormalized().slerp(tilt, 1.0 - exp(-3.2 * dt)).orthonormalized()
	omega = omega.lerp(Vector3.ZERO, 1.0 - exp(-6.0 * dt))


func _step_water(dt: float) -> void:
	stalled = false
	stall_warning = false
	spin_dir = 0.0
	var speed := vel.length()
	sweep = move_toward(sweep, 0.7, dt * 1.5)
	var flat := clampf(1.0 - absf(forward().y) * 1.1, 0.0, 1.0)
	var want := Vector3(_p * 2.5, 0.0, -_r * 3.6) * lerpf(1.0, nimble, 0.6)
	if absf(_r) < 0.05:
		want.z = -clampf(wrapf(_t * 0.95 - bank(), -PI, PI) * 2.4, -2.6, 2.6) * flat
	want += basis.transposed() * Vector3(0, -_t * 1.2, 0)
	omega = omega.lerp(want, 1.0 - exp(-4.2 * dt)) # quick as a fish, still smooth
	_rotate(dt)
	var fwd := forward()
	var depth := water - altitude
	var acc := fwd * (4.0 + (throttle * 30.0 + (58.0 * burner if boosting else 0.0)) * power * (1.7 if fins else 1.0))
	acc += Vector3.UP * minf(1.5 + depth * 0.03, 4.0) # still wants back up, gently, so you can explore
	acc -= vel * (0.32 + speed * 0.0042 + (0.7 if braking else 0.0))
	vel += acc * dt
	vel = vel.lerp(fwd * vel.dot(fwd), 1.0 - exp(-3.0 * dt))
	alpha = 0.0
	g_load = lerpf(g_load, 1.0, 1.0 - exp(-4.0 * dt))


func _rotate(dt: float) -> void:
	var turn_by := omega.length() * dt
	if turn_by > 1e-6:
		basis = (basis * Basis(omega.normalized(), turn_by)).orthonormalized()


func _touch(was_in_water: bool) -> void:
	var speed := vel.length()
	if ground < water - 0.5:
		if not was_in_water and altitude < water - 0.6:
			var angle := rad_to_deg(asin(clampf(-vel.y / maxf(speed, 1.0), -1.0, 1.0)))
			var crooked := rad_to_deg(forward().angle_to(vel)) if speed > 1.0 else 0.0
			# only the very worst hits break the plane; a clumsy one hurts, and you still go in
			if speed > 415.0 or speed > 150.0 and crooked > 70.0:
				wreck("Too fast for the water" if speed > 415.0 else "Belly-flopped.  Point the nose where you are going")
				return
			if speed > 95.0 and crooked > 48.0: events.append(&"slap")
			if angle < 8.0 and speed > 85.0 and _p > -0.15: # W takes you straight in
				if _cooldown <= 0.0:
					vel.y = absf(vel.y) * 0.55 + 6.0
					vel *= 0.93
					_cooldown = 0.25
					events.append(&"skip")
				else:
					vel.y = maxf(vel.y, 2.0)
				altitude = water - 0.5
			else:
				vel *= lerpf(0.6, 0.85, clampf(angle / 60.0, 0.0, 1.0))
				events.append(&"splash_in")
		elif was_in_water and altitude > water - 0.6 and vel.y > 0.0:
			events.append(&"splash_out")
	mode = Mode.WATER if altitude < water - 0.6 else Mode.FLY
	var floor_y := ground + 1.0
	if altitude < floor_y:
		altitude = floor_y
		var into := -vel.dot(ground_normal)
		if mode == Mode.WATER and into < 14.0:
			# a soft bump on the sea floor
			vel = vel.slide(ground_normal) * 0.96 + ground_normal * 2.0
			events.append(&"scrape")
			return
		var level := basis.y.dot(ground_normal)
		if mode != Mode.WATER and into < 15.0 and speed < 118.0 and ground_normal.y > 0.82 and level > 0.72:
			mode = Mode.LANDED
			touch_speed = speed
			_held_brake = true
			events.append(&"land")
			vel = vel.slide(ground_normal)
		else:
			wreck("Hit the sea floor" if mode == Mode.WATER else ("Landed too hard" if into < 25.0 and speed < 110.0 else "Hit the ground"))


## The nose comes up and the climb builds over a second, instead of all in one moment.
func _lift_off(dt: float) -> void:
	var before := smoothstep(0.0, 1.0, _rise)
	_rise = minf(_rise + dt, 1.0)
	var now := smoothstep(0.0, 1.0, _rise)
	basis = (Basis(basis.x, deg_to_rad(9.0) * (now - before)) * basis).orthonormalized()
	vel.y = maxf(vel.y, _rise_from + lerpf(3.5, 8.0, now))


func _step_landed(dt: float) -> void:
	warp = 0.0
	_rise = 1.0
	stalled = false
	stall_warning = false
	spin_dir = 0.0
	alpha = 0.0
	omega = Vector3.ZERO
	sweep = move_toward(sweep, 0.0, dt)
	fuel = minf(fuel + dt / 1.5, 1.0)
	var speed := vel.length()
	var fwd := forward().slide(ground_normal).normalized()
	var wheel := Basis(ground_normal, -_t * lerpf(0.75, 0.10, smoothstep(8.0, 55.0, speed)) * dt)
	fwd = wheel * fwd
	basis = wheel * basis
	basis = basis.slerp(Basis.looking_at(fwd, ground_normal), 1.0 - exp(-7.0 * dt)).orthonormalized()
	# the engines idle on touchdown; ask for power to roll again
	if not faster: throttle = move_toward(throttle, 0.0, dt * 0.9)
	var along := (vel - shove).dot(fwd)
	along += (throttle * 26.0 if faster else 0.0) * dt
	# stopped: let go of the brake and press it again to roll backward
	if along > 0.5 and slower: _held_brake = true
	elif not slower: _held_brake = false
	backing = slower and not _held_brake
	if backing: along = move_toward(along, -7.0, 5.0 * dt)
	else: along = move_toward(along, 0.0, (3.0 + (16.0 if slower else 0.0) + (4.0 if not faster else 0.0)) * dt)
	shove = shove.move_toward(Vector3.ZERO, 14.0 * dt).slide(ground_normal)
	shove_turn = move_toward(shove_turn, 0.0, 0.8 * dt)
	if shove_turn != 0.0: basis = (Basis(ground_normal, shove_turn * dt) * basis).orthonormalized()
	vel = fwd * along + shove
	altitude = ground + 1.0
	if ground_normal.y < 0.7 and along > 30.0:
		wreck("Hit the ground")
	elif along > 66.0 and (_p > 0.2 or along > 82.0):
		mode = Mode.FLY
		altitude += 0.6
		_p = 0.0 # S held along the runway starts to count from here
		_calm = 0.0
		_rise = 0.0
		_rise_from = vel.y
		vel.y += 3.5
		events.append(&"takeoff")
