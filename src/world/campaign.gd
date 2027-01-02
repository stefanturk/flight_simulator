class_name Campaign
extends Node3D
## What there is to do on a planet: strongholds of the people who live here, and raiders who want them.
## Beat a raid and land: friends. Shoot the locals: they fight you, and you must beat them and land.

class Site:
	var kind := "base" # base, port, sky, capital, beast
	var boss: Node3D # a Capital or a Leviathan
	var model := "ironclad" # which kind of great ship
	var limbs: Array = [] # its parts
	var scar_was: Array = [] # how damaged it was when it woke
	var scar_in := 2.0
	var title := ""
	var dir := [0.0, 1.0, 0.0]
	var height := 0.0
	var pad := 320.0 # everything of the town is within this far of its middle
	var lobes: Array[Vector4] = [Vector4(0, 0, 262, 262)] # its outline: [middle x, middle z, half as wide, half as long], see layout.gd
	var wonder: Wonder # a shape of its own: a hollow mountain, a living island
	func floats() -> bool: # the town stands on something in the air or in the sea
		return form in ["cloud", "turtle"]
	var greens := {} # building -> [first, how many] of the trees on it
	var green: MultiMesh
	var green_at := []
	var capital := false # the biggest town of its world
	var cells := {} # in a town: which buildings touch each 60 m square
	var run := 560.0 # how long the runway is
	var ward := "" # what guards the town: a wall, a moat or a shield, see wards.gd
	var circle := false # a railway runs round it
	var posts: Array[Vector2] = []
	var dome: MeshInstance3D
	var dome_up := 0.0
	var dome_hit := 0.0
	var state := "new" # new, busy, clear, won, friend
	var guards: Array[Unit] = []
	var raiders: Array[Unit] = []
	var wave := 0 # waves of raiders that have come so far
	var waves := 0 # how many come in all, see Campaign.waves()
	var under := 0.0 # how long raiders have been over it in this raid
	var calm := 0.0 # how long you have been near without a raid
	var next_wave := 0.0 # seconds until the next one
	var node: Node3D
	var solids: Array = [] # [x, z, radius, height, hp, when it fell or -1, its MultiMesh, number in it, turn and size] in site space
	var lots := {} # in a city: which building stands on which plot
	var city := false
	var visiting := false # here for a while; the world can be settled without it
	var remote := false # round the other side; the world can be settled without it too
	var form := "" # "", peak, cloud or sunken: where this town stands
	var paid := 0 # waves already paid for
	var bridges: Array[Dictionary] = [] # over a city, see high_city.gd
	var isles: Array = [] # [place, radius, depth]
	var flyers := {} # which flying cars use which street
	var sky_cars: MultiMesh
	var sky_ways: Array[bool] = [] # true when it flies across
	var sky_spans: Array[Vector2] = [] # middle and half the length of its street
	var sky_paths: Array[Color] = [] # street, height, start, speed of each flying car
	var tower := Vector3.ZERO # top of the control tower, beside the runway
	var lost := {} # flying cars that were shot: number -> when
	var falling: Array = [] # [solid, mesh, way it leans, rubble, next puff]

var player: Player
var war: War
var frame: PlanetFrame
var terrain: PlanetTerrain
var sites: Array[Site] = []
var world_seed := 7
var said := "" # the line of news on screen
var said_for := 0.0
var builder: Builder
var paint := Color(0.42, 0.40, 0.37)
var accent := Color(0.1, 0.75, 0.8)
var lane := 0.0
var visited := false # a dreadnought is passing through
var visitors: Array = ["ironclad"] # what kinds, see war/giant.gd
var big_kind := "ironclad" # the one that lives here
var great := false # the raiders' great ship is here
var cities := 0 # how many of the towns are great cities
var downtown: City
var culture: Culture
var places: Places
var forms: Array[String] = [] # special towns of this world
var metro: Metro # this whole world is one city
var on_deck: Site # the cloud city you are over
var docked: Site # the sunken city you have stopped at
var quiet: Site # you are robbing this town: no raid gets in the way
var serpent := false # a leviathan lives here
var warden := false # nobody lives here but the Warden
var _hits := 0
var _told_field := -1e9
static var only_ward := "" # for pictures: every town gets this one
var town: Town
signal site_won(s: Site, friendly: bool)

const NEAR := 11000.0
var reach := NEAR # nearer on tiny worlds, or every town would wake at once
const RAIDER := Color(0.10, 0.10, 0.11)
const RAIDER_GLOW := Color(0.95, 0.12, 0.05)


func setup(p: Player, seed_: int) -> void:
	player = p
	war = p.war
	frame = p.frame
	terrain = p.terrain
	world_seed = seed_
	reach = minf(NEAR, frame.radius * 0.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 31 + 5
	accent = Color.from_hsv(rng.randf_range(0.28, 0.85), 0.85, 0.85)
	paint = Color.from_hsv(rng.randf(), rng.randf_range(0.05, 0.35), rng.randf_range(0.42, 0.62))
	builder = Builder.new(seed_, accent)
	culture = Culture.new(builder, Galaxy.now())
	places = Places.new(culture, frame.radius)
	war.locals_hostile = rng.randf() < 0.35 and seed_ != 7
	war.locals_hit.connect(_on_locals_hit)
	war.unmade.connect(_on_unmade)
	war.killed.connect(_on_killed)
	war.landed.connect(func(from: Unit, u: Unit) -> void: if from.site is Site: (from.site as Site).raiders.append(u))


static func make_name(rng: RandomNumberGenerator) -> String:
	var a := ["Ka", "Or", "Ves", "Tal", "Ish", "Mu", "Ze", "Bra", "Eth", "Lo", "Nar", "Qui", "Sol", "Ud", "Xe"]
	var b := ["ra", "li", "mo", "the", "shu", "ga", "vi", "no", "ka", "ri"]
	var c := ["n", "th", "sk", "l", "ar", "is", "os", "um", "ek", ""]
	return a[rng.randi() % a.size()] + b[rng.randi() % b.size()] + (b[rng.randi() % b.size()] if rng.randf() < 0.35 else "") + c[rng.randi() % c.size()]


## Looks for good spots around the ship, before any ground is made. Slow: call while the screen is dark.
func find_sites() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 101
	var k := clampf(frame.radius / 40000.0, 0.16, 1.0)
	var here := [frame.ey[0], frame.ey[1], frame.ey[2]]
	# kind, nearest and farthest distance (km)
	var plans := [["base", 4.5, 8.0], ["port", 5.0, 14.0], ["base", 13.0, 26.0], ["sky", 12.0, 24.0], ["base", 26.0, 46.0]]
	if Galaxy.here == Metro.STAR and frame.radius < 5000.0: plans = [["district", 4.0, 7.0], ["district", 12.0, 22.0], ["district", 26.0, 40.0], ["district", 40.0, 58.0], ["sky", 12.0, 24.0]]
	if warden: plans = [["warden", 14.0, 17.0]]
	var left := cities
	for plan: Array in plans:
		if plan[0] == "base" and left > 0:
			plan[0] = "city"
			left -= 1
	if great: plans.append(["capital", 9.0, 17.0])
	if serpent: plans.append(["beast", 6.0, 20.0])
	for f in forms: plans.append([f, 9.0, 24.0]) # always last, so the older places stay where they were
	if not warden and Galaxy.here != Metro.STAR and frame.radius > 6000.0: # and more on the way round to the far side
		var half := PI * frame.radius / 1000.0 / k
		for x: Array in ([[0.42, 0.6], [0.6, 0.8], [0.8, 0.98]] if frame.radius > 15000.0 else [[0.5, 0.7], [0.75, 0.98]]): plans.append(["base", half * x[0], half * x[1], true])
	if visited: plans.append(["capital", 9.0, 17.0])
	for plan: Array in plans:
		var best := -1e9
		var pick: Site = null
		var wide: float = {"city": 2.4, "peak": 2.8, "cave": 3.0}.get(plan[0], 1.0)
		var town: bool = plan[0] in ["base", "city", "peak", "cloud", "sunken", "cave", "turtle", "district"]
		for round_no in 6:
			var ask := PackedVector3Array()
			var spots := []
			for i in 16:
				var a := rng.randf_range(-0.9, 0.9) if sites.is_empty() else rng.randf() * TAU
				var d := rng.randf_range(plan[1], plan[2]) * 1000.0 * k
				var p := [0.0, 0.0, 0.0]
				var turn := d / frame.radius # along the round ground, as far as the other side
				for j in 3: p[j] = here[j] * cos(turn) + (frame.ex[j] * sin(a) - frame.ez[j] * cos(a)) * sin(turn)
				PlanetFrame._normalize(p)
				spots.append(p)
				for o: Vector2 in [Vector2.ZERO, Vector2(300, 0), Vector2(-300, 0), Vector2(0, 300), Vector2(0, -300), Vector2(150, 150)]:
					var q := Unit.spot(frame, p, o.x * wide, o.y * wide, 0)
					PlanetFrame._normalize(q)
					ask.append(Vector3(q[0], q[1], q[2]))
			var h := await _probe(ask)
			for i in 16:
				var low := 1e9
				var high := -1e9
				var sum := 0.0
				for j in 6:
					low = minf(low, h[i * 6 + j])
					high = maxf(high, h[i * 6 + j])
					sum += h[i * 6 + j] / 6.0
				var real := sum # places are chosen by the plain shape of the sea floor, so that they never move
				low = PlanetTerrain.plain(low, terrain.sea_deep)
				high = PlanetTerrain.plain(high, terrain.sea_deep)
				var score := -absf(high - low)
				if plan[0] in ["base", "city"] and (low < 12.0 or high > terrain.mountain_height * 0.45): score -= 5000.0
				if plan[0] == "peak": score = minf(h[i * 6], terrain.mountain_height * 0.8) * 0.35 + (h[i * 6] - sum) * 0.8 - (5000.0 if h[i * 6] < 120.0 else 0.0) # a top, with the land falling away from it
				if plan[0] == "cloud": score = -maxf(high, 0.0) * 0.05
				if plan[0] == "cave": score = -absf(high - low) - (5000.0 if low < 10.0 else 0.0)
				if plan[0] == "turtle": score = -maxf(high + 60.0, 0.0) * 3.0 # deep water
				if plan[0] == "sunken": score = -absf(high + 82.0) - (high - low) * 0.4 - (5000.0 if high > -45.0 or low < -260.0 else 0.0)
				if plan[0] == "port" and high > -30.0: score -= 5000.0 + high
				if plan[0] == "beast": # wide, deep water
					score = minf(-high, 160.0) - (9000.0 if high > -45.0 else 0.0)
				if plan[0] == "sky": score = high * 0.3
				if plan[0] == "warden": score = -maxf(high, 0.0) * 0.01
				if plan[0] == "capital":
					score = -maxf(high, 0.0) * 0.02
					match String(Giant.ALL[visitors[0] if visited and plan == plans[-1] else big_kind].where):
						"sea", "deep": score = minf(-high, 140.0) - (3900.0 if high > -60.0 else 0.0)
						"land": score = -absf(high - low) - (3900.0 if low < 10.0 or high - low > 90.0 else 0.0)
				if plan[0] == "district": score = 0.0 # all of it is level
				for s in sites:
					if _apart(s.dir, spots[i]) < maxf(3800.0 * k, {"cave": 3600.0, "district": 2300.0}.get(plan[0], 0.0)): score -= 9000.0
				if score > best:
					best = score
					pick = Site.new()
					pick.kind = "base" if town else plan[0]
					pick.city = plan[0] == "city"
					if pick.city: pick.pad = City.PAD
					if plan[0] in ["peak", "cloud", "sunken", "cave", "turtle", "district"]: pick.form = plan[0]
					pick.dir = spots[i].duplicate()
					pick.height = (real if plan[0] == "sunken" else Metro.HIGH if plan[0] == "district" else Turtle.UP if plan[0] == "turtle" else maxf(maxf(high, 0.0) + 1450.0, AirEffect.cloud_base(frame.radius) + 250.0) if plan[0] == "cloud" else lerpf(h[i * 6], sum, 0.2) if plan[0] == "peak" else maxf(sum, 6.0)) if town else (maxf(high, 0.0) + 1100.0 if plan[0] == "capital" else (maxf(high, 0.0) + 1700.0 if plan[0] == "warden" else 0.0))
			if pick.form == "sunken": pick.height = minf(pick.height, -50.0)
			if plan[0] == "peak" and round_no < 5: continue # look everywhere for the best one
			if best > (-90.0 if plan[0] in ["city", "cave"] else -30.0): break
		if pick and best > -4000.0:
			pick.title = "The Warden" if pick.kind == "warden" else ("Dreadnought " if pick.kind == "capital" else ("Leviathan " if pick.kind == "beast" else "")) + make_name(rng)
			pick.visiting = visited and plan == plans[-1]
			if pick.kind == "capital":
				pick.model = visitors[0] if pick.visiting else big_kind
				_settle(pick, best, rng)
			pick.remote = plan.size() > 3
			sites.append(pick)
	if visited and not sites.is_empty() and sites[-1].visiting: # they do not always come alone
		for i in range(1, visitors.size()):
			var x := Site.new()
			x.kind = "capital"
			x.visiting = true
			x.model = visitors[i] if Giant.flies(visitors[i]) else "brood"
			x.dir = Unit.spot(frame, sites[-1].dir, 3300.0 * i, 1200.0, 0.0)
			PlanetFrame._normalize(x.dir)
			x.height = maxf(sites[-1].height, 1100.0) + 200.0 * i
			x.title = "%s %s" % [Giant.ALL[x.model].name, make_name(rng)]
			sites.append(x)
	await _spread()
	await Layout.choose(self)
	_vary()
	var pads := []
	for s in sites:
		if s.kind != "base" or s.floats(): continue
		if s.form == "cave":
			pads.append([Vector3(s.dir[0], s.dir[1], s.dir[2]), 1180.0, s.height])
			continue
		for x: Array in Layout.pads(s, _margin(s)):
			var q := Unit.spot(frame, s.dir, x[0].x, x[0].y, 0.0)
			PlanetFrame._normalize(q)
			pads.append([Vector3(q[0], q[1], q[2]), x[1], s.height])
	for s in sites:
		if s.form == "district": # and the ground of a world of streets is level everywhere
			pads = [[Vector3(0, 1, 0), 1e6, Metro.HIGH]]
			s.capital = true
			break
	terrain.set_pads(pads)


## Settles what kind of great ship fits here, its height, and its name.
func _settle(s: Site, score: float, rng: RandomNumberGenerator) -> void:
	var where := String(Giant.ALL[s.model].where)
	if where != "air" and score < -3800.0: # no such place here: something that flies, then
		s.model = "brood"
		where = "air"
	match where:
		"sea": s.height = 0.0
		"deep": s.height = -66.0
		"land": s.height = maxf(s.height - 1100.0, 0.0)
	if s.visiting: s.title = "%s %s" % [Giant.ALL[s.model].name, s.title.trim_prefix("Dreadnought ")]


## The towns were found around the place where you begin. All but the first move on, until they lie evenly round the whole
## planet. Names and order stay. One that finds no good ground stays where it was.
func _spread() -> void:
	var towns := sites.filter(func(s: Site) -> bool: return s.kind == "base" and s.form != "district")
	if towns.size() < 3 or frame.radius < 6000.0: return
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 59 + 3
	var k := clampf(frame.radius / 40000.0, 0.16, 1.0)
	var ideal := sqrt(4.0 * PI / towns.size()) * frame.radius
	var fixed := towns.filter(func(s: Site) -> bool: return s == towns[0] or s.form in ["peak", "sunken", "turtle"])
	for s: Site in towns:
		if s in fixed: continue
		var wide := 2.4 if s.city else 3.0 if s.form == "cave" else 1.0
		var best := -1e9
		for round_no in 7:
			var gap := ideal * (0.58 - 0.04 * round_no)
			var spots := []
			for i in 400:
				if spots.size() == 16: break
				var y := rng.randf_range(-1.0, 1.0)
				var a := rng.randf() * TAU
				var p := [cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y)]
				if fixed.all(func(o: Site) -> bool: return _apart(o.dir, p) > gap) and sites.all(func(o: Site) -> bool: return o == s or _apart(o.dir, p) > 4200.0 * k): spots.append(p)
			if spots.is_empty(): continue
			var ask := PackedVector3Array()
			for p: Array in spots:
				for o: Vector2 in [Vector2.ZERO, Vector2(300, 0), Vector2(-300, 0), Vector2(0, 300), Vector2(0, -300), Vector2(150, 150)]:
					var q := Unit.spot(frame, p, o.x * wide, o.y * wide, 0)
					PlanetFrame._normalize(q)
					ask.append(Vector3(q[0], q[1], q[2]))
			var h := await _probe(ask)
			for i in spots.size():
				var g := h.slice(i * 6, i * 6 + 6)
				var low := 1e9
				var high := -1e9
				var sum := 0.0
				for x in g:
					low = minf(low, x)
					high = maxf(high, x)
					sum += x / 6.0
				var score := low - high
				if s.form == "cloud": score = -maxf(high, 0.0) * 0.05
				elif low < 12.0 or high > terrain.mountain_height * 0.45: score -= 5000.0
				if score > best and score > -4000.0:
					best = score
					s.dir = spots[i]
					s.height = maxf(maxf(high, 0.0) + 1450.0, AirEffect.cloud_base(frame.radius) + 250.0) if s.form == "cloud" else maxf(sum, 6.0)
			if best > (-90.0 if wide > 1.0 else -30.0): break
		fixed.append(s)


## Those of a list that are closest to a town, so that no job sends you round the whole planet.
func closest(s: Site, list: Array, most := 3) -> Array:
	var out := list.duplicate()
	out.sort_custom(func(a: Site, b: Site) -> bool: return _apart(a.dir, s.dir) < _apart(b.dir, s.dir))
	return out.slice(0, most)


## Runways of different lengths, and what guards each town. Its own dice, so that places stay where they were.
func _vary() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed * 77 + 9
	var n := 0
	for s in sites:
		if s.kind != "base": continue
		var a := rng.randf()
		var w := rng.randf()
		var ring := rng.randf()
		if s.form == "":
			s.run = ([900.0, 1200.0, 1500.0, 1800.0] if s.city else [560.0, 700.0, 850.0, 1000.0])[int(a * 4.0)]
			if s.capital: s.run = minf([2000.0, 2300.0, 2600.0, 3000.0][int(a * 4.0)] if s.city else [1200.0, 1350.0, 1500.0, 1650.0][int(a * 4.0)], maxf(s.lobes[0].w * 2.0 - 60.0, s.run))
			if n > 0 or Galaxy.here != 0: s.ward = "wall" if w < 0.22 else "moat" if w < 0.42 else "shield" if w < 0.66 else ""
			s.circle = ring < 0.4
			if only_ward: s.ward = only_ward
			if s.lobes.size() > 1: # twins have water between them instead
				s.ward = ""
				s.circle = false
			s.pad = 0.0
			for x: Array in Layout.pads(s, _margin(s)): s.pad = maxf(s.pad, (x[0] as Vector2).length() + float(x[1]))
		elif s.form == "district":
			s.run = 800.0
			s.pad = 480.0
		elif s.form == "cave":
			s.lobes = [Vector4(0, 0, 400, 520)]
			s.run = 1100.0
			s.pad = 1180.0
		n += 1


## How much wider than its streets the level ground of a town is.
func _margin(s: Site) -> float:
	return maxf(0.0 if s.city else 58.0, {"moat": Wards.WET + 10.0, "wall": 10.0}.get(s.ward, 0.0) + (Wards.MORE_CITY if s.city else Wards.MORE) if s.ward in ["moat", "wall"] else 0.0)


func _probe(dirs: PackedVector3Array) -> PackedFloat32Array:
	while terrain._probe_busy: await get_tree().process_frame
	terrain.request_probes(dirs)
	await get_tree().process_frame
	while terrain._probe_busy: await get_tree().process_frame
	return terrain.get_probes()


func _apart(a: Array, b: Array) -> float:
	return Vector3(a[0], a[1], a[2]).distance_to(Vector3(b[0], b[1], b[2])) * frame.radius


func place(s: Site) -> Vector3:
	var r := frame.radius + s.height
	return frame.to_world(s.dir[0] * r, s.dir[1] * r, s.dir[2] * r)


## The site's own axes: up is up, the runway runs along z.
func _axes(s: Site) -> Basis:
	var d := Vector3(s.dir[0], s.dir[1], s.dir[2])
	var a := Vector3(d.y, -d.x, 0).normalized()
	return Basis(a, d, a.cross(d))


func _spot(s: Site, x: float, z: float, up: float) -> Array:
	return Unit.spot(frame, s.dir, x, z, s.height + up)


func say(t: String, secs := 6.0) -> void:
	said = t
	said_for = secs


# ------------------------------------------------------------------ buildings

func _build(s: Site) -> void:
	_put_up(s)
	if not Galaxy.keep: return
	for i: int in Powers.ruined(Galaxy.here, s.title): if i < s.solids.size(): lay_low(s, i)


## It came down before you got here.
func lay_low(s: Site, i: int) -> void:
	var o: Array = s.solids[i]
	if o[5] >= 0.0 or o[6] == null: return
	o[5] = 0.0
	(o[6] as MultiMesh).set_instance_transform(o[7], (o[8] as Transform3D).scaled_local(Vector3.ONE * 0.0001))
	s.node.add_child(_rubble(s, i))
	Greens.show(s, i, false)


func _rubble(s: Site, i: int) -> MeshInstance3D:
	var o: Array = s.solids[i]
	if _heap == null: _heap = builder.heap()
	var h := MeshInstance3D.new()
	h.mesh = _heap
	h.transform = Transform3D((o[8] as Transform3D).basis.orthonormalized() * Basis(Vector3.UP, i * 1.7).scaled(Vector3(o[2] * 1.25, minf(float(o[3]) * 0.28, o[2] * 0.9), o[2] * 1.25)), (o[8] as Transform3D).origin)
	return h


func _put_up(s: Site) -> void:
	s.node = Node3D.new()
	add_child(s.node)
	if s.kind != "base": return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.title) + world_seed
	if s.city:
		if downtown == null: downtown = City.new(builder, world_seed, frame.radius)
		downtown.build(s, rng, frame.radius)
		_runway(s)
		Layout.build(s, builder, frame.radius)
		return
	if s.form == "sunken":
		places.sunken(s, rng)
		return
	if s.form == "cloud": places.platform(s)
	if s.form in ["cave", "turtle"]:
		s.wonder = Cave.new() if s.form == "cave" else Turtle.new()
		s.node.add_child(s.wonder)
		s.wonder.setup(self, s)
	if s.form == "turtle": places.deck(s)
	if s.form == "district": # the city round it is one with all the rest, see metro.gd
		var m := builder.mast()
		var t := MeshInstance3D.new()
		t.mesh = m[0]
		t.position = Vector3(-46.0, 0.2, 30.0)
		s.node.add_child(t)
		s.tower = t.position + Vector3(0, float(m[2]), 0)
		_runway(s)
		return
	if town == null: town = Town.new(builder, world_seed, frame.radius)
	town.build(s, rng)
	_runway(s)
	Layout.build(s, builder, frame.radius)


var _edge: ArrayMesh # a light beside the runway

func _runway(s: Site) -> void:
	var run := MeshInstance3D.new()
	run.position.y = 0.1 if s.city else 0.0
	run.mesh = builder.runway(s.run, 34.0, frame.radius)
	s.node.add_child(run)
	if _edge == null: _edge = builder.edge_light()
	var many := int(s.run / 28.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _edge
	mm.instance_count = (many + 1) * 2
	for i in many + 1:
		for q in 2:
			var z := (i / float(many) - 0.5) * s.run
			mm.set_instance_transform(i * 2 + q, Transform3D(Basis.IDENTITY, Vector3((q * 2 - 1) * 18.6, run.position.y + 0.2 - (z * z + 346.0) / (2.0 * frame.radius), z)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.visibility_range_end = 900.0 + s.run * 0.5
	s.node.add_child(mi)
	Wards.build(s, builder, frame.radius)


# ------------------------------------------------------------------ buildings that come down

const RUBBLE_DUST := Color(0.34, 0.31, 0.27, 1.0)
const FALL_TIME := 4.2

static func tough(o: Array) -> float:
	return clampf(float(o[2]) * float(o[3]) * 0.10, 60.0, 650.0)


static func up_of(o: Array) -> Vector3:
	return (o[8] as Transform3D).basis.y.normalized()


static func fall_time(o: Array) -> float:
	return clampf(FALL_TIME * sqrt(float(o[3]) / 130.0), 2.5, 9.0)


## A cloud city is your ground while you are over it. Call before the ship moves.
func hold(p: Player) -> void:
	var f := p.flight
	if on_deck and f.mode != Flight.Mode.WRECKED: f.ground = p._bare
	on_deck = null
	for s in sites:
		if s.boss is Giant:
			var deck := (s.boss as Giant).deck_under(war.me())
			if deck > -1e8:
				on_deck = s
				f.ground = deck
				f.ground_normal = Vector3.UP
				p._cam_ground = deck
		if not s.floats(): continue
		var l := (frame.basis() * _axes(s)).transposed() * (war.me() - place(s))
		var d := Vector2(l.x, l.z).length()
		if d > (Turtle.RIM if s.form == "turtle" else Places.DECK) + 40.0 or l.y > 3000.0 or l.y < -Places.DEEP - 60.0: continue
		var over := f.altitude - s.height
		if d < Places.DECK and over > -4.0:
			on_deck = s
			f.ground = s.height
			f.ground_normal = Vector3.UP
			p._cam_ground = s.height
		elif s.form == "cloud" and f.mode != Flight.Mode.WRECKED and over <= -4.0 and over > -Places.DEEP and d < Places.hull(over) + 2.0: f.wreck("Hit a city from below")


## Stop over the great dome of a sunken city and you are docked, as good as landed.
func _dock(s: Site, p: Vector3, dt: float) -> void:
	var f := player.flight
	var d := p - war.me()
	if d.length() < 3500.0 and f.altitude < 60.0: player.law.sunken = true
	if f.mode != Flight.Mode.WATER or f.faster or Vector2(d.x, d.z).length() > 105.0: return
	if f.vel.length() > 16.0 or not mends(s) and s.state != "clear": return
	docked = s
	f.vel *= exp(-3.0 * dt)


## The buildings that a line on the ground could touch.
func _near(s: Site, a: Vector2, b_: Vector2) -> Array:
	if s.lots.is_empty() and s.cells.is_empty(): return range(s.solids.size())
	if s.lots.is_empty():
		var got := {}
		var n := int(a.distance_to(b_) / 30.0) + 1
		for i in n + 1:
			var p := a.lerp(b_, i / float(n)) / Town.PITCH
			for k: int in s.cells.get(Vector2i(floori(p.x), floori(p.y)), []): got[k] = true
		return got.keys()
	var out := []
	var steps := int(a.distance_to(b_) / 45.0) + 1
	for i in steps + 1:
		var p := a.lerp(b_, i / float(steps)) / City.LOT
		var n: int = s.lots.get(Vector2i(floori(p.x), floori(p.y)), -1)
		if n >= 0 and not n in out: out.append(n)
	return out


## How high the roofs are around a place, so that planes fly over a city and not through it.
func roof(at: Vector3) -> float:
	if metro: return metro.roof(at)
	for s in sites:
		if s.node == null or not s.city and s.wonder == null: continue
		var l := s.node.basis.transposed() * (at - s.node.position)
		if s.wonder:
			var up := s.wonder.top(l)
			if up > 0.0: return up
			continue
		if Vector2(l.x, l.z).length_squared() > s.pad * s.pad * 1.4: continue
		var most := 0.0
		var c := Vector2i(floori(l.x / City.LOT), floori(l.z / City.LOT))
		for i in range(-2, 3):
			for j in range(-2, 3):
				var n: int = s.lots.get(c + Vector2i(i, j), -1)
				if n >= 0 and s.solids[n][5] < 0.0: most = maxf(most, s.solids[n][3])
		return most
	return 0.0


## Does a building stand between these two places?
func hides(a: Vector3, b: Vector3) -> bool:
	if metro: return metro.hides(a, b)
	for s in sites:
		if s.node == null or s.solids.is_empty(): continue
		var turn := s.node.basis.transposed()
		var p := turn * (a - s.node.position)
		var q := turn * (b - s.node.position)
		if s.wonder:
			if s.wonder.blocks(p, q): return true
			continue
		if minf(p.y, q.y) > tallest(s): continue
		var from := Vector2(p.x, p.z)
		var way := Vector2(q.x, q.z) - from
		var len2 := maxf(way.length_squared(), 1.0)
		var mid := clampf(-from.dot(way) / len2, 0.0, 1.0)
		var room := s.pad * 1.2
		var off := (from + way * mid).length()
		if off > room: continue
		var half := sqrt((room * room - off * off) / len2) # only the part over the town
		var k0 := maxf(mid - half, 0.0)
		var k1 := minf(mid + half, 1.0)
		for i: int in _near(s, from + way * k0, from + way * k1):
			var o: Array = s.solids[i]
			if o[5] >= 0.0 or float(o[3]) < 20.0: continue # fallen, or a cottage
			var c := Vector2(o[0], o[1])
			var k := clampf((c - from).dot(way) / len2, 0.0, 1.0)
			var y := lerpf(p.y, q.y, k)
			if y < float(o[3]) and c.distance_to(from + way * k) < float(o[2]) * 0.85 * (1.0 - float(o[9]) * clampf(y / float(o[3]), 0.0, 1.0)): return true
	return false


## Is this place inside a building?
func inside(at: Vector3) -> bool:
	if metro: return metro.hides(at, at + Vector3(0, 0.5, 0))
	for s in sites:
		if s.node == null or s.solids.is_empty(): continue
		var l := s.node.basis.transposed() * (at - s.node.position)
		if s.wonder:
			if l.length() < 4000.0 and s.wonder.bump(l) != "": return true
			continue
		if l.y < 0.0 or Vector2(l.x, l.z).length() > s.pad * 1.3 or l.y > tallest(s): continue
		var here := Vector2(l.x, l.z)
		for i: int in _near(s, here, here):
			var o: Array = s.solids[i]
			if o[5] < 0.0 and l.y < float(o[3]) and here.distance_to(Vector2(o[0], o[1])) < float(o[2]) * 0.9 * (1.0 - float(o[9]) * clampf(l.y / float(o[3]), 0.0, 1.0)): return true
	return false


## A shot flies from a to b. Did it hit a building? People do not shoot down their own homes.
func struck(a: Vector3, b: Vector3, much: float, team: int) -> bool:
	if team == Unit.Team.LOCALS: return false
	if metro: return metro.struck(a, b, much, team)
	for s in sites:
		if s.node == null or s.solids.is_empty(): continue
		if s.ward != "" and (b - s.node.position).length_squared() < pow(Wards.field(s) + 300.0, 2.0):
			var back := s.node.basis.transposed()
			if Wards.stops(s, self, back * (a - s.node.position), back * (b - s.node.position)):
				if s.ward == "shield" and team == Unit.Team.YOU:
					if war.clock - _told_field > 25.0 or war.clock < _told_field:
						_told_field = war.clock
						say("The force field stops your shots.  Fly inside it", 5.0)
					war.fx.heard.append(["shield", b, 1.0])
				return true
		var room := s.pad * 1.2
		if (b - s.node.position).length_squared() > (room + 240.0) * (room + 240.0): continue
		var turn := s.node.basis.transposed()
		var p := turn * (a - s.node.position)
		var q := turn * (b - s.node.position)
		if s.wonder and s.wonder.shot(p, q, much, team): return true
		if s.city:
			var x := HighCity.on_bridge(s, p, q, 0.5)
			if not x.is_empty():
				x.hp -= much
				if x.hp <= 0.0:
					HighCity.drop(s, x, war)
					if team == Unit.Team.YOU: player.law.did(player, "bridge", Callable(), s)
				return true
			if HighCity.in_isle(s, q, 0.0): return true
			if team == Unit.Team.YOU and downtown and _lose_flyer(s, downtown.flyer_hit(s, p, q, 6.5)): return true
		if minf(p.y, q.y) > tallest(s): continue
		var from := Vector2(p.x, p.z)
		var way := Vector2(q.x, q.z) - from
		var len2 := maxf(way.length_squared(), 1e-4)
		for i: int in _near(s, from, from + way):
			var o: Array = s.solids[i]
			if o[5] >= 0.0: continue
			var c := Vector2(o[0], o[1])
			var k := clampf((c - from).dot(way) / len2, 0.0, 1.0)
			var y := lerpf(p.y, q.y, k)
			if y > float(o[3]) or y < -20.0: continue
			var wide := float(o[2]) * (1.0 - float(o[9]) * clampf(y / float(o[3]), 0.0, 1.0))
			if c.distance_squared_to(from + way * k) > wide * wide: continue
			o[4] -= much
			if o[4] <= 0.0: fell(s, i, team)
			return true
	return false


## A flying car is hit. False if there was none.
func _lose_flyer(s: Site, i: int) -> bool:
	if i < 0: return false
	s.lost[i] = war.clock
	s.sky_cars.set_instance_transform(i, Folk.NOWHERE)
	var at := s.node.transform * downtown.flyer(s, i)
	war.fx.boom("air", at, 0.7)
	war.fx.rubble(at, 0.6)
	player.law.did(player, "flyer", func() -> void: _find_flyer(s, i), s)
	return true


func _find_flyer(s: Site, i: int) -> void:
	s.lost.erase(i)
	s.sky_cars.set_instance_transform(i, Transform3D.IDENTITY)


func tallest(s: Site) -> float:
	if s.city: return 700.0
	var most := 0.0
	for o: Array in s.solids: most = maxf(most, o[3])
	return most


## A building starts to come down.
func fell(s: Site, i: int, team := Unit.Team.RAIDERS) -> void:
	var o: Array = s.solids[i]
	if o[5] >= 0.0 or o[6] == null: return
	o[5] = war.clock
	var mm: MultiMesh = o[6]
	mm.set_instance_transform(o[7], (o[8] as Transform3D).scaled_local(Vector3.ONE * 0.0001))
	var m := MeshInstance3D.new()
	m.mesh = mm.mesh
	m.set_instance_shader_parameter(&"own_id", float(o[7])) # it keeps its colour and its windows
	m.transform = o[8]
	s.node.add_child(m)
	if _heap == null: _heap = builder.heap()
	var h := MeshInstance3D.new()
	h.mesh = _heap
	var up := up_of(o)
	h.transform = Transform3D((o[8] as Transform3D).basis.orthonormalized() * Basis(Vector3.UP, i * 1.7).scaled(Vector3(o[2] * 1.25, minf(float(o[3]) * 0.28, o[2] * 0.9), o[2] * 1.25)), (o[8] as Transform3D).origin - up * 0.5)
	h.visible = false
	s.node.add_child(h)
	var lean := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * (0.55 if o[3] > 60.0 else 0.12)
	s.falling.append([o, m, lean, h, 0.0])
	var at := s.node.transform * ((o[8] as Transform3D).origin + up * float(o[3]) * 0.35)
	Greens.show(s, i, false)
	war.fx.boom("ground", at, clampf(float(o[2]) / 11.0, 0.9, 2.2))
	war.fx.rubble(at, clampf(float(o[2]) / 9.0, 0.8, 2.4))
	war.fx.heard.append(["collapse", at, 2.0])
	if team == Unit.Team.YOU and not _copying: player.law.did(player, "building", Callable(), s)
	if player.net: player.net.site_event("fell%d" % i, sites.find(s))


var _heap: ArrayMesh

func _step_falling(s: Site, dt: float) -> void:
	for x: Array in s.falling.duplicate():
		var o: Array = x[0]
		var stand: Transform3D = o[8]
		if o[5] > war.clock: # gone back to before it fell
			o[5] = -1.0
			o[4] = tough(o)
			(o[6] as MultiMesh).set_instance_transform(o[7], stand)
			Greens.show(s, s.solids.find(o), true)
			(x[1] as Node3D).queue_free()
			(x[3] as Node3D).queue_free()
			s.falling.erase(x)
			continue
		var k := clampf((war.clock - float(o[5])) / fall_time(o), 0.0, 1.0)
		var m: MeshInstance3D = x[1]
		m.visible = k < 1.0
		x[3].visible = k > 0.25
		if k >= 1.0: continue
		var drop := k * k * (float(o[3]) * 1.1 + 6.0)
		var lean: Vector3 = x[2]
		var shake := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * 0.35 * (1.0 - k)
		var turn := stand.basis.orthonormalized()
		var up := turn.y
		m.transform = Transform3D(Basis(turn * Vector3(lean.z, 0, -lean.x).normalized(), k * k * lean.length()) * stand.basis, stand.origin - up * drop + shake)
		x[4] -= dt
		if x[4] <= 0.0 and dt > 0.0: # dust rolls out along the ground, and floors burst on the way down
			x[4] = 0.32
			var r := float(o[2])
			war.fx.fireball(s.node.transform * (stand.origin + turn * Vector3(randf_range(-r, r) * 0.7, r * 0.3, randf_range(-r, r) * 0.7)), r * 1.25, 2, 1.5, 5.5, 2.5, RUBBLE_DUST)
			if k < 0.6 and randf() < 0.4: war.fx.boom("pop", s.node.transform * (stand.origin + up * (float(o[3]) - drop) * randf_range(0.3, 0.8)), r / 9.0)
			if k > 0.75: war.fx.blaze(s.node.transform * (stand.origin + up * r * 0.3), 26.0, clampf(r / 9.0, 0.8, 2.2))


## Did the ship fly into a building?
func _check_solids(s: Site) -> void:
	var f := player.flight
	if f.mode == Flight.Mode.WRECKED or s.solids.is_empty(): return
	var l := s.node.basis.transposed() * (war.me() - s.node.position)
	if s.city and f.mode == Flight.Mode.FLY and Vector2(l.x, l.z).length() < s.pad * 1.1:
		if not HighCity.on_bridge(s, l, l + Vector3(0, 0.01, 0), 2.5).is_empty():
			f.wreck("Hit a sky bridge")
			return
		if HighCity.in_isle(s, l, 2.0):
			f.wreck("Hit a floating garden")
			return
		if downtown and _lose_flyer(s, downtown.flyer_hit(s, l, l + Vector3(0, 0.01, 0), 6.0)): player.hurt(18.0, war.me() + f.vel.normalized() * 5.0)
	var bump := s.wonder.bump(l) if s.wonder else Wards.bumps(s, l, frame.radius)
	if bump != "":
		f.wreck(bump)
		return
	if l.y > tallest(s) or l.y < -20.0 or Vector2(l.x, l.z).length() > s.pad * 1.3: return
	var here := Vector2(l.x, l.z)
	for i: int in _near(s, here, here):
		var o: Array = s.solids[i]
		if o[5] >= 0.0: continue
		var narrow := 1.0 - float(o[9]) * clampf(l.y / float(o[3]), 0.0, 1.0)
		if l.y < float(o[3]) and Vector2(l.x - o[0], l.z - o[1]).length() < float(o[2]) * narrow + 2.5:
			if f.mode == Flight.Mode.LANDED and f.vel.length() < 12.0: f.vel = Vector3.ZERO # a bump while parking
			else: f.wreck("Hit a building")
			return


# ------------------------------------------------------------------ defenders and raids

## The great ones wait their turn: until a raid or battle is over, and what lives in the sea also until your story here is done.
func _waits(s: Site) -> bool:
	if s.kind in ["base", "port"]: return false
	var t := trouble("siege")
	return t in ["raid", "battle"] or s.kind == "beast" and (t == "story" or player.story != null and player.story.fresh())


func _wake(s: Site) -> void:
	s.state = "busy"
	var rank := sites.find(s)
	var put := func(kind: String, x: float, z: float, up: float, team: int) -> Unit:
		var mine := team == Unit.Team.LOCALS
		var u := war.add(kind, team, _spot(s, x, z, up), Vector3(randf() - 0.5, 0, randf() - 0.5), paint if mine else RAIDER, accent if mine else RAIDER_GLOW)
		u.site = s
		u.level = 1 + (rank if Routes.grade() == 1 else rank / 2 + Routes.grade() - 1)
		(s.guards if mine else s.raiders).append(u)
		return u
	match s.kind:
		"base":
			if s.form == "sunken":
				for i in 2: put.call("submarine", -260.0 + i * 520.0, 120.0, -s.height - 30.0, 1)
				for i in 2: put.call("gunboat", 0.0, -330.0 + i * 660.0, -s.height, 1)
				_tag(s)
				if war.locals_hostile: say("%s  is hostile.  It lies under the water" % s.title)
				if player.net: player.net.site_event("wake", rank)
				return
			if s.floats():
				for i in 2: put.call("launcher", -300.0 + i * 600.0, 110.0, 0.0, 1)
				put.call("artillery", -300.0, -90.0, 0.0, 1)
				for i in 3: put.call("fighter", 500.0 * (i - 1), 420.0, 160.0 + i * 60.0, 1)
			if s.form == "peak":
				for i in 2: put.call("siege", -302.0 + i * 604.0, 60.0 - i * 150.0, 0.0, 1)
			var out := 0.0 if s.city else maxf(s.lobes[0].w - Town.EDGE, 0.0) # at the ends of the streets
			if not s.floats(): for i in 2 + rank / 2: put.call("tank", -90.0 + i * 180.0, 380.0 + out, 0.0, 1)
			if not s.floats(): put.call("launcher", 75.0, -285.0 - out, 0.0, 1)
			if s.form == "" and rank >= 2: put.call("launcher", -75.0, 290.0 + out, 0.0, 1)
			if s.form == "": put.call("artillery", -80.0, -270.0 - out, 0.0, 1)
			if s.form in ["", "peak"] and (int(s.city) > 0 or rank >= 2 or Routes.grade() > 1): # helicopters over the roofs
				for i in 1 + int(int(s.city) > 0 and Routes.grade() > 2): put.call("copter", -160.0 + 320.0 * i, -180.0, 190.0 + 40.0 * i, 1)
			if not s.floats(): for i in 1 + mini(rank, 4) / 2: put.call("fighter", 400.0 * i, 300.0, (900.0 if s.form == "cave" else 520.0) + i * 60.0, 1)
		"port":
			for i in 2: put.call("gunboat", -350.0 + i * 700.0, 0.0, 0.0, 1)
			put.call("submarine", 0.0, 350.0, -20.0, 1)
			put.call("fighter", 0.0, 0.0, 450.0, 1)
		"capital":
			s.boss = Capital.new() if s.model == "ironclad" else Giant.new()
			if s.boss is Giant: (s.boss as Giant).kind = s.model
			add_child(s.boss)
			s.boss.transform = Transform3D(frame.basis() * _axes(s), place(s))
			s.boss.setup(self, s)
			war.bigs.append(s.boss)
			say("%s.  %s" % [s.title, s.boss.intro()], 11.0)
		"beast":
			s.boss = Leviathan.new()
			add_child(s.boss)
			s.boss.transform = Transform3D(frame.basis() * _axes(s), place(s))
			s.boss.setup(self, s)
			war.beast = s.boss
			say("Something huge is moving in the water.  Burst its glowing sacs", 9.0)
		"warden":
			s.boss = Warden.new()
			add_child(s.boss)
			s.boss.transform = Transform3D(frame.basis() * _axes(s), place(s))
			s.boss.setup(self, s)
			war.warden = s.boss
			say("The Warden wakes.  Break the six seals on its rings", 10.0)
		"sky":
			put.call("heavy", 0.0, 0.0, 1500.0, 1)
			for i in 3: put.call("fighter", -300.0 + i * 300.0, 250.0, 1450.0 + i * 50.0, 1)
	if s.boss: # as you left it
		s.limbs = war.units.filter(func(u: Unit) -> bool: return u.site == s and u.spec.move == "fixed")
		s.scar_was = Galaxy.scar_of(s.title)
		if Galaxy.reopen(s.title, s.limbs, war.clock): say("%s.   It still has the wounds you gave it" % s.title, 8.0)
	if war.locals_hostile and s.boss == null: say("%s  is hostile" % s.title)
	_tag(s)
	if player.net: player.net.site_event("wake", rank)


## The same units get the same numbers in both players' games.
func _tag(s: Site) -> void:
	var base := sites.find(s) * 100
	for i in s.guards.size(): s.guards[i].tag = base + i
	for i in s.raiders.size(): s.raiders[i].tag = base + 50 + i


const MOST_WAVES := 4
const BURN := 80.0 # seconds under attack before a town begins to suffer
const BREATH := 18.0 # seconds between waves
static var CALM := 40.0 # seconds near a town before anyone attacks it
static var ARRIVE := 75.0 # and nobody comes this soon after you reach a world
static var REST := 75.0
static var GAP := 90.0 # seconds of peace after any trouble before the next may begin
var peace := 1e9 # seconds since the last trouble ended


## What you have on your hands right now, or "" for nothing. Only ever one thing at a time: whatever wants to begin
## asks here first. `but`: leave this one out.
func trouble(but := "") -> String:
	var p := player
	if but != "police" and p.law.wanted: return "police"
	if but != "raid" and raid() != null: return "raid"
	if but != "battle" and p.front and p.front.fighting(): return "battle"
	if but != "rival" and p.rival and p.rival.here(): return "rival"
	if but != "thief" and p.thieves and p.thieves.here(): return "thief"
	if but != "hunters" and p.hunters and p.hunters.here(): return "hunters"
	if but != "gold" and p.surprises and is_instance_valid(p.surprises.gold): return "gold"
	if but != "story" and p.story and p.story.busy(): return "story"
	if but != "story" and p.missions and p.missions.busy(): return "story"
	if but != "orbit" and p.orbit and p.orbit.fighting(): return "orbit"
	if but != "siege":
		var robbing: bool = p.jobs != null and p.jobs.heist != null
		for s in sites:
			if s.state != "busy" or (place(s) - war.me()).length() > reach: continue
			if s.boss and not s.boss.dead or war.locals_hostile and not robbing and _left(s.guards) > 0: return "siege"
	return ""


## May something come looking for you now? Not during anything else, not during a job, and not right after.
func calm_enough() -> bool:
	if player.story and player.story.fresh() or sites.any(func(s: Site) -> bool: return s.kind == "capital" and not s.state in ["won", "friend"] and place(s).length() < 15000.0): return false # that great ship is enough
	if player.time < ARRIVE and player.story and Story.star() == Galaxy.here: return false # somebody here is about to talk to you
	if player.missions and not Missions.current().is_empty() and Missions.star() == Galaxy.here: return false # you are working
	return peace >= GAP and trouble() == "" and (player.jobs == null or player.jobs.job.is_empty())


## A battle has begun: raids you flew away from do not wait for you as well.
func hush() -> void:
	for s in sites: if s.state == "busy" and s.wave > 0 and s.boss == null: _stand_down(s)


## Beating a wave pays, once: going back in time does not pay twice.
func _pay_wave(s: Site, n: int) -> void:
	if s.paid >= n or _copying: return
	s.paid = n
	player.earn(wave_pay(n, waves(s)) * (1 + Routes.grade()) / 2 * Powers.double(), "Wave %d beaten" % n if waves(s) > 1 else "Swarm beaten")


## A raid is worth about the same whether it comes all at once or bit by bit.
static func wave_pay(n: int, of: int) -> int:
	return 80 if of == 1 else (10 + 20 * n if of == 2 else 10 + 10 * n)


var _copying := false

func _crippled(kind: String) -> bool: # have you destroyed all the raiders' outposts of this kind?
	return player.outposts != null and player.outposts.lost(kind)


## How many waves come to this place: one great swarm, or up to four that grow. Always the same for the same town.
func waves(s: Site) -> int:
	if s.waves == 0: s.waves = 1 + posmod(hash("raid %s %d" % [s.title, world_seed]), MOST_WAVES)
	return s.waves


## How many raiders come in this wave.
func raid_size(s: Site, n: int) -> int:
	var rank := sites.find(s)
	var grade := Routes.grade()
	var many := clampi(6 + rank / 2 + grade, 7, 12) if waves(s) == 1 else mini(2 + rank / 2 + grade / 3, 2 + grade) + n - 1 + int(waves(s) == 2)
	if s.form == "sunken": many = mini(many, 8)
	return maxi(many - int(_crippled("depot")), 1)


## How many of them come over land or by sea. A town in the sea is attacked by boats, one under it by nothing else.
func raid_low(s: Site, n: int, many: int) -> int:
	if s.form == "sunken": return many
	if s.form == "turtle" or s.kind == "port": return maxi(many / 2, 1)
	if s.kind != "base" or s.form != "": return 0 # nothing drives up to a cloud, a peak or a cave
	var last := n == waves(s)
	if not last and posmod(hash("low %s %d" % [s.title, n]), 2) == 0: return 0
	return maxi(many * 2 / 5, 1)


## The next wave of a raid. Each comes from another side and is bigger than the one before, and the later ones bring heavies.
func _raid(s: Site) -> void:
	var rank := sites.find(s)
	var all := waves(s)
	s.wave += 1
	s.next_wave = BREATH * (1.6 if _crippled("dish") else 1.0)
	if s.wave > 1: _pay_wave(s, s.wave - 1)
	var many := raid_size(s, s.wave)
	var low := raid_low(s, s.wave, many)
	var heavies := 0 if _crippled("relay") else (s.wave - 1 if rank > 0 else int(s.wave == all and all > 1))
	if all == 1 and rank > 0 and not _crippled("relay"): heavies = 1 + Routes.grade() / 3
	heavies = mini(heavies, many - low)
	var from := Vector3(0, 0, -3000).rotated(Vector3.UP, (s.wave - 1) * 2.1)
	var across := from.cross(Vector3.UP).normalized()
	var by_sea := s.form in ["sunken", "turtle"] or s.kind == "port"
	var hang := 0 # helicopters come with the later waves
	if s.form in ["", "peak", "turtle"] and (s.wave > 1 or all == 1 and rank > 1): hang = mini(1 + Routes.grade() / 3, many - low - heavies)
	var lifts := s.kind == "base" and s.form == "" and low > 0 and s.wave == all and (all > 1 or rank > 1) # and with the last, one that brings more tanks
	for i in many:
		var p := from + across * (i - (many - 1) * 0.5) * minf(350.0, 2100.0 / many)
		var kind := "heavy" if i >= many - heavies else "fighter"
		var up := 750.0 + i * 70.0
		var post := Vector2.INF
		if i < low and by_sea:
			kind = "gunboat" if i % 2 or (i == 0 and s.form != "sunken") else "submarine"
			p *= 0.45
			up = -s.height - (0.0 if kind == "gunboat" else 25.0)
		elif i < low: # tanks drive up to the end of the streets
			kind = "tank" if i > 0 or not lifts else "lifter"
			if kind == "tank" and Routes.grade() > 1 and i % 2 == 0: kind = "ogre" if Routes.grade() > 2 and i == 0 and s.wave == all else "stalker"
			var out := 0.0 if s.city else maxf(s.lobes[0].w - Town.EDGE, 0.0)
			var end := -1.0 if s.wave % 2 else 1.0
			post = Vector2((i - (low - 1) * 0.5) * 75.0, end * (430.0 + out))
			p = Vector3(post.x * 1.6, 0, end * (1150.0 + out))
			up = 0.0
			if kind == "lifter":
				p = Vector3(post.x * 1.6, 0, end * (3000.0 + out))
				up = 220.0
		elif i < low + hang:
			kind = "copter"
			p *= 0.8
			up = 160.0 + i * 30.0
		elif s.floats(): up = 60.0 + i * 70.0
		elif s.form == "cave": up += 200.0
		var u := war.add(kind, Unit.Team.RAIDERS, _spot(s, p.x, p.z, up), Vector3(0, 0, 1), RAIDER, RAIDER_GLOW)
		if all > 1: war.toughen(u, (s.wave - 1) * 0.5)
		if kind == "lifter":
			u.home = _spot(s, post.x, post.y, 0.0)
			u.cargo = 1 + int(Routes.grade() > 1)
		if kind in ["tank", "stalker", "ogre"]:
			u.home = _spot(s, post.x, post.y, 0.0)
			u.spec = u.spec.duplicate()
			u.spec.drive = 17.0 if kind == "tank" else 12.0
		u.site = s
		u.wave = s.wave
		u.tag = rank * 100 + 50 + (s.wave - 1) * 10 + i
		s.raiders.append(u)
	var with := "" if low == 0 or s.form == "sunken" else ("  with boats" if by_sea else "  with tanks")
	if s.raiders.any(func(u: Unit) -> bool: return u.wave == s.wave and u.spec.has("legs")): with = "  with walking machines"
	if s.wave == 1: Hunters.help(self, s)
	if s.wave == 1: say(("A whole swarm is attacking  %s%s.  Help them" if all == 1 else "Raiders are attacking  %s%s.  Help them") % [s.title, with], 8.0)
	else: say(("The last wave is here" if s.wave == all else "Wave %d of %d" % [s.wave, all]) + with, 5.0)
	if player.net: player.net.site_event("raid", rank)


## A tank that finds itself in the sea starts at the edge of town instead. If that is under water too, it never came.
func _dry(s: Site) -> void:
	for u: Variant in s.raiders.duplicate():
		if not is_instance_valid(u) or not u.alive or u.spec.move != "land" or is_nan(u.ground) or u.ground > 0.5: continue
		if u.at == u.home:
			s.raiders.erase(u)
			war.drop(u)
		else:
			u.at = u.home.duplicate()
			u.pos = frame.to_world(u.at[0], u.at[1], u.at[2])
			u.ground = NAN


## Nothing stands or drives in a moat: whoever would, keeps to the nearer bank.
func keep_dry(u: Unit) -> void:
	for s in sites:
		if s.ward != "moat" or s.node == null: continue
		if u.pos.distance_squared_to(s.node.position) > pow(Wards.edge(s) + 200.0, 2.0): continue
		var q := s.node.transform.affine_inverse() * u.pos
		var p := Vector2(q.x, q.z)
		var off := Wards.out(s, p)
		if off < -6.0 or off > Wards.WET + 7.0 or Wards.gap(s, p.x, p.y): continue
		var to := Wards.WET + 8.0 if off > Wards.WET * 0.5 else -7.0
		p *= (p.length() + to - off) / maxf(p.length(), 1.0)
		var at := s.node.transform * Vector3(p.x, q.y, p.y)
		var d := frame.dir_to_planet((at + Vector3(0, frame.radius, 0)).normalized())
		var r := sqrt(float(u.at[0]) * float(u.at[0]) + float(u.at[1]) * float(u.at[1]) + float(u.at[2]) * float(u.at[2]))
		u.at = [float(d.x) * r, float(d.y) * r, float(d.z) * r]
		u.pos = at
		return


# ------------------------------------------------------------------ with a friend

func _friend_far(p: Vector3) -> float: # how far your friend is from a place
	if player.net == null or not player.net.linked() or not is_instance_valid(player.net.friend) or not player.net.friend.alive: return 1e9
	return player.net.friend.pos.distance_to(p)


func _landed(s: Site, far: float, p: Vector3) -> bool:
	if s.form == "sunken": return docked == s
	if player.flight.mode == Flight.Mode.LANDED and far < s.pad * 1.25 and player.flight.vel.length() < 12.0: return true
	return _friend_far(p) < s.pad * 1.25 and player.net.friend.copy_mode == Flight.Mode.LANDED and player.net.friend.vel.length() < 12.0


func no_wing() -> void: # wingmen stay home when a friend flies with you
	for u in wing:
		if is_instance_valid(u) and u in war.units: war.drop(u)
	wing = [null, null, null, null, null, null]


func new_wing() -> void: # somebody else takes a place: all of them take off again
	no_wing()
	_wing_wait = [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]


## The friend has gone: what was copied from their game goes too, and yours takes over.
func alone_again() -> void:
	for s in sites:
		if s.state in ["won", "friend"]: continue
		_stand_down(s)


func _stand_down(s: Site) -> void:
	if s.boss and not s.boss.dead and not s.limbs.is_empty(): Galaxy.scar(s.title, s.limbs)
	s.limbs.clear()
	for u: Variant in s.guards + s.raiders:
		if is_instance_valid(u) and u in war.units: war.drop(u)
	s.guards.clear()
	s.raiders.clear()
	s.calm = 0.0
	s.under = 0.0
	s.wave = 0
	_no_boss(s)
	s.state = "new"


func copy_sites(list: Array, hostile: bool) -> void:
	war.locals_hostile = hostile
	for s in sites: _stand_down(s)
	for i in mini(list.size(), sites.size()):
		var s := sites[i]
		var x: Array = list[i]
		if s.kind != x[0] or s.title != x[1] or absf(s.height - x[3]) > 0.5: push_warning("world differs at %s" % s.title)
		s.kind = x[0]
		s.title = x[1]
		s.dir = (x[2] as Array).duplicate()
		s.height = x[3]
		if x[6]: _wake(s)
		if s.boss == null:
			_copying = true
			for w in int(x[5]): _raid(s)
			_copying = false
			s.paid = int(x[5]) - 1
		s.state = x[4]
		for u: Unit in (s.guards + s.raiders).filter(func(x: Variant) -> bool: return is_instance_valid(x)):
			if not u.tag in x[7]: # already beaten before you came
				u.alive = false
				u.visible = false
				u.died = war.clock


func copy_event(what: String, i: int) -> void:
	if i < 0 or i >= sites.size(): return
	var s := sites[i]
	if what.begins_with("fell"):
		var n := int(what.substr(4))
		if s.node and n < s.solids.size(): fell(s, n)
		return
	match what:
		"wake":
			if s.guards.is_empty() and s.boss == null: _wake(s)
		"raid":
			if s.wave < waves(s): _raid(s)
		"sleep": _stand_down(s)
		"won", "friend":
			s.state = what
			site_won.emit(s, what == "friend")
		_: s.state = what


## Going back to before a place woke up, or before its raid: it has all still to happen.
func _on_unmade(u: Unit) -> void:
	var s := u.site as Site
	if s == null or s.state in ["won", "friend"]: return
	s.guards.erase(u)
	s.raiders.erase(u)
	if u.cargo < 0: return # it came out of a transport, which will bring it again
	if s.boss or u.team == Unit.Team.LOCALS:
		if s.boss: Galaxy.set_scar(s.title, s.scar_was)
		s.limbs.clear()
		s.state = "new"
		s.wave = 0
		_no_boss(s)
	else:
		s.wave = mini(s.wave, u.wave - 1)
		s.next_wave = BREATH
		if s.state == "clear": s.state = "busy"


# ------------------------------------------------------------------ wingmen

const UP := 1e6 # flying
const NO_RETURN := 62.0 # after this you can no longer go back in time to save them
const PLANE := [95.0, 150.0, 220.0] # what each of the three levels can take
const FIELD := [0.0, 40.0, 110.0]
const FLARES := [1, 3, 6]

var wing: Array[Unit] = [null, null, null, null, null, null]
var _wing_wait := [1.0, 1.0, 1.0, 1.0, 1.0, 1.0]


## Takes those who went down off the list for good.
func bury_wing(all := false) -> void:
	for i in range(mini(Galaxy.wing.size(), wing.size()) - 1, -1, -1):
		var x: Dictionary = Galaxy.wing[i]
		if not x.has("lost") or not all and war.clock - float(x.lost) < NO_RETURN: continue
		Galaxy.wing.remove_at(i)
		wing.remove_at(i)
		wing.append(null)
		_wing_wait.remove_at(i)
		_wing_wait.append(1.0)
		for j in wing.size(): if is_instance_valid(wing[j]): wing[j].phase_slot = j


## Hired pilots fly as long as their plane does. It mends itself, but whoever is shot down stays down, unless you go back in time.
func _step_wing(dt: float) -> void:
	if player.net and player.net.linked(): return
	var f := player.flight
	bury_wing()
	for i in mini(Galaxy.wing.size(), wing.size()):
		var u := wing[i]
		var x: Dictionary = Galaxy.wing[i]
		if is_instance_valid(u) and u in war.units and u.alive and u.falling < 0.0:
			_wing_wait[i] = UP
			x.erase("lost")
			u.hp = minf(u.hp + dt * float(u.spec.hp) / (70.0 if u.hunting else 22.0), u.spec.hp)
			if u.hp < float(u.spec.hp) * 0.3 and not u.rest:
				u.rest = true
				say("%s is badly hit, and breaks off to mend" % x.name, 4.0)
			elif u.hp > float(u.spec.hp) * 0.75: u.rest = false
			if u.bubble:
				u.lit = maxf(u.lit - dt * 2.4, 0.0)
				u.bubble.visible = u.lit > 0.0
				(u.bubble.material_override as ShaderMaterial).set_shader_parameter(&"hit", u.lit)
				if u.lit <= 0.0: u.field = minf(u.field + dt * u.field_most / 14.0, u.field_most)
			continue
		if x.has("lost"):
			if war.clock >= float(x.lost) - 0.01: continue
			x.erase("lost") # gone back in time
			_wing_wait[i] = 1.0
		elif is_instance_valid(u) and u in war.units and _wing_wait[i] == UP:
			x.lost = war.clock
			say("%s is down, and will not come back" % x.name, 7.0)
			Galaxy.save()
			continue
		elif _wing_wait[i] == UP: _wing_wait[i] = 1.0
		_wing_wait[i] -= dt
		if _wing_wait[i] > 0.0 or f.mode != Flight.Mode.FLY or player.rewinding > 0.0 or f.altitude < maxf(f.ground, 0.0) + 60.0: continue
		var p := war.me() - f.vel.normalized() * 420.0 + Vector3(-150.0 + i * 60.0, 50.0, 0)
		var d := frame.dir_to_planet(p + Vector3(0, frame.radius, 0))
		var n := war.add("copter" if Galaxy.role(i) == "copter" else "fighter", Unit.Team.YOU, [float(d.x), float(d.y), float(d.z)], f.vel, Color(0.30, 0.33, 0.38), Color(0.1, 0.75, 1.0))
		n._pv = frame.basis().transposed() * f.vel
		n.title = x.name
		n.phase_slot = i
		n.role = Galaxy.role(i)
		n.wait_missile = 1.5 # loaded when they come
		n.skill = Galaxy.skill(i)
		n.level = Galaxy.rank(i) + n.skill * 2
		n.spec = n.spec.duplicate()
		n.spec.hp = (float(PLANE[n.skill]) + 14.0 * Galaxy.rank(i)) * (1.5 if n.role in ["bomber", "copter"] else 1.0)
		if n.role == "copter": n.spec.fast = 190.0 # it has to keep up with you
		n.adorn(n.skill, Color(0.1, 0.75, 1.0))
		n.field_most = FIELD[n.skill]
		n.field = n.field_most
		n.flares_most = FLARES[n.skill]
		n.flares = n.flares_most
		n.hp = n.spec.hp
		wing[i] = n
		_wing_wait[i] = UP


func _on_killed(u: Unit, by_you: bool) -> void:
	if not by_you or not war.by_wing: return
	var who := -1 # whoever was after it, or else the nearest
	var best := 1e9
	for i in mini(Galaxy.wing.size(), wing.size()):
		var w := wing[i]
		if not (is_instance_valid(w) and w in war.units and w.alive): continue
		var d := w.pos.distance_to(u.pos) - (1e6 if w.target == u else 0.0)
		if d < best:
			best = d
			who = i
	if who < 0: return
	var before := Galaxy.rank(who)
	Galaxy.wing[who].kills = int(Galaxy.wing[who].kills) + 1
	wing[who].level = Galaxy.rank(who) + wing[who].skill * 2
	if Galaxy.rank(who) > before: say("%s is now rank %d" % [wing[who].title, Galaxy.rank(who) + 1])
	else: say("%s got one" % wing[who].title, 3.0)
	Galaxy.save()


static func ending(s: Site, friendly: bool) -> String:
	return {"capital": "is destroyed", "beast": "is dead", "warden": "is quiet at last"}.get(s.kind, "is your friend" if friendly else "is yours")


func _no_boss(s: Site) -> void:
	if s.boss == null: return
	if s.boss is Capital: war.bigs.erase(s.boss)
	if war.beast == s.boss: war.beast = null
	if war.warden == s.boss: war.warden = null
	s.boss.queue_free()
	s.boss = null


func _on_locals_hit() -> void:
	if war.locals_hostile: return
	_hits += 1
	if _hits == 3: say("Careful: those are not your enemies yet")
	if _hits >= 9:
		war.locals_hostile = true
		say("You attacked them.  This world is now against you", 8.0)


func update(real: float) -> void:
	said_for = maxf(said_for - real, 0.0)
	var dt := 0.0 if player.parked else real # no raids and no battles while you are in a shop
	peace = 0.0 if trouble() != "" else peace + dt
	if player.jobs and not player.jobs.job.is_empty() or player.missions and not Missions.current().is_empty() and Missions.star() == Galaxy.here: peace = minf(peace, -REST) # and they leave you alone for a while after a job, too
	_step_wing(dt)
	var sun_up := player.sun_height
	if metro:
		metro.step(smoothstep(0.30, 0.0, sun_up))
		if player.flight.mode != Flight.Mode.WRECKED: metro.bump(player.flight, war.me())
		if not metro.town.falling.is_empty(): _step_falling(metro.town, dt)
	builder.material.set_shader_parameter(&"night", smoothstep(0.16, -0.06, sun_up))
	if downtown: downtown.update(real, smoothstep(0.30, 0.0, sun_up))
	culture.mat.set_shader_parameter(&"night", smoothstep(0.16, -0.06, sun_up))
	for m in Culture.golds: m.set_shader_parameter(&"night", smoothstep(0.16, -0.06, sun_up))
	var b := frame.basis()
	docked = null
	player.law.sunken = false
	for s in sites:
		var p := place(s)
		if s.form == "sunken": _dock(s, p, real)
		var far := (p - war.me()).length()
		if far < NEAR * 1.5 and s.node == null: _build(s)
		if s.node:
			s.node.visible = far < 30000.0
			s.node.transform = Transform3D(b * _axes(s), p)
		if far < s.pad + (900.0 if s.wonder else 600.0): _check_solids(s)
		if not s.falling.is_empty(): _step_falling(s, dt)
		if s.wonder and far < 9000.0: s.wonder.step(real)
		if s.dome: Wards.update(s, self, dt)
		if s.city and s.node: HighCity.update(s, war, dt)
		for i: int in s.lost.keys(): if war.clock - float(s.lost[i]) > 45.0: _find_flyer(s, i)
		if s.boss:
			if s.boss is Capital: s.boss.locate()
			else: s.boss.transform = Transform3D(b * _axes(s), p)
			if dt > 0.0: s.boss.step(dt)
			s.scar_in -= dt
			if s.scar_in <= 0.0 and not s.boss.dead and not s.limbs.is_empty():
				s.scar_in = 2.0
				Galaxy.scar(s.title, s.limbs)
		if far < s.pad * 1.25 and mends(s) and (docked == s or player.flight.mode == Flight.Mode.LANDED and s.form != "sunken") and player.flight.vel.length() < 12.0: player.repair(real * 5.0) # nothing left to 100 takes 20 seconds
		if s.state == "won" or s.state == "friend": continue
		if player.net and player.net.guest(): continue # the host runs the fights
		var alone := far
		far = minf(far, _friend_far(p))
		if s.state == "new" and far < reach and not _waits(s): _wake(s)
		if s.state == "new": continue
		if s.state == "busy" and far > reach * 1.8: # left behind: they stand down until you return
			_stand_down(s)
			if player.net: player.net.site_event("sleep", sites.find(s))
			continue
		if s.wave > 0: _dry(s)
		var guards := _left(s.guards)
		var raiders := _left(s.raiders)
		if not war.locals_hostile and s.boss == null and s.wave < waves(s) and s != quiet:
			if s.wave == 0:
				if far < minf(3500.0, reach * 0.6):
					s.calm += dt
					if s.calm > CALM * (2.0 if _crippled("dish") else 1.0) and player.time > ARRIVE and calm_enough(): _raid(s)
			elif raiders == 0:
				s.next_wave -= dt
				if s.next_wave <= 0.0: _raid(s)
			raiders = _left(s.raiders)
			if s.wave > 0 and raiders > 0 and s.node and player.fires and not s.solids.is_empty(): # the longer it takes, the more of the town burns
				var had := s.under
				s.under += dt
				if had < BURN and s.under >= BURN: say("%s is taking hits.   Hurry, or it will burn" % s.title, 5.0)
				for i in 3: if had < BURN * (1.5 + i * 0.5) and s.under >= BURN * (1.5 + i * 0.5): player.fires.light(s, randi() % s.solids.size())
		var beaten := guards == 0 if war.locals_hostile else (s.wave >= waves(s) and raiders == 0)
		if s.boss: beaten = s.boss.dead
		if beaten and s.state == "busy":
			s.state = "clear"
			if s.wave > 0:
				_pay_wave(s, s.wave)
				if player.fires and s.under > 0.0: player.fires.call_out.call_deferred(s)
				s.under = 0.0
			if s.kind == "base": say("%s  is open.  %s to take it" % [s.title, "Dive, and stop over the great dome" if s.form == "sunken" else "Land there"] if war.locals_hostile else ("The raid is over.  Dive to  %s,  and stop over the great dome" if s.form == "sunken" else "The raid is over.  Land at  %s  to make friends") % s.title, 9.0)
		elif not beaten and s.state == "clear": s.state = "busy" # after going back in time
		if s.state == "clear" and (s.kind != "base" or _landed(s, alone, p)):
			var friendly := not war.locals_hostile
			s.state = "friend" if friendly else "won"
			if s.boss: Galaxy.heal(s.title) # the next one that comes here is another ship
			say("%s  %s" % [s.title, ending(s, friendly)], 8.0)
			if player.net: player.net.site_event(s.state, sites.find(s))
			site_won.emit(s, friendly)


func _left(list: Array[Unit]) -> int:
	var n := 0
	for u in list:
		if is_instance_valid(u) and u.alive and u.falling < 0.0: n += 1
	return n


## Would this place repair your ship?
func mends(s: Site) -> bool:
	return s.kind == "base" and (not war.locals_hostile or s.state in ["won", "friend"])


## The nearest town that would, or null.
func nearest_help() -> Site:
	var best := 1e12
	var pick: Site = null
	for s in sites:
		var d := (place(s) - war.me()).length()
		if mends(s) and d < best:
			best = d
			pick = s
	return pick


## The raid going on near you, or null.
func raid() -> Site:
	if war.locals_hostile: return null
	for s in sites:
		if s.state == "busy" and s.wave > 0 and (place(s) - war.me()).length() < reach: return s
	return null


## The nearest place still to be won, for the marker on screen.
func goal() -> Site:
	var best := 1e12
	var pick: Site = null
	for s in sites:
		if s.state in ["won", "friend"]: continue
		var d := (place(s) - war.me()).length() * (0.05 if visited and s.kind == "capital" else 1.0) * (0.4 if s.state == "clear" else (0.7 if s.state == "busy" else 1.0))
		if d < best:
			best = d
			pick = s
	return pick
