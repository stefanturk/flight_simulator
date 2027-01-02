class_name Errand
extends Act
## One step of a mission: put out a fire, pick somebody up, set them down, read a stone, dive for something, steal, fight,
## hold out against waves, take out guns and then bomb what they guarded, or stop a transport before it gets away.

var missions: Missions
var what := {}
var town: Campaign.Site
var spots: Array = [] # planet places
var nodes: Array = []
var lights: Array = []
var got: Array = []
var job := {}
var near_for := 0.0
var _came := false
var _again := 0.0
var _delivered := false
var _lit := false
var _saved := 0
var _boss: Unit
var ship: Unit # the one you look after
var _goal: Array = []
var _since := 0.0
var _aim: Unit # what the guns protect, or the transport
var _rounds := 0 # waves already beaten. They stay beaten when you start over
var _rest := 0.0
var _far_for := 0.0
var _goals: Array = [] # two towns, when you choose who gets it
var _stood := -1 # how many houses had fallen when you came


func _top() -> float: # where the sky turns black
	return 5000.0 * AirEffect.scale_height(frame.radius) / 4619.0


func _towns() -> Array:
	return campaign.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form in ["", "peak"])


func _nearest() -> Campaign.Site:
	var best: Campaign.Site = null
	for s: Campaign.Site in _towns(): if best == null or campaign.place(s).length() < campaign.place(best).length(): best = s
	return best if best else campaign.sites[0]


func begin() -> void:
	town = _nearest()
	match String(what.do):
		"visit": town = _special(String(what.form))
		"choose":
			_goals = campaign.closest(town, _towns(), 2) if _towns().size() > 2 else _towns()
			if _goals.size() < 2: _goals = [town, town]
		"pick": await _find(1, 4200.0, 7500.0, true)
		"scan": await _find(int(what.n), 3500.0, 8000.0, true)
		"dive": await _find(1, 3500.0, 9000.0, false)
		"strike": await _find(1, 4500.0, 9000.0, true)
		"bombard": town = _whole()
	if what.do == "strike": return
	for i in spots.size():
		var n := _prop(String(what.get("look", {"pick": "pod", "dive": "door"}.get(what.do, "stone"))))
		add_child(n)
		nodes.append(n)
		var l := beacon(520.0, {"pick": Color(0.3, 1.0, 0.6), "dive": Color(0.3, 0.8, 1.0)}.get(what.do, Color(1.0, 0.72, 0.2)), 2.0)
		lights.append(l)
		got.append(false)


## The nearest city of this kind: above the clouds or under the sea.
func _special(form: String) -> Campaign.Site:
	var best: Campaign.Site = null
	for s: Campaign.Site in campaign.sites:
		if s.kind == "base" and s.form == form and (best == null or campaign.place(s).length() < campaign.place(best).length()): best = s
	return best if best else town


func _find(many: int, near: float, far: float, dry: bool) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id) + int(what.get("seed", 0)) * 991
	var most := frame.radius * 0.8
	for i in many:
		var best := -1e12
		var pick := []
		for go_ in 3:
			var tries := []
			var ask := PackedVector3Array()
			for k in 30:
				var a := rng.randf() * TAU
				var d := minf(rng.randf_range(near, far) * (1.0 + go_ * (0.0 if dry else 0.9)), most)
				var p := Unit.spot(frame, town.dir, sin(a) * d, cos(a) * d, 0.0)
				PlanetFrame._normalize(p)
				tries.append(p)
				for o: Vector2 in [Vector2.ZERO, Vector2(70, 0), Vector2(0, 70)]:
					var q := Unit.spot(frame, p, o.x, o.y, 0.0)
					PlanetFrame._normalize(q)
					ask.append(Vector3(q[0], q[1], q[2]))
			var h := await campaign._probe(ask)
			for k in tries.size():
				var y := h[k * 3]
				var score := 0.0
				if dry: score = -absf(y - h[k * 3 + 1]) - absf(y - h[k * 3 + 2]) - (4000.0 if y < 5.0 else 0.0)
				else: score = -absf(y + 95.0) - (4000.0 if y > -45.0 else 0.0)
				for s in campaign.sites: score -= maxf(1300.0 + s.pad - campaign._apart(s.dir, tries[k]), 0.0)
				for s: Array in spots: score -= maxf(1800.0 - campaign._apart(s, tries[k]), 0.0)
				if score > best:
					best = score
					pick = [tries[k], y]
			if best > (-16.0 if dry else -60.0): break
		var r := frame.radius + float(pick[1])
		spots.append([pick[0][0] * r, pick[0][1] * r, pick[0][2] * r])


func _part(to: Node3D, mesh: Mesh, m: Material, at := Vector3.ZERO, turn := Basis.IDENTITY) -> void:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = m
	n.transform = Transform3D(turn, at)
	to.add_child(n)


func _prop(look: String) -> Node3D:
	var n := Node3D.new()
	Heist._paint()
	match look:
		"stone", "door": # broken rings of old stone, still faintly lit
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var big := 26.0 if look == "stone" else 44.0
			var a := 0.0
			var i := 0
			while a < TAU:
				var w := 0.42 + 0.16 * sin(i * 2.7)
				if i % 5 != 3: Ancient.block(st, big * 0.72, big * (1.0 + 0.05 * sin(i * 1.9)), 4.5, a, minf(a + w, TAU), 0.8 + 0.2 * sin(i * 3.1))
				a += w + 0.03
				i += 1
			_part(n, st.commit(), Ancient.stone(Color(0.3, 1.0, 0.8) if look == "door" else Color(1.0, 0.72, 0.3), 9.0), Vector3(0, big * 0.55, 0), Basis(Vector3.UP, 0.5) * Basis(Vector3.RIGHT, 0.12))
			for k in 3:
				var slab := SurfaceTool.new()
				slab.begin(Mesh.PRIMITIVE_TRIANGLES)
				Ancient.block(slab, 8.0, 15.0, 3.0, -0.6, 0.6, 0.9)
				_part(n, slab.commit(), Ancient.stone(Color(0.5, 0.8, 1.0), 6.0), Vector3(cos(k * 2.2) * big * 1.5, 1.0, sin(k * 2.2) * big * 1.5), Basis(Vector3.UP, k * 1.9) * Basis(Vector3.RIGHT, 1.3))
		"wreck":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for k in 7: Outposts._box(st, Vector3(16.0 - k, 1.2, 9.0), Vector3(cos(k * 2.4) * k * 5.0, 1.0 + k % 3, sin(k * 2.4) * k * 5.0), Basis(Vector3(1, k, 0.4).normalized(), 0.5 + k))
			_part(n, st.commit(), Heist._gold)
			var bones := SurfaceTool.new()
			bones.begin(Mesh.PRIMITIVE_TRIANGLES)
			for k in 6: Outposts._strut(bones, Vector3(cos(k * 1.1) * 26.0, -2.0, sin(k * 1.1) * 26.0), Vector3(cos(k * 1.1 + 1.0) * 6.0, 15.0 + k * 2.0, sin(k * 1.1 + 1.0) * 6.0), 0.7)
			_part(n, bones.commit(), Heist._dark)
		"pod": # an escape pod, with its landing legs out
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			Outposts._tube(st, 3.4, 4.2, 2.0, 5.0)
			Outposts._tube(st, 4.2, 1.6, 5.0, 9.0)
			Outposts._tube(st, 1.6, 1.2, 9.0, 10.0)
			for k in 4: Outposts._strut(st, Vector3(cos(k * PI / 2.0) * 3.2, 3.4, sin(k * PI / 2.0) * 3.2), Vector3(cos(k * PI / 2.0) * 7.0, -0.6, sin(k * PI / 2.0) * 7.0), 0.32)
			var white := StandardMaterial3D.new()
			white.albedo_color = Color(0.78, 0.78, 0.74)
			white.metallic = 0.3
			white.roughness = 0.45
			_part(n, st.commit(), white)
			var band := CylinderMesh.new()
			band.top_radius = 4.25
			band.bottom_radius = 4.25
			band.height = 0.7
			var red := StandardMaterial3D.new()
			red.albedo_color = Color(0.85, 0.16, 0.05)
			red.roughness = 0.5
			_part(n, band, red, Vector3(0, 5.0, 0))
	return n


func busy() -> bool:
	return stage > 0 or _lit and not player.fires.fires.is_empty()


func crashed() -> void: # it all waits for you where it was
	super.leave()
	_boss = null
	_came = false
	near_for = 0.0
	_log.clear()
	ship = null
	_aim = null
	_far_for = 0.0
	if what.do in ["down", "guard", "waves", "strike", "chase", "bombard"]: stage = 0


func leave() -> void:
	super()
	if not job.is_empty() and player.jobs.job == job and not _delivered: player.jobs.drop()
	if _lit: player.fires.calm = 1.0


## Called by jobs.gd when you land with what you stole.
func delivered() -> void:
	_delivered = true


func _closest() -> int:
	var best := -1
	for i in spots.size(): if not got[i] and (best < 0 or away(spots[i]) < away(spots[best])): best = i
	return best


func marks() -> Array:
	match String(what.do):
		"douse": return [[campaign.place(town) + Vector3(0, 120, 0), "%s is burning" % town.title]]
		"drop": return [[campaign.place(town) + Vector3(0, 70, 0), town.title]]
		"visit": return [[campaign.place(town) + Vector3(0, 20.0 if town.form == "sunken" else 70.0, 0), town.title]]
		"bombard": return [[campaign.place(town) + Vector3(0, 120, 0), town.title]]
		"choose": return range(2).map(func(i: int) -> Array: return [campaign.place(_goals[i]) + Vector3(0, 70, 0), "For %s" % _power(i)])
		"pick", "scan", "dive":
			var i := _closest()
			return [[world(spots[i]) + Vector3(0, 0 if what.do == "dive" else 30, 0), String(what.name)]] if i >= 0 else []
		"guard": return [[ship.pos + Vector3(0, 16, 0), ship.title]] if up(ship) else []
		"storm": return [[player.weather.twist_place() + Vector3(0, 300, 0), "The tornado"]] if player.weather and player.weather.twist_left > 0.0 else []
		"down": return [[_boss.pos + Vector3(0, 14, 0), _boss.title]] if up(_boss) else []
		"strike": return [[world(spots[0]) + Vector3(0, 60, 0), Outposts.NAMES[what.target]]] if spots.size() > 0 else []
		"chase": return [[_aim.pos + Vector3(0, 16, 0), _aim.title]] if up(_aim) else []
	return []


func line() -> String:
	match String(what.do):
		"douse": return "Skim the sea to fill up,  then Option over the fire" if player.fires.tank < 0.35 else "Tank full.   Option over the fire"
		"pick": return "Enemies!   Shoot them down first" if left() > 0 else "Land or hover beside the beacon"
		"drop": return "Take %s to the town of %s, and land.   Follow the arrow" % [what.who, town.title]
		"visit":
			if town.form == "sunken": return "Take %s down to  %s,  under the sea.   Dive, and stop over the great dome" % [what.who, town.title]
			return "Take %s up to  %s,  %s" % [what.who, town.title, "above the clouds.   Land on it" if town.form == "cloud" else "and land"]
		"bombard": return "Bomb  %s.   %d more big buildings" % [town.title, maxi(int(what.n) - _fallen(), 0)] if stage > 0 else _held("Fly to  %s" % town.title)
		"choose": return "You decide who gets %s.   Land at  %s  for %s,  or at  %s  for %s" % [what.who, _goals[0].title, _power(0), _goals[1].title, _power(1)]
		"scan": return ("Fly close to it" if got.size() == 1 else "Fly close to each      %d of %d read" % [got.count(true), got.size()]).replace("      ", ".   ") if near_for <= 0.0 else "Reading  %d%%" % int(near_for / 2.5 * 100.0)
		"dive": return "Dive to it, and stay close" if near_for <= 0.0 else "Listening  %d%%" % int(near_for / 4.0 * 100.0)
		"down": return "%d left" % left() if stage == 1 else _held("They are close")
		"waves":
			if stage == 0: return _held("They are close")
			return "Wave %d of %d.   %d left" % [mini(_rounds + 1, what.list.size()), what.list.size(), left()] if left() > 0 else "More are coming"
		"strike":
			if stage == 0: return "Fly to the %s" % String(Outposts.NAMES[what.target]).to_lower() if spots.is_empty() or away(spots[0]) > 5500.0 else _held("Go in")
			var guns := left() - int(up(_aim))
			return "Take out its defences.   %d left" % guns if guns > 0 else "Now bomb the %s" % String(Outposts.NAMES[what.target]).to_lower()
		"chase": return _held("It is about to take off") if stage == 0 else "Bring down %s before it gets away" % what.name
		"giant": return "Bring down what is in orbit"
		"race": return _held("Get ready")
		"storm": return "Fly into the tornado" if near_for <= 0.0 else "Measuring  %d%%" % int(near_for / 5.0 * 100.0)
		"high": return "Climb to %.1f km.   You are at %.1f" % [_top() / 1000.0, player.flight.altitude / 1000.0] if near_for <= 0.0 else "Measuring  %d%%" % int(near_for / 3.0 * 100.0)
		"guard":
			if stage == 0: return _held("It takes off soon")
			return "Stay with it" if left() == 0 else "Keep them off it!   %d left" % left()
	return ""


func _power(i: int) -> String:
	return String(Powers.ALL[int(what.to[i])].name).replace("The ", "the ")


## The colours of whoever you fight here.
func _coat() -> Array:
	return [Color(String(Powers.ALL[int(what.power)].paint)), Powers.color(int(what.power))] if what.has("power") else [Campaign.RAIDER, Campaign.RAIDER_GLOW]


func _at_town(s: Campaign.Site) -> bool:
	var f := player.flight
	var to := campaign.place(s) - war.me()
	if s.form == "sunken": return campaign.docked == s or f.mode == Flight.Mode.WATER and not f.faster and Vector2(to.x, to.z).length() < 105.0 and absf(to.y) < 160.0 and f.vel.length() < 16.0
	return f.mode == Flight.Mode.LANDED and f.vel.length() < 14.0 and to.length() < s.pad * 1.3


## Big buildings that have come down since you came.
func _fallen() -> int:
	return maxi(_down_now().size() - _stood, 0) if _stood >= 0 else 0


## The nearest city that you have not bombed yet.
func _whole() -> Campaign.Site:
	var best: Campaign.Site = null
	for s: Campaign.Site in _towns():
		if Powers.ruined(Galaxy.here, s.title).is_empty() and (best == null or campaign.place(s).length() < campaign.place(best).length()): best = s
	return best if best else _nearest()


func _down_now() -> Array:
	return range(town.solids.size()).filter(func(i: int) -> bool: return float(town.solids[i][5]) >= 0.0)


## A city of another power. It has planes and launchers, and while you are at it the police have other things to do.
func _bombard() -> String:
	if stage == 0:
		town = _whole()
		if player.flight.mode != Flight.Mode.FLY or not campaign.trouble("story") in ["", "siege"] or town.node == null or town.solids.is_empty() or campaign.place(town).length() > 5000.0: return ""
		go(1)
		if _stood < 0: _stood = _down_now().size()
		_ambush(int(what.foes))
		for i in 2: add("launcher", Unit.spot(frame, town.dir, -town.pad - 60.0 + i * (town.pad * 2.0 + 120.0), 0.0, town.height), Vector3.FORWARD, Unit.Team.RAIDERS, _coat()[0], _coat()[1]).level = Routes.grade()
		campaign.say("%s has seen you.   Bombs do the most damage" % town.title, 6.0)
		return ""
	if _fallen() < int(what.n): return ""
	player.law.forgive(player)
	var mine := int(what.by)
	if Powers.press(Galaxy.here, mine, town.title, _down_now()): campaign.say("%s has given up.   %s belongs to %s now" % [Powers.title(int(what.power)), Galaxy.now().title, String(Powers.ALL[mine].name).replace("The ", "the ")], 11.0)
	else: campaign.say("%s burns.   One more like this, and the whole planet changes hands" % town.title, 9.0)
	return "done"


## What has to happen before this step can begin.
func _held(else_: String) -> String:
	if campaign.trouble("story") != "": return "Not while there is other trouble.   Finish it, or fly away from it"
	return "Take off first" if player.flight.mode != Flight.Mode.FLY else else_


func _ambush(many: int, ace := "") -> void:
	var way := player.flight.vel.slide(Vector3.UP).normalized()
	if way.length() < 0.5: way = Vector3.FORWARD
	var hard := Routes.grade()
	for i in many:
		add_near("fighter", war.me() + way * 2600.0 + way.cross(Vector3.UP) * (i - (many - 1) * 0.5) * 220.0 + Vector3(0, 180, 0), -way, Unit.Team.RAIDERS, _coat()[0], _coat()[1]).level = hard
	if ace != "":
		_boss = add_near("ace", war.me() + way * 3000.0 + Vector3(0, 260, 0), -way, Unit.Team.RAIDERS, Color(0.05, 0.05, 0.06), Color(1.0, 0.75, 0.2))
		_boss.title = ace
		_boss.level = mini(1 + hard, 5)
		_boss.set_meta(&"paid", true)
		campaign.say("%s has found you" % ace, 5.0)
	for i in int(what.get("copters", 0)): _copter(war.me() + way * 2100.0 + way.cross(Vector3.UP) * (300.0 - i * 600.0), -way)
	for i in int(what.get("help", 0)): friends(1, Color(0.16, 0.18, 0.22), Color(1.0, 0.85, 0.4))


func _copter(p: Vector3, way: Vector3) -> void:
	add_near("copter", p, way).level = Routes.grade()


## One wave after the other. Each comes when the last one is beaten, and the ones you have beaten stay beaten.
func _waves(dt: float) -> String:
	var list: Array = what.list
	if stage == 0:
		if player.flight.mode != Flight.Mode.FLY or campaign.trouble("story") != "" or player.flight.altitude - maxf(player.flight.ground, 0.0) < 150.0: return ""
		go(1)
		_send_wave()
		return ""
	if left() > 0:
		_rest = 5.0
		return ""
	_rest -= dt
	if _rest > 0.0: return ""
	_rounds += 1
	note(func() -> void: _rounds -= 1)
	if _rounds >= list.size(): return "done"
	_send_wave()
	return ""


func _send_wave() -> void:
	var list: Array = what.list
	var n := foes.size()
	_ambush(int(list[_rounds]))
	if _rounds > 0: # the later ones bring heavier things
		var way := player.flight.vel.slide(Vector3.UP).normalized()
		if way.length() < 0.5: way = Vector3.FORWARD
		add_near("heavy", war.me() + way * 3200.0 + Vector3(0, 320, 0), -way).level = Routes.grade()
		if _rounds > 1: _copter(war.me() + way * 2300.0, -way)
	for u: Unit in foes.slice(n): war.toughen(u, _rounds * 0.5)
	_rest = 5.0
	campaign.say("Wave %d of %d" % [_rounds + 1, list.size()], 4.0)


## Guns first. While one of them stands, what they protect cannot be hurt.
func _strike() -> String:
	if spots.is_empty(): return "done"
	if stage == 0:
		if away(spots[0]) > 5500.0 or player.flight.mode != Flight.Mode.FLY or campaign.trouble("story") != "": return ""
		go(1)
		var high := Vector3(spots[0][0], spots[0][1], spots[0][2]).length() - frame.radius
		var at := func(x: float, z: float, h: float) -> Array: return Unit.spot(frame, spots[0], x, z, high + h)
		_aim = add(what.target, at.call(0.0, 0.0, 0.0), Vector3.FORWARD)
		_aim.spec = _aim.spec.duplicate()
		_aim.spec.hp = 400.0
		_aim.hp = 400.0
		_aim.safe = true
		_aim.set_meta(&"paid", true)
		var spin: Node3D = null
		for part: Array in Outposts._parts(what.target):
			var mi := MeshInstance3D.new()
			mi.mesh = part[0]
			if part[1]:
				if spin == null:
					spin = Node3D.new()
					spin.position = Vector3(0, 19.0, 0)
					_aim.add_child(spin)
				mi.rotation.x = 0.35
				spin.add_child(mi)
			else: _aim.add_child(mi)
		var guns := int(what.get("guns", 3))
		for i in guns:
			var a := TAU * i / guns + 0.6
			add(["launcher", "artillery", "tank", "stalker"][i % 4], at.call(sin(a) * 130.0, cos(a) * 130.0, 0.0), Vector3(sin(a), 0, cos(a)), Unit.Team.RAIDERS, _coat()[0], _coat()[1]).level = Routes.grade()
		for i in int(what.get("walkers", 0)): add("ogre", at.call(-240.0 + i * 480.0, -220.0, 0.0), Vector3.FORWARD, Unit.Team.RAIDERS, _coat()[0], _coat()[1]).level = Routes.grade()
		for i in int(what.get("copters", 0)): add("copter", at.call(-150.0 + i * 300.0, 200.0, 170.0), Vector3.FORWARD).level = Routes.grade()
		return ""
	if not is_instance_valid(_aim) or not _aim in war.units: # gone back to before you came
		stage = 0
		return ""
	if not _aim.alive: return "done"
	var safe := left() - 1 > 0
	if _aim.safe and not safe: campaign.say("Its guns are gone.   Bomb it", 5.0)
	_aim.safe = safe
	return ""


## A transport with something aboard. It runs, and it has company.
func _chase(dt: float) -> String:
	if stage == 0:
		if player.flight.mode != Flight.Mode.FLY or campaign.trouble("story") != "" or player.flight.altitude - maxf(player.flight.ground, 0.0) < 120.0: return ""
		go(1)
		_far_for = 0.0
		var way := player.flight.vel.slide(Vector3.UP).normalized()
		_aim = add_near("lifter", war.me() + way * 2600.0, way)
		_aim.title = String(what.name)
		_aim.flees = true
		_aim.spec = _aim.spec.duplicate()
		_aim.spec.fast = 92.0
		_aim.set_meta(&"paid", true)
		for i in int(what.get("foes", 2)): add_near("fighter", war.me() + way * 2500.0 + way.cross(Vector3.UP) * (i * 260.0 - 130.0) + Vector3(0, 150, 0), way).level = Routes.grade()
		for i in int(what.get("copters", 0)): _copter(war.me() + way * 2400.0 + way.cross(Vector3.UP) * (200.0 - i * 400.0), way)
		campaign.say("%s is running.   Do not lose it" % _aim.title, 6.0)
		return ""
	if not is_instance_valid(_aim) or not _aim in war.units:
		stage = 0
		return ""
	if not up(_aim): return "done"
	_far_for = _far_for + dt if _aim.pos.distance_to(war.me()) > 7000.0 else 0.0
	if _far_for > 6.0:
		campaign.say("%s got away.   There will be another" % _aim.title, 6.0)
		super.leave()
		_aim = null
		_log.clear()
		stage = 0
	return ""


func update(dt: float) -> String:
	rewound()
	for i in nodes.size():
		var show := away(spots[i]) < 16000.0
		(nodes[i] as Node3D).visible = show
		(lights[i] as Node3D).visible = show and not got[i]
		if show:
			stand(nodes[i], spots[i])
			stand(lights[i], spots[i], 260.0)
	if _delivered: return "done"
	var f := player.flight
	if f.mode == Flight.Mode.WRECKED or player.rewinding > 0.0: return ""
	var me := war.me()
	match String(what.do):
		"douse": return _douse(dt)
		"drop":
			town = _nearest()
			if f.mode == Flight.Mode.LANDED and f.vel.length() < 14.0 and campaign.place(town).distance_to(me) < town.pad * 1.3: return "done"
		"pick":
			var far := world(spots[0]).distance_to(me)
			if what.has("foes") and not _came and far < 3500.0:
				_came = true
				note(func() -> void: _came = false)
				_ambush(int(what.foes))
				campaign.say("You were not the only one listening to that beacon", 6.0)
			var still := f.mode == Flight.Mode.LANDED and f.vel.length() < 14.0 or f.hovering and f.altitude - f.ground < 45.0 and f.vel.length() < 14.0
			near_for = near_for + dt if far < 190.0 and still and left() == 0 else 0.0
			if near_for > 1.5: return "done"
		"scan":
			var i := _closest()
			if i < 0: return "done"
			if what.has("foes") and not _came and away(spots[i]) < 2500.0:
				_came = true
				note(func() -> void: _came = false)
				_ambush(int(what.foes))
			near_for = near_for + dt if away(spots[i]) < 420.0 else maxf(near_for - dt * 0.5, 0.0)
			if near_for > 2.5:
				near_for = 0.0
				got[i] = true
				note(func() -> void: got[i] = false)
				player.sound.chime(3 + got.count(true))
				war.fx.heard.append(["choir", world(spots[i]), 1.2])
				if not false in got: return "done"
		"dive":
			near_for = near_for + dt if f.mode == Flight.Mode.WATER and world(spots[0]).distance_to(me) < 190.0 else maxf(near_for - dt, 0.0)
			if near_for > 4.0: return "done"
		"giant":
			if (Galaxy.razed.get(Galaxy.here, {}) as Dictionary).has(Orbit.NUMBER) and (player.orbit == null or player.orbit.kind == "" or player.orbit.broke_at >= 0.0 or player.orbit.gone): return "done"
		"down":
			if stage == 0:
				if f.mode == Flight.Mode.FLY and campaign.trouble("story") == "" and f.altitude - maxf(f.ground, 0.0) > 150.0:
					go(1)
					_ambush(int(what.foes), String(what.get("ace", "")))
			elif left() == 0: return "done"
		"waves": return _waves(dt)
		"bombard": return _bombard()
		"visit":
			near_for = near_for + dt if _at_town(town) else 0.0
			if near_for > 1.0: return "done"
		"choose":
			for i in 2:
				if not _at_town(_goals[i]): continue
				var before := Powers.regard.duplicate()
				Powers.like(int(what.to[i]), 1.5)
				Powers.like(int(what.to[1 - i]), -1.0)
				missions._ledger(before)
				campaign.say("%s will remember this.   So will %s" % [Powers.ALL[int(what.to[i])].name, _power(1 - i)], 8.0)
				return "done"
		"strike": return _strike()
		"chase": return _chase(dt)
		"steal": _steal(dt)
		"race": _race(dt)
		"storm":
			var w := player.weather
			if w == null: return "done"
			if w.twist_left <= 0.0:
				_again -= dt
				if _again <= 0.0 and f.mode == Flight.Mode.FLY and near_for <= 0.0:
					_again = 8.0
					w.twist(3000.0)
			else:
				var at := w.twist_place()
				if f.mode == Flight.Mode.FLY and Vector2(at.x - me.x, at.z - me.z).length() < 330.0: near_for += dt
			if near_for > 5.0: return "done"
		"high":
			near_for = near_for + dt if f.altitude > _top() else maxf(near_for - dt, 0.0)
			if near_for > 3.0: return "done"
		"guard": return _guard()
	return ""


func _steal(dt: float) -> void:
	if not job.is_empty() and player.jobs.job == job: return
	_again -= dt
	if _again > 0.0 or not player.jobs.job.is_empty() or war.locals_hostile: return
	_again = 6.0
	var towns := _towns()
	towns.sort_custom(func(a: Campaign.Site, b: Campaign.Site) -> bool: return int(a.city) > int(b.city))
	if towns.size() < 2:
		_delivered = true # nowhere to steal from: she has it already
		return
	job = {"kind": "heist", "loot": "plans", "to": towns[0], "from": campaign.closest(towns[0], towns.slice(1), 1)[0], "pay": 0, "mission": self, "name": "Heist:  %s" % Missions.current().name, "say": ""}
	player.jobs.take(job)


## Through the rings, against the clock. Too late, and it begins again.
func _race(dt: float) -> void:
	if not job.is_empty() and player.jobs.job == job: return
	_again -= dt
	if _again > 0.0 or not player.jobs.job.is_empty() or campaign.trouble("story") != "": return
	_again = 5.0
	job = {"kind": "race", "from": town, "time": float(what.time), "seed": hash(id), "pay": 0, "mission": self, "name": String(Missions.current().get("name", "The race")), "say": ""}
	player.jobs.take(job)


## One slow ship on its way to town, and raiders who want it.
func _guard() -> String:
	var f := player.flight
	if stage == 0:
		if f.mode != Flight.Mode.FLY or campaign.trouble("story") != "" or f.altitude - maxf(f.ground, 0.0) < 100.0: return ""
		go(1)
		var way := (campaign.place(town) - war.me()).slide(Vector3.UP)
		if way.length() < 6000.0: way = f.vel.slide(Vector3.UP).normalized() * 9000.0 # out and round, when you are already there
		_goal = Unit.spot(frame, town.dir, 0.0, 0.0, 0.0)
		var ahead := f.vel.slide(Vector3.UP).normalized()
		ship = add_near("heavy", war.me() + ahead * 900.0 + Vector3(0, 60, 0), way.normalized(), Unit.Team.LOCALS, Color(0.62, 0.60, 0.54), Color(1.0, 0.75, 0.3))
		foes.erase(ship)
		pals.append(ship)
		ship.title = String(what.name)
		ship.hp = 900.0
		ship.leads = true
		ship.home = Unit.spot(frame, town.dir, 0.0, 0.0, town.height + 500.0)
		_since = war.clock
		_came = false
		campaign.say("%s is ahead of you.   Stay close, and keep the raiders off it" % ship.title, 7.0)
		return ""
	if not up(ship):
		campaign.say("%s went down.   Another captain says yes.   Try again" % what.name, 7.0)
		super.leave()
		stage = 0
		_log.clear()
		return ""
	var t := war.clock - _since
	if not _came and t > 9.0:
		_came = true
		note(func() -> void: _came = false)
		_ambush(int(what.foes))
	if t > 45.0 and left() == 0 and (t > 75.0 or ship.pos.distance_to(campaign.place(town)) < 2500.0): return "done"
	return ""


## Buildings are on fire that you did not light. They burn slowly, so there is time for a few trips to the sea.
func _douse(_dt: float) -> String:
	var fires := player.fires
	if not _lit:
		if town.node == null or town.solids.is_empty() or campaign.place(town).length() > 9000.0: return ""
		_lit = true
		_saved = 0
		fires.calm = 9.0
		fires._told = true
		var all := range(town.solids.size())
		all.shuffle()
		var n := 0
		for i: int in all:
			if n < int(what.n) and fires.light(town, i): n += 1
		fires.saved = 0
		campaign.say("%s is burning.   Fill up over the sea, then drop the water" % town.title, 8.0)
		return ""
	if not fires.fires.is_empty(): return ""
	if fires.saved > 0: return "done"
	_lit = false # it burned out by itself: another street has caught fire
	return ""
