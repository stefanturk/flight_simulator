class_name Player
extends Node3D
## Keyboard, chase camera, crashing and rewinding, and the link between the flight model and the planet.
## WASD flies, the arrows look and aim, Shift and Control set the speed, Space fires.

var flight := Flight.new()
var ship := Ship.new()
var sound := ShipSound.new()
var guns := Guns.new()
var life := SeaLife.new()
var war := War.new()
var campaign: Campaign
var net: Net
var landmarks: Landmarks
var sky_life: SkyLife
var hollow: Hollow
var gates: Gates
var oddity: Oddity
var storm: Storm
var weather: Weather
var sun_height := 1.0
var hull := 100.0
var hit_flash := 0.0
var hit_from := Vector3.ZERO
var mending := 0.0 # seconds to keep showing that you are being repaired
var _smoke: Fx.Trail
var _smoke_kind := 0
var _puffs: Array[GPUParticles3D] = [] # grey, black, fire: streaming off the torn engine, where you can see them
var _safe_for := 9.0
var named_for := 0.0 # seconds to keep showing the weapon's quirk
var frame: PlanetFrame
var terrain: PlanetTerrain
var ocean: TidewaterOcean
var cam: Camera3D
var air_scale := 4600.0
## Test pilot: called each frame instead of the keyboard when set.
var autopilot := Callable()
var time := 0.0
var lap := 0.0 # metres flown over the ground
var look_yaw := 0.0
var look_pitch := 0.0
var rewinding := 0.0 # seconds of rewind left
var wreck: Wreck
var dead_for := 0.0
var aim := Vector3.FORWARD

const REWIND_SECONDS := 9.0
const REWIND_SHOW := 1.5 # how long the rewind takes to watch

var _look := Basis.IDENTITY
var _back := 17.0
var _shake := 0.0
var _cam_ground := -1e9
var _start_up := Vector3.UP
var _roll_held := 0.0
var _watch := Vector3.ZERO
var guarded := false # the Guardian part has been used since you last landed
const REWIND_HOLD := 1.0
var rewind_hold := 0.0 # 0 to 1 while Delete is held; -1 once used, until it is let go
var shop := Shop.new()
var outposts: Outposts
var jobs: Jobs
var course := {} # where you want to go, picked on the planet map: {dir, height, name}
var front: Front # a war between powers, when there is one
var earned := 0 # credits just picked up, for the display
var earned_for := 0.0
var earned_why := ""
var _history: Array = []
var _save_in := 0.0
var stunts := Stunts.new()
var surprises: Surprises
var rival: Rival
var thieves: Thieves
var hunters: Hunters
var smugglers: Smugglers
var orbit: Orbit
var trinkets: Trinkets
var story: Story
var missions: Missions
var volcano: Volcano
var gorge: Gorge
var skyway: Skyway
var rail: Railway
var folk: Folk
var law := Law.new()
var fires: Fires
var cable: Cableway
var lift: SpaceLift
var secrets: Secrets
var _bare := -1e9 # the ground without the skyway on it
var field := 0.0 # force field: takes hits before the hull does, and comes back by itself
var field_most := 0.0
const MEND := [[0.4, 40.0], [0.7, 60.0], [1.0, 80.0], [1.4, 100.0]] # self repair, level by level: hull a second, and how far
var _shot_at := -99.0
var _replay: Array = []
var _start: Array = []
var _torn: Wreck
var _probe_round: Array = []
var _probe_piece: Array = []
var _probe_war := 0
var _probe_sight := 0
var _probe_land := 0
var _probe_sky := 0
var _probe_air := 0


func _ready() -> void:
	ship.flight = flight
	add_child(ship)
	sound.flight = flight
	add_child(sound)
	add_child(guns)
	life.frame = frame
	add_child(life)
	war.player = self
	add_child(war)
	war.killed.connect(_salvage)
	guns.war = war
	sound.war = war
	sound.world.war = war
	sound.world.player = self
	take_gear()
	_look = flight.basis
	_start_up = frame.up_dir()
	for look: Array in [
			[22, 0.9, [[0.0, Color(0.5, 0.5, 0.52, 0.0)], [0.12, Color(0.55, 0.55, 0.57, 0.38)], [1.0, Color(0.7, 0.7, 0.7, 0)]], 0.0],
			[34, 1.0, [[0.0, Color(0.10, 0.09, 0.09, 0.0)], [0.1, Color(0.10, 0.095, 0.09, 0.75)], [1.0, Color(0.25, 0.25, 0.25, 0)]], 0.0],
			[44, 0.9, [[0.0, Color(0.09, 0.07, 0.06, 0.9)], [0.35, Color(0.05, 0.045, 0.04, 0.85)], [1.0, Color(0.15, 0.15, 0.15, 0)]], 4.0]]:
		var g := Wreck.puffs(look[0], look[1], look[2], look[3], 0.7, 3.2, Vector2(13, 19), 7.0, Vector3(0, 1.5, 0), false)
		g.local_coords = true
		g.emitting = false
		g.rotation.x = PI / 2.0 # they stream straight back
		ship.add_child(g)
		_puffs.append(g)


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if not k.pressed or k.echo or autopilot.is_valid():
		return
	if secrets: secrets.key(k.physical_keycode)
	if shop.site and k.physical_keycode in [KEY_A, KEY_D, KEY_W, KEY_S, KEY_LEFT, KEY_RIGHT, KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		if k.physical_keycode in [KEY_A, KEY_LEFT]: shop.move(-1)
		elif k.physical_keycode in [KEY_D, KEY_RIGHT]: shop.move(1)
		elif k.physical_keycode == KEY_W: shop.turn(-1)
		elif k.physical_keycode == KEY_S: shop.turn(1)
		elif shop.buy(self): sound.chime(5)
		return
	match k.physical_keycode:
		KEY_LEFT when not flight.hovering: flight.barrel_roll(-1.0)
		KEY_RIGHT when not flight.hovering: flight.barrel_roll(1.0)
		KEY_SHIFT: war.fire_missile()
		KEY_META: war.drop_flares()
		KEY_ALT: if not (fires and fires.drop()): war.bombs.drop()
		KEY_E, KEY_G: next_weapon()
		KEY_Q, KEY_TAB: war.next_mark()
		KEY_ENTER, KEY_KP_ENTER:
			if flight.mode == Flight.Mode.WRECKED and dead_for > 0.4: start_over()


func _held(a: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) else 0.0


func _read_keys(dt: float) -> void:
	flight.pitch = _held(KEY_S) - _held(KEY_W) # W pushes the nose down, S pulls it up
	if flight.hovering: flight.pitch = 0.0 # it only goes down, or up and away
	flight.turn = _held(KEY_D) - _held(KEY_A)
	# a tap is one roll; keep holding and it keeps rolling
	var r := _held(KEY_RIGHT) - _held(KEY_LEFT)
	_roll_held = _roll_held + dt if r != 0.0 else 0.0
	flight.roll = r if _roll_held > 0.7 and flight.spin_dir == 0.0 else 0.0
	flight.slide = r
	if flight.hovering: flight.roll = 0.0
	flight.faster = _held(KEY_UP) > 0.0
	flight.slower = _held(KEY_DOWN) > 0.0
	guns.firing = _held(KEY_SPACE) > 0.0
	if shop.site: # the same keys choose and buy here
		flight.turn = 0.0
		flight.pitch = 0.0
		flight.slide = 0.0
		guns.firing = false
	# hold Delete for a second to go back in time; letting go cancels, and each time needs a new press
	if _held(KEY_BACKSPACE) + _held(KEY_DELETE) == 0.0: rewind_hold = 0.0
	elif rewind_hold >= 0.0:
		rewind_hold += dt / REWIND_HOLD
		if rewind_hold >= 1.0:
			rewind()
			rewind_hold = -1.0


func step(delta: float) -> void:
	if rewinding > 0.0:
		_step_rewind(delta)
		if secrets: secrets.update(delta, self)
		return
	time += delta
	_wait_or_go()
	if not parked: Galaxy.played += delta
	if autopilot.is_valid():
		autopilot.call(self)
	else:
		_read_keys(delta)
		if rewinding > 0.0: return # Delete was held long enough: the rest of this frame belongs to the wreck
	_read_ground()
	if campaign: campaign.hold(self)
	if skyway: # the road is your ground while you are over it
		if on_road() and flight.mode != Flight.Mode.WRECKED and not (campaign and campaign.on_deck): flight.ground = _bare
		skyway.hold(self)
		if rail:
			rail.on_it = false
			rail.inside = false
			if not skyway.on_it: rail.hold(self)
		var open_ := skyway.holes() + (rail.holes() if rail else [])
		if open_.size() > 1: open_.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2])
		if terrain: terrain.cut(open_)
	flight.water = ocean.get_wave_height(Vector3.ZERO)
	ship.daylight = clampf(0.12 + sun_height * 5.0, 0.12, 1.0)
	flight.busy = war.nearest_foe(4500.0) != null
	var moved := Vector3.ZERO
	if flight.mode != Flight.Mode.WRECKED:
		# small steps keep fast flight steady when a frame runs long
		var left := minf(delta, 0.1)
		while left > 0.0 and flight.mode != Flight.Mode.WRECKED:
			var dt := minf(left, 1.0 / 60.0)
			flight.step(dt, exp(-maxf(flight.altitude, 0.0) / air_scale))
			frame.advance(flight.vel.x * dt, flight.vel.z * dt, flight.altitude)
			moved += Vector3(flight.vel.x, 0, flight.vel.z) * dt
			lap += Vector2(flight.vel.x, flight.vel.z).length() * dt * frame.radius / (frame.radius + flight.altitude)
			left -= dt
		if not on_road(): _check_trees()
		_check_growth(delta)
		_remember(delta)
	if &"wing_off" in flight.events and flight.mode != Flight.Mode.WRECKED:
		ship.update(0.0)
		_torn = Wreck.from_ship(ship, flight.vel * 0.7, flight.omega, flight.ground, flight.water, flight.lost_wing)
		add_child(_torn)
		ship.lose_wing(flight.lost_wing)
		hull = minf(hull, 65.0) # a town has to build you a new one
	if &"slap" in flight.events and flight.mode != Flight.Mode.WRECKED and hull > 12.0:
		hurt(minf(14.0, hull - 10.0), war.me() + Vector3.DOWN * 10.0) # never the last blow
		if campaign: campaign.say("Belly-flop!   Point the nose where you are going", 3.0)
	if flight.mode == Flight.Mode.WRECKED:
		if wreck == null:
			_break_up()
		dead_for += delta
		guns.firing = false
	else:
		ship.update(delta)
	_slow_down()
	hit_flash = maxf(hit_flash - delta * 2.2, 0.0)
	_safe_for += delta
	named_for = maxf(named_for - delta, 0.0)
	var skin := int(Galaxy.upgrades.get("shield", 0)) # better ones come back sooner, and faster
	if _safe_for > 8.0 - 0.6 * skin: field = minf(field + delta * field_most / (10.0 - skin), field_most)
	mending = maxf(mending - delta, 0.0)
	# damage stays until you land, unless you have bought self repair
	var mends := int(Galaxy.upgrades.get("mender", 0))
	if _safe_for > 6.0 and mends > 0: repair(delta * float(MEND[mends - 1][0]), float(MEND[mends - 1][1]))
	if flight.mode == Flight.Mode.LANDED and flight.vel.length() < 4.0: repair(delta * 4.0, 60.0) # a patch in the field, no more
	if flight.mode == Flight.Mode.LANDED or campaign and campaign.docked: guarded = false
	flight.damage = clampf(1.0 - hull / 100.0, 0.0, 1.0)
	_trail_smoke(delta)
	if wreck: wreck.update(delta, moved)
	if _torn: _torn.update(delta, moved)
	var still := flight.vel if flight.mode != Flight.Mode.WRECKED else Vector3.ZERO
	var look := _look * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)
	aim = (flight.basis if absf(look_yaw) + absf(look_pitch) < 0.02 else look) * Vector3.FORWARD
	if parked: war.rest(delta, moved)
	else: war.step(delta, moved)
	if campaign: campaign.update(delta)
	if front and not parked: front.update(delta)
	if outposts and not parked: outposts.update(delta)
	if jobs: jobs.update(delta)
	if not course.is_empty() and course_at().length() < 1500.0: course = {}
	if skyway: skyway.update()
	if rail: rail.run(delta)
	if folk: folk.update(delta, self)
	if lift: lift.update(delta, self)
	if fires and not parked: fires.update(delta, moved)
	if cable: cable.update(delta)
	law.update(delta, self)
	shop.update(self)
	earned_for = maxf(earned_for - delta, 0.0)
	if landmarks: landmarks.update(self)
	var windy := clampf(flight.vel.length() / 160.0, 0.0, 1.0) if flight.mode != Flight.Mode.WRECKED else 0.0
	for s in terrain.strange:
		s.mat.set_shader_parameter(&"wash", Vector4(0, flight.altitude, 0, windy))
		s.mat.set_shader_parameter(&"night", smoothstep(0.12, -0.05, sun_height))
	stunts.update(delta, self)
	if surprises and not parked: surprises.update(delta, self)
	if rival and not parked: rival.update(delta)
	if thieves and not parked: thieves.update(delta)
	if hunters and not parked: hunters.update(delta)
	if smugglers: smugglers.update(delta)
	if orbit: orbit.update(delta if not parked or orbit.trading else 0.0)
	if trinkets and not parked: trinkets.update(delta)
	if story: story.update(delta)
	if missions: missions.update(delta)
	if volcano and not parked: volcano.update(delta)
	if gorge:
		gorge.update()
		flight.narrow = gorge.deep
	if secrets: secrets.update(delta, self)
	if sky_life: sky_life.update(delta, self)
	if hollow: hollow.update(delta, self)
	if gates: gates.update(delta, self)
	if oddity: oddity.update(delta, self)
	if weather: weather.update(delta, moved)
	elif storm: storm.update(delta, moved)
	# the cannons swivel a little: near the lead mark, they shoot at it
	var shoot := aim
	guns.power = (1.0 + (1.0 - hull / 100.0) * 0.9 if Galaxy.has("spite") else 1.0) * (1.2 if Style.has("hot") else 1.0) * Hangar.get_of("guns", 1.0)
	if war.mark:
		var lead := war.lead_for(war.mark)
		if lead.length() < 1900.0 and aim.angle_to(lead) < 0.13: shoot = lead.normalized()
	if guns.update(delta, Transform3D(flight.basis, Vector3(0, flight.altitude, 0)), shoot, still, flight.water, flight.ground):
		sound.shot(guns.look)
		_shot_at = time
		flight.vel -= flight.forward() * guns.kick
		if guns.kick > 3.0: _shake = maxf(_shake, 0.5)
	sound.beam = guns.beaming
	if guns.beaming: _shot_at = time
	sound.air = exp(-maxf(flight.altitude, 0.0) / air_scale)
	sound.update(delta)
	_move_camera(delta)
	life.update(cam.position, Vector3(0, flight.altitude, 0), flight.ground)
	_ask_ground()


# ------------------------------------------------------------------ crashing and going back in time

func next_weapon() -> void:
	var with := Galaxy.hands()
	Galaxy.using = with[(with.find(Galaxy.using) + 1) % with.size()]
	take_gear()
	Galaxy.save()


## How much of the full afterburner each level gives: the last one doubles your speed.
static func burn_share(level: int) -> float:
	return minf(0.36 + 0.16 * level, 1.0)


## Puts on whatever weapon and abilities you have now.
func take_gear() -> void:
	guns.use(Galaxy.weapons[Galaxy.using])
	named_for = 5.0
	flight.burn_time = (14.0 if Galaxy.has("long_burn") else 7.0) * (1.25 if Goods.has("coolant") else 1.0) * Hangar.get_of("burn", 1.0)
	flight.can_skim = Galaxy.has("skim")
	flight.can_sling = Galaxy.has("sling")
	var heavy := jobs != null and jobs.heist != null and jobs.heist.heavy()
	flight.nimble = (1.0 + 0.12 * int(Galaxy.upgrades.get("nimble", 0)) + Hangar.get_of("nimble", 0.0)) * (0.9 if heavy else 1.0)
	field_most = 12.0 * int(Galaxy.upgrades.get("shield", 0))
	if ship.is_inside_tree():
		ship.kit.fit()
		ship.wear()
	flight.fuel_rate = 3.0 if Style.has("feed") else 1.0
	flight.star_drive = Style.has("star")
	flight.fins = Style.has("fins")
	flight.hover = int(Galaxy.upgrades.get("hover", 0)) > 0
	flight.hover_under = 10.0 * int(Galaxy.upgrades.get("hover", 0))
	flight.burner = burn_share(int(Galaxy.upgrades.get("burner", 0)))
	flight.tuned = (1.0 + 0.08 * int(Galaxy.upgrades.get("engine", 0)) + Hangar.get_of("thrust", 0.0)) * (0.9 if heavy else 1.0)


## Mends the ship, but never past `most`.
func repair(much: float, most := 100.0) -> void:
	if hull >= most or flight.mode == Flight.Mode.WRECKED: return
	hull = minf(hull + much, most)
	mending = 1.2
	if hull >= 100.0:
		flight.pull = 0.0
		if flight.lost_wing != 0.0 and flight.mode == Flight.Mode.LANDED:
			flight.lost_wing = 0.0
			ship.whole()
		sound.chime(6)


## Grey smoke when hurt, thick black when badly hit, fire when going down.
func _trail_smoke(dt: float) -> void:
	var kind := 0 if flight.mode in [Flight.Mode.WRECKED, Flight.Mode.WATER] or hull > 70.0 else (1 if hull > 45.0 else (2 if hull > 22.0 else 3))
	if kind != _smoke_kind or _smoke and not _smoke in war.fx.trails:
		if _smoke: _smoke.on = false
		_smoke = null
		_smoke_kind = kind
		match kind:
			1: _smoke = war.fx.trail(0.5, 1.6, Color(0.55, 0.55, 0.57, 0.35))
			2: _smoke = war.fx.trail(1.0, 3.0, Color(0.14, 0.13, 0.13, 0.65))
			3: _smoke = war.fx.trail(1.6, 4.5, Color(0.05, 0.045, 0.045, 0.85), 1.0)
	for i in 3:
		_puffs[i].emitting = kind == i + 1
		_puffs[i].position = Vector3(1.6 if flight.pull >= 0.0 else -1.6, 0.4, 4.2)
	if _smoke: war.fx.feed(_smoke, war.me() + flight.basis * Vector3(1.5 if flight.pull >= 0.0 else -1.5, 0.2, 26.0), dt) # starts behind the camera; the puffs are what you see


## Pay for what you shoot down. The same one never pays twice, even after going back in time.
func _salvage(u: Unit, by_you: bool) -> void:
	if rival: rival.fell(u, by_you, war.cause)
	if thieves and by_you: thieves.fell(u)
	if trinkets and by_you and u.spec.move == "air": trinkets.fell(u.pos)
	if by_you and u.team == Unit.Team.POLICE and not war.by_wing and not war.by_gun:
		law.did(self, "police")
		return
	if not by_you or u.team == Unit.Team.POLICE or u.has_meta(&"paid") or not war.hostile(0, u.team): return
	u.set_meta(&"paid", true)
	var much := int(u.spec.pay) if u.spec.has("pay") else Shop.worth(float(u.spec.hp)) if u.kind != "gold" else Surprises.GOLD_PAY
	much = int(roundf(much * (1.0 + 0.1 * int(Galaxy.upgrades.get("magnet", 0)))))
	var lucky := Goods.has("dice") and randf() < 0.12
	if lucky: much *= 3
	if Style.has("scoop"):
		war.refill(1.0)
	if Style.has("welder"): repair(8.0)
	if war.by_wing or war.by_gun or u.spec.has("inert"):
		earn(much * (2 if Powers.deal("double") else 1), "Lucky dice" if lucky else "Double pay" if Powers.deal("double") else "")
		return
	# quick kills in a row pay more
	war.kill_mark = 1.0
	war.streak += 1
	war.streak_for = 11.0
	var row: int = war.streak
	if row >= 2:
		much += mini(row, 8) * 2
		sound.chime(mini(row, 9))
	if row >= 3 or u.kind in ["rival", "ace", "heavy", "gold"]: _linger = LINGER
	earn(much * (2 if Powers.deal("double") else 1), String(["Two in a row", "Three in a row", "Four in a row", "Five in a row", "Nobody can stop you"][mini(row - 2, 4)]) if row >= 2 and not lucky else ("Lucky dice" if lucky else "Double pay" if Powers.deal("double") else ""))


const LINGER := 0.55
var _linger := 0.0 # real seconds of slow motion left after a big kill

## A breath of slow motion to see it. Never with a friend, whose game would run on.
func _slow_down() -> void:
	if autopilot.is_valid() or DisplayServer.get_name() == "headless": return
	if net and net.linked() or flight.mode == Flight.Mode.WRECKED or rewinding > 0.0: _linger = 0.0
	_linger = maxf(_linger - get_process_delta_time() / maxf(Engine.time_scale, 0.1), 0.0)
	Engine.time_scale = 1.0 - 0.62 * smoothstep(0.0, 0.3, _linger)


func _exit_tree() -> void:
	Engine.time_scale = 1.0


var parked := false # stopped at a shop: nothing happens to you, and nothing is heard, until you leave

func _wait_or_go() -> void:
	var now := shop.site != null and not (net and net.linked()) and flight.mode != Flight.Mode.WRECKED
	if now == parked: return
	parked = now
	sound.still = now
	if now: war.shake_off()


## Parked and not shooting: nobody aims at you.
func resting() -> bool:
	if (campaign and campaign.docked or smugglers and smugglers.trading or orbit and orbit.trading) and time - _shot_at > 8.0: return true
	return flight.mode == Flight.Mode.LANDED and flight.vel.length() < 14.0 and time - _shot_at > 8.0


## Credits for anything but a kill, with a word about why.
func earn(much: int, why := "") -> void:
	Galaxy.salvage = maxi(Galaxy.salvage + much, 0)
	earned = much + (earned if earned_for > 0.0 and (earned < 0) == (much < 0) else 0)
	earned_for = 3.0
	if why != "" or earned == much: earned_why = why
	Galaxy.save()


## Over a skyway or a railway, which is then your ground.
func on_road() -> bool:
	return skyway != null and skyway.on_it or rail != null and rail.on_it


## Where your course leads, in the world around you.
func course_at() -> Vector3:
	var r := frame.radius + float(course.height)
	return frame.to_world(course.dir[0] * r, course.dir[1] * r, course.dir[2] * r) - war.me()


## Something hit you.
func hurt(much: float, from: Vector3) -> void:
	if flight.mode == Flight.Mode.WRECKED or rewinding > 0.0: return
	if Goods.has("idol") and much < 40.0 and randf() < 0.08: return # nobody can prove it
	if Galaxy.has("phase") and much < 20.0 and absf(flight.omega.z) > 2.6: return
	if field > 0.0:
		var held := minf(field, much)
		field -= held
		much -= held
		_safe_for = 0.0
		ship.kit.flash(from - war.me())
		sound.field()
		if much <= 0.01: return
	much *= pow(0.88, int(Galaxy.upgrades.get("armour", 0))) * Hangar.get_of("harm", 1.0)
	if resting(): much *= 0.25 # a stray
	hull -= much
	var side := (flight.basis.transposed() * (from - war.me())).normalized().x
	flight.pull = clampf(flight.pull + (side if absf(side) > 0.2 else randf_range(-1.0, 1.0)) * much / 30.0, -1.0, 1.0)
	_safe_for = 0.0
	hit_flash = minf(hit_flash + 0.25 + much * 0.02, 1.0)
	hit_from = from
	_shake = maxf(_shake, minf(0.12 + much * 0.018, 0.9))
	sound.hit(much)
	if hull <= 0.0 and Style.has("guardian") and not guarded:
		guarded = true
		hull = 25.0
		ship.kit.flash(from - war.me())
		sound.field()
		if campaign: campaign.say("The Guardian saved you.  Land to wake it again", 5.0)
	if hull <= 0.0:
		hull = 0.0
		flight.wreck("Shot down")


func _check_trees() -> void:
	if flight.altitude - flight.ground > 30.0 or flight.mode == Flight.Mode.WATER or flight.ground < 5.0 or flight.vel.length() < 8.0:
		return
	var hit := terrain.hit_tree(flight.basis, flight.altitude, flight.ground, flight.ground_normal)
	if hit.is_empty() or (flight.lost_wing != 0.0 and signf(hit[0]) == flight.lost_wing and not hit[1]):
		return
	if hit[1]: flight.wreck(hit[2] if hit.size() > 2 else "Hit a tree")
	else: flight.tear_wing(signf(hit[0]))


var _growth_wait := 0.0

## Strange plants on land, coral and kelp under water.
func _check_growth(dt: float) -> void:
	_growth_wait = maxf(_growth_wait - dt, 0.0)
	var speed := flight.vel.length()
	if flight.mode == Flight.Mode.WRECKED or _growth_wait > 0.0 or speed < 8.0: return
	var over := flight.altitude - flight.ground
	if flight.mode == Flight.Mode.WATER:
		if over > 34.0: return
		var it := terrain.hit_reef(flight.altitude)
		if it.is_empty(): return
		if it[0] == 0: # kelp only holds you back
			flight.vel *= exp(-0.9 * dt)
			return
		_growth_wait = 0.3
		var hard := clampf(speed / 90.0, 0.25, 1.6)
		flight.vel *= 1.0 - clampf(0.02 * float(it[1]) * hard, 0.05, 0.3)
		flight.vel.y = maxf(flight.vel.y, 5.0 * hard)
		var at := war.me() + flight.forward() * 6.0
		war.fx.rubble(at, 0.3 + 0.03 * float(it[1]))
		war.fx.heard.append(["coral", at, 1.0])
		hurt((3.0 + 0.9 * float(it[1])) * hard, at)
		if flight.mode == Flight.Mode.WRECKED: flight.wreck_reason = "Hit the reef"
		return
	if over > 60.0 or flight.ground < 2.0 or terrain.strange.is_empty() or on_road(): return
	var hit := terrain.hit_strange(flight.basis, flight.altitude, flight.ground, flight.ground_normal)
	if hit.is_empty(): return
	if hit.what == "burst": # full of gas that burns well
		_growth_wait = 0.1
		flight.fuel = 1.0
		_shake = maxf(_shake, 0.35)
		var at := war.me() + flight.forward() * 14.0
		war.fx.fireball(at, float(hit.size) * 0.22, 3, 1.0, 1.5, 3.0, Color(0.95, 0.85, 0.62, 0.9))
		war.fx.heard.append(["spores", at, 1.0])
		if campaign and not _told_spores:
			_told_spores = true
			campaign.say("Its gas fills your afterburner", 5.0)
		return
	_growth_wait = 0.5
	if hit.what == "stem": flight.wreck("Hit " + hit.name)
	elif flight.lost_wing == 0.0 or signf(hit.side) != flight.lost_wing:
		if absf(hit.side) < 2.0: flight.wreck("Hit " + hit.name)
		else: flight.tear_wing(signf(hit.side))


static var _told_spores := false


func _break_up() -> void:
	ship.update(0.0)
	var v := flight.vel
	var in_sea := flight.ground < flight.water - 1.0
	var into := flight.ground_normal if not in_sea else Vector3.UP
	# the parts carry on along the surface, not through it
	if v.dot(into) < 0.0: v = v.slide(into) * 0.42 + into * minf(-v.dot(into) * 0.16, 22.0)
	wreck = Wreck.from_ship(ship, v, flight.omega, flight.ground, flight.water)
	law.caught = law.stars() if law.wasted(self) else 0
	wreck.smoke = war.fx
	add_child(wreck)
	wreck.explode(ship.position, v, in_sea)
	ship.visible = false
	dead_for = 0.0
	_shake = 1.6


func _clear_wreck() -> void:
	for w: Wreck in [wreck, _torn]:
		if w: w.queue_free()
	wreck = null
	_torn = null
	dead_for = 0.0
	guns.rounds.clear()
	guns.cease()
	sound.beam = false
	ship.whole()
	flight.lost_wing = 0.0
	ship.visible = true


func _state() -> Array:
	return [frame.ex.duplicate(), frame.ey.duplicate(), frame.ez.duplicate(), frame.travel_x, frame.travel_z,
		flight.basis, flight.vel, flight.altitude, flight.throttle, flight.fuel, flight.sweep, flight.mode, lap, _look, flight.ground, flight.ground_normal, war.snapshot(), hull, time, flight.lost_wing, flight.pull]


func _set_state(s: Array) -> void:
	frame.ex = s[0].duplicate(); frame.ey = s[1].duplicate(); frame.ez = s[2].duplicate()
	frame.travel_x = s[3]; frame.travel_z = s[4]
	flight.basis = s[5]; flight.vel = s[6]; flight.altitude = s[7]; flight.throttle = s[8]; flight.fuel = maxf(s[9], 0.5)
	flight.sweep = s[10]; flight.mode = s[11]; lap = s[12]; _look = s[13]; flight.ground = s[14]; flight.ground_normal = s[15]
	if not (net and net.linked()): war.restore(s[16]) # with a friend, only you go back
	hull = s[17] # hurt then, hurt now
	flight.damage = clampf(1.0 - hull / 100.0, 0.0, 1.0)
	flight.pull = s[20]
	if flight.lost_wing != s[19]:
		ship.whole()
		if s[19] != 0.0: ship.lose_wing(s[19])
		flight.lost_wing = s[19]
	flight.omega = Vector3.ZERO
	flight.stalled = false
	flight.stall_warning = false
	flight.spin_dir = 0.0
	flight.free = flight.basis.y.y < -0.1
	flight.warp = 0.0
	flight.backing = false
	flight.wreck_reason = ""


func _remember(dt: float) -> void:
	_save_in -= dt
	if _save_in > 0.0:
		return
	_save_in = 0.05
	_history.append(_state())
	if _history.size() > 1200: # a minute, so you can go back more than once
		_history = _history.slice(200)


func rewind() -> void:
	_linger = 0.0
	Engine.time_scale = 1.0
	if rewinding > 0.0 or _history.size() < 4 or (flight.mode == Flight.Mode.WRECKED and dead_for < 0.4):
		return
	var from := maxi(_history.size() - int(REWIND_SECONDS / 0.05), 0)
	# never wake up in a dive you cannot leave: look a little further back for calm flight
	while from > 0 and (_history[from][7] - maxf(_history[from][14], 0.0) < 40.0 and _history[from][6].y < -12.0):
		from -= 1
	if flight.mode == Flight.Mode.WRECKED: law.forget(self) # however you went down, nobody is after you any more
	shop.take_back(self, float(_history[from][18]))
	_replay = _history.slice(from)
	_history = _history.slice(0, from + 1)
	guarded = false
	_clear_wreck()
	war.clear_shots()
	rewinding = REWIND_SHOW
	sound.rewind()


func _step_rewind(dt: float) -> void:
	rewinding = maxf(rewinding - dt, 0.0)
	var k := rewinding / REWIND_SHOW
	k = k * k * (3.0 - 2.0 * k)
	_set_state(_replay[int(k * (_replay.size() - 1))])
	flight.events.clear()
	ship.update(dt)
	war.slid = Vector3.ZERO
	sound.update(dt)
	look_yaw = 0.0
	look_pitch = 0.0
	_move_camera(dt)
	_ask_ground()


## What starting over costs: a tow, or a fine that grows with your stars. Going back in time is always free.
func toll() -> int:
	if Galaxy.salvage < 40: return 0
	var n := law.caught
	var much := clampf(Galaxy.salvage * (0.02 + 0.02 * n), 5.0 + 10.0 * n, 30.0 + 70.0 * n) * (0.5 if Goods.has("insurance") else 1.0)
	return mini(int(much), Galaxy.salvage)


func start_over() -> void:
	if _start.is_empty(): return
	if flight.mode == Flight.Mode.WRECKED:
		var fee := toll()
		if fee > 0: earn(-fee, "Police fine" if law.caught > 0 else "Tow truck")
	shop.settle()
	if thieves: thieves._log.clear()
	law.forget(self) # a new start, and nobody looking for you
	if jobs: jobs.crashed()
	if story: story.crashed()
	if missions and missions.step: missions.step.crashed()
	_clear_wreck()
	war.clear_shots()
	_set_state(_near_here()) # with what you have beaten still beaten
	hull = 100.0
	flight.damage = 0.0
	flight.pull = 0.0
	flight.throttle = 0.55
	flight.fuel = 1.0
	_history.clear()
	look_yaw = 0.0
	look_pitch = 0.0


const BACK_OFF := 2500.0

## Where a new start begins: a little before the place you went down, high and level, pointing the way you were going.
func _near_here() -> Array:
	var s := _state()
	var land := maxf(maxf(flight.ground, flight.water), 0.0)
	var way := flight.forward()
	for h: Array in _history.slice(-300): land = maxf(land, h[14]) # the highest ground of the last seconds
	if not _history.is_empty(): way = -(_history[-1][5] as Basis).z
	way = way.slide(Vector3.UP)
	way = way.normalized() if way.length() > 0.1 else Vector3.FORWARD
	var off := -way * minf(BACK_OFF, frame.radius * 0.3)
	var high := clampf(flight.altitude, land + 900.0, land + 3000.0)
	for go in 12: # not inside a tower, a stone or a great ship
		var at := war.me() + off
		at.y = high
		var top := war.blocks.roof(at)
		if campaign: top = maxf(top, land + campaign.roof(at))
		if high < top + 250.0: high = top + 300.0
		elif orbit and orbit.fills(at, 150.0): high += 350.0
		else: break
	var f := PlanetFrame.new()
	f.radius = frame.radius
	f.ex = s[0]; f.ey = s[1]; f.ez = s[2]
	f.advance(off.x, off.z, 0.0)
	s[0] = f.ex; s[1] = f.ey; s[2] = f.ez
	s[5] = Basis.looking_at(way, Vector3.UP)
	s[6] = way * 150.0
	s[7] = high
	s[11] = Flight.Mode.FLY
	s[13] = s[5]
	s[14] = land
	s[15] = Vector3.UP
	s[19] = 0.0
	return s


## Called when the game has moved the planet to a new starting place.
func placed() -> void:
	_start_up = frame.up_dir()
	lap = 0.0
	flight.ground = -1e9
	_history.clear()


func ready_to_fly() -> void:
	_start = _state()
	_history.clear()


## Shows every effect once behind the black start screen, so nothing stutters the first time.
var warming := false # practice shots behind the loading screen: nobody rings the police

func warm_up() -> void:
	warming = true
	ship.update(0.0)
	var w := Wreck.from_ship(ship, Vector3.ZERO, Vector3.ZERO, flight.ground, flight.water)
	add_child(w)
	w.explode(cam.position - cam.basis.z * 60.0, Vector3.ZERO, true)
	guns.rounds.append([cam.position - cam.basis.z * 80.0, -cam.basis.z * 5.0, 0.0, NAN, null, Color.WHITE])
	guns.update(0.0, Transform3D(flight.basis, ship.position), aim, Vector3.ZERO, -1e9, -1e9)
	# every effect and vehicle once, behind the cover, so nothing is made for the first time in the middle of a fight
	var ahead := cam.position - cam.basis.z * 500.0
	for kind: String in war.fx._pools: war.fx.boom(kind, ahead)
	war.fx.rubble(ahead, 1.0)
	war.fx.blaze(ahead, 1.0)
	war.fx.pyres([[ahead, Vector3.UP, 1.0]])
	var parade := Node3D.new()
	add_child(parade)
	for kind: String in ["fighter", "heavy", "tank", "launcher", "artillery", "gunboat", "submarine", "sac"]:
		var u := Unit.make(kind, Unit.Team.RAIDERS, Color(0.3, 0.3, 0.3), Color(1, 0.4, 0.1))
		parade.add_child(u)
		u.position = ahead
	for i in 8: # moving, because things that move are drawn by other programs than things that stand still
		war._mm.visible_instance_count = 1 + i % 3 # everyone else's tracers
		for k in 3:
			war._mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, cam.position - cam.basis.z * (80.0 + i * 3.0) + cam.basis.x * k))
			war._mm.set_instance_color(k, Color.WHITE)
		for u: Node3D in parade.get_children(): u.position = ahead + cam.basis.x * i
		await get_tree().process_frame
	war._mm.visible_instance_count = 0
	parade.queue_free()
	war.fx.clear()
	war.fx.heard.clear()
	guns.rounds.clear()
	guns.update(0.0, Transform3D(flight.basis, ship.position), aim, Vector3.ZERO, -1e9, -1e9)
	w.queue_free()
	warming = false


## Angle from the starting point, in degrees (0 again after a full lap).
func away() -> float:
	return rad_to_deg(_start_up.angle_to(frame.up_dir()))


# ------------------------------------------------------------------ ground and camera

func _dir_at(x: float, z: float) -> Vector3:
	var r := frame.radius
	return Vector3(frame.ey[0] * r + frame.ex[0] * x + frame.ez[0] * z, frame.ey[1] * r + frame.ex[1] * x + frame.ez[1] * z, frame.ey[2] * r + frame.ex[2] * x + frame.ez[2] * z).normalized()


func _ask_ground() -> void:
	if terrain._probe_busy:
		return
	# answers come about three frames later, so look that far ahead
	var v := flight.vel if flight.mode != Flight.Mode.WRECKED else Vector3.ZERO
	var x := v.x * 0.05
	var z := v.z * 0.05
	var ask := PackedVector3Array([_dir_at(x, z), _dir_at(x + 6.0, z), _dir_at(x, z + 6.0), _dir_at(cam.position.x, cam.position.z)])
	_probe_round = []
	_probe_piece = []
	for w: Wreck in [wreck, _torn]:
		if w:
			for p in w.pieces:
				if not p.still and ask.size() < 26:
					ask.append(_dir_at(p.node.position.x + p.vel.x * 0.04, p.node.position.z + p.vel.z * 0.04))
					_probe_piece.append(p)
	for r in war.bombs.falling.slice(0, 3).map(func(b: Bombs.Bomb) -> Array: return b.ask) + guns.rounds + (guns.sense if guns.beaming else []):
		if ask.size() < 32:
			ask.append(_dir_at(r[0].x + r[1].x * 0.05, r[0].z + r[1].z * 0.05))
			_probe_round.append(r)
	_probe_war = ask.size()
	ask.append_array(PackedVector3Array(war.wanted_probes(PlanetTerrain.PROBES - ask.size() - War.LOOKS - 8)))
	_probe_sight = ask.size()
	ask.append_array(war.sight_probes())
	_probe_sky = ask.size()
	if sky_life: ask.append_array(PackedVector3Array(sky_life.wanted_probes(mini(7, PlanetTerrain.PROBES - ask.size()))))
	_probe_air = ask.size()
	if weather: ask.append_array(PackedVector3Array(weather.wanted_probes(mini(3, PlanetTerrain.PROBES - ask.size()))))
	_probe_land = ask.size()
	if landmarks: ask.append_array(PackedVector3Array(landmarks.wanted_probes(PlanetTerrain.PROBES - ask.size())))
	terrain.request_probes(ask)


var _last_answer := PackedFloat32Array()
var _last_count := 0
func _read_ground() -> void:
	var p := terrain.get_probes()
	if p.size() < 32 or terrain._probe_busy:
		return
	if p == _last_answer and terrain.answers == _last_count: # level ground gives the same heights again and again: that is an answer too
		return
	_last_answer = p
	_last_count = terrain.answers
	if flight.mode != Flight.Mode.WRECKED:
		flight.ground = p[0]
		_bare = p[0]
		flight.ground_normal = Vector3(p[0] - p[1], 6.0, p[0] - p[2]).normalized()
	_cam_ground = p[3]
	if _probe_war > 0: war.got_probes(p, _probe_war)
	if _probe_sight > 0: war.got_sight(p, _probe_sight)
	if landmarks: landmarks.got_probes(p, _probe_land)
	if sky_life: sky_life.got_probes(p, _probe_sky)
	if weather: weather.got_probes(p, _probe_air)
	for i in _probe_piece.size():
		_probe_piece[i].floor_y = p[4 + i]
	for i in _probe_round.size():
		_probe_round[i][3] = p[4 + _probe_piece.size() + i]


func _move_camera(dt: float) -> void:
	var dead := flight.mode == Flight.Mode.WRECKED
	var speed := flight.vel.length()
	var fast := clampf((speed - 100.0) / 300.0, 0.0, 1.0)
	# look between the nose and where the ship is really going, so slides and stalls show
	var fwd := flight.forward()
	if not dead and speed > 25.0 and flight.mode == Flight.Mode.FLY:
		fwd = (fwd * 0.7 + flight.vel / speed * 0.3).normalized()
	var rolling := flight.spin_dir != 0.0 or flight.roll != 0.0
	var up := flight.basis.y if not rolling else _look.y
	var level := Vector3.UP if absf(fwd.y) < 0.96 else _look.y
	# upside down the view goes over with you
	up = up.lerp(level, 0.62 * (1.0 - smoothstep(0.7, 0.96, absf(fwd.y))) * smoothstep(-0.25, 0.1, flight.basis.y.y))
	if up.length() < 0.1 or absf(up.normalized().dot(fwd)) > 0.99:
		up = _look.y
	if not dead:
		_look = _look.orthonormalized().slerp(Basis.looking_at(fwd, up), 1.0 - exp(-6.5 * dt)).orthonormalized()
	elif absf(_look.z.y) < 0.99:
		# pull back, level out, and circle slowly
		var calm := Basis.looking_at((-_look.z).slide(Vector3.UP).normalized() + Vector3(0, -0.32, 0), Vector3.UP)
		_look = (Basis(Vector3.UP, 0.10 * dt) * _look.orthonormalized().slerp(calm, 1.0 - exp(-1.5 * dt))).orthonormalized()
	_back = lerpf(_back, 46.0 if dead else 15.5 + fast * 3.5 + (3.0 if flight.boosting else 0.0) - (2.0 if flight.braking else 0.0), 1.0 - exp(-(1.4 if dead else 3.0) * dt))
	var ev := flight.events
	_shake = maxf(_shake, war.fx.shake)
	war.fx.shake = 0.0
	_shake = lerpf(_shake, (0.05 if flight.boosting else 0.0) + (0.10 if flight.stall_warning else 0.0) + (0.22 if flight.stalled else 0.0) + (1.2 if &"wing_off" in ev else 0.0) + (0.25 if &"splash_in" in ev or &"skip" in ev or &"sling" in ev or &"land" in ev else 0.0), 1.0 - exp(-(2.2 if dead else 7.0) * dt))
	var look := (_look * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)).orthonormalized()
	if not dead and frame.radius < 20000.0: # the ground of a tiny world drops away: tip the view down to keep it in sight
		var dip := acos(clampf(frame.radius / (frame.radius + maxf(flight.altitude, 0.0)), 0.0, 1.0))
		look = look * Basis(Vector3.RIGHT, -minf(dip * 0.62, 0.6) * smoothstep(20000.0, 6000.0, frame.radius) * maxf(look.y.y, 0.0) * clampf(1.0 + fwd.y * 1.6, 0.0, 1.0))
	var centre := Vector3(0, flight.altitude, 0)
	if wreck: # follow the parts as they tumble on
		_watch = _watch.lerp(wreck.middle(), 1.0 - exp(-3.5 * dt))
		centre = _watch
	else:
		_watch = centre
	var pos := centre + look * Vector3(0, 3.6, _back)
	pos += look * Vector3(sin(time * 61.0), sin(time * 47.0 + 1.0), 0) * _shake
	var bore := skyway.bore_at(pos) if skyway else NAN
	if is_nan(bore) and rail: bore = rail.bore_at(pos)
	if is_nan(bore): pos.y = maxf(pos.y, _cam_ground + 2.0)
	else: pos.y = clampf(pos.y, bore + 1.6, bore + Skyway.roof(6.0) - 1.5) # with you in the tunnel
	var wave := ocean.get_wave_height(Vector3(pos.x, 0, pos.z))
	# never sit in the surface: stay clearly above it, or clearly under once the ship is deep
	if flight.altitude > flight.water - 2.5:
		pos.y = maxf(pos.y, wave + 1.6)
	elif pos.y > wave - 1.2 and _cam_ground < wave - 4.0:
		pos.y = wave - 1.2
	var at := centre + look * Vector3(0, 1.8 if not dead else 0.0, -14.0 if not dead else -1.0)
	cam.position = pos
	cam.basis = Basis.looking_at(at - pos, look.y)
	cam.fov = lerpf(cam.fov, 62.0 + fast * 14.0 + (7.0 if flight.boosting else 0.0) + (13.0 if flight.slinging > 0.0 else 0.0) + flight.warp * 12.0 + (16.0 if rewinding > 0.0 else 0.0), 1.0 - exp(-3.0 * dt))
	ev.clear()
