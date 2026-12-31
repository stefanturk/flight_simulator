class_name Act
extends Node3D
## One act of the story. Whatever changes is written down with note(), so going back in time undoes it.

var story: Story
var player: Player
var war: War
var campaign: Campaign
var frame: PlanetFrame
var id := ""
var ready_ := false
var stage := 0 # 0: on your way there
var foes: Array[Unit] = []
var pals: Array[Unit] = []
var _log: Array = [] # [clock, how to undo it]


# ---- for each act to fill in
func begin() -> void: pass
func update(_dt: float) -> String: return ""
func marks() -> Array: return [] # [[place, name], ...]
func line() -> String: return "Story:  " + String(Story.ACTS[Story.number()].name)
func busy() -> bool: return stage > 0


## It is over, but what is left of it stays while you are near. False when it may go.
func rest(_dt: float) -> bool: return false


func crashed() -> void:
	story.again()


func leave() -> void:
	for u in foes: if is_instance_valid(u) and u in war.units: war.drop(u)
	foes.clear()
	for u in pals: if is_instance_valid(u) and u in war.units: war.drop(u)
	pals.clear()


func note(undo: Callable) -> void:
	_log.append([war.clock, undo])


## Call first in update().
func rewound() -> void:
	while not _log.is_empty() and float(_log[-1][0]) > war.clock + 0.001: ((_log.pop_back() as Array)[1] as Callable).call()
	foes = foes.filter(func(u: Variant) -> bool: return is_instance_valid(u) and u in war.units)


func go(to: int) -> void:
	var was := stage
	stage = to
	note(func() -> void: stage = was)


func up(u: Variant) -> bool: # still fighting
	return is_instance_valid(u) and u in war.units and (u as Unit).alive and (u as Unit).falling < 0.0


func left() -> int:
	return foes.filter(up).size()


func world(p: Array) -> Vector3:
	return frame.to_world(p[0], p[1], p[2])


func away(p: Array) -> float:
	return world(p).distance_to(war.me())


func add(kind: String, at: Array, way: Vector3, team := Unit.Team.RAIDERS, paint := Campaign.RAIDER, glow := Campaign.RAIDER_GLOW) -> Unit:
	var u := war.add(kind, team, at, way, paint, glow)
	foes.append(u)
	return u


## An enemy or friend at a place in the world around you.
func add_near(kind: String, p: Vector3, way: Vector3, team := Unit.Team.RAIDERS, paint := Campaign.RAIDER, glow := Campaign.RAIDER_GLOW) -> Unit:
	p.y = maxf(p.y, maxf(player.flight.ground, 0.0) + 260.0)
	var d := frame.dir_to_planet(p + Vector3(0, frame.radius, 0))
	return add(kind, [float(d.x), float(d.y), float(d.z)], way, team, paint, glow)


## Flat, open land some way from a town: [direction, height].
func meadow(from: Array, near: float, far: float, clear := 2600.0, room := 160.0) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = Galaxy.here * 77 + hash(id)
	var best := -1e12
	var pick := []
	for go_ in 4:
		var spots := []
		var ask := PackedVector3Array()
		for i in 19:
			var a := rng.randf() * TAU
			var d := rng.randf_range(near, far)
			var p := Unit.spot(frame, from, sin(a) * d, cos(a) * d, 0.0)
			PlanetFrame._normalize(p)
			spots.append(p)
			for o: Vector2 in [Vector2.ZERO, Vector2(room, 0), Vector2(-room, 0), Vector2(0, room), Vector2(0, -room)]:
				var q := Unit.spot(frame, p, o.x, o.y, 0.0)
				PlanetFrame._normalize(q)
				ask.append(Vector3(q[0], q[1], q[2]))
		var h := await campaign._probe(ask)
		for i in spots.size():
			var g := h.slice(i * 5, i * 5 + 5)
			var low := g[0]
			var high := g[0]
			for x in g:
				low = minf(low, x)
				high = maxf(high, x)
			var score := -(high - low) - (4000.0 if low < 6.0 else 0.0)
			for s in campaign.sites: score -= maxf(clear + s.pad - campaign._apart(s.dir, spots[i]), 0.0)
			if player.outposts: for x in player.outposts.posts: score -= maxf(2200.0 - campaign._apart(x.dir, spots[i]), 0.0) # not to be mistaken for theirs
			if score > best:
				best = score
				pick = [spots[i], g[0]]
		if best > -14.0: break
	return pick


## A tall thin light, to be seen from far away.
func beacon(high := 420.0, glow := Color(1.0, 0.72, 0.2), wide := 1.6) -> MeshInstance3D:
	var n := Ancient.beam(high, wide, glow, 0.4)
	add_child(n)
	return n


func stand(n: Node3D, p: Array, lift := 0.0, turn := 0.0) -> void:
	var w := world(p)
	var u := (w + Vector3(0, frame.radius, 0)).normalized()
	n.transform = Transform3D(Basis(Quaternion(Vector3.UP, u)) * Basis(Vector3.UP, turn), w + u * lift)


## Something fixed to a bigger thing: put it at p in the world.
func carry(u: Unit, p: Vector3, rot: Basis) -> void:
	var r := p + Vector3(0, frame.radius, 0)
	var d := frame.dir_to_planet(r.normalized())
	var far := r.length()
	u.at = [float(d.x) * far, float(d.y) * far, float(d.z) * far]
	u._pr = frame.basis().transposed() * rot
	u.pos = p
	if not u.alive: u.position = p


func landed_at(s: Campaign.Site) -> bool:
	return player.flight.mode == Flight.Mode.LANDED and campaign.place(s).length() < s.pad + 260.0


## Friends who come to help, from behind you.
func friends(many: int, paint: Color, glow: Color) -> void:
	var back := -player.flight.vel.slide(Vector3.UP).normalized()
	if back.length() < 0.5: back = Vector3.BACK
	for i in many:
		var u := add_near("fighter", war.me() + back * (500.0 + i * 60.0) + back.cross(Vector3.UP) * (i - many * 0.5) * 130.0 + Vector3(0, 120, 0), -back, Unit.Team.LOCALS, paint, glow)
		u.level = 2
		foes.erase(u) # nothing to shoot down
		pals.append(u)
