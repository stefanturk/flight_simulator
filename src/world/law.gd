class_name Law
extends RefCounted
## Mayhem is free fun: hurting anybody brings stars and the police, and only costs money if they catch you and you start over. The more you do, the more of them come.
## At war with that world the same things also pay. Going back in time takes it all back.

const LOOT := {"person": 1, "car": 4, "truck": 9, "flyer": 5, "balloon": 8, "airship": 60, "liner": 120, "train": 45, "building": 8, "bridge": 12, "cabin": 10, "police": 10}
const SAY := {"person": "soldier", "car": "car", "truck": "truck", "flyer": "flying car", "balloon": "balloon", "airship": "cargo airship", "liner": "cargo ship", "train": "train", "building": "building", "bridge": "sky bridge", "cabin": "cable car", "police": "police"}
const HEAT := {"person": 0.12, "car": 0.3, "truck": 0.3, "flyer": 0.3, "balloon": 0.3, "airship": 1.2, "liner": 1.6, "train": 1.2, "building": 0.6, "bridge": 0.6, "cabin": 0.3, "police": 0.45}
const PLANES := [0, 1, 2, 3, 4, 6] # by stars
const GROUND := [0, 0, 1, 2, 3, 4] # tanks where there is land below you, boats where there is sea
const MOST := 5.3
const LOSE := 2600.0 # this far from every police plane they cannot see you
const HEAD := 12.0 # after so many seconds out of sight the stars begin to go
const PER_STAR := 28.0 # seconds each: one star is gone in about half a minute, five in two and a half

var heat := 0.0
var wanted := false
var police: Array[Unit] = []
var hit_at := -99.0 # when the police last hit you
var sunken := false # this is an underwater city: they come in boats and submarines
var _log := [] # [when, salvage, heat, how to undo it]
var _quiet := 0.0 # seconds since the last one
var _more := 0.0
var _more_low := 0.0
var _blink := 0.0
var caught := 0 # stars you had when they brought you down
var escaping := false # they are losing you
var _away := 0.0 # seconds out of their sight
var _pardon := -99.0 # when you started again with a clean name


func _slip() -> float: # how fast they forget you
	return Hangar.get_of("hide", 1.0) * (1.35 if Goods.has("plates") else 1.0)


## Are you at war with whoever lives here?
func at_war(p: Player, s: Campaign.Site = null) -> bool:
	if not p.war.locals_hostile or p.campaign == null: return false
	if s: return not s.state in ["won", "friend"]
	return p.campaign.sites.any(func(x: Campaign.Site) -> bool: return not x.state in ["won", "friend"])


func stars() -> int:
	return clampi(int(ceilf(heat - 0.3)), 0, 5)


## Did the police bring you down?
func wasted(p: Player) -> bool:
	var when := p.war.clock - p.dead_for # the moment you crashed
	return p.flight.mode == Flight.Mode.WRECKED and when - hit_at < 9.0 and when >= hit_at - 0.5


## Any harm at all is worth a star.
func harm(p: Player) -> void:
	_heat_up(p, 0.0, 0, Callable())


## Somebody rang the police: this many stars at once.
func alarm(p: Player, many: int) -> void:
	_heat_up(p, maxf(many + 0.1 - heat, 0.0), 0, Callable())
	_more = 4.0


func did(p: Player, what: String, undo := Callable(), s: Campaign.Site = null) -> void:
	var before := Galaxy.salvage
	if at_war(p, s): p.earn(int(LOOT[what]), "Enemy " + String(SAY[what]))
	_heat_up(p, float(HEAT[what]), Galaxy.salvage - before, undo)


## Seconds until all the stars are gone, if you stay away.
func left() -> float:
	return maxf(HEAD - _away, 0.0) + maxf(heat - 0.4, 0.0) * PER_STAR / _slip()


func _heat_up(p: Player, much: float, paid: int, undo: Callable) -> void:
	if p.warming: return
	if p.time - _pardon < 6.0 and p._shot_at < _pardon: # what still falls and burns from before you started again
		if paid != 0 or undo.is_valid(): _log.append([p.war.clock, paid, 0.0, undo])
		return
	var was := heat
	heat = minf(maxf(heat + much, 1.0), MOST)
	_quiet = 0.0
	_away = 0.0
	if heat != was or paid != 0 or undo.is_valid(): _log.append([p.war.clock, paid, heat - was, undo])
	if not wanted:
		wanted = true
		_more = 1.5
		_more_low = 4.0
		p.campaign.say("The police are after you.  Outrun them, or hide in a town" if not _busy(p) else "The police saw that, but they have their hands full", 6.0)


## Something else is going on, and they stay out of it. A robbery is no excuse, not even for the story.
func _busy(p: Player) -> bool:
	var t: String = p.campaign.trouble("police")
	return t != "" and not (t == "story" and p.jobs != null and p.jobs.heist != null)


func update(dt: float, p: Player) -> void:
	while not _log.is_empty() and float(_log[-1][0]) > p.war.clock + 0.001: # gone back to before it happened
		var x: Array = _log.pop_back()
		Galaxy.salvage = maxi(Galaxy.salvage - int(x[1]), 0)
		heat = maxf(heat - float(x[2]), 0.0)
		if (x[3] as Callable).is_valid(): (x[3] as Callable).call()
	if _log.size() > 90: _log = _log.slice(30)
	police = police.filter(func(u: Variant) -> bool: return is_instance_valid(u) and u in p.war.units)
	_quiet += dt
	var close := false
	var planes := 0
	var low := 0
	for u: Unit in police.duplicate():
		if not u.alive or u.falling >= 0.0: continue
		var far := u.pos.distance_to(p.war.me())
		var flies: bool = u.spec.move == "air"
		if far > (6000.0 if flies else 4500.0) or not flies and not is_nan(u.ground) and (u.ground < 1.0) == (u.spec.move == "land"): # left behind, or set down in the wrong place
			police.erase(u)
			p.war.drop(u)
			continue
		if far < (LOSE if flies else 900.0) and u.unseen < 1.5: close = true # a mountain between you hides you as well
		if flies: planes += 1
		else:
			low += 1
			var me := p.frame.dir_to_planet(Vector3(0, p.frame.radius, 0))
			u.home = [float(me.x), float(me.y), float(me.z)] # they drive to where you are
	if p.weather and p.weather.murk > 0.4 and close: close = police.any(func(u: Unit) -> bool: return u.alive and u.unseen < 1.5 and u.pos.distance_to(p.war.me()) < 900.0) # they cannot see far in this
	_away = 0.0 if close else _away + dt
	escaping = wanted and _away > 1.5 and _quiet > 1.5
	if _away > HEAD: heat = maxf(heat - dt / PER_STAR * _slip(), 0.0)
	elif _quiet > 12.0: heat = maxf(heat - dt / 75.0 * _slip(), 0.0)
	if not wanted: return
	_blink += dt
	for u in police:
		for i in 2:
			var l := u.get_node_or_null("Lamp%d" % i) as Node3D
			if l: l.visible = u.alive and u.falling < 0.0 and int(_blink * 7.0) % 2 == i
	if heat < 0.4:
		_call_off(p)
		p.campaign.say("They lost you", 5.0)
		return
	if p.shop.site:
		heat = 0.0
		_call_off(p)
		p.campaign.say("The smugglers throw a blanket over you.  The police fly past" if p.shop.site.kind == "smuggler" else "New paint, new number.  The police have no idea it is you", 6.0)
		return
	_more -= dt
	_more_low -= dt
	if not p.flight.mode in [Flight.Mode.FLY, Flight.Mode.WATER] or p.flight.warp > 0.0: return
	if _quiet > 12.0 or _away > HEAD and not police.is_empty(): return # they have lost the trail: nobody new comes
	if _busy(p): return # one thing at a time
	var n := stars()
	if _more <= 0.0 and planes < int(PLANES[n]) and not sunken:
		_more = 7.0 if planes == 0 else 1.5
		_send(p, planes)
	if _more_low <= 0.0 and low < int(GROUND[n]) + (2 if sunken else 0) and p.flight.altitude < 2500.0:
		_more_low = 3.0
		_send_low(p, low)


func _send(p: Player, n: int) -> void:
	var back := -p.flight.vel.slide(Vector3.UP).normalized()
	if back.length() < 0.5: back = Vector3.BACK
	if stars() >= 3 and not police.any(func(u: Unit) -> bool: return u.kind == "police_copter" and u.alive) and p.flight.altitude < maxf(p.flight.ground, 0.0) + 1800.0: # it waits for you ahead, low over the roofs
		var there := p.war.me() - back.rotated(Vector3.UP, 0.35 if n % 2 else -0.35) * 1700.0
		there.y = maxf(p.flight.ground, 0.0) + 160.0
		_lamps(_put(p, "police_copter", there, back), Vector3(-0.8, -1.7, -1.5))
		return
	var at := p.war.me() + back.rotated(Vector3.UP, -0.9 + n * 0.45) * 2300.0
	at.y = maxf(p.flight.altitude, maxf(p.flight.ground, 0.0) + 400.0) + 80.0 * n
	_lamps(_put(p, "police" if n < 4 else "police_heavy", at, -back), Vector3(-1.4, 1.5, 0.5))


## A tank on the ground ahead of you, or a boat, or under water a submarine.
func _send_low(p: Player, n: int) -> void:
	var wet := p.flight.ground < -12.0
	if not wet and (p.flight.ground < 4.0 or sunken): return
	var way := p.flight.vel.slide(Vector3.UP).normalized()
	if way.length() < 0.5: way = Vector3.FORWARD
	var at := way.rotated(Vector3.UP, [0.25, -0.35, 0.6, -0.7, 0.0, 1.0][n % 6]) * 1500.0
	at.y = maxf(p.flight.ground, 0.0)
	var kind := "police_tank" if not wet else ("police_sub" if sunken and n % 2 == 1 else "police_boat")
	_lamps(_put(p, kind, at, -way), {"police_tank": Vector3(-0.9, 3.0, 0.0), "police_boat": Vector3(-1.4, 7.5, 2.0), "police_sub": Vector3(-1.2, 7.0, 0.0)}[kind])


func _put(p: Player, kind: String, at: Vector3, way: Vector3) -> Unit:
	var d := p.frame.dir_to_planet(at + Vector3(0, p.frame.radius, 0))
	var u := p.war.add(kind, Unit.Team.POLICE, [float(d.x), float(d.y), float(d.z)], way, Color(0.62, 0.64, 0.67), Culture.police(Galaxy.here))
	police.append(u)
	return u


func _lamps(u: Unit, at: Vector3) -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.75
	ball.height = 1.5
	for i in 2:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = [Color(9.0, 0.2, 0.15), Color(0.3, 0.9, 12.0)][i]
		var l := MeshInstance3D.new()
		l.name = "Lamp%d" % i
		l.mesh = ball
		l.material_override = m
		l.position = Vector3(at.x * (1.0 - 2.0 * i), at.y, at.z)
		u.add_child(l)


## They got you, or you crashed: that settles it. No stars, and none of them left, also not the ones going back in time would bring back.
func forget(p: Player) -> void:
	_call_off(p)
	heat = 0.0
	hit_at = -99.0
	_pardon = p.time
	for u: Unit in p.war.units.duplicate():
		if u.team == Unit.Team.POLICE: p.war.drop(u)


## Whoever hired you settles it with the police.
func forgive(p: Player) -> void:
	heat = 0.0
	_log = _log.filter(func(x: Array) -> bool: return float(x[2]) <= 0.0)
	if wanted: _call_off(p)


func _call_off(p: Player) -> void:
	wanted = false
	heat = minf(heat, 0.3)
	for u in police:
		if is_instance_valid(u) and u in p.war.units and u.alive and u.falling < 0.0: p.war.drop(u)
	police.clear()
