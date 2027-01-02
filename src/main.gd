extends Node3D
## Stage 1: one round world and one ship. Without arguments you play; with shot= it takes a test picture.
## fly=<manoeuvre> puts the test pilot in the ship (see pilot.gd).
## Test args: -- shot=<name> r=<radius m> alt=<m> pitch=<deg> yaw=<deg> time=<h> speed=<m/s> frames=<n>

var frame := PlanetFrame.new()
var ocean: TidewaterOcean
var sky: TidewaterSky
var terrain: PlanetTerrain
var air := AirEffect.new()
## Toward the sun, fixed in planet space: flying around the planet changes the time of day.
var sun_planet := Vector3.UP
var clock := 0.0
var film: Film
var cam: Camera3D
var opts := {}
var n := 0
var times: Array[float] = []
var last_us := 0
var player: Player
var hud: Hud
var placing := false
var _cover: ColorRect
var title: Title # the main screen, when it shows
var _off := -1.0 # seconds since the plane began to take off by itself
var _from := Transform3D() # where the main screen's camera was
var _from_fov := 46.0
var _sunny := 11.0 # sunlight on a fine day
## Kept between restarts of the scene, when you pick another planet size.
var star: Galaxy.Star


static var _marked := 0

## Notes in the log how long each part of loading took.
static func mark(what: String) -> void:
	var ms := Time.get_ticks_msec()
	print("  load %6d ms  +%5d  %s" % [ms, ms - _marked, what])
	_marked = ms


## Behind the loading screen nothing of the world is seen, so it is not drawn, and frames follow each other as fast as they can:
## finding the towns takes hundreds of questions to the graphics chip, and each answer takes a few frames to come back.
func _hurry(on: bool) -> void:
	if opts.has("slowload"): return
	Engine.max_fps = 0 if on else 60
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED if on else DisplayServer.VSYNC_ENABLED)
	get_viewport().disable_3d = on


func _ready() -> void:
	process_priority = 10
	mark("engine started")
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	Galaxy.make()
	if opts.has("life"): Playtest.begin() # a robot plays a new game, with a save of its own
	if opts.is_empty() and not Galaxy.keep: Galaxy.start()
	if opts.has("star") and Jump.now == null: Galaxy.here = int(opts.star)
	Routes.forced = int(opts.get("grade", "0"))
	if opts.has("act"): # act=N: that act of the story begins at once, for pictures and tests
		Story.tale = {"act": int(opts.act), "ally": opts.get("ally", "sunny")}
		Story.forced = Story.ACTS[int(opts.act)].id
		if Jump.now == null: Galaxy.here = Story.star()
		opts["star"] = str(Galaxy.here)
		if not opts.has("at"): opts["at"] = "coast"
	if opts.has("title") and not opts.has("at"): opts["at"] = "coast"
	var titled := (opts.is_empty() or opts.has("title")) and Jump.now == null
	if titled: # everything begins at Home, whatever world you were on
		Galaxy.hold = true
		if opts.has("title") and not Title.straight:
			Galaxy.pretend = opts.title == "saved"
			Galaxy.salvage = 340
			Galaxy.upgrades = {"gunner": int(opts.get("guns", "3")), "nimble": 2, "armour": 3, "shield": 2}
			if opts.has("plane"): Galaxy.look.plane = opts.plane
		Title.back_to = Galaxy.here
		Galaxy.here = 0
	star = Galaxy.now()
	Galaxy.loaded = Galaxy.here
	frame.radius = float(opts.get("r", str(star.radius)))
	cam = Camera3D.new()
	cam.far = 400000.0
	cam.near = 0.2
	cam.fov = 65.0
	cam.position.y = float(opts.get("alt", "30"))
	cam.rotation_degrees = Vector3(float(opts.get("pitch", "-5")), float(opts.get("yaw", "0")), 0)
	add_child(cam)
	# render fewer pixels and let MetalFX rebuild the picture from several frames
	var scale := float(opts.get("scale", "0.44" if _smaller else "0.50"))
	if scale < 1.0:
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
		get_viewport().scaling_3d_scale = scale
	mark("galaxy")
	sky = TidewaterSky.new()
	sky.time_of_day = float(opts.get("time", str(star.hour)))
	sky.camera = cam
	sky.haze_distance = 0.0
	_sunny = sky.sun_illuminance
	# this sky is only seen in reflections and ambient light, so it can be small and slow
	sky.clouds_quality = 0
	sky.clouds_refresh_frames = 16
	sky.clouds_shadows = false
	sun_planet = TidewaterSky.sun_direction_from_time(sky.time_of_day)
	air.coverage = float(opts.get("clouds", str(star.clouds)))
	air.tint = star.air
	air.clouds_on = air.coverage > 0.0
	cam.compositor = Compositor.new()
	cam.compositor.compositor_effects = [CoverEffect.new(), air]
	add_child(sky)
	if not opts.has("nofilm"):
		film = Film.new()
		add_child(film)
		Film.glow(sky._get_environment())
		if not opts.has("nomood"): film.mood(star.kind)
		if not opts.has("nocorners"): Film.corners(sky._get_environment())
	var sl := sky._get_light()
	sl.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sl.directional_shadow_max_distance = float(opts.get("shadow", "7000"))
	sl.directional_shadow_split_1 = 0.02
	sl.directional_shadow_split_2 = 0.1
	sl.directional_shadow_split_3 = 0.35
	sl.directional_shadow_fade_start = 0.85
	sl.shadow_normal_bias = float(opts.get("nbias", "4.0"))
	sl.shadow_bias = float(opts.get("bias", "0.15"))
	ocean = TidewaterOcean.new()
	ocean.planet_radius = frame.radius
	ocean.camera = cam
	ocean.lod_levels = 14
	# clear tropical water, so a dive stays blue instead of going black
	ocean.appearance = TidewaterWaterAppearance.new()
	ocean.appearance.absorption = star.sea + Vector3(0.03, 0.006, 0.016) # a little green, or the deep is ink
	ocean.appearance.scattering = SEA_MILK # turquoise shallows, and deep water that is not ink
	ocean.appearance.backscatter = 0.10
	add_child(ocean)
	mark("sky and sea")
	terrain = PlanetTerrain.new()
	PlanetTerrain.skip = opts.get("skip", "")
	add_child(terrain)
	terrain.seed_value = float(opts.get("seed", str(star.seed_)))
	terrain.peaks = star.peaks
	terrain.sea_bias = star.sea_bias
	terrain.sea_deep = star.sea_deep
	terrain.flora = star.soft_flora()
	terrain.leafy = {"green": 0.35, "teal": 0.9, "violet": 0.5, "amber": -0.2, "ember": 0.4, "pale": -0.6, "ocean": 1.2}.get(star.kind, 0.2) if star.number > 0 else 0.05
	terrain.rock = star.rock
	terrain.dry = star.number > 0 and star.kind in ["amber", "ember"]
	terrain.number = star.number
	terrain.setup(frame)
	mark("ground pictures and plants")
	terrain.hold = opts.has("at") or not opts.has("shot")
	# start somewhere else on the planet: degrees travelled along x and z
	frame.advance(deg_to_rad(float(opts.get("east", "0"))) * frame.radius, 0.0, 0.0)
	frame.advance(0.0, deg_to_rad(float(opts.get("south", "0"))) * frame.radius, 0.0)
	sun_planet = frame.dir_to_planet(sun_planet)
	if not opts.has("shot") or opts.has("title") or opts.has("fly") or opts.has("keys") or opts.has("crash"):
		_add_player()
	mark("plane, sounds, weapons")
	if titled: _add_title()
	if player and _cover.visible and Jump.now == null: _hurry(true)
	if opts.has("at") or not opts.has("shot"):
		placing = true
		_find_place(opts.get("at", "coast"))
	if opts.has("shot"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		# flat-out drawing is only for measuring frame time, with uncapped=1 and one copy running
		if not opts.has("uncapped"): Engine.max_fps = 60


## Looks for a good place to be: at=coast (sea, with mountains ahead), at=sea, or at=forest.
func _find_place(kind: String) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(terrain.seed_value) + int(opts.get("place", "0")) * 100
	var best := -1e9
	var home := [frame.ex.duplicate(), frame.ey.duplicate(), frame.ez.duplicate()]
	var pick := home
	for round_no in 14:
		var spots := []
		var dirs := PackedVector3Array()
		for i in 4:
			var f := PlanetFrame.new()
			f.radius = frame.radius
			f.ex = home[0].duplicate(); f.ey = home[1].duplicate(); f.ez = home[2].duplicate()
			var a := rng.randf() * TAU
			f.advance(cos(a) * rng.randf() * PI * f.radius, sin(a) * rng.randf() * PI * f.radius, 0.0)
			spots.append([f.ex.duplicate(), f.ey.duplicate(), f.ez.duplicate()])
			for stride: float in [0.0, 1500.0, 5500.0, 6000.0]:
				f.advance(0.0, -stride * minf(f.radius / 60000.0, 1.0), 0.0)
				dirs.append(f.up_dir())
		while terrain._probe_busy:
			await get_tree().process_frame
		terrain.request_probes(dirs)
		await get_tree().process_frame
		while terrain._probe_busy: # the answer to exactly this question
			await get_tree().process_frame
		var h := terrain.get_probes()
		if h.size() < 16:
			continue
		var m := terrain.mountain_height
		for i in 4:
			var g := [h[i * 4], h[i * 4 + 1], h[i * 4 + 2], h[i * 4 + 3]]
			var score := 0.0
			match kind:
				"sea": score = -maxf(maxf(g[0], g[1]), maxf(g[2], g[3]))
				"meadow": score = -absf(g[0] - m * 0.05) - absf(g[1] - g[0]) * 3.0 - (m if g[0] < 12.0 or g[1] < 12.0 else 0.0)
				"forest": score = -absf(g[0] - m * 0.12) - absf(g[1] - m * 0.14)
				_: score = (0.0 if g[0] < -8.0 and g[0] > -m * 0.35 else -m) + (0.0 if g[1] < 0.0 else -m * 0.3) + minf(g[2], m * 0.5) + minf(g[3], m * 0.9)
			if score > best:
				best = score
				pick = spots[i]
	mark("where to begin")
	frame.ex = pick[0]; frame.ey = pick[1]; frame.ez = pick[2]
	if player and not opts.has("war") and not opts.has("empty"):
		var c := Campaign.new()
		add_child(c)
		c.setup(player, int(terrain.seed_value))
		player.war.locals_hostile = (Powers.hostile(star) if Galaxy.keep else star.hostile) and Story.star() != star.number # whoever needs you lets you in
		c.site_won.connect(_site_won.bind(c))
		c.great = star.boss
		c.visited = opts.has("flagship") or Galaxy.keep and Powers.flagship == star.number or Story.due("ship", star.number)
		c.big_kind = "sun"
		if opts.has("flagship"): c.visitors = [opts.flagship] if Giant.ALL.has(opts.flagship) else ["ironclad"]
		elif Galaxy.keep and Powers.flagship == star.number and not Story.due("ship", star.number): c.visitors = Powers.flag_kinds.duplicate()
		c.serpent = star.serpent
		c.warden = star.warden
		c.cities = star.city
		if star.number > 0 and not star.warden and star.radius > 5000.0:
			for x: Array in [["cloud", Culture.CLOUD], ["sunken", Culture.SUNKEN], ["peak", Culture.PEAK], ["cave", Culture.CAVE], ["turtle", Culture.TURTLE]]: if star.number in x[1]: c.forms.append(x[0])
		if opts.has("ward"): Campaign.only_ward = opts.ward
		await c.find_sites()
		for s in c.sites: if s.form in ["cave", "turtle"]: c._build(s) # these take a moment, so not while you fly
		mark("towns")
		if Volcano.wanted(star) and not opts.has("novolcano"):
			var v := Volcano.new()
			add_child(v)
			if await v.find(player, c, star): player.volcano = v
			else: v.queue_free()
		if star.number == Gorge.STAR and not opts.has("nogorge"):
			var gg := Gorge.new()
			add_child(gg)
			if await gg.find(player, c): player.gorge = gg
			else: gg.queue_free()
		if opts.has("canyon") and player.gorge: # canyon=<point>: fly along it from there
			for go in 3:
				var q := player.gorge.place(int(opts.canyon))
				frame.advance(q.x, q.z, 0.0)
				player.flight.altitude = q.y - Gorge.RIM + float(opts.get("rise", "30"))
		if opts.has("form"): # or beside a special town
			for i in c.sites.size(): if c.sites[i].form == opts.form: opts["site"] = str(i)
		if opts.has("site"): # begin beside a stronghold, for pictures and tests
			var s: Campaign.Site = c.sites[int(opts.site)]
			frame.go_to(s.dir)
			var at := c.place(s)
			frame.advance(at.x, at.z + float(opts.get("back", "1500")), 0.0)
			at = c.place(s) # once more from close by, where the round ground no longer matters
			frame.advance(at.x + float(opts.get("off", "0")), at.z + float(opts.get("back", "1500")), 0.0)
			if opts.has("isle"): # under a floating garden
				c._build(s)
				at = c.place(s) + frame.basis() * c._axes(s) * (s.isles[int(opts.isle)][0] as Vector3)
				frame.advance(at.x, at.z + float(opts.get("back", "150")), 0.0)
				player.flight.altitude = at.y - float(opts.get("below", "110"))
			if opts.has("rise"): player.flight.altitude = s.height + float(opts.rise) # metres above the town itself
			print("  site %s %s, height %.0f" % [s.kind, s.title, s.height])
		if opts.has("kit"): Galaxy.upgrades = {"gunner": 2, "nimble": 2, "armour": 3, "shield": 2} # for pictures
		if opts.has("kit"): player.take_gear()
		if opts.has("shop"): # stand in the first town with something to spend, for pictures
			Galaxy.salvage = 140
			for s in c.sites: s.state = "friend"
			if opts.has("paint"):
				Galaxy.paints = [int(opts.paint)]
				Galaxy.look.paint = int(opts.paint)
			if opts.has("glow"):
				Galaxy.glows = [int(opts.glow)]
				Galaxy.look.glow = int(opts.glow)
			player.take_gear()
		for s in c.sites: print("  %s %s %.1f km away, %.0f m up" % [s.kind, s.title, c.place(s).length() / 1000.0, s.height])
		player.campaign = c
		mark("volcano, gorge")
		var round_city := c.sites.any(func(s: Campaign.Site) -> bool: return s.form == "district")
		if not round_city:
			player.skyway = Skyway.new()
			add_child(player.skyway)
			await player.skyway.setup(c)
		if opts.has("legs") and player.skyway:
			for l in player.skyway.links: print("  road %.1f km: " % (l.long / 1000.0), range(0, l.high.size(), maxi(l.high.size() / 24, 1)).map(func(i: int) -> int: return int(l.high[i] - l.land[i])))
		mark("skyways")
		var rail := Railway.new()
		if not round_city:
			add_child(rail)
			await rail.start(player)
			player.rail = rail
		for x in c.sites: if x.kind == "base": print("  %s%s: %s, runway %d m, %s%s" % [x.title, " (capital)" if x.capital else "", " + ".join(x.lobes.map(func(l: Vector4) -> String: return "%d x %d m" % [l.z * 2.0, l.w * 2.0])), int(x.run), x.ward if x.ward else "open", ", ring railway" if x.circle else ""])
		if opts.has("train") and int(opts.train) < rail.trains.size(): # beside a train, for pictures
			for go in 3:
				rail.links.map(func(l: Skyway.Link) -> void: l.world.clear())
				var tr := rail.trains[int(opts.train)]
				var a := rail.along(tr.link, tr.u)
				var q: Vector3 = a[0] + a[3] * float(opts.get("side", "40")) - a[1] * tr.way * float(opts.get("back", "120"))
				frame.advance(q.x, q.z, 0.0)
				player.flight.altitude = (a[0] as Vector3).y + float(opts.get("rise", "25"))
			for l in rail.links: print("  railway %.1f km, highest %.0f m over the land, %d%% in tunnels" % [l.long / 1000.0, range(l.high.size()).map(func(i: int) -> float: return l.high[i] - maxf(l.land[i], 0.0)).max(), 100 * range(l.high.size()).filter(func(i: int) -> bool: return l.land[i] > l.high[i] + 3.0).size() / l.high.size()])
		mark("railways")
		player.folk = Folk.new()
		add_child(player.folk)
		player.folk.setup(player)
		for s in c.sites:
			if s.form == "peak":
				var way := Cableway.new()
				add_child(way)
				if await way.setup(player, s): player.cable = way
				else: way.queue_free()
		player.fires = Fires.new()
		add_child(player.fires)
		player.fires.setup(player)
		if opts.has("cable") and player.cable: # beside the cable cars, for pictures
			player.cable.update(0.0)
			for go in 3: # closer each time
				var q: Vector3 = player.cable.transform * player.cable.point(int(opts.cable), 0.4, 0.0)
				frame.advance(q.x + float(opts.get("side", "40")), q.z + float(opts.get("back", "120")), 0.0)
				player.cable.update(0.0)
			player.flight.altitude = (player.cable.transform * player.cable.point(int(opts.cable), 0.4, 0.0)).y + 6.0
			print("  cable %.0f m long, %d cabins" % [player.cable.long, player.cable._mm.instance_count])
		if opts.has("wasted"): player.law.hit_at = 0.0
		if opts.has("burn"): # a few buildings alight, for pictures
			var s: Campaign.Site = c.sites[int(opts.site)]
			c.update(0.0)
			for i in range(0, 5): player.fires.light(s, (i * 7 + 3) % s.solids.size())
		if opts.has("nolife"): # leaves civil life out, to measure what it costs
			for n: Node3D in [player.folk, player.skyway, player.rail]: n.queue_free()
			player.folk = null
			player.skyway = null
			player.rail = null
		if opts.has("road") and player.skyway and not player.skyway.links.is_empty(): # begin over a skyway, for pictures
			var l := player.skyway.links[0]
			var q := player.skyway.point(l, int(l.dirs.size() * float(opts.road)))
			frame.advance(q.x + float(opts.get("side", "0")), q.z + float(opts.get("back", "300")), 0.0)
			l.world.clear()
			print("  skyway %.1f km, highest %.0f m, legs up to %.0f m" % [l.long / 1000.0, Array(l.high).max(), range(l.high.size()).map(func(i: int) -> float: return l.high[i] - l.land[i]).max()])
		if opts.has("tunnel") and player.skyway: # begin in front of a tunnel, or so many stretches inside: for pictures
			var list := player.skyway.links.duplicate()
			if player.rail: list.append_array(player.rail.links)
			for l: Skyway.Link in list: print("  %.1f km of road, %.1f km of it in tunnels" % [l.long / 1000.0, l.bored.count(1) * l.step / 1000.0])
			for l: Skyway.Link in list:
				var i := l.bored.find(1)
				if i < 2: continue
				i += int(opts.tunnel)
				var up := l.dirs[i - 2].normalized()
				frame.go_to([float(up.x), float(up.y), float(up.z)])
				l.world.clear()
				var way := player.skyway.point(l, i) if l in player.skyway.links else player.rail.point(l, i)
				var turn := atan2(-way.x, -way.z)
				player.flight.altitude = l.high[i - 2] + 9.0
				player.flight.basis = Basis(Vector3.UP, turn)
				player.flight.vel = player.flight.basis * Vector3(0, 0, -70)
				l.world.clear()
				break
		if star.city > 1:
			player.lift = SpaceLift.new()
			add_child(player.lift)
			player.lift.setup(player, c.sites.filter(func(s: Campaign.Site) -> bool: return s.city)[0] if c.sites.any(func(s: Campaign.Site) -> bool: return s.city) else c.sites[0])
		mark("people, cable cars, lift")
		if not round_city:
			player.landmarks = Landmarks.new()
			add_child(player.landmarks)
			player.landmarks.setup(c, star)
		if star.hollow:
			player.hollow = Hollow.new()
			add_child(player.hollow)
			player.hollow.setup(frame, star)
			player.hollow.reached.connect(func() -> void:
				Galaxy.won_site("Hollow", true)
				player.earn(200, "The hollow moon")
				c.say("The crystal shows you a drawing:  the  %s.   Great markets can build it" % Galaxy.learn({"gear": Gear.weapon(hash("Hollow") + star.number, 8), "cost": 300}), 11.0))
		if star.gates:
			player.gates = Gates.new()
			add_child(player.gates)
			await player.gates.setup(c, star)
			player.gates.finished.connect(func() -> void:
				Galaxy.won_site("Gates", true)
				var called := Galaxy.learn({"gear": Gear.weapon(hash("Gates") + star.number, 7), "cost": 280})
				var k := Galaxy.keys()
				if Galaxy.unveil(): c.say("The last key turns.  A world that was on no map is now one jump from Earth", 14.0)
				elif k < Galaxy.KEYS: c.say("The gates wake.  Key %d of %d, and a blueprint:  %s.   Great markets can build it" % [k, Galaxy.KEYS, called], 11.0)
				else: c.say("The gates wake, and show you a blueprint:  %s.   Great markets can build it" % called, 11.0))
		Weather.forced = opts.get("weather", "")
		player.weather = Weather.new()
		add_child(player.weather)
		player.weather.setup(player, star)
		if star.odd != "":
			player.oddity = Oddity.new()
			add_child(player.oddity)
			await player.oddity.setup(c, star)
			player.oddity.found.connect(func() -> void:
				var called := Galaxy.found_odd(star.odd)
				player.earn(150, "A find")
				c.say("It lets you close, and shows you a drawing of the  %s.   Great markets can build it" % called, 11.0))
		mark("landmarks, gates")
		player.outposts = Outposts.new()
		add_child(player.outposts)
		await player.outposts.setup(player)
		if opts.has("post") and int(opts.post) < player.outposts.posts.size(): # beside a radar dish or depot, for pictures
			for go in 3:
				var q := player.outposts.place(player.outposts.posts[int(opts.post)])
				frame.advance(q.x, q.z + float(opts.get("back", "200")), 0.0)
			player.flight.altitude = player.outposts.posts[int(opts.post)].height + float(opts.get("rise", "60"))
		if round_city:
			var keep := []
			for x in player.outposts.posts: keep.append([Vector3(x.dir[0], x.dir[1], x.dir[2]).normalized(), 60.0])
			c.metro = Metro.new()
			add_child(c.metro)
			c.metro.fill(c, keep)
			mark("a whole world of streets")
		player.jobs = Jobs.new()
		add_child(player.jobs)
		player.jobs.setup(player)
		mark("outposts, jobs")
		player.surprises = Surprises.new()
		add_child(player.surprises)
		await player.surprises.setup(player, star)
		player.rival = Rival.new()
		add_child(player.rival)
		player.rival.setup(player)
		if opts.has("rival"): # rival=N: they come at once, beaten N times before; for pictures
			Rival.tale = {"won": int(opts.rival), "lost": 1, "met": int(opts.rival) + 1, "last": "missile"}
			player.rival.come.call_deferred()
		if Galaxy.keep or opts.has("act"):
			player.story = Story.new()
			add_child(player.story)
			player.story.setup(player)
			if opts.has("act"): player.story._wait = 0.0
		player.missions = Missions.new()
		add_child(player.missions)
		player.missions.setup(player)
		if opts.has("mission"): # mission=<id> step=N: that step begins, for pictures and tests; near=<metres> takes you to it
			Missions.tale = {"now": opts.mission, "step": int(opts.get("step", "0"))}
			for i in 900:
				player.missions.update(0.02)
				if player.missions.step and player.missions.step.ready_: break
				await get_tree().process_frame
			if opts.has("near") and not player.missions.marks().is_empty():
				for i in 3:
					var dp: Vector3 = player.missions.marks()[0][0]
					frame.advance(dp.x, dp.z + float(opts.near) * int(i == 2), 0.0)
		player.secrets = Secrets.new()
		add_child(player.secrets)
		player.secrets.fling.connect(func(to: int) -> void:
			if Net.now: Net.now.jump(to)
			_jump_to(to))
		await player.secrets.setup(player)
		if opts.has("meet"): # for pictures: drowned, visitor, gold, odd or ring
			var su := player.surprises
			match opts.meet:
				"visitor": su._saucer_in = 0.0
				"gold": su._gold_in = 0.5
				"drowned":
					if not su.wreck_at.is_empty():
						var dp := frame.to_world(su.wreck_at[0], su.wreck_at[1], su.wreck_at[2])
						frame.advance(dp.x, dp.z + float(opts.get("back", "260")), 0.0)
				"odd", "ring": # beside what hangs in the sky: back=, rise=
					var q: Array = player.oddity.at if opts.meet == "odd" else player.secrets.ring_at
					if q.is_empty(): print("  nothing here")
					else:
						for i in 2:
							var dp := frame.to_world(q[0], q[1], q[2])
							frame.advance(dp.x, dp.z + float(opts.get("back", "700")) * i, 0.0)
							player.flight.altitude = dp.y + float(opts.get("rise", "0"))
		player.trinkets = Trinkets.new()
		add_child(player.trinkets)
		player.trinkets.setup(player)
		player.thieves = Thieves.new()
		add_child(player.thieves)
		player.thieves.setup(player)
		player.hunters = Hunters.new()
		add_child(player.hunters)
		player.hunters.setup(player)
		if opts.has("thief"): # for pictures
			player.thieves._in = 0.3
			if float(opts.thief) != 1.0: player.thieves.behind = float(opts.thief) # metres; below zero: ahead of you
			Galaxy.salvage = 1340
		player.smugglers = Smugglers.new()
		add_child(player.smugglers)
		player.smugglers.forced = opts.get("smugglers", "")
		await player.smugglers.setup(player)
		if opts.has("smugglers"): # begin beside them: off= sideways, back= behind, rise= above
			var ps := player.smugglers.place()
			frame.advance(ps.x + float(opts.get("off", "0")), ps.z + float(opts.get("back", "140")), 0.0)
			player.flight.altitude = player.smugglers.height + float(opts.get("rise", "10"))
			if opts.has("trade"): # already stopped beside them; trade=<degrees to turn>
				player.flight.vel = Vector3.ZERO
				player.flight.basis = Basis(Vector3.UP, deg_to_rad(float(opts.trade)))
				player.flight.hover = true
				player.flight.hovering = true
				Galaxy.salvage = 1340
		player.orbit = Orbit.new()
		Orbit.forced = opts.get("orbit", "")
		add_child(player.orbit)
		player.orbit.setup(player)
		if opts.has("orbit") or opts.has("harbour"): # begin beside it: ox, oy, oz from its middle; look=1 faces it
			player.orbit.bring(Vector3(float(opts.get("ox", "0")), float(opts.get("oy", "300")), float(opts.get("oz", "2600"))), 0.0 if opts.has("look") else 130.0, opts.has("harbour"))
		mark("in orbit")
		if opts.has("goods"): Galaxy.goods = Array((opts.goods as String).split(","))
		mark("surprises, story, secrets")
		player.sky_life = SkyLife.new()
		add_child(player.sky_life)
		player.sky_life.setup(frame, star)
		for i in int(opts.get("wing", "0")): Galaxy.new_pilot() # for pictures and tests
		if opts.has("mark"): # begin beside a giant landmark, for pictures and tests
			var lm := player.landmarks.nearest(opts.mark)
			if lm:
				var lp := frame.to_world(lm.at[0], lm.at[1], lm.at[2])
				frame.advance(lp.x, lp.z + float(opts.get("back", "700")), 0.0)
			print("  landmark %s %s" % [opts.mark, "found" if lm else "NOT FOUND, this world has " + str(player.landmarks.shapes.map(func(x: Array) -> String: return x[2]))])
		var old: Dictionary = Galaxy.taken.get(Galaxy.here, {})
		for s in c.sites: s.state = old.get(s.title, s.state)
		if (Galaxy.keep or opts.has("front")) and not star.warden:
			if opts.has("front"): Powers.wars = [{"star": Galaxy.here, "by": (Powers.owner(Galaxy.here) + 1) % 3, "kind": opts.front, "left": 5}]
			elif Powers.day == 0: Powers.tick()
			player.front = Front.new()
			add_child(player.front)
			player.front.setup(c)
			if opts.has("front"): # beside the battle, for pictures
				await player.front.begin(Powers.wars[0])
				for go in 3:
					var q := player.front.centre()
					frame.advance(q.x, q.z + float(opts.get("back", "1500")), 0.0)
				if opts.has("side"): player.front.side = int(opts.side)
	if player and opts.has("volcano") and player.volcano: # volcano=<metres in front of it>, for pictures
		for go in 3:
			var q := frame.to_world(player.volcano.at[0], player.volcano.at[1], player.volcano.at[2])
			frame.advance(q.x, q.z + float(opts.volcano), 0.0)
		if opts.has("erupt"): player.volcano.fury = 60.0
	mark("sky life, wars")
	if title: title.park(player.campaign)
	elif player and player.campaign and Galaxy.keep and not opts.has("at") and not opts.has("site"): _over_a_city(player.campaign)
	terrain.hold = false
	sun_planet = frame.dir_to_planet(TidewaterSky.sun_direction_from_time(sky.time_of_day))
	if not opts.has("noheavens"): _fill_sky()
	# measure the ground here before flying: the last answers were about other places
	while terrain._probe_busy:
		await get_tree().process_frame
	terrain.request_probes(PackedVector3Array([frame.up_dir()]))
	await get_tree().process_frame
	while terrain._probe_busy:
		await get_tree().process_frame
	if player:
		player.placed()
		player.flight.altitude = maxf(player.flight.altitude, terrain.get_probes()[0] + float(opts.get("over", "60")))
		if title: title.stand()
		player.ready_to_fly()
		if player.campaign:
			if Net.now == null:
				Net.now = Net.new()
				Net.now.name = "Net"
				get_tree().root.add_child(Net.now)
			for x: Dictionary in Net.now.go_to.get_connections(): Net.now.go_to.disconnect(x.callable)
			for x: Dictionary in Net.now.note.get_connections(): Net.now.note.disconnect(x.callable)
			Net.now.go_to.connect(_jump_to)
			Net.now.note.connect(func(t: String) -> void: player.campaign.say(t, 6.0))
			Net.now.attach(player, player.campaign)
			if opts.has("friend") and not get_tree().root.has_node("StandIn"):
				get_tree().root.add_child(load("res://tests/stand_in.gd").new())
	mark("ground height")
	for w in 60:
		await get_tree().process_frame
		if terrain.pending == 0 and w > 12:
			break
	mark("ground around you")
	if get_viewport().disable_3d: get_viewport().disable_3d = false
	if player and (_cover.visible or opts.has("warm")):
		await player.warm_up()
		if Jump.now == null and _cover.visible: _hurry(false)
	mark("first pictures of everything")
	placing = false
	n = 0
	if opts.has("timing"): get_tree().quit.call_deferred()
	if title:
		title.loading = false
		if Title.straight: # a new game: no menu, straight down the runway
			Title.straight = false
			title.gone = true
			_picked("Go")
	if Jump.now: Jump.now.arrived = true


func _add_player() -> void:
	get_tree().auto_accept_quit = false # see _notification
	player = Player.new()
	player.frame = frame
	player.terrain = terrain
	player.ocean = ocean
	player.cam = cam
	player.air_scale = AirEffect.scale_height(frame.radius)
	player.flight.altitude = float(opts.get("alt", "1400"))
	add_child(player)
	if opts.has("fly"):
		if opts.has("gun"): player.set_meta("gun", opts.gun)
		if opts.fly == "train": for k: String in ["train", "back", "side", "rise"]: if opts.has(k): player.set_meta(k, float(opts[k]))
		player.autopilot = Pilot.get_pilot(opts.fly, player)
	hud = Hud.new()
	hud.player = player
	hud.world_name = star.title
	hud.map_pick = Galaxy.here
	var layer := CanvasLayer.new()
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	_cover = ColorRect.new()
	_cover.color = Color.BLACK
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.visible = not opts.has("shot")
	layer.add_child(_cover)
	layer.add_child(hud)
	add_child(layer)
	if opts.has("war"): _test_war.call_deferred(opts.war)
	if opts.has("shot"):
		hud.visible = opts.has("hud")
	else:
		process_mode = Node.PROCESS_MODE_ALWAYS
		player.process_mode = Node.PROCESS_MODE_PAUSABLE # sounds and smoke stop with the game
		# a Retina screen has several times the pixels of the 1080p this was tuned for:
		# draw 1920 wide and let the screen enlarge it
		var win := get_window()
		Engine.max_fps = 60 # steady beats fast: no uneven frames on a 120 Hz screen
		win.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		win.content_scale_size = Vector2i(1920, 1080)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if not opts.has("window") else DisplayServer.WINDOW_MODE_WINDOWED)


## A dreadnought was reported here, so that is what lies ahead when you arrive.
func _to_the_point(c: Campaign) -> bool:
	if not c.visited: return false
	var ships := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "capital" and not s.state in ["won", "friend"])
	if ships.is_empty(): return false
	var s: Campaign.Site = ships[0]
	frame.go_to(s.dir)
	frame.advance(0.0, minf(7500.0, frame.radius * 0.4), 0.0) # it lies ahead, still out of reach of its guns
	player.flight.altitude = maxf(player.flight.altitude, s.height + 500.0)
	print("  arriving at the %s" % s.title)
	return true


## You arrive with a big city ahead of you: one of the three biggest, another one each time.
func _over_a_city(c: Campaign) -> void:
	if _to_the_point(c): return
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and not s.form in ["sunken", "cave"])
	if towns.is_empty(): return
	towns.sort_custom(func(a: Campaign.Site, b: Campaign.Site) -> bool: return Layout.size(a) > Layout.size(b))
	var luck := RandomNumberGenerator.new()
	luck.randomize()
	var s: Campaign.Site = towns[luck.randi() % mini(towns.size(), 3)]
	if Story.star() == Galaxy.here and Story.ACTS[Story.number()].id in ["favour", "hammer"]: s = c.sites[0] # it happens there
	var back := minf(Layout.bound(s) + (6000.0 if player.war.locals_hostile else 2600.0), frame.radius * 0.5) # out of reach of their guns, if they mind you
	frame.go_to(s.dir)
	frame.advance(0.0, back, 0.0)
	player.flight.altitude = maxf(player.flight.altitude, s.height + 900.0)
	print("  arriving at %s" % s.title)


var heavens: Heavens
var _lights := 0.0 # how strong the northern lights are on the night side
const GAS := [["3f62d8", "c8436a"], ["2aa7b8", "7a3fd0"], ["d8742c", "7a2f9c"], ["48b86a", "2f58c8"], ["c23f8f", "e0a040"], ["6a4fe0", "38c0d0"], ["d04a38", "e0b060"]]

## Neighbour worlds, coloured gas, and lights in the night: a sky of its own for every world.
var _twin: DirectionalLight3D
var twin_light := Vector3.ZERO # what the second sun adds to the light in the shade

## Some worlds have a second sun. It lights everything in its own colour, but casts no shadows of its own.
func _second_sun(sun: Vector3) -> void:
	twin_light = Vector3.ZERO
	if star.twin == Color.BLACK or heavens == null: return
	if _twin == null:
		_twin = DirectionalLight3D.new()
		_twin.shadow_enabled = false
		_twin.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
		_twin.light_color = star.twin
		add_child(_twin)
	var way := frame.dir_to_world(sun_planet.rotated(sun_planet.cross(Vector3(0.31, 0.9, 0.29)).normalized(), deg_to_rad(star.twin_turn)))
	var wide_awake := sky.exposure / sky.get_effective_exposure() # eyes open wide at night
	var up := smoothstep(-0.06, 0.12, way.y)
	var dull: float = player.weather.sun if player and player.weather else 1.0
	_twin.visible = up > 0.0
	_twin.light_energy = 1.15 * up * wide_awake * dull * dull
	if up > 0.0: _twin.global_basis = Basis.looking_at(-way, Vector3.UP if absf(way.y) < 0.99 else Vector3.FORWARD)
	twin_light = Vector3(star.twin.r, star.twin.g, star.twin.b) * 0.42 * up * wide_awake * dull
	heavens.second(way, star.twin, wide_awake, cam.global_position)


func _fill_sky() -> void:
	heavens = Heavens.new()
	add_child(heavens)
	heavens.setup(star, frame, TidewaterSky.sun_direction_from_time(sky.time_of_day))
	var m: ShaderMaterial = sky._sky_material
	if m == null: return
	var g: Array = GAS[(star.number * 3 + 1) % GAS.size()]
	m.set_shader_parameter(&"gas_a", Color(String(g[0])))
	m.set_shader_parameter(&"gas_b", Color(String(g[1])))
	m.set_shader_parameter(&"gas_seed", star.number * 2.37)
	m.set_shader_parameter(&"gas_amount", 1.5 if star.number == Galaxy.SECRET else 0.5 + 0.2 * Routes.ring(star.number))
	if star.number % 3 != 1: _lights = 1.0
	if star.kind in ["violet", "ember"]:
		m.set_shader_parameter(&"aurora_low", Color("ff4a6a"))
		m.set_shader_parameter(&"aurora_high", Color("7a3aff"))
	elif star.kind in ["amber", "ocean"]:
		m.set_shader_parameter(&"aurora_low", Color("30e0d0"))
		m.set_shader_parameter(&"aurora_high", Color("3a5aff"))


## The main screen: your plane on the runway at Home, and what to do next.
func _add_title() -> void:
	title = Title.new()
	title.player = player
	player.sound.hush()
	hud.get_parent().add_child(title)
	hud.visible = false
	Weather.forced = "fair"
	opts["weather"] = "fair"
	player.set_process_unhandled_key_input(false)
	title.chosen.connect(_picked)


func _picked(what: String) -> void:
	match what:
		"Quit": get_tree().quit()
		"New game" when Galaxy.saved():
			Galaxy.reset()
			Galaxy.pilot = title.typed.strip_edges()
			Galaxy.hold = false
			Galaxy.save()
			Title.straight = true
			_again()
		"Continue" when Title.back_to != 0: # at lightspeed to where you were
			Galaxy.hold = false
			Galaxy.here = Title.back_to
			Weather.forced = ""
			Jump.go(get_tree(), Galaxy.now())
		_:
			Galaxy.hold = false
			if what == "New game": Galaxy.pilot = title.typed.strip_edges()
			Galaxy.save()
			_from = cam.transform
			_from_fov = cam.fov
			_off = 0.0
			title.leave()
			player.autopilot = func(_p: Player) -> void: pass
			player.campaign.said_for = 0.0
			player.war.fx.heard.clear()


## Loads everything once more, behind a black screen.
func _again() -> void:
	_cover.visible = true
	_cover.color.a = 1.0
	get_tree().paused = false
	get_tree().reload_current_scene.call_deferred()


## You leave the runway by yourself; then the plane is yours.
func _step_off(dt: float) -> void:
	_off += dt
	if not player.autopilot.is_valid(): return
	var free := Title.take_off(player, _off)
	player.step(dt)
	var k := smoothstep(0.0, 2.6, _off)
	cam.transform = _from.interpolate_with(cam.transform, k)
	cam.position.y += sin(k * PI) * 3.5 # over the plane, not through it
	cam.fov = lerpf(_from_fov, cam.fov, k)
	if not free: return
	player.autopilot = Callable()
	player.set_process_unhandled_key_input(true)
	player.ready_to_fly()
	hud.visible = true
	Weather.forced = ""
	title.queue_free()
	title = null
	_off = -1.0


## war=<what>: puts a small fight around the ship. duel, air, base, sea, or show (a line-up for pictures).
func _test_war(what: String) -> void:
	while placing: await get_tree().process_frame
	var w := player.war
	var here := [frame.ey[0], frame.ey[1], frame.ey[2]]
	var h := maxf(player.flight.altitude, 300.0)
	var put := func(kind: String, x: float, z: float, y: float, team := 1) -> Unit:
		return w.add(kind, team, Unit.spot(frame, here, x, z, y), Vector3(0.3, 0, 1), Color(0.34, 0.30, 0.26) if team == 1 else Color(0.09, 0.09, 0.10), Color(0.1, 0.75, 0.8) if team == 1 else Color(0.95, 0.12, 0.05))
	match what:
		"duel": put.call("fighter", 200.0, -1500.0, h)
		"air":
			for i in 4: put.call("fighter", -600.0 + i * 400.0, -2200.0, h + i * 60.0)
			put.call("heavy", 0.0, -2800.0, h + 100.0)
		"raid":
			for i in 3: put.call("fighter", -600.0 + i * 400.0, -1500.0, h + i * 60.0)
			for i in 3: put.call("fighter", -600.0 + i * 400.0, -2600.0, h + i * 60.0, 2)
			w.locals_hostile = false
		"base":
			for i in 3: put.call("tank", -160.0 + i * 160.0, -1500.0, 0.0)
			put.call("launcher", -260.0, -1750.0, 0.0)
			put.call("artillery", 120.0, -1850.0, 0.0)
		"sea":
			for i in 2: put.call("gunboat", -500.0 + i * 900.0, -1500.0, 0.0)
			put.call("submarine", 100.0, -1000.0, -20.0)
	if what == "show":
		var kinds := ["fighter", "heavy", "tank", "launcher", "artillery", "gunboat", "submarine"]
		for i in kinds.size():
			var u := Unit.make(kinds[i], 1, Color(0.34, 0.30, 0.26), Color(0.1, 0.75, 0.8))
			u.position = Vector3([-13, 16, -16, -5, 6, -30, 40][i], player.flight.altitude + [4, 3, -8, -8, -8, -2, -4][i], [-24, -40, -26, -28, -30, -95, -105][i])
			u.rotation.y = 2.5
			add_child(u)
	w.killed.connect(func(u: Unit, mine: bool) -> void: print("  %.1f s: %s down%s" % [w.clock, u.kind, " (by you)" if mine else ""]))


## life=<seconds>: see playtest.gd.
func _live() -> void:
	if Jump.now: return
	if n == 1:
		player.autopilot = Playtest.drive
		_draw_little()
	for i in 10:
		if Jump.now: return
		player.step(1.0 / 60.0)
		Playtest.step(self, player)


func _draw_little() -> void:
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	get_viewport().scaling_3d_scale = 0.25
	air.enabled = false
	terrain.forests = false
	ocean.visible = false
	sky._get_light().shadow_enabled = false
	sky.shadows = false


## battle=<seconds>: the test pilot fights as fast as the computer can work it out, then reports.
func _battle_check() -> void:
	var w := player.war
	var t0 := Time.get_ticks_usec()
	if n == 1: # nobody is watching: draw as little as possible
		_draw_little()
	if n % 100 == 0 and opts.has("log"):
		for u in w.alive():
			print("    %s team %d %s hunting %s after %s: %.0f m away, %.0f up, ground %.0f, speed %.0f, lock %.1f gun %.1f missile %.1f" % [u.kind, u.team, u.mood, u.hunting, u.target, u.pos.distance_to(w.me()), u.height, u.ground, u.vel.length(), u.lock, u.wait_gun, u.wait_missile])
	for i in 5:
		player.step(1.0 / 60.0)
		if player.flight.mode == Flight.Mode.WRECKED and player.dead_for > 1.0:
			_deaths += 1
			print("  %.1f s: you: %s" % [player.time, player.flight.wreck_reason])
			player.rewind()
	_cost += (Time.get_ticks_usec() - t0) / 5000.0
	if opts.has("watch"): _watch((Time.get_ticks_usec() - t0) / 5000.0)
	if player.time > float(opts.battle) or n > 9000:
		print("battle: %.0f s, enemies left %d, deaths %d, hull %.0f, one step %.2f ms, rounds %d missiles %d" % [player.time, w.alive().filter(func(u: Unit) -> bool: return w.hostile(0, u.team)).size(), _deaths, player.hull, _cost / n, w.rounds.size(), w.missiles.size()])
		if opts.has("watch"):
			for k: String in _seen: print("  odd: %s, %d times, first at %s" % [k, _seen[k][0], _seen[k][1]])
			print("  watched: towns %d, shots that landed %d, credits %d, slowest step %.1f ms, over 12 ms %d of %d" % [player.get_meta("towns", 0), player.guns.hits, Galaxy.salvage, _slowest, _slow_steps, n])
			print("  enemies near %d looks: one in sight %d%%, marked %d%%, firing %d%%" % [_near[0], 100 * _near[2] / maxi(_near[0], 1), 100 * _near[1] / maxi(_near[0], 1), 100 * _near[3] / maxi(_near[0], 1)])
			print("PASS watch" if _seen.is_empty() else "LOOK watch")
		get_tree().quit()
var _seen := {}
var _near := [0, 0, 0, 0]
var _slowest := 0.0
var _slow_steps := 0


## watch=1 with battle=: writes down whatever should never happen.
func _watch(ms: float) -> void:
	if n == 60 and opts.watch == "war": player.war.locals_hostile = true
	if n < 60: return
	var w := player.war
	var f := player.flight
	_slowest = maxf(_slowest, ms)
	if ms > 12.0: _slow_steps += 1
	var odd := func(what: String, about := "") -> void:
		if not _seen.has(what): _seen[what] = [0, "%.0f s %s" % [player.time, about]]
		_seen[what][0] += 1
	if not f.vel.is_finite() or not is_finite(f.altitude) or not is_finite(player.hull) or not f.basis.is_finite(): odd.call("your numbers are broken")
	if Galaxy.salvage < 0: odd.call("less than no credits")
	if f.mode == Flight.Mode.FLY and f.ground > 3.0 and f.altitude < f.ground - 8.0 and not player.on_road(): odd.call("you are under the ground", "%.0f of %.0f" % [f.altitude, f.ground])
	if w.mark and w.mark.hidden and w.mark.unseen > 1.6: odd.call("locked on to something hidden", w.mark.kind)
	var near := w.units.filter(func(u: Unit) -> bool: return u.alive and u.falling < 0.0 and w.fair(u) and u.pos.length() < 3000.0)
	if not near.is_empty():
		_near[0] += 1
		_near[1] += int(w.mark != null)
		_near[2] += int(near.any(func(u: Unit) -> bool: return not u.hidden))
		_near[3] += int(player.guns.firing)
	for u in w.units:
		if not u.pos.is_finite() or not u.vel.is_finite() or not u.rot.is_finite():
			odd.call("broken numbers: " + u.kind)
			continue
		if not u.alive or u.falling >= 0.0 or is_nan(u.ground) or u.pos.length() > 6000.0: continue
		if u.spec.move == "air":
			if u.height < u.ground - 4.0 and u.ground > 0.0: odd.call("%s under the ground" % u.kind, "%.0f of %.0f, %.0f m away" % [u.height, u.ground, u.pos.length()])
			if w.blocks.cut(u.pos, u.pos + Vector3(0, 1, 0)): odd.call("%s inside a rock" % u.kind, "%.0f m away" % u.pos.length())
			if player.campaign and player.campaign.inside(u.pos): odd.call("%s inside a building" % u.kind, "%.0f m away" % u.pos.length())
		elif u.spec.move in ["land", "still"] and absf(u.height - u.ground) > 12.0 and not (u.site is Campaign.Site and ((u.site as Campaign.Site).floats() or (u.site as Campaign.Site).form != "")): odd.call("%s off the ground" % u.kind, "%.0f of %.0f" % [u.height, u.ground])


var _deaths := 0
var _cost := 0.0


## switch=1: pauses, moves the sun, then opens the star map and jumps twice, all with real key presses.
## Sounds that would go on although the game is paused.
func _still_heard() -> Array:
	var out := []
	for kind in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for a in find_children("*", kind, true, false): if a.can_process(): out.append(str(get_path_to(a)))
	return out


static var _hops := 0
static var _left := -1
func _switch_check() -> void:
	if player == null: return
	process_mode = Node.PROCESS_MODE_ALWAYS # as when a person plays
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	if n == 20:
		_key(KEY_T, true); _key(KEY_T, false)
	elif n == 40:
		_key(KEY_ESCAPE, true); _key(KEY_ESCAPE, false)
		get_tree().create_timer(0.4, true).timeout.connect(func() -> void:
			print("ok    paused, all sounds stop" if get_tree().paused and hud.paused and _still_heard().is_empty() else "FAIL  pause %s" % [_still_heard()])
			_key(KEY_ESCAPE, true); _key(KEY_ESCAPE, false))
	elif n == 80:
		if _hops > 0:
			var good: bool = Galaxy.here != _left and is_equal_approx(frame.radius, star.radius) and terrain.visible_tiles > 0 and player.flight.vel.is_finite()
			print("%s jumped to %s, %d km, tiles %d, height %.0f m, strongholds %d" % ["ok   " if good else "FAIL ", star.title, int(frame.radius / 1000.0), terrain.visible_tiles, player.flight.altitude, player.campaign.sites.size() if player.campaign else -1])
		if _hops == 2:
			print("PASS switch")
			get_tree().quit()
			return
		_hops += 1
		_left = Galaxy.here
		_key(KEY_M, true); _key(KEY_M, false)
		_key(KEY_M, true); _key(KEY_M, false) # the planet first, then the stars
		get_tree().create_timer(0.5, true).timeout.connect(func() -> void:
			print("ok    map open" if hud.map_open else "FAIL  map")
			print("ok    no weather or its sounds on the map" if player.weather and not player.weather.visible and _still_heard().is_empty() else "FAIL  heard on the map: %s" % [_still_heard()])
			var turned := hud.star_map.turn
			_key(KEY_LEFT, true)
			await get_tree().create_timer(0.3, true).timeout
			_key(KEY_LEFT, false)
			print("ok    the arrows turn the galaxy" if absf(hud.star_map.turn - turned) > 0.05 else "FAIL  the arrows do nothing")
			var goals := star.links.filter(func(i: int) -> bool: return i != Galaxy.here and i < Galaxy.COUNT)
			var to: int = goals[_hops % goals.size()]
			for i in 2: # the first click picks, the second jumps
				_look_at_star(to) if i == 1 and hud.map_pick != to else null
				await get_tree().create_timer(1.2, true).timeout
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_LEFT
				e.pressed = true
				e.position = hud.star_map.spot(to, hud.get_viewport_rect().size)[0]
				get_viewport().push_input(e, true) # as the mouse does it
				if i == 0: print("ok    a click picks %s" % Galaxy.stars[to].title if hud.map_pick == to else "note  the click at %s hit %d, not %s (%d)" % [e.position, hud.star_map.under(e.position, hud.get_viewport_rect().size), Galaxy.stars[to].title, to])
			if not Jump.now: print("FAIL  the second click does not jump: picked %d, open %s, %d jumps, map open %s" % [hud.map_pick, Routes.is_open(to), Galaxy.hops(to), hud.map_open]))


## trial=<seconds>: plays exactly like a person would (full screen, screen sync, sound), then reports.
func _trial() -> void:
	var now := Time.get_ticks_usec()
	if n > 60:
		times.append((now - last_us) / 1000.0)
	last_us = now
	if n == 61:
		_key(KEY_UP, true)
	elif n == 240:
		_key(KEY_UP, false)
		_key(KEY_A, true)
	elif n == 330:
		_key(KEY_A, false)
	if n >= int(opts.trial) * 60:
		times.sort()
		var late := times.filter(func(t: float) -> bool: return t > 20.0).size()
		DirAccess.make_dir_absolute("user://shots")
		get_viewport().get_texture().get_image().save_png("user://shots/trial.png")
		print("trial: window %s drawn %s, median %.2f ms, slowest 1%% %.2f ms, late frames %d of %d, sound %s" % [get_window().size, get_viewport().get_texture().get_size(), times[times.size() / 2], times[int(times.size() * 0.99)], late, times.size(), player.sound._loops.engine.playing])
		print("picture: ", ProjectSettings.globalize_path("user://shots/trial.png"))
		get_tree().quit()


## lap=1: the test pilot flies once around the planet, several flight steps per picture.
var _lap_log := {"slow": 0, "holes": 0, "top": 0.0, "far": 0.0, "hits": 0}
func _lap_check() -> void:
	var f := player.flight
	_lap_log.top = maxf(_lap_log.top, f.vel.length())
	_lap_log.far = maxf(_lap_log.far, player.away())
	if n > 30 and -cam.global_basis.z.y < 0.05 and terrain.visible_tiles < 6:
		_lap_log.holes += 1
	if n % 300 == 0:
		print("  %5.1f%% around, %.1f km up, %.0f m/s, tiles %d waiting %d" % [player.lap / (TAU * frame.radius) * 100.0, f.altitude / 1000.0, f.vel.length(), terrain.visible_tiles, terrain.pending])
	if player.lap >= TAU * frame.radius or n > 6000:
		var ok: bool = player.lap >= TAU * frame.radius and player.away() < 3.0 and _lap_log.far > 170.0 and _lap_log.holes == 0
		print("%s lap: %.0f km in %.0f s of flight, ended %.2f degrees from the start, farthest %.0f, top %.0f m/s, pictures without ground %d" % ["PASS" if ok else "FAIL", player.lap / 1000.0, player.time, player.away(), _lap_log.far, _lap_log.top, _lap_log.holes])
		get_tree().quit(0 if ok else 1)
	for i in int(opts.lap) - 1:
		player.step(1.0 / 60.0)


## keys=1: presses real keys through Godot's input and checks the ship answers.
var _keys_fail := 0
func _key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _keys_check() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS # as when a person plays
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	var f := player.flight
	var plan := [
		[KEY_S, func() -> bool: return f.forward().y > 0.2, "S pulls the nose up"],
		[KEY_W, func() -> bool: return f.forward().y < -0.15, "W pushes the nose down"],
		[KEY_A, func() -> bool: return f.basis.x.y > 0.3, "A banks left"],
		[KEY_D, func() -> bool: return f.basis.x.y < -0.3, "D banks right"],
		[KEY_UP, func() -> bool: return f.throttle > 0.95 and f.vel.length() > 135.0, "up arrow goes faster"],
		[KEY_DOWN, func() -> bool: return f.throttle < 0.05 and f.vel.length() < 125.0, "down arrow slows"],
		[KEY_RIGHT, func() -> bool: return _spun, "right arrow rolls"],
		[KEY_LEFT, func() -> bool: return _spun, "left arrow rolls"],
		[KEY_SPACE, func() -> bool: return player.guns.rounds.size() > 5, "Space fires"],
		[KEY_SHIFT, func() -> bool: return player.war.missiles_left < War.carry("missile"), "Shift fires a missile"],
		[KEY_META, func() -> bool: return player.war.flares_left < War.carry("flare"), "Command drops flares"],
		[KEY_ALT, func() -> bool: return player.war.bombs.falling.size() == 1, "Option drops a bomb"],
		[KEY_R, func() -> bool: return player.rewinding == 0.0, "R does not go back in time"],
		[KEY_BACKSPACE, func() -> bool: return player.rewinding > 0.0, "holding Delete does"]]
	var slot := n / 90
	var at := n % 90
	if slot >= plan.size():
		print("PASS keys" if _keys_fail == 0 else "FAIL %d keys" % _keys_fail)
		get_tree().quit(_keys_fail)
		return
	if at == 1:
		_spun = false
		f.altitude = 3000.0
		f.vel = Vector3(0, 0, -130)
		f.basis = Basis.IDENTITY
		f.omega = Vector3.ZERO
		f.throttle = 0.55
		player.look_yaw = 0.0
		player.look_pitch = 0.0
		_key(plan[slot][0], true)
	elif at == 80:
		var good: bool = plan[slot][1].call()
		_keys_fail += 0 if good else 1
		print(("ok    " if good else "FAIL  ") + plan[slot][2])
		_key(plan[slot][0], false)
	elif at < 80 and f.basis.y.y < -0.5:
		_spun = true


var _spun := false
var _since := 0
var _under := false
var _deep := false


## crash=1: wrecks the ship, rewinds, wrecks it again, and starts over, using real keys.
var _crash_step := 0
var _crash_n := 0
func _crash_check() -> void:
	var f := player.flight
	_crash_n += 1
	match _crash_step:
		0:
			if _crash_n == 200: _key(KEY_W, true)
			if _crash_n > 200 and f.forward().y < -0.7: _key(KEY_W, false) # held on, it would fly a whole loop
			if f.mode == Flight.Mode.WRECKED and player.dead_for > 1.0:
				_key(KEY_W, false)
				print("ok    wrecked: %s, %d pieces, ship hidden %s" % [f.wreck_reason, player.wreck.pieces.size(), not player.ship.visible])
				_key(KEY_BACKSPACE, true)
				_crash_step = 1; _crash_n = 0
		1:
			if _crash_n == 75: _key(KEY_BACKSPACE, false)
			if _crash_n == 210:
				var good := f.mode == Flight.Mode.FLY and player.ship.visible and player.wreck == null and f.altitude > f.water + 30.0
				print(("ok    " if good else "FAIL  ") + "rewound to %.0f m, %.0f m/s, hull %.0f%s%s" % [f.altitude, f.vel.length(), player.hull, "" if player.wreck == null else ", but wrecked again: " + f.wreck_reason, ", still going back" if player.rewinding > 0.0 else ""])
				_keys_fail += 0 if good else 1
				f.wreck("Test")
			if _crash_n == 290:
				_key(KEY_ENTER, true); _key(KEY_ENTER, false)
			if _crash_n == 320:
				var good := f.mode == Flight.Mode.FLY and player.wreck == null and player.away() < 8.0 and player.hull == 100.0
				print(("ok    " if good else "FAIL  ") + "started over at %.0f m" % f.altitude)
				_keys_fail += 0 if good else 1
				print("PASS crash" if _keys_fail == 0 else "FAIL crash")
				get_tree().quit(_keys_fail)
	if _crash_n > 2400:
		print("FAIL crash: stuck at step %d, height %.0f" % [_crash_step, f.altitude])
		get_tree().quit(1)


## menu=1 with title=saved: chooses with real keys: asks before a new game, then takes off, then really starts over.
static var _menus := 0
func _menu_check() -> void:
	var f := player.flight
	var tap := func(code: Key) -> void:
		_key(code, true)
		_key(code, false)
	var check := func(good: bool, what: String) -> void:
		_keys_fail += 0 if good else 1
		print(("ok    " if good else "FAIL  ") + what)
	process_mode = Node.PROCESS_MODE_ALWAYS
	player.process_mode = Node.PROCESS_MODE_PAUSABLE
	if _menus == 1: # the scene was loaded again for a new game
		if n == 30: check.call(title != null and title.gone and Galaxy.salvage == 0 and Galaxy.upgrades.is_empty() and not Galaxy.saved(), "a new game starts from nothing")
		if n == 700:
			check.call(title == null and f.mode == Flight.Mode.FLY and hud.visible, "and is in the air, %.0f m up" % (f.altitude - f.ground))
			print("PASS menu" if _keys_fail == 0 else "FAIL menu")
			get_tree().quit(_keys_fail)
		return
	match n:
		20: check.call(f.mode == Flight.Mode.LANDED and not hud.visible and title.items().size() == 3, "%s stands on the runway at %s, %.0f m from the middle" % [Hangar.title(Hangar.now()), star.title, player.campaign.place(title._town).length()])
		25: tap.call(KEY_DOWN)
		30: tap.call(KEY_ENTER)
		35: check.call(title.asking and title.pick == 0, "a new game asks first, and No is chosen")
		40: tap.call(KEY_ENTER)
		45: check.call(not title.asking and not title.gone, "Enter keeps the save")
		50: _key(KEY_D, true)
		51: set_meta(&"turn", title._turn)
		80:
			_key(KEY_D, false)
			check.call(title._turn > float(get_meta(&"turn")) + 0.3, "D walks around the plane")
			tap.call(KEY_ENTER)
		700:
			check.call(title == null and f.mode == Flight.Mode.FLY and hud.visible and not player.autopilot.is_valid() and player.hull == 100.0, "Continue takes off: %.0f m up at %.0f m/s" % [f.altitude - f.ground, f.vel.length()])
			_key(KEY_S, true)
		740:
			check.call(f.forward().y > 0.2, "and the plane is yours")
			_key(KEY_S, false)
			tap.call(KEY_ESCAPE)
			tap.call(KEY_ENTER)
			await get_tree().create_timer(0.3).timeout # while paused no frames are counted
			check.call(hud.asking and get_tree().paused, "paused, Enter asks first")
			tap.call(KEY_ESCAPE)
			await get_tree().create_timer(0.3).timeout
			check.call(not hud.asking and hud.paused and get_tree().paused, "Esc goes back to the pause screen")
			tap.call(KEY_ENTER)
			tap.call(KEY_ENTER)
			_menus = 0
			get_tree().root.set_meta(&"menu_again", true)
	if n == 10 and get_tree().root.has_meta(&"menu_again"): # back from the pause screen: now start over
		check.call(title != null and not title.gone, "and Enter twice goes to the main screen")
		title.asking = true
		title.pick = 1
		_menus = 1
		tap.call(KEY_ENTER)


## profile=1: switches one part off at a time while flying and prints what each one costs.
const PARTS := ["all", "clouds", "air", "sun shadows", "sea", "land", "ship", "underwater pass", "reflection sky", "sea waves", "trees", "town", "town shadows", "town walls", "town ground", "half pixels", "everything", "all again"]
func _profile() -> void:
	var now := Time.get_ticks_usec()
	var part := (n - 60) / 70
	if n >= 60 and (n - 60) % 70 == 0:
		if not times.is_empty():
			times.sort()
			print("without %-16s %6.2f ms" % [PARTS[part - 1], times[times.size() / 2]])
			times.clear()
		if part >= PARTS.size():
			get_tree().quit()
			return
		var off: String = PARTS[part]
		var none := off == "everything"
		sky.set_process(off != "reflection sky" and not none)
		ocean.set_process(off != "sea waves" and not none)
		terrain.forests = off != "trees"
		get_viewport().scaling_3d_scale = 0.4 if off == "half pixels" else 0.50
		air.clouds_on = off != "clouds"
		air.enabled = off != "air" and not none
		sky.shadows = off != "sun shadows"
		sky._get_light().shadow_enabled = off != "sun shadows"
		ocean.visible = off != "sea" and not none
		terrain.visible = off != "land" and not none
		player.ship.visible = off != "ship"
		for s in player.campaign.sites if player.campaign else []:
			if s.node == null: continue
			for x: Node in s.node.get_children():
				var walls := x is MultiMeshInstance3D and (x as MultiMeshInstance3D).material_override == null
				(x as Node3D).visible = off != "town" and not (off == "town walls" and walls) and not (off == "town ground" and x is MeshInstance3D)
				if walls: (x as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if off == "town shadows" else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for e in cam.compositor.compositor_effects:
			if e is TidewaterUnderwaterEffect:
				e.enabled = off != "underwater pass"
	elif n > 60 and (n - 60) % 70 > 25:
		times.append((now - last_us) / 1000.0)
	last_us = now


## A stronghold is settled: it pays, and a whole world of friends sells to you for less.
func _site_won(s: Campaign.Site, friendly: bool, c: Campaign) -> void:
	Galaxy.won_site(s.title, friendly)
	player.earn((220 if s.boss else 110) * (1 + Routes.grade()) / 2 * Powers.double(), "%s settled" % s.title)
	var joins := Galaxy.new_pilot() if friendly and Galaxy.wing.is_empty() else ""
	c.say("%s  %s%s" % [s.title, Campaign.ending(s, friendly), ".      %s joins you as wingman" % joins if joins != "" else ""], 9.0)
	if s.visiting:
		(Galaxy.taken[Galaxy.here] as Dictionary).erase(s.title) # another may come here one day
		if Galaxy.taken[Galaxy.here].is_empty(): Galaxy.taken.erase(Galaxy.here)
		if Galaxy.here == Powers.flagship: Powers.sunk(s.model)
		player.earn(Powers.FLAG_PAY, "%s sunk" % Giant.ALL[s.model].name)
	if c.sites.all(func(x: Campaign.Site) -> bool: return x.visiting or x.remote or x.state in ["won", "friend"]) and Galaxy.won_world(friendly):
		if friendly and joins == "": joins = Galaxy.new_pilot()
		player.earn(250, "%s is yours" % star.title if not friendly else "%s is your friend" % star.title)
		c.say("%s is %s.   Every shop here sells to you for less now%s" % [star.title, "your ally" if friendly else "conquered", ".      %s joins you" % joins if joins != "" else ""], 13.0)


func _jump_to(where: int) -> void:
	if Jump.now or where < 0 or where >= Galaxy.stars.size(): return
	Galaxy.here = where
	Routes.open(where)
	Routes.news.erase(where)
	Powers.tick()
	Galaxy.save()
	Jump.go(get_tree(), Galaxy.now())


func _exit_tree() -> void:
	get_tree().auto_accept_quit = true
	if Net.now: Net.now.detach()


## N: look for a friend on this wifi, then switch between friends and duel. While paused: leave.
func _net_key() -> void:
	var net := Net.now
	if net == null or placing: return
	if get_tree().paused:
		net.leave()
		return
	match net.state:
		"off": net.look()
		"looking": net.leave()
		"linked":
			net.set_duel(not net.duel)
			player.campaign.say("Duel: you against each other" if net.duel else "Friends: you fly together", 5.0)


func _map_key(code: Key) -> void:
	match code:
		KEY_M when hud.map_world: # farther out: the stars
			_leave_world()
			_open_stars()
		KEY_M, KEY_ESCAPE:
			_leave_world()
			if hud.star_map: hud.star_map.shut()
			get_viewport().disable_3d = false
			hud.map_open = false
			get_tree().paused = false
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE when hud.map_world:
			if not hud.world_pick.is_empty():
				player.course = {"dir": hud.world_pick.dir, "height": hud.world_pick.height, "name": hud.world_pick.name}
				_leave_world()
				hud.map_open = false
				get_tree().paused = false
		KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN when hud.map_world: pass # held keys, see _step_world
		KEY_A: _look_at_star(hud.star_map.beside(-1.0, hud.get_viewport_rect().size))
		KEY_D: _look_at_star(hud.star_map.beside(1.0, hud.get_viewport_rect().size))
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE: _go_to_star()


func _look_at_star(s: int) -> void:
	hud.map_pick = s
	hud.star_map.pick = s
	if player.sound: player.sound.chime(1)


## Jump there, or buy the way in.
func _go_to_star() -> void:
	var s: int = hud.map_pick
	if s == Galaxy.here or Jump.now: return
	var toll := Routes.cost(s)
	if toll > 0 and Routes.known(s):
		if Galaxy.salvage < toll: return
		Galaxy.salvage -= toll
		Routes.open(s)
		Galaxy.save()
		hud.star_map.refresh()
		player.sound.chime(8)
		return
	if not Routes.is_open(s) or Galaxy.hops(s) > Galaxy.jump_range(): return
	if Net.now: Net.now.jump(s)
	_jump_to(s)


func _open_stars() -> void:
	if hud.star_map == null:
		hud.star_map = StarMap.new()
		add_child(hud.star_map)
	hud.star_map.size = Vector2i(get_viewport().get_visible_rect().size)
	hud.star_map.open(hud.map_pick)
	get_viewport().disable_3d = true # no need to draw the world behind it


## On the star map: a click picks a world, a second click goes there, and the wheel moves closer.
func _unhandled_input(e: InputEvent) -> void:
	var b := e as InputEventMouseButton
	if b == null or not b.pressed or hud == null or not hud.map_open or hud.map_world or hud.star_map == null: return
	match b.button_index:
		MOUSE_BUTTON_WHEEL_UP: hud.star_map.zoom(0.93)
		MOUSE_BUTTON_WHEEL_DOWN: hud.star_map.zoom(1.075)
		MOUSE_BUTTON_LEFT:
			var s: int = hud.star_map.under(b.position, hud.get_viewport_rect().size)
			if s < 0: return
			if s == hud.map_pick: _go_to_star()
			else: _look_at_star(s)


func _step_stars(dt: float) -> void:
	var go := Vector2(Input.get_axis(&"ui_left", &"ui_right"), Input.get_axis(&"ui_down", &"ui_up"))
	hud.star_map.step(dt, go, float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))


# ------------------------------------------------------------------ the planet from far above

var _world_was := [] # the frame and camera to go back to
var _world_high := 0.0

## The camera rises until you see the whole planet. The planet turns under it with the arrow keys; you stay where you were.
func _enter_world() -> void:
	_world_was = [frame.ex.duplicate(), frame.ey.duplicate(), frame.ez.duplicate(), frame.travel_x, frame.travel_z, cam.transform, cam.fov, player.ship.visible, air.coverage, air.haze]
	_world_high = maxf(cam.position.y, 300.0)
	hud.world_marks = hud.places_on_world()
	hud.world_pick = {}
	hud.map_world = true
	_under = false
	air.enabled = true
	air.coverage = minf(air.coverage, 0.2) # thin clouds, so you see the land
	air.haze = minf(air.haze, 1.0) * 0.45
	air.dust = 0.0
	air.tint = star.air
	sky.sun_illuminance = _sunny
	if player.weather: player.weather.visible = false # no rain on the map; the next frame of flying brings the weather back


func _leave_world() -> void:
	if not hud.map_world: return
	hud.map_world = false
	frame.ex = _world_was[0]; frame.ey = _world_was[1]; frame.ez = _world_was[2]
	frame.travel_x = _world_was[3]; frame.travel_z = _world_was[4]
	cam.transform = _world_was[5]
	cam.fov = _world_was[6]
	player.ship.visible = _world_was[7]
	air.coverage = _world_was[8]
	air.haze = _world_was[9]
	_draw_world()


func _step_world(dt: float) -> void:
	var top := frame.radius * 1.75
	_world_high = lerpf(_world_high, top, 1.0 - exp(-2.6 * dt))
	var go := Vector2(Input.get_axis(&"ui_left", &"ui_right"), Input.get_axis(&"ui_up", &"ui_down"))
	if opts.has("shot") and opts.has("pan"): go = Vector2(float(opts.pan), 0)
	if go != Vector2.ZERO:
		go = go.normalized() * frame.radius * 0.75 * dt
		frame.advance(go.x, go.y, 0.0)
	player.ship.visible = false
	cam.position = Vector3(0, _world_high, 0)
	cam.basis = Basis(Vector3.RIGHT, -PI / 2.0)
	cam.fov = lerpf(cam.fov, 46.0, 1.0 - exp(-4.0 * dt))
	hud.world_high = _world_high
	_draw_world()


## Tells the grass where your ship is and where it must not grow.
func _mow() -> void:
	if player == null or opts.has("nograss") or player.campaign and player.campaign.metro:
		terrain.over_ground = 1e9
		return
	var f := player.flight
	terrain.over_ground = cam.position.y - f.ground
	if terrain.over_ground > 90.0: return
	var town := []
	if player.campaign:
		var best := 4000.0
		for s in player.campaign.sites:
			if s.kind != "base" or (s.floats() or s.form == "sunken"): continue
			var p := player.campaign.place(s)
			if p.length() - s.pad > best: continue
			best = p.length() - s.pad
			town = [p, frame.basis() * player.campaign._axes(s), s.pad + 60.0, s.run * 0.5, s.city, s.lobes]
	var hard := clampf(f.throttle + (0.6 if f.boosting else 0.0), 0.15, 1.5) if f.mode != Flight.Mode.WRECKED else 0.0
	terrain.blow(player.war.me() if player.war else Vector3(0, f.altitude, 0), f.basis * (Vector3.DOWN if f.hovering else Vector3.BACK), hard, town)


func _draw_world() -> void:
	terrain.over_ground = 1e9
	terrain.update(cam)
	var sun := frame.dir_to_world(sun_planet)
	sky.sun_override = sun
	if player and player.weather: air.fronts = player.weather.in_the_air()
	air.update(frame, cam.global_position, sun, sky.sun_illuminance, sky.get_sky_irradiance(), clock)
	if sky._sky_material: sky._sky_material.set_shader_parameter(&"star_basis", frame.basis().transposed())


## Command drops flares and Q picks a target, so Command + Q in the air is almost never meant to quit.
func _notification(what: int) -> void:
	if what != NOTIFICATION_WM_CLOSE_REQUEST: return
	if player and title == null and not opts.has("shot") and not get_tree().paused and not placing and Input.is_physical_key_pressed(KEY_META):
		player.war.next_mark()
		player.campaign.say("To quit:  Esc, then Command + Q", 5.0)
		return
	get_tree().quit()


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if title:
		if k.pressed and not k.echo: title.key(k.physical_keycode, k.unicode)
		return
	if player == null or opts.has("shot") and not opts.has("keys") and not opts.has("switch") and not opts.has("menu") or not k.pressed or k.echo:
		return
	if hud.map_open:
		_map_key(k.physical_keycode)
		return
	if hud.asking: # really to the main screen?
		if k.physical_keycode == KEY_ESCAPE: hud.asking = false
		elif k.physical_keycode in [KEY_ENTER, KEY_KP_ENTER] and not placing and Jump.now == null:
			Galaxy.save() # everything is saved already
			if Galaxy.keep: Galaxy.start() # as the save has it: a plane from an unfinished heist goes back
			_again()
		return
	match k.physical_keycode:
		KEY_N when Net.ON: _net_key()
		KEY_ENTER, KEY_KP_ENTER when get_tree().paused: hud.asking = true
		KEY_M:
			if placing or Jump.now: return
			hud.map_open = true
			hud.map_pick = Galaxy.here
			get_tree().paused = true
			_enter_world()
		KEY_ESCAPE:
			get_tree().paused = not get_tree().paused
			hud.paused = get_tree().paused
		KEY_H:
			hud.visible = not hud.visible
		KEY_T:
			# about 1.5 hours later each press
			sun_planet = frame.dir_to_planet(frame.dir_to_world(sun_planet).rotated(Vector3(0.35, 0, 1).normalized(), TAU / 16.0))


const SEA_MILK := Vector3(0.016, 0.034, 0.038)
var _late := 0.0
static var _smaller := false # kept from world to world
var _ab := [[], []]
func _set_ab(what: String, off: bool) -> void:
	PlanetTerrain.skip = what if off else ""


var _step_ms := 0.0 # for hitch=1
var _land_ms := 0.0

## On a slow or busy Mac: when fewer trees are not enough, draw the 3D picture a little smaller, one time.
func _ease(dt: float) -> void:
	var view := get_viewport()
	if view.scaling_3d_scale < 0.49: # each change stops the picture for 80 ms, so the way back waits for a jump, see _ready
		_smaller = terrain._busy_ms > 10.5
		return
	_late = _late + dt if terrain._busy_ms > 14.9 and terrain.tree_reach < 1600.0 else maxf(_late - dt, 0.0)
	if _late > 3.0:
		view.scaling_3d_scale = 0.44
		_smaller = true
		if opts.has("hitch"): print("hitch %d 0 ms: the picture got smaller here" % n)


## Under thick clouds the light from above is grey, not blue.
func _dull(c: Vector3) -> Vector3:
	if player == null or player.weather == null: return c
	return c.lerp(Vector3(0.96, 1.0, 1.05) * (c.x * 0.3 + c.y * 0.55 + c.z * 0.15) * 1.1, 0.88 * player.weather.grey)


var _seen_at := 0
func _process(delta: float) -> void:
	if opts.has("switch"): # frozen moments, maps and pause included
		var ms := Time.get_ticks_msec()
		if _seen_at > 0 and ms - _seen_at > 50: print("  frozen %d ms, %s" % [ms - _seen_at, "star map" if hud and hud.map_open else ("world map" if hud and hud.map_world else ("paused" if get_tree().paused else ("arriving" if placing or Jump.now else "flying")))])
		_seen_at = ms
	if n == 5: RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if n > 60 and terrain and not opts.has("profile"): terrain.tune_trees(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), delta)
	if n > 60 and terrain and not opts.has("profile"): _ease(delta)
	if hud and hud.map_world and opts.has("world"): # for pictures
		_step_world(delta)
		n += 1
		if n == int(opts.get("frames", "240")) + 60:
			get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % opts.shot)
			print("%s median 0, tiles %d" % [opts.shot, terrain.visible_tiles])
			get_tree().quit()
		return
	if get_tree().paused:
		if hud and hud.map_world: _step_world(delta)
		elif hud and hud.map_open and hud.star_map: _step_stars(delta)
		return
	var sp := float(opts.get("speed", "0"))
	var fwd := -cam.global_basis.z
	if placing:
		pass
	elif title:
		if _off >= 0.0: _step_off(1.0 / 60.0 if opts.has("shot") else delta)
		else: title.step(delta)
	elif player:
		# test flights use an even step so every run is the same
		var t0 := Time.get_ticks_usec()
		player.step(1.0 / 60.0 if opts.has("shot") else delta)
		_step_ms = (Time.get_ticks_usec() - t0) / 1000.0
	else:
		frame.advance(fwd.x * sp * delta, fwd.z * sp * delta, cam.position.y)
	ocean.travel_x = frame.travel_x
	ocean.travel_z = frame.travel_z
	var t1 := Time.get_ticks_usec()
	_mow()
	terrain.update(cam)
	_land_ms = (Time.get_ticks_usec() - t1) / 1000.0
	# deep under water the air and clouds cannot be seen, so they are not worked out, nor are far shadows
	var deep := cam.position.y < -160.0
	if deep != _deep:
		_deep = deep
		air.enabled = not deep
	var under := cam.position.y < -1.5
	if under != _under:
		_under = under
		ocean.appearance.scattering = Vector3(0.014, 0.023, 0.030) if under else SEA_MILK # clearer once you are in it
		var drinks := star.sea + Vector3(0.03, 0.006, 0.016)
		ocean.appearance.absorption = drinks.min(Vector3(0.26, 0.055, 0.045)) if under else drinks # some seas swallow so much that you would see nothing at all
		ocean.appearance.backscatter = 0.035 if under else 0.10
		sky._get_light().directional_shadow_max_distance = 260.0 if under else float(opts.get("shadow", "7000"))
	clock += delta
	var sun := frame.dir_to_world(sun_planet)
	if player and player.storm: player.storm.daylight = sky.get_sky_irradiance()
	if player and player.weather and not placing:
		player.weather.visible = true
		if not opts.has("clouds"): air.coverage = player.weather.cover
		air.clouds_on = air.coverage > 0.0 or not player.weather.fronts.is_empty()
		air.haze = player.weather.haze
		sky.sun_illuminance = _sunny * player.weather.sun
		air.dust = player.weather.brown
		air.tint = star.air.lerp(star.air * 0.35, player.weather.grey)
	sky.sun_override = sun
	if player: player.sun_height = sun.y
	_second_sun(sun)
	var glow := _dull(sky.get_sky_irradiance())
	var sea_look := ocean.get_water_material()
	if sea_look:
		sea_look.set_shader_parameter(&"cloud_cover", air.coverage)
		sea_look.set_shader_parameter(&"cloud_drift", Vector2(clock * 0.0012, clock * 0.0007))
	if player and player.weather: air.fronts = player.weather.in_the_air()
	air.update(frame, cam.global_position, sun, sky.sun_illuminance, glow * (1.0 + (player.storm.flash * 1.3 if player and player.storm else 0.0)), clock)
	if film and player:
		for b: Array in player.war.fx.bangs: film.wave(b[0], b[1])
		player.war.fx.bangs.clear()
	if film: film.update(delta, player.war.slid if player else Vector3.ZERO, cam, sun, Vector3(1.0, 0.9, 0.76).lerp(Vector3(1.0, 0.6, 0.35), clampf(1.0 - sun.y * 3.0, 0.0, 1.0)), player.flight if player else null)
	# light from the whole sky, clouds included, so shade is never black
	var env := sky._get_environment()
	var grey := glow.x * 0.25 + glow.y * 0.65 + glow.z * 0.1
	var fill := (glow * 2.4 + Vector3.ONE * grey * 4.6) * float(opts.get("amb", "1")) * (1.0 + 1.6 * smoothstep(0.35, 0.02, sun.y) * smoothstep(-0.12, 0.02, sun.y)) + Vector3(0.10, 0.115, 0.15) # eyes get used to a low sun
	fill += twin_light
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_sky_contribution = 0.0
	env.ambient_light_color = Color(fill.x, fill.y, fill.z).linear_to_srgb()
	env.ambient_light_energy = 1.0
	if sky._sky_material:
		sky._sky_material.set_shader_parameter(&"star_basis", frame.basis().transposed())
		var dark := smoothstep(-0.04, -0.20, sun.y)
		sky._sky_material.set_shader_parameter(&"aurora", _lights * dark * lerpf(0.4, 1.0, smoothstep(0.2, 0.75, absf(frame.ey[1])))) # strongest round the poles
		sky._sky_material.set_shader_parameter(&"aurora_at", Vector2(frame.travel_x, frame.travel_z) / 7000.0) # it hangs over a place: you fly under it and past it
		sky._sky_material.set_shader_parameter(&"falling", dark)
	if heavens:
		heavens.visible = not (hud and hud.map_world)
		heavens.step(sun, _sunny * sky.exposure / sky.get_effective_exposure() * lerpf(1.0, 0.55, smoothstep(0.05, -0.15, sun.y)), cam.global_position) # eyes open wide at night: these must not glare
	if player == null and not placing:
		terrain.request_probes(PackedVector3Array([frame.up_dir()]))
	if _cover and not placing:
		_cover.color.a = maxf(_cover.color.a - delta * 0.8, 0.0)
	if placing:
		return
	n += 1
	if player and n == 5 and opts.has("burn"): # for pictures: scorch marks on the ground ahead
		for i in 4: player.war.fx.boom("ground", Vector3(i * 22.0 - 33.0, maxf(player.flight.ground, 1.0), -90.0 - i * 30.0), 1.0 + i * 0.5)
	if hud and not hud.map_open and n >= 60 and opts.has("stars"): # for pictures: the star map, a shelf of the shop, the ring course, hovering
		for i in 5: Powers.tick()
		hud.map_open = true
		hud.map_pick = int(opts.get("pick", str(Galaxy.here)))
		_open_stars()
		if opts.has("turn"): hud.star_map.turn += float(opts.turn)
		if opts.has("tilt"): hud.star_map.tilt = float(opts.tilt)
		if opts.has("zoom"): hud.star_map._far_to = float(opts.zoom)
	elif hud and hud.map_open and hud.star_map and opts.has("stars"): _step_stars(delta)
	if opts.has("career") and n == 2: # a game somewhere on the way, for pictures
		Galaxy.keep = true
		Galaxy.hold = true
		for x: String in (opts.career as String).split(","): Routes.open(int(x))
		Galaxy.done = {18: "friend"}
		Missions.tale = {"trust": {"juno": 1, "varn": 1}, "done": ["varn1", "juno1"]}
	if title and n == int(opts.get("go", "-1")): # for pictures of the take-off
		title.gone = true
		_picked("Continue")
	if n == 60 and opts.has("shelf"):
		for i in player.shop.offers.size():
			if player.shop.offers[i].shelf == int(opts.shelf):
				player.shop.pick = i
				break
	if n == 5 and opts.has("heist"): # for pictures: heist=plane, gold or crown in the town of site=
		var hs := player.campaign.sites[int(opts.get("site", "0"))]
		player.jobs.take({"kind": "heist", "loot": opts.heist, "to": hs, "from": player.campaign.sites.filter(func(x: Campaign.Site) -> bool: return x != hs and x.kind == "base")[0], "plane": opts.get("plane", "hammer"), "pay": 100, "name": "Heist"})
	if n == 5 and opts.has("plane") and not opts.has("heist"):
		Galaxy.look.plane = opts.plane
		player.take_gear()
	if opts.has("burst") and n == int(opts.burst): # for pictures: a bomb goes off 420 m ahead at this frame
		var bomb := Bombs.Bomb.new()
		bomb.node = Node3D.new()
		add_child(bomb.node)
		var ahead := player.flight.forward().slide(Vector3.UP).normalized() * 420.0
		bomb.pos = Vector3(ahead.x, maxf(player.flight.ground, player.flight.water), ahead.z)
		player.war.bombs._burst(bomb)
	if n == 20 and opts.has("race"): player.jobs.take({"kind": "race", "from": player.campaign.sites[int(opts.get("site", "0"))], "time": 75.0, "seed": 4, "name": "The course", "pay": 55})
	if n == 60 and opts.has("race") and not player.jobs.rings.is_empty():
		var q := player.jobs._ring(0)
		var to := player.jobs._ring(1) - q
		var way := to.slide(Vector3.UP).normalized()
		frame.advance(q.x - way.x * 230.0, q.z - way.z * 230.0, 0.0)
		player.flight.altitude = player.jobs._ring(0).y + 14.0
		player.flight.basis = Basis.looking_at(way, Vector3.UP)
		player.flight.vel = way * 100.0
		player._look = player.flight.basis
	if n == 20 and opts.has("hover"):
		player.flight.hover = true
		player.flight.hovering = true
		player.flight.vel = Vector3.ZERO
	if opts.has("world") and n == 60 and hud:
		hud.map_open = true
		_enter_world()
		return
	if opts.has("log") and player and n % 60 == 0:
		var lf := player.flight
		print("log %4d height %.1f ground %.1f water %.1f speed %.1f climb %.1f nose %.2f mode %d normal %.2f ahead %d" % [n, lf.altitude, lf.ground, lf.water, lf.vel.length(), lf.vel.y, lf.forward().y, lf.mode, lf.ground_normal.y, terrain.pending])
	if opts.has("switch"):
		_switch_check()
	if opts.has("trial"):
		_trial()
	match opts.get("debug", ""):
		"nosun": sky._get_light().visible = false
		"nosky":
			sky._get_environment().ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
			sky._get_environment().reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		"noshadow": sky.shadows = false
	if opts.has("life"):
		if player: _live()
		return
	if opts.has("battle"):
		_battle_check()
		return
	if opts.has("lap"):
		_lap_check()
		return
	if opts.has("keys"):
		_keys_check()
		return
	if opts.has("crash"):
		_crash_check()
		return
	if opts.has("menu"):
		_menu_check()
		return
	if opts.has("profile"):
		_profile()
		return
	if not opts.has("shot"):
		return
	var now := Time.get_ticks_usec()
	var total := int(opts.get("frames", "400"))
	if opts.has("ab") and n > 90: # ab=strips: that part is left out every other second, so both ways meet the same load from other apps
		var off := (n / 60) % 2 == 1
		if n % 60 > 6: _ab[int(off)].append((now - last_us) / 1000.0)
		elif n % 60 == 0: _set_ab(opts.ab, off)
		if n == total - 1:
			for i in 2:
				var a: Array = _ab[i]
				a.sort()
				var sum := 0.0
				for x: float in a: sum += x
				print("ab %s %s: mean %.2f, median %.2f, slowest 10%% %.2f, 3%% %.2f, 1%% %.2f ms (%d frames)" % [opts.ab, "WITHOUT" if i else "with   ", sum / a.size(), a[a.size() / 2], a[int(a.size() * 0.9)], a[int(a.size() * 0.97)], a[int(a.size() * 0.99)], a.size()])
	if opts.has("hitch") and n > 60: # hitch=1: what each slow frame was busy with
		var took := (now - last_us) / 1000.0
		if took > 22.0:
			var rid := get_viewport().get_viewport_rid()
			print("hitch %d %.0f ms: flying %.1f, land %.1f, trees %.1f, drawing setup %.1f + %.1f, graphics chip %.1f, tiles waiting %d, pipelines %d" % [n, took, _step_ms, _land_ms, terrain.trees_ms,
				RenderingServer.viewport_get_measured_render_time_cpu(rid), RenderingServer.get_frame_setup_time_cpu(), RenderingServer.viewport_get_measured_render_time_gpu(rid), terrain.pending,
				Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_DRAW) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SPECIALIZATION) + Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_SURFACE)])
	if n > total / 2:
		times.append((now - last_us) / 1000.0)
	last_us = now
	# snaps=30,60: small pictures along the way; since=wreck counts from the crash
	if opts.has("snaps"):
		if opts.get("since", "") == "wreck":
			_since = _since + 1 if player.flight.mode == Flight.Mode.WRECKED else 0
		else:
			_since = n
		if str(_since) in (opts.snaps as String).split(","):
			var small := get_viewport().get_texture().get_image()
			small.resize(960, 540)
			small.save_jpg("res://shots/%s_%04d.jpg" % [opts.shot, _since], 0.9)
	if n == total:
		print("  sun colour %s sky %s exposure %.2f mode %d" % [sky.get_key_light_irradiance(), sky.get_sky_irradiance(), sky.get_effective_exposure(), get_viewport().scaling_3d_mode])
		times.sort()
		DirAccess.make_dir_absolute("res://shots")
		var img := get_viewport().get_texture().get_image()
		print("  land pixel %s" % img.get_pixel(img.get_width() * 2 / 5, img.get_height() * 24 / 25))
		get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % opts.shot)
		print("  tiles %d pending %d ground %.1f m" % [terrain.visible_tiles, terrain.pending, terrain.get_probes()[0] if terrain.get_probes() else NAN])
		print("  grass patches %d, %.0f m up" % [terrain.grass_used, terrain.over_ground]); print("  drawing %.1f ms, forest to %.0f m, scale %.2f" % [terrain._busy_ms, terrain.tree_reach, get_viewport().scaling_3d_scale])
		print("%s median %.2f ms, slowest 1%% %.2f ms, travelled %.0f m" % [opts.shot, times[times.size() / 2], times[int(times.size() * 0.99)], frame.travel_x])
		get_tree().quit()
