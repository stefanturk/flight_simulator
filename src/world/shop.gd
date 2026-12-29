class_name Shop
extends RefCounted
## Four offers in every town that will have you. Stop there and they come up: A and D choose, Space buys, Up flies on.
## You pay with salvage from what you shoot down. A town has new offers after you settle another place.

const UPGRADES := {
	"armour": {"name": "Armour plates", "say": "Hits hurt 12% less", "cost": 90},
	"engine": {"name": "Engine tuning", "say": "8% more thrust", "cost": 80},
	"loader": {"name": "Quick loader", "say": "Missiles, bombs and flares reload 20% faster", "cost": 80},
	"racks": {"name": "Bigger racks", "say": "Carry one more missile, bomb and flare", "cost": 70, "most": 3},
	"gunner": {"name": "Turret", "say": "A gun on your back that shoots at close planes by itself", "cost": 110, "most": 3},
	"shield": {"name": "Force field", "say": "Takes hits before your hull does, and recharges", "cost": 120, "most": 3},
	"nimble": {"name": "Steering vanes", "say": "Climbs, turns and rolls about 10% tighter", "cost": 80, "most": 3},
}
const MOST := 4 # of each upgrade, unless it says otherwise

var site: Campaign.Site = null
var pick := 0
var offers: Array = [] # [{what, name, say, cost, sold}]
var note := ""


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
	var ups := UPGRADES.keys().filter(func(u: String) -> bool: return int(Galaxy.upgrades.get(u, 0)) < int(UPGRADES[u].get("most", MOST)))
	if not ups.is_empty():
		var u: String = ups[rng.randi() % ups.size()]
		var has := int(Galaxy.upgrades.get(u, 0))
		out.append({"what": u, "name": "%s %d" % [UPGRADES[u].name, has + 1], "say": UPGRADES[u].say, "cost": int(UPGRADES[u].cost) * (has + 1)})
	var tip := rumour(rng)
	if Galaxy.wing.size() < Galaxy.MOST_WING and rng.randf() < 0.45: out.append({"what": "pilot", "name": "A pilot for hire", "say": "Flies with you, and gets better with every kill", "cost": 160 + 80 * Galaxy.wing.size()})
	elif tip != "": out.append({"what": "rumour", "name": "A rumour", "say": "Somebody saw something strange, and will say where", "tip": tip, "cost": 25})
	else: out.append({"what": "pilot", "name": "A pilot for hire", "say": "Flies with you, and gets better with every kill", "cost": 160 + 80 * Galaxy.wing.size()} if Galaxy.wing.size() < Galaxy.MOST_WING else {"what": "weapon", "gear": Gear.weapon(rng.randi() % 1000000, 2 + Galaxy.done.size()), "cost": 130})
	# a second upgrade, always one you do not have yet while there is one
	var fresh := UPGRADES.keys().filter(func(u: String) -> bool: return int(Galaxy.upgrades.get(u, 0)) < int(UPGRADES[u].get("most", MOST)) and (out.size() < 2 or out[1].what != u))
	var unseen := fresh.filter(func(u: String) -> bool: return not Galaxy.upgrades.has(u))
	if not unseen.is_empty(): fresh = unseen
	var new_parts := unseen.filter(func(u: String) -> bool: return u in ["racks", "gunner", "shield", "nimble"])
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
		if s.city > 0 and not Galaxy.done.has(s.number): known.append("The towers of %s reach the clouds" % s.title)
	return "" if known.is_empty() else String(known[rng.randi() % known.size()])


## Call every frame. Opens when you have stopped in a town that is not your enemy.
func update(p: Player) -> void:
	var here: Campaign.Site = null
	if p.campaign and (p.flight.mode == Flight.Mode.LANDED or p.campaign.docked) and p.flight.vel.length() < 3.0 and not p.flight.faster and not p.flight.backing and p.campaign.raid() == null:
		for s in p.campaign.sites:
			if p.campaign.mends(s) and (p.campaign.docked == s if s.form == "sunken" or p.campaign.docked else true) and (p.campaign.place(s) - p.war.me()).length() < s.pad * 1.25: here = s
	if here == site: return
	site = here
	note = ""
	if site:
		offers = make(site.title)
		pick = 0


func move(by: int) -> void:
	pick = posmod(pick + by, offers.size())
	note = ""


## Buys what is chosen. True if it worked.
func buy(p: Player) -> bool:
	if site == null: return false
	var o: Dictionary = offers[pick]
	if o.sold: return false
	if Galaxy.salvage < int(o.cost):
		note = "%d more salvage needed.  Shoot something down" % (int(o.cost) - Galaxy.salvage)
		return false
	match String(o.what):
		"weapon":
			Galaxy.weapons.append(o.gear)
			Galaxy.using = Galaxy.weapons.size() - 1
			note = "%s is fitted.   E switches back" % o.name
		"pilot":
			var called := Galaxy.new_pilot()
			if called == "": return false
			note = "%s will take off with you" % called
		"rumour": note = o.tip
		_:
			Galaxy.upgrades[o.what] = int(Galaxy.upgrades.get(o.what, 0)) + 1
			note = "Fitted"
	Galaxy.salvage -= int(o.cost)
	o.sold = true
	var key := "%s %d" % [site.title, stage()]
	for k: String in Galaxy.bought.keys(): # older offers are gone for good
		if not k.ends_with(" %d" % stage()): Galaxy.bought.erase(k)
	(Galaxy.bought.get_or_add(key, []) as Array).append(float(pick))
	p.take_gear()
	Galaxy.save()
	return true
