class_name Story
extends Node3D
## The tale that runs through the galaxy, in eleven acts. Each has its own place and waits there until you come.
## Nothing runs out and nothing is lost: an act that goes wrong is simply there again. What people say is in lines.gd.

const GOLD := Color(1.0, 0.80, 0.30)
const WHO := {
	"tam": ["TAM,  Earth tower", "ffd27a"],
	"sunny": ["SUNNY,  Free Sails", "c77dff"],
	"brakk": ["GENERAL BRAKK,  Iron Pact", "ff7a4a"],
	"oren": ["COMMANDER OREN,  Concord", "5ab4ff"],
	"sand": ["DOCTOR SAND", "7dffb0"],
	"varn": ["CAPTAIN VARN,  Fire Watch", "ff9a5a"],
	"juno": ["JUNO,  carries people", "6fe0ff"],
	"sesk": ["MADAME SESK,  owns things", "ff8fd0"],
	"noor": ["NOOR,  reads stones", "9dffd8"],
	"rook": ["ROOK,  once a marshal", "ffe08a"],
	"vane": ["TIBER VANE,  sells to everybody", "b9ff7a"],
	"sol": ["DOCTOR SOL,  chases storms", "8fb8ff"],
	"quill": ["MAYOR QUILL,  Logaek", "ffb3a0"],
	"fenn": ["OLD FENN,  keeps the gardens", "7de08a"],
	"marsh": ["CAPTAIN MARSH,  Concord", "7fc4ff"],
	"kessa": ["MAJOR KESSA,  Iron Pact", "ff8a5a"],
	"lio": ["LIO,  Free Sails", "d6a0ff"],
}
const ACTS := [
	{"id": "favour", "star": 0, "name": "A small favour", "pay": 120},
	{"id": "train", "star": 26, "name": "The iron train", "pay": 140},
	{"id": "ship", "star": 1, "name": "The black ship", "pay": 200},
	{"id": "walker", "star": 16, "name": "Something walks", "pay": 220},
	{"id": "vault", "star": 18, "name": "The highest tower", "pay": 160},
	{"id": "fall", "star": 3, "via": [16], "name": "The day the sky fell", "pay": 260},
	{"id": "duel", "star": 12, "via": [3, 16], "name": "Into the storm", "pay": 300},
	{"id": "hammer", "star": 0, "name": "The Hammer", "pay": 500},
	{"id": "echo", "star": 17, "via": [10], "name": "What the Hammer was made of", "pay": 420},
	{"id": "seal", "star": 4, "via": [10, 17], "name": "The lock under the sea", "pay": 520},
	{"id": "sleeper", "star": 13, "via": [10, 17, 4], "name": "The Sleeper", "pay": 2500},
]

static var tale := {} # {act, ally}: how far you are, and whom you trusted

var player: Player
var act: Act
var queue: Array = []
var now: Array = [] # [who, what]
var now_for := 0.0
var said_for := 0.0
var hint := 0.0 # seconds that the way to the next act stays on screen
var _wait := 10.0
var _asked := -1e9
var past: Array[Act] = [] # what is left lying about, until you have flown away


static func number() -> int:
	return int(tale.get("act", 0))


static func over() -> bool:
	return number() >= ACTS.size()


## The world where it goes on, or -1.
static func star() -> int:
	return -1 if over() else int(ACTS[number()].star)


## Worlds that let you in because somebody there needs you.
static func wanted() -> Array:
	return [] if over() else [star()] + (ACTS[number()].get("via", []) as Array)


## Is this act due on this world?
static func due(id: String, where: int) -> bool:
	return Galaxy.keep and not over() and ACTS[number()].id == id and star() == where or forced == id


static var forced := "" # for pictures and tests


static func ally() -> String:
	return String(tale.get("ally", "sunny"))


static func other() -> String:
	return "brakk" if ally() == "sunny" else "sunny"


func setup(p: Player) -> void:
	player = p
	hint = 25.0
	_wait = 10.0


func say(list: Array) -> void:
	for x: Array in list: queue.append(x)


func hush() -> void:
	queue.clear()
	now = []


func busy() -> bool:
	return act != null and act.busy()


## Somebody has only just asked for your help here: nothing new begins for a while, so you can see to it.
func fresh() -> bool:
	return act != null and act.ready_ and player.time - _asked < 240.0


## Nothing else is going on.
func idle() -> bool:
	var f := player.flight
	return player.campaign.trouble("story") == "" and f.mode != Flight.Mode.WRECKED and (player.jobs == null or player.jobs.job.is_empty() or act != null and player.jobs.job.has("story"))


func marks() -> Array:
	return act.marks() if act and act.ready_ else []


func line() -> String:
	if over(): return ""
	if act: return act.line() if act.ready_ else ""
	if hint <= 0.0 or Galaxy.here == star(): return ""
	var far := Galaxy.hops(star())
	return "Story      Goes on at the planet %s,  %s.   Press M twice for the stars" % [Galaxy.stars[star()].title, "one jump away" if far == 1 else "%d jumps away" % far]


func crashed() -> void:
	if act: act.crashed()


func _talk(dt: float) -> void:
	if not now.is_empty():
		said_for += dt
		if said_for < now_for: return
		now = []
	if queue.is_empty() or player.flight.mode == Flight.Mode.WRECKED: return
	var next: Array = queue.pop_front()
	now = [next[0], Galaxy.named(next[1])]
	said_for = 0.0
	now_for = 2.4 + String(now[1]).length() * 0.052
	player.sound.chime(1)


func update(dt: float) -> void:
	_talk(dt)
	for a: Act in past.duplicate():
		if a.rest(dt): continue
		past.erase(a)
		a.leave()
		a.queue_free()
	hint = maxf(hint - dt, 0.0)
	if over() or Galaxy.here != star() and forced == "": return
	if act == null:
		_wait -= dt
		if _wait > 0.0 or not idle(): return
		begin()
		return
	if act.ready_ and act.update(dt) == "done": finish()


func begin() -> void:
	var id: String = ACTS[number()].id
	act = (load("res://src/story/act_%s.gd" % id) as GDScript).new()
	act.id = id
	act.story = self
	act.player = player
	act.war = player.war
	act.campaign = player.campaign
	act.frame = player.frame
	add_child(act)
	_asked = player.time
	if int(tale.get("heard", -1)) != number(): say(Lines.open(id)) # not all over again when you try once more
	tale.heard = number()
	await act.begin()
	if act: act.ready_ = true


func finish() -> void:
	var a: Dictionary = ACTS[number()]
	var id: String = a.id
	past.append(act)
	act = null
	Routes.open(int(a.star)) # the way there stays open
	Routes.news.clear()
	tale.act = number() + 1
	forced = ""
	player.earn(int(a.pay), String(a.name))
	if id == "hammer": _thanks()
	player.sound.chime(9)
	say(Lines.close(id))
	hint = 60.0
	_wait = 30.0
	Galaxy.save()


## What your friend leaves you when it is all over.
func _thanks() -> void:
	var g: Dictionary = Gear.FAMILIES["swarm" if ally() == "sunny" else "rail"].duplicate(true)
	if ally() == "sunny": g.merge({"name": "Sunny's Goodbye", "family": "swarm", "note": "three darts at a time, and they never give up", "count": 3, "seek": 3.6, "color": [0.8, 0.45, 1.0]}, true)
	else: g.merge({"name": "The Little Hammer", "family": "rail", "note": "a small piece of the big one", "hurt": 120.0, "every": 0.9, "size": 4.2, "color": [1.0, 0.45, 0.15]}, true)
	Galaxy.learn({"gear": g, "cost": 150})
	player.campaign.say("A blueprint:  %s,  %s.   Great markets build it for you, at a friend's price" % [g.name, g.note], 12.0)


## Begin this act again from the start.
func again() -> void:
	if act == null: return
	act.leave()
	act.queue_free()
	act = null
	_wait = 4.0
