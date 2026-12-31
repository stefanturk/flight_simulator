class_name Missions
extends Node3D
## People you get to know. Each has a string of missions that leads from world to world, and the more you have done for
## them the more they trust you with: lanes to new worlds, drawings, dealers. One mission at a time. None can be lost:
## if a step goes wrong it is simply there again.

const LIST := [
	# ---- Captain Varn, the Fire Watch
	{"id": "varn1", "who": "varn", "star": 26, "name": "Kashuth is burning", "opens": [16], "pay": 120,
		"talk": [["varn", "You fly? Good. Captain Varn, Fire Watch. A town here is on fire and my two water planes are scrap."], ["varn", "Skim the sea until your tank is full. Then let it go over the flames."]],
		"steps": [{"do": "douse", "n": 4}],
		"end": [["varn", "Every roof you saved has a family under it. I have a friend at the Udkalios gate. Consider yourself cleared."]]},
	{"id": "varn2", "who": "varn", "star": 27, "trust": 1, "name": "Fire from the sky", "opens": [20], "pay": 220,
		"talk": [["varn", "No lightning, no raiders, no gas line. It started on nine roofs in the same second."], ["varn", "Put it out. Then find me the thing that lit it. It will have come down in the hills."]],
		"steps": [{"do": "douse", "n": 6}, {"do": "scan", "n": 1, "look": "wreck", "name": "What fell in the hills"}],
		"end": [["varn", "That is a lens. A piece of a mirror as wide as a town. There is another one over Udgaos, and it still works."], ["varn", "Here is the lane. And something from our workshop. We call it the Firebreak."]], "gift": "firebreak"},
	{"id": "varn3", "who": "varn", "star": 20, "trust": 2, "name": "Put out the second sun", "opens": [], "pay": 480,
		"talk": [["varn", "There it is. Six motors keep it pointed. I have waited eleven years to see it fall."]],
		"steps": [{"do": "giant"}],
		"end": [["varn", "My first station was under a mirror like that one. Thank you. That is all. Thank you."]], "gift": "hull"},
	# ---- Juno, who carries people
	{"id": "juno1", "who": "juno", "star": 2, "name": "Stranded", "opens": [9], "pay": 90,
		"talk": [["juno", "Anyone? This is Juno. I carry people. Today I am people. My ship is in two halves and the beacon is all I have left."], ["juno", "Land beside me? I will make it worth the fuel."]],
		"steps": [{"do": "pick", "name": "Juno's beacon"}, {"do": "drop", "who": "Juno"}],
		"end": [["juno", "Solid ground! You fly like you mean it. Take my lane to Orliek. I will have work for you there."]]},
	{"id": "juno2", "who": "juno", "star": 9, "trust": 1, "name": "The quiet passenger", "opens": [27], "pay": 200,
		"talk": [["juno", "One passenger, no name, no luggage. Somebody wants them dead, so expect company."], ["juno", "Pick them up in the open, then drop them at Mugais. They will show you the lane from there."]],
		"steps": [{"do": "pick", "name": "The passenger", "foes": 2}, {"do": "drop", "star": 2, "who": "your passenger"}],
		"end": [["juno", "You know who that was? A judge. The last honest one in the middle worlds. Vesthekaek will not forget you."]], "gift": "long_burn"},
	{"id": "juno3", "who": "juno", "star": 9, "trust": 1, "after": "juno1", "name": "The drowned buoy", "opens": [21], "pay": 160,
		"talk": [["juno", "Hear that ping? A lane buoy. It went down off this coast nine years ago and it has been calling ever since."], ["juno", "Dive, get close, and hold still until it answers."]],
		"steps": [{"do": "dive", "name": "The buoy"}],
		"end": [["juno", "It answered! Mushugaum is back on the map. There are gardens there. Go and see them."]]},
	{"id": "juno4", "who": "juno", "star": 3, "trust": 3, "name": "The last ones out", "opens": [], "pay": 420,
		"talk": [["juno", "The city is gone, but there are still people in the hills. Three camps, and winter is coming."], ["juno", "I cannot do it alone. Will you?"]],
		"steps": [{"do": "pick", "name": "The first camp", "seed": 1}, {"do": "pick", "name": "The second camp", "seed": 2, "foes": 2}, {"do": "pick", "name": "The last camp", "seed": 3, "foes": 3}, {"do": "drop", "star": 21, "who": "everyone"}],
		"end": [["juno", "Forty one people. I counted twice. They have planted something for you in the gardens."]], "gift": "graze"},
	# ---- Madame Sesk, who owns things
	{"id": "sesk1", "who": "sesk", "star": 18, "name": "A matter of charts", "opens": [24], "pay": 150,
		"talk": [["sesk", "Do sit down, pilot. My name is Sesk. I buy things that are not for sale."], ["sesk", "There are charts on the tallest roof in town. Fly in low, take them, and bring them to me. If they see you, we have never met."]],
		"steps": [{"do": "steal"}],
		"end": [["sesk", "Lovely. I will keep the originals, and you may keep Bramo."], ["sesk", "One more kindness. I know where the Black Tern and the Night Market are. From now on, so does your map."]]},
	{"id": "sesk2", "who": "sesk", "star": 24, "trust": 1, "name": "The other half", "opens": [8], "pay": 260,
		"talk": [["sesk", "Charts have two halves. The second is here, and they have been told to expect somebody."], ["sesk", "I did tell them that. It keeps the price up. Do try not to be shot."]],
		"steps": [{"do": "steal"}, {"do": "down", "foes": 3, "ace": "The collector"}],
		"end": [["sesk", "And alive, too. Quirais is yours. So are these drawings, which I stole myself, a long time ago."]], "gift": "hull"},
	{"id": "sesk3", "who": "sesk", "star": 27, "trust": 2, "with": ["noor", 2], "name": "The glass heart", "opens": [], "pay": 1400,
		"talk": [["sesk", "One last job, and the only one I ever wanted. The archivist Noor tells me you can be trusted with old things."], ["noor", "Please do not let Sesk drop it."], ["sesk", "It is kept on the highest tower of Vesthekaek. Every police plane on this world will come. Bring it to me."]],
		"steps": [{"do": "steal", "stars": 5}, {"do": "drop", "star": 24, "who": "the glass heart"}],
		"end": [["sesk", "It belonged to my mother. They took it when they took our world. What? Did you think that it was about the money?"], ["sesk", "It is also about the money. Here."]]},
	# ---- Noor, who reads stones
	{"id": "noor1", "who": "noor", "star": 15, "name": "Three stones", "opens": [10], "pay": 110,
		"talk": [["noor", "You are not from the academy. Good. They stopped reading my letters. I am Noor, and I study whoever was here before us."], ["noor", "Three stones stand on this little world. Fly close to each and let your lights fall on it. I will read."]],
		"steps": [{"do": "scan", "n": 3, "look": "stone", "name": "Old stone"}],
		"end": [["noor", "It is a map. Not of this world. Of the lanes! They did not find the lanes, pilot. They built them."]]},
	{"id": "noor2", "who": "noor", "star": 10, "trust": 1, "name": "They were afraid", "opens": [17], "pay": 240,
		"talk": [["noor", "The same hand, but the writing is different. Hurried. Two more stones, and something still guards them."]],
		"steps": [{"do": "scan", "n": 2, "look": "stone", "name": "Old stone", "foes": 3}],
		"end": [["noor", "It says: we closed the doors behind us. It says: do not wake it. I would like to know what it is."], ["noor", "They could step out of the way of light itself. I have drawn how. Perhaps somebody can teach it to your ship."]], "gift": "phase"},
	{"id": "noor3", "who": "noor", "star": 17, "trust": 2, "name": "The sunken door", "opens": [4], "pay": 340,
		"talk": [["noor", "The last door is under this sea. No one has seen it for ten thousand years. I am trying to be calm about it."]],
		"steps": [{"do": "dive", "name": "The door"}, {"do": "down", "foes": 4}],
		"end": [["noor", "Quithesk. One world, all ocean, right beside the core. They hid the key where nobody would swim."]], "gift": "choir"},
	# ---- Marshal Rook, who hunts
	{"id": "rook1", "who": "rook", "star": 1, "name": "A name on a list", "opens": [19], "pay": 140,
		"talk": [["rook", "Rook. Marshal, once. The badge is gone but I kept the list."], ["rook", "The first name on it is here, with two friends. Bring them down and I will open the lane to Ethshu."]],
		"steps": [{"do": "down", "foes": 2, "ace": "Vash the Quick"}],
		"end": [["rook", "One name less. You did not even ask what they had done. Next time, ask."]]},
	{"id": "rook2", "who": "rook", "star": 19, "trust": 1, "name": "The second name", "opens": [], "pay": 260,
		"talk": [["rook", "Mirel Oss. Sold a hospital ship to the raiders, with the patients aboard. There. Now you know."]],
		"steps": [{"do": "down", "foes": 4, "ace": "Mirel Oss"}],
		"end": [["rook", "I was aboard that ship. I have a drawing for you. I will not need it if you keep flying like that."]], "gift": "warrant"},
	{"id": "rook3", "who": "rook", "star": 6, "trust": 2, "name": "The last name", "opens": [23], "pay": 520,
		"talk": [["rook", "The last one trained me. Taught me the badge, the list, all of it. Then sold us both."], ["rook", "They will come with everything. So will I."]],
		"steps": [{"do": "down", "foes": 5, "ace": "Marshal Teague", "help": 2}],
		"end": [["rook", "It is a strange thing, an empty list. Zeran is open. And if you ever need a wing, you call me."]], "gift": "salvo"},
	{"id": "rook4", "who": "rook", "star": 23, "trust": 3, "name": "The Iron Moon", "opens": [], "pay": 1500,
		"talk": [["rook", "Teague did not sell us to a person. It was to that. The Iron Moon. It buys marshals, and it breaks them up for parts."], ["rook", "I wrote one more name on the list."]],
		"steps": [{"do": "giant"}],
		"end": [["rook", "Listen. Every channel on Zeran is talking at once. They have not dared to for thirty years. That is what we were for."]]},
	# ---- Juno and Noor again, further in
	{"id": "juno5", "who": "juno", "star": 8, "trust": 2, "name": "Someone who wants out", "opens": [], "pay": 460,
		"talk": [["juno", "Quirais builds the raiders' engines. The one who draws them has had enough, and is standing in a field with a suitcase."], ["juno", "They know. Be quick."]],
		"steps": [{"do": "pick", "name": "The engineer", "foes": 4}, {"do": "drop", "star": 14, "who": "the engineer"}],
		"end": [["juno", "They asked what you fly, and then they drew this on my window. I had to give them the window."]], "gift": "hull"},
	{"id": "noor4", "who": "noor", "star": 11, "trust": 3, "name": "The last crew", "opens": [], "pay": 800,
		"talk": [["noor", "That dead ship is one of theirs. A builder ship. Two pieces of it fell, and pieces remember. Hold your lights on them for me?"]],
		"steps": [{"do": "scan", "n": 2, "look": "wreck", "name": "A piece of the dead ship", "foes": 4}],
		"end": [["noor", "Eleven of them stayed. They cut the lane to the core from the inside, so that it could not follow. They knew they would not get home."], ["noor", "Their weapon still worked. I have drawn it. I would like it to be used once more, against the right thing."]], "gift": "farlance"},
	# ---- Tiber Vane, who sells to everybody
	{"id": "vane1", "who": "vane", "star": 7, "name": "The last mile", "opens": [], "pay": 260,
		"talk": [["vane", "Tiber Vane. Whatever it is, I sell it. What I lack is somebody fast enough to deliver it."], ["vane", "Eight rings between the towers. The clock starts at the first. My last pilot took too long, and too much of a wall."]],
		"steps": [{"do": "race", "time": 70.0}],
		"end": [["vane", "Beautiful. I will tell the Black Tern and the Night Market that you are with me. They will show you the good shelf, at my price."]]},
	{"id": "vane2", "who": "vane", "star": 25, "trust": 1, "name": "The house always wins", "opens": [], "pay": 1900,
		"talk": [["vane", "The richest rock in the galaxy, and every credit of it is watched. I sold them the locks. Naturally I kept a copy of the plans."]],
		"steps": [{"do": "steal", "stars": 4}],
		"end": [["vane", "Do you know what I will do with my half? Buy better locks, and sell them to Munovi. Business, pilot!"]], "gift": "spite"},
	# ---- Doctor Sol, who chases storms
	{"id": "sol1", "who": "sol", "star": 22, "name": "Into the eye", "opens": [12], "pay": 280,
		"talk": [["sol", "You are flying in this? On purpose? Wonderful! Doctor Sol. I need somebody inside a tornado, and my insurance says it cannot be me."], ["sol", "One is forming now. Fly into it, and let it carry you for a few seconds. My instruments are already in your wing. I hope you do not mind."]],
		"steps": [{"do": "storm"}],
		"end": [["sol", "These storms do not end because something is feeding them. The same thing happens on Brathelin, and there it is worse. I will send you the lane!"]], "gift": "sling"},
	{"id": "sol2", "who": "sol", "star": 12, "trust": 1, "name": "The top of the weather", "opens": [], "pay": 460,
		"talk": [["sol", "I have been reading storms from below. That is like reading a book through the cover. Go up. All the way, to where the sky turns black."]],
		"steps": [{"do": "high"}, {"do": "storm"}],
		"end": [["sol", "It is a machine! There is a machine under this world, breathing. Somebody built weather to hide behind."], ["sol", "I have caught a little of it in a bottle. Do not drop the bottle."]], "gift": "stormglass"},
	# ---- Mayor Quill, whose city never sleeps
	{"id": "quill1", "who": "quill", "star": 14, "name": "Bread", "opens": [], "pay": 300,
		"talk": [["quill", "Nine million people, pilot, and food for two days. The freighters will not fly while raiders wait on the approach."], ["quill", "One captain has said yes. Stay close to that ship, and bring it home."]],
		"steps": [{"do": "guard", "foes": 3, "name": "The grain ship"}],
		"end": [["quill", "They are cheering in the streets. For bread! I will remember who brought it."]], "gift": "echo"},
	{"id": "quill2", "who": "quill", "star": 5, "trust": 1, "name": "The Grindstone", "opens": [], "pay": 900,
		"talk": [["quill", "You asked where the raiders on our approach come from. Look up. They call it the Grindstone. It has eaten forty of my ships."]],
		"steps": [{"do": "giant"}],
		"end": [["quill", "The harbour bell has rung forty times today. Once for each ship. Then the children went on ringing it for you."]], "gift": "hull"},
	# ---- Old Fenn, who keeps the gardens
	{"id": "fenn1", "who": "fenn", "star": 21, "name": "The old one in the bay", "opens": [], "pay": 320,
		"talk": [["fenn", "Something very old lives in these waters. My family has fed it for six hundred years. Now hunters have come to sell it by the metre."], ["fenn", "Drive them off. Then go down and see whether it still sings."]],
		"steps": [{"do": "down", "foes": 3, "ace": "Harrow the hunter"}, {"do": "dive", "name": "Where it sleeps"}],
		"end": [["fenn", "It sang. You heard it too, I can tell. It skims the waves without a sound, you know. Watch it, and learn."]], "gift": "skim"},
]
## These come up again and again, on any world, once somebody knows you.
const AGAIN := [
	{"id": "watch", "who": "varn", "trust": 1, "name": "Fire Watch", "opens": [], "pay": 90,
		"talk": [["varn", "Another roof, another town. You know the work. Water from the sea, then over the flames."]],
		"steps": [{"do": "douse", "n": 5}],
		"end": [["varn", "Out. Well done. Go and dry your wings."]]},
	{"id": "fare", "who": "juno", "trust": 1, "name": "A passenger", "opens": [], "pay": 80,
		"talk": [["juno", "Somebody is stuck out in the open with a beacon and no ship. I know how that feels. Would you?"]],
		"steps": [{"do": "pick", "name": "Your passenger"}, {"do": "drop", "who": "your passenger"}],
		"end": [["juno", "They say that you fly like you are being chased. I said that you usually are."]]},
	{"id": "fare2", "who": "juno", "trust": 2, "name": "A passenger in trouble", "opens": [], "pay": 150,
		"talk": [["juno", "This one has company. Somebody does not want them picked up. So naturally I thought of you."]],
		"steps": [{"do": "pick", "name": "Your passenger", "foes": 2}, {"do": "drop", "who": "your passenger"}],
		"end": [["juno", "Safe and sound, and only a little green."]]},
]
const REST := 600.0 # seconds played before the same one comes up again
const TITLES := ["", "knows you", "trusts you", "is a friend", "would fly into a sun for you"]

static var tale := {} # {trust: {who: n}, done: [ids], now: id, step: n}

var player: Player
var step: Errand
var _hint := 20.0
var _tick := 0.0
var _wait := 0.0


func setup(p: Player) -> void:
	player = p


static func find(id: String) -> Dictionary:
	for m: Dictionary in LIST + AGAIN: if m.id == id: return m
	return {}


static func trust(who: String) -> int:
	return int((tale.get("trust", {}) as Dictionary).get(who, 0))


static func over(id: String) -> bool:
	return id in (tale.get("done", []) as Array)


static func current() -> Dictionary:
	return find(String(tale.get("now", "")))


## May you take this one now?
static func ready_for(m: Dictionary) -> bool:
	if over(m.id) or trust(m.who) < int(m.get("trust", 0)): return false
	if m.has("with") and trust(m["with"][0]) < int(m["with"][1]): return false
	return not m.has("after") or over(m.after)


## What waits for you on a world.
static func at(star: int) -> Array:
	return LIST.filter(func(m: Dictionary) -> bool: return int(m.star) == star and ready_for(m))


static func now_step() -> Dictionary:
	var m := current()
	return {} if m.is_empty() else m.steps[clampi(int(tale.get("step", 0)), 0, m.steps.size() - 1)]


## The world where the mission goes on, or -1.
static func star() -> int:
	return -1 if current().is_empty() else int(now_step().get("star", current().get("star", tale.get("where", Galaxy.here))))


static func called(who: String) -> String:
	return String(Story.WHO[who][0]).get_slice(",", 0).capitalize()


## For the job board of any town on this world.
func offers() -> Array:
	var out := []
	var m := current()
	if not m.is_empty(): return [{"what": "drop_mission", "name": "Give up:  %s" % m.name, "say": "%s will ask you again" % called(m.who), "cost": 0, "sold": false, "shelf": 5}]
	for x: Dictionary in at(Galaxy.here):
		var tag := "Pays %s" % Powers.pays(int(x.pay))
		if not (x.opens as Array).is_empty(): tag += ",  opens %s" % Galaxy.stars[x.opens[0]].title
		out.append({"what": "mission", "id": x.id, "name": "%s:  %s" % [called(x.who), x.name], "say": String(x.talk[0][1]), "cost": 0, "sold": false, "shelf": 5, "tag": tag, "rare": true})
	var some := AGAIN.filter(func(x: Dictionary) -> bool: return trust(x.who) >= int(x.trust) and Galaxy.played - float((tale.get("last", {}) as Dictionary).get(x.id, -1e9)) > REST)
	if some.is_empty(): return out
	var y: Dictionary = some[(Shop.era() + Galaxy.here) % some.size()] # another one after a while
	if y.id != "watch" or player.campaign.sites.any(func(s: Campaign.Site) -> bool: return s.kind == "port"): # no sea, no water
		out.append({"what": "mission", "id": y.id, "name": "%s:  %s" % [called(y.who), y.name], "say": String(y.talk[0][1]), "cost": 0, "sold": false, "shelf": 5, "tag": "Pays %s" % Powers.pays(pay(y))})
	return out


static func pay(m: Dictionary) -> int:
	return int(m.pay) * (1 if m.has("star") else (1 + Routes.grade()) / 2)


func take(id: String) -> void:
	tale.now = id
	tale.step = 0
	tale.where = Galaxy.here
	tale.turn = int(tale.get("turn", 0)) + 1
	_say(find(id).talk)
	_clear()
	_wait = 1.0
	Galaxy.save()


func give_up() -> void:
	tale.now = ""
	_clear()
	Galaxy.save()


func _clear() -> void:
	if step:
		step.leave()
		step.queue_free()
	step = null


func _say(list: Array) -> void:
	if player.story: player.story.say(list)


func busy() -> bool:
	return step != null and step.busy()


func marks() -> Array:
	return step.marks() if step and step.ready_ else []


func line() -> String:
	var m := current()
	if m.is_empty(): return ""
	var t := "%s:  %s" % [called(m.who), m.name]
	if star() != Galaxy.here: return t + "      Fly to %s" % Galaxy.stars[star()].title
	return t + ("      " + step.line() if step and step.ready_ else "")


func update(dt: float) -> void:
	_tick -= dt
	if _tick <= 0.0:
		_tick = 1.0
		Routes.check()
		_tell()
	_hints(dt)
	if current().is_empty() or star() != Galaxy.here: return
	if step == null:
		_wait -= dt
		if _wait <= 0.0: _begin()
		return
	if step.ready_ and step.update(dt) == "done": _next()


func _begin() -> void:
	step = Errand.new()
	step.missions = self
	step.story = player.story
	step.player = player
	step.war = player.war
	step.campaign = player.campaign
	step.frame = player.frame
	step.what = now_step()
	step.id = "%s %d" % [current().id, int(tale.step)] + ("" if current().has("star") else " %d" % int(tale.get("turn", 0))) # somewhere else each time
	add_child(step)
	var mine := step
	await mine.begin()
	if is_instance_valid(mine) and mine == step: mine.ready_ = true


func _next() -> void:
	var m := current()
	_clear()
	_wait = 1.0
	tale.step = int(tale.step) + 1
	player.sound.chime(5)
	if int(tale.step) < (m.steps as Array).size():
		Galaxy.save()
		return
	tale.now = ""
	if m.has("star"):
		(tale.get_or_add("done", []) as Array).append(m.id)
		var t: Dictionary = tale.get_or_add("trust", {})
		t[m.who] = trust(m.who) + 1
	else: (tale.get_or_add("last", {}) as Dictionary)[m.id] = Galaxy.played
	_say(m.end)
	player.earn(pay(m) * Powers.double(), String(m.name))
	player.sound.chime(9)
	for s: int in m.opens: Routes.open(s)
	var drawn := gift(m.gift) if m.has("gift") else ""
	if drawn != "": player.campaign.say(drawn, 11.0)
	Galaxy.save()


## A drawing. Great markets build it, for money.
static func gift(what: String) -> String:
	var p := {}
	match what:
		"firebreak": p = {"gear": _gun("scatter", {"name": "Firebreak", "note": "a wall of cold foam. It hits like one, too", "hurt": 7.5, "count": 12, "spread": 0.03, "color": [0.7, 0.95, 1.0]}), "cost": 420}
		"choir": p = {"gear": _gun("pulse", {"name": "The Choir", "note": "made by whoever built the lanes. It hums before it fires", "hurt": 27.0, "speed": 820.0, "wide": 9.0, "color": [0.45, 1.0, 0.85]}), "cost": 900}
		"warrant": p = {"gear": _gun("rail", {"name": "The Warrant", "note": "one name, one round", "hurt": 105.0, "every": 1.0, "size": 3.8, "color": [1.0, 0.85, 0.4]}), "cost": 700}
		"stormglass": p = {"gear": _gun("pulse", {"name": "Stormglass", "note": "a little weather in a bottle, thrown very hard", "hurt": 19.0, "every": 0.24, "speed": 1100.0, "wide": 6.0, "color": [0.55, 0.65, 1.0]}), "cost": 780}
		"farlance": p = {"gear": _gun("rail", {"name": "The Eleventh", "note": "built by a crew that did not go home", "hurt": 82.0, "every": 0.55, "speed": 3000.0, "size": 3.2, "color": [0.4, 1.0, 0.9]}), "cost": 1600}
		"hull":
			if Hangar.wanted() == "": return ""
			p = {"plane": Hangar.wanted(), "cost": 900}
		_: p = {"ability": what, "cost": 420}
	return "A drawing:  %s.   Great markets can build it for you" % Galaxy.learn(p)


static func _gun(family: String, x: Dictionary) -> Dictionary:
	var g: Dictionary = Gear.FAMILIES[family].duplicate(true)
	g.erase("nouns")
	g.family = family
	g.merge(x, true)
	return g


## A lane has opened.
func _tell() -> void:
	if Routes.news.is_empty() or player.campaign.said_for > 3.0: return
	var s: int = Routes.news.pop_front()
	player.campaign.say("THE WAY TO  %s  IS OPEN.     %s" % [Galaxy.stars[s].title.to_upper(), Galaxy.stars[s].clue], 10.0)
	player.sound.chime(8)


## Somebody here is looking for you.
func _hints(dt: float) -> void:
	_hint -= dt
	if _hint > 0.0 or not current().is_empty() or player.campaign.said_for > 0.0 or not player.campaign.calm_enough(): return
	var here := at(Galaxy.here)
	_hint = 200.0
	if here.is_empty(): return
	if player.war.locals_hostile: # nobody will let you land here, so they call you
		take(here[0].id)
		return
	player.campaign.say("Radio:  %s is looking for a pilot.   Land in any town here" % called(here[0].who), 9.0)
