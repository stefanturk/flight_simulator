class_name Shop
extends RefCounted
## Offers in every town that will have you. Stop there and they come up: A and D choose, W and S change shelf, Space buys, Up flies on.
## You pay with salvage from what you shoot down. Small towns have four offers and the paint of their world, and new ones
## after you settle another place. Great markets (see style.gd) sell every upgrade, more weapons, and what no other place has.

const UPGRADES := {
	"armour": {"name": "Armour plates", "say": "Hits hurt 12% less", "cost": 90},
	"engine": {"name": "Engine tuning", "say": "8% more thrust", "cost": 80},
	"rack_missile": {"name": "Missile rack", "say": "Carry one more missile", "cost": 60, "most": 3},
	"load_missile": {"name": "Missile loader", "say": "Missiles come back 25% faster", "cost": 50},
	"rack_torpedo": {"name": "Torpedo rack", "say": "Carry one more torpedo", "cost": 50, "most": 3},
	"load_torpedo": {"name": "Torpedo loader", "say": "Torpedoes come back 25% faster", "cost": 45},
	"rack_bomb": {"name": "Bomb rack", "say": "Carry one more bomb", "cost": 50, "most": 3},
	"load_bomb": {"name": "Bomb loader", "say": "Bombs come back 25% faster", "cost": 45},
	"rack_flare": {"name": "Flare rack", "say": "Carry one more set of flares", "cost": 40, "most": 3},
	"load_flare": {"name": "Flare loader", "say": "Flares come back 25% faster", "cost": 40},
	"radar": {"name": "Radar", "say": "Sees twice as far.  Level 2 shows submarines", "cost": 80, "most": 3},
	"hover": {"name": "Hover jets", "say": "Hold Down to stop in the air and land anywhere.  W lifts straight off", "cost": 150, "most": 1},
	"jump": {"name": "Long jump drive", "say": "Jump one world farther on the star map", "cost": 300, "most": 2, "market": true},
	"magnet": {"name": "Salvage magnet", "say": "10% more salvage for everything you shoot down", "cost": 160, "most": 5, "market": true},
	"gunner": {"name": "Turret", "say": "A gun on your back that shoots at close planes by itself", "cost": 110, "most": 3},
	"shield": {"name": "Force field", "say": "Takes hits before your hull does, and recharges", "cost": 120, "most": 3},
	"nimble": {"name": "Steering vanes", "say": "Climbs, turns and rolls about 10% tighter", "cost": 80, "most": 3},
}
const MOST := 4 # of each upgrade, unless it says otherwise

var site: Campaign.Site = null
var pick := 0
var offers: Array = [] # [{what, name, say, cost, sold, shelf}]
var note := ""
var _log := [] # [when, cost, how to undo it]: going back in time gives the money back, and the thing


static func worth(hp: float) -> int:
	return clampi(int(6.0 + hp * 0.14), 6, 60)


static func stage() -> int:
	var n := 0
	for k in Galaxy.taken: n += (Galaxy.taken[k] as Dictionary).size()
	return n


static func make(title: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(title) + stage() * 977
	var out := []
	var g := Gear.weapon(rng.randi() % 1000000, 1 + Galaxy.done.size())
	out.append({"what": "weapon", "gear": g, "name": g.name, "say": String(g.note), "cost": 70 + 12 * mini(Galaxy.done.size(), 10) + rng.randi_range(0, 4) * 10})
	var ups := UPGRADES.keys().filter(func(u: String) -> bool: return not UPGRADES[u].has("market") and int(Galaxy.upgrades.get(u, 0)) < int(UPGRADES[u].get("most", MOST)))
	if not ups.is_empty():
		var u: String = ups[rng.randi() % ups.size()]
		var has := int(Galaxy.upgrades.get(u, 0))
		out.append({"what": u, "name": "%s %d" % [UPGRADES[u].name, has + 1], "say": UPGRADES[u].say, "cost": int(UPGRADES[u].cost) * (has + 1)})
	var tip := rumour(rng)
	if Galaxy.wing.size() < Galaxy.MOST_WING and rng.randf() < 0.45: out.append({"what": "pilot", "name": "A pilot for hire", "say": "Flies with you, and gets better with every kill", "cost": 160 + 80 * Galaxy.wing.size()})
	elif tip != "": out.append({"what": "rumour", "name": "A rumour", "say": "Somebody saw something strange, and will say where", "tip": tip, "cost": 25})
	else: out.append({"what": "pilot", "name": "A pilot for hire", "say": "Flies with you, and gets better with every kill", "cost": 160 + 80 * Galaxy.wing.size()} if Galaxy.wing.size() < Galaxy.MOST_WING else {"what": "weapon", "gear": Gear.weapon(rng.randi() % 1000000, 2 + Galaxy.done.size()), "cost": 130})
	# a second upgrade, always one you do not have yet while there is one
	var fresh := UPGRADES.keys().filter(func(u: String) -> bool: return not UPGRADES[u].has("market") and int(Galaxy.upgrades.get(u, 0)) < int(UPGRADES[u].get("most", MOST)) and (out.size() < 2 or out[1].what != u))
	var unseen := fresh.filter(func(u: String) -> bool: return not Galaxy.upgrades.has(u))
	if not unseen.is_empty(): fresh = unseen
	var new_parts := unseen.filter(func(u: String) -> bool: return u in ["rack_missile", "gunner", "shield", "nimble", "radar", "hover"])
	if not new_parts.is_empty(): fresh = new_parts
	if not fresh.is_empty():
		var u: String = fresh[rng.randi() % fresh.size()]
		var has := int(Galaxy.upgrades.get(u, 0))
		out.append({"what": u, "name": "%s %d" % [UPGRADES[u].name, has + 1], "say": UPGRADES[u].say, "cost": int(UPGRADES[u].cost) * (has + 1)})
	for i in out.size():
		var o: Dictionary = out[i]
		if not o.has("name"): o.merge({"name": o.gear.name, "say": o.gear.note})
		o.sold = Galaxy.bought.get("%s %d" % [title, stage()], []).has(float(i))
	return out


const SHELVES := ["Offers", "Weapons and crew", "Upgrades", "Your plane", "Your weapons", "Jobs"]

## Everything on sale here, shelf by shelf.
static func stock(s: Campaign.Site) -> Array:
	var out := []
	var star := Galaxy.here
	if not Style.is_market(s):
		out = make(s.title)
		for o: Dictionary in out: o.shelf = 0
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(s.title) + stage() * 977
		var past: Array = Galaxy.bought.get("%s %d" % [s.title, stage()], [])
		var kinds := {}
		for i in 60: # three weapons that work differently
			if kinds.size() == 3: break
			var g := Gear.weapon(rng.randi() % 1000000, 3 + Galaxy.done.size())
			if kinds.has(g.family): continue
			kinds[g.family] = true
			out.append({"what": "weapon", "gear": g, "name": g.name, "say": String(g.note), "cost": 110 + 12 * mini(Galaxy.done.size(), 10) + rng.randi_range(0, 4) * 10, "shelf": 1})
		if Galaxy.wing.size() < Galaxy.MOST_WING: out.append({"what": "pilot", "name": "A pilot for hire", "say": "Flies with you, and gets better with every kill", "cost": 160 + 80 * Galaxy.wing.size(), "shelf": 1})
		var tip := rumour(rng)
		if tip != "": out.append({"what": "rumour", "name": "A rumour", "say": "Somebody saw something strange, and will say where", "tip": tip, "cost": 25, "shelf": 1})
		for o: Dictionary in out:
			o.id = "%s %s" % [o.what, o.name]
			o.sold = past.has(o.id)
		if star < Galaxy.COUNT and Style.great(star):
			var part := Style.part_of(star)
			out.append({"what": "part", "part": part, "name": Style.PARTS[part].name, "say": String(Style.PARTS[part].say), "cost": Style.PARTS[part].cost, "sold": Style.has(part), "shelf": 2, "rare": true})
		for u: String in UPGRADES:
			var n := int(Galaxy.upgrades.get(u, 0))
			var full := n >= int(UPGRADES[u].get("most", MOST))
			out.append({"what": u, "name": "%s %d" % [UPGRADES[u].name, n if full else n + 1], "say": UPGRADES[u].say, "cost": int(UPGRADES[u].cost) * (n + 1), "sold": full, "shelf": 2})
	if star < Galaxy.COUNT:
		var p := Style.paint(star)
		out.append({"what": "paint", "name": p.name, "say": p.say, "cost": 60, "sold": star in Galaxy.paints, "shelf": 3, "rare": true})
		if Style.is_market(s) and Style.glow_of(star) >= 0:
			var g := Style.glow_of(star)
			out.append({"what": "glow", "number": g, "name": "%s engines" % Style.GLOWS[g][0], "say": "Colours the flame and the glow behind you", "cost": 80, "sold": g in Galaxy.glows, "shelf": 3, "rare": true})
	if not Galaxy.weapons.any(func(w: Dictionary) -> bool: return w.name == Gear.LASER.name):
		out.append({"what": "weapon", "gear": Gear.LASER.duplicate(), "id": "laser", "name": Gear.LASER.name, "say": String(Gear.LASER.note), "cost": 120, "sold": false, "shelf": 1 if Style.is_market(s) else 0})
	if not Galaxy.paints.is_empty() or int(Galaxy.look.get("paint", -1)) == Style.OWN: out.append({"what": "repaint", "name": "Change paint", "say": "Now:  %s" % Style.paint_name(), "cost": 0, "sold": false, "shelf": 3})
	if not Galaxy.planes.is_empty(): out.append({"what": "plane", "name": "Change plane", "say": "Now:  %s.   %s" % [Hangar.title(Hangar.now()), Hangar.PLANES[Hangar.now()].say if Hangar.PLANES.has(Hangar.now()) else "Good at everything"], "cost": 0, "sold": false, "shelf": 3})
	for f: String in Style.FREE: out.append({"what": "own_" + f, "name": Style.FREE[f], "say": "Now:  %s.   Space changes it" % Style.own_name(f) if int(Galaxy.look.get("paint", -1)) == Style.OWN else "Paint the plane your own way", "cost": 0, "sold": false, "shelf": 3})
	if not Galaxy.glows.is_empty(): out.append({"what": "reglow", "name": "Change engines", "say": "Now:  %s" % Style.glow_name(), "cost": 0, "sold": false, "shelf": 3})
	if Powers.deal("sale"): for o: Dictionary in out: o.cost = int(o.cost) / 2
	return out + rack()


## All the weapons you own: three fly with you, and here you choose which.
static func rack() -> Array:
	var out := []
	if Galaxy.weapons.size() < 2: return out
	var with := Galaxy.hands()
	for i: int in with + range(Galaxy.weapons.size()).filter(func(x: int) -> bool: return not x in with):
		var g: Dictionary = Galaxy.weapons[i]
		out.append({"what": "fit", "number": i, "name": g.name, "say": String(g.note), "cost": 0, "sold": false, "shelf": 4, "tag": "In use" if i == Galaxy.using else ("With you" if i in with else "Stored")})
	return out


## Where something hidden is that you have not found, or "".
static func rumour(rng: RandomNumberGenerator) -> String:
	var known := []
	for s in Galaxy.stars:
		if s.links.is_empty(): continue
		var t: Dictionary = Galaxy.taken.get(s.number, {})
		if s.halo and not t.has("Halo"): known.append("There is a ring you can fly through at %s" % s.title)
		if s.hollow and not t.has("Hollow"): known.append("The moon of %s is hollow, and something shines inside" % s.title)
		if s.gates and not t.has("Gates"): known.append("Nine old gates still stand at %s" % s.title)
		if s.odd != "" and not t.has("Odd"): known.append("Someone lost something very silly at %s" % s.title)
		var part := Style.part_of(s.number)
		if part != "" and not Style.has(part): known.append("The great market at %s sells  %s:  %s" % [s.title, Style.PARTS[part].name, String(Style.PARTS[part].say).to_lower()])
		if s.city > 0 and not Galaxy.done.has(s.number): known.append("The towers of %s reach the clouds" % s.title)
	return "" if known.is_empty() else String(known[rng.randi() % known.size()])


## Call every frame. Opens when you have stopped in a town that is not your enemy.
func update(p: Player) -> void:
	var here: Campaign.Site = null
	if p.campaign and (p.flight.mode == Flight.Mode.LANDED or p.campaign.docked) and p.flight.vel.length() < 3.0 and not p.flight.faster and not p.flight.backing and p.campaign.raid() == null:
		for s in p.campaign.sites:
			if p.campaign.mends(s) and not (p.jobs and p.jobs.heist and p.jobs.heist.shut(s)) and (p.campaign.docked == s if s.form == "sunken" or p.campaign.docked else true) and (p.campaign.place(s) - p.war.me()).length() < s.pad * 1.25: here = s
	if here == site: return
	site = here
	note = ""
	if site:
		jobs = p.jobs
		offers = stock(site) + _jobs()
		pick = 0


var jobs: Jobs

func _jobs() -> Array:
	return jobs.offers(site) if jobs else []


func shelf() -> Array: # the numbers of the offers beside the chosen one
	return range(offers.size()).filter(func(i: int) -> bool: return offers[i].shelf == offers[pick].shelf)


func shelves() -> Array:
	var out := []
	for o: Dictionary in offers:
		if not o.shelf in out: out.append(o.shelf)
	return out


func move(by: int) -> void:
	var row := shelf()
	pick = row[posmod(row.find(pick) + by, row.size())]
	note = ""


func turn(by: int) -> void:
	var all := shelves()
	var to: int = all[posmod(all.find(offers[pick].shelf) + by, all.size())]
	for i in offers.size():
		if offers[i].shelf == to:
			pick = i
			break
	note = ""


## Buys what is chosen. True if it worked.
func buy(p: Player) -> bool:
	if site == null: return false
	var o: Dictionary = offers[pick]
	if o.sold: return false
	if Galaxy.salvage < int(o.cost):
		note = "%d more salvage needed.  Shoot something down" % (int(o.cost) - Galaxy.salvage)
		return false
	var undo := Callable()
	var look := Galaxy.look.duplicate()
	match String(o.what):
		"weapon":
			var before: Dictionary = Galaxy.weapons[Galaxy.using]
			var g: Dictionary = o.gear
			Galaxy.weapons.append(g)
			var out := Galaxy.fit(Galaxy.weapons.size() - 1)
			note = "%s is fitted.   E switches weapon" % o.name if out == "" else "%s takes the place of %s, which is kept under Your weapons" % [o.name, out]
			undo = func() -> void: Galaxy.lose(g, before)
		"fit":
			var out := Galaxy.fit(int(o.number))
			note = "%s is in use" % o.name if out == "" else "%s takes the place of %s" % [o.name, out]
		"pilot":
			var called := Galaxy.new_pilot()
			if called == "": return false
			note = "%s will take off with you" % called
			undo = func() -> void: Galaxy.wing = Galaxy.wing.filter(func(w: Dictionary) -> bool: return w.name != called)
		"rumour": note = o.tip
		"part":
			Galaxy.parts.append(o.part)
			note = "Fitted"
			undo = func() -> void: Galaxy.parts.erase(o.part)
		"paint":
			Galaxy.paints.append(Galaxy.here)
			Galaxy.look.paint = Galaxy.here
			note = "It suits you"
			var star := Galaxy.here
			undo = func() -> void:
				Galaxy.paints.erase(star)
				Galaxy.look.paint = look.paint
		"glow":
			Galaxy.glows.append(int(o.number))
			Galaxy.look.glow = int(o.number)
			note = "Give it full power to see it"
			undo = func() -> void:
				Galaxy.glows.erase(int(o.number))
				Galaxy.look.glow = look.glow
		"job":
			jobs.take(o)
			note = "Agreed.  Up takes off, and the marker shows the way"
		"drop_job":
			jobs.drop()
			note = "Never mind"
		"own_p", "own_a", "own_b", "own_c", "own_f":
			Style.change(String(o.what).right(1))
			note = Style.own_name(String(o.what).right(1))
		"plane":
			Hangar.next()
			note = Hangar.title(Hangar.now())
		"repaint":
			Style.next_paint()
			note = Style.paint_name()
		"reglow":
			Style.next_glow()
			note = Style.glow_name()
		_:
			Galaxy.upgrades[o.what] = int(Galaxy.upgrades.get(o.what, 0)) + 1
			note = "Fitted"
			undo = func() -> void:
				Galaxy.upgrades[o.what] = int(Galaxy.upgrades.get(o.what, 1)) - 1
				if int(Galaxy.upgrades[o.what]) <= 0: Galaxy.upgrades.erase(o.what)
	Galaxy.salvage -= int(o.cost)
	var free: bool = o.what in ["repaint", "plane", "reglow", "fit", "job", "drop_job"] or String(o.what).begins_with("own_")
	o.sold = not free
	var key := "%s %d" % [site.title, stage()]
	for k: String in Galaxy.bought.keys(): # older offers are gone for good
		if not k.ends_with(" %d" % stage()): Galaxy.bought.erase(k)
	var mark: Variant = null if free else o.id if o.has("id") else (float(pick) if o.shelf == 0 else null)
	if mark != null: (Galaxy.bought.get_or_add(key, []) as Array).append(mark)
	var give_back := func() -> void:
		if undo.is_valid(): undo.call()
		if Galaxy.bought.has(key): (Galaxy.bought[key] as Array).erase(mark)
	if int(o.cost) > 0: _log.append([p.time, int(o.cost), give_back])
	p.take_gear()
	if o.shelf >= 2: # the next level comes out, and new looks can be changed at once
		offers = stock(site) + _jobs()
		pick = mini(pick, offers.size() - 1)
		if o.what == "fit": # follow it to its new place on the shelf
			for i in offers.size():
				if offers[i].what == "fit" and offers[i].number == o.number: pick = i
	else: offers = offers.filter(func(x: Dictionary) -> bool: return x.shelf < 4) + rack() + _jobs()
	Galaxy.save()
	return true


## You went back to before you bought these: the money comes back, and they are on the shelf again.
func take_back(p: Player, when: float) -> void:
	var back := 0
	while not _log.is_empty() and float(_log[-1][0]) > when:
		var x: Array = _log.pop_back()
		(x[2] as Callable).call()
		back += int(x[1])
	if back == 0: return
	site = null # looks at the shelves afresh
	p.take_gear()
	p.earn(back, "Money back")
