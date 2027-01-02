class_name Routes
extends RefCounted
## Where the worlds lie, which lanes join them, and what opens each one. Home is out on the rim; the nearer the core,
## the older and stronger everything gets. Five worlds are open from the start. Every other one has its own way in.

const RINGS := ["Earth", "The rim", "The middle worlds", "The deep", "The core"]
## star -> [ring, angle, distance from the core, height]
const SPOTS := {
	0: [0, 180, 1.00, 0.00],
	18: [1, 166, 0.86, 0.07], 26: [1, 184, 0.83, -0.07], 1: [1, 196, 0.82, 0.10], 2: [1, 209, 0.93, -0.05], 15: [1, 152, 0.95, -0.08],
	7: [2, 147, 0.74, 0.13], 24: [2, 157, 0.63, -0.08], 22: [2, 173, 0.69, -0.17], 16: [2, 184, 0.62, 0.08], 19: [2, 204, 0.63, -0.09],
	14: [2, 215, 0.73, 0.15], 9: [2, 229, 0.82, 0.04], 21: [2, 243, 0.70, -0.12], 10: [2, 131, 0.86, 0.06], 27: [2, 225, 0.56, -0.02],
	8: [3, 140, 0.47, -0.06], 12: [3, 165, 0.43, 0.14], 5: [3, 188, 0.42, -0.13], 6: [3, 206, 0.41, 0.17], 3: [3, 217, 0.36, 0.02],
	20: [3, 244, 0.44, -0.12], 17: [3, 113, 0.62, -0.07],
	4: [4, 96, 0.36, -0.06], 25: [4, 140, 0.22, 0.10], 23: [4, 190, 0.17, 0.13], 11: [4, 252, 0.22, -0.08], 13: [4, 40, 0.10, 0.02],
}
const LANES := [[0, 18], [0, 26], [0, 1], [0, 2], [0, 15], [18, 26], [18, 7], [18, 24], [26, 1], [26, 16], [26, 22], [1, 19], [1, 14], [2, 9], [2, 14],
	[15, 10], [15, 7], [16, 5], [16, 3], [16, 22], [7, 24], [24, 8], [22, 12], [19, 14], [19, 6], [9, 27], [9, 21], [27, 3], [27, 20], [21, 20], [10, 17],
	[3, 12], [3, 13], [12, 23], [5, 11], [5, 6], [8, 25], [17, 4], [6, 23], [20, 11], [4, 13], [23, 13], [11, 13], [25, 13]]
const UNFRIENDLY := [22, 10, 5, 6, 8, 17, 20, 11, 23, 25]

## What opens a world. "mission": see missions.gd. "story": somebody there needs you. The rest is checked in met().
const WAYS := {
	16: {"by": "mission", "say": "Captain Varn of the Fire Watch can clear you.   Kashuth is burning, and Varn is short of pilots"},
	9: {"by": "mission", "say": "Juno knows the lane.   Juno is stranded somewhere on Mugais"},
	10: {"by": "mission", "say": "The lane is written in old stone on Talraar.   Noor can read it"},
	19: {"by": "mission", "say": "Marshal Rook holds the lane closed.   A killer is hiding on Loshuis"},
	24: {"by": "mission", "say": "Its charts are locked up on Quikan.   Madame Sesk would like to have them too"},
	7: {"by": "buy", "cost": 450, "say": "Everything is for sale on Narmois, and so is the way in"},
	14: {"by": "settle", "say": "They only open to somebody who is trusted.   Make friends of one whole world"},
	22: {"by": "raze", "star": 26, "n": 2, "say": "Raiders on Kashuth jam the lane.   Destroy two of their outposts there"},
	27: {"by": "mission", "say": "Juno has a passenger for Vesthekaek, waiting on Orliek"},
	21: {"by": "dive", "say": "The lane buoy sank off Orliek years ago.   Juno has heard it ping"},
	12: {"by": "trust", "say": "One of the three powers has to trust you:  win battles for the same side.   Or help Doctor Sol on Lonosk"},
	3: {"by": "worlds", "n": 3, "say": "Udrath is under guard.   Settle three worlds, or wait until somebody there asks for you"},
	5: {"by": "orbit", "star": 16, "say": "The Burning Glass over Udkalios watches this lane.   Bring it down"},
	6: {"by": "battles", "n": 4, "say": "Narviraum opens only to veterans.   Win four battles, anywhere, for anyone"},
	8: {"by": "mission", "say": "Sesk has a second job for you, on Bramo"},
	17: {"by": "mission", "say": "Noor is waiting among the ruins on Xetheek"},
	20: {"by": "mission", "say": "Something set Vesthekaek alight from above.   Varn is there, and wants to know who"},
	4: {"by": "mission", "say": "Something under the sea of Xenokaos still knows the way.   Noor will tell you where to dive"},
	11: {"by": "orbit", "star": 5, "say": "The Grindstone over Ishmoum lies across this lane.   Break it"},
	23: {"by": "mission", "say": "Rook is hunting on Narviraum, and needs a second pilot"},
	25: {"by": "buy", "cost": 3500, "say": "The richest world there is.   It lets in anybody who can afford it"},
	13: {"by": "story", "say": "No lane leads into the core.   Something there has been asleep for a very long time"},
}
static var opened: Array = [] # the worlds you have opened
static var forced := 0 # grade=N, for tests
static var news: Array = [] # opened just now, to be told


static func ring(star: int) -> int:
	return int(SPOTS[star][0]) if SPOTS.has(star) else 4


## How hard this world is, from 1 on the rim to 4 in the core. Tests that keep no game are always on the rim.
static func grade() -> int:
	return forced if forced > 0 else maxi(ring(Galaxy.here), 1) if Galaxy.keep else 1


static func is_open(star: int) -> bool:
	if not Galaxy.keep or star >= Galaxy.COUNT: return true
	return ring(star) <= 1 or star in opened or star == Galaxy.here or Galaxy.done.has(star) or star in Story.wanted()


static func open(star: int) -> bool:
	if star < 0 or ring(star) <= 1 or star in opened: return false
	opened.append(star)
	news.append(star)
	return true


## Can you see it on the map, or is it only a light in the dark?
static func known(star: int) -> bool:
	if is_open(star): return true
	for n: int in Galaxy.stars[star].links: if is_open(n): return true
	return false


static func cost(star: int) -> int:
	var w: Dictionary = WAYS.get(star, {})
	return int(w.cost) if w.get("by", "") == "buy" and not is_open(star) else 0


## What still has to be done, with how far you are.
static func how(star: int) -> String:
	var w: Dictionary = WAYS.get(star, {})
	if w.is_empty(): return ""
	var t := String(w.say)
	match String(w.by):
		"buy": t += ".   %d Galactic Credits" % int(w.cost)
		"raze": t += ".   %d of %d" % [_razed(int(w.star)), int(w.n)]
		"battles": t += ".   %d of %d" % [_battles(), int(w.n)]
		"worlds": t += ".   %d of %d" % [Galaxy.done.size(), int(w.n)]
	return t


static func _razed(star: int) -> int:
	return (Galaxy.razed.get(star, {}) as Dictionary).keys().filter(func(k: Variant) -> bool: return int(k) < Orbit.NUMBER).size()


static func _battles() -> int:
	var n := 0
	for w: Variant in Powers.wins: n += int(w)
	return n


static func met(star: int) -> bool:
	var w: Dictionary = WAYS[star]
	match String(w.by):
		"settle": return not Galaxy.done.is_empty()
		"worlds": return Galaxy.done.size() >= int(w.n)
		"raze": return _razed(int(w.star)) >= int(w.n)
		"battles": return _battles() >= int(w.n)
		"trust": return Powers.regard.any(func(r: Variant) -> bool: return float(r) >= Powers.TRUST)
		"orbit": return (Galaxy.razed.get(int(w.star), {}) as Dictionary).has(Orbit.NUMBER)
	return false


## Whatever you have earned opens. Cheap enough to ask every second.
static func check() -> void:
	if not Galaxy.keep: return
	var any := false
	for star: int in WAYS: if not star in opened and met(star): any = open(star) or any
	if any: Galaxy.save()


static func place(star: int) -> Vector3:
	var s: Array = SPOTS[star]
	var a := deg_to_rad(float(s[1]))
	return Vector3(cos(a) * float(s[2]), float(s[3]), -sin(a) * float(s[2]))
