extends Act
## The core. First the raiders' great ship, which is trying to wake it. Then the thing itself.

var ship: Campaign.Site
var lair := Campaign.Site.new()
var it: Warden
var _brood := 0.0
var _told := 6
var _rise := -1.0


func begin() -> void:
	for s in campaign.sites: if s.kind == "capital": ship = s
	var from: Array = ship.dir if ship else [0.0, 1.0, 0.0]
	var p := Unit.spot(frame, from, 5200.0, 1500.0, 0.0)
	PlanetFrame._normalize(p)
	lair.kind = "warden"
	lair.title = "The Sleeper"
	lair.dir = p
	var h := await campaign._probe(PackedVector3Array([Vector3(p[0], p[1], p[2])]))
	lair.height = maxf(h[0], 0.0) + 1500.0


func busy() -> bool:
	return stage == 2 or ship != null and ship.state == "busy"


func marks() -> Array:
	if stage == 0: return [[campaign.place(ship), "Their great ship"]] if ship and ship.boss == null else []
	if it == null or it.fade >= 0.0: return [[campaign.place(lair), "Something is rising"]] if stage == 1 else []
	var best: Unit = null
	for u in it.seals: if up(u) and (best == null or u.pos.distance_to(war.me()) < best.pos.distance_to(war.me())): best = u
	return [[best.pos, "Seal"]] if best else [[it.eye.pos, "THE EYE"]]


func line() -> String:
	if stage == 0: return super() + "      Destroy the great ship"
	if stage == 1 or it == null: return super() + "      Something is rising"
	if it.fade >= 0.0: return super() + "      GET CLEAR"
	var n := it.unbroken()
	return super() + ("      %d %s left.   Stay out of the light" % [n, "seal" if n == 1 else "seals"] if n > 0 else "      The eye is open.  Shoot it")


func _friends() -> void:
	friends(3, Color(0.57, 0.50, 0.42), Powers.color(2))
	friends(3, Color(0.29, 0.17, 0.13), Powers.color(1))


func update(dt: float) -> String:
	rewound()
	if stage < 2 and it: _bury()
	match stage:
		0:
			if ship == null or ship.state in ["won", "friend"]:
				go(1)
				_rise = war.clock + 9.0
				story.say([["noor", "{name}. The ship was not guarding it. It was holding it down."], ["sand", "Look at the ground. Look at the ground!"]])
		1: if war.clock > _rise and player.flight.mode == Flight.Mode.FLY: _wake()
		2:
			it.transform = Transform3D(frame.basis() * campaign._axes(lair), campaign.place(lair))
			if dt > 0.0: it.step(dt)
			if it.dead:
				war.warden = null
				return "done"
			var n := it.unbroken()
			if n < _told:
				if n == 4: story.say([[Story.ally(), "It is only a machine. Machines break. Again!"]])
				if n == 2: story.say([["tam", "I have you on the long antenna, {name}. The whole of Earth is listening. Nobody is drinking their tea."]])
				if n == 0: story.say([["noor", "It is looking at you. Shoot it. Please shoot it."]])
			_told = n
			_brood -= dt
			if _brood <= 0.0 and it.fade < 0.0:
				_brood = 26.0
				if left() < 4: for i in 2: add_near("fighter", it.position + Vector3(i * 260.0 - 130.0, 760.0, 0), Vector3.FORWARD, Unit.Team.RAIDERS, Color(0.10, 0.06, 0.05), Color(1.0, 0.45, 0.12)).level = 3
	return ""


func _wake() -> void:
	go(2)
	it = Warden.new()
	it.sleeper = true
	add_child(it)
	it.transform = Transform3D(frame.basis() * campaign._axes(lair), campaign.place(lair))
	it.setup(campaign, lair)
	war.warden = it
	_told = 6
	_brood = 14.0
	_friends()
	campaign.say("THE SLEEPER.   Break the six seals on its rings", 10.0)
	war.fx.heard.append(["airraid", war.me(), 1.5])


func _bury() -> void:
	for u in lair.raiders: if is_instance_valid(u) and u in war.units: war.drop(u)
	lair.raiders.clear()
	if war.warden == it: war.warden = null
	it.queue_free()
	it = null


func leave() -> void:
	super()
	if it: _bury()
