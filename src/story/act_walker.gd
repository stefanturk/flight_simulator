extends Act
## Something enormous walks toward a town. Break its four knees, then shoot the heart that opens on its back.

var walker: Walker
var town: Campaign.Site
var _wreck_at := -1.0
var _fell := 0.0
var _said := 0


func begin() -> void:
	for s in campaign.sites: if s.kind == "base" and s.form == "" and (town == null or campaign.place(s).length() < campaign.place(town).length()): town = s
	walker = Walker.new()
	add_child(walker)
	await walker.setup(self, town)
	war.giant = walker


func place() -> Vector3:
	return walker._body.position


func rest(dt: float) -> bool:
	walker.burn(dt, war.clock - _wreck_at)
	return place().distance_to(war.me()) < 9000.0


func marks() -> Array:
	if stage == 0: return [[place() + Vector3(0, 90, 0), "Something enormous"]]
	if _wreck_at >= 0.0: return []
	var best: Unit = null
	for k in walker.knees: if up(k) and (best == null or k.pos.distance_to(war.me()) < best.pos.distance_to(war.me())): best = k
	if best: return [[best.pos + Vector3(0, 20, 0), "Knee"]]
	return [[walker.heart.pos + Vector3(0, 24, 0), "The heart"]] if up(walker.heart) else []


func line() -> String:
	if stage == 0: return super() + "      It is walking toward %s" % town.title
	var n := walker.whole()
	var far := maxf(walker.start - walker.stop - walker.gone(), 0.0)
	if n == 0: return super() + "      It is down.  Hit the heart on its back"
	return super() + "      %d %s left      %s" % [n, "knee" if n == 1 else "knees", "%.1f km from %s" % [far / 1000.0, town.title] if far > 5.0 else "It is at %s!" % town.title]


func update(dt: float) -> String:
	rewound()
	if _wreck_at >= 0.0:
		walker.burn(dt, war.clock - _wreck_at)
		return "done" if war.clock - _wreck_at > 5.0 else ""
	walker.step(dt)
	if stage == 0:
		if place().distance_to(war.me()) < 5200.0 and story.idle():
			go(1)
			walker.wake()
			note(func() -> void:
				walker.knees.clear()
				walker.guns.clear()
				walker.heart = null
				walker.pace(0.0))
			campaign.say("Break its knees.  They glow.  You can fly between the legs", 8.0)
			war.fx.heard.append(["airraid", campaign.place(town), 2.4])
		return ""
	var n := walker.whole()
	var pace: float = Walker.FAST * [0.0, 0.35, 0.55, 0.8, 1.0][n]
	if absf(float(walker._walk[-1][2]) - pace) > 0.01: walker.pace(pace)
	if n < _said or _said == 0: _said = n
	if n == 0 and up(walker.heart) and walker.down() > 0.0 and walker.down() < dt * 1.5: story.say([["brakk", "It is on its belly! The heart opens on its back. Finish it."]])
	if walker.heart and not up(walker.heart):
		_wreck_at = war.clock
		note(func() -> void: _wreck_at = -1.0)
		for g in walker.guns: if up(g): war._gone(g)
		war.fx.boom("huge", place() + Vector3(0, 40, 0), 1.3)
		player._shake = 1.2
	elif walker.gone() >= walker.start - walker.stop - 1.0 and town.node: # it is there: it tears the town down, one house at a time
		_fell -= dt
		if _fell <= 0.0:
			_fell = 6.0
			var i := randi() % maxi(town.solids.size(), 1)
			if i < town.solids.size(): campaign.fell(town, i)
	return ""


func leave() -> void:
	super()
	if war.giant == walker: war.giant = null
