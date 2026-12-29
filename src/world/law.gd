class_name Law
extends RefCounted
## What people think of what you do. In peace, hurting civilians costs salvage and brings the police.
## At war with them, the same things pay. Going back in time takes it all back, money too.

const FINE := {"car": 12, "truck": 18, "flyer": 15, "balloon": 25, "airship": 80, "building": 40, "bridge": 40, "police": 30}
const LOOT := {"car": 4, "truck": 9, "flyer": 5, "balloon": 8, "airship": 60, "building": 8, "bridge": 12, "police": 10}
const SAY := {"car": "a civilian car", "truck": "a civilian truck", "flyer": "a flying car", "balloon": "a balloon", "airship": "a cargo airship", "building": "somebody's building", "bridge": "a sky bridge", "police": "a police plane"}
const HEAT := {"car": 0.6, "truck": 0.6, "flyer": 0.6, "balloon": 0.8, "airship": 2.0, "building": 1.0, "bridge": 1.0, "police": 0.7}
const WANTED := 2.0
const MOST := 5.0
const BLUE := Color(0.12, 0.35, 1.0)

var heat := 0.0
var wanted := false
var police: Array[Unit] = []
var _log := [] # [when, salvage, heat, how to undo it]
var _quiet := 0.0 # seconds since the last one
var _more := 0.0
var _blink := 0.0


## Are you at war with whoever lives here?
func at_war(p: Player, s: Campaign.Site = null) -> bool:
	if not p.war.locals_hostile or p.campaign == null: return false
	if s: return not s.state in ["won", "friend"]
	return p.campaign.sites.any(func(x: Campaign.Site) -> bool: return not x.state in ["won", "friend"])


func stars() -> int:
	return clampi(int(ceilf(heat - 0.3)), 0, 5)


func did(p: Player, what: String, undo := Callable(), s: Campaign.Site = null) -> void:
	var before := Galaxy.salvage
	if at_war(p, s):
		p.earn(int(LOOT[what]), "Enemy " + String(SAY[what]).trim_prefix("a ").trim_prefix("civilian ").trim_prefix("somebody's "))
		_log.append([p.war.clock, Galaxy.salvage - before, 0.0, undo])
		return
	p.earn(-int(FINE[what]), "You destroyed %s" % SAY[what])
	_log.append([p.war.clock, Galaxy.salvage - before, HEAT[what], undo])
	heat = minf(heat + float(HEAT[what]), MOST + 0.5)
	_quiet = 0.0
	if heat >= MOST:
		heat = 0.0
		wanted = false
		p.war.locals_hostile = true
		for u in police: if is_instance_valid(u): u.team = Unit.Team.LOCALS
		police.clear()
		p.campaign.say("That was too much.  This world is now at war with you", 9.0)
	elif heat >= WANTED and not wanted:
		wanted = true
		_more = 1.0
		p.campaign.say("The police are coming.  Get away, or land in a town and pay", 8.0)
	elif not wanted: p.campaign.say("Those are civilians.  It costs you", 4.0)


func update(dt: float, p: Player) -> void:
	while not _log.is_empty() and float(_log[-1][0]) > p.war.clock + 0.001: # gone back to before it happened
		var x: Array = _log.pop_back()
		Galaxy.salvage = maxi(Galaxy.salvage - int(x[1]), 0)
		heat = maxf(heat - float(x[2]), 0.0)
		if (x[3] as Callable).is_valid(): (x[3] as Callable).call()
	if _log.size() > 60: _log = _log.slice(20)
	police = police.filter(func(u: Unit) -> bool: return is_instance_valid(u) and u in p.war.units)
	_quiet += dt
	var close := false
	for u in police: if u.alive and u.falling < 0.0 and u.pos.distance_to(p.war.me()) < 3000.0: close = true
	if _quiet > 12.0: heat = maxf(heat - dt / (70.0 if close else 14.0), 0.0)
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
		var cost := mini(20 * stars(), Galaxy.salvage)
		p.earn(-cost, "Fine paid")
		heat = 0.0
		_call_off(p)
		p.campaign.say("You paid the fine.  All is forgiven", 6.0)
		return
	_more -= dt
	var up := police.filter(func(u: Unit) -> bool: return u.alive and u.falling < 0.0).size()
	if _more <= 0.0 and up < (2 if heat < 3.5 else 3) and p.flight.mode == Flight.Mode.FLY and p.flight.warp == 0.0:
		_more = 9.0 if up == 0 else 1.5
		_send(p, up)


func _send(p: Player, n: int) -> void:
	var back := -p.flight.vel.slide(Vector3.UP).normalized()
	var at := p.war.me() + back.rotated(Vector3.UP, -0.7 + n * 0.7) * 2300.0
	at.y = maxf(p.flight.altitude, maxf(p.flight.ground, 0.0) + 400.0) + 80.0 * n
	var d := p.frame.dir_to_planet(at + Vector3(0, p.frame.radius, 0))
	var u := p.war.add("police", Unit.Team.POLICE, [float(d.x), float(d.y), float(d.z)], -back, Color(0.62, 0.64, 0.67), BLUE)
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
		l.position = Vector3(-1.4 + 2.8 * i, 1.5, 0.5)
		u.add_child(l)
	police.append(u)
	p.war.fx.heard.append(["siren", p.war.me() + back * 200.0, 1.0])


func _call_off(p: Player) -> void:
	wanted = false
	heat = minf(heat, 0.3)
	for u in police:
		if is_instance_valid(u) and u in p.war.units and u.alive and u.falling < 0.0: p.war.drop(u)
	police.clear()
