class_name Hunters
extends Node3D
## A power that hates you sends its hunters now and then, wherever you are. One flight at a time, and only when nothing else goes on.
## And a power that trusts you sends help when a town on one of its worlds is raided.

var player: Player
var by := -1 # who sent them
var flight: Array[Unit] = []
var _in := randf_range(240.0, 400.0)
var _for := 0.0


func setup(p: Player) -> void:
	player = p


func _up(u: Variant) -> bool:
	return is_instance_valid(u) and u in player.war.units and (u as Unit).alive and (u as Unit).falling < 0.0


func here() -> bool:
	return by >= 0 and flight.any(_up)


## Who hates you most, or -1.
static func angry() -> int:
	var worst := -1
	for p in 3: if float(Powers.regard[p]) <= -Powers.TRUST and (worst < 0 or float(Powers.regard[p]) < float(Powers.regard[worst])): worst = p
	return worst


func come(p: int) -> void:
	by = p
	_for = 0.0
	_in = randf_range(420.0, 660.0)
	var war := player.war
	var way := player.flight.vel.slide(Vector3.UP).normalized()
	if way.length() < 0.5: way = Vector3.FORWARD
	var paint := Color(String(Powers.ALL[p].paint))
	var many := 2 + int(Routes.grade() > 2)
	for i in many:
		var at := war.me() + way * 3000.0 + way.cross(Vector3.UP) * (i - (many - 1) * 0.5) * 240.0
		at.y = maxf(at.y + 200.0, maxf(player.flight.ground, 0.0) + 400.0)
		var d := player.frame.dir_to_planet(at + Vector3(0, player.frame.radius, 0))
		var u := war.add("fighter", Unit.Team.RAIDERS, [float(d.x), float(d.y), float(d.z)], -way, paint, Powers.color(p))
		war.toughen(u, 0.5)
		u.level = mini(Routes.grade() + 1, 4)
		u.title = "%s hunter" % Powers.ALL[p].short
		u.adorn(1, Powers.color(p))
		flight.append(u)
	player.campaign.say(Galaxy.named("%s has put a price on {name}.   Its hunters have found you" % Powers.ALL[p].name), 8.0)
	player.sound.chime(1)


func _leave() -> void:
	for u: Variant in flight: if is_instance_valid(u) and u in player.war.units and (u as Unit).alive: player.war.drop(u)
	flight.clear()
	by = -1


func update(dt: float) -> void:
	var p := player
	if p.rewinding > 0.0: return
	if by >= 0:
		_for += dt
		flight = flight.filter(func(u: Variant) -> bool: return is_instance_valid(u) and u in p.war.units)
		if flight.is_empty(): # gone back to before they came
			by = -1
			_in = minf(_in, 90.0)
			return
		if not here():
			if flight.any(func(u: Unit) -> bool: return u.alive): return # still coming down
			p.earn(60, "Hunters beaten")
			p.campaign.say("The hunters are beaten.   %s will think twice, for a while" % Powers.ALL[by].name, 6.0)
			_leave()
		elif p.flight.mode == Flight.Mode.WRECKED or _for > 200.0 or flight.filter(_up).all(func(u: Unit) -> bool: return u.pos.distance_to(p.war.me()) > 8000.0):
			p.campaign.say("The hunters have lost you", 5.0)
			_leave()
		return
	var who := angry()
	if who < 0 or p.flight.mode != Flight.Mode.FLY or p.flight.warp > 0.0 or p.net and p.net.linked() or p.war.beast or p.war.big or p.war.warden or not p.campaign.calm_enough(): return
	_in -= dt
	if _in <= 0.0: come(who)


## The first wave of a raid has come to a town. Is this the world of somebody who trusts you?
static func help(c: Campaign, s: Campaign.Site) -> void:
	if not Galaxy.keep or s.form in ["sunken", "cave"]: return
	var o := Powers.owner(Galaxy.here)
	if o < 0 or float(Powers.regard[o]) < Powers.TRUST: return
	for i in 2:
		var u := c.war.add("fighter", Unit.Team.LOCALS, c._spot(s, -300.0 + i * 600.0, 1500.0, 900.0), Vector3(0, 0, -1), Color(String(Powers.ALL[o].paint)), Powers.color(o))
		u.level = 2
		u.title = String(Powers.ALL[o].short)
		u.site = s
		s.guards.append(u)
