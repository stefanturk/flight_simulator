class_name Heist
extends Node3D
## Stealing something from a town: fly in low so nobody sees you, take it, shake off the police, and bring it to whoever asked.
## Nothing is lost when it goes wrong. Going back in time also puts the loot back.

const KINDS := {
	"plane": {"pay": 400, "stars": 3},
	"gold": {"pay": 360, "stars": 3},
	"train": {"pay": 320, "stars": 3},
	"crown": {"pay": 650, "stars": 5},
	"plans": {"pay": 0, "stars": 4}, # for the story
}
const EYES := 4300.0 # how far the town can see
const LOW := 130.0
const UNSEEN := 40
const HOOK := 4.0 # seconds beside the train

enum { SNEAK, AWAY }

var player: Player
var job := {}
var stage := SNEAK
var seen := 0.0
var alarm := false
var got := 0 # crates aboard
var hooked := 0.0
var things: Array = [] # [node, place in the town, taken]
var train: Railway.Train
var _log: Array = [] # [clock, how to undo it]
var _was_plane := ""
var _hang: Node3D
var _swing := Vector3.ZERO
var _vel := Vector3.ZERO
var _built := false
static var _gold: StandardMaterial3D
static var _shine: StandardMaterial3D
static var _dark: StandardMaterial3D
static var _rope: StandardMaterial3D


## What this town would like you to steal, or {}.
static func offer(p: Player, s: Campaign.Site, rng: RandomNumberGenerator) -> Dictionary:
	var c := p.campaign
	if c.war.locals_hostile: return {}
	var towns := c.sites.filter(func(t: Campaign.Site) -> bool: return t != s and t.kind == "base" and t.form in ["", "peak"])
	var kinds := []
	if not towns.is_empty():
		kinds.append("gold")
		if Hangar.wanted() != "": kinds.append_array(["plane", "plane"])
		if towns.any(func(t: Campaign.Site) -> bool: return t.city): kinds.append("crown")
	if p.rail and p.rail.trains.any(func(t: Railway.Train) -> bool: return t.home == null): kinds.append("train")
	if kinds.is_empty(): return {}
	var k: String = kinds[rng.randi() % kinds.size()]
	var o := {"kind": "heist", "loot": k, "from": s, "pay": KINDS[k].pay}
	if k == "train":
		o.merge({"name": "Heist:  the gold train", "say": "Fly right beside the last car until you have its safe"})
		return o
	if k == "crown": towns = towns.filter(func(t: Campaign.Site) -> bool: return t.city)
	towns = c.closest(s, towns)
	var t: Campaign.Site = towns[rng.randi() % towns.size()]
	o.to = t
	match k:
		"plane":
			o.plane = Hangar.wanted()
			o.merge({"name": "Heist:  the %s" % Hangar.title(o.plane), "say": "%s.  Fly it out of %s and you get its drawings.  Then any great market can build you your own, and all your upgrades fit it" % [Hangar.PLANES[o.plane].say, t.title]})
		"gold": o.merge({"name": "Heist:  %s gold" % t.title, "say": "Three crates in %s.  Snatch them with your hook, flying low" % t.title})
		"crown": o.merge({"name": "Heist:  the crown", "say": "It stands on the highest tower of %s.  Every police plane will come" % t.title})
	return o


func setup(p: Player, o: Dictionary) -> void:
	player = p
	job = o
	_was_plane = Hangar.now()
	if o.loot == "train":
		var best := 1e12
		for t in p.rail.trains:
			var far := p.rail.point(t.link, clampi(int(t.u / t.link.step), 0, t.link.dirs.size() - 1)).length()
			if t.home == null and far < best:
				best = far
				train = t
	else: p.campaign.quiet = o.to


static func _paint() -> void:
	if _gold: return
	_gold = StandardMaterial3D.new()
	_gold.albedo_color = Color(1.0, 0.66, 0.16)
	_gold.metallic = 0.9
	_gold.roughness = 0.28
	_gold.emission_enabled = true
	_gold.emission = Color(1.0, 0.55, 0.1)
	_gold.emission_energy_multiplier = 0.5
	_shine = StandardMaterial3D.new()
	_shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shine.albedo_color = Color(2.6, 1.7, 0.4)
	_dark = StandardMaterial3D.new()
	_dark.albedo_color = Color(0.035, 0.037, 0.042)
	_dark.metallic = 0.55
	_dark.roughness = 0.32
	_rope = StandardMaterial3D.new()
	_rope.albedo_color = Color(0.05, 0.05, 0.05)


static func _bit(to: Node3D, mesh: Mesh, m: Material, at: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.position = at
	to.add_child(n)
	return n


static func crate(big := 1.0) -> Node3D:
	_paint()
	var n := Node3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(4.2, 2.4, 3.0) * big
	_bit(n, box, _gold, Vector3(0, 1.2 * big, 0))
	var band := BoxMesh.new()
	band.size = Vector3(0.5, 2.6, 3.2) * big
	for x: float in [-1.3, 1.3]: _bit(n, band, _dark, Vector3(x * big, 1.2 * big, 0))
	return n


## A glowing block in a dark cage.
static func plans() -> Node3D:
	_paint()
	var n := Node3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(3.2, 3.2, 3.2)
	var blue := StandardMaterial3D.new()
	blue.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blue.albedo_color = Color(0.35, 1.5, 3.2)
	_bit(n, box, blue, Vector3(0, 2.4, 0))
	for x: float in [-1.0, 1.0]:
		for y: float in [-1.0, 1.0]:
			for i in 3:
				var bar := BoxMesh.new()
				bar.size = Vector3(0.6, 0.6, 0.6)
				bar.size[i] = 4.8
				var at := Vector3(x, y, 0) if i == 2 else (Vector3(x, 0, y) if i == 1 else Vector3(0, x, y))
				_bit(n, bar, _dark, at * 2.1 + Vector3(0, 2.4, 0))
	return n


static func crown() -> Node3D:
	_paint()
	var n := Node3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 3.6
	ring.outer_radius = 4.6
	_bit(n, ring, _gold, Vector3(0, 1.0, 0))
	var spike := CylinderMesh.new()
	spike.top_radius = 0.05
	spike.bottom_radius = 0.9
	spike.height = 4.4
	var gem := SphereMesh.new()
	gem.radius = 0.55
	gem.height = 1.1
	for i in 8:
		var at := Vector3(cos(TAU * i / 8.0) * 4.1, 3.2, sin(TAU * i / 8.0) * 4.1)
		_bit(n, spike, _gold, at)
		_bit(n, gem, _shine, at + Vector3(0, 2.4, 0))
	return n


func _beam(to: Node3D, high: float) -> void:
	var c := CylinderMesh.new()
	c.top_radius = 0.1
	c.bottom_radius = 0.55
	c.height = high
	c.radial_segments = 8
	_bit(to, c, _shine, Vector3(0, high * 0.5 + 6.0, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The loot appears once the town itself is there.
func _build() -> void:
	_built = true
	_paint()
	var s: Campaign.Site = job.to
	var put := func(n: Node3D, at: Vector3) -> void:
		add_child(n)
		things.append([n, at, false])
	var tall := _top(s)
	match String(job.loot):
		"plane":
			var n: Node3D = (load("res://assets/ship/ship.glb") as PackedScene).instantiate()
			Hangar.dress(n, job.plane)
			for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
				m.material_override = _shine if String(m.name).contains("Tip") or String(m.name).contains("Glow") else _dark
			_beam(n, 90.0)
			put.call(n, Vector3(0, 1.0, -s.run * 0.5 + 45.0))
		"gold":
			var spots := [Vector3(0, 0, -s.run * 0.5 + 40.0), Vector3(0, 0, s.run * 0.5 - 40.0), tall]
			for at: Vector3 in spots:
				var n := crate()
				_beam(n, 70.0)
				put.call(n, at)
		"crown":
			var n := crown()
			_beam(n, 160.0)
			put.call(n, tall + Vector3(0, 4.0, 0))
		"plans":
			var n := plans()
			_beam(n, 260.0)
			put.call(n, tall + Vector3(0, 4.0, 0))


## The highest roof in town.
static func _top(s: Campaign.Site) -> Vector3:
	var best := Vector3(0, 0, 0)
	for o: Array in s.solids: if float(o[3]) > best.y and float(o[5]) < 0.0: best = Vector3(o[0], o[3], o[1])
	return best


func _at(i: int) -> Vector3:
	var s: Campaign.Site = job.to
	return player.campaign.place(s) + (player.frame.basis() * player.campaign._axes(s)) * (things[i][1] as Vector3)


func _safe_car() -> Vector3:
	return train.at[Railway.CARS - 1]


func hidden_below() -> float:
	var h := LOW
	if player.sun_height < 0.0: h += 70.0
	if player.weather: h += 200.0 * player.weather.murk
	return h


## The shop of the town you are robbing stays shut.
func shut(s: Campaign.Site) -> bool:
	return stage == SNEAK and job.has("to") and s == job.to


func heavy() -> bool:
	return job.loot != "plane" and (stage == AWAY or got > 0)


func mark() -> Dictionary:
	if stage == AWAY: return {"at": player.campaign.place(job.from) + Vector3(0, 60, 0), "name": "Deliver to %s" % (job.from as Campaign.Site).title}
	if train:
		if _safe_car().y > -1e5: return {"at": _safe_car() + Vector3(0, 8, 0), "name": "The safe"}
		return {"at": player.rail.point(train.link, clampi(int(train.u / train.link.step), 0, train.link.dirs.size() - 1)), "name": "The gold train"}
	var best := 1e12
	var out := {"at": player.campaign.place(job.to) + Vector3(0, 60, 0), "name": (job.to as Campaign.Site).title}
	for i in things.size():
		if things[i][2]: continue
		var far := _at(i).distance_to(player.war.me())
		if far < best:
			best = far
			out = {"at": _at(i) + Vector3(0, 6, 0), "name": {"plane": "Stop beside it", "gold": "Crate %d of 3" % (got + 1), "crown": "The crown", "plans": "The plans"}[job.loot]}
	return out


func line() -> String:
	var t := String(job.name)
	if stage == AWAY and job.has("story"): return t + "      Land at  %s  for Sunny,  or at  %s  for General Brakk" % [job.story.sunny.title, job.story.brakk.title]
	if stage == AWAY: return t + "      " + ("Lose the police, or outrun them.  Land at %s" % (job.from as Campaign.Site).title if player.law.wanted else "Land at %s" % (job.from as Campaign.Site).title)
	if train: return t + ("      Stay close  %d%%" % int(hooked / HOOK * 100.0) if hooked > 0.0 else "")
	if alarm: return t + "      The alarm is on.  Take it and run"
	if player.campaign.place(job.to).distance_to(player.war.me()) > EYES * 1.6: return t
	return t + ("      They see you!  Get below %d m" % int(hidden_below()) if seen > 0.02 else "      Unseen.  Stay below %d m" % int(hidden_below()))


func _sound_alarm() -> void:
	if alarm: return
	alarm = true
	player.law.alarm(player, int(KINDS[job.loot].stars))
	player.war.fx.heard.append(["alarm", player.war.me() + Vector3(0, -60, -40), 1.6])
	_log.append([player.war.clock, func() -> void:
		alarm = false
		seen = 0.0])


func _take(i: int) -> void:
	things[i][2] = true
	(things[i][0] as Node3D).visible = false
	got += 1
	player.sound.chime(3 + got)
	_log.append([player.war.clock, func() -> void:
		things[i][2] = false
		(things[i][0] as Node3D).visible = true
		got -= 1
		player.take_gear()])
	player.take_gear()


func _go() -> void:
	stage = AWAY
	var clean := not alarm
	if clean: player.earn(UNSEEN, "Nobody saw you coming")
	_log.append([player.war.clock, func() -> void:
		stage = SNEAK
		if clean: Galaxy.salvage = maxi(Galaxy.salvage - UNSEEN, 0)
		if job.loot == "plane": Galaxy.look.plane = _was_plane
		player.take_gear()])
	_sound_alarm()
	if job.loot == "plane":
		Galaxy.look.plane = job.plane
		player.campaign.say("You are in the %s.   Bring it in, and its drawings are yours" % Hangar.title(job.plane), 7.0)
	else: player.campaign.say("Got it.   Now get out of here!", 6.0)
	player.take_gear()


## Returns "done" when it is delivered.
func update(dt: float) -> String:
	while not _log.is_empty() and float(_log[-1][0]) > player.war.clock + 0.001:
		((_log.pop_back() as Array)[1] as Callable).call()
	var f := player.flight
	var me := player.war.me()
	if not _built and job.has("to") and (job.to as Campaign.Site).node: _build()
	for i in things.size():
		var n: Node3D = things[i][0]
		n.position = _at(i)
		n.basis = player.frame.basis() * player.campaign._axes(job.to)
		if job.loot in ["crown", "plans"]: n.rotate_object_local(Vector3.UP, player.war.clock * 0.7)
	if f.mode == Flight.Mode.WRECKED or player.rewinding > 0.0: return ""
	if stage == SNEAK:
		if train: _rob_train(dt, me)
		else: _rob_town(dt, me)
	_carry(dt)
	if stage == AWAY and f.mode == Flight.Mode.LANDED and f.vel.length() < 14.0 and player.campaign.place(job.from).distance_to(me) < (job.from as Campaign.Site).pad * 1.3: return "done"
	return ""


func _rob_town(dt: float, me: Vector3) -> void:
	var f := player.flight
	var far := player.campaign.place(job.to).distance_to(me)
	if not alarm and far < EYES:
		var high := f.altitude - maxf(f.ground, 0.0)
		var briefed := player.story == null or player.story.now.is_empty() and player.story.queue.is_empty() # nobody sees you while you are still being told what to do
		seen = clampf(seen + (dt / 2.6 if high > hidden_below() and briefed else -dt / 4.0), 0.0, 1.0)
		if seen >= 1.0:
			player.campaign.say("They have seen you.  The alarm is on, but the loot is still there", 5.0)
			_sound_alarm()
	for i in things.size():
		if things[i][2]: continue
		var d := _at(i) - me
		if job.loot == "plane":
			if f.mode == Flight.Mode.LANDED and f.vel.length() < 6.0 and d.length() < 55.0:
				_take(i)
				_go()
				return
		elif d.length() < (48.0 if job.loot in ["crown", "plans"] else 34.0):
			_take(i)
			if got == things.size():
				_go()
				return
			_sound_alarm()


func _rob_train(dt: float, me: Vector3) -> void:
	var car := _safe_car()
	if car.y < -1e5: return
	if car.distance_to(me) < 60.0:
		hooked += dt * (3.0 if train.dead >= 0.0 else 1.0) # off the rails it lies still
		if hooked >= HOOK:
			got = 1
			_log.append([player.war.clock, func() -> void:
				got = 0
				hooked = 0.0])
			_go()


## The loot swings under the plane on a rope.
func _carry(dt: float) -> void:
	var on := heavy() and player.flight.mode == Flight.Mode.FLY
	if _hang == null:
		if not on: return
		_paint()
		_hang = Node3D.new()
		var rope := CylinderMesh.new()
		rope.top_radius = 0.05
		rope.bottom_radius = 0.05
		rope.height = 7.0
		_bit(_hang, rope, _rope, Vector3(0, -3.5, 0))
		var what := crown() if job.loot == "crown" else (plans() if job.loot == "plans" else crate(0.6))
		what.scale = Vector3.ONE * (0.45 if job.loot in ["crown", "plans"] else 1.0)
		what.position.y = -8.4
		_hang.add_child(what)
		add_child(_hang)
	_hang.visible = on
	if not on: return
	var pull := (_vel - player.flight.vel) / maxf(dt, 0.001) if _vel != Vector3.ZERO else Vector3.ZERO
	_vel = player.flight.vel
	var want := (Vector3.DOWN * 9.8 + pull.limit_length(30.0) - player.flight.vel * 0.07).normalized()
	_swing = _swing.lerp(want, 1.0 - exp(-3.0 * dt)) if _swing != Vector3.ZERO else want
	_hang.transform = Transform3D(Basis(Quaternion(Vector3.DOWN, _swing.normalized())), player.war.me() + player.flight.basis * Vector3(0, -0.5, 0.5))


func finish() -> void:
	if job.loot != "plane": return
	Galaxy.look.plane = _was_plane # they keep it, and you keep the drawings
	Galaxy.learn({"plane": job.plane, "cost": 450 + 250 * Galaxy.plans.filter(func(x: Dictionary) -> bool: return x.has("plane")).size()})
	player.take_gear()
	player.campaign.say("You have the drawings of the %s:  %s.   Buy your own at a great market, on the shelf  Your plane.   Your upgrades fit it" % [Hangar.title(job.plane), String(Hangar.PLANES[job.plane].say).to_lower()], 14.0)


## Given up or gone wrong: the loot goes back.
func leave(kept: bool) -> void:
	if player.campaign.quiet == job.get("to"): player.campaign.quiet = null
	if not kept and job.loot == "plane" and stage == AWAY: Galaxy.look.plane = _was_plane
	stage = SNEAK
	got = 0
	queue_free()
