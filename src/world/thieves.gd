class_name Thieves
extends Node3D
## Now and then somebody comes for your wallet. They hook a ray onto you and reel the money in; shoot them, or get out of its reach.
## Whoever gets away keeps it, and brings it along the next time, so it can always be won back.

const WHO := [["Sticky Pete", "\"Hold still, this will not hurt.  Your wallet might\""], ["Auntie Grabby", "\"Come here, dear.  Let me hold that for you\""], ["The Magpie", "\"Ooh.  Shiny\""], ["Honest Bob", "\"Free inspection of your savings!\""], ["Lady Pockets", "\"Nothing personal.  Well.  Personal savings\""]]
const REACH := 700.0
const TIME := 15.0 # seconds on the hook until they have it
const LEAST := 60 # below this you are not worth robbing
const PAINT := Color(0.16, 0.10, 0.22)
const TRIM := Color(0.55, 1.0, 0.25)

static var purse := {} # who still has how much of yours

var player: Player
var unit: Unit = null
var who := 0
var behind := 1500.0 # where they come from
var grab := 0.0
var loot := 0 # what this one took just now
var _in := randf_range(420.0, 640.0)
var _for := 0.0
var _gone := -1.0
var _log := []
var _ray := MeshInstance3D.new()
var _coins := MultiMeshInstance3D.new()
var _spin := 0.0


func setup(p: Player) -> void:
	player = p
	var c := CylinderMesh.new()
	c.top_radius = 0.5
	c.bottom_radius = 0.5
	c.height = 1.0
	c.radial_segments = 8
	c.rings = 0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(TRIM.r, TRIM.g, TRIM.b) * 2.4
	c.material = m
	_ray.mesh = c
	_ray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ray.visible = false
	add_child(_ray)
	var coin := CylinderMesh.new()
	coin.top_radius = 0.9
	coin.bottom_radius = 0.9
	coin.height = 0.2
	coin.radial_segments = 14
	coin.rings = 0
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.70, 0.15)
	gold.metallic = 0.8
	gold.roughness = 0.25
	gold.emission_enabled = true
	gold.emission = Color(0.9, 0.5, 0.05)
	gold.emission_energy_multiplier = 0.5
	coin.material = gold
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = coin
	mm.instance_count = 12
	_coins.multimesh = mm
	_coins.custom_aabb = AABB(Vector3.ONE * -2000.0, Vector3.ONE * 4000.0)
	_coins.visible = false
	add_child(_coins)


func here() -> bool:
	return is_instance_valid(unit) and unit in player.war.units and unit.alive and unit.falling < 0.0


func hooked() -> bool:
	return here() and _gone < 0.0 and grab > 0.0


func called() -> String:
	return WHO[who][0]


## What they would get.
static func worth() -> int:
	var much := clampf(Galaxy.salvage * 0.10, 25.0, 400.0) * (0.5 if Goods.has("wallet") else 1.0)
	return mini(int(much), Galaxy.salvage)


func come(n := -1) -> void:
	var p := player
	who = n if n >= 0 else randi() % WHO.size()
	if n < 0: for i in WHO.size(): if int(purse.get(WHO[i][0], 0)) > 0 and randf() < 0.6: who = i # they cannot resist coming back
	_in = randf_range(480.0, 840.0)
	_for = 0.0
	_gone = -1.0
	grab = 0.0
	loot = 0
	var way := p.flight.vel.slide(Vector3.UP).normalized()
	if way.length() < 0.5: way = Vector3.FORWARD
	var at := p.war.me() - way * behind + way.cross(Vector3.UP) * behind * (0.33 if randf() < 0.5 else -0.33)
	at.y = maxf(at.y + 120.0, maxf(p.flight.ground, 0.0) + 400.0)
	var d := p.frame.dir_to_planet(at + Vector3(0, p.frame.radius, 0))
	unit = p.war.add("thief", Unit.Team.RAIDERS, [float(d.x), float(d.y), float(d.z)], way, PAINT, TRIM)
	unit.title = called()
	var had := int(purse.get(called(), 0))
	p.campaign.say("%s:  %s%s" % [called(), WHO[who][1], "      (still has %d of your credits)" % had if had > 0 else "      A thief!  Shoot, or get away"], 8.0)
	p.sound.chime(1)


func _note(money: int) -> void:
	_log.append([player.war.clock, money, purse.duplicate(), loot])


func _steal() -> void:
	_note(-worth())
	loot = worth()
	player.earn(-loot, "Stolen by %s" % called())
	purse[called()] = int(purse.get(called(), 0)) + loot
	_flee()
	player.campaign.say("%s has %d of your credits!  Shoot them down to get it back" % [called(), loot], 8.0)
	Galaxy.save()


func _flee() -> void:
	_gone = 80.0
	unit.leaving = true
	var way := (unit.pos - player.war.me()).slide(Vector3.UP).normalized() * 30000.0
	var d := player.frame.dir_to_planet(unit.pos + way + Vector3(0, player.frame.radius, 0))
	unit.home = [float(d.x), float(d.y), float(d.z)]


## Called for everything that is shot down.
func fell(u: Unit) -> void:
	if u != unit or not is_instance_valid(u): return
	var had := int(purse.get(called(), 0))
	_note(had)
	purse.erase(called())
	_gone = 1e9
	grab = 0.0
	if had > 0: player.earn(had, "Your money back")
	player.campaign.say("%s:  \"I was only borrowing it!\"" % called() if had > 0 else "%s will think twice.  For a while" % called(), 7.0)
	player.sound.chime(7)
	Galaxy.save()


func update(dt: float) -> void:
	_ray.visible = false
	_coins.visible = false
	if player.rewinding > 0.0: return
	var p := player
	while not _log.is_empty() and float(_log[-1][0]) > p.war.clock + 0.001: # it never happened
		var was: Array = _log.pop_back()
		Galaxy.salvage = maxi(Galaxy.salvage - int(was[1]), 0)
		purse = was[2]
		loot = was[3]
		_gone = -1.0
		grab = 0.0
		if is_instance_valid(unit): unit.leaving = false
		Galaxy.save()
	if not here():
		if is_instance_valid(unit) and unit in p.war.units: return # still falling
		unit = null
		if p.flight.mode == Flight.Mode.FLY and Galaxy.salvage >= LEAST and p.campaign.calm_enough() and p.flight.warp <= 0.0 and not (p.net and p.net.linked()) and not p.war.beast and not p.war.big and not p.war.warden and p.shop.site == null:
			_in -= dt
			if _in <= 0.0: come()
		return
	_for += dt
	var far := unit.pos.distance_to(p.war.me())
	if _gone >= 0.0:
		_gone -= dt
		if _gone <= 0.0 or far > 9000.0:
			if loot > 0: p.campaign.say("%s got away with %d credits.  They will be back, and so will your money" % [called(), loot], 7.0)
			p.war.drop(unit)
			unit = null
		return
	if p.flight.mode == Flight.Mode.WRECKED or far > 6000.0 or _for > 110.0:
		p.campaign.say("%s:  \"Too much work.  Keep it\"" % called(), 5.0)
		loot = 0
		_flee()
		return
	unit.target = null
	unit.wait_missile = 9.0 # the ray and a few rounds are all they have
	unit.lock = 0.0
	unit.hunting = p.war.you_can_be_seen() and not p.resting()
	var on := far < REACH and unit.unseen < 1.0 and not p.resting()
	grab = clampf(grab + (dt / (TIME * (2.0 if Goods.has("wallet") else 1.0)) if on else -dt / 12.0), 0.0, 1.0)
	if on: _show(dt)
	if grab >= 1.0: _steal()


func _show(dt: float) -> void:
	_spin += dt
	var a := player.war.me() + player.flight.basis * Vector3(0, 0.4, 3.0)
	var b := unit.pos
	var up := (b - a).normalized()
	var side := up.cross(Vector3.UP if absf(up.y) < 0.95 else Vector3.RIGHT).normalized()
	var wide := 0.22 + 0.10 * sin(_spin * 23.0)
	_ray.visible = true
	_ray.transform = Transform3D(Basis(side * wide, up * a.distance_to(b), side.cross(up) * wide), (a + b) * 0.5)
	_coins.visible = true
	for i in 12:
		var k := fposmod(i / 12.0 + _spin * 0.45, 1.0)
		var at := a.lerp(b, k) + (side * sin(k * 19.0 + i) + side.cross(up) * cos(k * 17.0 + i)) * 2.2
		_coins.multimesh.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(_spin * 5.0 + i, _spin * 3.0, i)), at))
