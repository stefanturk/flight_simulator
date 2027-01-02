class_name Fires
extends Node3D
## Burning buildings. A fire eats the building it is in, and jumps to the ones beside it until somebody puts it out.
## Fly low over water to fill your tank, and B drops the water while something near you burns.

class Fire:
	var site: Campaign.Site
	var n := 0 # which building
	var since := 0.0
	var leap := 0.0 # when it next jumps
	var hp := 0.0 # what the building had when it caught fire
	var node: GPUParticles3D
	var puff := 0.0
	var gen := 0 # 0: lit by somebody. 1 and 2: it jumped here. From there it goes no farther
	var blaze: Array # [how many more buildings this blaze may take, until when]

class Splash:
	var pos: Vector3
	var vel: Vector3
	var age := 0.0

const MOST := 9
const EATS := 34.0 # seconds from the first flame to the fall
const JUMP := 75.0 # metres between walls
const FILL := 2.4 # seconds of skimming for a full tank
const LOW := 16.0
const FEW := 4 # buildings one fire can spread to, then it dies down
const FAR := 2 # and no more than so many jumps from where it began
const EMBERS := 26.0 # seconds the last ones glow before they go out
const WIDE := 135.0 # what one load puts out

var player: Player
var fires: Array[Fire] = []
var tank := 0.0 # water aboard, 0 to 1
var scooping := false
var calm := 1.0 # above 1 fires burn and spread this much slower
var saved := 0 # put out since the last blaze began
var _drops: Array[Splash] = []
var _pool: Array[GPUParticles3D] = []
var _spray: GPUParticles3D
var _fall: GPUParticles3D
var _told := false
var duty: Campaign.Site # this town burns after a raid, and pays whoever puts it out
var _had := 0 # fires put out before that began
const DUTY_PAY := 45 # for each fire


func setup(p: Player) -> void:
	player = p
	for i in MOST:
		var g := Wreck.puffs(60, 3.4, Fx.SOOT, 3.6, 2.2, 13.0, Vector2(5, 13), 16.0, Vector3(1.4, 3.4, 0.5), false)
		(g.process_material as ParticleProcessMaterial).emission_sphere_radius = 3.0
		g.local_coords = true
		g.emitting = false
		g.visible = false
		add_child(g)
		_pool.append(g)
	var white := [[0.0, Color(0.9, 0.95, 1.0, 0.55)], [1.0, Color(0.9, 0.95, 1.0, 0.0)]]
	_spray = Wreck.puffs(60, 0.7, white, 0.0, 0.5, 4.0, Vector2(6, 16), 24.0, Vector3(0, -9, 0), false)
	_fall = Wreck.puffs(130, 1.6, white, 0.0, 1.5, 9.0, Vector2(1, 9), 180.0, Vector3(0, -7, 0), false)
	(_fall.process_material as ParticleProcessMaterial).emission_sphere_radius = 4.0
	for g: GPUParticles3D in [_spray, _fall]:
		g.emitting = false
		add_child(g)


func _place(f: Fire) -> Vector3:
	var o: Array = f.site.solids[f.n]
	return f.site.node.transform * ((o[8] as Transform3D).origin + Campaign.up_of(o) * float(o[3]) * 0.55)


func burning(s: Campaign.Site, n: int) -> bool:
	return fires.any(func(f: Fire) -> bool: return f.site == s and f.n == n)


## Sets a building alight. False if it cannot burn, or enough burns already.
func light(s: Campaign.Site, n: int, gen := 0, blaze := []) -> bool:
	var o: Array = s.solids[n]
	if s.form == "sunken" or o[5] >= 0.0 or o[6] == null or fires.size() >= MOST or burning(s, n): return false
	if fires.is_empty(): saved = 0
	var f := Fire.new()
	f.site = s
	f.n = n
	f.gen = gen
	f.blaze = blaze if not blaze.is_empty() else [FEW]
	f.since = player.war.clock
	f.leap = f.since + randf_range(7.0, 13.0) * calm
	f.hp = o[4]
	for g in _pool:
		if not g.visible:
			f.node = g
			break
	f.node.visible = true
	f.node.amount_ratio = 1.0
	f.node.scale = Vector3.ONE * clampf(float(o[2]) / 12.0, 0.7, 3.2)
	f.node.position = _place(f)
	f.node.restart()
	f.node.emitting = true
	fires.append(f)
	if fires.size() == 1 and not _told:
		_told = true
		player.campaign.say("Fire!  It spreads to the houses beside it.  Skim over water to fill up, then Option drops it", 7.0)
	return true


## A bomb or a falling building sets fire to what stands around it.
func spark(at: Vector3, wide: float, most := 2, gen := 0, blaze := []) -> void:
	if not blaze.is_empty():
		most = mini(most, int(blaze[0]))
		if most <= 0 or gen > FAR: return
	var m := player.campaign.metro
	if m:
		var by := m.around(m.transform.affine_inverse() * at, wide)
		by.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for x: Array in by.slice(0, most): if light(m.town, x[1], gen, blaze) and not blaze.is_empty(): blaze[0] -= 1
		return
	for s in player.campaign.sites:
		if s.node == null or s.solids.is_empty() or at.distance_to(s.node.position) > s.pad * 1.3: continue
		var l := s.node.basis.transposed() * (at - s.node.position)
		var near := []
		for n in s.solids.size():
			var o: Array = s.solids[n]
			var gap := Vector2(o[0] - l.x, o[1] - l.z).length() - float(o[2])
			if o[5] < 0.0 and gap < wide: near.append([gap, n])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for x: Array in near.slice(0, most): if light(s, x[1], gen, blaze) and not blaze.is_empty(): blaze[0] -= 1


## The raid left this town burning: a job for somebody with a water tank. There is no hurry.
func call_out(s: Campaign.Site) -> void:
	if duty or s.node == null or s.solids.is_empty() or not player.campaign.sites.any(func(x: Campaign.Site) -> bool: return x.kind == "port"): return
	var mine := fires.filter(func(f: Fire) -> bool: return f.site == s)
	if mine.is_empty(): return
	for go in 12:
		if fires.filter(func(f: Fire) -> bool: return f.site == s).size() >= 3: break
		light(s, randi() % s.solids.size())
	duty = s
	saved = 0
	calm = 12.0
	player.campaign.say("The raid is over, but  %s  is burning.   Skim over the sea to fill your tank, then drop the water on the fires.   %d credits for each" % [s.title, duty_pay()], 12.0)


func duty_pay() -> int:
	return DUTY_PAY * (1 + Routes.grade()) / 2


func line() -> String:
	if duty == null: return ""
	return "%s is burning      %s" % [duty.title, "Skim the sea to fill your tank" if tank < 0.35 else "Tank full.   Option over the fire"]


func _step_duty() -> void:
	if duty == null or fires.any(func(f: Fire) -> bool: return f.site == duty): return
	if saved > 0:
		player.earn(saved * duty_pay() * Powers.double(), "Fires put out")
		player.campaign.say("%s is safe, thanks to you" % duty.title, 6.0)
	else: player.campaign.say("The fires in %s have burnt out" % duty.title, 5.0)
	duty = null
	calm = 1.0


func _out(f: Fire) -> void:
	f.node.emitting = false
	f.node.visible = false
	fires.erase(f)


## Is anything on fire near enough to throw water at?
func near() -> bool:
	return fires.any(func(f: Fire) -> bool: return _place(f).distance_to(player.war.me()) < 2600.0)


## B: true if water went instead of a bomb.
func drop() -> bool:
	if tank < 0.35 or player.flight.mode != Flight.Mode.FLY or not near(): return false
	tank = 0.0
	var x := Splash.new()
	x.pos = player.war.me() - Vector3(0, 2, 0)
	x.vel = player.flight.vel * 0.9
	_drops.append(x)
	player.war.fx.heard.append(["splash", x.pos, 1.0])
	return true


func douse(at: Vector3) -> int:
	var n := 0
	for f: Fire in fires.duplicate():
		var p := _place(f)
		if Vector2(p.x - at.x, p.z - at.z).length() > WIDE: continue
		player.war.fx.fireball(p, 16.0, 3, 1.2, 4.0, 6.0, Color(0.85, 0.88, 0.9, 1.0)) # steam
		_out(f)
		n += 1
	if n > 0:
		saved += n
		player.law.heat = maxf(player.law.heat - 0.5 * n, 0.0)
		player.war.refill()
		player.flight.fuel = 1.0
		player.sound.chime(7)
		player.campaign.say("%d %s put out.  %s" % [n, "fire" if n == 1 else "fires", "The city is safe" if fires.is_empty() else "%d still burning" % fires.size()], 5.0)
	return n


func update(dt: float, moved: Vector3) -> void:
	_step_duty()
	var war := player.war
	var f := player.flight
	var over := f.altitude - f.water
	scooping = f.mode == Flight.Mode.FLY and f.ground < f.water - 1.0 and over < LOW and over > 0.0 and f.vel.length() > 60.0
	if scooping:
		var had := tank
		tank = minf(tank + dt / FILL, 1.0)
		if had < 1.0 and tank >= 1.0:
			player.sound.chime(4)
			if not fires.is_empty(): player.campaign.say("Tank full.  Option over the fire", 4.0)
	_spray.emitting = scooping
	_spray.position = Vector3(0, f.water + 0.5, 4.0)
	_fall.emitting = not _drops.is_empty()
	for x: Splash in _drops.duplicate():
		x.age += dt
		x.vel.y -= 9.81 * dt
		x.vel *= exp(-0.25 * dt)
		x.pos += x.vel * dt - moved
		_fall.position = x.pos
		var floor_ := maxf(f.ground, f.water)
		var hit := x.pos.y < floor_ or x.age > 14.0
		for b in fires: # it bursts over the roof of what burns
			var p := _place(b)
			if x.pos.y < p.y + 40.0 and Vector2(p.x - x.pos.x, p.z - x.pos.z).length() < 60.0: hit = true
		if hit:
			war.fx.boom("splash", x.pos, 2.2)
			douse(x.pos)
			_drops.erase(x)
	for b: Fire in fires.duplicate():
		var o: Array = b.site.solids[b.n]
		if b.since > war.clock: # gone back to before it began
			if o[5] < 0.0: o[4] = b.hp
			_out(b)
			continue
		if o[5] >= 0.0: # it came down: embers fly to the next ones
			var at := b.site.node.transform * ((o[8] as Transform3D).origin + Campaign.up_of(o) * 5.0)
			_out(b)
			if randf() < 0.7: spark(at, float(o[2]) + JUMP, 1, b.gen + 1, b.blaze)
			continue
		b.node.position = _place(b)
		if b.gen >= FAR or b.gen > 0 and int(b.blaze[0]) <= 0: # nothing more to jump to: it embers out, and the house stands
			var old := (war.clock - b.since) / (EMBERS * calm)
			b.node.amount_ratio = clampf(1.3 - old, 0.15, 1.0)
			if old > 1.0:
				_out(b)
				continue
			if old > 0.35: continue
		o[4] -= Campaign.tough(o) / EATS / calm * dt
		if o[4] <= 0.0:
			player.campaign.fell(b.site, b.n, Unit.Team.RAIDERS)
			continue
		b.puff -= dt
		if b.puff <= 0.0 and dt > 0.0:
			b.puff = randf_range(0.5, 1.1)
			var r := float(o[2])
			war.fx.fireball(b.site.node.transform * ((o[8] as Transform3D).origin + (o[8] as Transform3D).basis.orthonormalized() * Vector3(randf_range(-r, r) * 0.8, float(o[3]) * randf_range(0.2, 0.9), randf_range(-r, r) * 0.8)), r * 0.55, 1, 1.3, 2.5, 7.0)
		if war.clock > b.leap:
			b.leap = war.clock + randf_range(9.0, 16.0) * calm * (1.0 + (player.weather.wet * 1.5 if player.weather else 0.0)) # rain holds it back
			if randf() < 0.75: spark(b.site.node.transform * (o[8] as Transform3D).origin, float(o[2]) + JUMP, 2, b.gen + 1, b.blaze)


func clear() -> void:
	for b: Fire in fires.duplicate(): _out(b)
	_drops.clear()
	tank = 0.0
	duty = null
	calm = 1.0
