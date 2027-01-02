class_name Mercs
extends RefCounted
## Work that the three powers offer a hired gun. Whoever likes you lets you stop the others' transports; whoever counts on
## you pays you to bomb a city of another world, and after the second one that world changes hands.
## A mission is written in its id: merc/<power>/<kind>/<world>/<number>, so that only the id has to be saved.

const WHO := ["marsh", "kessa", "lio"]
const REST := 420.0
const TALK := {
	"convoy": [
		[["marsh", "{name}? Captain Marsh, Concord. %s is moving weapons past us under a white flag. Stop that transport. Politely, if you can."]],
		[["kessa", "Major Kessa, Iron Pact. You fight well, {name}. %s has a transport in the air. I want it on the ground. In pieces is fine."]],
		[["lio", "Lio, from the Sails! {name}, right? %s has something in the air that used to be ours. Could you make it stop flying?"]]],
	"bomb": [
		[["marsh", "I would rather not ask this, {name}. %s runs its war from a city on %s. The Concord wants it silenced. Nobody else can get in."]],
		[["kessa", "%s has a city on %s that feeds its guns. Bomb it, {name}. War is not polite, and it pays well."]],
		[["lio", "{name}, I hate this one. %s is building something nasty in a city on %s. We have asked nicely. Twice. Now we are asking you."]]]}
const END := {
	"convoy": [[["marsh", "Confirmed. The Concord is grateful, and so is its paymaster."]], [["kessa", "Good. Simple, loud and finished. I will have more for you."]], [["lio", "Ha! Did you see their faces? I did not either, but I can imagine."]]],
	"bomb": [[["marsh", "It is done, then. Take the money, {name}. I will write the report so that I can sleep."]], [["kessa", "I watched the smoke from orbit. The Pact does not forget who did this. Neither will they."]], [["lio", "We saw. Thank you. I think. Get out of there before they find somebody to blame, {name}."]]]}


static func is_one(id: String) -> bool:
	return id.begins_with("merc/")


static func make(id: String) -> Dictionary:
	var x := id.split("/")
	if x.size() != 5: return {}
	var p := clampi(int(x[1]), 0, 2)
	var star := int(x[3])
	var foe := Powers.owner(star)
	if foe < 0 or foe == p: foe = (p + 1) % 3 # it has changed hands since
	var said: Array = (TALK[x[2]][p] as Array).duplicate(true)
	var them := String(Powers.ALL[foe].name)
	said[0][1] = said[0][1] % ([them] if x[2] == "convoy" else [them, Galaxy.stars[star].title])
	var hard := Routes.ring(star)
	var out := {"id": id, "who": WHO[p], "power": p, "foe": foe, "kind": x[2], "opens": [], "talk": said, "end": END[x[2]][p], "star": star}
	if x[2] == "convoy":
		out.name = "Stop the transport"
		out.pay = int(150 * (1 + hard) / 2 * Powers.fee(p))
		out.steps = [{"do": "chase", "name": "The transport", "foes": 2, "power": foe}, {"do": "down", "foes": 2 + hard / 2, "power": foe, "talk": [[WHO[p], "Its friends are coming back to look for it."]]}]
	else:
		out.name = "Bomb a city on %s" % Galaxy.stars[star].title
		out.pay = int(380 * (1 + hard) / 2 * Powers.fee(p))
		out.steps = [{"do": "strike", "target": "relay", "guns": 3, "power": foe, "talk": [[WHO[p], "Their air defence talks through one tower. Take that first, and the city cannot call for help."]]},
			{"do": "bombard", "n": 6, "foes": 2 + hard / 2, "power": foe, "by": p, "talk": [[WHO[p], "Now the city. Six big buildings are enough to make the point."]]},
			{"do": "down", "foes": 2 + hard / 2, "power": foe, "ace": "The city's avenger", "talk": [[WHO[p], "You have made somebody very angry. Shake them off."]]}]
	return out


## A world of another power, close by, that you have not made your own.
static func target(p: int) -> int:
	var best := -1
	var low := 1e9
	for s: int in Galaxy.stars[Galaxy.here].links + [Galaxy.here]:
		if s <= 0 or s >= Galaxy.COUNT or not Routes.is_open(s) or Galaxy.done.has(s) or s == Story.star(): continue
		var o := Powers.owner(s)
		var w: Galaxy.Star = Galaxy.stars[s]
		if o < 0 or o == p or w.radius < 5000.0 or w.boss or w.warden or w.serpent: continue
		if (Galaxy.taken.get(s, {}) as Dictionary).values().has("friend"): continue # somebody there trusts you
		var score := float(Powers.regard[o]) - (3.0 if Powers.pressed.has(s) and int(Powers.pressed[s][0]) == p else 0.0) + (0.5 if s == Galaxy.here else 0.0)
		if score < low:
			low = score
			best = s
	return best


## For the job board: at most one from each power.
static func offers(tale: Dictionary) -> Array:
	var out := []
	if not Galaxy.keep and not always: return out
	for p in 3:
		if float(Powers.regard[p]) < 1.0: continue
		if Galaxy.played - float((tale.get("last", {}) as Dictionary).get("merc%d" % p, -1e9)) < REST: continue
		var star := target(p) if float(Powers.regard[p]) >= Powers.WORK else -1
		var id := "merc/%d/%s/%d/%d" % [p, "bomb" if star >= 0 else "convoy", star if star >= 0 else Galaxy.here, int(tale.get("turn", 0))]
		var m := make(id)
		var tag := "Pays %s,  for %s" % [Powers.pays(int(m.pay)), String(Powers.ALL[p].name).replace("The ", "the ")]
		if star >= 0: tag += ".   %s will hate it" % Powers.ALL[int(m.foe)].name
		out.append({"what": "mission", "id": id, "name": "%s:  %s" % [Missions.called(WHO[p]), m.name], "say": Galaxy.named(m.talk[0][1]), "cost": 0, "sold": false, "shelf": 5, "tag": tag})
	return out


static var always := false # for tests


## It is done: who likes you more now, and who less.
static func settle(m: Dictionary) -> void:
	var big: bool = m.kind == "bomb"
	Powers.like(int(m.power), 1.0 if big else 0.5)
	Powers.like(int(m.foe), -1.0 if big else -0.5)
