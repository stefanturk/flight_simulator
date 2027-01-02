class_name Shop
extends RefCounted
## Offers in every town that will have you. Stop there and they come up: A and D choose, W and S change shelf, Space buys, Up flies on.
## You pay with Galactic Credits. Small towns have four offers and the paint of their world. Great markets (see style.gd) sell every
## upgrade, more weapons, and what no other place has. Shelves change after half an hour of flying, or when you settle a place.
## The first levels are cheap and sold everywhere. From the third on, only the world that makes a thing sells it, a little cheaper.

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
	"radar": {"name": "Radar", "say": "Sees farther, and more", "cost": 80, "most": 4, "says": ["Sees 2 km, and shows tanks, guns and boats too", "Sees 3 km, shows submarines, and what is above or below you", "Sees 4 km, through mountains, and rings whoever is after you", "Sees 5 km, how badly hurt everything is, and star stones"]},
	"lock": {"name": "Lock computer", "say": "Missiles lock on sooner", "cost": 70, "says": ["Missiles lock on in 2.2 seconds instead of 2.8", "Missiles lock on in 1.6 seconds", "Missiles lock on in 1.1 seconds", "Missiles lock on in 0.7 seconds"]},
	"seeker": {"name": "Missile seeker", "say": "Locks on from 600 m farther away", "cost": 70},
	"motor": {"name": "Missile motor", "say": "Missiles fly faster and longer, and are harder to shake off from far away", "cost": 80},
	"burner": {"name": "Afterburner", "say": "A stronger afterburner", "cost": 90, "says": ["Afterburner at 52% of its full push", "Afterburner at 68% of its full push", "Afterburner at 84% of its full push", "Full afterburner:  nearly three times the push of the engines alone"]},
	"veil": {"name": "Ghost coating", "say": "Enemies need 19% longer to lock on to you", "cost": 90},
	"hover": {"name": "Hover jets", "say": "Hold Down near the ground to land anywhere.  Up lifts off", "cost": 150, "most": 5, "says": ["Hover below 10 m:  hold Down to land anywhere.  Up lifts off", "Hover below 20 m", "Hover below 30 m", "Hover below 40 m", "Hover below 50 m"]},
	"jump": {"name": "Long jump drive", "say": "Jump one world farther on the star map", "cost": 300, "most": 2, "market": true},
	"magnet": {"name": "Credit magnet", "say": "10% more credits for everything you shoot down", "cost": 160, "most": 5, "market": true},
	"gunner": {"name": "Turret", "say": "A gun on your back that shoots at close planes by itself", "cost": 110, "most": 3},
	"shield": {"name": "Force field", "say": "Takes hits before your hull does, and recharges", "cost": 120, "most": 5},
	"nimble": {"name": "Steering vanes", "say": "Climbs, turns and rolls about 10% tighter", "cost": 80, "most": 3},
	"mender": {"name": "Self repair", "say": "Your hull slowly heals in flight.  Each level heals faster and further:  40, 60, 80, 100%", "cost": 100},
}
const MOST := 4 # of each upgrade, unless it says otherwise
const STEEP := [1.0, 2.5, 8.0, 22.0, 50.0] # what each level costs, times the price of the first
const COMMON := 2 # levels that every shop sells
const HALF_HOUR := 1800.0
const NATIVE := 0.7
const FRIEND := 0.9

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


static func era() -> int:
	return int(Galaxy.played / HALF_HOUR)


## Changes when a town gets new stock: every half hour of flying, each town at its own moment, and after a victory.
static func season(title: String) -> int:
	return stage() * 1000 + int((Galaxy.played + absi(hash(title)) % int(HALF_HOUR)) / HALF_HOUR)


## What the next level brings, when you have so many.
static func say_of(u: String, has: int) -> String:
	var all: Array = UPGRADES[u].get("says", [])
	return String(UPGRADES[u].say if all.is_empty() else all[mini(has, all.size() - 1)])


static func price(u: String, has: int) -> int:
	return int(roundf(int(UPGRADES[u].cost) * float(STEEP[mini(has, STEEP.size() - 1)]) / 5.0)) * 5


## The upgrades this world makes itself.
static func native(star: int) -> Array:
	if star >= Galaxy.COUNT: return []
	var all := UPGRADES.keys()
	if not Style.great(star): return [all[star % all.size()]]
	var n := Style._place(star)
	return [all[n % all.size()], all[(n + 9) % all.size()], all[(n + 17) % all.size()]]


## The nearest world with a market that makes it, or "".
static func made_at(u: String) -> String:
	var best := 1000
	var out := ""
	for i in Galaxy.COUNT:
		if i == Galaxy.here or not Style.great(i) or not u in native(i): continue
		var far := Galaxy.hops(i)
		if far < best:
			best = far
			out = Galaxy.stars[i].title
	return out


## How many levels you can buy here.
static func levels(u: String) -> int:
	var most := int(UPGRADES[u].get("most", MOST))
	return most if u in native(Galaxy.here) else mini(most, COMMON)


## The abilities a world teaches, for money.
static func taught(star: int) -> String:
	if not Style.great(star): return ""
	var all := Gear.ABILITIES.keys().filter(func(a: String) -> bool: return a != "bend")
	return all[(Style._place(star) * 3 + 2) % all.size()]


static func hire() -> int:
	return [80, 160, 320, 380, 440, 500][mini(Galaxy.wing.size(), 5)]


## Somebody who wants to fly with you: a dogfighter or a bomber, and how good. With three already, only one better than your weakest.
static func pilot(title: String, job := "", least := 0) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(title + job) + season(title) * 401
	if job == "": job = ["bomber", "fighter", "copter"][rng.randi() % 3]
	var good := clampi(maxi(least, int(rng.randf() < 0.35)) + int(rng.randf() < 0.3), 0, 2)
	var full := Galaxy.wing.size() >= Galaxy.MOST_WING
	if full:
		if Galaxy.skill(Galaxy.weakest()) >= 2: return {}
		good = maxi(good, Galaxy.skill(Galaxy.weakest()) + 1)
	var say: String = {"bomber": ["One bomb a run, for tanks, ships and towers", "Two bombs a run", "Three bombs a run, and each breaks up into five"],
		"copter": ["Stays low, with a gunner in each door", "Two missiles at once besides its gunners", "Three missiles at once, and its gunners hit twice as hard"],
		"fighter": ["A steady aim and one missile at a time, for enemy planes", "Two missiles at once", "Three missiles at once, and plasma guns"]}[job][good]
	say += [".  One flare", ".  A light force field, and three flares", ".  A turret, a strong force field, and six flares"][good]
	if full: say += ".  Takes the place of %s" % Galaxy.wing[Galaxy.weakest()].name
	return {"what": "pilot", "name": (Galaxy.SKILLS[good] + ("bomber pilot" if job == "bomber" else "helicopter pilot" if job == "copter" else "dogfighter")).capitalize(), "say": say, "job": job, "good": good, "cost": int((hire() if not full else 320) * [1.0, 2.5, 6.0][good])}


static func arms(least: int) -> int: # dearer with every weapon you own
	return least + 12 * mini(Galaxy.done.size(), 10) + 35 * maxi(Galaxy.weapons.size() - 1, 0)


static func make(title: String) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(title) + season(title) * 977
	var out := []
	var g := Gear.weapon(rng.randi() % 1000000, 1 + Galaxy.done.size())
	out.append({"what": "weapon", "gear": g, "name": g.name, "say": String(g.note), "cost": arms(80) + rng.randi_range(0, 4) * 10})
	var ups := UPGRADES.keys().filter(func(u: String) -> bool: return not UPGRADES[u].has("market") and int(Galaxy.upgrades.get(u, 0)) < levels(u))
	if not ups.is_empty():
		var u: String = ups[rng.randi() % ups.size()]
		var has := int(Galaxy.upgrades.get(u, 0))
		out.append({"what": u, "name": "%s %d" % [UPGRADES[u].name, has + 1], "say": say_of(u, has), "cost": price(u, has)})
	var tip := rumour(rng)
	if Galaxy.wing.size() < Galaxy.MOST_WING and rng.randf() < 0.45: out.append(pilot(title))
	elif tip != "": out.append({"what": "rumour", "name": "A rumour", "say": "Somebody saw something strange, and will say where", "tip": tip, "cost": 25})
	else: out.append(pilot(title) if Galaxy.wing.size() < Galaxy.MOST_WING else {"what": "weapon", "gear": Gear.weapon(rng.randi() % 1000000, 2 + Galaxy.done.size()), "cost": arms(140)})
	# a second upgrade, always one you do not have yet while there is one
	var fresh := UPGRADES.keys().filter(func(u: String) -> bool: return not UPGRADES[u].has("market") and int(Galaxy.upgrades.get(u, 0)) < levels(u) and (out.size() < 2 or out[1].what != u))
	var unseen := fresh.filter(func(u: String) -> bool: return not Galaxy.upgrades.has(u))
	if not unseen.is_empty(): fresh = unseen
	var new_parts := unseen.filter(func(u: String) -> bool: return u in ["rack_missile", "gunner", "shield", "nimble", "radar", "hover"])
	if not new_parts.is_empty(): fresh = new_parts
	if not fresh.is_empty():
		var u: String = fresh[rng.randi() % fresh.size()]
		var has := int(Galaxy.upgrades.get(u, 0))
		out.append({"what": u, "name": "%s %d" % [UPGRADES[u].name, has + 1], "say": say_of(u, has), "cost": price(u, has)})
	for i in out.size():
		var o: Dictionary = out[i]
		if not o.has("name"): o.merge({"name": o.gear.name, "say": o.gear.note})
		o.sold = Galaxy.bought.get("%s %d" % [title, season(title)], []).has(float(i))
	return out


const SHELVES := ["Offers", "Weapons and crew", "Upgrades", "Your plane", "Your weapons", "Jobs", "Under the counter"]

## Everything on sale here, shelf by shelf.
static func stock(s: Campaign.Site) -> Array:
	if s.kind == "smuggler": return Goods.stock(s)
	var out := []
	var star := Galaxy.here
	if not Style.is_market(s):
		out = make(s.title)
		for o: Dictionary in out: o.shelf = 0
	else:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(s.title) + season(s.title) * 977
		var past: Array = Galaxy.bought.get("%s %d" % [s.title, season(s.title)], [])
		var kinds := {}
		for i in 60: # three weapons that work differently
			if kinds.size() == 3: break
			var g := Gear.weapon(rng.randi() % 1000000, 3 + Galaxy.done.size())
			if kinds.has(g.family): continue
			kinds[g.family] = true
			out.append({"what": "weapon", "gear": g, "name": g.name, "say": String(g.note), "cost": arms(130) + rng.randi_range(0, 4) * 10, "shelf": 1})
		for job: String in ["fighter", "bomber", "copter"]: # one of each, and good ones
			var one := pilot(s.title, job, 1)
			if not one.is_empty(): out.append(one.merged({"shelf": 1}))
		var tip := rumour(rng)
		if tip != "": out.append({"what": "rumour", "name": "A rumour", "say": "Somebody saw something strange, and will say where", "tip": tip, "cost": 25, "shelf": 1})
		for o: Dictionary in out:
			o.id = "%s %s" % [o.what, o.name]
			o.sold = past.has(o.id)
		if star < Galaxy.COUNT and Style.great(star):
			var part := Style.part_of(star)
			out.append({"what": "part", "part": part, "name": Style.PARTS[part].name, "say": String(Style.PARTS[part].say), "cost": Style.PARTS[part].cost, "sold": Style.has(part), "shelf": 2, "rare": true})
		var art := taught(star)
		if art != "": out.append({"what": "ability", "ability": art, "name": Gear.ABILITIES[art].name, "say": String(Gear.ABILITIES[art].say), "cost": art_price(), "sold": Galaxy.has(art), "shelf": 2, "rare": true})
		for x: Dictionary in Galaxy.plans: # what you have found the drawings of
			if x.has("gear") and not Galaxy.weapons.any(func(w: Dictionary) -> bool: return w.name == x.gear.name): out.append({"what": "weapon", "gear": x.gear.duplicate(), "id": x.gear.name, "name": x.gear.name, "say": String(x.gear.note), "cost": int(x.cost), "sold": false, "shelf": 1, "rare": true})
			if x.has("ability") and not Galaxy.has(x.ability): out.append({"what": "ability", "ability": x.ability, "name": Gear.ABILITIES[x.ability].name, "say": String(Gear.ABILITIES[x.ability].say), "cost": int(x.cost), "sold": false, "shelf": 2, "rare": true})
			if x.has("plane") and not x.plane in Galaxy.planes: out.append({"what": "hull", "plane": x.plane, "name": "The %s" % Hangar.title(x.plane), "say": String(Hangar.PLANES[x.plane].say), "cost": int(x.cost), "sold": false, "shelf": 3, "rare": true})
		for u: String in UPGRADES:
			var n := int(Galaxy.upgrades.get(u, 0))
			var full := n >= int(UPGRADES[u].get("most", MOST))
			out.append({"what": u, "name": "%s %d" % [UPGRADES[u].name, n if full else n + 1], "say": say_of(u, n), "cost": price(u, n), "sold": full, "shelf": 2})
			if not full and n >= levels(u): out[-1].where = made_at(u)
	if star < Galaxy.COUNT:
		var p := Style.paint(star)
		out.append({"what": "paint", "name": p.name, "say": p.say, "cost": 60, "sold": star in Galaxy.paints, "shelf": 3, "rare": true})
		if Style.is_market(s) and Style.glow_of(star) >= 0:
			var g := Style.glow_of(star)
			out.append({"what": "glow", "number": g, "name": "%s engines" % Style.GLOWS[g][0], "say": "Colours the flame and the glow behind you", "cost": 80, "sold": g in Galaxy.glows, "shelf": 3, "rare": true})
	if not Galaxy.weapons.any(func(w: Dictionary) -> bool: return w.name == Gear.LASER.name):
		out.append({"what": "weapon", "gear": Gear.LASER.duplicate(), "id": "laser", "name": Gear.LASER.name, "say": String(Gear.LASER.note), "cost": 120, "sold": false, "shelf": 1 if Style.is_market(s) else 0})
	if Style.is_market(s) and not Galaxy.weapons.any(func(w: Dictionary) -> bool: return w.name == Gear.SNIPER.name):
		out.append({"what": "weapon", "gear": Gear.SNIPER.duplicate(), "id": "sniper", "name": Gear.SNIPER.name, "say": String(Gear.SNIPER.note), "cost": 650, "sold": false, "shelf": 1, "rare": true})
	if not Galaxy.paints.is_empty() or int(Galaxy.look.get("paint", -1)) == Style.OWN: out.append({"what": "repaint", "name": "Change paint", "say": "Now:  %s" % Style.paint_name(), "cost": 0, "sold": false, "shelf": 3})
	if not Galaxy.planes.is_empty(): out.append({"what": "plane", "name": "Change plane", "say": "Now:  %s.   %s" % [Hangar.title(Hangar.now()), Hangar.PLANES[Hangar.now()].say if Hangar.PLANES.has(Hangar.now()) else "Good at everything"], "cost": 0, "sold": false, "shelf": 3})
	for f: String in Style.FREE: out.append({"what": "own_" + f, "name": Style.FREE[f], "say": "Now:  %s.   Space changes it" % Style.own_name(f) if int(Galaxy.look.get("paint", -1)) == Style.OWN else "Paint the plane your own way", "cost": 0, "sold": false, "shelf": 3})
	if not Galaxy.glows.is_empty(): out.append({"what": "reglow", "name": "Change engines", "say": "Now:  %s" % Style.glow_name(), "cost": 0, "sold": false, "shelf": 3})
	var made := native(star)
	for o: Dictionary in out:
		var less := 0.5 if Powers.deal("sale") else FRIEND if Galaxy.done.has(star) else 1.0
		if o.what in made and int(UPGRADES[o.what].get("most", MOST)) > 0:
			less = minf(less, NATIVE)
			o.local = true
		if less < 1.0 and int(o.cost) > 0: o.cost = maxi(int(o.cost * less / 5.0) * 5, 5)
	return out + rack()


static func art_price() -> int:
	return 260 + 170 * Galaxy.abilities.size()


## All the weapons you own: three fly with you, and here you choose which.
static func rack() -> Array:
	var out := []
	if Galaxy.weapons.size() < 2: return out
	var with := Galaxy.hands()
	for i: int in with + range(Galaxy.weapons.size()).filter(func(x: int) -> bool: return not x in with):
		var g: Dictionary = Galaxy.weapons[i]
		out.append({"what": "fit", "number": i, "name": g.name, "say": String(g.note), "cost": 0, "sold": false, "shelf": 4, "tag": "With you.   Space  store it" if i in with else "Stored.   Space  take it along"})
	return out


## Where something hidden is that you have not found, or "".
static func rumour(rng: RandomNumberGenerator) -> String:
	var known := []
	for s in Galaxy.stars:
		if s.links.is_empty(): continue
		var t: Dictionary = Galaxy.taken.get(s.number, {})
		if s.hollow and not t.has("Hollow"): known.append("The moon of %s is hollow, and something shines inside" % s.title)
		if s.gates and not t.has("Gates"): known.append("Nine old gates still stand at %s" % s.title)
		if Orbit.FOES.has(s.number) and not Galaxy.razed.get(s.number, {}).has(Orbit.NUMBER): known.append("The raiders keep  %s  in orbit over %s.  Whoever brings it down gets %d credits" % [Orbit.FOES[s.number][1], s.title, Orbit.PAY[Orbit.FOES[s.number][0]]])
		if s.number in Orbit.HARBOURS and s.number != Galaxy.here: known.append("%s has a harbour above the clouds.  Fly up, stop beside it, and trade" % s.title)
		if s.odd != "" and not t.has("Odd"): known.append("Something nobody can explain hangs over %s" % s.title)
		var part := Style.part_of(s.number)
		if part != "" and not Style.has(part): known.append("The great market at %s sells  %s:  %s" % [s.title, Style.PARTS[part].name, String(Style.PARTS[part].say).to_lower()])
		if s.city > 0 and not Galaxy.done.has(s.number): known.append("The towers of %s reach the clouds" % s.title)
		var trade := Goods.over(s.number)
		if trade != "" and s.number != Galaxy.here: known.append("The Black Tern was seen over %s.  It never stays long" % s.title if trade == "ship" else "There is a market in the sky at %s, for now.  You did not hear it here" % s.title)
		var art := taught(s.number)
		if art != "" and not Galaxy.has(art): known.append("%s teaches  %s:  %s" % [s.title, Gear.ABILITIES[art].name, String(Gear.ABILITIES[art].say).to_lower()])
	return "" if known.is_empty() else String(known[rng.randi() % known.size()])


## Call every frame. Opens when you have stopped in a town that is not your enemy.
func update(p: Player) -> void:
	var here: Campaign.Site = null
	if p.campaign and (p.flight.mode == Flight.Mode.LANDED or p.campaign.docked) and p.flight.vel.length() < 3.0 and not p.flight.faster and not p.flight.backing:
		for s in p.campaign.sites:
			if p.campaign.mends(s) and not (p.jobs and p.jobs.heist and p.jobs.heist.shut(s)) and (p.campaign.docked == s if s.form == "sunken" or p.campaign.docked else true) and (p.campaign.place(s) - p.war.me()).length() < s.pad * 1.25: here = s
	if p.smugglers and p.smugglers.trading and p.flight.vel.length() < 7.0 and not p.flight.faster: here = p.smugglers.site
	if p.orbit and p.orbit.trading and p.flight.vel.length() < 7.0 and not p.flight.faster: here = p.orbit.site
	if here == site: return
	site = here
	note = ""
	if site:
		jobs = p.jobs
		offers = stock(site) + _jobs()
		pick = 0


var jobs: Jobs

func _jobs() -> Array:
	return jobs.offers(site) if jobs and site.kind == "base" else []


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
	if o.has("where"):
		note = "This level is only made on some worlds.  The nearest is %s" % o.where if o.where != "" else "Nobody makes this level any more"
		return false
	if Galaxy.salvage < int(o.cost):
		note = "%d more credits needed.  Shoot something down" % (int(o.cost) - Galaxy.salvage)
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
			if int(o.number) in Galaxy.hands():
				if not Galaxy.stow(int(o.number)):
					note = "You have to take at least one weapon"
					return false
				note = "%s is stored.  Every town can bring it back" % o.name
			elif Galaxy.hands().size() >= Galaxy.SLOTS:
				note = "You carry %d weapons already.  Store one of them first" % Galaxy.SLOTS
				return false
			else:
				Galaxy.carried.append(int(o.number))
				note = "%s is with you.  E switches weapon in flight" % o.name
		"pilot":
			if p.campaign: p.campaign.bury_wing(true)
			var before := Galaxy.wing.duplicate(true)
			if Galaxy.wing.size() >= Galaxy.MOST_WING:
				var goes := Galaxy.weakest()
				Galaxy.wing.remove_at(goes)
				if p.campaign: p.campaign.new_wing()
			var called := Galaxy.new_pilot(String(o.get("job", "")), int(o.get("good", 0)))
			if called == "": return false
			note = "%s will take off with you" % called
			undo = func() -> void:
				Galaxy.wing = before
				if p.campaign: p.campaign.new_wing()
		"rumour": note = o.tip
		"ability":
			Galaxy.abilities.append(o.ability)
			note = "You know it by heart now"
			undo = func() -> void: Galaxy.abilities.erase(o.ability)
		"hull":
			Galaxy.planes.append(o.plane)
			Galaxy.look.plane = o.plane
			note = "The %s is yours" % Hangar.title(o.plane)
			undo = func() -> void:
				Galaxy.planes.erase(o.plane)
				Galaxy.look.plane = look.get("plane", "")
		"good":
			Galaxy.goods.append(o.good)
			if o.good == "pod": Galaxy.egg = Galaxy.played
			note = "Pleasure doing business.  We never met"
			p.smugglers.sold()
			undo = func() -> void: Galaxy.goods.erase(o.good)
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
		"mission":
			p.missions.take(o.id)
			offers = stock(site) + _jobs()
			pick = mini(pick, offers.size() - 1)
		"drop_mission":
			p.missions.give_up()
			offers = stock(site) + _jobs()
			pick = mini(pick, offers.size() - 1)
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
	var free: bool = o.what in ["repaint", "plane", "reglow", "fit", "job", "drop_job", "mission", "drop_mission"] or String(o.what).begins_with("own_")
	o.sold = not free
	var key := "%s %d" % [site.title, season(site.title)]
	for k: String in Galaxy.bought.keys(): # older offers are gone for good
		if k.begins_with(site.title + " ") and k != key: Galaxy.bought.erase(k)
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


## You started over: what you bought stays bought.
func settle() -> void:
	_log.clear()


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
