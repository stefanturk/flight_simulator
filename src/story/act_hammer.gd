extends Act
## The Hammer hangs over the bay at Home. Break the three coolers, fly up the barrel between two shots, break the heart, get out.

var hammer: Hammer
var town: Campaign.Site
var _told := -1


func begin() -> void:
	town = campaign.sites[0]
	hammer = Hammer.new()
	add_child(hammer)
	await hammer.setup(self, town)
	war.giant = hammer


func marks() -> Array:
	if stage == 0: return [[hammer.position, "The Hammer"]]
	if hammer.over_at >= 0.0: return []
	var best: Unit = null
	for u in hammer.coolers: if up(u) and (best == null or u.pos.distance_to(war.me()) < best.pos.distance_to(war.me())): best = u
	if best: return [[best.pos, "Cooler"]]
	if hammer.you_inside: return [[hammer.heart.pos, "The heart"]] if up(hammer.heart) else []
	return [[hammer.transform * Vector3(0, 0, Hammer.MUZZLE - 60.0), "Fly in here"]]


func line() -> String:
	if stage == 0: return super()
	if hammer.over_at >= 0.0: return super() + ("      GET OUT!" if hammer.fuse() < Hammer.FUSE else "      It is coming down!")
	var n := hammer.cooling()
	var c := hammer.charge()
	var warn := "      It is loading!" if c > 0.0 and c <= 1.0 else ("      FIRING" if c > 1.0 else "      next shot in %d s" % ceili(Hammer.EVERY - Hammer.HOT - fmod(war.clock - hammer.began, Hammer.EVERY)))
	return super() + ("      %d %s left" % [n, "cooler" if n == 1 else "coolers"] if n > 0 else "      Fly up the barrel, and hit the heart") + warn


func update(dt: float) -> String:
	rewound()
	if hammer.over_at >= 0.0:
		hammer.fall(dt)
		return "done" if hammer.hit_sea() and hammer.fuse() > Hammer.FUSE + 4.0 else ""
	hammer.step(dt)
	if stage == 0:
		if hammer.position.distance_to(war.me()) < 6500.0 and story.idle(): _start()
		return ""
	var n := hammer.cooling()
	if n != _told:
		if n == 0 and _told > 0: story.say([["sand", "All three! The muzzle cannot close now. Wait until it has fired, then fly in. The heart is near the far end, and you can leave through the back."]])
		_told = n
	if not up(hammer.heart):
		hammer.over_at = war.clock
		note(func() -> void: hammer.over_at = -1.0)
		campaign.say("The heart is broken.  GET OUT", 6.0)
		for g in hammer.guns: if up(g): war._gone(g)
		for u in foes: if up(u) and u.spec.move == "air": war._gone(u)
	return ""


func _start() -> void:
	go(1)
	hammer.wake()
	note(func() -> void:
		hammer.began = -1.0
		hammer.coolers.clear()
		hammer.guns.clear()
		hammer.heart = null)
	for i in 4: add_near("fighter", hammer.position + Vector3(i * 200.0 - 300.0, 420.0, 0), Vector3.FORWARD).level = 2
	friends(5, Color(0.30, 0.30, 0.33), Powers.color(2 if Story.ally() == "sunny" else 1))
	campaign.say("Break the three coolers at the back.  Your friends keep the fighters busy", 8.0)
	war.fx.heard.append(["airraid", campaign.place(town), 2.4])


func rest(dt: float) -> bool:
	hammer.fall(dt)
	return hammer.fuse() < Hammer.FUSE + 40.0
