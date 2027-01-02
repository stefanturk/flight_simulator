class_name Front
extends Node3D
## A battle between two powers. Shoot at one side and the other hires you. Every machine lost costs its side strength,
## and whoever runs out first leaves. The two sides wear each other down only slowly: you decide it.

const COST := {"fighter": 5.0, "heavy": 12.0, "tank": 5.0, "stalker": 8.0, "ogre": 18.0, "launcher": 6.0, "artillery": 8.0, "gunboat": 10.0, "submarine": 10.0, "ace": 18.0}
const HOLD := 0
const ATTACK := 1
const DAY := 280.0 # seconds of play until the galaxy moves on

var player: Player
var campaign: Campaign
var war: Dictionary = {} # see powers.gd
var dir: Array = []
var height := 0.0
var wet := false
var town: Campaign.Site # a sneak attack goes for a town
var side := -1 # the one you fight for
var over := true
var won := -1
var ready_in := 5.0
var ace: Unit
var _ace_counted := false
var _ace_wait := 0.0
var _was_dead := false
var _sides: Array = [] # [when, side before, how they liked you], for going back in time
var _log: Array = [] # [when, side, strength lost]
var _full := [100.0, 100.0]
var _troops: Array = [[], []]
var _wait_air := [0.0, 0.0]
var _wait_low := [0.0, 0.0]
var _asleep := true
var _betrayed: Array = []
var _busy := false
var _show := 0.0
var _burn := 9.0
var _left := 0.0
var _day := DAY
var giant: Giant # now and then one side brings a great ship
var giant_side := -1
var giant_kind := ""
var _giant_gone := false # it was sunk before you flew away
var _pound := 0.0
var _giant_paid := false
var ledger: Array = [] # after a battle: how each power liked you before
var ledger_for := 0.0
static var bring := "" # for tests: this great ship always comes


func setup(c: Campaign) -> void:
	campaign = c
	player = c.player
	player.war.killed.connect(_killed)


func power(s: int) -> int:
	return int(war.by) if s == ATTACK else Powers.owner(int(war.star))


func color(s: int) -> Color:
	return Powers.color(power(s))


func called(s: int) -> String:
	return Powers.title(int(war.by)) if s == ATTACK else Powers.defenders(war)


func strength(s: int) -> float:
	var n: float = _full[s]
	for x: Array in _log: if x[1] == s: n -= float(x[2])
	return clampf(n, 0.0, 100.0)


func against(team: int) -> bool:
	return not over and side >= 0 and team == Unit.Team.HOLD + 1 - side


## You have not picked a side yet.
func open() -> bool:
	return side < 0 and not over and not _asleep


func fighting() -> bool:
	return not over and not _asleep


## Something else is going on: the battle holds until that is over.
func waiting() -> bool:
	return not over and _asleep and campaign.trouble("battle") != ""


func centre() -> Vector3:
	var r := player.frame.radius + height
	return player.frame.to_world(dir[0] * r, dir[1] * r, dir[2] * r)


## Finds the ground for the battle: flat land or open sea, away from towns. A sneak attack comes to a town that likes you.
func begin(w: Dictionary) -> void:
	if _busy: return
	_busy = true
	town = null
	var f := player.frame
	var here := [frame_dir().x, frame_dir().y, frame_dir().z]
	var k := clampf(f.radius / 60000.0, 0.45, 1.0)
	if w.kind == "sneak":
		var best := 1e12
		for s in campaign.sites:
			if s.kind != "base" or (s.floats() or s.form in ["sunken", "cave"]) or not s.state in ["friend", "won"]: continue
			var d := (campaign.place(s) - player.war.me()).length()
			if d < best:
				best = d
				town = s
	var tries: Array = []
	var ask := PackedVector3Array()
	for i in 24:
		var a := (randf() * TAU) if town or i > 12 else randf_range(-1.1, 1.1)
		var d := randf_range(1500.0, 2100.0) if town else randf_range(4500.0, 9000.0) * k
		var p := Unit.spot(f, town.dir if town else here, sin(a) * d, -cos(a) * d, 0.0)
		if not town: # ahead of you, whichever way that is
			var at := Vector3(sin(a) * d, 0, -cos(a) * d)
			var q := f.dir_to_planet(Vector3(0, f.radius, 0) + at)
			p = [float(q.x), float(q.y), float(q.z)]
		PlanetFrame._normalize(p)
		tries.append(p)
		for o: Vector2 in [Vector2.ZERO, Vector2(450, 0), Vector2(-450, 0), Vector2(0, 700), Vector2(0, -700)]:
			var q := Unit.spot(f, p, o.x, o.y, 0.0)
			PlanetFrame._normalize(q)
			ask.append(Vector3(q[0], q[1], q[2]))
	var h: PackedFloat32Array = []
	for from in range(0, ask.size(), 40): h.append_array((await campaign._probe(ask.slice(from, from + 40))).slice(0, mini(40, ask.size() - from)))
	var best := -1e12
	for i in tries.size():
		var g := h.slice(i * 5, i * 5 + 5)
		var low := g[0]
		var high := g[0]
		for x in g:
			low = minf(low, x)
			high = maxf(high, x)
		var sea := high < -18.0
		var score := -(high - low) if not sea else -60.0
		if not sea and low < 4.0: score -= 4000.0 # half in the water
		if not town:
			for s in campaign.sites:
				var gap := campaign._apart(tries[i], s.dir)
				if gap < 4200.0 * k: score -= 4200.0 * k - gap
		if score > best:
			best = score
			dir = tries[i]
			wet = sea
			height = maxf(g[0], 0.0)
	war = w
	side = -1
	over = false
	won = -1
	ace = null
	_ace_counted = false
	_ace_wait = 2.0 # the first time they come at once
	_log.clear()
	_sides.clear()
	_betrayed.clear()
	_full = [65.0, 90.0] if w.kind == "sneak" else [100.0, 100.0]
	_troops = [[], []]
	_asleep = true
	_busy = false
	giant_side = -1
	_giant_gone = false
	_giant_paid = false
	if bring != "" or Galaxy.keep and Routes.grade() >= 2 and randf() < 0.3:
		giant_side = ATTACK if w.kind == "sneak" else randi() % 2
		var fit := ["brood", "wing", "lance", "twin"] + (["strider"] if not wet and not town else [])
		giant_kind = bring if bring != "" else String(fit[randi() % fit.size()])
	if w.kind == "sneak": campaign.say("%s has launched a sneak attack on  %s" % [called(ATTACK), town.title if town else Galaxy.now().title], 9.0)
	else: campaign.say("%s and %s are at war here.  Follow the crossed swords" % [called(HOLD), called(ATTACK)], 9.0)
	player.war.fx.heard.append(["airraid", player.war.me() + Vector3(0, 0, -400), 0.7])


func frame_dir() -> Vector3:
	return player.frame.up_dir()


func _way(x: float, z: float) -> Vector3: # from there to the middle
	var p := Unit.spot(player.frame, dir, x, z, height)
	return centre() - player.frame.to_world(p[0], p[1], p[2])


func _count(s: int, flies: bool) -> int:
	var n := 0
	for u: Unit in _troops[s]: if u.alive and u.falling < 0.0 and (u.spec.move == "air") == flies: n += 1
	return n


func _add(s: int, kind: String, x: float, z: float, up: float, post := Vector2.INF) -> Unit:
	var back := 1.0 if s == HOLD else -1.0
	var tint := Color(String(Powers.ALL[power(s)].paint)) if power(s) >= 0 else Color(0.42, 0.45, 0.40)
	var u := player.war.add(kind, Unit.Team.HOLD + s, Unit.spot(player.frame, dir, x, z * back, height + up), _way(x, z * back), tint, color(s))
	u.home = Unit.spot(player.frame, dir, post.x, post.y * back, height + up) if post != Vector2.INF else Unit.spot(player.frame, dir, 0, 0, height + 650.0)
	if u.spec.move == "land": # it drives up to the line
		u.spec = u.spec.duplicate()
		u.spec.drive = 17.0 if u.kind == "tank" else 12.0
	_troops[s].append(u)
	return u


## Both sides send more, from their own end, until their strength runs out.
func _reinforce(s: int, dt: float, first := false) -> void:
	_wait_air[s] -= dt
	_wait_low[s] -= dt
	var left := strength(s)
	if _count(s, true) < (4 if left > 35.0 else 3) and _wait_air[s] <= 0.0:
		_wait_air[s] = 0.0 if first else 7.0
		var heavy: bool = not _troops[s].any(func(u: Unit) -> bool: return u.alive and u.kind == "heavy") and randf() < (0.4 if first else 0.25)
		_add(s, "heavy" if heavy else "fighter", randf_range(-900, 900), randf_range(700.0, 1300.0) if first else 3300.0, randf_range(350.0, 800.0))
	if _count(s, false) < (3 if wet else 5) and _wait_low[s] <= 0.0:
		_wait_low[s] = 0.0 if first else 9.0
		var n: int = _troops[s].size()
		var x := randf_range(-480.0, 480.0)
		if wet: _add(s, "submarine" if n % 4 == 3 else "gunboat", x * 1.6, randf_range(500.0, 900.0), 0.0, Vector2(x * 1.6, 420.0))
		elif not _troops[s].any(func(u: Unit) -> bool: return u.alive and u.kind == "launcher"): _add(s, "launcher", x, 620.0, 0.0, Vector2(x, 620.0))
		elif not _troops[s].any(func(u: Unit) -> bool: return u.alive and u.kind == "artillery"): _add(s, "artillery", x, 700.0, 0.0, Vector2(x, 700.0))
		elif Routes.grade() >= 3 and not first and randf() < 0.15 and not _troops[s].any(func(u: Unit) -> bool: return u.alive and u.kind == "ogre"): _add(s, "ogre", x, 900.0, 0.0, Vector2(x, 420.0))
		else: _add(s, "stalker" if n % 3 == 1 else "tank", x, 300.0 if first else 800.0, 0.0, Vector2(x, randf_range(170.0, 330.0)))


## You shot at one of them. True if it should do harm.
func shot_at(u: Unit) -> bool:
	if over: return false
	var s: int = u.team - Unit.Team.HOLD
	if side < 0:
		_join(1 - s)
		return true
	if s != side: return true
	# your own side forgives a stray round, but not a whole burst
	_betrayed = _betrayed.filter(func(t: float) -> bool: return player.war.clock - t < 6.0 and t <= player.war.clock)
	_betrayed.append(player.war.clock)
	if _betrayed.size() < 14: return false
	_betrayed.clear()
	var liked := Powers.regard.duplicate()
	if power(side) >= 0: Powers.regard[power(side)] = float(Powers.regard[power(side)]) - 1.0
	_join(1 - s, true)
	_sides[-1][2] = liked
	return true


func _join(s: int, turned := false) -> void:
	_sides.append([player.war.clock, side, Powers.regard.duplicate()])
	side = s
	ledger_for = 0.0
	campaign.say("You changed sides.  %s has hired you now" % called(s) if turned else "%s has hired you.  Break  %s" % [called(s), called(1 - s)], 6.0)
	player.sound.chime(4)


func _killed(u: Unit, _by_you: bool) -> void:
	if u.team < Unit.Team.HOLD or over: return
	_log.append([player.war.clock, u.team - Unit.Team.HOLD, float(COST.get(u.kind, 5.0)) * (1.6 if _by_you else 1.0)])
	if u == ace and not _ace_counted:
		_ace_counted = true
		var a := Powers.ace(power(1 - side) if side >= 0 else power(u.team - Unit.Team.HOLD))
		a.downed = int(a.downed) + 1
		if _by_you: player.earn(40, "%s shot down" % a.name)
		campaign.say("%s is down, and will not forget it" % a.name, 6.0)


func _step_ace(dt: float) -> void:
	if side < 0 or power(1 - side) < 0: return
	var a := Powers.ace(power(1 - side))
	var dead := player.flight.mode == Flight.Mode.WRECKED
	if dead and not _was_dead and is_instance_valid(ace) and ace.alive and ace.pos.distance_to(player.war.me()) < 3000.0 and player.flight.wreck_reason == "Shot down":
		a.kills = int(a.kills) + 1
		campaign.say("%s:  \"Too easy\"" % a.name, 5.0)
	_was_dead = dead
	if _ace_counted or is_instance_valid(ace) and ace in player.war.units: return
	if strength(1 - side) > 55.0: return
	_ace_wait += dt
	if _ace_wait < 2.0: return
	_ace_wait = 0.0
	ace = _add(1 - side, "ace", 0.0, 2600.0, 900.0)
	ace.title = a.name
	ace.level = 4
	ace.spec = ace.spec.duplicate()
	ace.spec.hp = 280.0 + 30.0 * mini(int(a.downed), 6)
	ace.hp = ace.spec.hp
	var past := ""
	if int(a.downed) + int(a.kills) > 0: past = "   You won %d,  %s won %d" % [int(a.downed), a.name, int(a.kills)]
	campaign.say("%s, the best pilot of %s, is coming for you%s" % [a.name, called(1 - side), past], 7.0)


func _end(winner: int) -> void:
	over = true
	won = winner
	if giant:
		giant.leaving = player.war.clock
		giant.quiet = true
	var liked := Powers.regard.duplicate()
	_left = 45.0
	var w := war
	var a := power(side) if side >= 0 else -1
	var b := power(1 - side) if side >= 0 else -1
	var who := called(winner)
	Powers.finish(w, winner == ATTACK)
	if side < 0: campaign.say("%s won, without you" % who, 8.0)
	elif winner == side:
		if a >= 0:
			Powers.like(a, 1.0)
			Powers.wins[a] = int(Powers.wins[a]) + 1
		Powers.like(b, -1.0)
		var first := a < 0 or int(Powers.wins[a]) % 2 == 1
		player.earn(roundi(((130 if w.kind == "sneak" else 160) + (60 if first else 0)) * Powers.fee(a)) * Powers.double(), "Battle won")
		var gift := ""
		if not first:
			var joins := Galaxy.new_pilot()
			if joins != "": gift = "   %s joins you as wingman" % joins
		campaign.say("%s won, thanks to you%s" % [who, gift], 11.0)
		player.sound.chime(6)
	else:
		player.earn(30, "Paid for trying")
		Powers.like(a, 0.5) # they saw you fight for them
		Powers.like(b, -0.5)
		campaign.say("%s won.  But %s saw that you fought for them" % [who, called(side)], 8.0)
	if side >= 0:
		ledger = liked
		ledger_for = 16.0
	for s in 2:
		for u: Unit in _troops[s].filter(func(x: Variant) -> bool: return is_instance_valid(x)):
			u.leaving = true
			u.home = Unit.spot(player.frame, dir, 0.0, 14000.0 * (1.0 if s == HOLD else -1.0), height + 900.0)
	Powers.tick()


func _clear_troops() -> void:
	for s in 2:
		for u: Variant in _troops[s]: if is_instance_valid(u) and u in player.war.units: player.war.drop(u)
		_troops[s] = []
	ace = null
	_drop_giant()


func update(dt: float) -> void:
	var linked := player.net != null and player.net.linked()
	if linked: # the two of you fight your shared raids; wars wait
		if not _asleep: _clear_troops()
		_asleep = true
		return
	ready_in -= dt
	_day -= dt
	ledger_for = maxf(ledger_for - dt, 0.0)
	if giant and dt > 0.0: giant.step(dt)
	if _day <= 0.0 and over and not _busy:
		_day = DAY
		Powers.tick(true)
	if campaign.said_for <= 0.0 and not Powers.news.is_empty() and ready_in < -6.0: campaign.say("Radio:  " + String(Powers.news.pop_front()), 6.0)
	if over:
		if _left > 0.0:
			_left -= dt
			if _left <= 0.0: _clear_troops()
		elif ready_in <= 0.0 and not _busy:
			var w := Powers.war_at(Galaxy.here)
			if not w.is_empty() and player.flight.mode != Flight.Mode.WRECKED and campaign.calm_enough(): begin(w)
		return
	var now := player.war.clock
	while not _log.is_empty() and float(_log[-1][0]) > now + 0.001: _log.pop_back() # gone back in time
	while not _sides.is_empty() and float(_sides[-1][0]) > now + 0.001:
		var was: Array = _sides.pop_back()
		side = was[1]
		Powers.regard = was[2]
	for s in 2: _troops[s] = _troops[s].filter(func(u: Variant) -> bool: return is_instance_valid(u) and u in player.war.units)
	var far := centre().length()
	if _asleep:
		if far < 9500.0 and not waiting():
			_asleep = false
			campaign.hush()
			for s in 2: for i in 12:
				_wait_air[s] = 0.0
				_wait_low[s] = 0.0
				_reinforce(s, 0.0, true)
			if giant_side >= 0 and not _giant_gone: _bring_giant()
		return
	if far > 14000.0:
		_clear_troops()
		_asleep = true
		return
	for s in 2: _reinforce(s, dt)
	_step_ace(dt)
	_step_giant(dt)
	_scenery(dt)
	if strength(HOLD) <= 0.0: _end(ATTACK)
	elif strength(ATTACK) <= 0.0: _end(HOLD)


func _bring_giant() -> void:
	var s := Campaign.Site.new()
	s.kind = "capital"
	s.model = giant_kind
	s.title = "%s of %s" % [Giant.ALL[giant_kind].name, called(giant_side).replace("The ", "the ")]
	s.dir = Unit.spot(player.frame, dir, 500.0, 1100.0 * (1.0 if giant_side == HOLD else -1.0), 0.0)
	PlanetFrame._normalize(s.dir)
	s.height = height + (900.0 if Giant.flies(giant_kind) else 0.0)
	giant = Giant.new()
	giant.kind = giant_kind
	giant.team = (Unit.Team.HOLD + giant_side) as Unit.Team
	giant.quiet = true
	add_child(giant)
	giant.setup(campaign, s)
	player.war.bigs.append(giant)
	campaign.say("%s has brought a great ship:  %s.   Without it they have almost lost" % [called(giant_side), s.title], 9.0)


func _drop_giant() -> void:
	if giant == null: return
	player.war.bigs.erase(giant)
	for u: Variant in giant.units + giant._brood: if is_instance_valid(u) and u in player.war.units: player.war.drop(u)
	giant.queue_free()
	giant = null


func _step_giant(dt: float) -> void:
	if giant == null: return
	var was := giant.quiet
	giant.quiet = side < 0 or side == giant_side
	if was and not giant.quiet: campaign.say("%s.   %s" % [giant.site.title, giant.intro()], 9.0)
	var counted := _log.any(func(x: Array) -> bool: return x.size() > 3)
	_giant_gone = giant.dead
	if giant.dead and not counted:
		_log.append([player.war.clock, giant_side, 45.0, "giant"])
		campaign.say("%s is going down!   %s has lost its heart" % [giant.site.title, called(giant_side)], 8.0)
		if side == 1 - giant_side and not _giant_paid: player.earn(Powers.FLAG_PAY, "%s sunk" % giant.spec.name)
		_giant_paid = true
	if giant.dead or side < 0: return
	_pound -= dt
	if _pound > 0.0: return
	_pound = 6.0 # it wears the other side down for as long as it flies
	_log.append([player.war.clock, 1 - giant_side, 1.5])
	var p := centre() + Vector3(randf_range(-500, 500), 10.0, randf_range(-500, 500))
	if p.distance_to(player.war.me()) > 300.0: player.war.fx.boom("ground", p, 3.0)


## Shell bursts and smoke, so you see the front from far away.
func _scenery(dt: float) -> void:
	_show -= dt
	if _show <= 0.0:
		_show = randf_range(0.5, 1.6)
		var p := centre() + Vector3(randf_range(-1300, 1300), randf_range(250.0, 800.0), randf_range(-1300, 1300))
		if p.distance_to(player.war.me()) > 260.0: player.war.fx.boom("flak", p, randf_range(1.0, 2.0))
	_burn -= dt
	if _burn > 0.0: return
	_burn = 13.0
	if not wet and not town: player.war.fx.blaze(centre() + Vector3(randf_range(-600, 600), 0, randf_range(-600, 600)), 26.0, 2.2)
	if town and town.node and player.fires and town.solids.size() > 0 and player.fires.fires.size() < 4: player.fires.light(town, randi() % town.solids.size())
