class_name Goods
extends RefCounted
## Things no honest town sells. A smuggler ship and a floating market turn up over a few worlds, sell four things each, and move on
## after half an hour of playing. Nothing here makes you strong. It makes you different.

const SHIP := {
	"horn": {"name": "War horn", "say": "Taken from a dead warship.  It sounds on every channel when you shoot something down", "cost": 90},
	"dice": {"name": "Probability coil", "say": "Nobody knows how it works.  Every now and then a kill pays three times as much", "cost": 420},
	"insurance": {"name": "Second identity", "say": "Starting over costs half.  Somebody else pays the rest", "cost": 260},
	"idol": {"name": "Carved idol", "say": "Dug up on a dead moon.  It rides on the nose, and now and then a shot simply misses", "cost": 340},
	"mask": {"name": "Face plate", "say": "A black mask with one red eye.  Raiders wear them.  The police will notice", "cost": 120},
	"pod": {"name": "Sealed pod", "say": "It is warm, and something in it is counting.  Fly for a while and find out", "cost": 380},
}
const MARKET := {
	"ions": {"name": "Ion ammunition", "say": "Whatever you shoot down goes out in a storm of blue sparks", "cost": 150},
	"plates": {"name": "False transponder", "say": "Stars fade a third faster once you are out of sight", "cost": 360},
	"wallet": {"name": "Sealed vault", "say": "Thieves take twice as long, and get half", "cost": 240},
	"coolant": {"name": "Untested coolant", "say": "The label has been scratched off.  The afterburner lasts a quarter longer", "cost": 300},
	"wake": {"name": "Plasma wake", "say": "Your engines leave glowing beads of plasma hanging in the air", "cost": 110},
	"map": {"name": "Smuggler's map", "say": "The star map shows where the smugglers and the Night Market are now", "cost": 280},
}
## One of these hangs behind the counter each time.
const GUNS := [
	{"name": "Prism Cannon", "family": "scatter", "note": "one shot, split into every colour there is", "every": 0.42, "speed": 840.0, "hurt": 5.6, "count": 10, "spread": 0.022, "drop": 1.0, "heat": 0.0, "spin": 0.0, "kick": 1.0, "size": 1.3, "color": [1.0, 0.3, 0.8], "party": 1.0},
	{"name": "The Old Argument", "family": "rail", "note": "ended three wars, and began four", "every": 0.62, "speed": 2300.0, "hurt": 46.0, "count": 1, "spread": 0.0, "drop": 0.15, "heat": 0.0, "spin": 0.0, "kick": 8.0, "size": 2.4, "color": [1.0, 0.75, 0.4]},
	{"name": "Pressure Lance", "family": "spinner", "note": "cuts asteroids in half.  Not made for people", "every": 0.032, "speed": 760.0, "hurt": 4.1, "count": 1, "spread": 0.012, "drop": 1.4, "heat": 0.004, "spin": 0.4, "kick": 0.12, "size": 1.0, "color": [0.25, 0.65, 1.0]},
	{"name": "Nova Burst", "family": "scatter", "note": "everything at once, then a short silence", "every": 1.0, "speed": 700.0, "hurt": 5.6, "count": 22, "spread": 0.045, "drop": 1.2, "heat": 0.0, "spin": 0.0, "kick": 12.0, "size": 1.0, "color": [0.6, 1.0, 0.3]},
]


static func has(what: String) -> bool:
	return what in Galaxy.goods


static func called(what: String) -> Dictionary:
	return SHIP.get(what, MARKET.get(what, {}))


## Which of the two is over a world now: "ship", "market" or "".
static func over(star: int) -> String:
	if not Routes.is_open(star): return ""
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
	var friend := Missions.trust("vane") > 0 # then you see the good shelf too, at a better price
	var from := rng.randi()
	for i in 2 if friend else 1:
		var g: Dictionary = GUNS[(from + i) % GUNS.size()]
		var mine := Galaxy.weapons.any(func(w: Dictionary) -> bool: return w.name == g.name)
		out.append({"what": "weapon", "gear": g.duplicate(), "id": g.name, "name": g.name, "say": String(g.note), "cost": 320, "sold": mine, "shelf": 6, "rare": true})
	if friend: for o: Dictionary in out: o.cost = int(o.cost * 0.8)
	return out
