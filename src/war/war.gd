class_name War
extends Node3D
## Runs every fighting unit, round, and missile. Units think here; Unit knows how to move and look.
## A null target always means you.

class Missile:
	var pos: Vector3
	var vel: Vector3
	var team := 0
	var target: Object
	var at_you := false
	var fooled := false
	var bait := Vector3.ZERO
	var age := 0.0
	var life := 9.0
	var agile := 1.0
	var dodged := false # its target has had its one chance to throw flares
	var push := 150.0 # how fast it gains speed
	var top := 330.0
	var hurt := 45.0
	var wet := false
	var node: Node3D
	var trail: Fx.Trail
	var wing := false # fired by a wingman
	var copy := false # fired in the other player's game
	var torpedo := false # yours, and made for water
	var tired := false # fired from too far away: they will turn out of its way
	var slip := Vector3.ZERO # how far beside you a badly aimed one goes
	var seen := false # it has had you in front of it
	var land := NAN # height of the ground just ahead of it

signal locals_hit
signal unmade(u: Unit) # going back in time to before it came
signal killed(u: Unit, by_you: bool)

var player: Player
var frame: PlanetFrame
var fx := Fx.new()
var scorch := Scorch.new()
var bombs := Bombs.new()
var by_gun := false # this hit came from your own turret
var _gun_wait := 0.0
var units: Array[Unit] = []
var rounds: Array = [] # [position, velocity, age, team, damage, fuse seconds or 0, size]
var missiles: Array[Missile] = []
var flares: Array = [] # [position, velocity, age]
var clock := 0.0
## Are the people of this world fighting you?
var locals_hostile := true
var skill := 1.0
var copying := false
var by_wing := false # this hit came from a wingman, not from you
var bigs: Array[Capital] = [] # every great ship that is awake
var big: Capital: # the nearest of them, when there is one
	get:
		var best: Capital = null
		for x in bigs: if is_instance_valid(x) and (best == null or x.position.length_squared() < best.position.length_squared()): best = x
		return best


func big_stops(p: Vector3) -> bool:
	return bigs.any(func(x: Capital) -> bool: return is_instance_valid(x) and x.stops(p))
var beast: Leviathan # and the great serpent
var warden: Warden # and the old machine
var orbit: Orbit # what goes round this world above the clouds
var giant: Node3D # something enormous from the story: the walker or the Hammer

# what you have locked, for the sight and the missiles
var mark: Unit
var lock := 0.0
var _chosen := false
var missiles_left := float(carry("missile"))
var torpedoes_left := float(carry("torpedo"))
var flares_left := float(carry("flare"))
var hit_mark := 0.0 # your shots are landing: fades
var kill_mark := 0.0
var streak := 0 # brought down one after the other
var streak_for := 0.0
var _tick_at := 0.0
var cause := "guns" # what hits now: guns or missile
var by_torpedo := false # what hits now is a torpedo of yours
var _told_sub := -99.0

## How many you can hold of a missile, torpedo, bomb or flare: 2, up to 5 with that kind of rack.
static func carry(what: String) -> int:
	return 2 + mini(int(Galaxy.upgrades.get("rack_" + what, 0)), 3)


## How fast that kind comes back.
static func quick(what: String) -> float:
	return 1.0 + 0.25 * int(Galaxy.upgrades.get("load_" + what, 0))


## Adds this many of everything.
func refill(n := 99.0) -> void:
	missiles_left = minf(missiles_left + n, carry("missile"))
	torpedoes_left = minf(torpedoes_left + n, carry("torpedo"))
	flares_left = minf(flares_left + n, carry("flare"))
	bombs.left = minf(bombs.left + n, carry("bomb"))


## Would Shift fire a torpedo now? Under water always; from the air when you have marked a submarine.
func wants_torpedo() -> bool:
	return player.flight.mode == Flight.Mode.WATER or mark != null and mark.spec.move == "deep"


var locking := 0.0 # an enemy is locking on to you, 0..1
var jam := 0.0
var _side := 1.0
var _mm := MultiMesh.new()
var _spare: Array[Node3D] = []
var _flare_nodes: Array[MeshInstance3D] = []
var _asked: Array = []
var _ask_from := 0
var _burnt := StandardMaterial3D.new()
var _gun_heard := 0.0
var _whizz_at := 0.0
static var _body_mesh: Mesh

const SEE := 7000.0
const LOCK_FAR := 3000.0
const LOCK_TIME := [2.8, 2.2, 1.6, 1.1, 0.7] # seconds, by level

## How far your missiles can lock on.
static func sight() -> float:
	return (LOCK_FAR + 600.0 * int(Galaxy.upgrades.get("seeker", 0))) * (1.6 if Style.has("eye") else 1.0)


static func lock_time() -> float:
	return float(LOCK_TIME[mini(int(Galaxy.upgrades.get("lock", 0)), 4)]) * (0.5 if Style.has("eye") else 1.0)


## How far away you can mark somebody: as far as a missile or your gun could reach them.
func mark_far() -> float:
	return maxf(sight(), float(player.guns.gear.get("reach", 0.0)))

const MOST_ATTACKERS := 2
const ON_LAND := 0.65 # what your missiles, made for the air, do to tanks and guns on the ground


var blocks := Blocks.new(self)


func _ready() -> void:
	frame = player.frame
	add_child(fx)
	add_child(scorch)
	bombs.war = self
	add_child(bombs)
	var box := BoxMesh.new()
	box.size = Vector3(0.16, 0.16, 11.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(16, 16, 16)
	m.vertex_color_use_as_albedo = true
	box.material = m
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
	_mm.instance_count = 220
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-9000, -9000, -9000), Vector3(18000, 18000, 18000))
	add_child(mi)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(14, 9, 5)
	var ball := SphereMesh.new()
	ball.radius = 0.35
	ball.height = 0.7
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = fm
	for i in 16:
		var f := MeshInstance3D.new()
		f.mesh = ball
		f.visible = false
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(f)
		_flare_nodes.append(f)
	_burnt.albedo_color = Color(0.025, 0.022, 0.02)
	_burnt.roughness = 0.95


# ------------------------------------------------------------------ units

func add(kind: String, team: int, at: Array, heading: Vector3, paint: Color, accent: Color) -> Unit:
	var u := Unit.make(kind, team, paint, accent)
	u.at = at.duplicate()
	u.home = at.duplicate()
	u.born = clock
	u.ask = u.spec.move != "air" or true
	var b := frame.basis()
	u.enter(frame, b)
	var up := u.up(frame)
	var way := heading.slide(up).normalized()
	if way.length() < 0.5: way = up.cross(Vector3.RIGHT).normalized()
	u.rot = Basis.looking_at(way, up)
	u.vel = way * (float(u.spec.slow) * 1.2 if u.spec.move == "air" else 0.0)
	u.leave(frame, b.transposed(), 0.0)
	if kind in ["ace", "rival"]:
		u.flares = 4
		u.flares_most = 4
	if team != Unit.Team.YOU: toughen(u)
	units.append(u)
	add_child(u)
	return u


const TOUGH := [1.7, 3.2, 4.5, 6.2] # planes and other light things, from the rim to the core: two missiles, then three, four and five
const STURDY := [1.0, 1.4, 1.8, 2.3] # what was strong already
const NAMED := [1.0, 1.12, 1.25, 1.4] # pilots with a name: about six missiles near Earth

## Enemies farther out take more, and so do the later waves of a raid (`more`: 1 is as much as one ring farther in).
func toughen(u: Unit, more := 0.0) -> void:
	var g := clampf(Routes.grade() - 1 + more, 0.0, 3.0)
	if u.spec.move in ["fixed", "friend"] or u.spec.has("inert"): return
	var base: Dictionary = Unit.KINDS[u.kind]
	var list: Array = NAMED if u.kind in ["ace", "rival"] else TOUGH if u.spec.move == "air" and float(base.hp) < 60.0 else STURDY
	var k := lerpf(list[int(g)], list[mini(int(g) + 1, 3)], g - int(g))
	u.spec = u.spec.duplicate()
	u.spec.hp = float(u.spec.get("plain", u.spec.hp)) * k
	u.spec.plain = float(u.spec.hp) / k
	u.hp = u.spec.hp
	if u.spec.move == "air" and not u.spec.has("rotor") and u.flares_most == 0 and randf() < 0.18 * g:
		u.flares = 1
		u.flares_most = 1


signal landed(from: Unit, u: Unit) # a transport has set something down

## A transport lets its tanks out.
func unload(u: Unit) -> void:
	if is_nan(u.ground) or u.ground < 1.0: return
	for i in u.cargo:
		var p := u.pos + u.rot.x * (9.0 + 9.0 * i) * (1.0 if i % 2 else -1.0)
		var d := frame.dir_to_planet(p + Vector3(0, frame.radius, 0)).normalized()
		var r := frame.radius + u.ground
		var t := add("tank", u.team, [float(d.x) * r, float(d.y) * r, float(d.z) * r], -u.rot.z, Campaign.RAIDER if u.team == Unit.Team.RAIDERS else player.campaign.paint, Campaign.RAIDER_GLOW if u.team == Unit.Team.RAIDERS else player.campaign.accent)
		t.home = u.home.duplicate()
		t.spec = t.spec.duplicate()
		t.spec.drive = 14.0
		t.site = u.site
		t.wave = u.wave
		t.cargo = -1
		landed.emit(u, t)
	fx.boom("pop", u.pos - Vector3(0, u.height - u.ground, 0), 0.8)


func alive(team := -1) -> Array[Unit]:
	var out: Array[Unit] = []
	for u in units:
		if u.alive and u.falling < 0.0 and (team < 0 or u.team == team): out.append(u)
	return out


func hostile(a: int, b: int) -> bool:
	if a == b: return false
	if a >= Unit.Team.HOLD or b >= Unit.Team.HOLD: # a war between powers: only you can join in
		if player.front == null or player.front.over: return false
		if a >= Unit.Team.HOLD and b >= Unit.Team.HOLD: return true
		return mini(a, b) == Unit.Team.YOU and player.front.against(maxi(a, b))
	if a == Unit.Team.POLICE or b == Unit.Team.POLICE: # the police only want criminals
		var o := a if b == Unit.Team.POLICE else b
		return o == Unit.Team.RAIDERS or o == Unit.Team.YOU and player.law.wanted
	if a == Unit.Team.RAIDERS or b == Unit.Team.RAIDERS: return true
	return locals_hostile


## You may aim at it: an enemy, or either side of a battle you have not joined yet.
func fair(u: Unit) -> bool:
	return hostile(Unit.Team.YOU, u.team) or u.team >= Unit.Team.HOLD and player.front != null and player.front.open()


## Something of yours bursts here. If you have not joined the battle yet, whoever is closest to it decides your side.
func take_side(at: Vector3, reach: float, goal: Unit = null) -> void:
	if player.front == null or not player.front.open(): return
	var pick := goal if goal and is_instance_valid(goal) and goal.team >= Unit.Team.HOLD else null
	for u in units:
		if pick == goal and goal != null: break
		if not u.alive or u.falling >= 0.0 or u.team < Unit.Team.HOLD: continue
		var far := maxf(u.pos.distance_to(at) - float(u.spec.r), 0.0)
		if far < reach:
			reach = far
			pick = u
	if pick: player.front.shot_at(pick)


func you_can_be_seen() -> bool:
	return player.flight.mode != Flight.Mode.WRECKED and player.rewinding <= 0.0 and not (big and big.you_inside) and not (giant and giant.you_inside) and not in_tunnel()


func in_tunnel() -> bool:
	return player.skyway != null and (player.skyway.inside or player.rail != null and player.rail.inside)


func me() -> Vector3:
	return Vector3(0, player.flight.altitude, 0)


func place_of(t: Object) -> Vector3:
	return me() if t == null else (t as Unit).pos


func speed_of(t: Object) -> Vector3:
	return player.flight.vel if t == null else (t as Unit).vel


func tagged(tag: int) -> Unit:
	if tag < 0: return null
	for u in units:
		if u.tag == tag: return u
	return null


## Locking on takes them longer through your coating, and in fog, dust or heavy rain.
func _veil(u: Unit) -> float:
	if u.target != null: return 1.0
	return pow(0.84, int(Galaxy.upgrades.get("veil", 0))) * (0.5 if Style.has("cloak") else 1.0) * Hangar.get_of("veil", 1.0) * (1.0 - 0.45 * player.weather.murk if player.weather else 1.0)


func hurt_unit(u: Unit, much: float, by: int) -> void:
	if not u.alive or u.falling >= 0.0 or u.safe: return
	if u.kind == "rival" and player.rival: much *= player.rival.takes(cause)
	if u.spec.move == "deep" and by == Unit.Team.YOU and not by_wing and not by_torpedo: # its hull shrugs off everything else
		u.flash = 1.0
		if u.team >= Unit.Team.HOLD and player.front and not by_gun: player.front.shot_at(u)
		if clock - _told_sub > 12.0 or clock < _told_sub:
			_told_sub = clock
			if player.campaign: player.campaign.say("Only torpedoes sink a submarine.   Shift, under water or with it marked", 5.0)
		return
	if by == Unit.Team.YOU and not by_wing and not by_torpedo and cause == "missile" and u.spec.move in ["land", "still"] and not u.spec.has("inert"): much *= ON_LAND
	if u.spec.has("only") and by == Unit.Team.YOU and not (by_torpedo if u.spec.only == "torpedo" else cause == u.spec.only):
		u.flash = 1.0
		if clock - _told_sub > 12.0 or clock < _told_sub:
			_told_sub = clock
			if player.campaign: player.campaign.say({"torpedo": "Only torpedoes can burst its tanks.   Shift, under water", "bomb": "Only a bomb will do.   Option"}[u.spec.only], 5.0)
		return
	if u.remote: # their own game decides, except for your rounds in a duel
		if by == Unit.Team.YOU and not by_wing and much > 0.0: player.net.hit_friend(much)
		return
	if player.net and player.net.guest() and u.tag >= 0:
		if by == Unit.Team.YOU and not by_wing and much > 0.0:
			u.flash = 1.0
			player.net.hit_unit(u, much)
		return
	if by == Unit.Team.YOU and not by_wing and u.team == Unit.Team.LOCALS: locals_hit.emit()
	if u.team >= Unit.Team.HOLD and player.front:
		if by == Unit.Team.YOU and not by_wing and not by_gun:
			if not player.front.shot_at(u): return
		elif by != Unit.Team.YOU or by_wing: much *= 0.5 if by_wing else 0.3 # the battle waits for you
	# in a raid the town and your wingmen help, but the fight is yours to win
	if u.wave > 0 and (by != Unit.Team.YOU or by_wing): much *= 0.5 if by_wing else 0.2
	if u.field > 0.0: # a hired pilot with a force field
		var held := minf(u.field, much)
		u.field -= held
		much -= held
		u.lit = 1.0
	u.hp -= much
	u.flash = 1.0
	if by == Unit.Team.YOU and not by_wing and not by_gun and much > 0.0:
		hit_mark = 1.0
		if absf(clock - _tick_at) > 0.055:
			_tick_at = clock
			player.sound.tick(u.hp <= 0.0)
	if by == Unit.Team.YOU: u.hunting = true
	if u.spec.move == "air" and u.hp < float(u.spec.hp) * 0.55 and u.smoke == null:
		u.smoke = fx.trail(1.2, 2.6, Color(0.16, 0.15, 0.15, 0.5))
	if u.hp > 0.0: return
	end_unit(u, by)


## It is beaten: burning, sinking, or gone.
func end_unit(u: Unit, by: int) -> void:
	if player.net: player.net.died(u)
	var last := u.smoke
	if last: last.on = false
	u.smoke = null
	if u.spec.has("rotor"): u.vel += u.rot.x * 9.0 * u.side - u.rot.z * 4.0 # it slides off to one side
	match u.spec.move:
		"air":
			if randf() < 0.7 and u.height > 60.0: # burns all the way down
				u.falling = 9.0
				u.smoke = fx.trail(3.0, 6.0, Color(0.05, 0.045, 0.045, 0.9), 2.0)
				fx.boom("air", u.pos, 0.75)
				var which := u.get_instance_id() # not the plane itself: it may be gone before the sound is
				fx.heard.append(["falling", u.pos, 1.0, func() -> Vector3: return (instance_from_id(which) as Unit).pos if is_instance_id_valid(which) else Vector3.INF])
			else:
				_gone(u)
				fx.boom("air", u.pos, 1.0 if u.kind == "fighter" else 1.9)
				_scatter(u)
		"sea", "deep":
			u.falling = 26.0
			fx.boom("ground" if u.height > -3.0 else "splash", u.pos + Vector3(0, 3, 0), 1.7)
			u.smoke = fx.trail(5.0, 7.0, Color(0.05, 0.045, 0.045, 0.8), 0.6)
		_:
			_gone(u)
			fx.boom("ground", u.pos + Vector3(0, 1, 0), 1.25)
			if not u.kind in ["sac", "seal", "eye", "generator", "core", "knee", "heart", "cooler"] and not u.spec.has("orb"): fx.blaze(u.pos, 24.0)
			if u.kind in ["sac", "seal", "eye", "heart"]: # nothing of these is left hanging in the air
				killed.emit(u, by == Unit.Team.YOU)
				return
			for mi: MeshInstance3D in u.find_children("*", "MeshInstance3D", true, false): mi.material_overlay = _burnt
			if u.turret: u.turret.rotation.z = randf_range(-0.3, 0.3)
			u.visible = true # the burnt shell stays
			u.smoke = fx.trail(2.5, 7.0, Color(0.06, 0.055, 0.05, 0.7), 0.4, 6.0)
	killed.emit(u, by == Unit.Team.YOU)


func _gone(u: Unit) -> void:
	u.alive = false
	u.died = clock
	u.visible = false
	if mark == u: mark = null


func _scatter(u: Unit) -> void:
	# burning bits, drawn as short thick smoke trails
	for i in 7:
		flares.append([u.pos, u.vel * 0.7 + Vector3(randf_range(-1, 1), randf_range(-0.2, 1), randf_range(-1, 1)) * 34.0, 0.0, fx.trail(0.9, 1.6, Color(0.06, 0.055, 0.05, 0.85), 2.5)])


var slid := Vector3.ZERO # how far the world moved under us this frame
func _reload(dt: float) -> void:
	missiles_left = minf(missiles_left + dt / 7.0 * quick("missile"), carry("missile"))
	torpedoes_left = minf(torpedoes_left + dt / 7.0 * quick("torpedo"), carry("torpedo"))
	flares_left = minf(flares_left + dt / 6.0 * quick("flare"), carry("flare"))


## You are parked at a shop. The clock stands still; only smoke drifts off, and your racks fill up.
func rest(dt: float, moved: Vector3) -> void:
	slid = moved
	locking = 0.0
	_reload(dt)
	fx.update(dt, moved, player.cam.position)
	for x: Array in fx.burns: scorch.add(frame, x[0], x[1], clock)
	fx.burns.clear()
	scorch.update(frame, clock)


## Whatever was on its way to you has lost you, and nobody shoots again at once.
func shake_off() -> void:
	for m in missiles:
		if m.at_you and not m.fooled:
			m.fooled = true
			m.bait = m.pos + m.vel * 9.0
	rounds = rounds.filter(func(r: Array) -> bool: return not hostile(r[3], Unit.Team.YOU))
	for u in units:
		u.lock = 0.0
		u.wait_missile = maxf(u.wait_missile, 5.0)
		u.wait_gun = maxf(u.wait_gun, 2.5)


func step(dt: float, moved: Vector3) -> void:
	slid = moved
	clock += dt
	blocks.gather()
	jam = maxf(jam - dt, 0.0)
	hit_mark = maxf(hit_mark - dt * 5.0, 0.0)
	kill_mark = maxf(kill_mark - dt * 1.6, 0.0)
	streak_for = maxf(streak_for - dt, 0.0)
	if streak_for == 0.0: streak = 0
	_reload(dt)
	var b := frame.basis()
	var back := b.transposed()
	var attackers := 0
	for u in units:
		if u.alive and u.kind == "fighter" and u.mood == "attack" and u.target == null and u.hunting: attackers += 1
	var worst := 0.0
	for u in units:
		u.enter(frame, b)
		if u.alive:
			if u.falling >= 0.0: _fall(u, dt)
			else:
				u.flash = maxf(u.flash - dt * 5.0, 0.0)
				u.unseen = u.unseen + dt if u.hidden else 0.0
				if u.remote or (player.net and player.net.guest() and u.tag >= 0):
					u.follow(frame, b, dt)
					if u.remote: _show_fire(u, dt)
					u.leave(frame, back, dt)
					continue
				_pick(u, dt)
				if u.stunned > 0.0: # cannot see or shoot, flies on blindly
					u.stunned -= dt
					u.hunting = false
					u.lock = 0.0
				match u.spec.move:
					"air":
						if u.team == Unit.Team.YOU and not u.hunting:
							_think_wing(u, dt)
							if u.spec.has("rotor"): Copter.spin(u, dt)
						elif u.spec.has("rotor"): Copter.think(self, u, dt)
						else: attackers = _think_air(u, dt, attackers)
					"land", "still": _think_land(u, dt)
					"sea": _think_boat(u, dt)
					"deep": _think_sub(u, dt)
					"fixed": _think_fixed(u, dt)
				if u.target == null and u.hunting: worst = maxf(worst, u.lock)
		u.leave(frame, back, dt if u.alive else 0.0)
		if u.smoke: fx.feed(u.smoke, u.pos + (Vector3(0, 2.0 + randf(), 0) if not u.alive else Vector3.ZERO), dt)
		if u.smoke and not u.alive and clock - u.died > 40.0:
			u.smoke.on = false
			u.smoke = null
	locking = worst if you_can_be_seen() else 0.0
	_step_rounds(dt, moved)
	_step_missiles(dt, moved)
	_step_flares(dt, moved)
	_step_mark(dt)
	_step_gunner(dt)
	bombs.step(dt, moved)
	_bump(dt)
	fx.pyres(units.filter(func(u: Unit) -> bool: return u.alive and u.falling >= 0.0 and u.spec.move == "air" and u.pos.length() < 5000.0).map(func(u: Unit) -> Array: return [u.pos, u.vel.normalized(), 1.0 if u.kind == "fighter" else 1.8]))
	fx.update(dt, moved, player.cam.position)
	for x: Array in fx.burns: scorch.add(frame, x[0], x[1], clock)
	fx.burns.clear()
	scorch.update(frame, clock)
	# forget the long dead
	for i in range(units.size() - 1, -1, -1):
		var u := units[i]
		if not u.alive and clock - u.died > 65.0 and (u.spec.move == "air" or u.pos.length() > 9000.0):
			drop(u)


## Your friend's rounds, drawn here. Their own game counts the hits.
func _show_fire(u: Unit, dt: float) -> void:
	u.wait_gun -= dt
	if not u.copy_fire or u.gear.is_empty() or u.wait_gun > 0.0 or rounds.size() > 180: return
	u.wait_gun = maxf(float(u.gear.every), 0.05)
	_side = -_side
	rounds.append([u.pos + u.rot * Vector3(1.98 * _side, -0.16, -3.0), (frame.dir_to_world(u.copy_aim)).normalized() * float(u.gear.speed) + u.vel, 0.0, u.team, 0.0, 0.0, 1.0])


func drop(u: Unit) -> void:
	if u.smoke: u.smoke.on = false
	if mark == u: mark = null
	for o in units:
		if o.target == u: o.target = null; o.hunting = false
	for m in missiles:
		if m.target == u: m.target = null; m.fooled = true; m.bait = m.pos + m.vel * 9.0
	units.erase(u)
	u.queue_free()


func _fall(u: Unit, dt: float) -> void:
	u.falling -= dt
	var floor_y := maxf(u.ground if not is_nan(u.ground) else 0.0, 0.0)
	if u.spec.move == "air":
		u.vel += Vector3(0, -13.0, 0) * dt
		if randf() < dt * 0.9: # it keeps coming apart on the way
			fx.boom("pop", u.pos, randf_range(0.7, 1.3))
			flares.append([u.pos, u.vel * 0.8 + Vector3(randf_range(-1, 1), randf_range(-0.5, 1), randf_range(-1, 1)) * 22.0, 0.0, fx.trail(0.7, 1.5, Color(0.06, 0.055, 0.05, 0.8), 2.0)])
		u.vel *= exp(-0.12 * dt)
		if u.spec.has("rotor"): # round and round, all the way down
			Copter.spin(u, dt * 0.4)
			u.rot = (Basis(Vector3.UP, 5.0 * u.side * dt) * u.rot).orthonormalized()
		else: u.rot = (Basis(u.vel.normalized(), 3.2 * u.side * dt) * u.rot.orthonormalized().slerp(Basis.looking_at(u.vel.normalized(), u.rot.y), 1.0 - exp(-1.2 * dt))).orthonormalized()
		if u.height < floor_y + 3.0 or u.falling <= 0.0:
			if u.smoke: u.smoke.on = false
			u.smoke = null
			fx.boom("splash" if floor_y <= 0.5 and u.height < 8.0 else ("ground" if u.height < floor_y + 8.0 else "air"), u.pos, 1.7 if u.kind == "fighter" else 2.8)
			if floor_y > 0.5 and u.height < floor_y + 8.0: fx.blaze(Vector3(u.pos.x, u.pos.y - u.height + floor_y, u.pos.z), 30.0, 1.4)
			_gone(u)
	else: # roll over and go down slowly
		u.vel = u.vel * exp(-0.6 * dt)
		u.vel.y = -0.9 - (26.0 - u.falling) * 0.12
		u.rot = (Basis(u.rot.z, 0.05 * u.side * dt) * Basis(u.rot.x, 0.022 * dt) * u.rot).orthonormalized()
		if u.height < -12.0 and u.smoke:
			u.smoke.on = false
			u.smoke = null
		if u.falling <= 0.0: _gone(u)


# ------------------------------------------------------------------ thinking

## Chooses whom to fight: a look round every second or so.
func _pick(u: Unit, dt: float) -> void:
	u.mood_for -= dt
	u.phase += dt
	if u.flares < u.flares_most and fmod(u.phase, 14.0 if u.flares_most < 4 else 11.0) < dt: u.flares += 1
	if u.spec.has("inert"): return
	if u.hunting and u.target != null and (not is_instance_valid(u.target) or not (u.target as Unit).alive or (u.target as Unit).falling >= 0.0):
		u.hunting = false
		u.target = null
	if u.leaving:
		u.hunting = false
		u.target = null
		return
	if fmod(u.phase, 1.0) > dt: return
	var best := SEE if u.team != Unit.Team.YOU else 2800.0 # wingmen stay near you
	if u.team == Unit.Team.YOU and (u.pos.distance_to(me()) > 4200.0 or player.flight.mode == Flight.Mode.LANDED or u.rest): best = 0.0
	var found := false
	var who: Object = null
	if hostile(u.team, Unit.Team.YOU) and you_can_be_seen() and not player.resting():
		var d := u.pos.distance_to(me()) * (0.8 if u.team == Unit.Team.LOCALS else 1.0)
		if d < best:
			best = d
			found = true
	for o in units:
		if o.alive and o.falling < 0.0 and not o.safe and hostile(u.team, o.team):
			var d := u.pos.distance_to(o.pos) * ((1.0 if o.spec.move == "air" else 1.5) if u.role == "" else (1.7 if o.spec.move in ["air", "deep"] else 0.7) if u.role == "bomber" else (1.0 if o.spec.move == "air" else 2.0))
			if u.team == Unit.Team.YOU and o == u.target: d *= 0.6 # stays with the one it is after
			if d < best:
				best = d
				who = o
				found = true
	if found and who != u.target: u.lock = 0.0
	u.hunting = found
	u.target = who if found else null


func _lead(from: Vector3, own: Vector3, t: Object, speed: float, drop := 1.0) -> Vector3:
	var rel := place_of(t) - from
	var v := speed_of(t) - own
	var time := rel.length() / speed
	for i in 2: time = (rel + v * time).length() / speed
	return rel + v * time + Vector3(0, 4.905 * drop * time * time, 0)


func _think_air(u: Unit, dt: float, attackers: int) -> int:
	var up := u.up(frame)
	var way := u.vel.normalized()
	var floor_y := maxf(u.ground if not is_nan(u.ground) else 0.0, 0.0)
	if player.campaign: floor_y += maxf(player.campaign.roof(u.pos), player.campaign.roof(u.pos + u.vel * 1.6))
	var rocks := maxf(blocks.roof(u.pos), blocks.roof(u.pos + u.vel * 2.0))
	floor_y = maxf(floor_y, rocks)
	var over := u.height - floor_y
	var fast: float = u.spec.fast
	var want := way
	var hard := 0.6
	var target_ok := u.hunting and u.kind != "gold"
	if target_ok and u.team == Unit.Team.YOU and u.field_most > 0.0 and u.turret: # the turret has its own trigger
		var keep := [u.wait_gun, u.burst]
		u.wait_gun = u.wait_turret
		u.burst = u.burst_turret
		_shoot_turret(u, dt, 700.0, 1100.0, 0.14, 4.0 + u.level * 0.5)
		u.wait_turret = u.wait_gun
		u.burst_turret = u.burst
		u.wait_gun = keep[0]
		u.burst = keep[1]
	if target_ok:
		var rel := place_of(u.target) - u.pos
		var far := rel.length()
		var tv := speed_of(u.target)
		var t_way := tv.normalized() if tv.length() > 5.0 else Vector3.ZERO
		var chased := t_way.dot(-rel / maxf(far, 1.0)) > 0.93 and far < 1100.0
		if u.mood == "patrol":
			u.mood = "attack" if u.target != null or u.kind == "heavy" or attackers < MOST_ATTACKERS else "wait"
			u.stale = 0.0
			if u.mood == "attack" and u.target == null and u.kind == "fighter": attackers += 1
			u.mood_for = 6.0
		if u.mood == "wait" and attackers < MOST_ATTACKERS:
			u.mood = "attack"
			attackers += 1
		if u.kind == "heavy":
			# keeps its distance and lets the turret work
			want = (rel.slide(up).normalized() * (1.0 if far > 1500.0 else -0.2) + up.cross(rel.normalized()) * u.side).normalized()
			_shoot_turret(u, dt, 620.0, 1500.0, 0.16, 5.0)
			_try_missile(u, rel, far, dt, 15.0)
		elif u.role == "bomber" and u.target != null and (u.target as Unit).spec.move in ["land", "still", "sea"]:
			want = _bomb_run(u, rel, up, way, dt)
			fast = 180.0
			hard = 1.2
		else:
			match u.mood:
				"attack":
					var aim := _lead(u.pos, u.vel, u.target, 720.0).normalized()
					want = aim
					u.stale += dt
					# two equal planes would circle for ever: your wingmen pull harder until they get a shot
					hard = 1.0 + minf(u.stale * 0.12, 1.4 if u.team == Unit.Team.YOU else (0.9 if u.kind == "rival" else 0.45))
					fast = clampf(tv.length() + (far - 250.0) * 0.14, float(u.spec.slow), float(u.spec.fast))
					var off := way.angle_to(aim)
					if off > 0.7 and far > 260.0: fast = float(u.spec.slow) * 1.12 # brakes to turn tightly, then comes back in
					elif off < 0.35 and far > 900.0: fast = float(u.spec.fast) * 1.12
					if chased and u.target == null and u.level > 0 and off > 1.2: # you are behind it; nose to nose it holds on and shoots
						u.mood = "dodge"
						u.mood_for = randf_range(2.5, 4.0)
						u.side = -u.side
					if far < 170.0 + maxf(-rel.normalized().dot(tv - u.vel), 0.0) * 0.35:
						u.mood = "extend"
						u.mood_for = randf_range(1.2, 2.2) if u.kind == "rival" else randf_range(2.2, 4.2)
						u.side = -1.0 if randf() < 0.5 else 1.0
					elif way.angle_to(aim) < 0.075 and far < 1000.0:
						u.stale = maxf(u.stale - dt * 6.0, 0.0)
						_shoot_nose(u, aim, dt)
					_try_missile(u, rel, far, dt, 13.0 if u.role == "" else 18.0 if u.role == "bomber" else 8.0 / (1.0 + 0.5 * u.skill))
				"dodge": # break hard, changing sides
					var sw := signf(sin(u.phase * 2.4))
					want = (way + way.cross(up).normalized() * 1.3 * sw + up * 0.45 * cos(u.phase * 1.3)).normalized()
					hard = 1.1
					if u.mood_for <= 0.0: u.mood = "attack"
				"extend":
					want = (way - rel.normalized() * 0.4 + way.cross(up).normalized() * 0.6 * u.side + up * 0.28).normalized()
					if u.mood_for <= 0.0: u.mood = "attack"
				_: # hang around outside until it is their turn
					want = (rel.slide(up).normalized() * clampf((far - 1700.0) / 900.0, -1.0, 1.0) + up.cross(rel.normalized()) * u.side + up * clampf((rel.y + 250.0) / 800.0, -0.4, 0.4)).normalized()
					fast *= 0.85
	else:
		u.mood = "patrol"
		u.lock = maxf(u.lock - dt, 0.0)
		var rel := frame.to_world(u.home[0], u.home[1], u.home[2]) - u.pos
		var flat := rel.slide(up)
		want = (flat.normalized() * clampf((flat.length() - 1100.0) / 700.0, -0.6, 1.0) + up.cross(flat.normalized()) * u.side).normalized()
		want = (want + up * clampf(rel.dot(up) / 500.0, -0.35, 0.35)).normalized()
		fast = float(u.spec.slow) * 1.15
		if u.leads and flat.length() > 1800.0: fast = float(u.spec.fast) * (1.0 if u.pos.distance_to(me()) < 1800.0 else 0.68) # leads you there, and waits when you fall behind
	if u.wave > 0: # raiders came for the town: they never let a chase take them far from it
		var back := (frame.to_world(u.home[0], u.home[1], u.home[2]) - u.pos).slide(up)
		if back.length() > 5000.0:
			want = back.normalized()
			fast = u.spec.fast
	if u.kind == "gold": # only wants to get away, weaving
		var gap := u.pos - me()
		want = (gap.slide(up).normalized() * 0.9 + way.cross(up).normalized() * sin(u.phase * 0.8) * 0.75 + up * clampf((450.0 - over) / 400.0, -0.3, 0.5)).normalized()
		fast = float(u.spec.fast) if gap.length() < 2200.0 else 140.0
		hard = 1.0
	for x in bigs: want += x.shove(u.pos) * 1.6
	if orbit: want += orbit.shove(u.pos, u.vel) * 1.8
	# keep apart, and never into the ground
	for o in units:
		if o != u and o.alive and o.spec.move == "air":
			var gap := u.pos - o.pos
			if gap.length_squared() < 4900.0: want += gap.normalized() * 0.6
	# fights stay low, where there is something to see
	var roof := maxf(floor_y + 2200.0, place_of(u.target).y - 200.0 if u.hunting and u.target == null else 0.0)
	if u.height > roof: want = want.slide(up).normalized() - up * clampf((u.height - roof) / 900.0, 0.0, 0.5)
	var sink := -u.vel.dot(up)
	var room := 130.0 + maxf(sink, 0.0) * 3.2
	if over < room or is_nan(u.ground) and u.height < 500.0:
		want = want.slide(up).normalized() + up * clampf((room - over) / room * 2.2, 0.15, 1.6)
		hard = 1.25
	u.fly_toward(want.normalized(), fast, up, dt, hard)
	if not is_nan(u.ground) and u.ground > 0.0 and u.height < u.ground + 7.0: # a steep slope: it slides up over it
		u.pos += up * minf(u.ground + 7.0 - u.height, 260.0 * dt)
		if u.vel.dot(up) < 0.0: u.vel = u.vel.slide(up)
	return attackers


## Over the target, level, letting go so that the bombs come down on it; then out, round and in again.
func _bomb_run(u: Unit, rel: Vector3, up: Vector3, way: Vector3, dt: float) -> Vector3:
	u.wait_missile -= dt
	var t := u.target as Unit
	var flat := rel.slide(up)
	var high := -rel.dot(up)
	var secs := Bombs.fall_time(high, u.vel.dot(up))
	var miss := (flat + (t.vel - u.vel).slide(up) * secs).length()
	if u.wait_missile <= 0.0 and high > 90.0 and miss < minf(35.0 + secs * secs * 3.0, 150.0): # the fins do the rest
		u.burst = u.burst - 1 if u.burst > 0 else u.skill
		u.wait_missile = 0.35 if u.burst > 0 else 5.0
		bombs.drop_from(u, t)
	var level := up * clampf((330.0 - high) / 350.0, -0.35, 0.5)
	if flat.length() < 260.0 or way.dot(flat) < 0.0 and flat.length() < 1700.0: return (way.slide(up).normalized() + level).normalized()
	return (flat.normalized() + level).normalized()


## Some enemies throw flares too, and break away.
func _their_flares(m: Missile, u: Unit) -> void:
	m.dodged = true
	if m.tired: # a hard break at the last moment
		m.fooled = true
		m.bait = u.pos + u.vel.normalized() * 260.0 + u.rot.y * (90.0 if randf() < 0.5 else -90.0)
		u.mood = "dodge"
		u.mood_for = 1.6
		u.side = -u.side
		if u.flares < 1: return
	elif u.flares < 1: return
	u.flares -= 1
	u.mood = "dodge"
	u.mood_for = 2.2
	u.side = -u.side
	for i in 5:
		var a := (i - 2) * 0.5
		flares.append([u.pos + u.rot.z * 5.0, u.vel * 0.8 + u.rot * Vector3(sin(a) * 30.0, -8.0, 12.0), 0.0, fx.trail(0.6, 1.8, Color(0.75, 0.75, 0.75, 0.45), 0.6)])
	fx.heard.append(["flares", u.pos, 1.0])
	if randf() < (0.8 if u.flares_most < 4 else 0.65):
		m.fooled = true
		m.bait = u.pos + u.rot.z * 60.0 - Vector3(0, 60, 0)


## Where your wingmen fly when there is nobody to fight, in your ship's own directions.
const SLOTS := [Vector3(-34, -2, -36), Vector3(34, -2, -36), Vector3(62, 4, -78), Vector3(-62, 4, -78), Vector3(92, 9, -118), Vector3(-92, 9, -118)] # ahead of the camera, so you see them

func _think_wing(u: Unit, dt: float) -> void:
	var f := player.flight
	var up := u.up(frame)
	u.mood = "patrol"
	u.lock = 0.0
	var floor_y := maxf(u.ground if not is_nan(u.ground) else 0.0, 0.0)
	if f.mode != Flight.Mode.FLY or f.vel.length() < 75.0: # circle above while you land, dive, or hang around
		var rel := me() + Vector3(0, maxf(260.0, floor_y + 200.0 - f.altitude), 0) - u.pos
		var flat := rel.slide(up)
		var want := (flat.normalized() * clampf((flat.length() - 420.0) / 250.0, -0.6, 1.0) + up.cross(flat.normalized()) * u.side + up * clampf(rel.dot(up) / 200.0, -0.4, 0.5)).normalized()
		u.fly_toward(want, 120.0, up, dt, 1.0)
		return
	var look := Basis.looking_at(f.vel.normalized(), Vector3.UP if absf(f.vel.normalized().y) < 0.95 else f.basis.y)
	var slot := me() + look * (SLOTS[u.phase_slot] as Vector3)
	slot.y = maxf(slot.y, floor_y + 28.0)
	var rel := slot - u.pos
	var far := rel.length()
	if far > 5200.0: # left behind by your engines: catches up out of sight
		var p := me() + look * Vector3(SLOTS[u.phase_slot].x * 4.0, 60.0, 900.0)
		var d := frame.dir_to_planet(p + Vector3(0, frame.radius, 0))
		u.at = [float(d.x), float(d.y), float(d.z)]
		u.pos = p
		u.vel = f.vel
		return
	# settle in: match your speed and close the gap smoothly
	var want_v := f.vel + rel * clampf(1.3 - far / 900.0, 0.5, 1.3)
	var most := f.vel.length() + clampf(far * 0.6, 12.0, 130.0)
	want_v = want_v.limit_length(most)
	for x in bigs: want_v += x.shove(u.pos) * 90.0
	if orbit: want_v += orbit.shove(u.pos, u.vel) * 110.0
	u.vel = u.vel.lerp(want_v, 1.0 - exp(-(2.2 if far < 300.0 else 1.2) * dt))
	var way := u.vel.normalized()
	var near := clampf(1.0 - far / 120.0, 0.0, 1.0)
	var lean := up + (u.vel - f.vel).slide(up) * 0.012 * (1.0 - near)
	var pose := Basis.looking_at(way, lean.normalized() if absf(lean.normalized().dot(way)) < 0.98 else u.rot.y)
	if near > 0.0 and f.spin_dir == 0.0: pose = pose.slerp(f.basis.orthonormalized(), near * 0.9) # banks when you bank
	u.rot = u.rot.orthonormalized().slerp(pose, 1.0 - exp(-5.0 * dt)).orthonormalized()


## It cannot see you, so it can neither lock on nor shoot at you.
## Against you they aim worse than against each other.
func _shaky(u: Unit) -> float:
	return 1.5 if u.target == null and u.team != Unit.Team.YOU else 1.0


func blind(u: Unit) -> bool:
	return u.target == null and u.hidden


func _shoot_nose(u: Unit, aim: Vector3, dt: float) -> void:
	u.wait_gun -= dt
	if u.wait_gun > 0.0 or blind(u): return
	if u.burst <= 0:
		u.burst = 9
	u.burst -= 1
	u.wait_gun = 0.095 if u.burst > 0 else randf_range(0.7, 1.6)
	u.side = u.side
	_side = -_side
	var miss := 0.011 / skill * _shaky(u) if u.team != Unit.Team.YOU else 0.007 / (1.0 + u.level * 0.2)
	var d := (aim + Vector3(randfn(0, miss), randfn(0, miss), randfn(0, miss))).normalized()
	_fire(u.pos + u.rot * Vector3(1.5 * _side, -0.24, -4.0), d * 720.0 + u.vel, u.team, 4.0 if u.team != Unit.Team.YOU else 7.0 + u.level * 1.5 + (5.0 if u.skill > 1 else 0.0), 0.0, 1.0 if u.skill < 2 or u.team != Unit.Team.YOU else 2.2)


func _shoot_turret(u: Unit, dt: float, speed: float, reach: float, every: float, hurt: float) -> void:
	if not u.hunting: return
	var from := u.muzzle()
	var aim := _lead(from, u.vel, u.target, speed)
	var off := u.aim_gun(aim.normalized(), dt)
	u.wait_gun -= dt
	if aim.length() > reach or off > 0.09 or u.wait_gun > 0.0 or blind(u): return
	if u.burst <= 0: u.burst = 7
	u.burst -= 1
	u.wait_gun = every if u.burst > 0 else randf_range(1.0, 2.0)
	var miss := 0.009 / skill * _shaky(u)
	_fire(from, (aim.normalized() + Vector3(randfn(0, miss), randfn(0, miss), randfn(0, miss))).normalized() * speed + u.vel, u.team, hurt, 0.0, 1.2)


func _try_missile(u: Unit, rel: Vector3, far: float, dt: float, every: float) -> void:
	u.wait_missile -= dt
	var nose := (-u.rot.z).dot(rel / maxf(far, 1.0))
	var sees := far > 500.0 and far < 3200.0 and (nose > 0.8 or u.kind != "fighter") and jam <= 0.0 and not blind(u)
	if u.target == null and player.flight.mode == Flight.Mode.WATER: sees = false
	if not sees or u.wait_missile > 0.0:
		u.lock = maxf(u.lock - dt * 0.8, 0.0)
		return
	u.lock += dt / 2.6 * _veil(u)
	if u.lock >= 1.0:
		u.lock = 0.0
		u.wait_missile = every * randf_range(0.8, 1.5) / skill
		var m := launch(u.pos - u.rot.y * 1.5 + Vector3(0, 4.0 if u.spec.move != "air" else 0.0, 0), u.vel, -u.rot.z if u.spec.move == "air" else (rel.normalized() + Vector3.UP * 0.9).normalized(), u.team, u.target, u.target == null)
		m.wing = u.team == Unit.Team.YOU
		if m.wing and u.role != "bomber": for i in u.skill: # the better ones fire two or three at once
			var also := launch(u.pos - u.rot.y * 1.5 + u.rot.x * (3.5 if i else -3.5), u.vel, (-u.rot.z + u.rot.x * (0.25 if i else -0.25)).normalized() if u.spec.move == "air" else Vector3.UP, u.team, u.target, false)
			also.wing = true
		if player.net: player.net.missile(m)


func _think_land(u: Unit, dt: float) -> void:
	if is_nan(u.ground) or u.spec.has("inert"): return
	if player.campaign: player.campaign.keep_dry(u)
	var up := u.up(frame)
	var y := u.ground
	if u.spec.move == "land":
		# a slow patrol circle around its post
		var rel := frame.to_world(u.home[0], u.home[1], u.home[2]) - u.pos
		var flat := rel.slide(up)
		var want := (flat.normalized() * clampf((flat.length() - 45.0) / 30.0, -0.5, 1.0) + up.cross(flat.normalized()) * u.side).normalized() if flat.length() > 2.0 else -u.rot.z
		var ang := (-u.rot.z).signed_angle_to(want, up)
		u.rot = Basis(up, clampf(ang, -0.5, 0.5) * dt) * u.rot
		u.vel = (-u.rot.z).slide(up).normalized() * float(u.spec.get("drive", 6.0))
		if u.spec.has("legs"): Legs.walk(u, dt)
	u.rot = u.rot.orthonormalized().slerp(Basis.looking_at((-u.rot.z).slide(up).normalized(), up), 1.0 - exp(-4.0 * dt))
	u.set_height(frame, y)
	u.pos = frame.to_world(u.at[0], u.at[1], u.at[2])
	if not u.hunting:
		u.lock = maxf(u.lock - dt, 0.0)
		return
	var rel2 := place_of(u.target) - u.pos
	var far := rel2.length()
	match u.kind:
		"tank", "police_tank": _shoot_turret(u, dt, 560.0, 1500.0, 0.42, 7.0)
		"stalker": _shoot_turret(u, dt, 620.0, 1500.0, 0.30, 7.0)
		"ogre":
			_flak(u, dt, 3000.0, 2.6, 16.0)
			_try_missile(u, rel2, far, dt, 14.0)
		"launcher":
			u.aim_gun((rel2 + Vector3(0, far * 0.12, 0)).normalized(), dt, 0.9)
			_try_missile(u, rel2, far, dt, 11.0)
		"artillery": _flak(u, dt, 3600.0, 2.4)
		"siege": _flak(u, dt, 6500.0, 3.4, 40.0, 6.5) # you see these shells coming, and should


const TRAIN_CLOSE := 480.0

## Guns bolted to the great ship.
func _think_fixed(u: Unit, dt: float) -> void:
	if u.kind in ["sac", "seal", "eye"]: return # carried by the leviathan or the Warden
	u.vel = u.ride
	if u.kind in ["generator", "core", "heart", "cooler"] or u.spec.has("inert") or u.spec.has("orb") or not u.hunting: return
	var rel := place_of(u.target) - u.pos
	if u.kind == "deckgun": _flak(u, dt, 3200.0, 2.8)
	elif u.kind == "railgun": # the armoured train: a shot now and then, and in earnest only when you are right behind it
		var close := rel.length() < TRAIN_CLOSE
		if close: u.wait_gun = minf(u.wait_gun, 2.8)
		_flak(u, dt, 1300.0, 2.6 if close else 7.5, 9.0, 2.2)
	else:
		u.aim_gun((rel + Vector3(0, rel.length() * 0.12, 0)).normalized(), dt, 0.9)
		_try_missile(u, rel, rel.length(), dt, 14.0 if u.kind != "raillauncher" else 26.0)


## Big guns: shells timed to burst where you are going to be.
func _flak(u: Unit, dt: float, reach: float, every: float, hard := 22.0, size := 3.0) -> void:
	var from := u.muzzle()
	var aim := _lead(from, Vector3.ZERO, u.target, 620.0)
	var off := u.aim_gun(aim.normalized(), dt, 0.55)
	u.wait_gun -= dt
	if aim.length() > reach or aim.length() < 250.0 or off > 0.12 or u.wait_gun > 0.0 or blind(u): return
	u.wait_gun = every * randf_range(0.8, 1.3)
	var miss := 0.014 / skill * _shaky(u)
	var d := (aim.normalized() + Vector3(randfn(0, miss), randfn(0, miss), randfn(0, miss))).normalized()
	_fire(from, d * 620.0, u.team, hard, aim.length() / 620.0 * randf_range(0.95, 1.03), size)
	fx.boom("flak", from, size * 0.23)


func _sail(u: Unit, dt: float, speed: float, y: float) -> void:
	var up := u.up(frame)
	var rel := frame.to_world(u.home[0], u.home[1], u.home[2]) - u.pos
	var flat := rel.slide(up)
	var want := (flat.normalized() * clampf((flat.length() - 420.0) / 200.0, -0.5, 1.0) + up.cross(flat.normalized()) * u.side).normalized() if flat.length() > 2.0 else -u.rot.z
	if not is_nan(u.ground) and u.ground > y - 9.0: want = flat.normalized() if flat.length() > 30.0 else want
	var way := (-u.rot.z).slide(up).normalized()
	var ang := way.signed_angle_to(want, up)
	way = way.rotated(up, clampf(ang * 0.5, -0.16, 0.16) * dt)
	var bob := Vector3(sin(u.phase * 0.71) * 0.02, 0, sin(u.phase * 0.53) * 0.035 - clampf(ang, -1, 1) * 0.06)
	u.rot = Basis.looking_at(way, up) * Basis.from_euler(bob)
	u.vel = way * speed
	u.set_height(frame, lerpf(u.height, y, 1.0 - exp(-0.7 * dt)))
	u.pos = frame.to_world(u.at[0], u.at[1], u.at[2])


func _think_boat(u: Unit, dt: float) -> void:
	var wave := player.ocean.get_wave_height(Vector3(u.pos.x, 0, u.pos.z)) * 0.6 if u.pos.length() < 1500.0 else 0.0
	_sail(u, dt, float(u.spec.get("drive", 13.0)), wave)
	if not u.hunting: return
	var rel := place_of(u.target) - u.pos
	if u.target == null and player.flight.altitude < -6.0: # rolls depth charges when you hide below it
		u.wait_gun -= dt
		if rel.length() < 260.0 and u.wait_gun <= 0.0:
			u.wait_gun = 2.2
			flares.append([u.pos, Vector3(randf_range(-6, 6), 4, randf_range(-6, 6)), 0.0, null, clampf(player.flight.altitude, -70.0, -14.0), u.team])
		return
	_shoot_turret(u, dt, 640.0, 1700.0, 0.12, 4.0)
	_try_missile(u, rel, rel.length(), dt, 16.0)


func _think_sub(u: Unit, dt: float) -> void:
	var under := u.target == null and player.flight.mode == Flight.Mode.WATER or u.target != null and (u.target as Unit).height < -4.0
	var y := -34.0 if under or not u.hunting else -3.4 # comes up to fire at things in the sky
	if not is_nan(u.ground): y = maxf(y, minf(u.ground + 14.0, -3.4))
	_sail(u, dt, float(u.spec.get("drive", 11.0)), y)
	if not u.hunting: return
	var rel := place_of(u.target) - u.pos
	var far := rel.length()
	if under:
		u.wait_missile -= dt
		if far < 750.0 and far > 60.0 and not blind(u): u.lock += dt / 2.5 * _veil(u)
		if u.lock >= 1.0 and u.wait_missile <= 0.0:
			u.lock = 0.0
			u.wait_missile = 8.0 / skill
			var m := launch(u.pos - u.rot.z * 34.0, u.vel, (rel.normalized() - u.rot.z).normalized(), u.team, u.target, u.target == null)
			m.wet = true
			m.top = 62.0
			m.life = 14.0
			m.agile = 0.55
			if player.net: player.net.missile(m)
	elif u.height > -6.0:
		_try_missile(u, rel, far, dt, 12.0)


# ------------------------------------------------------------------ rounds and missiles

func _fire(from: Vector3, v: Vector3, team: int, hurt: float, fuse: float, size: float) -> void:
	if rounds.size() < 210: rounds.append([from, v, 0.0, team, hurt, fuse, size])
	if from.length_squared() < 810000.0 and clock > _gun_heard: # their guns, when they are near enough to hear
		_gun_heard = clock + 0.07
		fx.heard.append(["gunfire", from, size])
	if player.net: player.net.shot(from, v, team, hurt, fuse, size)


## Tests one flying round against everything it could hurt. Returns true if it hit.
func hits(a: Vector3, b: Vector3, team: int, much: float, wide := 0.0, yours := false) -> bool:
	for u in units:
		if not u.alive or u.team == team or u.falling >= 0.0 or not (hostile(team, u.team) or yours): continue
		var r: float = float(u.spec.r) + wide
		var h: float = u.spec.half
		var reach := r + h + 20.0 + 10.0 * float(u.spec.get("legs", 0.0))
		if (u.pos - b).length_squared() > reach * reach: continue
		var mid := u.pos + u.rot.y * (r * 0.4 if u.spec.move in ["land", "still", "sea"] else 0.0)
		var near := Geometry3D.get_closest_points_between_segments(a, b, mid - u.rot.z * h, mid + u.rot.z * (h + 0.01))
		var touch := near[0].distance_to(near[1]) < r
		if not touch and u.spec.has("legs"): # its body stands high over its feet
			near = Geometry3D.get_closest_points_between_segments(a, b, u.pos, u.pos + u.rot.y * Legs.HIGH * float(u.spec.legs) * 1.15)
			touch = near[0].distance_to(near[1]) < 2.6 * float(u.spec.legs) + 1.0 + wide
		if touch:
			fx.boom("hit", near[0], 1.0)
			hurt_unit(u, much, team)
			return true
	if team == Unit.Team.YOU and player.folk and not by_gun and not by_wing and player.folk.struck(a, b, much, wide):
		fx.boom("hit", b, 1.0)
		return true
	if team == Unit.Team.YOU and player.cable and not by_gun and not by_wing and player.cable.struck(a, b):
		fx.boom("hit", b, 1.0)
		return true
	if team == Unit.Team.YOU and player.rail and not by_gun and not by_wing and player.rail.shot(a, b, much, wide):
		fx.boom("hit", b, 1.0)
		return true
	if player.skyway and player.skyway.struck(a, b) or player.rail and player.rail.struck(a, b):
		fx.boom("hit", b, 1.0)
		return true
	if player.campaign and player.campaign.struck(a, b, much if not by_gun else 0.0, team):
		fx.boom("hit", b, 1.0)
		return true
	if not bigs.is_empty() and big_stops(b) or beast and beast.stops(b) or warden and warden.stops(b) or giant and giant.stops(b) or orbit and orbit.stops(b, team if not by_gun and not by_wing else -1, much):
		fx.boom("hit", a, 1.2)
		return true
	if blocks.cut(a, b):
		fx.boom("hit", b, 1.0)
		return true
	return false


func _step_rounds(dt: float, moved: Vector3) -> void:
	var keep := []
	var mine := me()
	var can := you_can_be_seen()
	var sea := player.flight.water
	for r in rounds:
		var a: Vector3 = r[0]
		r[1] += Vector3(0, -9.81 * dt, 0)
		r[0] += r[1] * dt - moved
		r[2] += dt
		var b: Vector3 = r[0]
		if r[5] > 0.0:
			if r[2] >= r[5]:
				fx.boom("flak", b, 1.3)
				var near := b.distance_to(mine)
				if can and near < 42.0 and hostile(r[3], Unit.Team.YOU): player.hurt(float(r[4]) * (1.0 - near / 60.0), b)
				for u in units:
					if u.alive and hostile(r[3], u.team) and u.pos.distance_to(b) < 40.0: hurt_unit(u, r[4], r[3])
				continue
		elif can and hostile(r[3], Unit.Team.YOU) and (b - mine).length_squared() < 1600.0:
			var c := Geometry3D.get_closest_point_to_segment(mine, a - moved, b)
			if c.distance_to(mine) < 5.5:
				fx.boom("hit", c, 0.8)
				if r[3] == Unit.Team.POLICE: player.law.hit_at = clock
				player.hurt(r[4], a)
				continue
			if r.size() == 7 and c.distance_to(mine) < 20.0 and clock > _whizz_at:
				_whizz_at = clock + 0.09
				fx.heard.append(["whizz", c, 0.9])
			if r.size() == 7 and c.distance_to(mine) < 17.0 and Galaxy.has("graze"): # a near miss, counted once
				r.append(true)
				missiles_left = minf(missiles_left + 0.12, carry("missile"))
				flares_left = minf(flares_left + 0.1, carry("flare"))
		by_gun = r[3] == Unit.Team.YOU and r.size() == 8
		by_wing = r[3] == Unit.Team.YOU and not by_gun
		var struck := hits(a - moved, b, r[3], r[4])
		by_wing = false
		by_gun = false
		if struck: continue
		if player.flight.ground > sea and b.y < player.flight.ground - 1.5 and Vector2(b.x, b.z).length_squared() < 14400.0: # into the ground close to you
			fx.boom("hit", b, 0.7)
			continue
		if b.y < sea and a.y >= sea and player.flight.ground < sea:
			if b.length() < 900.0: fx.boom("splash", b, 0.22 * float(r[6]))
			continue
		if r[2] < (3.4 if r[5] == 0.0 else 9.0): keep.append(r)
	rounds = keep
	var n := mini(rounds.size(), 220)
	_mm.visible_instance_count = n
	for i in n:
		var r: Array = rounds[i]
		var d: Vector3 = ((r[1] as Vector3) - player.flight.vel * (1.0 if can else 0.0)).normalized()
		_mm.set_instance_transform(i, Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT) * Basis.from_scale(Vector3(r[6], r[6], 1.0)), r[0]))
		_mm.set_instance_color(i, [Color(1, 0.55, 0.2), Color(0.35, 1.0, 0.5), Color(1.0, 0.25, 0.2), Color(0.35, 0.6, 1.0), Color(0.45, 1.0, 0.8), Color(1.0, 0.4, 0.75)][r[3]])


## The turret on your back shoots by itself at whatever flies close. Weak, but it never sleeps.
func _step_gunner(dt: float) -> void:
	var n := int(Galaxy.upgrades.get("gunner", 0))
	_gun_wait -= dt
	if n == 0 or not you_can_be_seen() or player.flight.mode != Flight.Mode.FLY: return
	var gun := player.ship.kit.turret
	var best := 750.0 + 100.0 * n
	var pick: Unit = null
	for u in units:
		if not u.alive or u.falling >= 0.0 or u.safe or u.hidden or u.spec.move not in ["air", "friend"] or not hostile(0, u.team): continue
		var d := u.pos.distance_to(me())
		if d < best and player.flight.basis.y.dot((u.pos - me()) / maxf(d, 1.0)) > -0.35: # it cannot shoot through its own plane
			best = d
			pick = u
	if pick == null:
		gun.basis = gun.basis.orthonormalized().slerp(Basis.IDENTITY, 1.0 - exp(-2.0 * dt))
		return
	var aim := _lead(me(), player.flight.vel, pick, 760.0).normalized()
	var l := player.flight.basis.transposed() * aim
	gun.basis = gun.basis.orthonormalized().slerp(Basis.looking_at(l, Vector3.UP if absf(l.y) < 0.97 else Vector3.BACK), 1.0 - exp(-7.0 * dt))
	if _gun_wait > 0.0 or (-gun.basis.z).angle_to(l) > 0.12 or rounds.size() > 200: return
	_gun_wait = 0.17 - 0.03 * n
	player.ship.kit.fired = 1.0
	var d := (aim + Vector3(randfn(0, 0.009), randfn(0, 0.009), randfn(0, 0.009))).normalized()
	var from := me() + player.flight.basis * (gun.position + l * 1.6)
	rounds.append([from, d * 760.0 + player.flight.vel, 0.0, Unit.Team.YOU, 2.0 + n, 0.0, 0.7, "gun"])
	if clock > _gun_heard:
		_gun_heard = clock + 0.12
		fx.heard.append(["gunfire", from + d * 60.0, 0.6])
	if player.net: player.net.shot(from, d * 760.0 + player.flight.vel, Unit.Team.YOU, 0.0, 0.0, 0.7)


func _missile_node() -> Node3D:
	if not _spare.is_empty():
		var s: Node3D = _spare.pop_back()
		s.visible = true
		return s
	if _body_mesh == null:
		var st := SurfaceTool.new()
		var tube := CylinderMesh.new()
		tube.top_radius = 0.13
		tube.bottom_radius = 0.13
		tube.height = 2.6
		tube.radial_segments = 12
		var tip := CylinderMesh.new()
		tip.top_radius = 0.0
		tip.bottom_radius = 0.13
		tip.height = 0.5
		tip.radial_segments = 12
		var lie := Basis(Vector3.RIGHT, -PI / 2.0)
		st.append_from(tube, 0, Transform3D(lie, Vector3.ZERO))
		st.append_from(tip, 0, Transform3D(lie, Vector3(0, 0, -1.55)))
		var fin := BoxMesh.new()
		fin.size = Vector3(0.9, 0.03, 0.4)
		st.append_from(fin, 0, Transform3D(Basis.IDENTITY, Vector3(0, 0, 1.1)))
		st.append_from(fin, 0, Transform3D(Basis(Vector3.FORWARD, PI / 2.0), Vector3(0, 0, 1.1)))
		_body_mesh = st.commit()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.7, 0.7, 0.68)
		mat.roughness = 0.4
		mat.metallic = 0.3
		_body_mesh.surface_set_material(0, mat)
	var n := MeshInstance3D.new()
	n.mesh = _body_mesh
	add_child(n)
	return n


func launch(from: Vector3, own: Vector3, way: Vector3, team: int, target: Object, at_you: bool) -> Missile:
	var m := Missile.new()
	m.pos = from
	m.vel = own + way * (35.0 if team != Unit.Team.YOU else 140.0)
	m.top = 380.0
	m.team = team
	m.target = target
	m.at_you = at_you
	if team == Unit.Team.YOU:
		m.agile = 4.2
		var motor := int(Galaxy.upgrades.get("motor", 0))
		m.top = maxf(560.0 + 70.0 * motor, own.length() + 220.0 + 50.0 * motor) # always leaves your own plane behind
		if target is Unit and (target as Unit).spec.move == "air" and not copying: # a long way to come: they see it, and have time to turn away
			m.tired = randf() < far_miss(from.distance_to((target as Unit).pos), motor)
		m.push = 420.0
		m.hurt = 50.0
		m.life = 9.0 + int(Galaxy.upgrades.get("motor", 0))
	if at_you:
		m.agile = randf_range(0.7, 0.95)
		if randf() < 0.25 and not copying: m.slip = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized() * randf_range(16.0, 30.0)
	m.node = _missile_node()
	m.trail = fx.trail(0.8, 4.6, Color(0.82, 0.82, 0.84, 0.8), 3.0, 5.0)
	m.copy = copying
	if copying and team == Unit.Team.YOU and not at_you: m.hurt = 0.0
	missiles.append(m)
	fx.heard.append(["missile", from, 1.0, func() -> Vector3: return m.pos])
	return m


## How likely a missile is to be shaken off when it was fired from so far away.
static func far_miss(far: float, motor := 0) -> float:
	return clampf((far - 1100.0) / 2900.0, 0.0, 0.8) * (1.0 - 0.17 * motor)


## Your missile: goes for the marked target, or straight ahead without one.
func fire_missile() -> void:
	if not you_can_be_seen(): return
	if wants_torpedo():
		if torpedoes_left < 1.0: return
		torpedoes_left -= 1.0
	else:
		if missiles_left < 1.0: return
		missiles_left -= 1.0
	_shoot_missile()
	if Galaxy.has("salvo"): _shoot_missile()


func _shoot_missile() -> void:
	_side = -_side
	var f := player.flight
	var m := launch(me() + f.basis * Vector3(2.4 * _side, -0.6, -1.0), f.vel, player.aim, Unit.Team.YOU, mark if lock >= 1.0 else null, false)
	if m.target == null:
		m.fooled = true
		m.bait = me() + player.aim * 6000.0
	m.torpedo = wants_torpedo()
	if f.mode == Flight.Mode.WATER:
		m.wet = true
		m.top = maxf(150.0, f.vel.length() + 80.0)
		m.agile = 3.0
	if m.torpedo: m.hurt = 150.0
	if Style.has("piercer" if m.torpedo else "warhead"): m.hurt *= 1.6
	if player.net: player.net.missile(m)


func drop_flares() -> void:
	if flares_left < 1.0 or not you_can_be_seen(): return
	flares_left -= 1.0
	jam = 2.5
	var f := player.flight
	for i in 8:
		var a := (i - 3.5) * 0.32
		flares.append([me() - f.forward() * 5.0, f.vel * 0.8 + f.basis * Vector3(sin(a) * 34.0, -9.0 + absf(sin(a)) * 16.0, 12.0), 0.0, fx.trail(0.6, 1.8, Color(0.75, 0.75, 0.75, 0.45), 0.6)])
	for m in missiles:
		if m.at_you and not m.fooled and m.pos.distance_to(me()) < 2600.0 and randf() < 0.88:
			m.fooled = true
			m.bait = me() - f.forward() * 60.0 + Vector3(0, -60, 0)
	fx.heard.append(["flares", me(), 1.0])
	if Galaxy.has("echo"):
		fx.boom("flak", me() - f.forward() * 20.0, 2.0)
		for u in units:
			if u.alive and hostile(0, u.team) and u.pos.distance_to(me()) < 1100.0: u.stunned = 4.0


func _step_flares(dt: float, moved: Vector3) -> void:
	var keep := []
	for f in flares:
		var sinking: bool = f.size() > 4 # a depth charge
		if sinking and f[0].y < 0.0: f[1] = Vector3(f[1].x * exp(-dt), -14.0, f[1].z * exp(-dt))
		else:
			f[1] += Vector3(0, -9.81, 0) * dt
			f[1] *= exp(-(0.6 if not sinking else 0.0) * dt)
		f[0] += f[1] * dt - moved
		f[2] += dt
		if f[3]: fx.feed(f[3], f[0], dt)
		if sinking and f[0].y <= f[4]:
			fx.boom("splash", f[0], 1.3)
			var near: float = f[0].distance_to(me())
			if near < 45.0 and you_can_be_seen(): player.hurt(34.0 * (1.0 - near / 60.0), f[0])
			continue
		if f[2] < (3.2 if not sinking else 20.0): keep.append(f)
		elif f[3]: f[3].on = false
	flares = keep
	for i in _flare_nodes.size():
		_flare_nodes[i].visible = i < flares.size()
		if i < flares.size(): _flare_nodes[i].position = flares[i][0]


func _step_missiles(dt: float, moved: Vector3) -> void:
	var keep: Array[Missile] = []
	for m in missiles:
		m.age += dt
		var goal := m.bait
		var gv := Vector3.ZERO
		var have := m.at_you and you_can_be_seen() and not player.resting() or m.target != null and is_instance_valid(m.target) and (m.target as Unit).alive
		if not m.fooled and not have:
			m.fooled = true
			m.bait = m.pos + m.vel * 9.0
			goal = m.bait
		if not m.fooled and not m.dodged and not m.at_you and not m.wet and ((m.target as Unit).flares_most > 0 or m.tired) and m.pos.distance_to((m.target as Unit).pos) < 520.0: _their_flares(m, m.target)
		if m.fooled and not m.at_you and have: goal = m.bait
		if not m.fooled:
			goal = me() if m.at_you else (m.target as Unit).pos
			gv = player.flight.vel if m.at_you else (m.target as Unit).vel
		else: m.bait -= moved
		var rel := goal - m.pos
		if m.at_you and not m.fooled:
			var off := m.vel.angle_to(rel)
			if off < 0.5: m.seen = true
			elif m.seen and off > 1.15: # you turned inside it: it does not come round again
				m.fooled = true
				m.bait = m.pos + m.vel * 9.0
				goal = m.bait
				gv = Vector3.ZERO
				rel = goal - m.pos
			if not m.fooled: rel += m.slip
		var far := rel.length()
		var speed := move_toward(m.vel.length(), m.top, (m.push if not m.wet else 90.0 if m.team == Unit.Team.YOU else 40.0) * dt)
		var tgo := clampf(far / maxf(speed - gv.dot(rel / maxf(far, 1.0)), 60.0), 0.0, 6.0)
		var want := (rel + gv * tgo * 0.85).normalized()
		var way := m.vel.normalized()
		var axis := way.cross(want)
		if axis.length() > 1e-5: way = way.rotated(axis.normalized(), minf(way.angle_to(want), m.agile * dt * clampf(m.age * 2.0, 0.1, 1.0)))
		m.vel = way * speed
		by_wing = m.wing
		by_torpedo = m.torpedo
		cause = "missile"
		var a := m.pos - moved
		m.pos += m.vel * dt - moved
		m.node.transform = Transform3D(Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.98 else Vector3.RIGHT), m.pos)
		if not m.wet or fmod(m.age, 0.1) < dt: fx.feed(m.trail, m.pos - way * 1.6, dt)
		var bang := m.age > m.life
		var buried := false
		var close := (m.pos if m.fooled else Geometry3D.get_closest_point_to_segment(goal, a, m.pos)).distance_to(goal)
		var size := 8.0 if m.at_you else float((m.target as Unit).spec.r) + float((m.target as Unit).spec.half) * 0.6 + 4.0 if m.target else 10.0
		if close < size and (m.age > 0.35 or not m.at_you):
			bang = true
			if not m.fooled:
				if m.at_you:
					if m.team == Unit.Team.POLICE: player.law.hit_at = clock
					player.hurt(m.hurt, m.pos)
				elif not (m.target as Unit).remote and m.hurt > 0.0: hurt_unit(m.target, m.hurt, m.team)
		if m.team == Unit.Team.YOU and m.fooled and not m.copy and hits(a, m.pos, m.team, m.hurt, 0.0, not m.wing): bang = true
		if not m.wet and m.pos.y < player.flight.water - 1.0 and player.flight.ground < 0.0:
			if m.team == Unit.Team.YOU and (m.torpedo or m.wing or m.copy) and not m.fooled and m.target and (m.target as Unit).spec.move in ["sea", "deep"]: # a torpedo goes on under water
				m.wet = true
				m.top = 150.0
				m.hurt = maxf(m.hurt, 115.0) if m.hurt > 0.0 else 0.0
				fx.boom("splash", m.pos, 0.9)
			else: bang = true
		if m.wet and m.pos.y > player.flight.water: m.vel.y = minf(m.vel.y, -4.0)
		# a mountain stops it; close to what it is after, the ground is where it wants to go
		if m.age > 0.4 and not m.wet and not is_nan(m.land) and far > 90.0 and (m.pos + Vector3(0, frame.radius, 0)).length() - frame.radius < m.land - 2.0:
			bang = true
			buried = true
		if m.age > 0.6 and player.flight.ground > 0.0 and m.pos.length() < 2500.0 and m.pos.y < player.flight.ground - 60.0: bang = true
		if m.age > 0.4 and (not bigs.is_empty() and big_stops(m.pos) or beast and beast.stops(m.pos) or warden and warden.stops(m.pos) or giant and giant.stops(m.pos) or orbit and orbit.stops(m.pos, m.team)): bang = true
		if m.age > 0.3 and player.campaign and player.campaign.struck(a, m.pos, m.hurt * 2.2, m.team):
			bang = true
			buried = true
		if m.age > 0.3 and not bang and blocks.cut(a, m.pos):
			bang = true
			buried = true
		if buried and m.at_you and not m.fooled and far < 1500.0 and player.flight.mode == Flight.Mode.FLY: player.stunts.did(player, "Shook it off", 8, 6.0)
		if bang:
			fx.boom("ground" if buried and (is_nan(m.land) or m.land > 0.0) else ("splash" if m.wet or m.pos.y < 1.0 else "air"), m.pos, 0.8)
			m.trail.on = false
			m.node.visible = false
			_spare.append(m.node)
		else: keep.append(m)
	by_wing = false
	by_torpedo = false
	cause = "guns"
	missiles = keep


## You flew into somebody. Another plane comes off worse than you do; anything on the ground or the sea does not give way.
func _bump(dt: float) -> void:
	if player.flight.mode != Flight.Mode.FLY or not you_can_be_seen() or clock - _bumped < 1.0 and clock >= _bumped: return
	for u in units:
		if not u.alive or u.falling >= 0.0 or u.team == Unit.Team.YOU or u.remote or u.spec.move == "fixed" or u.spec.has("inert"): continue
		var rel := u.pos - me()
		var r := float(u.spec.r) * 0.85
		if rel.length_squared() > pow(r + float(u.spec.half) + 40.0, 2.0): continue
		var past := rel - (u.vel - player.flight.vel) * dt # where it was a moment ago, as you see it
		var h := u.rot.z * float(u.spec.half)
		var x := Geometry3D.get_closest_points_between_segments(past, rel, h, -h)
		if x[0].distance_to(x[1]) > r + 1.0: continue
		_bumped = clock
		var at := rel * 0.5 + me()
		if u.spec.move != "air":
			player.flight.wreck("Hit a %s" % String(u.spec.say).to_lower())
			if hostile(Unit.Team.YOU, u.team): hurt_unit(u, 90.0, Unit.Team.YOU)
			return
		fx.boom("air", at, 0.8)
		fx.shake = maxf(fx.shake, 0.8)
		player.hurt(minf(34.0, maxf(player.hull - 8.0, 0.0)), at) # never the last blow
		if hostile(Unit.Team.YOU, u.team):
			hurt_unit(u, 110.0, Unit.Team.YOU)
			if (not u.alive or u.falling >= 0.0) and player.flight.mode == Flight.Mode.FLY: player.stunts.did(player, "Rammed it", 10, 20.0)
		return
var _bumped := -9.0


## Missiles coming at you, nearest first.
func incoming() -> Array[Missile]:
	var out: Array[Missile] = []
	for m in missiles:
		if m.at_you and not m.fooled and not player.resting(): out.append(m)
	out.sort_custom(func(a: Missile, b: Missile) -> bool: return a.pos.distance_to(me()) < b.pos.distance_to(me()))
	return out


# ------------------------------------------------------------------ your sight

## Under water you have torpedoes, and they never leave it: planes and anything up on land are safe from them.
func out_of_reach(u: Unit) -> bool:
	return player.flight.mode == Flight.Mode.WATER and (u.spec.move in ["air", "friend"] or u.spec.move in ["land", "still"] and u.height > 12.0)


func _step_mark(dt: float) -> void:
	var best := 1e9
	var pick: Unit = null
	for u in units:
		if not u.alive or u.falling >= 0.0 or u.safe or not fair(u): continue
		if big and big.you_inside and u.kind != "core": continue # not through the walls
		if out_of_reach(u): continue
		var rel := u.pos - me()
		var far := rel.length()
		if far > mark_far(): continue
		var off := player.aim.angle_to(rel)
		if u != mark and u.looks & 8 and not u.remote: continue # not looked at yet, a few frames
		if u.hidden and (u != mark or u.unseen > 1.2): continue # behind a mountain: out of sight, out of the sight
		# the one you have stays yours through a hard turn
		if off > (1.0 if u == mark else 0.55): continue
		if u == mark and _chosen: # picked with Tab
			pick = u
			break
		var score := off * 2.2 + far / mark_far() - (0.35 if u == mark else 0.0) - (1.5 if u.kind == "core" else 0.0) - (0.25 if u.spec.move == "air" else 0.0)
		if score < best:
			best = score
			pick = u
	if pick != mark:
		mark = pick
		lock = 0.0
		_chosen = false
	if mark:
		var had := lock
		lock = minf(lock + dt / lock_time(), 1.0) if not mark.hidden and mark.pos.distance_to(me()) < sight() * 1.08 else maxf(lock - dt, 0.0)
		if had < 1.0 and lock >= 1.0: player.sound.locked()


## Tab: the next enemy in front of you, going round from the nearest to where you aim.
func next_mark() -> void:
	var list: Array = []
	for u in units:
		if not u.alive or u.falling >= 0.0 or u.safe or not fair(u): continue
		if big and big.you_inside and u.kind != "core": continue
		if out_of_reach(u): continue
		var rel := u.pos - me()
		if rel.length() < mark_far() and not u.hidden and player.aim.angle_to(rel) < 0.55: list.append([player.aim.angle_to(rel), u])
	if list.size() < 2: return
	list.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	# the least recently chosen comes first, so pressing again visits everyone
	var pick: Unit = null
	for e: Array in list:
		var u: Unit = e[1]
		if u != mark and (pick == null or u.chosen_at < pick.chosen_at): pick = u
	if mark: mark.chosen_at = clock
	pick.chosen_at = clock + 0.001
	mark = pick
	lock = 0.0
	_chosen = true


## The nearest enemy, wherever it is, or only among those you can see.
func nearest_foe(most := 9000.0, in_sight := false, any_side := false) -> Unit:
	var pick: Unit = null
	for u in units:
		if not u.alive or u.spec.has("inert") or u.falling >= 0.0 or u.safe or in_sight and u.hidden or not (fair(u) if any_side else hostile(Unit.Team.YOU, u.team)): continue
		var far := u.pos.distance_to(me())
		if far < most:
			most = far
			pick = u
	return pick


## Where to shoot so a round meets the marked target, or zero.
func lead_for(u: Unit, _speed := 0.0) -> Vector3:
	return _lead(me(), player.flight.vel, u, player.guns.speed, player.guns.gear.drop)


# ------------------------------------------------------------------ ground heights for units, and rewinding

func wanted_probes(most: int) -> Array[Vector3]:
	_asked.clear()
	var out: Array[Vector3] = []
	var n := units.size()
	for k in n:
		if out.size() >= most: break
		var u := units[(_ask_from + k) % n]
		if not u.alive or (u.spec.move == "still" and not is_nan(u.ground)): continue
		out.append(u.dir() if u.vel.length() < 20.0 else frame.dir_to_planet((u.pos + u.vel * 0.5 + Vector3(0, frame.radius, 0)).normalized()))
		_asked.append(u)
	if n > 0: _ask_from = (_ask_from + most) % n
	return out


func got_probes(p: PackedFloat32Array, from: int) -> void:
	for i in _asked.size():
		if is_instance_valid(_asked[i]) and from + i < p.size():
			var u: Unit = _asked[i]
			var first := is_nan(u.ground)
			u.ground = p[from + i] if u.spec.move in ["sea", "deep"] or not (u.site is Campaign.Site and (u.site as Campaign.Site).floats()) else (u.site as Campaign.Site).height
			if first and u.spec.move in ["land", "still"]: u.set_height(frame, u.ground)


# ------------------------------------------------------------------ who can see whom

const STEPS := 14 # points along one line
const LINES := 2 # lines looked along each time
const SHOTS := 6 # and missiles
const LOOKS := STEPS * LINES + SHOTS
var _lines: Array = [] # [unit, height of every point, is any building in the way]
var _flying: Array[Missile] = []
var _turn_ := 0

## Points on the straight lines from you to two enemies. Is the ground higher than the line there, a mountain is in the way.
## They cannot see you then either, so one answer serves both.
func sight_probes() -> PackedVector3Array:
	var out := PackedVector3Array()
	_lines.clear()
	_flying.clear()
	if not you_can_be_seen(): return out
	_turn_ += 1
	var next: Array[Unit] = []
	if mark and _turn_ % 2 == 0: next.append(mark)
	while next.size() < LINES:
		var pick: Unit = null
		for u in units: # whoever has waited longest
			if not u.alive or u.falling >= 0.0 or u in next or u.remote or not fair(u): continue
			if u.pos.length_squared() > 6.4e7: continue
			if pick == null or u.looked < pick.looked: pick = u
		if pick == null: break
		next.append(pick)
	for u in next: _look_at(u, out)
	for m in missiles:
		if _flying.size() == SHOTS: break
		if m.wet: continue
		_flying.append(m)
		out.append(frame.dir_to_planet((m.pos + m.vel * 0.04 + Vector3(0, frame.radius, 0)).normalized()))
	return out


func _look_at(u: Unit, out: PackedVector3Array) -> void:
	var a := me()
	var b := u.pos + u.up(frame) * float(u.spec.r) * 0.5
	var far := a.distance_to(b)
	u.looked = clock
	var from := 60.0 / maxf(far, 1.0)
	var to := 1.0 - 130.0 / maxf(far, 1.0) # the bumps right beside it do not hide it
	if to <= from: # face to face
		u.looks = 0
		u.hidden = false
		return
	var high := PackedFloat32Array()
	var shake := randf() # other points every time, so that a narrow ridge is found as well
	for i in STEPS:
		var p := a.lerp(b, lerpf(from, to, (i + shake) / STEPS)) + Vector3(0, frame.radius, 0)
		var l := p.length()
		high.append(l - frame.radius)
		out.append(frame.dir_to_planet(p / l))
	_lines.append([u, high, player.campaign != null and player.campaign.hides(a, b) or u.spec.move != "fixed" and blocks.cut(a, b) or bigs.any(func(x: Capital) -> bool: return x is Giant and (x as Giant).cut(a, b.move_toward(a, float(u.spec.r) + 14.0))) or orbit and orbit.cut(a, b.move_toward(a, (float(u.spec.r) + 26.0) if u.spec.move == "fixed" else 0.0))])


func got_sight(p: PackedFloat32Array, from: int) -> void:
	var at := from
	for x: Array in _lines:
		var high: PackedFloat32Array = x[1]
		var over := false
		for i in high.size():
			if at + i >= p.size(): break
			var land := p[at + i] if high[0] < 0.0 or high[-1] < -2.0 else maxf(p[at + i], 0.0) # the round sea hides things too
			if land > high[i] + 10.0: over = true
		at += high.size()
		if not is_instance_valid(x[0]): continue
		var u: Unit = x[0]
		u.looks = (u.looks << 1 | int(over)) & 7
		u.hidden = u.looks != 0 or bool(x[2])
	for i in _flying.size():
		if at + i < p.size(): _flying[i].land = p[at + i]
	_lines.clear()
	_flying.clear()


func snapshot() -> Array:
	var s := {}
	for u in units:
		if u.alive: s[u] = u.save()
	return [clock, s]


func restore(shot: Array) -> void:
	var when: float = shot[0]
	var s: Dictionary = shot[1]
	for i in range(units.size() - 1, -1, -1):
		var u := units[i]
		if s.has(u):
			if not u.alive:
				for mi: MeshInstance3D in u.find_children("*", "MeshInstance3D", true, false): mi.material_overlay = null
			if u.smoke and s[u][4] < 0.0:
				u.smoke.on = false
				u.smoke = null
			u.restore(s[u])
		elif u.born > when:
			unmade.emit(u)
			drop(u)
	clock = when
	_gun_heard = 0.0
	_whizz_at = 0.0
	streak = 0
	var b := frame.basis()
	for u in units:
		u.enter(frame, b)
		u.position = u.pos
		u.basis = u.rot


func clear_shots() -> void:
	bombs.clear()
	rounds.clear()
	flares.clear()
	for m in missiles:
		m.node.visible = false
		_spare.append(m.node)
	missiles.clear()
	fx.clear()
	for u in units:
		u.smoke = null
		u.lock = 0.0
		u.wait_missile = maxf(u.wait_missile, 4.0)
	_mm.visible_instance_count = 0
	for f in _flare_nodes: f.visible = false
	missiles_left = carry("missile")
	torpedoes_left = carry("torpedo")
	flares_left = carry("flare")
	lock = 0.0


func clear_all() -> void:
	clear_shots()
	for u in units: u.queue_free()
	units.clear()
	mark = null
