class_name WorldSound
extends Node3D
## Everything you hear from the world around you, each where it really is: left or right, near or far, and higher when it
## comes at you than when it leaves. Sirens, trains, jets, tanks, boats, missiles, fires, towns and the sea go on for as
## long as they are there; bangs and horns play once.

## how many at once, full loudness within so many metres, not heard beyond, how loud
const LOOPS := {
	"siren": [2, 130.0, 3600.0, 0.42],
	"siren_2": [2, 110.0, 3000.0, 0.34],
	"train_run": [2, 42.0, 2200.0, 0.95],
	"jet": [3, 48.0, 2600.0, 0.85],
	"diesel": [2, 34.0, 1300.0, 0.7],
	"rotor": [2, 52.0, 2100.0, 0.9],
	"rocket": [2, 55.0, 2400.0, 0.9],
	"fire": [1, 60.0, 1500.0, 0.75],
	"city": [1, 170.0, 2600.0, 0.42],
	"surf": [1, 26.0, 700.0, 0.55]}
const SOUND := 620.0 # metres a second: slower than real planes allow for, so passing things still swoop
const ONCE := 14

class Voice:
	var p: AudioStreamPlayer3D
	var kind := ""
	var id: Variant = null # what it belongs to now
	var gain := 0.0
	var at := Vector3.ZERO
	var follow := Callable() # for sounds that move with something
	var loud := 1.0
	var pitch := 1.0
	var vel := Vector3.ZERO

var war: War
var player: Player
var air := 1.0
var _loops: Array[Voice] = []
var _once: Array[Voice] = []
var _late: Array = [] # bangs far away reach you later: [seconds, what, where, loudness, what it follows]
static var _streams := {}


func _ready() -> void:
	for k: String in LOOPS:
		var s: AudioStreamWAV = (load("res://assets/sounds/%s.wav" % k) as AudioStreamWAV).duplicate()
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = int(s.get_length() * s.mix_rate)
		for i in int(LOOPS[k][0]):
			var v := _voice(LOOPS[k][1], LOOPS[k][2])
			v.kind = k
			v.p.stream = s
			_loops.append(v)
	for i in ONCE: _once.append(_voice(200.0, 4500.0))


func _voice(near: float, far: float) -> Voice:
	var v := Voice.new()
	v.p = AudioStreamPlayer3D.new()
	v.p.bus = &"Outside"
	v.p.unit_size = near
	v.p.max_distance = far
	v.p.max_db = 0.0
	v.p.attenuation_filter_cutoff_hz = 3200.0 # far away only the low part is left
	v.p.panning_strength = 1.4
	add_child(v.p)
	return v


## Something happens once, at a place. `follow` gives its place later on, if it moves.
func play(what: String, at: Vector3, loud: float, follow := Callable()) -> void:
	var far := at.distance_to(war.me())
	if far > 5200.0: return
	if far > 350.0 and (what.begins_with("explosion") or what in ["crash", "boom_far", "collapse", "bomb", "blast_huge", "flak", "hammer", "stomp"]):
		_late.append([minf(far / 900.0, 4.0), what, at, loud, follow])
	else: _start(what, at, loud, follow)


func _start(what: String, at: Vector3, loud: float, follow: Callable) -> void:
	var pick: Voice = null
	for v in _once:
		if not v.p.playing:
			pick = v
			break
		if pick == null or v.gain < pick.gain: pick = v
	var heard := loud / (1.0 + at.distance_to(war.me()) / 260.0)
	if pick.p.playing and heard < pick.gain: return # everything playing now is louder
	if not _streams.has(what): _streams[what] = load("res://assets/sounds/%s.%s" % [what, "ogg" if what.begins_with("splash_") else "wav"])
	pick.gain = heard
	pick.kind = what
	pick.at = at
	pick.follow = follow
	pick.vel = Vector3.ZERO
	pick.pitch = randf_range(0.97, 1.03) if what in ["train", "airraid"] else randf_range(0.86, 1.16)
	pick.p.stream = _streams[what]
	pick.p.volume_linear = minf(loud * 0.85, 1.6)
	pick.p.max_distance = 4500.0 if loud < 1.9 else 9000.0
	pick.p.position = at
	pick.p.pitch_scale = pick.pitch
	pick.p.play()


## How much higher something sounds while you and it come closer.
static func shift(rel: Vector3, moving: Vector3) -> float:
	var close := -moving.dot(rel / maxf(rel.length(), 1.0))
	return clampf((SOUND + close * 0.5) / maxf(SOUND - close * 0.5, 60.0), 0.6, 1.65)


## Everything there is to hear: kind -> [[what it is, where, its speed, loudness, pitch], ...]
func sources() -> Dictionary:
	var out := {}
	for k: String in LOOPS: out[k] = []
	if player.parked: return out # at a shop it is quiet
	var me := war.me()
	for u in war.units:
		if not u.alive or u.falling >= 0.0 or u.spec.has("inert") or u.pos.distance_squared_to(me) > 1.3e7: continue
		if u.team == Unit.Team.POLICE:
			out["siren" if u.get_instance_id() % 2 == 0 else "siren_2"].append([u, u.pos, u.vel, 1.0, 0.92 + 0.045 * (Galaxy.here % 5)])
		match u.spec.move:
			"air" when u.spec.has("rotor"): out.rotor.append([u, u.pos, u.vel, 1.0, 1.0 if not u.spec.has("carries") else 0.74])
			"air", "friend": if u.team != Unit.Team.YOU: out.jet.append([u, u.pos, u.vel, 1.0 if u.kind != "heavy" else 1.3, 1.0 if u.kind != "heavy" else 0.72])
			"land", "sea": out.diesel.append([u, u.pos, u.vel, 1.0 if u.spec.move == "land" else 1.3, 1.15 if u.spec.move == "land" else 0.8])
	if player.rail:
		for t in player.rail.trains:
			if t.dead >= 0.0: continue
			var best := Vector3(0, -1e6, 0)
			for p in t.at: if p.distance_squared_to(me) < best.distance_squared_to(me): best = p
			if best.y > -1e5: out.train_run.append([t, best, -t.cars[0].basis.z * t.speed, clampf(t.speed / 40.0, 0.08, 1.0), 0.55 + 0.45 * clampf(t.speed / 62.0, 0.0, 1.2)])
	if player.story and player.story.act and "cars" in player.story.act: # the armoured train
		var best := Vector3(0, -1e6, 0)
		var go := Vector3.ZERO
		for c: Node3D in player.story.act.cars:
			if is_instance_valid(c) and c.visible and c.position.distance_squared_to(me) < best.distance_squared_to(me):
				best = c.position
				go = -c.basis.z.normalized() * 60.0
		if best.y > -1e5: out.train_run.append([player.story.act, best, go, 1.0, 0.85])
	if war.orbit and war.orbit.whole() and war.orbit.body: # it hums from far away
		var o := war.orbit.place()
		var near := o.move_toward(me, minf(war.orbit.body.reach * 0.8, maxf(o.distance_to(me) - 60.0, 0.0)))
		out.diesel.append([war.orbit, near, Vector3.ZERO, 2.4, 0.42])
	for m in war.missiles:
		if m.team != Unit.Team.YOU and not m.wet: out.rocket.append([m, m.pos, m.vel, 1.0, 1.0])
	if player.fires:
		for f in player.fires.fires: if f.site.node: out.fire.append([f, player.fires._place(f), Vector3.ZERO, 1.0, 1.0])
	if player.campaign:
		for s in player.campaign.sites:
			if s.kind == "base" and s.node and s.form != "sunken": out.city.append([s, s.node.position, Vector3.ZERO, 1.0 if s.city else 0.5, 1.0])
	if player.flight.ground < player.flight.water - 1.0 and player.flight.mode != Flight.Mode.WATER:
		out.surf.append(["sea", Vector3(0, player.flight.water, 0), player.flight.vel, 1.0, 1.0])
	return out


func update(dt: float, moved: Vector3) -> void:
	var me := war.me()
	var own := player.flight.vel if player.flight.mode != Flight.Mode.WRECKED else Vector3.ZERO
	var open := clampf(air * 2.5, 0.2, 1.0) * (1.0 - player.flight.warp)
	for i in range(_late.size() - 1, -1, -1):
		_late[i][0] -= dt
		_late[i][2] -= moved
		if _late[i][0] <= 0.0:
			var x: Array = _late.pop_at(i)
			_start(x[1], x[2], x[3], x[4])
	var all := sources()
	for k: String in LOOPS:
		var list: Array = all[k]
		if list.size() > 1: list.sort_custom(func(a: Array, b: Array) -> bool: return (a[1] as Vector3).distance_squared_to(me) < (b[1] as Vector3).distance_squared_to(me))
		var most: int = LOOPS[k][0]
		var free: Array = []
		for i in mini(list.size(), most): if (list[i][1] as Vector3).distance_to(me) < float(LOOPS[k][2]): free.append(list[i])
		for v in _loops:
			if v.kind != k or v.id == null: continue
			var mine: Array = []
			for x: Array in free: if is_same(x[0], v.id): mine = x
			if mine.is_empty(): v.id = null # it is gone, or others are nearer now: fades out where it was
			else:
				free.erase(mine)
				_take(v, mine)
		for v in _loops:
			if v.kind != k: continue
			if v.id == null and v.gain < 0.02 and not free.is_empty():
				var x: Array = free.pop_front()
				v.id = x[0]
				_take(v, x)
				v.p.position = v.at
				v.p.play(randf() * v.p.stream.get_length() * 0.95)
			elif v.id == null: v.at -= moved
			v.gain = move_toward(v.gain, v.loud * open if v.id != null else 0.0, dt * (2.2 if v.id != null else 3.5))
			if v.id == null and v.gain <= 0.0:
				if v.p.playing: v.p.stop()
				continue
			v.p.position = v.at
			v.p.volume_linear = v.gain * float(LOOPS[k][3])
			v.p.pitch_scale = lerpf(v.p.pitch_scale, v.pitch * shift(v.at - me, v.vel - own), 1.0 - exp(-12.0 * dt))
	for v in _once:
		if not v.p.playing: continue
		v.at -= moved
		if v.follow.is_valid():
			var to: Vector3 = v.follow.call()
			if to.is_finite() and to.length() < 20000.0:
				v.vel = v.vel.lerp((to - v.at) / maxf(dt, 0.001), 0.2).limit_length(600.0)
				v.at = to
		v.gain = maxf(v.gain - dt * 0.12, 0.0)
		v.p.position = v.at
		v.p.pitch_scale = v.pitch * (shift(v.at - me, v.vel - own) if (v.at - me).length() > 25.0 else 1.0)


func _take(v: Voice, x: Array) -> void:
	v.at = x[1]
	v.vel = x[2]
	v.loud = x[3]
	v.pitch = x[4]


## Nothing goes on after going back in time or starting again.
func clear() -> void:
	_late.clear()
	for v in _once: v.p.stop()
