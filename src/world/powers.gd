class_name Powers
extends RefCounted
## Three powers share the galaxy and fight over it, whether you are there or not. You are a hired gun: who you help is up to you.

const ALL := [
	{"name": "The Concord", "short": "Concord", "color": "3fa9ff", "paint": "46566b"},
	{"name": "The Iron Pact", "short": "Pact", "color": "ff5a2a", "paint": "4a2b22"},
	{"name": "The Free Sails", "short": "Sails", "color": "c77dff", "paint": "57506b"}]
const WARS := 3 # how many go on at once
const DAYS := {"front": 5, "sneak": 3} # how long each lasts without you
const WORK := 2.0 # from here on they hire you to bomb for them
const TRUST := 3.0 # from here on their other worlds are friendly, and at minus this much hostile

static var owners := {} # star -> power, only where it changed hands
static var regard: Array = [0.0, 0.0, 0.0]
static var wars: Array = [] # [{star, by, kind, left}]
static var aces: Array = [{}, {}, {}] # each power's best pilot: {name, downed, kills}
static var wins: Array = [0, 0, 0]
static var day := 0
static var deals := {} # star -> {kind, until}: a reason to go there
static var flagship := -1 # the world a dreadnought is bombarding
static var flag_until := 0
static var flag_kinds: Array = [] # which great ships they are, see war/giant.gd
static var pressed := {} # star -> [power, how many of its cities you bombed for them]
static var ruins := {} # star -> {title: {houses, until}}: cities you bombed, until they are built up again
static var news: Array = [] # to be read out over the radio
static var _first := {}


static func clear() -> void:
	owners = {}
	regard = [0.0, 0.0, 0.0]
	wars = []
	aces = [{}, {}, {}]
	wins = [0, 0, 0]
	day = 0
	news = []
	deals = {}
	flagship = -1
	flag_until = 0
	flag_kinds = []
	pressed = {}
	ruins = {}


static func save() -> Dictionary:
	return {"owners": owners, "regard": regard, "wars": wars, "aces": aces, "wins": wins, "day": day, "deals": deals, "flagship": flagship, "flag_until": flag_until, "flag_kinds": flag_kinds, "pressed": pressed, "ruins": ruins}


static func load_from(d: Dictionary) -> void:
	clear()
	if d.is_empty(): return
	for k in d.get("owners", {}): owners[int(k)] = int(d.owners[k])
	regard = d.get("regard", regard)
	aces = d.get("aces", aces)
	wins = (d.get("wins", wins) as Array).map(func(x: Variant) -> int: return int(x))
	day = int(d.get("day", 0))
	flagship = int(d.get("flagship", -1))
	flag_until = int(d.get("flag_until", 0))
	flag_kinds = (d.get("flag_kinds", []) as Array).filter(func(x: Variant) -> bool: return Giant.ALL.has(x))
	if flagship >= 0 and flag_kinds.is_empty(): flag_kinds = ["ironclad"]
	for k in d.get("pressed", {}): pressed[int(k)] = [int(d.pressed[k][0]), int(d.pressed[k][1])]
	for k in d.get("ruins", {}): ruins[int(k)] = d.ruins[k]
	for k in d.get("deals", {}): deals[int(k)] = {"kind": String(d.deals[k].kind), "until": int(d.deals[k].until)}
	for w: Dictionary in d.get("wars", []): wars.append({"star": int(w.star), "by": int(w.by), "kind": String(w.kind), "left": int(w.left)})


static func color(p: int) -> Color:
	return Color(0.75, 0.78, 0.82) if p < 0 else Color(String(ALL[p].color))


static func title(p: int) -> String:
	return "Free world" if p < 0 else String(ALL[p].name)


## Whose world is this? Home and the world on no map belong to nobody.
static func owner(star: int) -> int:
	if star <= 0 or star >= Galaxy.COUNT: return -1
	if owners.has(star): return owners[star]
	if _first.is_empty():
		var seats := [Vector2(-0.30, -0.20), Vector2(-0.62, 0.42), Vector2(-0.80, -0.22)]
		for s in Galaxy.stars:
			var best := 0
			for i in 3: if s.at.distance_to(seats[i]) < s.at.distance_to(seats[best]): best = i
			_first[s.number] = best
	return _first[star]


static func war_at(star: int) -> Dictionary:
	for w: Dictionary in wars: if w.star == star: return w
	return {}


## Whose side is defending: the owner, or at Home the people themselves.
static func defenders(w: Dictionary) -> String:
	return "Earth" if int(w.star) == 0 else String(ALL[owner(w.star)].name)


static func ace(p: int) -> Dictionary:
	if (aces[p] as Dictionary).is_empty():
		var rng := RandomNumberGenerator.new()
		rng.seed = 5150 + p * 77
		aces[p] = {"name": Campaign.make_name(rng), "downed": 0, "kills": 0}
	return aces[p]


## Would the people of this world shoot at you?
static func hostile(s: Galaxy.Star) -> bool:
	var p := owner(s.number)
	if p < 0 or Galaxy.done.has(s.number) or not (Galaxy.taken.get(s.number, {}) as Dictionary).is_empty(): return s.hostile
	if float(regard[p]) >= TRUST: return false
	if float(regard[p]) <= -TRUST: return true
	return s.hostile


static func _open(star: int) -> Array: # powers that could attack here: neighbours, or without any, a fleet from far away
	var out := []
	for n: int in Galaxy.stars[star].links:
		var p := owner(n)
		if p >= 0 and p != owner(star) and not p in out: out.append(p)
	return out if not out.is_empty() else range(ALL.size()).filter(func(p: int) -> bool: return p != owner(star))


## A day passes: wars you stay away from are decided, and new ones start. `ambush`: one may begin right where you are.
static func tick(ambush := false) -> void:
	day += 1
	var rng := RandomNumberGenerator.new()
	rng.seed = day * 7919 + 13
	for w: Dictionary in wars.duplicate():
		if w.star == Galaxy.here: continue
		w.left -= 1
		if w.left > 0: continue
		var taken: bool = w.star != 0 and rng.randf() < 0.5
		finish(w, taken)
		news.append("%s  %s  %s" % [title(w.by), "has taken" if taken else "was thrown back at", Galaxy.stars[w.star].title])
	if ambush and war_at(Galaxy.here).is_empty() and rng.randf() < 0.25: _start(Galaxy.here, rng, "sneak")
	var near := wars.any(func(w: Dictionary) -> bool: return w.star in Galaxy.stars[Galaxy.here].links)
	for go in 60:
		if wars.size() >= WARS and near: break
		if wars.size() > WARS: break
		var pool: Array = Galaxy.stars[Galaxy.here].links if not near else range(Galaxy.COUNT)
		var pals := Galaxy.done.keys().filter(func(n: int) -> bool: return Galaxy.done[n] == "friend" and n > 0 and n < Galaxy.COUNT)
		if near and not pals.is_empty() and rng.randf() < 0.4: pool = pals # whoever is your friend has enemies
		var star: int = pool[rng.randi() % pool.size()]
		if star == Galaxy.here or star == 0 and Galaxy.done.size() < 2: continue
		if _start(star, rng) and not near: near = true
	_tempt(rng)
	Galaxy.save()


const DEALS := {"double": "Double pay", "sale": "Half prices"}
const FLAG_PAY := 250

## Reasons to travel: double pay, half prices, and now and then a dreadnought to hunt.
static func _tempt(rng: RandomNumberGenerator) -> void:
	for s: int in deals.keys(): if int(deals[s].until) <= day: deals.erase(s)
	var near := range(Galaxy.COUNT).filter(func(s: int) -> bool: return s != Galaxy.here and not deals.has(s) and Routes.is_open(s) and not Galaxy.stars[s].links.is_empty() and Galaxy.hops(s) <= 3)
	while deals.size() < 3 and not near.is_empty():
		var s: int = near.pop_at(rng.randi() % near.size())
		var kind: String = "double" if deals.size() % 2 == 0 else "sale"
		deals[s] = {"kind": kind, "until": day + rng.randi_range(4, 7)}
		if day > 1: news.append("%s at  %s,  %s" % [DEALS[kind], Galaxy.stars[s].title, _away(s)])
	if flagship >= 0 and day >= flag_until and flagship != Galaxy.here:
		flagship = -1
		flag_kinds = []
		flag_until = day + 2
	if flagship < 0 and day >= maxi(flag_until, 3):
		var big := near.filter(func(s: int) -> bool: return Galaxy.stars[s].radius > 20000.0 and not Galaxy.stars[s].boss and not Galaxy.stars[s].serpent and not Galaxy.stars[s].warden)
		if not big.is_empty():
			flagship = big[rng.randi() % big.size()]
			flag_until = day + 6
			var hard := Routes.ring(flagship)
			flag_kinds = [Giant.pick(day * 31 + flagship, hard)]
			if hard >= 3 and rng.randf() < 0.3: # rarely, and only far from home, they come together
				for i in rng.randi_range(1, 2): flag_kinds.append(Giant.pick(day * 31 + flagship + 7 * (i + 1), hard))
			news.append("%s over  %s,  %s.   %d credits for whoever sinks %s" % [flag_says() + (" is" if flag_kinds.size() == 1 else " are"), Galaxy.stars[flagship].title, _away(flagship), FLAG_PAY, "it" if flag_kinds.size() == 1 else "each of them"])


## "A Stormwing", or "3 great ships".
static func flag_says() -> String:
	if flag_kinds.size() > 1: return "%d great ships" % flag_kinds.size()
	var n := String(Giant.ALL[flag_kinds[0] if not flag_kinds.is_empty() else "ironclad"].name)
	return ("An " if n[0] in "AEIOU" else "A ") + n


## One of them is sunk. The world is free again once all of them are.
static func sunk(kind: String) -> void:
	if kind in flag_kinds: flag_kinds.erase(kind)
	else: flag_kinds.pop_back()
	if not flag_kinds.is_empty(): return
	flagship = -1
	flag_until = day + 3


# ------------------------------------------------------------------ how they like you

static func like(p: int, much: float) -> void:
	if p >= 0: regard[p] = clampf(float(regard[p]) + much, -6.0, 6.0)


## Whoever trusts you pays better.
static func fee(p: int) -> float:
	return 1.0 + 0.1 * maxf(float(regard[p]), 0.0) if p >= 0 else 1.0


## You bombed a city of this world for somebody. After the second one the world is theirs.
static func press(star: int, by: int, title_: String, houses: Array) -> bool:
	(ruins.get_or_add(star, {}) as Dictionary)[title_] = {"houses": houses, "until": day + 8}
	var n := 1 + (int(pressed[star][1]) if pressed.has(star) and int(pressed[star][0]) == by else 0)
	pressed[star] = [by, n]
	if n < PRESS: return false
	pressed.erase(star)
	owners[star] = by
	return true


const PRESS := 2


## Which houses of this town still lie in ruins.
static func ruined(star: int, title_: String) -> Array:
	var x: Dictionary = (ruins.get(star, {}) as Dictionary).get(title_, {})
	if x.is_empty(): return []
	if int(x.until) > day: return x.houses
	(ruins[star] as Dictionary).erase(title_)
	return []


static func _away(s: int) -> String:
	var n := Galaxy.hops(s)
	return "one jump away" if n == 1 else "%d jumps away" % n


## Is this on where you are now?
static func deal(kind: String) -> bool:
	return Galaxy.keep and deals.has(Galaxy.here) and deals[Galaxy.here].kind == kind


## On a world with double pay everything anybody pays you for counts twice.
static func double() -> int:
	return 2 if deal("double") else 1


static func pays(much: int) -> String:
	return "%d,  double" % (much * 2) if double() == 2 else str(much)


static func deal_at(star: int) -> String:
	var t := ""
	if star == flagship: t = "%s here:  %d credits for sinking %s" % [flag_says() + (" is" if flag_kinds.size() < 2 else " are"), FLAG_PAY, "it" if flag_kinds.size() < 2 else "each"]
	if deals.has(star): t += ("        " if t else "") + "%s for %d more jumps" % [DEALS[deals[star].kind], maxi(int(deals[star].until) - day, 1)]
	return t


## Things worth hearing about on the radio.
static func tips() -> Array:
	var out := []
	for w: Dictionary in wars:
		if w.star == Galaxy.here: continue
		out.append("There is fighting at  %s,  %s.   Press M twice for the stars" % [Galaxy.stars[w.star].title, _away(w.star)])
	for s: int in deals: if s != Galaxy.here: out.append("%s at  %s,  %s" % [DEALS[deals[s].kind], Galaxy.stars[s].title, _away(s)])
	if flagship >= 0 and flagship != Galaxy.here: out.append("%s still over  %s,  %s" % [flag_says() + (" is" if flag_kinds.size() < 2 else " are"), Galaxy.stars[flagship].title, _away(flagship)])
	return out


static func _start(star: int, rng: RandomNumberGenerator, kind := "") -> bool:
	if star >= Galaxy.COUNT or not Routes.is_open(star) or Galaxy.stars[star].radius < 5000.0 or not war_at(star).is_empty(): return false
	var who := _open(star)
	if who.is_empty(): return false
	var friend: bool = star == 0 or Galaxy.done.get(star, "") == "friend" or (Galaxy.taken.get(star, {}) as Dictionary).values().has("friend")
	if kind == "": kind = "sneak" if friend and rng.randf() < 0.6 else "front"
	var by: int = who[rng.randi() % who.size()]
	wars.append({"star": star, "by": by, "kind": kind, "left": DAYS[kind]})
	if star == Galaxy.here: return true
	if friend: news.append("%s  is calling for help.  %s attacked without warning" % [Galaxy.stars[star].title, title(by)])
	else: news.append("%s is invading  %s" % [title(by), Galaxy.stars[star].title])
	return true


static func finish(w: Dictionary, attackers_won: bool) -> void:
	wars.erase(w)
	if attackers_won and w.star != 0: owners[w.star] = w.by


static func standing(p: int) -> String:
	var r := float(regard[p])
	return "hunts you" if r <= -TRUST else ("wary of you" if r < 0.0 else ("trusts you" if r >= TRUST else ("counts on you" if r >= WORK else ("likes you" if r > 0.0 else "does not know you"))))
