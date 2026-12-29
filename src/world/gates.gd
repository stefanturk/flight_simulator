class_name Gates
extends Node3D
## Nine old stone rings hanging in the air. Fly through all of them in order, from either end, before the light
## runs out, and they wake: a key, a blueprint and money. Enough keys show the way to a world that is on no map.

const COUNT := 9
const IN := 66.0
const OUT := 104.0
const DEEP := 15.0
const STRIDE := 850.0
const TIME := 9.0 # seconds from one gate to the next
const BLOCKS := 12

var frame: PlanetFrame
var campaign: Campaign
var at: Array = [] # planet space, 64-bit
var axes: Array[Basis] = [] # planet space, z along the course
var gaps: Array = [] # for each gate, which blocks are missing
var next := -1 # the gate to fly through now, -1 when nothing is going on
var passed := 0
var way := 1
var left := 0.0
var open := false
var _rings: Array[MeshInstance3D] = []
var _beams: Array[MeshInstance3D] = []
var _was: Array[Vector3] = []
var _lit := PackedFloat32Array()
var _told := false
signal finished


func setup(c: Campaign, star: Galaxy.Star) -> void:
	campaign = c
	frame = c.frame
	var rng := RandomNumberGenerator.new()
	rng.seed = star.seed_ * 17 + 3
	open = Galaxy.taken.get(star.number, {}).has("Gates")
	var here := [frame.ey[0], frame.ey[1], frame.ey[2]]
	var small := clampf(frame.radius / 40000.0, 0.5, 1.0)
	var best := 1e9
	var flat: Array = []
	var high := PackedFloat32Array()
	for go in 6: # over the lowest land or sea we can find, not over the mountains
		var a := rng.randf() * TAU
		var from := Vector2(cos(a), sin(a)) * rng.randf_range(3500.0, 7000.0) * small
		var on := Vector2.from_angle(a + rng.randf_range(0.7, 1.4) * (1.0 if rng.randf() < 0.5 else -1.0))
		var side := Vector2(-on.y, on.x)
		var spots: Array = []
		var ask := PackedVector3Array()
		var bend := rng.randf_range(0.8, 1.3)
		for i in COUNT:
			var p := from + on * STRIDE * i + side * sin(i * bend) * 270.0
			spots.append(p)
			var q := _spot(here, p, 0.0)
			PlanetFrame._normalize(q)
			ask.append(Vector3(q[0], q[1], q[2]))
		var h := await c._probe(ask)
		var top := 0.0
		for i in COUNT: top = maxf(top, h[i])
		if top < best:
			best = top
			flat = spots
			high = h
	var wave := rng.randf_range(0.7, 1.1)
	for i in COUNT:
		var ground := 0.0
		for j in range(maxi(i - 1, 0), mini(i + 2, COUNT)): ground = maxf(ground, high[j])
		at.append(_spot(here, flat[i], ground + 330.0 + sin(i * wave) * 110.0))
	for i in COUNT:
		var a: Array = at[maxi(i - 1, 0)]
		var b: Array = at[mini(i + 1, COUNT - 1)]
		var z := Vector3(b[0] - a[0], b[1] - a[1], b[2] - a[2]).normalized()
		var y := Vector3(at[i][0], at[i][1], at[i][2]).normalized().slide(z).normalized()
		axes.append(Basis(y.cross(z), y, z))
	_build(rng)


func _spot(here: Array, p: Vector2, h: float) -> Array:
	return Unit.spot(frame, here, p.x, p.y, h)


func _build(rng: RandomNumberGenerator) -> void:
	var glow := Color(1.0, 0.62, 0.22)
	var mat := Ancient.stone(glow)
	for i in COUNT:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var gone := {}
		for g in rng.randi_range(0, 3): gone[rng.randi() % BLOCKS] = true
		gaps.append(gone)
		for b in BLOCKS:
			if gone.has(b): continue
			var slip := rng.randf_range(-3.0, 3.0)
			Ancient.block(st, IN + slip, OUT + slip * 2.0, DEEP + rng.randf_range(-2.0, 1.5), TAU * (b + 0.015) / BLOCKS, TAU * (b + 0.985) / BLOCKS, rng.randf())
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = mat
		add_child(m)
		_rings.append(m)
		var l := Ancient.beam(2600.0, 6.0, glow)
		add_child(l)
		_beams.append(l)
		_was.append(Vector3.INF)
		_lit.append(0.0)


func mark() -> Vector3:
	return _rings[next].position


## Is this point, in a gate's own space, inside its stone?
func solid(i: int, l: Vector3, grow := 0.0) -> bool:
	if absf(l.z) > DEEP + grow: return false
	var r := Vector2(l.x, l.y).length()
	if r < IN - grow or r > OUT + grow: return false
	return not gaps[i].has(int(fposmod(atan2(l.y, l.x), TAU) / TAU * BLOCKS) % BLOCKS)


func update(dt: float, player: Player) -> void:
	var b := frame.basis()
	var me := Vector3(0, player.flight.altitude, 0)
	var flying := player.flight.mode != Flight.Mode.WRECKED and player.rewinding <= 0.0
	var near := 1e9
	for i in COUNT:
		var n := _rings[i]
		n.basis = b * axes[i]
		n.position = frame.to_world(at[i][0], at[i][1], at[i][2])
		var far := n.position.distance_to(me)
		near = minf(near, far)
		n.visible = far < 20000.0
		var up := (n.position + Vector3(0, frame.radius, 0)).normalized()
		_beams[i].position = n.position + up * (1300.0 + OUT)
		_beams[i].basis = Basis(Quaternion(Vector3.UP, up)) if up.y > -0.99 else Basis.IDENTITY
		# which ones shine: all when woken, both ends while waiting, and on a run those behind you and the next
		var want := 0.10
		var ray := 0.0
		if open:
			want = 3.0
			ray = 1.6
		elif next < 0:
			if i == 0 or i == COUNT - 1:
				want = 2.2
				ray = 2.0
		elif i == next:
			want = 5.0
			ray = 3.0
		elif (next - i) * way > 0: want = 3.0
		_lit[i] = lerpf(_lit[i], want, 1.0 - exp(-4.0 * maxf(dt, 0.001)))
		n.set_instance_shader_parameter(&"lit", _lit[i])
		_beams[i].visible = ray > 0.0 and far < 60000.0
		_beams[i].set_instance_shader_parameter(&"lit", ray)
		var l := n.basis.transposed() * (me - n.position)
		if flying and far < 400.0:
			if solid(i, l, 1.8):
				player.flight.wreck("Hit an old gate")
				_was[i] = Vector3.INF
				return
			var o := _was[i]
			if o != Vector3.INF and signf(o.z) != signf(l.z) and absf(o.z - l.z) < 60.0 and Vector2(l.x, l.y).length() < IN + 2.0: _through(i, player)
			_was[i] = l
		else: _was[i] = Vector3.INF
	if not _told and not open and near < 5000.0:
		_told = true
		campaign.say("Old gates.  Start at a pillar of light, fly through all nine:  150 credits, a blueprint and a key", 10.0)
	if next >= 0:
		if player.rewinding > 0.0: left = TIME + 7.0 # time to come round again
		elif flying: left -= dt
		if left <= 0.0:
			next = -1
			passed = 0
			campaign.say("The gates go dark", 4.0)


func _through(i: int, player: Player) -> void:
	if open: return
	if next < 0:
		if i != 0 and i != COUNT - 1: return
		way = 1 if i == 0 else -1
		passed = 0
	elif i != next: return
	passed += 1
	left = TIME
	player.flight.fuel = 1.0 # every gate fills the afterburner
	player.earn(5 if passed < COUNT else 150, "Gate %d" % passed if passed < COUNT else "All nine gates")
	player.sound.chime(passed)
	if passed == COUNT:
		open = true
		next = -1
		finished.emit()
		return
	next = i + way
