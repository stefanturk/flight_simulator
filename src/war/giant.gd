class_name Giant
extends Capital
## Nine more kinds of great ship, next to the one in capital.gd. Each is a list of parts in stages: a stage cannot be hurt
## until the one before it is broken. What happens then depends on the kind: it falls, splits, surfaces, or has to be boarded.
## Everything follows from the parts and the war clock, so going back in time just works.

# speed along an oval of this size, height over its place, hull and glow, what it launches and how many, seconds between two rays
const ALL := {
	"ironclad": {"name": "Ironclad", "intro": "Break its four shield generators", "where": "air"},
	"brood": {"name": "Matriarch", "where": "air", "speed": 17.0, "ring": 1500.0, "up": 250.0, "hull": Color(0.20, 0.215, 0.20), "glow": Color(0.55, 1.0, 0.25), "nest": 5, "fuse": 7.0,
		"intro": "It launches fighters without end.  Break its two shield generators", "say": ["The shield is down.  Break the three hangars in its belly", "Nothing more comes out.  Now the four engines at the back"]},
	"wing": {"name": "Stormwing", "where": "air", "speed": 66.0, "ring": 2100.0, "up": 100.0, "hull": Color(0.27, 0.28, 0.33), "glow": Color(0.35, 0.65, 1.0), "fuse": 5.0,
		"intro": "It is fast.  Shoot off its wings:  two joints hold each of them"},
	"lance": {"name": "Long Lance", "where": "air", "speed": 9.0, "ring": 900.0, "up": 200.0, "hull": Color(0.24, 0.19, 0.19), "glow": Color(1.0, 0.25, 0.12), "ray": 9.0, "fuse": 7.0,
		"intro": "Its ray burns whatever it points at.  When the thin line finds you, turn away.  Break its three generators", "say": ["Now its eye, at the front.  It only opens to fire"]},
	"twin": {"name": "Gemini", "where": "air", "speed": 12.0, "ring": 1100.0, "up": 150.0, "hull": Color(0.25, 0.235, 0.20), "glow": Color(1.0, 0.72, 0.2), "fuse": 5.0,
		"intro": "Two ships in one.  Break the three clamps between them", "say": ["They have come apart.  Each half has its own heart"]},
	"anvil": {"name": "Anvil", "where": "air", "speed": 0.0, "ring": 0.0, "up": 0.0, "hull": Color(0.22, 0.225, 0.24), "glow": Color(1.0, 0.5, 0.15), "nest": 3, "fuse": 26.0,
		"intro": "A flying fortress.  Break everything that shoots on it:  eight guns", "say": ["Its guns are silent.  Land on the deck"]},
	"sun": {"name": "Black Sun", "where": "air", "speed": 0.0, "ring": 0.0, "up": 500.0, "hull": Color(0.15, 0.15, 0.165), "glow": Color(0.75, 0.3, 1.0), "ray": 12.0, "nest": 3, "fuse": 12.0,
		"intro": "Break the five generators on its shell, and its gates open", "say": ["The gates are open.  Fly in, and drop a bomb into the glowing well in the floor"]},
	"tide": {"name": "Tidewall", "where": "sea", "speed": 10.0, "ring": 420.0, "up": 0.0, "hull": Color(0.23, 0.26, 0.28), "glow": Color(0.2, 0.9, 0.8), "nest": 5, "boats": true, "fuse": 7.0,
		"intro": "A carrier as long as a town.  Planes and boats keep coming until you break its two lifts", "say": ["Nothing more comes out.  Now the three reactors along its sides"]},
	"abyss": {"name": "Drowner", "where": "deep", "speed": 9.0, "ring": 380.0, "up": 0.0, "hull": Color(0.12, 0.16, 0.18), "glow": Color(0.15, 0.75, 1.0), "nest": 2, "subs": true, "fuse": 7.0,
		"intro": "It is down there.  Dive, and burst its four tanks with torpedoes", "say": ["Its tanks are gone, so it has to come up.  Break its reactor"]},
	"strider": {"name": "Colossus", "where": "land", "speed": 7.0, "ring": 260.0, "up": 0.0, "hull": Color(0.26, 0.24, 0.21), "glow": Color(1.0, 0.4, 0.1), "ray": 11.0, "fuse": 6.0,
		"intro": "It walks.  Break its four knees", "say": ["It is down.  Its heart lies open, on its back"]},
}
const EASY := ["ironclad", "brood", "wing", "anvil", "tide"] # what you can meet near Earth
const SHELL := 620.0 # the Black Sun
const SHAFT := 66.0
const WELL := Vector3(0, -58, 130)
const DECK := Vector3(118, 60, 470) # half the Anvil's landing deck, and how high it lies
const LEG := 210.0 # how high the Colossus stands
const AIM := 2.6 # seconds the thin line follows you, and the ray that comes after
const RAY := 1.5
const RAY_FAR := 4200.0

static var forced := "" # for tests and pictures

var kind := "brood"
var team := Unit.Team.RAIDERS
var spec := {}
var body := Orbital.new()
var parts: Array = [] # [kind, piece, place in it, stage]: -1 can always be hurt
var units: Array[Unit] = []
var stage := 0
var stages := 0
var quiet := false # it does not fight you: a battle you have not joined
var leaving := -1.0
var boarded := -1.0
var _died: Array[float] = []
var _brood: Array[Unit] = []
var _next := 4.0
var _told := 0
var _on_deck := 0.0
var _beam: MeshInstance3D
var _ray_to := Vector3.ZERO
var _sting := 0.0
var _dead_at := 0.0
var _eye: Orbital.Piece
var _gate: Array[MeshInstance3D] = []


## Which kind lies over this world, for somebody who meets it at this grade.
static func pick(seed_: int, grade: int) -> String:
	if forced != "": return forced
	var list: Array = EASY if grade < 3 else ALL.keys()
	return String(list[posmod(hash("giant %d" % seed_), list.size())])


static func flies(what: String) -> bool:
	return String(ALL[what].where) == "air"


func intro() -> String:
	return String(spec.intro)


func setup(c: Campaign, s: Campaign.Site) -> void:
	campaign = c
	site = s
	war = c.war
	spec = ALL[kind]
	body.mats = Orbit._paints(spec.hull, spec.glow)
	call("_make_" + kind)
	for x in body.pieces:
		if not x.tools.is_empty(): body.finish(x)
		x.node.transform = x.home
		add_child(x.node)
	_blast_ring()
	if spec.has("ray"):
		_beam = Ancient.beam(1.0, 1.0, spec.glow, 1.0)
		_beam.visible = false
		_beam.top_level = true
		add_child(_beam)
	locate()
	for q: Array in parts:
		stages = maxi(stages, int(q[3]) + 1)
		var tone: Color = spec.glow
		var u := war.add(q[0], team, c._spot(s, 0, 0, 0), Vector3.FORWARD, (spec.hull as Color).darkened(0.3), tone)
		u.site = s if team == Unit.Team.RAIDERS else null
		u.level = 3
		units.append(u)
		_died.append(-1.0)
		s.raiders.append(u)
		if q[0] == "generator": gens.append(u)
	_next = war.clock + 5.0
	_rules()
	_mount()


func _blast_ring() -> void: # the same ring of light as the other ship's
	var ring := Gradient.new()
	ring.offsets = PackedFloat32Array([0.0, 0.70, 0.90, 0.96, 1.0])
	ring.colors = PackedColorArray([Color.BLACK, Color.BLACK, Color(0.35, 0.35, 0.35), Color.WHITE, Color.BLACK])
	var tex := GradientTexture2D.new()
	tex.gradient = ring
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	_ring_mat.albedo_texture = tex
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var sheet := PlaneMesh.new()
	sheet.size = Vector2.ONE
	sheet.material = _ring_mat
	_ring_node.mesh = sheet
	_ring_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring_node.visible = false
	add_child(_ring_node)


# ------------------------------------------------------------------ where it is

func up(i: int) -> bool:
	return i >= units.size() or is_instance_valid(units[i]) and units[i].alive


## Seconds since the last of these parts broke, or -1 while one still holds.
func since(which: Array) -> float:
	var last := -1.0
	for i: int in which:
		if up(i): return -1.0
		last = maxf(last, _died[i])
	return maxf(war.clock - last, 0.0) if last >= 0.0 else -1.0


func of(what: String) -> Array:
	return range(parts.size()).filter(func(i: int) -> bool: return parts[i][0] == what)


func locate() -> void:
	var ring: float = spec.ring
	var a := float(spec.speed) * minf(war.clock, _dead_at if dead else 1e12) / maxf(ring, 1.0)
	if kind == "strider": # it stops when a leg goes
		var broken := of("knee").filter(func(i: int) -> bool: return not up(i) and _died.size() > i)
		for i: int in broken: a = minf(a, float(spec.speed) * _died[i] / ring)
	var x := ring * cos(a)
	var z := ring * 0.6 * sin(a)
	var at := campaign.frame.to_world.callv(campaign._spot(site, x, z, height())) as Vector3
	var top := (at + Vector3(0, campaign.frame.radius, 0)).normalized()
	var axes := campaign.frame.basis() * campaign._axes(site)
	var way := (axes * Vector3(-sin(a), 0, 0.6 * cos(a)) if ring > 0.0 else -axes.z).slide(top).normalized()
	transform = Transform3D(Basis.looking_at(way, top), at)
	if kind == "wing": basis = basis * Basis(Vector3.BACK, 0.16) # it lies in its turn
	if leaving >= 0.0: # the battle is over: it climbs away
		var t := maxf(war.clock - leaving, 0.0)
		position += (way * 1.2 + top * 0.5) * t * t * 3.0


func height() -> float:
	var h: float = spec.up
	if kind == "abyss":
		var t := since(of("ballast"))
		if t >= 0.0: h = lerpf(0.0, -site.height - 6.0, smoothstep(0.0, 14.0, t))
	elif kind == "strider":
		h = LEG
		var t := since(of("knee"))
		if t >= 0.0: h = lerpf(LEG, 52.0, minf(t * t / 6.0, 1.0))
		else: h -= 9.0 * of("knee").filter(func(i: int) -> bool: return not up(i)).size()
	return h


func whole() -> Transform3D:
	return Transform3D(basis, position)


func _carry(u: Unit, t: Transform3D) -> void:
	var r := t.origin + Vector3(0, campaign.frame.radius, 0)
	var far := r.length()
	var d := campaign.frame.dir_to_planet(r / far)
	u.at = [float(d.x) * far, float(d.y) * far, float(d.z) * far]
	u._pr = campaign.frame.basis().transposed() * t.basis
	u.pos = t.origin
	if not u.alive:
		u.position = t.origin
		u.basis = t.basis


func _mount() -> void:
	for i in units.size():
		if not is_instance_valid(units[i]): continue
		_carry(units[i], whole() * (parts[i][1] as Orbital.Piece).node.transform * (parts[i][2] as Transform3D))
		units[i].ride = -basis.z * float(spec.speed)


# ------------------------------------------------------------------ hitting it

static func in_shaft(l: Vector3, room := 0.0) -> bool:
	var wide := SHAFT + 44.0 * smoothstep(420.0, 60.0, absf(l.z - WELL.z)) # it opens into a hall over the well
	return Vector2(l.x, l.y).length() < wide - room


## Is this place, in the world, inside something solid?
func solid(p: Vector3, grow := 0.0) -> bool:
	if kind == "sun" and not dead:
		var l := local(p)
		if l.length() < SHELL + grow: return not in_shaft(l, grow) or open < 0.8 and absf(absf(l.z) - SHELL + 6.0) < 14.0
	return body.at(whole(), p, grow) != null


func stops(b: Vector3) -> bool:
	return not dead and position.distance_squared_to(b) < pow(body.reach + 80.0, 2.0) and solid(b)


## Does it stand between two places?
func cut(a: Vector3, b: Vector3) -> bool:
	if dead: return false
	if kind == "sun":
		var near := Geometry3D.get_closest_point_to_segment(position, a, b)
		if near.distance_to(position) > SHELL: return false
		for i in 30: if solid(a.lerp(b, i / 29.0), -2.0): return true
		return false
	return Blocks._close(a, b, position, body.reach) and body.cut(whole(), a, b)


func shove(p: Vector3) -> Vector3:
	if dead: return Vector3.ZERO
	var d := p - position
	var far := body.reach + 130.0
	if d.length_squared() > far * far: return Vector3.ZERO
	var l := local(p)
	return basis * Vector3(l.x / 200.0, l.y / 90.0 + 0.25, l.z / 900.0).normalized() * (1.0 - d.length() / far) * 1.8


func _left() -> int: # of the stage you are in
	var n := 0
	for i in units.size(): n += int(parts[i][3] == stage and up(i))
	return n


# ------------------------------------------------------------------ each frame

## Which stage it is in, what can be hurt, and how its pieces stand.
func _rules() -> void:
	for i in units.size(): if is_instance_valid(units[i]): _died[i] = -1.0 if units[i].alive else units[i].died
	stage = 0
	while stage < stages and not range(units.size()).any(func(i: int) -> bool: return parts[i][3] == stage and up(i)): stage += 1
	for i in units.size(): if is_instance_valid(units[i]): units[i].safe = int(parts[i][3]) > stage
	core = units[of("well")[0]] if kind == "sun" else null
	if kind == "lance":
		for i: int in of("lens"): if up(i): units[i].safe = stage < 1 or _phase() > AIM + RAY + 1.2
	open = move_toward(open, 1.0 if kind == "sun" and stage > 0 else 0.0, 0.01)
	for x in body.pieces:
		x.node.transform = x.home
		x.node.visible = true
	match kind:
		"wing": for side in 2: _drop(body.pieces[1 + side], since([side * 2, side * 2 + 1]))
		"twin":
			var t := since(of("clamp"))
			for side in 2:
				var p := body.pieces[side]
				if t >= 0.0: p.node.position.x += (1.0 - 2.0 * side) * -230.0 * smoothstep(0.0, 9.0, t)
				_drop(p, since([of("heart")[side]]))
			if t >= 0.0: _drop(body.pieces[2], t)
		"strider":
			for leg in 4:
				var p := body.pieces[1 + leg]
				var t := since([of("knee")[leg]])
				if t < 0.0: p.node.basis = Basis(Vector3.RIGHT, sin(war.clock * 0.55 + [0.0, PI, PI, 0.0][leg]) * 0.10 * float(of("knee").all(up))) # a slow, heavy step
				else: _drop(p, t)
	if dead: for x in body.pieces: _drop(x, war.clock - _dead_at, true)


## A piece that has come off: it turns over and goes down.
func _drop(p: Orbital.Piece, t: float, all := false) -> void:
	if t < 0.0: return
	var fall := 4.0 * t * t if t < 14.0 else 784.0 + 112.0 * (t - 14.0)
	p.node.basis = Basis(p.tumble, minf(t * t * 0.006, 0.9) + maxf(t - 12.0, 0.0) * 0.05) * p.node.basis
	p.node.position += p.push * t + Vector3(0, -fall, 0)
	var floor_ := -site.height - (float(spec.up) if kind != "abyss" else 0.0) - 30.0
	if kind == "strider": floor_ = -LEG
	p.node.visible = p.node.position.y > floor_ - p.reach * (0.25 if all else 0.0)
	if p.node.visible: p.down = -1.0
	elif p.down < 0.0:
		p.down = war.clock
		if t < 60.0: war.fx.boom("huge" if flies(kind) else "ground", whole() * p.node.position, 1.0 if flies(kind) else 5.0)


func step(dt: float) -> void:
	_rules()
	locate()
	_mount()
	if dead:
		for i in units.size(): # going back in time does not put it together again
			if up(i):
				units[i].alive = false
				units[i].visible = false
		_fall_apart(dt)
		return
	_brood = _brood.filter(func(v: Variant) -> bool: return is_instance_valid(v) and v in war.units)
	var l := local(war.me())
	you_inside = kind == "sun" and l.length() < SHELL and in_shaft(l)
	if stage != _told:
		if stage > _told and stage <= (spec.get("say", []) as Array).size() and not quiet: campaign.say(spec.say[stage - 1], 8.0)
		_told = stage
	for m in _gate: m.visible = open < 0.5
	if leaving < 0.0:
		_launch(dt)
		_shine(dt)
	_end(dt)
	_bump(l)


func _bump(l: Vector3) -> void:
	var p := campaign.player
	if dead or p.flight.mode == Flight.Mode.WRECKED or p.rewinding > 0.0 or l.length() > body.reach + 60.0: return
	if over_deck(l) and l.y > DECK.y - 3.0: return # that is what it is for
	if solid(war.me(), 2.5): p.flight.wreck("Hit the closed gate" if kind == "sun" and open < 0.8 and in_shaft(l) else "Hit the %s" % spec.name)


## The last part is broken: how long ago, and what then?
func _end(dt: float) -> void:
	var was := fuse
	fuse = -1.0
	if stage < stages:
		boarded = -1.0
		_said = false
		return
	var last := 0.0
	for i in units.size(): if int(parts[i][3]) >= 0: last = maxf(last, _died[i])
	if kind == "anvil": # somebody has to go and get it
		if boarded > war.clock + 0.01: boarded = -1.0
		if boarded < 0.0:
			_on_deck = _on_deck + dt if campaign.on_deck == site and campaign.player.flight.mode == Flight.Mode.LANDED and campaign.player.flight.vel.length() < 9.0 else 0.0
			if _on_deck < 2.5: return
			boarded = war.clock
			_said = false
		last = boarded
	fuse = war.clock - last
	if not _said:
		_said = true
		if not quiet: campaign.say({"anvil": "The crew gives up, but the reactor is set to blow.  TAKE OFF", "sun": "The well is burning.  GET OUT", "strider": "Its heart has stopped.  GET CLEAR"}.get(kind, "It is breaking up.  GET CLEAR"), 7.0)
	_next_boom -= dt
	if _next_boom <= 0.0:
		_next_boom = lerpf(0.5, 0.12, clampf(fuse / float(spec.fuse), 0.0, 1.0))
		var x := body.pieces[randi() % body.pieces.size()]
		war.fx.boom("air", whole() * x.node.transform * (Vector3(randf_range(-0.5, 0.5), randf_range(-0.15, 0.15), randf_range(-0.6, 0.6)) * x.reach), randf_range(0.7, 1.6))
	if was <= float(spec.fuse) and fuse > float(spec.fuse): _blow(local(war.me()))


func _blow(_l: Vector3) -> void:
	dead = true
	_dead_at = war.clock
	_after = 0.0
	you_inside = false
	if _beam: _beam.visible = false
	war.fx.boom("huge", position)
	_ring_node.visible = true
	for i in units.size():
		if up(i): war._gone(units[i])
		if is_instance_valid(units[i]):
			units[i].visible = false
			if units[i].smoke: units[i].smoke.on = false
			units[i].smoke = null
	for u: Variant in _brood: if is_instance_valid(u): u.leaving = true
	for p in body.pieces: if p.push == Vector3.ZERO: p.push = p.home.origin.normalized() * 14.0
	for m in _gate: m.visible = false
	var you := campaign.player
	you._shake = 1.4
	if you.flight.mode != Flight.Mode.WRECKED and (kind == "sun" and war.me().distance_to(position) < SHELL + 120.0 or body.at(whole(), war.me(), 45.0) != null or campaign.on_deck == site): you.flight.wreck("Caught in the explosion")


func _fall_apart(dt: float) -> void:
	_after += dt
	while _blasts < 9 and _after > 0.15 + _blasts * 0.3:
		var x := body.pieces[_blasts % body.pieces.size()]
		war.fx.boom("huge", whole() * x.node.transform * (Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.6, 0.6)) * x.reach))
		_blasts += 1
	_ring_node.scale = Vector3.ONE * (60.0 + 2600.0 * (1.0 - exp(-0.9 * _after)))
	_ring_mat.albedo_color = Color(3.0, 1.5, 0.7) * clampf(1.0 - _after / 2.4, 0.0, 1.0)
	_ring_node.visible = _after < 2.4


# ------------------------------------------------------------------ what it does to you

## Planes, boats or submarines come out as long as there is a door for them.
func _launch(_dt: float) -> void:
	if not spec.has("nest"): return
	if war.clock < _next - 20.0: _next = war.clock + 5.0 # gone back in time
	if war.clock < _next: return
	_next = war.clock + 13.0
	if quiet or _brood.filter(func(u: Unit) -> bool: return u.alive and u.falling < 0.0).size() >= int(spec.nest): return
	var doors: Array = of("hangar").filter(up)
	if kind in ["anvil", "sun", "abyss"]: doors = [0] if stage == 0 else []
	if doors.is_empty(): return
	var from := units[doors[randi() % doors.size()]].pos - basis.y * (50.0 if kind == "brood" else -50.0)
	var what := "fighter"
	if spec.has("boats") and randf() < 0.4: what = "gunboat"
	if spec.has("subs"): what = "submarine"
	if what != "fighter": from = position + basis.x * (160.0 if randf() < 0.5 else -160.0)
	var d := campaign.frame.dir_to_planet(from + Vector3(0, campaign.frame.radius, 0))
	var u := war.add(what, team, [float(d.x), float(d.y), float(d.z)], -basis.z, (spec.hull as Color).darkened(0.4), spec.glow)
	u.level = 2
	if team == Unit.Team.RAIDERS:
		u.site = site
		site.raiders.append(u)
	_brood.append(u)


func _phase() -> float:
	return fposmod(war.clock, float(spec.get("ray", 10.0)))


## Where its ray comes from, or nothing if that is broken.
func _mouth() -> Variant:
	if kind == "lance":
		var i: int = of("lens")[0]
		return units[i].pos if up(i) and stage == 1 or up(i) and stage == 0 else null
	if kind == "strider": return whole() * Vector3(0, 6, -92) if of("knee").any(up) else null
	return whole() * Vector3(0, 250, -SHELL * 0.94) if stage == 0 else null


## First a thin line that follows you, then the ray along where it last pointed. Anybody who keeps turning is not there any more.
func _shine(dt: float) -> void:
	if _beam == null: return
	var t := _phase()
	var from: Variant = _mouth()
	var p := campaign.player
	var me := war.me()
	_beam.visible = false
	if from == null or quiet or t > AIM + RAY or p.flight.mode == Flight.Mode.WRECKED or p.rewinding > 0.0: return
	if (from as Vector3).distance_to(me) > RAY_FAR or not war.you_can_be_seen(): return
	if t < AIM - 0.35 or _ray_to == Vector3.ZERO: _ray_to = basis.transposed() * (me + p.flight.vel * 0.25 - from).normalized()
	var way := basis * _ray_to
	var far := RAY_FAR
	var hot := t >= AIM
	var wide := 7.0 if hot else 0.7
	var side := way.cross(Vector3.RIGHT if absf(way.x) < 0.9 else Vector3.BACK).normalized()
	_beam.visible = true
	_beam.global_transform = Transform3D(Basis(side * wide, way * far, side.cross(way).normalized() * wide), (from as Vector3) + way * far * 0.5)
	_beam.set_instance_shader_parameter(&"lit", 2.6 if hot else 0.7)
	_sting -= dt
	if not hot or _sting > 0.0: return
	var near := Geometry3D.get_closest_point_to_segment(me, from, (from as Vector3) + way * far)
	if near.distance_to(me) < 15.0 and not body.cut(whole(), (from as Vector3) + way * 30.0, me):
		_sting = 0.25
		p.hurt(13.0, from)


# ------------------------------------------------------------------ the Anvil's deck

func over_deck(l: Vector3) -> bool:
	return kind == "anvil" and not dead and absf(l.x) < DECK.x and absf(l.z) < DECK.z


## How high the deck lies under you, or -inf.
func deck_under(p: Vector3) -> float:
	var l := local(p)
	return p.y - (l.y - DECK.y) if over_deck(l) and l.y > DECK.y - 5.0 else -INF


# ------------------------------------------------------------------ how they look

func _put(what: String, p: Orbital.Piece, at: Vector3, when := -1, turn := Basis.IDENTITY) -> void:
	parts.append([what, p, Transform3D(turn, at), when])


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash(kind)
	return r


func _jet(p: Orbital.Piece, at: Vector3, r: float) -> void:
	body.beam(p, "dark", at, r * 1.8, Vector2(r, r), Vector2(r * 1.25, r * 1.25), Basis.IDENTITY, true)
	body.beam(p, "flame", at + Vector3(0, 0, r * 0.92), 3.0, Vector2(r * 1.08, r * 1.08), Vector2(r * 1.08, r * 1.08), Basis.IDENTITY, true, false)


const OVER := Basis(Vector3.LEFT, Vector3.DOWN, Vector3.BACK) # hangs under a belly


func _make_brood() -> void: # a fat, round-backed mother with a lit belly
	var r := _rng()
	var p := body.piece()
	body.beam(p, "hull", Vector3(0, 0, -330), 300.0, Vector2(40, 26), Vector2(150, 84))
	body.beam(p, "hull", Vector3(0, 0, 20), 400.0, Vector2(150, 84), Vector2(176, 96))
	body.beam(p, "hull", Vector3(0, 0, 320), 200.0, Vector2(176, 96), Vector2(110, 70))
	for i in 5: body.beam(p, "trim" if i == 2 else "dark", Vector3(0, 96 + 10 * sin(i * 0.8), -150 + i * 88), 60.0, Vector2(70, 26), Vector2(92, 34)) # plates along her back
	for s: float in [-1.0, 1.0]:
		body.beam(p, "dark", Vector3(s * 196, -14, 60), 420.0, Vector2(24, 30), Vector2(40, 44))
		_put("generator", p, Vector3(s * 128, 88, -60), 0)
	for i in 3:
		var z := -150.0 + i * 170.0
		body.box(p, "trim", Vector3(0, -94, z), Vector3(84, 10, 66))
		body.box(p, "glow", Vector3(0, -104.6, z), Vector3(66, 1.5, 50), Basis.IDENTITY, false)
		_put("hangar", p, Vector3(0, -128, z), 1, OVER)
	for i in 4:
		var at := Vector3([-64.0, 64.0, -64.0, 64.0][i], [30.0, 30.0, -34.0, -34.0][i], 440)
		_jet(p, at, 26.0)
		_put("thruster", p, at + Vector3(signf(at.x) * 46, signf(at.y) * 16, 10), 2)
	for s: float in [-1.0, 1.0]:
		_put("deckgun", p, Vector3(s * 92, 84, -240))
		_put("decklauncher", p, Vector3(s * 196, 32, 120))
	Orbit._clutter(body, p, r, Vector3(0, 88, 60), 150, 200, 50, 9, false, [Vector3(128, 0, -60), Vector3(-128, 0, -60)])
	p.tumble = Vector3(1, 0.1, 0.5).normalized()


func _make_wing() -> void: # a thin body between two enormous swept wings
	var p := body.piece()
	body.beam(p, "hull", Vector3(0, 0, -250), 360.0, Vector2(8, 6), Vector2(44, 30))
	body.beam(p, "hull", Vector3(0, 0, 60), 260.0, Vector2(44, 30), Vector2(52, 34))
	body.beam(p, "dark", Vector3(0, 32, 20), 170.0, Vector2(12, 10), Vector2(26, 24))
	for x: float in [-26.0, 26.0]: _jet(p, Vector3(x, 0, 205), 24.0)
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var w := body.piece(Vector3(s * 62, 0, 40))
		var out := Basis.looking_at(Vector3(-s, 0, -0.42).normalized()) # local z points to the tip, swept back
		body.beam(w, "hull", out * Vector3(0, 0, 190), 380.0, Vector2(118, 17), Vector2(34, 5), out)
		body.beam(w, "trim", out * Vector3(0, 0, 372), 26.0, Vector2(44, 7), Vector2(30, 5), out)
		body.beam(w, "glow", out * Vector3(s * 96, 0, 170) + Vector3(0, 0, 0), 300.0, Vector2(3, 3), Vector2(2, 2), out, false, false)
		body.beam(w, "dark", out * Vector3(0, -24, 150) , 90.0, Vector2(20, 12), Vector2(20, 12))
		_put("root", w, Vector3(s * 8, 24, -56), 0)
		_put("root", w, Vector3(s * 8, 24, 62), 0)
		w.push = Vector3(s * 24, 4, 20)
		w.tumble = Vector3(0.25, 0.2, -s).normalized()
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		_put("decklauncher", body.pieces[1 + side], Vector3(s * 170, 18, 74))
		_put("deckgun", body.pieces[1 + side], Vector3(s * 96, 20, 40))
	p.tumble = Vector3(1, 0, 0.3).normalized()


func _make_lance() -> void: # almost nothing but a barrel
	var r := _rng()
	var p := body.piece()
	for x: float in [-1.0, 1.0]: body.beam(p, "hull", Vector3(x * 34, 0, -130), 780.0, Vector2(11, 20), Vector2(20, 34)) # two rails
	for i in 9: body.beam(p, "trim" if i % 3 == 0 else "dark", Vector3(0, 0, -480 + i * 84), 20.0, Vector2(52, 36), Vector2(56, 40))
	body.beam(p, "glow", Vector3(0, 0, -130), 760.0, Vector2(6, 6), Vector2(10, 10), Basis.IDENTITY, true, false)
	body.beam(p, "hull", Vector3(0, 0, 330), 220.0, Vector2(70, 50), Vector2(118, 78))
	body.beam(p, "hull", Vector3(0, 0, 480), 110.0, Vector2(118, 78), Vector2(92, 60))
	body.box(p, "dark", Vector3(0, 96, 360), Vector3(26, 26, 40))
	body.box(p, "lamp", Vector3(0, 104, 319), Vector3(22, 4, 1.5), Basis.IDENTITY, false)
	for i in 3:
		var a := PI / 2.0 + TAU * i / 3.0
		body.rod(p, "dark", Vector3(cos(a), sin(a), 0) * 70 + Vector3(0, 0, 400), Vector3(cos(a), sin(a), 0) * 190 + Vector3(0, 0, 430), 12.0, 8.0)
		_put("generator", p, Vector3(cos(a), sin(a), 0) * 200 + Vector3(0, 0, 432), 0)
		_jet(p, Vector3(cos(a), sin(a), 0) * 46 + Vector3(0, 0, 548), 27.0)
	_put("lens", p, Vector3(0, 0, -540), 1)
	for s: float in [-1.0, 1.0]:
		_put("deckgun", p, Vector3(s * 78, 62, 290))
		_put("decklauncher", p, Vector3(s * 60, 66, 470))
	Orbit._clutter(body, p, r, Vector3(0, 66, 400), 90, 80, 22, 8, false, [Vector3(0, 0, 360), Vector3(78, 0, 290), Vector3(-78, 0, 290), Vector3(60, 0, 470), Vector3(-60, 0, 470)])
	p.tumble = Vector3(1, 0.1, 0.1).normalized()


func _make_twin() -> void: # two hulls side by side, and the bridges that hold them
	var r := _rng()
	for side in 2:
		var s := -1.0 if side == 0 else 1.0
		var p := body.piece(Vector3(s * 118, 0, 0))
		body.beam(p, "hull", Vector3(0, 0, -290), 300.0, Vector2(22, 20), Vector2(62, 58))
		body.beam(p, "hull", Vector3(0, 0, 60), 400.0, Vector2(62, 58), Vector2(72, 66))
		body.beam(p, "hull", Vector3(0, 0, 320), 120.0, Vector2(72, 66), Vector2(48, 44))
		body.beam(p, "trim", Vector3(s * 66, 0, 60), 340.0, Vector2(12, 34), Vector2(16, 40))
		body.box(p, "dark", Vector3(0, 84, 180 if side == 0 else 20), Vector3(24, 24, 44))
		_jet(p, Vector3(0, 0, 396), 38.0)
		Orbit._clutter(body, p, r, Vector3(0, 62, -30), 46, 130, 26, 8, false, [Vector3(0, 0, -90), Vector3(0, 0, 20)])
		_put("deckgun", p, Vector3(0, 62, -110))
		_put("decklauncher", p, Vector3(0, -62, 60), -1, OVER)
		p.push = Vector3(s * 10, 0, -6)
		p.tumble = Vector3(0.8, 0.1, s).normalized()
	var mid := body.piece()
	for i in 3:
		var z := -130.0 + i * 170.0
		body.box(mid, "dark", Vector3(0, 0, z), Vector3(58, 13, 24))
		_put("clamp", mid, Vector3(0, 32, z), 0)
	mid.tumble = Vector3(1, 0, 0)
	for side in 2: _put("heart", body.pieces[side], Vector3(0, 0, -450), 1)


func _make_anvil() -> void: # a deck you can land on, with its guns standing round it
	var r := _rng()
	var p := body.piece()
	body.box(p, "hull", Vector3(0, 30, 0), Vector3(DECK.x + 46, DECK.y - 30, DECK.z + 30))
	body.beam(p, "hull", Vector3(0, -40, 0), 860.0, Vector2(150, 46), Vector2(150, 46))
	body.beam(p, "dark", Vector3(0, -112, 20), 560.0, Vector2(66, 34), Vector2(96, 40))
	for x: float in [-1.0, 1.0]:
		body.box(p, "glow", Vector3(x * (DECK.x - 8), DECK.y + 0.3, 0), Vector3(1.4, 0.3, DECK.z - 20), Basis.IDENTITY, false)
		for i in 15: body.box(p, "lamp", Vector3(x * 1.0, DECK.y + 0.25, -440 + i * 63), Vector3(1.3, 0.25, 15), Basis.IDENTITY, false)
		for i in 4:
			var at := Vector3(x * (DECK.x + 58), 44, -390 + i * 260)
			body.beam(p, "trim", at, 76.0, Vector2(34, 22), Vector2(34, 22))
			_put("deckgun" if (i + int(x > 0)) % 2 else "decklauncher", p, at + Vector3(0, 23, 0), 0)
		_jet(p, Vector3(x * 92, -40, 452), 36.0)
		for z: float in [-300.0, 300.0]: body.beam(p, "glow", Vector3(x * 120, -90, z), 8.0, Vector2(30, 30), Vector2(24, 24), Basis(Vector3.RIGHT, PI / 2.0), true, false) # what holds it up
	body.box(p, "hull", Vector3(DECK.x + 62, 96, 20), Vector3(22, 60, 46)) # the tower beside the deck
	body.box(p, "lamp", Vector3(DECK.x + 62, 140, 20), Vector3(23, 4, 47), Basis.IDENTITY, false)
	Orbit._clutter(body, p, r, Vector3(0, -84, 0), 140, 390, 46, 9, true)
	p.tumble = Vector3(1, 0.1, 0.35).normalized()


func _make_sun() -> void: # a black moon with a hole right through it
	var r := _rng()
	var p := body.piece()
	var hull: Material = body.mats.hull
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var from := asin(SHAFT / SHELL)
	var dot_at := func(i: int, j: int) -> Vector3:
		var a := lerpf(from, PI - from, i / 48.0)
		var b := TAU * j / 96.0
		return Vector3(sin(a) * cos(b), sin(a) * sin(b), -cos(a)) * SHELL
	for i in 48:
		for j in 96:
			var v := [dot_at.call(i, j), dot_at.call(i + 1, j), dot_at.call(i + 1, j + 1), dot_at.call(i, j + 1)]
			var n: Vector3 = ((v[0] + v[2]) as Vector3).normalized()
			Orbital._tri(st, v[0], v[1], v[2], n)
			Orbital._tri(st, v[0], v[2], v[3], n)
	st.set_material(hull)
	var mesh := st.commit()
	_inner = (hull as ShaderMaterial).duplicate()
	_inner.set_shader_parameter(&"inside", 1.0)
	var inn := SurfaceTool.new()
	inn.begin(Mesh.PRIMITIVE_TRIANGLES)
	var end := SHELL * cos(from)
	for i in 64:
		for j in 48:
			var q := []
			for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var z := lerpf(-end, end, (i + o.x) / 64.0)
				var wide := SHAFT + 44.0 * smoothstep(420.0, 60.0, absf(z - WELL.z))
				var u := Vector2.from_angle(TAU * (j + o.y) / 48.0) * wide
				q.append(Vector3(u.x, u.y, z))
			var n := -Vector3(q[0].x + q[2].x, q[0].y + q[2].y, 0).normalized()
			Orbital._tri(inn, q[0], q[1], q[2], n)
			Orbital._tri(inn, q[0], q[2], q[3], n)
	inn.set_material(_inner)
	inn.commit(mesh)
	var m := MeshInstance3D.new()
	m.mesh = mesh
	p.node.add_child(m)
	for z: float in [-40.0, 40.0]: body.arc(p, "trim", sqrt(SHELL * SHELL - z * z), Vector2(8, 9), 0.0, TAU, false, z) # a belt round its middle
	body.arc(p, "glow", SHELL + 1.0, Vector2(2.5, 14), 0.0, TAU, false)
	for s: float in [-1.0, 1.0]: body.arc(p, "glow", SHAFT + 9.0, Vector2(5, 5), 0.0, TAU, false, s * (end + 1.0))
	var knobs := MultiMesh.new() # blocks all over the shell
	knobs.transform_format = MultiMesh.TRANSFORM_3D
	var cube := BoxMesh.new()
	cube.material = body.mats.dark
	knobs.mesh = cube
	knobs.instance_count = 900
	for i in 900:
		var d := Vector3(r.randfn(), r.randfn(), r.randfn()).normalized()
		if absf(d.z) > 0.985: d = Vector3(d.z, d.y + 0.3, d.x).normalized()
		var side := d.cross(Vector3.BACK if absf(d.z) < 0.8 else Vector3.UP).normalized()
		knobs.set_instance_transform(i, Transform3D(Basis(side, d, side.cross(d)) * Basis.from_scale(Vector3(r.randf_range(8, 46), r.randf_range(4, 16), r.randf_range(8, 60))), d * SHELL))
	var k := MultiMeshInstance3D.new()
	k.multimesh = knobs
	p.node.add_child(k)
	for s: float in [-1.0, 1.0]: # the gates
		var g := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = SHAFT + 2.0
		c.bottom_radius = SHAFT + 2.0
		c.height = 10.0
		c.material = body.mats.trim
		g.mesh = c
		g.rotation.x = PI / 2.0
		g.position.z = s * (end - 6.0)
		p.node.add_child(g)
		_gate.append(g)
	var stand := func(d: Vector3) -> Transform3D:
		var side := d.cross(Vector3.BACK if absf(d.z) < 0.9 else Vector3.UP).normalized()
		return Transform3D(Basis(side, d, side.cross(d)), d * (SHELL + 6.0))
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		parts.append(["generator", p, stand.call(Vector3(cos(a), 0.35 + 0.5 * absf(sin(a * 1.3)), sin(a)).normalized()), 0])
	body.rod(p, "trim", WELL + Vector3(0, -54, 0), WELL + Vector3(0, -22, 0), 30.0, 22.0, false)
	_put("well", p, WELL + Vector3(0, -2, 0), 1)
	for i in 6:
		var a := TAU * i / 6.0
		parts.append(["deckgun" if i % 2 else "decklauncher", p, stand.call(Vector3(cos(a), 0.15, sin(a)).normalized()), -1])
	_light.light_color = spec.glow
	_light.omni_range = 260.0
	_light.light_energy = 16.0
	_light.position = WELL + Vector3(0, 30, 0)
	p.node.add_child(_light)
	p.reach = SHELL + 30.0
	body.reach = SHELL + 30.0
	body.finish(p)
	p.reach = SHELL + 30.0
	body.reach = SHELL + 30.0
	p.tumble = Vector3(0.6, 0.2, 1).normalized()


func _make_tide() -> void: # a carrier for the sea
	var r := _rng()
	var p := body.piece()
	body.beam(p, "hull", Vector3(0, 6, -330), 200.0, Vector2(10, 26), Vector2(58, 34))
	body.beam(p, "hull", Vector3(0, 6, 70), 600.0, Vector2(58, 34), Vector2(66, 34))
	body.beam(p, "dark", Vector3(0, 46, 20), 760.0, Vector2(64, 7), Vector2(92, 7)) # the flight deck
	for i in 11: body.box(p, "lamp", Vector3(-12, 53.4, -320 + i * 64), Vector3(1.2, 0.3, 16), Basis.IDENTITY, false)
	body.box(p, "hull", Vector3(64, 84, 90), Vector3(18, 32, 58))
	body.box(p, "dark", Vector3(64, 124, 80), Vector3(24, 9, 34))
	body.box(p, "lamp", Vector3(64, 124, 45.5), Vector3(21, 3, 1), Basis.IDENTITY, false)
	body.rod(p, "dark", Vector3(64, 130, 90), Vector3(64, 190, 90), 3.0, 1.0)
	for i in 2:
		var at := Vector3(-34, 54, -130 + i * 300)
		body.box(p, "glow", at, Vector3(24, 0.8, 30), Basis.IDENTITY, false)
		_put("hangar", p, at + Vector3(0, 20, 0), 0)
	for i in 3:
		var s := -1.0 if i % 2 else 1.0
		var at := Vector3(s * 82, 16, -100 + i * 150)
		body.box(p, "trim", at, Vector3(20, 14, 34))
		_put("reactor", p, at + Vector3(s * 30, 4, 0), 1)
	for z: float in [-270.0, 360.0]:
		_put("deckgun", p, Vector3(-40, 54, z))
		_put("decklauncher", p, Vector3(44, 54, z))
	Orbit._clutter(body, p, r, Vector3(64, 54, 230), 18, 80, 9, 7)
	p.tumble = Vector3(0.3, 0, 1).normalized()


func _make_abyss() -> void: # long, smooth, and far too big for the sea it is in
	var p := body.piece()
	body.beam(p, "hull", Vector3(0, 0, -290), 200.0, Vector2(12, 10), Vector2(46, 38), Basis.IDENTITY, true)
	body.beam(p, "hull", Vector3(0, 0, 0), 380.0, Vector2(46, 38), Vector2(50, 42), Basis.IDENTITY, true)
	body.beam(p, "hull", Vector3(0, 0, 290), 200.0, Vector2(50, 42), Vector2(10, 10), Basis.IDENTITY, true)
	body.beam(p, "dark", Vector3(0, 50, -40), 120.0, Vector2(9, 18), Vector2(14, 20))
	for s: float in [-1.0, 1.0]:
		body.box(p, "trim", Vector3(s * 62, 4, 330), Vector3(44, 3, 20))
		body.box(p, "dark", Vector3(0, s * 42, 340), Vector3(3, 34, 20))
		for i in 12: body.box(p, "glow", Vector3(s * 47.5, 6, -170 + i * 32), Vector3(2, 1.6, 7), Basis.IDENTITY, false)
		for z: float in [-120.0, 120.0]: _put("ballast", p, Vector3(s * 62, -8, z), 0)
	_put("reactor", p, Vector3(0, 60, 130), 1)
	_put("decklauncher", p, Vector3(0, 40, -170))
	p.tumble = Vector3(1, 0, 0.3).normalized()


func _make_strider() -> void: # a fortress on four legs
	var r := _rng()
	var p := body.piece()
	body.beam(p, "hull", Vector3(0, 0, -10), 190.0, Vector2(54, 30), Vector2(78, 42))
	body.beam(p, "hull", Vector3(0, 8, -118), 50.0, Vector2(26, 18), Vector2(46, 30)) # its head
	body.beam(p, "glow", Vector3(0, 8, -144), 4.0, Vector2(13, 6), Vector2(13, 6), Basis.IDENTITY, true, false)
	body.box(p, "trim", Vector3(0, 46, 24), Vector3(40, 10, 50))
	for s: float in [-1.0, 1.0]:
		_put("deckgun", p, Vector3(s * 52, 38, -50))
		_put("decklauncher", p, Vector3(s * 52, 42, 62))
	Orbit._clutter(body, p, r, Vector3(0, -40, 0), 50, 80, 16, 8, true)
	for leg in 4:
		var s := -1.0 if leg % 2 == 0 else 1.0
		var f := -1.0 if leg < 2 else 1.0
		var hip := body.piece(Vector3(s * 62, -8, f * 62))
		var knee := Vector3(s * 92, 12, f * 46)
		var foot := Vector3(s * 104, -LEG - 24, f * 66)
		body.rod(hip, "hull", Vector3.ZERO, knee, 17.0, 14.0)
		body.rod(hip, "hull", knee, foot, 15.0, 9.0)
		body.rod(hip, "trim", knee.lerp(foot, 0.35), knee.lerp(foot, 0.7), 17.5, 15.0, false)
		body.beam(hip, "dark", foot + Vector3(0, 32, 0), 18.0, Vector2(26, 26), Vector2(36, 36), Basis(Vector3.RIGHT, PI / 2.0), true)
		_put("knee", hip, knee, 0)
		hip.push = Vector3(s * 12, 0, f * 8)
		hip.tumble = Vector3(f, 0, -s).normalized()
	_put("heart", p, Vector3(0, 66, 20), 1)
	p.tumble = Vector3(0.2, 0, 1).normalized()
