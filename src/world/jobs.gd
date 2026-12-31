class_name Jobs
extends Node3D
## Small jobs that towns offer: follow somebody to a raid, carry a parcel, fly a course, hunt down a raider. The big ones are in heist.gd.
## One at a time. Nothing is lost when one goes wrong; the town simply asks again.

const RINGS := 8
const RING := 30.0
# Raiders with a price on their head. Each wants another way of fighting. What is in "spec" goes over the ace's own.
const WANTED := {
	"slip": {"say": "Throws flares at every missile and turns on a coin.  Use your guns", "pay": 260, "flares": 4, "spec": {"hp": 130.0, "g": 9.4}},
	"fast": {"say": "The fastest thing in this sky.  Cut the corner, or save your afterburner", "pay": 280, "flares": 1, "spec": {"hp": 100.0, "fast": 275.0, "slow": 135.0, "g": 8.0}},
	"gang": {"say": "Never flies alone.  Three guns fly beside them", "pay": 340, "flares": 2, "spec": {"hp": 140.0}, "friends": 3},
	"iron": {"say": "Flies behind thick plates.  Bring something heavy, and time", "pay": 320, "flares": 1, "spec": {"hp": 420.0, "fast": 190.0, "g": 6.2}},
}

var player: Player
var job := {} # {kind, name, say, pay, ...}; empty when there is none
var left := 0.0 # seconds, or 0 for as long as you like
var leader: Unit
var prey: Unit
var rings: Array = [] # [planet place, node]
var next := 0
var heist: Heist
var _remind := 70.0
var _last := Vector3.ZERO
static var _mat: StandardMaterial3D
static var _mat_next: StandardMaterial3D


func setup(p: Player) -> void:
	player = p


## What a town offers today.
func offers(s: Campaign.Site) -> Array:
	var out := player.missions.offers() if player.missions else []
	if not job.is_empty():
		return out + [{"what": "drop_job", "name": "Give up your job", "say": String(job.name) + ".  Nothing happens if you do", "cost": 0, "sold": false, "shelf": 5}]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(s.title) + Shop.stage() * 31 + Galaxy.jobs_done * 101
	var c := player.campaign
	var posts := player.outposts.posts.filter(func(x: Outposts.Post) -> bool: return not x.gone and c._apart(x.dir, s.dir) < 26000.0) if player.outposts else []
	if not posts.is_empty():
		posts.sort_custom(func(a: Outposts.Post, b: Outposts.Post) -> bool: return c._apart(a.dir, s.dir) < c._apart(b.dir, s.dir))
		var x: Outposts.Post = posts[rng.randi() % mini(posts.size(), 2)]
		var called := Campaign.make_name(rng)
		out.append({"kind": "raid", "post": x, "leader": called, "name": "Fly with %s" % called, "say": "Follow the squadron and bomb a %s together" % String(Outposts.NAMES[x.kind]).to_lower(), "pay": 200})
	var towns := c.sites.filter(func(t: Campaign.Site) -> bool: return t != s and t.kind == "base" and t.form in ["", "peak"])
	if not towns.is_empty() and not c.war.locals_hostile:
		towns = c.closest(s, towns)
		var t: Campaign.Site = towns[rng.randi() % towns.size()]
		var km := c._apart(s.dir, t.dir) / 1000.0
		out.append({"kind": "parcel", "to": t, "time": 60.0 + km * 9.0, "name": "Parcel for %s" % t.title, "say": "%.0f km, land there in %d seconds" % [km, int(60.0 + km * 9.0)], "pay": int(110 + km * 2.0)})
	out.append({"kind": "race", "from": s, "time": 75.0, "seed": rng.randi(), "name": "The %s course" % s.title, "say": "%d rings in 75 seconds.  The clock starts at the first" % RINGS, "pay": 130})
	var bad := {"kind": "hunt", "from": s, "angle": rng.randf() * TAU, "name": "Wanted: %s" % Campaign.make_name(rng)}
	bad.sort = WANTED.keys()[posmod(hash(bad.name), WANTED.size())]
	out.append(bad.merged({"say": WANTED[bad.sort].say, "pay": WANTED[bad.sort].pay}))
	var big_ones := out.filter(func(o: Dictionary) -> bool: return o.has("what"))
	out = out.filter(func(o: Dictionary) -> bool: return not o.has("what"))
	while out.size() > 3: out.remove_at(rng.randi() % out.size())
	var big := Heist.offer(player, s, rng)
	if not big.is_empty():
		big.rare = true
		out.push_front(big)
	for o: Dictionary in out: # they pay more farther out, where everything is harder
		o.pay = clampi(int(int(o.pay) * [1.0, 1.25, 1.5, 1.8][Routes.grade() - 1] / 10.0) * 10, 110, 1000)
		o.merge({"what": "job", "cost": 0, "sold": false, "shelf": 5, "tag": "Pays %s%s" % [Powers.pays(int(o.pay)), " and its drawings" if o.has("plane") else ""]})
	return big_ones + out


func take(o: Dictionary) -> void:
	drop()
	job = o
	left = float(o.get("time", 0.0))
	match String(o.kind):
		"raid":
			var x: Outposts.Post = o.post
			var me := player.frame.up_dir()
			for i in 3:
				var at := Unit.spot(player.frame, [float(me.x), float(me.y), float(me.z)], 90.0 + i * 45.0, -500.0 + i * 60.0, player.flight.ground + 260.0 + i * 15.0)
				var u := player.war.add("fighter", Unit.Team.LOCALS, at, Vector3.FORWARD, player.campaign.paint, player.campaign.accent)
				u.level = 3
				u.leads = true
				u.home = Unit.spot(player.frame, x.dir, 0.0, 0.0, x.height + 420.0)
				(o.get_or_add("squad", []) as Array).append(u)
				if i == 0: leader = u
		"race": _lay_course(o)
		"heist":
			heist = Heist.new()
			add_child(heist)
			heist.setup(player, o)
		"hunt":
			var s: Campaign.Site = o.from
			var a: float = o.angle
			var at := Unit.spot(player.frame, s.dir, sin(a) * 6500.0, cos(a) * 6500.0, s.height + 900.0)
			prey = player.war.add("ace", Unit.Team.RAIDERS, at, Vector3.FORWARD, Color(0.05, 0.05, 0.06), Campaign.RAIDER_GLOW)
			prey.level = 3
			prey.set_meta(&"paid", true) # the reward is the job's
			var sort: Dictionary = WANTED[o.get("sort", "slip")]
			prey.spec = prey.spec.duplicate()
			prey.spec.merge(sort.spec, true)
			prey.hp = prey.spec.hp
			prey.spec.erase("plain")
			player.war.toughen(prey)
			prey.flares = sort.flares
			prey.flares_most = sort.flares
			for i in int(sort.get("friends", 0)):
				var g := player.war.add("fighter", Unit.Team.RAIDERS, Unit.spot(player.frame, at, -140.0 + i * 140.0, 160.0, s.height + 860.0), Vector3.FORWARD, Campaign.RAIDER, Campaign.RAIDER_GLOW)
				g.level = 2
				g.flares = 1
				g.flares_most = 1
				(o.get_or_add("gang", []) as Array).append(g)


func _lay_course(o: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(o.seed)
	var s: Campaign.Site = o.from
	var d := rng.randf() * TAU
	var p := Vector2.from_angle(d) * minf(s.pad + 4200.0, player.frame.radius * 0.5) # out in the open, well away from the town
	var spots := []
	var ask := PackedVector3Array()
	for i in RINGS:
		var q := Unit.spot(player.frame, s.dir, p.x, p.y, 0.0)
		PlanetFrame._normalize(q)
		spots.append(q)
		ask.append(Vector3(q[0], q[1], q[2]))
		d += rng.randf_range(-0.65, 0.65)
		p += Vector2.from_angle(d) * rng.randf_range(850.0, 1150.0)
	var h := await player.campaign._probe(ask)
	if job != o: return # given up in the meantime
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mat.albedo_color = Color(0.35, 0.55, 0.6)
		_mat_next = _mat.duplicate()
		_mat_next.albedo_color = Color(0.25, 1.25, 0.95)
	var high := NAN
	for i in RINGS:
		var want := maxf(h[i], 0.0) + rng.randf_range(90.0, 210.0)
		high = want if is_nan(high) else maxf(clampf(want, high - 170.0, high + 170.0), maxf(h[i], 0.0) + 60.0)
		var r := player.frame.radius + high
		var n := MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = RING - 1.6
		t.outer_radius = RING + 1.6
		t.rings = 48
		t.ring_segments = 10
		n.mesh = t
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		rings.append([[spots[i][0] * r, spots[i][1] * r, spots[i][2] * r], n])


var _kept := false # you delivered what you stole

## Ends the job. Nothing is taken from you.
func drop() -> void:
	for r: Array in rings: (r[1] as Node3D).queue_free()
	rings.clear()
	next = 0
	for u: Variant in (job.get("squad", []) as Array): if is_instance_valid(u) and u in player.war.units: (u as Unit).home = (u as Unit).at.duplicate()
	if is_instance_valid(prey) and prey in player.war.units and prey.alive:
		player.war.drop(prey)
		for u: Variant in (job.get("gang", []) as Array): if is_instance_valid(u) and u in player.war.units: player.war.drop(u)
	if heist:
		heist.leave(_kept)
		heist = null
		player.take_gear()
	leader = null
	prey = null
	job = {}
	left = 0.0


func _done() -> void:
	var pay := int(job.pay) * Powers.double()
	var called := String(job.name)
	var tale: Act = job.get("story", job.get("mission"))
	if heist: heist.finish()
	_kept = true
	drop()
	_kept = false
	Galaxy.jobs_done += 1
	if tale:
		tale.delivered()
		return
	player.earn(pay, called)
	player.sound.chime(9)
	player.campaign.say("Job done:  %s" % called, 6.0)


## You started over: whatever you were stealing is back where it was.
func crashed() -> void:
	if heist and heist.stage == Heist.AWAY and (job.has("story") or job.has("mission")): # the plans go back to their tower
		var o := job
		take(o)
	elif heist and heist.stage == Heist.AWAY: _failed("They got it back.  Somebody will ask again")
	elif heist: # everything still stands
		var o := job
		take(o)


func _failed(why: String) -> void:
	drop()
	player.campaign.say(why, 6.0)


## Where the job wants you: {at, name} in the world around you, or nothing.
func mark() -> Dictionary:
	if job.is_empty(): return {}
	match String(job.kind):
		"heist": return heist.mark() if not (job.has("story") and heist.stage == Heist.AWAY) else {}
		"raid":
			var x: Outposts.Post = job.post
			var goal := player.outposts.place(x) + Vector3(0, 40, 0)
			if is_instance_valid(leader) and leader.alive and goal.length() > 6000.0: return {"at": leader.pos + Vector3(0, 12, 0), "name": "Follow %s" % job.leader}
			return {"at": goal, "name": Outposts.NAMES[x.kind]}
		"parcel": return {"at": player.campaign.place(job.to) + Vector3(0, 60, 0), "name": (job.to as Campaign.Site).title}
		"race": return {"at": _ring(next), "name": "Ring %d of %d" % [next + 1, RINGS]} if next < rings.size() else {}
		"hunt": return {"at": prey.pos + Vector3(0, 12, 0), "name": String(job.name).trim_prefix("Wanted: ")} if is_instance_valid(prey) else {}
	return {}


func _ring(i: int) -> Vector3:
	var p: Array = rings[i][0]
	return player.frame.to_world(p[0], p[1], p[2])


func line() -> String:
	if job.is_empty(): return ""
	if heist: return heist.line()
	var t := String(job.name)
	if left > 0.0 and (job.kind != "race" or next > 0): t += "     %d:%02d" % [int(left) / 60, int(left) % 60]
	return t


func update(dt: float) -> void:
	_hints(dt)
	var me := player.war.me()
	if job.is_empty() or dt == 0.0:
		_last = me
		return
	if left > 0.0 and (job.kind != "race" or next > 0):
		left -= dt
		if left <= 0.0:
			_failed("Too late.  They will ask again")
			return
	match String(job.kind):
		"heist": if heist.update(dt) == "done": _done()
		"raid":
			if (job.post as Outposts.Post).gone: _done()
		"parcel":
			var s: Campaign.Site = job.to
			if player.flight.mode == Flight.Mode.LANDED and player.flight.vel.length() < 14.0 and player.campaign.place(s).distance_to(me) < s.pad * 1.3: _done()
		"hunt":
			if not is_instance_valid(prey) or not prey in player.war.units: _failed("They got away")
			elif not prey.alive or prey.falling >= 0.0: _done()
		"race":
			for i in rings.size():
				var n: MeshInstance3D = rings[i][1]
				var at := _ring(i)
				n.visible = i >= next and at.length() < 14000.0
				n.material_override = _mat_next if i == next else _mat
				var to := (_ring(i + 1) - at) if i < rings.size() - 1 else (at - _ring(i - 1))
				if i > 0: to = to.normalized() + (at - _ring(i - 1)).normalized()
				n.transform = Transform3D(Basis(Quaternion(Vector3.UP, to.normalized())), at)
			if next < rings.size() and Geometry3D.get_closest_point_to_segment(_ring(next), _last, me).distance_to(_ring(next)) < RING + 4.0:
				next += 1
				player.sound.chime(next)
				if next == rings.size(): _done()
	_last = me


## Now and then the radio tells you where something is going on.
func _hints(dt: float) -> void:
	var c := player.campaign
	if c == null or not Galaxy.keep: return
	_remind -= dt
	if _remind > 0.0 or c.said_for > 0.0 or c.raid() != null or player.law.wanted or player.war.nearest_foe(4000.0) != null: return
	_remind = randf_range(150.0, 230.0)
	var all := Powers.tips()
	if not all.is_empty(): c.say("Radio:  " + String(all.pick_random()), 8.0)
