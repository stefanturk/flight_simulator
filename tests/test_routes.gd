extends SceneTree
## The way through the galaxy: what is open, what opens the rest, and that everything can be reached.

var bad := 0
func ok(c: bool, t: String) -> void:
	print(("ok    " if c else "FAIL  ") + t)
	if not c: bad += 1


func _initialize() -> void:
	Galaxy.FILE = "user://test_routes.json"
	DirAccess.remove_absolute(Galaxy.FILE)
	Galaxy.make()
	Galaxy.keep = true
	Galaxy.hold = true
	Galaxy.reset()
	var rim := range(Galaxy.COUNT).filter(func(i: int) -> bool: return Routes.is_open(i))
	ok(rim.size() == 6, "at first Home and five more are open: %s" % str(rim))
	ok(Galaxy.reach(0).size() == Galaxy.COUNT, "lanes join all worlds")
	var sizes := [0, 0, 0, 0, 0]
	for i in Galaxy.COUNT: sizes[Routes.ring(i)] += 1
	ok(sizes == [1, 5, 10, 7, 5], "rings: %s" % str(sizes))
	for i in Galaxy.COUNT: if Routes.ring(i) > 1: ok(Routes.WAYS.has(i) and Routes.how(i) != "", "%s: %s" % [Galaxy.stars[i].title, Routes.how(i)])
	for a in Galaxy.stars:
		for b in Galaxy.stars: if a.number < b.number and a.pos.distance_to(b.pos) < 0.07: ok(false, "%d and %d are too close" % [a.number, b.number])
	for m: Dictionary in Missions.LIST:
		for s: int in m.opens: ok(Routes.WAYS[s].by in ["mission", "dive", "trust"], "%s opens %s" % [m.id, Galaxy.stars[s].title])
		ok(Story.WHO.has(m.who), "%s is somebody" % m.who)
	# play it through without the story: does every world open?
	var got := {}
	for go in 40:
		for i in Galaxy.COUNT: if Routes.is_open(i): got[i] = true
		for i: int in got: if i > 0: Galaxy.done[i] = "friend"
		for i: int in got: if Orbit.FOES.has(i): Galaxy.razed.get_or_add(i, {})[Orbit.NUMBER] = 1
		if got.has(26): Galaxy.razed.get_or_add(26, {}).merge({0: 1, 1: 1})
		Powers.wins = [2, 1, 1]
		Powers.regard = [3.0, 0.0, 0.0]
		for i: int in got:
			for m: Dictionary in Missions.at(i):
				if m.steps.any(func(x: Dictionary) -> bool: return x.has("star") and not got.has(int(x.star))): continue
				(Missions.tale.get_or_add("done", []) as Array).append(m.id)
				var t: Dictionary = Missions.tale.get_or_add("trust", {})
				t[m.who] = Missions.trust(m.who) + 1
				for s: int in m.opens: Routes.open(s)
			for n: int in Galaxy.stars[i].links: if Routes.cost(n) > 0: Routes.open(n)
		Routes.check()
	var shut := range(Galaxy.COUNT).filter(func(i: int) -> bool: return not Routes.is_open(i))
	ok(shut == [13], "everything opens without the story, except the core: %s" % str(shut))
	var left := Missions.LIST.filter(func(m: Dictionary) -> bool: return not Missions.over(m.id)).map(func(m: Dictionary) -> String: return m.id)
	ok(left.is_empty(), "every mission can be flown, left: %s" % str(left))
	# and with the story: is there always a way?
	Galaxy.reset()
	for n in Story.ACTS.size():
		Story.tale = {"act": n}
		for from: int in [0, 18]:
			Galaxy.here = from
			ok(Galaxy.hops(Story.star()) < 9, "act %d, %s: %d jumps from %s" % [n, Galaxy.stars[Story.star()].title, Galaxy.hops(Story.star()), Galaxy.stars[from].title])
	Galaxy.here = 0
	# saved and loaded
	Galaxy.reset()
	Routes.open(16)
	Missions.tale = {"trust": {"juno": 2}, "done": ["juno1"], "now": "juno2", "step": 1}
	Galaxy.hold = false
	Galaxy.save()
	Routes.opened = []
	Missions.tale = {}
	Galaxy.start()
	ok(Routes.is_open(16) and Missions.trust("juno") == 2 and Missions.star() == 2 and Missions.over("juno1"), "it is all in the save")
	DirAccess.remove_absolute(Galaxy.FILE)
	print("PASS" if bad == 0 else "FAIL  %d" % bad)
	quit()
