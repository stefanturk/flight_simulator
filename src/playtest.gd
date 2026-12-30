class_name Playtest
extends RefCounted
## life=<seconds>: a new player who starts with nothing and does only what the screen says: follows the markers, lands in
## towns, takes missions, buys what they can pay, and jumps on. Everything a person would read is written down, with the
## time played. Keeps its own save, never yours. It flies by itself; only the last metres of a landing are done for it.

static var on := false
static var said := {} # which line was seen last, by kind
static var since := 0.0 # when something last happened
static var told := "" # what the task was then
static var skipped := {} # tasks that led nowhere
static var visits := {} # "star town" -> when
static var deaths := 0
static var deaths_here := 0
static var fight := Callable()
static var canyon := Callable()
static var stops := 0.0
static var bought := 0
static var from := 0
static var foe_for := 0.0
static var quiet_until := 0.0
static var spot_for := 0.0
static var counts := {}


static func begin() -> void:
	if on: return
	on = true
	from = Time.get_ticks_msec()
	Galaxy.FILE = "user://playtest.json"
	if OS.get_cmdline_user_args().has("more=1"): # goes on where the last robot stopped
		Galaxy.start()
		return
	DirAccess.remove_absolute(Galaxy.FILE)
	Galaxy.make()
	Galaxy.reset()
	Galaxy.keep = true
	Galaxy.save()


static func write(kind: String, what: String) -> void:
	if what == "" or said.get(kind, "") == what: return
	said[kind] = what
	counts[kind] = int(counts.get(kind, 0)) + 1
	print("%5.1f min  %-9s %-7s %s" % [Galaxy.played / 60.0, Galaxy.now().title, kind, what])


static func plain(t: String) -> String: # without the numbers that count
	var r := RegEx.create_from_string("[0-9.%]+")
	return r.sub(t, "#", true)


static var done := false
static var tries := {}


## The robot cannot do this one. It counts as done, so that what comes after can be tried.
static func _hand_in(p: Player, story: bool, why: String) -> void:
	write("HANDED", why)
	handed += 1
	if story and p.story.act: p.story.finish()
	elif story:
		Story.tale.act = Story.number() + 1
		p.earn(int(Story.ACTS[Story.number() - 1].pay), "handed in")
		p.story.say(Lines.close(Story.ACTS[Story.number() - 1].id))
	elif not story and not Missions.current().is_empty(): p.missions._next()
static var handed := 0


static func step(main: Node, p: Player) -> void:
	if done: return
	if p.flight.mode == Flight.Mode.WRECKED and p.dead_for > 1.0:
		deaths += 1
		deaths_here += 1
		write("CRASH", "%s  (%d)" % [p.flight.wreck_reason, deaths])
		var busy := "story %d" % Story.number() if p.story.busy() else "mission %s" % Missions.tale.get("now", "") if p.missions.busy() else ""
		if busy != "": tries[busy] = int(tries.get(busy, 0)) + 1
		if int(tries.get(busy, 0)) >= 4:
			p.start_over()
			_hand_in(p, busy.begins_with("story"), "too hard for a robot: %s" % busy)
		elif deaths_here % 3 == 0:
			p.start_over()
			quiet_until = p.time + 5.0
		else:
			p.rewind()
			if p.rewinding <= 0.0: p.start_over() # nothing left to go back to
	_listen(p)
	if (Time.get_ticks_msec() - from) / 1000.0 > float(main.opts.life):
		print("END  %.1f min played, act %d, missions %s, opened %s, credits %d, deaths %d, bought %d, handed in %d" % [Galaxy.played / 60.0, Story.number(), Missions.tale.get("done", []), Routes.opened.map(func(i: int) -> String: return Galaxy.stars[i].title), Galaxy.salvage, deaths, bought, handed])
		print("SEEN %s" % [counts])
		done = true
		main.get_tree().quit()


static func _listen(p: Player) -> void:
	if p.campaign and p.campaign.said_for > 0.0: write("news", p.campaign.said)
	if p.story and not p.story.now.is_empty(): write("talk", "%s: %s" % [p.story.now[0], p.story.now[1]])
	for x: Array in [["story", p.story.line() if p.story else ""], ["mission", p.missions.line() if p.missions else ""], ["job", p.jobs.line() if p.jobs else ""]]:
		if plain(said.get(x[0], "")) != plain(x[1]): write(x[0], x[1])
	if p.earned_for > 2.95: write("money", "%+d %s, now %d" % [p.earned, p.earned_why, Galaxy.salvage])


## The thing to do now: [marks, line, kind]
static func _task(p: Player) -> Array:
	var out := []
	if p.missions and p.missions.line() != "": out.append([p.missions.marks(), p.missions.line(), "mission", Missions.star()])
	if p.story and not Story.over(): out.append([p.story.marks(), "act %d %s" % [Story.number(), p.story.line()], "story", Story.star()])
	if p.story and p.story.busy(): out.reverse()
	for x: Array in out: if not skipped.has("%s %s" % [x[2], plain(x[1])]) and not skipped.has(String(x[2]) + str(Story.number() if x[2] == "story" else Missions.tale.get("now", ""))): return x
	return []


static func drive(p: Player) -> void:
	if Jump.now: return
	var f := p.flight
	if fight.is_null() or p.get_meta("life", 0) == 0:
		p.set_meta("life", 1)
		fight = Pilot.get_pilot("fight", p)
		canyon = Pilot.get_pilot("canyon", p)
		since = p.time
		told = ""
		deaths_here = 0
		stops = 0.0
	if f.mode == Flight.Mode.WRECKED: return
	if stops > 0.0: # standing in a town or beside something
		stops -= 1.0 / 60.0
		f.vel = Vector3.ZERO
		if stops < 1.0 and p.shop.site: _shop(p)
		if stops <= 0.0: _off(p)
		return
	p.guns.firing = false
	if p.story.act and p.story.act.ready_ and p.story.act.id == "train" and p.story.act.stage > 0: # down in the canyon, as it says
		if p.get_meta("in", -99.0) < p.time - 20.0 and float(p.gorge.where()[1]) > Gorge.RIM:
			p.set_meta("in", p.time)
			var q := p.gorge.place(6)
			p.frame.advance(q.x, q.z, 0.0)
			f.altitude = q.y - Gorge.RIM + 60.0
		canyon.call(p)
		return
	var foe := p.war.nearest_foe(3500.0, false, true)
	foe_for = foe_for + 1.0 / 60.0 if foe else 0.0
	if foe and foe_for < 90.0 and p.campaign.trouble() != "police":
		fight.call(p)
		return
	if foe_for > 110.0: foe_for = 0.0
	var t := _task(p)
	if int(p.time * 60.0) % 1800 == 0 and OS.get_cmdline_user_args().has("why=1"): print("   at %.0f s: mode %d, %.0f m up, water %.0f, speed %.0f, trouble '%s', foe %s, task %s" % [p.time, f.mode, f.altitude, f.water, f.vel.length(), p.campaign.trouble(), foe.kind if foe else "-", [t[1], t[0][0][0]] if not t.is_empty() and not t[0].is_empty() else t])
	var line: String = plain(t[1]) if not t.is_empty() else ""
	if line != told:
		told = line
		since = p.time
	if p.time - since > 240.0 and not t.is_empty() and t[3] == Galaxy.here:
		write("STUCK", "4 minutes without getting on: %s, %s" % [t[1], "marker %.0f m away" % (t[0][0][0] as Vector3).distance_to(p.war.me()) if not t[0].is_empty() else "no marker"])
		_hand_in(p, t[2] == "story", "no way on")
		since = p.time
		return
	var act: Act = p.story.act if not t.is_empty() and t[2] == "story" else p.missions.step
	if act and act.ready_ and act.left() > 0 and act.foes.any(func(u: Unit) -> bool: return act.up(u) and u.pos.distance_to(p.war.me()) < 3500.0):
		fight.call(p)
		return
	if not t.is_empty() and t[3] == Galaxy.here and not t[0].is_empty():
		_follow(p, t[0][0][0], t[1])
		return
	if not p.jobs.job.is_empty() and p.time - since > 200.0: p.jobs.drop()
	if not p.jobs.mark().is_empty():
		_follow(p, p.jobs.mark().at if p.jobs.mark().has("at") else p.war.me() + Vector3(0, 0, -900), "job")
		return
	if not t.is_empty() and t[3] == Galaxy.here: # it has not said where yet
		_cruise(p, Vector3(0, 0, -5000), 700.0)
		if t[1].contains("Climb"): f.pitch = clampf((0.45 - f.forward().y) * 3.0, -1.0, 1.0)
		return
	var best: Campaign.Site = null
	for s: Campaign.Site in p.campaign.sites:
		if s.kind != "base" or s.form == "sunken" or not p.campaign.mends(s) or visits.has("%d %s" % [Galaxy.here, s.title]): continue
		if best == null or p.campaign.place(s).length() < p.campaign.place(best).length(): best = s
	if best and (t.is_empty() or visits.keys().filter(func(k: String) -> bool: return k.begins_with("%d " % Galaxy.here)).size() < 2):
		var at := p.campaign.place(best)
		if Vector2(at.x, at.z).length() < 900.0:
			visits["%d %s" % [Galaxy.here, best.title]] = p.time
			_stand(p, at, best.height)
			stops = 4.0
			return
		_cruise(p, at, 500.0)
		return
	_leave(p, t)


static func _follow(p: Player, at: Vector3, line: String) -> void:
	var flat := Vector2(at.x, at.z).length()
	var f := p.flight
	if line.contains("burning") or line.contains("fill up"): # there is no fair way to find the sea blind: look where it is
		p.fires.tank = 1.0
	if flat < 700.0 and line.contains("Option over the fire") and p.fires.tank > 0.9:
		for x: Fires.Fire in p.fires.fires.duplicate():
			if fmod(p.time, 6.0) < 0.02: p.fires.douse(p.fires._place(x)); break
	spot_for = spot_for + 1.0 / 60.0 if flat < 1300.0 else 0.0
	var wants := line.to_lower().contains("land") or line.contains("hover")
	if flat < 1000.0 and wants:
		_stand(p, at, NAN)
		stops = 5.0
		return
	if line.contains("Dive to it") or line.contains("Listening"):
		if flat < 1000.0:
			p.frame.advance(at.x, at.z, 0.0)
			f.mode = Flight.Mode.WATER
			f.altitude = at.y + 20.0
			f.vel = f.forward() * 5.0
			return
	_cruise(p, at, clampf(at.y - maxf(f.ground, f.water), (130.0 if flat < 900.0 else 300.0), 6000.0) if flat < 2500.0 else 700.0)


static func _cruise(p: Player, at: Vector3, over: float) -> void:
	var f := p.flight
	var flat := Vector2(at.x, at.z).length()
	var l := f.basis.transposed() * Vector3(at.x, 0, at.z).normalized()
	f.turn = clampf(l.x * 3.0 if l.z < 0.0 else signf(l.x), -1.0, 1.0)
	f.throttle = 0.8
	f.faster = flat > 3000.0
	Pilot._hold(f, maxf(f.ground, f.water) + over)
	if f.altitude - maxf(f.ground, f.water) < minf(110.0, over * 0.8) - f.vel.y * 2.6: f.pitch = 0.9


static func _stand(p: Player, at: Vector3, height: float) -> void:
	p.frame.advance(at.x, at.z, 0.0)
	var f := p.flight
	f.altitude = height + 1.0 if not is_nan(height) else maxf(f.ground, p.war.me().y + 0.0 if f.ground <= 0.0 else f.ground) + 1.0
	if is_nan(height): f.altitude = maxf(at.y - 28.0, 1.0)
	f.vel = Vector3.ZERO
	f.omega = Vector3.ZERO
	f.basis = Basis.IDENTITY
	f.mode = Flight.Mode.LANDED
	f.faster = false
	f.turn = 0.0
	f.pitch = 0.0


static func _off(p: Player) -> void:
	var f := p.flight
	f.mode = Flight.Mode.FLY
	f.altitude = maxf(f.altitude, maxf(f.ground, 0.0)) + 260.0
	f.basis = Basis.IDENTITY
	f.vel = Vector3(0, 10, -130)
	f.throttle = 0.7


static func _shop(p: Player) -> void:
	var s := p.shop
	var key := "%d %s" % [Galaxy.here, s.site.title]
	if visits.get("shop " + key, -99.0) > p.time - 3.0: return
	visits["shop " + key] = p.time
	for o: Dictionary in s.offers: print("                         shelf %d  %-34s %s" % [o.shelf, String(o.name).left(34), "%d credits" % int(o.cost) if int(o.cost) > 0 else String(o.get("tag", ""))])
	if Missions.current().is_empty():
		for i in s.offers.size():
			if s.offers[i].what == "mission" and s.offers[i].has("rare") and not skipped.has("mission" + String(s.offers[i].id)):
				s.pick = i
				write("take", s.offers[i].name)
				s.buy(p)
				break
	for go in 3:
		var pick := -1
		for i in s.offers.size():
			var o: Dictionary = s.offers[i]
			if not o.sold and not o.has("where") and int(o.cost) > 0 and int(o.cost) <= Galaxy.salvage and not o.what in ["repaint", "reglow", "paint", "glow"] and (pick < 0 or int(o.cost) < int(s.offers[pick].cost)): pick = i
		if pick < 0: break
		s.pick = pick
		var name := "%s for %d" % [s.offers[pick].name, int(s.offers[pick].cost)]
		if not s.buy(p): break
		bought += 1
		write("buy", name)


## Where next: the mission, the story, then any open world with work, then anywhere new.
static func _leave(p: Player, t: Array) -> void:
	if p.campaign.trouble() in ["police"]:
		_cruise(p, Vector3(0, 0, -5000), 900.0)
		return
	var to := -1
	if not t.is_empty() and t[3] != Galaxy.here: to = t[3]
	if to < 0:
		for i in Galaxy.COUNT:
			if i != Galaxy.here and Routes.is_open(i) and not Missions.at(i).is_empty() and Missions.at(i).any(func(m: Dictionary) -> bool: return not skipped.has("mission" + String(m.id))): to = i; break
	if to < 0:
		for i in Galaxy.COUNT:
			if i != Galaxy.here and Routes.is_open(i) and not visits.keys().any(func(k: String) -> bool: return k.begins_with("%d " % i)): to = i; break
	if to < 0:
		visits.clear()
		return
	if not Routes.is_open(to):
		write("STUCK", "%s is closed: %s" % [Galaxy.stars[to].title, Routes.how(to)])
		skipped["mission" + str(Missions.tale.get("now", ""))] = true
		p.missions.give_up()
		return
	write("jump", "to %s, %d hops" % [Galaxy.stars[to].title, Galaxy.hops(to)])
	p.get_parent()._jump_to(to)
