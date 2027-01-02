extends SceneTree
## The main screen's save: one only, never touched while the screen shows, and really gone after a new game.

var fails := 0
func ok(good: bool, what: String) -> void:
	fails += 0 if good else 1
	print(("ok    " if good else "FAIL  ") + what)


func _init() -> void:
	Galaxy.FILE = "user://test_title.json"
	DirAccess.remove_absolute(Galaxy.FILE)
	Galaxy.start()
	ok(not Galaxy.saved(), "no save yet: only New game and Quit")
	var t := Title.new()
	ok(t.items() == ["New game", "Quit"], "and that is what it shows")
	Galaxy.hold = true
	Galaxy.save()
	ok(not Galaxy.saved(), "looking at the main screen writes nothing")
	Galaxy.hold = false
	Galaxy.here = 5
	Galaxy.salvage = 777
	Galaxy.upgrades = {"gunner": 2}
	Galaxy.done = {5: "friend"}
	Galaxy.look = {"paint": 3, "glow": -1, "plane": "ghost"} # taken in a heist, not delivered
	Rival.tale = {"won": 2, "lost": 0, "met": 2, "last": "guns"}
	Galaxy.save()
	ok(Galaxy.saved() and t.items()[0] == "Continue", "with a save there is Continue")
	Galaxy.salvage = 0
	Galaxy.start()
	ok(Galaxy.here == 5 and Galaxy.salvage == 777 and Title.fitted() == ["Turret  x2"], "it comes back: %d salvage, %s" % [Galaxy.salvage, Title.fitted()])
	ok(Hangar.now() == "", "a stolen plane you never delivered is not on the runway")
	Galaxy.reset()
	Galaxy.save()
	Galaxy.start()
	ok(Galaxy.here == 0 and Galaxy.salvage == 0 and Galaxy.upgrades.is_empty() and Galaxy.done.is_empty() and Rival.tale.is_empty() and Galaxy.weapons.size() == 1 and int(Galaxy.look.paint) == -1, "a new game is really new")
	ok(Galaxy.stars.size() == Galaxy.COUNT + 1, "with all its worlds")
	# your name
	var said := []
	t.loading = false
	t.chosen.connect(func(x: String) -> void: said.append(x))
	t.pick = t.items().find("New game")
	t.key(KEY_ENTER)
	t.key(KEY_ENTER) # asked about the save: keep it
	ok(not t.naming and said.is_empty(), "keeping the save starts nothing")
	t.pick = t.items().find("New game")
	t.key(KEY_ENTER)
	t.key(KEY_DOWN)
	t.key(KEY_ENTER)
	ok(t.naming and said.is_empty(), "a new game asks for your name first")
	for x in "Zoë  W#\n-9": t.key(KEY_A, x.unicode_at(0))
	ok(t.typed == "Zoë W-9", "you can type it: %s" % t.typed)
	for i in 30: t.key(KEY_B, 98)
	ok(t.typed.length() == Title.LONGEST, "but not too long")
	for i in 10: t.key(KEY_BACKSPACE)
	t.key(KEY_ENTER)
	ok(said == ["New game"] and t.typed == "Zoë ", "Enter starts")
	Galaxy.pilot = "Zoë"
	Galaxy.save()
	Galaxy.pilot = ""
	Galaxy.start()
	ok(Galaxy.named("Morning, {name}.") == "Morning, Zoë.", "and it is kept, and people use it")
	Galaxy.reset()
	ok(Galaxy.named("{name}!") == "Pilot!", "without one you are Pilot")
	DirAccess.remove_absolute(Galaxy.FILE)
	t.free()
	print("FAIL" if fails else "PASS")
	quit(fails)
