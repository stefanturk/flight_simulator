class_name Powers
extends RefCounted
## Three powers share the galaxy and fight over it, whether you are there or not. You are a hired gun: who you help is up to you.

const ALL := [
	{"name": "The Concord", "short": "Concord", "color": "3fa9ff", "paint": "46566b"},
	{"name": "The Iron Pact", "short": "Pact", "color": "ff5a2a", "paint": "4a2b22"},
	{"name": "The Free Sails", "short": "Sails", "color": "c77dff", "paint": "57506b"}]
const WARS := 3 # how many go on at once
const DAYS := {"front": 5, "sneak": 3} # how long each lasts without you
const TRUST := 3.0 # from here on their other worlds are friendly, and at minus this much hostile

static var owners := {} # star -> power, only where it changed hands
static var regard: Array = [0.0, 0.0, 0.0]
static var wars: Array = [] # [{star, by, kind, left}]
static var aces: Array = [{}, {}, {}] # each power's best pilot: {name, downed, kills}
static var wins: Array = [0, 0, 0]
static var day := 0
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


static func save() -> Dictionary:
	return {"owners": owners, "regard": regard, "wars": wars, "aces": aces, "wins": wins, "day": day}


static func load_from(d: Dictionary) -> void:
	clear()
	if d.is_empty(): return
	for k in d.get("owners", {}): owners[int(k)] = int(d.owners[k])
	regard = d.get("regard", regard)
	aces = d.get("aces", aces)
	wins = (d.get("wins", wins) as Array).map(func(x: Variant) -> int: return int(x))
	day = int(d.get("day", 0))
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
		var seats := [Vector2(-0.6, -0.2), Vector2(0.75, 0.25), Vector2(0.15, -0.45)]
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
	return "Home" if int(w.star) == 0 else String(ALL[owner(w.star)].name)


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
	if ambush and war_at(Galaxy.here).is_empty() and rng.randf() < 0.4: _start(Galaxy.here, rng, "sneak")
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
	Galaxy.save()


static func _start(star: int, rng: RandomNumberGenerator, kind := "") -> bool:
	if star >= Galaxy.COUNT or Galaxy.stars[star].radius < 5000.0 or not war_at(star).is_empty(): return false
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
	return "hunts you" if r <= -TRUST else ("wary of you" if r < 0.0 else ("trusts you" if r >= TRUST else ("likes you" if r > 0.0 else "does not know you")))
