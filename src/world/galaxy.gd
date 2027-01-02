class_name Galaxy
extends RefCounted
## All the worlds, made from numbers, and what you have done on them. Saved to a small file.
## Test runs never read or write the save (see keep).

class Star:
	var number := 0
	var seed_ := 7
	var title := ""
	var at := Vector2.ZERO # on the map, seen from above
	var pos := Vector3.ZERO # where it really is
	var radius := 100000.0
	var clue := ""
	var kind := "green"
	var air := Vector3.ONE # how strongly the air scatters red, green, and blue
	var flora := Vector3.ONE
	## The same tint as real pigment, not paint.
	func soft_flora() -> Vector3:
		return flora.lerp(Vector3.ONE * (flora.x * 0.3 + flora.y * 0.6 + flora.z * 0.1), 0.42)
	var rock := Vector3.ONE
	var clouds := 0.47
	var sea := Vector3(0.24, 0.036, 0.013) # what the water swallows
	var sea_bias := 0.04
	var sea_deep := 2.0 # how far the sea floor drops away, see terrain_gen.glsl
	var twin := Color.BLACK # the light of a second sun
	var twin_turn := 0.0 # how far from the first it stands, in degrees
	var peaks := 1.0
	var hour := 16.0
	var hostile := false
	var boss := false
	var hollow := false
	var serpent := false
	var gates := false
	var warden := false
	var storm := false
	var city := 0 # how many of its towns are great cities
	var odd := "" # something strange to find: hulk or orb
	var links: Array[int] = []

static var FILE := "user://galaxy.json" # tests point this somewhere else
const COUNT := 28
const TWINS := {2: ["ff7a3c", 150.0], 6: ["8fb8ff", 34.0], 9: ["ff4a30", 140.0], 12: ["ffc060", 42.0], 16: ["7fd0ff", 155.0], 20: ["ff5a78", 38.0], 23: ["ffa050", 145.0]} # worlds with a second sun: its light, and how far from the first it stands
const SECRET := 28 # one more world, that no map shows until you hold enough keys
const KEYS := 5
static var stars: Array[Star] = []
static var pilot := "" # what you are called
static var here := 0
static var home_star := -1 # your own place, while you visit a friend's world
static var keep := false # true only when a person is playing
static var hold := false # the main screen is showing: nothing is written
static var pretend := false # for tests: act as if there were a save
static var done := {} # star number -> "friend" or "won"
static var taken := {} # star number -> {site title: "friend" or "won"}
static var weapons: Array = [Gear.FIRST]
static var using := 0
const SLOTS := 3 # weapons you can fly with; the others wait in every town
static var carried: Array = [0] # which of your weapons are with you
static var abilities: Array = []
static var wing: Array = [] # [{name, kills, role, skill}], pilots who fly with you
const MOST_WING := 6
static var salvage := 0 # Galactic Credits. The name is from when it was scrap, and saved games know it by this one
static var played := 0.0 # seconds of flying: shops change with it
static var goods: Array = [] # illegal ones, see goods.gd
static var plans: Array = [] # blueprints: [{"gear" or "plane" or "ability", "cost"}]. Great markets sell these
static var egg := 0.0 # when it was bought
static var upgrades := {} # armour, engine, loader -> how many
static var parts: Array = [] # rare parts, see style.gd
static var paints: Array = [] # worlds whose paint you own
static var glows: Array = [] # engine colours you own
static var look := {"paint": -1, "glow": -1} # what you wear; -1 is as built
static var jobs_done := 0
static var planes: Array = [] # prototypes you have stolen, see hangar.gd
static var razed := {} # star -> {outpost: the day you destroyed it}
static var bought := {} # which offers a town has already sold you


static func make() -> void:
	if not stars.is_empty(): return
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for i in COUNT:
		var s := Star.new()
		s.number = i
		s.seed_ = 7 if i == 0 else 100 + i * 37
		for go in 60: # spread out, wide galaxy
			s.at = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.55, 0.55)) if i > 0 else Vector2(-0.82, 0.30)
			if stars.all(func(o: Star) -> bool: return o.at.distance_to(s.at) > 0.19): break
		s.title = "Earth" if i == 0 else Campaign.make_name(rng)
		_look(s, rng)
		stars.append(s)
	for s in stars: # everything has its place, see routes.gd
		s.pos = Routes.place(s.number)
		s.at = Vector2(s.pos.x, s.pos.z)
		var fierce := s.number in Routes.UNFRIENDLY
		if s.hostile != fierce: s.clue = s.clue.replace(", armed and unfriendly", ", quiet on the radio") if s.hostile else s.clue.replace(", quiet on the radio", ", armed and unfriendly")
		s.hostile = fierce
	for l: Array in Routes.LANES: _link(stars[l[0]], stars[l[1]])
	stars[13].boss = true
	stars[13].clue += ", and something enormous in the sky"
	# hollow moons: one within reach of home, and a few more
	for s: Star in [stars[2]] + stars.filter(func(x: Star) -> bool: return x.number % 6 == 2 and x.number > 0 and not x.boss):
		if s.hollow: continue
		s.hollow = true
		s.clue += ", a small moon with a hole in it"
	# leviathans: the ocean world, and two others far apart
	for s: Star in stars.filter(func(x: Star) -> bool: return x.number > 0 and not x.boss and (x.kind == "ocean" or x.number in [9, 21])):
		s.serpent = true
		s.clue += ", something moving under the waves"
	# old gates: at home, and on six more worlds. Each course flown gives a key.
	for i: int in [0, 3, 6, 10, 15, 19, 24]:
		stars[i].gates = true
		stars[i].clue += ", old gates hanging in the air"
	stars[11].odd = "hulk"
	stars[11].clue += ", a dead ship hanging in the sky"
	stars[17].odd = "orb"
	stars[17].hour = 17.7
	stars[17].clue += ", a black sphere that hums"
	for i: int in [4, 12, 22]: # 4 is the leviathan's ocean
		stars[i].storm = true
		stars[i].clouds = 0.74
		stars[i].clue += ", storms that never end"
	# great cities: a downtown here and there on the way in, and near the core whole worlds of them
	for i: int in [18, 3, 14, 23, 27, 9, 11]:
		stars[i].city = 3 if i in [27, 23, 11] else 1
		stars[i].clue += ", a world of glass towers" if stars[i].city > 1 else ", a city that never sleeps"
	for i in range(1, COUNT):
		if i in [7, 25]: continue
		if i in Culture.CLOUD: stars[i].clue += ", a town in the clouds"
		if i in Culture.SUNKEN: stars[i].clue += ", lights under the sea"
		if i in Culture.PEAK: stars[i].clue += ", big guns on a mountain"
		if i in Culture.CAVE: stars[i].clue += ", a mountain with lights inside"
		if i in Culture.TURTLE: stars[i].clue += ", an island that is never where the charts say"
	for i in range(1, COUNT):
		if Orbit.FOES.has(i): stars[i].clue += ", %s in orbit" % Orbit.FOES[i][1]
		if i in Orbit.HARBOURS: stars[i].clue += ", a harbour above the clouds"
	for s: Star in stars: # some seas are shallow, some go down for kilometres
		s.sea_deep = [1.5, 4.0, 0.4, 7.0, 2.5, 5.0, 1.0, 9.0][s.number % 8] * clampf(s.radius / 20000.0, 0.25, 1.0)
		if s.number in Culture.SUNKEN: s.sea_deep = maxf(s.sea_deep, 4.0 + s.number % 4 * 1.7) # cities down there lie deep
		if TWINS.has(s.number):
			s.twin = Color(String(TWINS[s.number][0]))
			s.twin_turn = TWINS[s.number][1]
			s.clue += ", two suns" + (" and hardly any night" if s.twin_turn > 90.0 else "")
	stars[18].hour = 17.7
	stars[27].hour = 6.6
	# two worlds so small you can lap them in a minute or two
	var plain := stars.filter(func(s: Star) -> bool: return s.number > 0 and not (s.boss or s.number == 1 or s.number % 6 == 5 and s.radius > 23000.0 or s.hollow or s.serpent or s.gates or s.storm or s.city > 0 or s.odd != ""))
	plain.sort_custom(func(a: Star, b: Star) -> bool: return a.radius < b.radius or (a.radius == b.radius and a.number < b.number))
	for s: Star in plain.slice(0, 2):
		s.radius = 3000.0
		s.clouds = 0.0
		s.sea_bias = 0.12
		s.peaks = 1.3
		s.clue = s.clue.replace(", a small moon", "") + ", an asteroid barely bigger than its towns"
	for x: Array in [[15, 8000.0], [19, 9000.0], [8, 12000.0], [24, 16000.0]]: # and a few more small ones
		stars[x[0]].radius = x[1]
		stars[x[0]].clue += ", a small planet"
	var all := stars[Metro.STAR] # one of the smallest is a single city
	all.sea_bias = 0.3
	all.hour = 17.3
	all.kind = "pale"
	all.air = Vector3(0.75, 0.80, 1.0)
	all.clouds = 0.0
	all.clue = "One city, all the way round.  You can lap it in a minute" + (", armed and unfriendly" if all.hostile else "")
	stars.append(_secret())
	unveil()


## The world the gates were built to hide.
static func _secret() -> Star:
	var s := Star.new()
	s.number = SECRET
	s.seed_ = 4242
	s.title = "The Quiet"
	s.kind = "quiet"
	s.radius = 40000.0
	s.hostile = true
	s.warden = true
	s.hour = 17.2
	s.clouds = 0.34
	s.peaks = 1.6
	s.air = Vector3(1.05, 0.62, 0.72)
	s.flora = Vector3(0.75, 0.72, 0.95)
	s.rock = Vector3(0.55, 0.52, 0.60)
	s.sea = Vector3(0.30, 0.11, 0.05)
	s.clue = "No radio, no towns, no birds.  Something here is awake"
	s.pos = Vector3(-1.02, 0.34, 0.20) # high above the plane of the galaxy, where nobody looks
	s.at = Vector2(s.pos.x, s.pos.z)
	return s


static func keys() -> int:
	return taken.values().filter(func(t: Dictionary) -> bool: return t.has("Gates")).size()


static func unveiled() -> bool:
	return SECRET in stars[0].links


## With enough keys the last world appears, one jump from home. True when it has just appeared.
static func unveil() -> bool:
	if keys() < KEYS or unveiled(): return false
	_link(stars[0], stars[SECRET])
	return true


static func _link(a: Star, b: Star) -> void:
	if not b.number in a.links: a.links.append(b.number)
	if not a.number in b.links: b.links.append(a.number)


static func reach(from: int) -> Array[int]:
	var seen: Array[int] = [from]
	var i := 0
	while i < seen.size():
		for n in stars[seen[i]].links:
			if not n in seen: seen.append(n)
		i += 1
	return seen


## How many lanes away a world is from where you are, by way of worlds that are open to you.
static func hops(to: int) -> int:
	var ring: Array = [here]
	var seen := {here: true}
	for n in 40:
		if to in ring: return n
		var next := []
		for a: int in ring:
			if a != here and not Routes.is_open(a): continue
			for b: int in stars[a].links:
				if not seen.has(b):
					seen[b] = true
					next.append(b)
		ring = next
	return 99


## How many lanes one jump can cross.
static func jump_range() -> int:
	return 2 + mini(int(upgrades.get("jump", 0)), 2)


static func _look(s: Star, rng: RandomNumberGenerator) -> void:
	if s.number == 0:
		s.radius = 40000.0
		s.clue = "Green hills and warm seas"
		return
	s.kind = ["green", "amber", "teal", "violet", "pale", "ember", "ocean"][rng.randi() % 7]
	s.radius = [10000.0, 24000.0, 32000.0, 40000.0, 40000.0][rng.randi() % 5]
	s.clouds = rng.randf_range(0.30, 0.60)
	s.hour = clampf(rng.randf_range(7.5, 17.4), 8.2, 16.7) # low sun is beautiful, no sun is only dark
	s.peaks = rng.randf_range(0.7, 1.5)
	s.hostile = rng.randf() < 0.4
	var words := ""
	match s.kind:
		"green":
			s.flora = Vector3(rng.randf_range(0.7, 1.2), 1.0, rng.randf_range(0.6, 1.1))
			words = "Forests and clear water"
		"amber": # dusty: the sky turns gold and the sunsets blue
			s.air = Vector3(2.1, 0.80, 0.26)
			s.flora = Vector3(1.7, 0.95, 0.42)
			s.rock = Vector3(1.35, 0.9, 0.62)
			s.sea_bias = -0.12
			s.clouds *= 0.7
			words = "Dry gold plains under a dusty sky"
		"teal":
			s.air = Vector3(0.40, 1.05, 0.72)
			s.flora = Vector3(0.45, 1.1, 1.35)
			s.sea = Vector3(0.28, 0.026, 0.034)
			words = "Blue-green jungle, thick air"
		"violet":
			s.air = Vector3(1.55, 0.55, 0.85)
			s.flora = Vector3(1.55, 0.55, 1.5)
			s.rock = Vector3(1.0, 0.86, 1.12)
			s.sea = Vector3(0.10, 0.075, 0.020)
			words = "Violet meadows, pink haze"
		"pale":
			s.air = Vector3(0.45, 0.45, 0.45)
			s.flora = Vector3(1.15, 1.12, 1.0)
			s.rock = Vector3(1.1, 1.1, 1.12)
			s.clouds *= 0.6
			words = "Thin air, bright rock, hard shadows"
		"ember":
			s.air = Vector3(2.4, 0.55, 0.20)
			s.flora = Vector3(1.9, 0.42, 0.22)
			s.rock = Vector3(1.0, 0.62, 0.5)
			s.sea = Vector3(0.06, 0.10, 0.16)
			words = "Red forests, a burning sky"
		"ocean":
			s.sea_bias = -0.34
			s.sea = Vector3(0.22, 0.026, 0.010)
			s.clouds = rng.randf_range(0.45, 0.62)
			words = "Almost all ocean, scattered islands"
	s.clue = words + (", a small moon" if s.radius < 20000.0 else "") + (", armed and unfriendly" if s.hostile else ", quiet on the radio")


static func start() -> void:
	make()
	keep = true
	if not FileAccess.file_exists(FILE): return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	if not d is Dictionary: return
	pilot = String(d.get("pilot", ""))
	here = clampi(int(d.get("here", 0)), 0, stars.size() - 1)
	done = _numbers(d.get("done", {}))
	taken = _numbers(d.get("taken", {}))
	weapons = d.get("weapons", [])
	if weapons.is_empty(): weapons = [Gear.FIRST]
	using = clampi(int(d.get("using", 0)), 0, weapons.size() - 1)
	if d.has("carried"): carried = (d.carried as Array).map(func(x: Variant) -> int: return int(x))
	else: # an older save: the one in your hands and the two newest
		carried = [using]
		for i in range(weapons.size() - 1, -1, -1):
			if carried.size() < SLOTS and not i in carried: carried.append(i)
	hands()
	abilities = d.get("abilities", [])
	wing = d.get("wing", []).filter(func(x: Dictionary) -> bool: return not x.has("lost"))
	salvage = int(d.get("salvage", 0))
	played = float(d.get("played", 0.0))
	goods = d.get("goods", [])
	plans = d.get("plans", [])
	egg = float(d.get("egg", 0.0))
	Thieves.purse = d.get("purse", {})
	upgrades = d.get("upgrades", {})
	bought = d.get("bought", {})
	if "mender" in abilities: # it was one ability once, and is an upgrade with levels now
		abilities.erase("mender")
		upgrades.mender = maxi(int(upgrades.get("mender", 0)), 1)
	plans = plans.filter(func(x: Dictionary) -> bool: return not x.has("ability") or Gear.ABILITIES.has(x.ability))
	parts = d.get("parts", [])
	paints = (d.get("paints", []) as Array).map(func(x: Variant) -> int: return int(x))
	glows = (d.get("glows", []) as Array).map(func(x: Variant) -> int: return int(x))
	look = d.get("look", {"paint": -1, "glow": -1})
	jobs_done = int(d.get("jobs_done", 0))
	scars = d.get("scars", {})
	planes = d.get("planes", [])
	Rival.tale = d.get("rival", {})
	Story.tale = d.get("story", {})
	Missions.tale = d.get("missions", {})
	Routes.opened = (d.get("opened", []) as Array).map(func(x: Variant) -> int: return int(x))
	if not Hangar.now() in planes: look.plane = "" # it was never delivered
	for k in d.get("razed", {}): razed[int(k)] = _numbers(d.razed[k])
	Powers.load_from(d.get("powers", {}))
	unveil()


static func _numbers(d: Dictionary) -> Dictionary: # JSON turns the star numbers into text
	var o := {}
	for k in d: o[int(k)] = d[k]
	return o


static func saved() -> bool:
	return pretend or keep and FileAccess.file_exists(FILE)


## Your name, or what people call somebody who never gave one.
static func called() -> String:
	return pilot if pilot != "" else "Pilot"


## What somebody says, with your name in it.
static func named(t: String) -> String:
	return t.replace("{name}", called())


## Back to the very beginning. Call save() to write it down.
static func reset() -> void:
	pilot = ""
	here = 0
	home_star = -1
	done = {}
	scars = {}
	taken = {}
	weapons = [Gear.FIRST]
	using = 0
	carried = [0]
	abilities = []
	wing = []
	salvage = 0
	played = 0.0
	goods = []
	plans = []
	egg = 0.0
	Thieves.purse = {}
	upgrades = {}
	parts = []
	paints = []
	glows = []
	look = {"paint": -1, "glow": -1}
	jobs_done = 0
	planes = []
	razed = {}
	bought = {}
	pretend = false
	Rival.tale = {}
	Story.tale = {}
	Missions.tale = {}
	Routes.opened = []
	Routes.news = []
	Powers.clear()
	stars.clear() # the hidden world goes back into hiding
	make()


static func save() -> void:
	if not keep or hold: return
	# write beside it first, so a crash can never leave half a save
	var f := FileAccess.open(FILE + ".new", FileAccess.WRITE)
	if f == null: return
	f.store_string(JSON.stringify({"pilot": pilot, "here": home_star if home_star >= 0 else here, "done": done, "taken": taken, "weapons": weapons, "using": using, "carried": hands(), "abilities": abilities, "wing": wing, "salvage": salvage, "played": played, "goods": goods, "plans": plans, "egg": egg, "purse": Thieves.purse, "upgrades": upgrades, "bought": bought, "parts": parts, "paints": paints, "glows": glows, "look": look, "razed": razed, "scars": scars, "jobs_done": jobs_done, "planes": planes, "rival": Rival.tale, "story": Story.tale, "missions": Missions.tale, "opened": Routes.opened, "powers": Powers.save()}))
	f.close()
	DirAccess.rename_absolute(FILE + ".new", FILE)


static func now() -> Star:
	make()
	return stars[here]


static func won_site(title: String, friendly: bool) -> void:
	taken.get_or_add(here, {})[title] = "friend" if friendly else "won"
	save()


static var loaded := -1 # the world that is really around you: during a jump `here` is already the next one

static func _scar_key(called: String) -> String:
	return "%d %s" % [loaded if loaded >= 0 else here, called]


static var scars := {} # what you did to great ships before you left: "world name" -> how whole each part still is

## Writes down how whole each part of something great is, so that it is the same when you come back.
static func scar(called: String, parts_: Array) -> void:
	var list := parts_.map(func(u: Variant) -> float: return clampf(float(u.hp) / float(u.spec.hp), 0.0, 1.0) if is_instance_valid(u) and u.alive and u.falling < 0.0 else 0.0)
	if list.all(func(x: float) -> bool: return x >= 0.999):
		heal(called)
		return
	scars[_scar_key(called)] = list


## Puts the damage back. Returns true if there was any.
static func reopen(called: String, parts_: Array, clock: float) -> bool:
	var list: Array = scars.get(_scar_key(called), [])
	if list.size() != parts_.size(): return false
	for i in list.size():
		if parts_[i].kind == "core" and float(list[i]) <= 0.0 or list.all(func(x: float) -> bool: return x <= 0.0): # that one is sunk: this is another ship
			heal(called)
			return false
	for i in list.size():
		var u: Unit = parts_[i]
		u.hp = float(u.spec.hp) * float(list[i])
		if float(list[i]) <= 0.0:
			u.alive = false
			u.visible = false
			u.died = clock - 0.001
	return true


static func scar_of(called: String) -> Array:
	return (scars.get(_scar_key(called), []) as Array).duplicate()


static func set_scar(called: String, list: Array) -> void:
	if list.is_empty(): heal(called)
	else: scars[_scar_key(called)] = list


static func heal(called: String) -> void:
	scars.erase(_scar_key(called))


## You found out how something is made. Great markets can build it for you now. Returns its name.
static func learn(p: Dictionary) -> String:
	var called := String(p.gear.name) if p.has("gear") else Hangar.title(p.plane) if p.has("plane") else String(Gear.ABILITIES[p.ability].name)
	if not knows(p): plans.append(p)
	save()
	return called


static func knows(p: Dictionary) -> bool:
	return plans.any(func(x: Dictionary) -> bool: return x.has("gear") and p.has("gear") and x.gear.name == p.gear.name or x.has("plane") and x.plane == p.get("plane") or x.has("ability") and x.ability == p.get("ability"))


## The weapons you fly with, always with the one you are using among them.
static func hands() -> Array:
	using = clampi(using, 0, weapons.size() - 1)
	carried = carried.filter(func(i: int) -> bool: return i >= 0 and i < weapons.size())
	if not using in carried:
		if carried.size() < SLOTS: carried.append(using)
		else: carried[0] = using
	return carried


## A weapon is yours. It comes along if there is room; otherwise it waits in town.
static func gain(g: Dictionary) -> void:
	hands()
	weapons.append(g)
	if carried.size() < SLOTS: carried.append(weapons.size() - 1)


## What to say about the weapon you got last.
static func where_is_it() -> String:
	return "(E to switch)" if weapons.size() - 1 in hands() else "(it waits for you in any town)"


## Leaves weapon i in town. Not the last one.
static func stow(i: int) -> bool:
	if hands().size() < 2: return false
	carried.erase(i)
	if using == i: using = carried[0]
	return true


## Take weapon i in hand. With no room it takes the place of the one you are using, whose name comes back.
static func fit(i: int) -> String:
	var out := ""
	if not i in hands():
		if carried.size() < SLOTS: carried.append(i)
		else:
			out = String(weapons[using].name)
			carried[carried.find(using)] = i
	using = i
	return out


## Gives a weapon back, and puts the one it replaced in its place.
static func lose(g: Dictionary, before: Dictionary) -> void:
	var at := -1
	for i in weapons.size():
		if is_same(weapons[i], g): at = i
	if at < 0 or weapons.size() < 2: return
	hands()
	var held := using == at
	weapons.remove_at(at)
	carried = carried.map(func(i: int) -> int: return -1 if i == at else (i - 1 if i > at else i))
	if using > at: using -= 1
	for i in weapons.size():
		if is_same(weapons[i], before):
			if -1 in carried and not i in carried: carried[carried.find(-1)] = i
			if held: using = i
	hands()


static func found_odd(what: String) -> String:
	taken.get_or_add(here, {})["Odd"] = "friend"
	return learn({"gear": Gear.FOUND[what].duplicate(), "cost": 340})


## Every stronghold here is settled. True the first time. From now on this world sells to you for less.
static func won_world(friendly: bool) -> bool:
	if done.has(here): return false
	done[here] = "friend" if friendly else "won"
	if here == SECRET: learn({"ability": "bend", "cost": 600})
	save()
	return true


## A pilot joins you: with your first friends, and then with every world you befriend.
static func new_pilot(job := "", good := 0) -> String:
	if wing.size() >= MOST_WING: return ""
	if job == "": job = "bomber" if wing.size() % 2 else "fighter"
	var rng := RandomNumberGenerator.new()
	rng.seed = here * 91 + wing.size() * 17 + 3
	var called := Campaign.make_name(rng)
	while wing.any(func(w: Dictionary) -> bool: return w.name == called): called = Campaign.make_name(rng)
	wing.append({"name": called, "kills": 0, "role": job, "skill": good})
	save()
	return called


const SKILLS := ["", "seasoned ", "master "]

static func role(i: int) -> String: # pilots from before there were two kinds are dogfighters
	return String(wing[i].get("role", "fighter"))


static func skill(i: int) -> int:
	return int(wing[i].get("skill", 0))


static func trade(i: int) -> String:
	return (SKILLS[skill(i)] + ({"bomber": "bomber", "copter": "helicopter"}.get(role(i), "dogfighter"))).capitalize().replace(" B", " b").replace(" D", " d").replace(" H", " h")


## The one who would make room for somebody better.
static func weakest() -> int:
	var best := 0
	for i in wing.size(): if wing[i].has("lost"): return i
	for i in wing.size(): if skill(i) * 10 + rank(i) < skill(best) * 10 + rank(best): best = i
	return best


## Every four kills make a wingman better, five times over.
static func rank(i: int) -> int:
	return clampi(int(wing[i].kills) / 4, 0, 5)


static func has(a: String) -> bool:
	return a in abilities
