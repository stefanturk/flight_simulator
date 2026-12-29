class_name Goods
extends RefCounted
## Things no honest town sells. A pirate ship and a floating market turn up over a few worlds, sell four things each, and move on
## after half an hour of playing. Nothing here makes you strong; it makes you odd.

const SHIP := {
	"chicken": {"name": "Rubber chicken", "say": "Tied to the guns.  It squawks whenever you shoot something down", "cost": 90},
	"dice": {"name": "Lucky dice", "say": "Every now and then a kill pays three times as much", "cost": 420},
	"insurance": {"name": "Dodgy insurance", "say": "Starting over costs half.  Do not read the small print", "cost": 260},
	"gnome": {"name": "Garden gnome", "say": "Rides on the nose.  Now and then a shot simply misses.  Nobody can prove it is the gnome", "cost": 340},
	"moustache": {"name": "Disguise", "say": "A moustache for your plane.  The police will never know.  (They will)", "cost": 120},
	"egg": {"name": "Warm egg", "say": "No refunds, no questions.  Keep it warm and fly for a while", "cost": 380},
}
const MARKET := {
	"glitter": {"name": "Party ammunition", "say": "Whatever you shoot down goes out in confetti", "cost": 150},
	"plates": {"name": "False number plates", "say": "Stars fade a third faster once you are out of sight", "cost": 360},
	"wallet": {"name": "Wallet on a chain", "say": "Thieves take twice as long, and get half", "cost": 240},
	"cola": {"name": "Space cola", "say": "For the engine, not for you.  The afterburner lasts a quarter longer", "cost": 300},
	"bubbles": {"name": "Bubble exhaust", "say": "Exactly what it sounds like", "cost": 110},
	"map": {"name": "Smuggler's map", "say": "The star map shows where the pirates and the floating market are now", "cost": 280},
}
## One of these hangs behind the counter each time.
const GUNS := [
	{"name": "Confetti Cannon", "family": "scatter", "note": "illegal at weddings since the accident", "every": 0.42, "speed": 840.0, "hurt": 5.6, "count": 10, "spread": 0.022, "drop": 1.0, "heat": 0.0, "spin": 0.0, "kick": 1.0, "size": 1.3, "color": [1.0, 0.3, 0.8], "party": 1.0},
	{"name": "Grandma's Revolver", "family": "rail", "note": "six shots, and she never missed", "every": 0.62, "speed": 2300.0, "hurt": 46.0, "count": 1, "spread": 0.0, "drop": 0.15, "heat": 0.0, "spin": 0.0, "kick": 8.0, "size": 2.4, "color": [1.0, 0.75, 0.4]},
	{"name": "Garden Hose", "family": "spinner", "note": "very wet, very fast, and it pushes back", "every": 0.032, "speed": 760.0, "hurt": 4.1, "count": 1, "spread": 0.012, "drop": 1.4, "heat": 0.004, "spin": 0.4, "kick": 0.12, "size": 1.0, "color": [0.25, 0.65, 1.0]},
	{"name": "The Sneeze", "family": "scatter", "note": "everything at once, then a short rest", "every": 1.0, "speed": 700.0, "hurt": 5.6, "count": 22, "spread": 0.045, "drop": 1.2, "heat": 0.0, "spin": 0.0, "kick": 12.0, "size": 1.0, "color": [0.6, 1.0, 0.3]},
]


static func has(what: String) -> bool:
	return what in Galaxy.goods


static func called(what: String) -> Dictionary:
	return SHIP.get(what, MARKET.get(what, {}))


## Which of the two is over a world now: "ship", "market" or "".
static func over(star: int) -> String:
	if star < 0 or star >= Galaxy.COUNT or star == 0 and Galaxy.done.is_empty(): return ""
	var rng := RandomNumberGenerator.new()
	rng.seed = star * 7919 + Shop.era() * 104729 + 11
	rng.randi()
	var x := rng.randf()
	return "ship" if x < 0.12 else ("market" if x < 0.24 else "")


static func stock(s: Campaign.Site) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.title) + Shop.era() * 977 + Galaxy.here * 31
	var all: Dictionary = SHIP if s.form == "ship" else MARKET
	var names := all.keys()
	var out := []
	for i in 3:
		var k: String = names.pop_at(rng.randi() % names.size())
		out.append({"what": "good", "good": k, "id": k, "name": all[k].name, "say": String(all[k].say), "cost": int(all[k].cost), "sold": has(k), "shelf": 6, "rare": true})
	var g: Dictionary = GUNS[rng.randi() % GUNS.size()]
	var mine := Galaxy.weapons.any(func(w: Dictionary) -> bool: return w.name == g.name)
	out.append({"what": "weapon", "gear": g.duplicate(), "id": g.name, "name": g.name, "say": String(g.note), "cost": 320, "sold": mine, "shelf": 6, "rare": true})
	return out
