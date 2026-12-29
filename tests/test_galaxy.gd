extends SceneTree
## Star lanes, generated weapons, and the save file. Run: TEST=test_galaxy tools/battles.sh
var fails := 0
func ok(c: bool, what: String) -> void:
	print(("ok    " if c else "FAIL  ") + what)
	fails += int(not c)

func _initialize() -> void:
	Galaxy.FILE = "user://test_galaxy.json"
	DirAccess.remove_absolute(Galaxy.FILE)
	Galaxy.make()
	ok(Galaxy.stars.size() == Galaxy.COUNT + 1 and Galaxy.reach(0).size() == Galaxy.COUNT, "every world can be reached from home")
	ok(Galaxy.stars.filter(func(s: Galaxy.Star) -> bool: return s.boss).size() == 1, "one world has the big ship")
	var kinds := {}
	for s in Galaxy.stars: kinds[s.kind] = kinds.get(s.kind, 0) + 1
	print("      worlds: ", kinds)
	var fams := {}
	var low := 1e9
	var high := 0.0
	for i in 400:
		var g := Gear.weapon(i * 977, i % 5)
		fams[g.family] = fams.get(g.family, 0) + 1
		var dps: float = float(g.hurt) * int(g.count) / float(g.every)
		if float(g.heat) > 0.0: dps *= clampf(0.42 / (float(g.heat) / float(g.every)), 0.0, 1.0) * 0.6 + 0.4
		low = minf(low, dps)
		high = maxf(high, dps)
	ok(fams.size() == Gear.DEALT.size() and low > 35.0 and high < 275.0, "weapons: %s, damage a second %.0f to %.0f" % [fams, low, high])
	ok(Gear.weapon(123) == Gear.weapon(123), "the same number gives the same weapon")
	Galaxy.start()
	var known := Galaxy.stars.filter(func(x: Galaxy.Star) -> bool: return not x.links.is_empty())
	var ways: Dictionary = load("res://src/hud.gd").map_ways(known)
	var seen := [0]
	var straight := true
	for n: int in seen:
		for i in 4:
			var to: int = ways[n][i]
			if to < 0: continue
			if ways[to][[1, 0, 3, 2][i]] != n: straight = false
			if not to in seen: seen.append(to)
	ok(seen.size() == known.size() and straight, "the arrow keys reach %d of %d worlds, and the opposite key goes back" % [seen.size(), known.size()])
	ok(Galaxy.keep and Galaxy.weapons.size() == 1, "a new game starts with one weapon")
	Galaxy.won_site("Oruk", true)
	ok(Galaxy.won_world(true) and not Galaxy.won_world(true) and Galaxy.weapons.size() == 1 and Galaxy.abilities.is_empty(), "befriending a world gives no weapon and no ability")
	Galaxy.gain(Gear.weapon(5))
	Galaxy.abilities = ["skim"]
	Galaxy.goods = ["gnome"]
	Galaxy.learn({"gear": Gear.weapon(9), "cost": 200})
	Galaxy.played = 1234.0
	Thieves.purse = {"Honest Bob": 40}
	Galaxy.here = 3
	Galaxy.using = 1
	Galaxy.save()
	var gun: String = Galaxy.weapons[1].name
	Galaxy.here = 0; Galaxy.using = 0; Galaxy.done = {}; Galaxy.taken = {}; Galaxy.weapons = [Gear.FIRST]; Galaxy.abilities = []; Galaxy.goods = []; Galaxy.plans = []; Galaxy.played = 0.0; Thieves.purse = {}
	Galaxy.start()
	ok(Galaxy.here == 3 and Galaxy.done.get(0) == "friend" and Galaxy.taken.get(0, {}).get("Oruk") == "friend" and Galaxy.weapons[Galaxy.using].name == gun and Galaxy.has("skim"), "saved and loaded: at %s with %s" % [Galaxy.now().title, gun])
	ok(Goods.has("gnome") and Galaxy.plans.size() == 1 and Galaxy.played == 1234.0 and int(Thieves.purse["Honest Bob"]) == 40, "so are goods, blueprints, time and what thieves hold")
	FileAccess.open(Galaxy.FILE, FileAccess.WRITE).store_string("{broken")
	Galaxy.start()
	ok(true, "a damaged save does not crash the game")
	DirAccess.remove_absolute(Galaxy.FILE)
	print("PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
