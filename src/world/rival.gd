class_name Rival
extends Node
## One enemy pilot who keeps coming back. They remember what beat them, learn a new trick after every fight,
## and after enough of them would rather fly with you than against you.

const NAME := "Nightjar"
const FIGHTS := 6 # beaten this often, they join you
const PAINT := Color(0.035, 0.035, 0.045)
const TRIM := Color(1.0, 0.08, 0.16)

static var tale := {} # {won, lost, met, last}: won and lost are yours; last is what beat them

var player: Player
var unit: Unit
var helpers: Array[Unit] = []
var _in := 260.0 # seconds to the next visit
var _for := 0.0
var _gone_in := -1.0
var _flare_in := 0.0
var _dashed := false
var _log: Array = [] # [war.clock, tale before, wing before], so going back in time undoes it


static func fresh() -> Dictionary:
	return {"won": 0, "lost": 0, "met": 0, "last": ""}


static func level() -> int:
	return int(tale.get("won", 0))


static func ally() -> bool:
	return level() >= FIGHTS


func setup(p: Player) -> void:
	player = p
	if tale.is_empty(): tale = fresh()
	_in = randf_range(200.0, 320.0) if level() == 0 else randf_range(150.0, 300.0)


## How much of a hit gets through: they have prepared for whatever beat them last time.
func takes(cause: String) -> float:
	return 0.6 if tale.get("last", "") == cause else 1.0


func here() -> bool:
	return is_instance_valid(unit) and unit in player.war.units and unit.alive and unit.falling < 0.0


func _hello() -> String:
	var won := level()
	var lost := int(tale.lost)
	if int(tale.met) <= 1: return "\"So you are the hired gun.  I am %s.  Show me\"" % NAME
	if tale.last == "missile" and won < 3: return "\"No missile will hit me twice\""
	if tale.last == "guns" and won < 3: return "\"I had the armour made thicker, just for your guns\""
	if won == FIGHTS - 1: return "\"One last time.  Nothing held back\""
	if lost > won: return "\"Back for more?  That is %d to me\"" % lost
	return ["\"You again.  Good\"", "\"I have been practising\"", "\"I brought friends\"", "\"I dream about this fight, you know\""][clampi(won - 1, 0, 3)]


func come() -> void:
	var p := player
	_for = 0.0
	_gone_in = -1.0
	_dashed = false
	_in = randf_range(330.0, 520.0)
	tale.met = int(tale.met) + 1
	var won := level()
	var way := p.flight.vel.slide(Vector3.UP).normalized()
	if way.length() < 0.5: way = Vector3.FORWARD
	unit = _add("rival", p.war.me() + way * 2600.0 + way.cross(Vector3.UP) * 500.0, -way)
	unit.title = NAME
	unit.level = mini(won + 1, 5)
	unit.spec = unit.spec.duplicate()
	unit.spec.hp = 95.0 + 32.0 * won
	unit.spec.fast = minf(204.0 + 5.0 * won, 228.0)
	unit.spec.g = 7.6 + 0.4 * won
	unit.spec.pay = 60 + 25 * won
	unit.hp = unit.spec.hp
	unit.smoke = null
	helpers.clear()
	for i in clampi(won - 2, 0, 2):
		helpers.append(_add("fighter", unit.pos + way * 120.0 + way.cross(Vector3.UP) * (90.0 if i else -90.0), -way))
	var score := "" if won + int(tale.lost) == 0 else "      you %d,  %s %d" % [won, NAME, int(tale.lost)]
	p.campaign.say("%s:  %s%s" % [NAME, _hello(), score], 8.0)
	p.sound.chime(2)
	Galaxy.save()


func _add(kind: String, at: Vector3, way: Vector3) -> Unit:
	at.y = maxf(at.y, maxf(player.flight.ground, 0.0) + 500.0)
	var d := player.frame.dir_to_planet(at + Vector3(0, player.frame.radius, 0))
	return player.war.add(kind, Unit.Team.RAIDERS, [float(d.x), float(d.y), float(d.z)], way, PAINT, TRIM)


func _note() -> void:
	_log.append([player.war.clock, tale.duplicate(), Galaxy.wing.duplicate(true)])


## Called for everything that is shot down.
func fell(u: Unit, by_you: bool, cause: String) -> void:
	if u != unit or not by_you or _gone_in >= 0.0: return
	_note()
	tale.won = level() + 1
	tale.last = cause
	_send_home(helpers)
	_gone_in = 1e9
	if ally():
		var name_ := NAME
		if Galaxy.wing.size() >= Galaxy.MOST_WING: Galaxy.wing.pop_back() # the newest makes room
		Galaxy.wing.append({"name": name_, "kills": 20})
		player.campaign.say("%s:  \"Enough.  I would rather fly beside you\"      %s is your wingman now" % [NAME, NAME], 12.0)
		player.sound.chime(9)
	else:
		var learned: String = ["They will come back tougher", "Next time they will throw flares", "Next time they will not come alone", "Next time there will be three of them", "One more, and this is settled"][clampi(level() - 1, 0, 4)]
		player.campaign.say("%s ejected.  \"Remember my name\"      %s" % [NAME, learned], 9.0)
	Galaxy.save()


func _send_home(list: Array) -> void:
	for u: Unit in list:
		if not is_instance_valid(u) or not u.alive: continue
		u.leaving = true
		var way := (u.pos - player.war.me()).slide(Vector3.UP).normalized() * 30000.0
		var d := player.frame.dir_to_planet(u.pos + way + Vector3(0, player.frame.radius, 0))
		u.home = [float(d.x), float(d.y), float(d.z)]


func _free() -> bool:
	var p := player
	return not ally() and Galaxy.done.size() + int(Galaxy.salvage > 40) + level() > 0 and p.flight.mode == Flight.Mode.FLY and p.flight.warp <= 0.0 and not p.campaign.raid() \
		and not (p.net and p.net.linked()) and not p.war.beast and not p.war.big and not p.war.warden and not p.law.wanted \
		and p.jobs != null and p.jobs.job.is_empty() and not (p.front and p.front.fighting()) and not (p.surprises and p.surprises.gold)


func update(dt: float) -> void:
	if player.rewinding > 0.0: return
	var now := player.war.clock
	while not _log.is_empty() and float(_log[-1][0]) > now: # it never happened
		var was: Array = _log.pop_back()
		tale = was[1]
		Galaxy.wing = was[2]
		_gone_in = -1.0
		if is_instance_valid(unit): unit.leaving = false
		for u in helpers: if is_instance_valid(u): u.leaving = false
		Galaxy.save()
	if not here():
		if is_instance_valid(unit) and unit in player.war.units: return # still falling
		unit = null
		if _free():
			_in -= dt
			if _in <= 0.0: come()
		return
	_for += dt
	if player.flight.mode == Flight.Mode.WRECKED and _gone_in < 0.0 and unit.pos.distance_to(player.war.me()) < 3500.0 and player.flight.wreck_reason == "Shot down":
		_note()
		tale.lost = int(tale.lost) + 1
		_gone_in = 14.0
		_send_home([unit] + helpers)
		player.campaign.say("%s:  %s" % [NAME, ["\"I expected more\"", "\"Again?  Whenever you like\"", "\"You were better last time\""][int(tale.lost) % 3]], 7.0)
		Galaxy.save()
	if _gone_in > 0.0:
		_gone_in -= dt
		if _gone_in <= 0.0: _leave()
		return
	if unit.pos.distance_to(player.war.me()) > 9000.0 or _for > 240.0:
		player.campaign.say("%s:  \"Another day, then\"" % NAME, 5.0)
		_leave()
		return
	unit.target = null
	unit.hunting = player.war.you_can_be_seen() and not player.resting() # they only came for you
	_flare_in -= dt
	if level() >= 2 and _flare_in <= 0.0:
		for m in player.war.missiles:
			if m.target != unit or m.fooled or m.pos.distance_to(unit.pos) > 420.0: continue
			_flare_in = maxf(13.0 - level() * 1.2, 7.0)
			for i in 5:
				player.war.flares.append([unit.pos, unit.vel * 0.6 + unit.rot * Vector3((i - 2) * 16.0, -9.0, 8.0), 0.0, player.war.fx.trail(0.5, 1.2, Color(0.85, 0.85, 0.85, 0.5), 1.6)])
			m.fooled = true
			m.bait = unit.pos - unit.rot.y * 40.0
			break
	if level() >= 1 and not _dashed and unit.hp < float(unit.spec.hp) * 0.4: # once a fight they break away to come round again
		_dashed = true
		unit.mood = "extend"
		unit.mood_for = 5.0
		player.campaign.say("%s:  \"Not yet\"" % NAME, 3.0)


func _leave() -> void:
	for u: Unit in [unit] + helpers:
		if is_instance_valid(u) and u in player.war.units: player.war.drop(u)
	unit = null
	helpers.clear()
	_gone_in = -1.0
