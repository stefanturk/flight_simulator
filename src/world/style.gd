class_name Style
extends RefCounted
## What only one place sells: every world has its own paint, and great markets have engine colours and rare parts.
## Great markets are the towns that are hard to reach: in the clouds, under the sea, on mountains, between skyscrapers.

const PATTERNS := ["Racer", "Tiger", "Splinter", "Checker", "Fade", "Pixel", "Shark", "Flame"]
# main colour, second, third
const COLOURS := [
	["c9ccd1", "b3140f", "16181c"], ["10151d", "e8a90c", "d8dade"], ["e9e4d6", "0b4f8a", "e2571b"], ["1f3b2c", "c9b458", "0d1512"],
	["5a1020", "e6d3b0", "14090c"], ["0c6f74", "f2efe6", "e0482d"], ["2b1b4a", "ff4fa3", "39d5ff"], ["d9541e", "141414", "f4e3c1"],
	["8c9b2e", "2a2f16", "e9e2c4"], ["f0f2f5", "49b6e8", "1c2f57"], ["3a3d42", "6df23c", "0c0d0e"], ["b98a4a", "4a2f1a", "efe0c0"],
	["7a0f0f", "f5c518", "120a08"], ["17324d", "d9dde2", "c8102e"]]
const FINISHES := [["Matte", 0.0], ["Gloss", 1.0], ["Chrome", 2.0], ["Pearl", 3.0]]
const GLOWS := [["Blood red", "ff1505"], ["Toxic green", "18ff28"], ["Violet", "8a1cff"], ["Solar gold", "ff8a08"], ["Hot pink", "ff1480"], ["Ice white", "b8dcff"], ["Rainbow", ""]]
const PARTS := {
	"cluster": {"name": "Cluster bombs", "say": "Every bomb bursts into five", "cost": 200},
	"cloak": {"name": "Ghost coating", "say": "Enemies need twice as long to lock on to you", "cost": 220},
	"piercer": {"name": "Heavy torpedoes", "say": "Torpedoes hit 60% harder", "cost": 170},
	"eye": {"name": "Hawk eye", "say": "Locks on twice as fast, and from much farther away", "cost": 180},
	"warhead": {"name": "Heavy warheads", "say": "Missiles hit 60% harder", "cost": 200},
	"fins": {"name": "Shark fins", "say": "Much faster under water", "cost": 160},
	"star": {"name": "Star drive", "say": "Cruise starts lower and goes 50% faster", "cost": 190},
	"scoop": {"name": "Scavenger", "say": "Every kill gives you back a missile, a bomb and a flare", "cost": 230},
	"welder": {"name": "Field welder", "say": "Every kill mends your hull a little", "cost": 220},
	"guardian": {"name": "Guardian", "say": "Once between landings, a hit that should kill you does not", "cost": 260},
	"feed": {"name": "Double pump", "say": "The afterburner fills up three times as fast", "cost": 170},
	"hot": {"name": "Overcharged guns", "say": "Every weapon you own hits 20% harder", "cost": 230},
}


static func has(part: String) -> bool:
	return part in Galaxy.parts


## The paint that only this world sells.
static func paint(star: int) -> Dictionary:
	var c: Array = COLOURS[(star * 5 + 1) % COLOURS.size()]
	var f: Array = FINISHES[(star * 3 + star / 4) % FINISHES.size()]
	var p := star % PATTERNS.size()
	return {"name": "%s %s" % [Galaxy.stars[star].title, PATTERNS[p]], "say": "%s finish.  Only sold on this world" % f[0], "pattern": p + 1, "colours": c, "finish": f[1]}


static func great(star: int) -> bool:
	return star < Galaxy.COUNT and (Galaxy.stars[star].city > 0 or star not in [0, 7, 25] and (star in Culture.CLOUD or star in Culture.SUNKEN or star in Culture.PEAK))


static func is_market(s: Campaign.Site) -> bool:
	return s.kind == "harbour" or s.kind == "base" and (s.city or s.form != "" or s.capital and Galaxy.here != 0)


static func _place(star: int) -> int: # its number among the worlds that have a great market
	var n := 0
	for i in star: n += int(great(i))
	return n


static func part_of(star: int) -> String:
	return String(PARTS.keys()[_place(star) % PARTS.size()]) if great(star) else ""


static func glow_of(star: int) -> int:
	return _place(star) % GLOWS.size() if great(star) else -1


## For the star map.
static func known_for(star: int) -> String:
	if star >= Galaxy.COUNT: return ""
	var t := "Sells  %s" % paint(star).name
	if great(star): t = "Great market:  %s,  %s engines,  %s" % [PARTS[part_of(star)].name, String(GLOWS[glow_of(star)][0]).to_lower(), paint(star).name]
	if star != 0 or great(star):
		var made := Shop.native(star).map(func(u: String) -> String: return String(Shop.UPGRADES[u].name).to_lower())
		t += ".   Makes " + " and ".join(made)
		var art := Shop.taught(star)
		if art != "": t += ",  teaches " + Gear.ABILITIES[art].name
	if (Goods.has("map") or Missions.trust("sesk") > 0) and Goods.over(star) != "": t += "        " + ("SMUGGLERS THERE NOW" if Goods.over(star) == "ship" else "NIGHT MARKET THERE NOW")
	return t


## Your own paint job, put together in any town. Free, like changing between the ones you own.
const FREE := {"p": "Pattern", "a": "Main colour", "b": "Second colour", "c": "Third colour", "f": "Finish"}
const TONES := [["White", "eceef0"], ["Silver", "a9adb3"], ["Gunmetal", "3a3d42"], ["Black", "0d0e10"], ["Red", "b3140f"], ["Wine", "5a1020"], ["Orange", "e2571b"], ["Gold", "e8a90c"], ["Sand", "b99a66"], ["Olive", "4a5228"], ["Forest", "1f3b2c"], ["Lime", "6df23c"], ["Teal", "0c6f74"], ["Sky", "49b6e8"], ["Blue", "0b4f8a"], ["Navy", "14213d"], ["Purple", "4b2a86"], ["Pink", "ff4fa3"], ["Brown", "4a2f1a"], ["Cream", "efe0c0"]]
const OWN := -2


static func own() -> Dictionary:
	return Galaxy.look.get_or_add("own", {"p": 0, "a": 2, "b": 6, "c": 0, "f": 0})


static func own_paint() -> Dictionary:
	var o := own()
	return {"name": "Your own", "say": "", "pattern": int(o.p) + 1, "colours": [TONES[int(o.a)][1], TONES[int(o.b)][1], TONES[int(o.c)][1]], "finish": FINISHES[int(o.f)][1]}


static func worn() -> Dictionary: # what the plane wears now, or {} as built
	var n := int(Galaxy.look.get("paint", -1))
	return own_paint() if n == OWN else paint(n) if n >= 0 else {}


static func change(part: String) -> void:
	var o := own()
	var many: int = {"p": PATTERNS.size(), "f": FINISHES.size()}.get(part, TONES.size())
	if int(Galaxy.look.get("paint", -1)) == OWN: o[part] = (int(o[part]) + 1) % many # the first press only puts it on
	Galaxy.look.paint = OWN


static func own_name(part: String) -> String:
	var n := int(own()[part])
	return String(PATTERNS[n] if part == "p" else FINISHES[n][0] if part == "f" else TONES[n][0])


static func next_paint() -> void:
	var all := [-1] + ([OWN] if Galaxy.look.has("own") else []) + Galaxy.paints
	Galaxy.look.paint = all[(all.find(int(Galaxy.look.get("paint", -1))) + 1) % all.size()]


static func next_glow() -> void:
	var all := [-1] + Galaxy.glows
	Galaxy.look.glow = all[(all.find(int(Galaxy.look.get("glow", -1))) + 1) % all.size()]


static func paint_name() -> String:
	var p := int(Galaxy.look.get("paint", -1))
	return "Your own" if p == OWN else "Factory grey" if p < 0 else String(paint(p).name)


static func glow_name() -> String:
	var g := int(Galaxy.look.get("glow", -1))
	return "Factory blue" if g < 0 else String(GLOWS[g][0])
