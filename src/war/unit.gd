class_name Unit
extends Node3D
## Anything that can fight or be shot: planes, tanks, launchers, guns, boats, submarines.
## Its place is kept in planet space with 64-bit numbers; pos, vel, and rot are the same in world space.

const KINDS := {
	"fighter": {"hp": 34.0, "r": 6.0, "half": 3.0, "move": "air", "slow": 105.0, "fast": 205.0, "g": 6.5, "say": "Fighter"},
	"ace": {"hp": 280.0, "r": 6.0, "half": 3.0, "move": "air", "slow": 110.0, "fast": 218.0, "g": 7.6, "say": "Ace", "model": "fighter"},
	"rival": {"hp": 200.0, "r": 6.0, "half": 3.0, "move": "air", "slow": 108.0, "fast": 205.0, "g": 6.8, "say": "Nightjar", "model": "fighter"},
	"gold": {"hp": 75.0, "r": 6.5, "half": 3.0, "move": "air", "slow": 105.0, "fast": 192.0, "g": 5.0, "say": "Golden raider", "model": "fighter"},
	"thief": {"hp": 70.0, "r": 6.0, "half": 3.0, "move": "air", "slow": 105.0, "fast": 198.0, "g": 6.2, "say": "Thief", "model": "fighter", "pay": 40},
	"police": {"hp": 48.0, "r": 6.0, "half": 3.0, "move": "air", "slow": 105.0, "fast": 178.0, "g": 6.8, "say": "Police", "model": "fighter"},
	"police_heavy": {"hp": 130.0, "r": 6.0, "half": 6.0, "move": "air", "slow": 85.0, "fast": 150.0, "g": 3.0, "say": "Police heavy", "model": "heavy", "muzzle": 3.0},
	"police_tank": {"hp": 55.0, "r": 3.6, "half": 2.0, "move": "land", "say": "Police tank", "model": "tank", "muzzle": 6.6, "gun": 1.75, "drive": 20.0},
	"police_boat": {"hp": 110.0, "r": 5.5, "half": 19.0, "move": "sea", "say": "Police boat", "model": "gunboat", "muzzle": 6.5, "gun": 3.8, "drive": 27.0},
	"police_sub": {"hp": 110.0, "r": 5.0, "half": 26.0, "move": "deep", "say": "Police submarine", "model": "submarine", "drive": 19.0},
	"heavy": {"hp": 130.0, "r": 6.0, "half": 6.0, "move": "air", "slow": 85.0, "fast": 130.0, "g": 2.4, "say": "Heavy", "muzzle": 3.0},
	"copter": {"hp": 105.0, "r": 6.0, "half": 4.0, "move": "air", "slow": 25.0, "fast": 72.0, "g": 2.0, "say": "Helicopter", "rotor": true},
	"lifter": {"hp": 230.0, "r": 7.0, "half": 7.0, "move": "air", "slow": 25.0, "fast": 66.0, "g": 1.5, "say": "Transport helicopter", "rotor": true, "carries": true, "pay": 45},
	"police_copter": {"hp": 105.0, "r": 6.0, "half": 4.0, "move": "air", "slow": 25.0, "fast": 82.0, "g": 2.0, "say": "Police helicopter", "rotor": true},
	"tank": {"hp": 55.0, "r": 3.6, "half": 2.0, "move": "land", "say": "Tank", "muzzle": 6.6, "gun": 1.75},
	"stalker": {"hp": 130.0, "r": 5.5, "half": 0.0, "move": "land", "say": "Walker", "legs": 1.0, "muzzle": 4.6, "gun": 9.8, "drive": 9.0, "pay": 30},
	"ogre": {"hp": 460.0, "r": 11.0, "half": 0.0, "move": "land", "say": "Heavy walker", "legs": 2.6, "muzzle": 12.0, "gun": 25.0, "drive": 8.0, "pay": 90},
	"launcher": {"hp": 50.0, "r": 4.2, "half": 0.0, "move": "still", "say": "Launcher", "muzzle": 2.6, "gun": 2.7},
	"artillery": {"hp": 75.0, "r": 5.0, "half": 2.0, "move": "still", "say": "Artillery", "muzzle": 15.0, "gun": 2.6},
	"siege": {"hp": 210.0, "r": 11.0, "half": 3.0, "move": "still", "say": "Siege gun", "model": "artillery", "scale": 2.6, "muzzle": 15.0, "gun": 2.6},
	"gunboat": {"hp": 130.0, "r": 5.5, "half": 19.0, "move": "sea", "say": "Gunboat", "muzzle": 6.5, "gun": 3.8},
	"friend": {"hp": 100.0, "r": 5.5, "half": 3.0, "move": "friend", "say": "Friend"},
	"generator": {"hp": 110.0, "r": 12.0, "half": 0.0, "move": "fixed", "say": "Shield generator"},
	"sac": {"hp": 85.0, "r": 9.0, "half": 0.0, "move": "fixed", "say": "Glowing sac"},
	"seal": {"hp": 150.0, "r": 26.0, "half": 0.0, "move": "fixed", "say": "Seal"},
	"eye": {"hp": 700.0, "r": 84.0, "half": 0.0, "move": "fixed", "say": "The eye"},
	"root": {"hp": 260.0, "r": 20.0, "half": 0.0, "move": "fixed", "say": "Wing joint", "orb": 12.0, "pay": 30},
	"lens": {"hp": 420.0, "r": 26.0, "half": 0.0, "move": "fixed", "say": "The eye of the lance", "orb": 20.0, "pay": 60},
	"clamp": {"hp": 220.0, "r": 20.0, "half": 0.0, "move": "fixed", "say": "Clamp", "orb": 11.0, "pay": 30},
	"well": {"hp": 200.0, "r": 30.0, "half": 0.0, "move": "fixed", "say": "The well", "orb": 20.0, "pay": 90, "only": "bomb"},
	"ballast": {"hp": 120.0, "r": 20.0, "half": 0.0, "move": "fixed", "say": "Ballast tank", "orb": 13.0, "pay": 30, "only": "torpedo"},
	"core": {"hp": 160.0, "r": 15.0, "half": 0.0, "move": "fixed", "say": "Core"},
	"deckgun": {"hp": 90.0, "r": 11.0, "half": 0.0, "move": "fixed", "say": "Deck gun", "model": "artillery", "scale": 2.2, "muzzle": 15.0, "gun": 2.6},
	"decklauncher": {"hp": 70.0, "r": 10.0, "half": 0.0, "move": "fixed", "say": "Launcher", "model": "launcher", "scale": 2.2, "muzzle": 2.6, "gun": 2.7},
	"dish": {"hp": 800.0, "r": 14.0, "half": 0.0, "move": "still", "say": "Radar dish", "inert": true, "pay": 110},
	"depot": {"hp": 550.0, "r": 26.0, "half": 0.0, "move": "still", "say": "Fuel depot", "inert": true, "pay": 80},
	"relay": {"hp": 650.0, "r": 7.0, "half": 0.0, "move": "still", "say": "Signal tower", "inert": true, "pay": 90},
	"knee": {"hp": 230.0, "r": 17.0, "half": 0.0, "move": "fixed", "say": "Knee joint", "inert": true, "pay": 30},
	"heart": {"hp": 340.0, "r": 21.0, "half": 0.0, "move": "fixed", "say": "The heart", "pay": 100},
	"cooler": {"hp": 260.0, "r": 24.0, "half": 0.0, "move": "fixed", "say": "Cooler", "pay": 40},
	"reactor": {"hp": 240.0, "r": 26.0, "half": 0.0, "move": "fixed", "say": "Reactor", "orb": 18.0, "pay": 35},
	"hangar": {"hp": 320.0, "r": 32.0, "half": 0.0, "move": "fixed", "say": "Hangar", "orb": 15.0, "pay": 45},
	"thruster": {"hp": 240.0, "r": 24.0, "half": 0.0, "move": "fixed", "say": "Engine", "orb": 13.0, "pay": 35},
	"motor": {"hp": 200.0, "r": 24.0, "half": 0.0, "move": "fixed", "say": "Mirror motor", "orb": 16.0, "pay": 35},
	"mast": {"hp": 170.0, "r": 9.0, "half": 0.0, "move": "fixed", "say": "Black antenna", "inert": true, "pay": 20},
	"railgun": {"hp": 130.0, "r": 8.0, "half": 0.0, "move": "fixed", "say": "Train gun", "model": "artillery", "scale": 1.35, "muzzle": 15.0, "gun": 2.6, "pay": 25},
	"raillauncher": {"hp": 100.0, "r": 7.5, "half": 0.0, "move": "fixed", "say": "Train launcher", "model": "launcher", "scale": 1.5, "muzzle": 2.6, "gun": 2.7, "pay": 25},
	"engine": {"hp": 420.0, "r": 7.0, "half": 16.0, "move": "fixed", "say": "Armoured engine", "inert": true, "pay": 60},
	"submarine": {"hp": 140.0, "r": 5.0, "half": 26.0, "move": "deep", "say": "Submarine"},
}
enum Team { YOU, LOCALS, RAIDERS, POLICE, HOLD, ATTACK } # the last two: a war between powers, see front.gd

var kind := ""
var spec := {}
var team := Team.LOCALS
var at := [0.0, 1.0, 0.0] # planet space, metres from the centre
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var rot := Basis.IDENTITY
var _pv := Vector3.ZERO
var _pr := Basis.IDENTITY
var ground := NAN
var height := 0.0 # above sea level
var hp := 1.0
var alive := true
var falling := -1.0 # seconds left of a burning plane going down
var born := 0.0
var died := 0.0
var level := 1
var home := [0.0, 1.0, 0.0] # where it belongs, planet space
var site: Object
var wave := 0 # which wave of a raid it came with
var ask := true # still needs its ground height
var smoke: Fx.Trail
var flash := 0.0
var stunned := 0.0
var hidden := false # a mountain or a building stands between you
var unseen := 0.0 # for so many seconds
var looks := 8 # what the last three looks said, one bit each; 8: nobody has looked yet
var looked := -1.0 # when the last one was
var tag := -1 # the same number in both players' games
var remote := false # the other player's plane
var copy_at: Array = []
var copy_rot := Basis.IDENTITY
var copy_gun := Vector2.ZERO
var copy_aim := Vector3.FORWARD
var copy_mode := 0
var copy_fire := false
var copy_power := 0.5
var gear: Dictionary = {}
var title := "" # wingmen have names
var chosen_at := -1.0 # when you last picked it with Tab
var leads := false # you follow it to a job
var leaving := false # its war is over
var ride := Vector3.ZERO # carried by something that moves this fast
var safe := false # cannot be hurt or marked now

# thinking
var mood := "patrol"
var mood_for := 0.0
var target: Object # a Unit, or null for you
var hunting := false
var wait_gun := 0.0
var burst := 0
var wait_missile := 6.0
var lock := 0.0
var side := 1.0
var stale := 0.0 # seconds of chasing without a shot
var role := "" # of a wingman: fighter or bomber
var skill := 0
var flares := 0 # that it can still throw at your missiles
var flares_most := 0
var rest := false # a hired pilot who has had enough for now
var rotors: Array = [] # of a helicopter, see copter.gd
var door_wait := [0.0, 0.5] # its two gunners
var door_left := [0, 0]
var walked := 0.0 # how far a machine with legs has come, in its own size
var cargo := 0 # tanks it brings
var dropped_at := -1.0
var flees := false
var field := 0.0 # the best hired pilots have a force field of their own
var field_most := 0.0
var bubble: MeshInstance3D
var lit := 0.0
var wait_turret := 0.0
var burst_turret := 0
var phase_slot := 0 # a wingman's place beside you
var turning := Vector3.ZERO
var phase := 0.0
var turret: Node3D
var barrel: Node3D

static var _models := {}
static var _paints := {}


static func make(what: String, whose: int, paint: Color, accent: Color) -> Unit:
	var u := Unit.new()
	u.kind = what
	u.spec = KINDS[what]
	u.team = whose as Team
	u.hp = u.spec.hp
	u.phase = randf() * TAU
	u.side = -1.0 if randf() < 0.5 else 1.0
	if what == "friend":
		u._plane(paint, accent)
		return u
	if what == "sac":
		var ball := SphereMesh.new()
		ball.radius = 8.5
		ball.height = 17.0
		var skin := ShaderMaterial.new()
		skin.shader = load("res://src/war/sac.gdshader")
		skin.set_shader_parameter(&"glow", accent)
		ball.material = skin
		var mi := MeshInstance3D.new()
		mi.mesh = ball
		u.add_child(mi)
		return u
	if what == "eye" or u.spec.has("inert"): return u # the Warden and the outposts draw these
	if what in ["generator", "core", "seal", "heart", "cooler"]:
		u._orb({"generator": 7.0, "core": 13.0, "seal": 22.0, "heart": 17.0, "cooler": 18.0}[what], accent)
		return u
	if u.spec.has("orb"): # part of something in orbit
		u._orb(u.spec.orb, accent)
		return u
	if u.spec.has("rotor"):
		Copter.build(u, paint, accent)
		return u
	if u.spec.has("legs"):
		Legs.build(u, paint, accent)
		return u
	var file: String = u.spec.get("model", what)
	if not _models.has(file):
		_models[file] = load("res://assets/units/%s.glb" % file)
	var m: Node3D = _models[file].instantiate()
	m.scale = Vector3.ONE * float(u.spec.get("scale", 1.0))
	u.add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		u._dress(mi, what, paint, accent)
		if mi.name == "Turret": u.turret = mi
		if mi.name == "Barrel": u.barrel = mi
	if u.barrel and u.turret: # the gun tips up and down inside the turning turret
		u.barrel.owner = null
		u.barrel.position -= u.turret.position
		u.barrel.get_parent().remove_child(u.barrel)
		u.turret.add_child(u.barrel)
	return u


## Your friend flies the same ship as you, in other colours.
func _plane(paint: Color, accent: Color) -> void:
	var m: Node3D = (load("res://assets/ship/ship.glb") as PackedScene).instantiate()
	add_child(m)
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var old := mi.mesh.surface_get_material(0)
		var part := old.resource_name if old else ""
		if String(mi.name).begins_with("Gear"): mi.visible = false
		if part in ["Hull", "Accent"]:
			var s := ShaderMaterial.new()
			s.shader = load("res://src/ship/hull.gdshader")
			s.set_shader_parameter(&"part_offset", mi.position)
			s.set_shader_parameter(&"paint", paint if part == "Hull" else accent)
			if part == "Accent": s.set_shader_parameter(&"two_tone", 0.0)
			mi.material_override = s
		elif part == "Glow":
			var g := StandardMaterial3D.new()
			g.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			g.albedo_color = Color(1.6, 2.6, 4.0)
			mi.material_override = g


## Follows what the other game says, smoothly.
func follow(f: PlanetFrame, b: Basis, dt: float) -> void:
	if copy_at.is_empty(): return
	for i in 3: copy_at[i] += float(_pv[i]) * dt
	var gap := Vector3(copy_at[0] - at[0], copy_at[1] - at[1], copy_at[2] - at[2])
	var k := 1.0 if gap.length() > 250.0 else 1.0 - exp(-9.0 * dt)
	for i in 3: at[i] += float(gap[i]) * k - float(_pv[i]) * dt * (1.0 if k == 1.0 else k)
	pos = f.to_world(at[0], at[1], at[2])
	vel = b * _pv
	rot = rot.orthonormalized().slerp(b * copy_rot, 1.0 - exp(-14.0 * dt)).orthonormalized()
	if turret: turret.rotation.y = lerp_angle(turret.rotation.y, copy_gun.x, 1.0 - exp(-10.0 * dt))
	if barrel: barrel.rotation.x = lerp_angle(barrel.rotation.x, copy_gun.y, 1.0 - exp(-10.0 * dt))


## A glowing ball in metal rings: shield generators and the great ship's core.
func _orb(r: float, glow: Color) -> void:
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = Color(glow.r * 2.6 + 0.15, glow.g * 2.6 + 0.25, glow.b * 2.6 + 0.12)
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.16, 0.16, 0.18)
	iron.metallic = 0.7
	iron.roughness = 0.4
	var ball := SphereMesh.new()
	ball.radius = r
	ball.height = r * 2.0
	ball.material = hot
	var b := MeshInstance3D.new()
	b.mesh = ball
	add_child(b)
	for i in 2:
		var t := TorusMesh.new()
		t.inner_radius = r * 1.12
		t.outer_radius = r * 1.38
		t.material = iron
		var m := MeshInstance3D.new()
		m.name = "Ring%d" % i
		m.mesh = t
		m.rotation.x = PI / 2.0 * i
		add_child(m)


func _dress(mi: MeshInstance3D, what: String, paint: Color, accent: Color) -> void:
	for i in mi.mesh.get_surface_count():
		var old := mi.mesh.surface_get_material(i)
		var part := old.resource_name if old else ""
		var key := "%s|%s|%s|%s|%s" % [what, mi.name, part, paint, accent]
		if not _paints.has(key):
			var made: Material = null
			if part in ["Hull", "Accent"]:
				var s := ShaderMaterial.new()
				s.shader = load("res://src/ship/hull.gdshader")
				s.set_shader_parameter(&"part_offset", mi.position)
				s.set_shader_parameter(&"paint", paint if part == "Hull" else accent)
				s.set_shader_parameter(&"paint2", paint.darkened(0.45))
				s.set_shader_parameter(&"two_tone", 1.0 if part == "Hull" else 0.0)
				s.set_shader_parameter(&"soot_on", 0.0)
				s.set_shader_parameter(&"panel", 2.4 if what in ["gunboat", "submarine"] else (1.4 if what == "heavy" else 1.0))
				made = s
			elif part == "Glow":
				var g := StandardMaterial3D.new()
				g.albedo_color = Color.BLACK
				g.emission_enabled = true
				g.emission = accent.lightened(0.25)
				g.emission_energy_multiplier = 14.0
				made = g
			_paints[key] = made
		if _paints[key]: mi.set_surface_override_material(i, _paints[key])


## What a hired pilot's plane shows of how good they are, from 0 to 3: longer wings and more missiles, then a turret and a force field.
func adorn(grade: int, accent: Color) -> void:
	if grade < 1: return
	var bright := StandardMaterial3D.new()
	bright.albedo_color = accent.darkened(0.25)
	bright.roughness = 0.4
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.06, 0.065, 0.07)
	dark.metallic = 0.6
	dark.roughness = 0.4
	var put := func(to: Node3D, mesh: Mesh, m: Material, p: Vector3, turn := Vector3.ZERO) -> MeshInstance3D:
		var n := MeshInstance3D.new()
		n.mesh = mesh
		n.material_override = m
		n.position = p
		n.rotation = turn
		to.add_child(n)
		return n
	for s: float in [-1.0, 1.0]:
		if not spec.has("rotor"):
			var tip := BoxMesh.new()
			tip.size = Vector3(1.6 + 0.5 * grade, 0.12, 1.3)
			put.call(self, tip, bright, Vector3(s * (4.6 + 0.25 * grade), 0.0, 1.6), Vector3(0, -s * 0.35, s * 0.12))
		for i in grade + 1:
			var pod := CapsuleMesh.new()
			pod.radius = 0.16
			pod.height = 2.3
			put.call(self, pod, dark, Vector3(s * (1.7 + 0.75 * i), -0.5, 0.6 + 0.3 * i), Vector3(PI / 2.0, 0, 0))
	if grade < 2:
		_shield(40.0)
		return
	if turret == null:
		turret = Node3D.new()
		turret.position = Vector3(0, 1.0, 1.2) if not spec.has("rotor") else Vector3(0, -1.8, -1.6)
		add_child(turret)
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 0.8
		put.call(turret, ball, dark, Vector3.ZERO)
		barrel = Node3D.new()
		turret.add_child(barrel)
		var pipe := BoxMesh.new()
		pipe.size = Vector3(0.12, 0.12, 1.7)
		for s: float in [-0.2, 0.2]: put.call(barrel, pipe, bright, Vector3(s, 0, -0.95))
	_shield(45.0 * (grade - 1))


## A force field round the whole plane, seen only when something hits it.
func _shield(much: float) -> void:
	field_most = much
	field = field_most
	bubble = MeshInstance3D.new()
	var round_ := SphereMesh.new()
	round_.radius = 1.0
	round_.height = 2.0
	bubble.mesh = round_
	bubble.scale = Vector3(8.0, 3.6, 8.5)
	var skin := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = Kit.SHADER
	skin.shader = sh
	skin.render_priority = 12
	bubble.material_override = skin
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bubble.visible = false
	add_child(bubble)


# ------------------------------------------------------------------ place

static func spot(f: PlanetFrame, dir: Array, x: float, z: float, h: float) -> Array:
	# x, z metres sideways from a direction (at the start of a world, -z is straight ahead), on the sphere, h above the sea
	var d := [dir[0], dir[1], dir[2]]
	PlanetFrame._normalize(d)
	var a := [d[1], -d[0], 0.0]
	if absf(a[0]) + absf(a[1]) < 1e-6: a = [1.0, 0.0, 0.0]
	PlanetFrame._normalize(a)
	var b := [a[1] * d[2] - a[2] * d[1], a[2] * d[0] - a[0] * d[2], a[0] * d[1] - a[1] * d[0]]
	var o := [0.0, 0.0, 0.0]
	for i in 3: o[i] = d[i] * f.radius + a[i] * x + b[i] * z
	PlanetFrame._normalize(o)
	for i in 3: o[i] *= f.radius + h
	return o


func enter(f: PlanetFrame, b: Basis) -> void:
	pos = f.to_world(at[0], at[1], at[2])
	vel = b * _pv
	rot = b * _pr


func leave(f: PlanetFrame, back: Basis, dt: float) -> void:
	var d := back * (vel * dt)
	for i in 3: at[i] += float(d[i])
	_pv = back * vel
	_pr = back * rot
	height = sqrt(at[0] * at[0] + at[1] * at[1] + at[2] * at[2]) - f.radius
	pos += vel * dt
	position = pos
	basis = rot


## Puts it at a height above the sea without moving it sideways.
func set_height(f: PlanetFrame, h: float) -> void:
	var l := sqrt(at[0] * at[0] + at[1] * at[1] + at[2] * at[2])
	for i in 3: at[i] *= (f.radius + h) / l
	height = h


func up(f: PlanetFrame) -> Vector3:
	return (pos + Vector3(0, f.radius, 0)).normalized()


func dir() -> Vector3:
	var d := [at[0], at[1], at[2]]
	PlanetFrame._normalize(d)
	return Vector3(d[0], d[1], d[2])


func save() -> Array:
	return [at.duplicate(), _pv, _pr, hp, falling, height, mood]


func restore(s: Array) -> void:
	at = s[0].duplicate()
	_pv = s[1]
	_pr = s[2]
	hp = s[3]
	falling = s[4]
	height = s[5]
	mood = s[6]
	alive = true
	visible = true
	lock = 0.0
	looks = 8
	looked = -1.0
	hidden = false
	unseen = 0.0


# ------------------------------------------------------------------ moving and aiming

## Flies toward a direction like a plane: limited g, banking into the turn.
func fly_toward(want: Vector3, fast: float, u: Vector3, dt: float, hard := 1.0) -> void:
	var speed := maxf(vel.length(), 20.0)
	var way := vel / speed
	var axis := way.cross(want)
	var ang := way.angle_to(want)
	var most: float = minf(float(spec.g) * hard * 9.81 / speed, 1.3)
	var rate := axis.normalized() * minf(ang * 2.2, most) if axis.length() > 1e-5 else Vector3.ZERO
	if ang > 3.0: rate = u * most * side
	turning = turning.lerp(rate, 1.0 - exp(-3.5 * dt))
	var a := turning.length() * dt
	if a > 1e-7: way = way.rotated(turning.normalized(), a).normalized()
	speed = move_toward(speed, fast, (16.0 if fast > speed else 22.0) * dt)
	vel = way * speed
	var lift := u * 9.81 + turning.cross(way) * speed
	if lift.length() < 0.5 or absf(lift.normalized().dot(way)) > 0.98: lift = rot.y
	rot = rot.orthonormalized().slerp(Basis.looking_at(way, lift), 1.0 - exp(-4.0 * dt)).orthonormalized()


## Turns the gun toward a world direction. Returns how far off it still is (radians).
func aim_gun(d: Vector3, dt: float, quick := 1.1) -> float:
	if turret == null: return 9.0
	var l := rot.transposed() * d
	var yaw := atan2(-l.x, -l.z)
	var pitch := clampf(asin(clampf(l.normalized().y, -1.0, 1.0)), -0.12, 1.4)
	turret.rotation.y = rotate_toward(turret.rotation.y, yaw, quick * dt)
	if barrel: barrel.rotation.x = rotate_toward(barrel.rotation.x, pitch, quick * dt)
	return absf(angle_difference(turret.rotation.y, yaw)) + (absf(barrel.rotation.x - pitch) if barrel else 0.0)


func muzzle() -> Vector3:
	if barrel: return barrel.global_position - barrel.global_basis.z * float(spec.get("muzzle", 2.0))
	return pos - rot.z * 5.5
