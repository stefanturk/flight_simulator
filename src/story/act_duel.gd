extends Act
## Commander Oren, alone in a thunderstorm. First a fair fight, then false copies, then everything at once.

const BLUE := Color(0.10, 0.16, 0.30)
const TRIM := Color(0.35, 0.72, 1.0)

var where: Array
var oren: Unit
var fakes: Array[Unit] = []
var light: MeshInstance3D
var part := 0
var _was := ""


func begin() -> void:
	_was = Weather.forced
	Weather.forced = "storm"
	var p := war.me() - player.flight.basis.z * 4200.0
	var d := frame.dir_to_planet(Vector3(p.x, 0, p.z) + Vector3(0, frame.radius, 0))
	where = [float(d.x), float(d.y), float(d.z)]
	light = beacon(3000.0, TRIM, 3.0)


func leave() -> void:
	Weather.forced = _was
	super()


func _heart() -> Vector3:
	return world(Unit.spot(frame, where, 0.0, 0.0, maxf(player.flight.ground, 0.0) + 1500.0))


func marks() -> Array:
	return [[_heart(), "Commander Oren is waiting"]] if stage == 0 else []


func line() -> String:
	if stage == 0: return super() + "      Fly into the heart of the storm"
	return super() + ["      Shoot down Oren", "      Only one of them is real:  look for the blue trail", "      Finish it"][part]


func _part(to: int) -> void:
	var was := part
	part = to
	note(func() -> void: part = was)


func update(_dt: float) -> String:
	rewound()
	fakes = fakes.filter(func(u: Variant) -> bool: return is_instance_valid(u) and u in war.units)
	light.visible = stage == 0
	if stage == 0:
		stand(light, where, 1500.0)
		var h := _heart() - war.me()
		if Vector2(h.x, h.z).length() < 1300.0 and story.idle(): _meet()
		return ""
	if not up(oren): return "done"
	if part == 0 and oren.hp < float(oren.spec.hp) * 0.66:
		_part(1)
		for i in 3:
			var a := TAU * i / 3.0
			var u := add_near("ace", oren.pos + Vector3(cos(a) * 160.0, 40.0, sin(a) * 160.0), oren.vel, Unit.Team.RAIDERS, BLUE, TRIM)
			u.title = "Commander Oren"
			u.spec = u.spec.duplicate()
			u.spec.hp = 26.0
			u.spec.pay = 0
			u.hp = 26.0
			fakes.append(u)
		war.fx.boom("flak", oren.pos, 4.0)
		story.say([["oren", "Which one of me would you like?"]])
	elif part == 1 and oren.hp < float(oren.spec.hp) * 0.33:
		_part(2)
		for u in fakes: if up(u): war._gone(u)
		var traitor := 1 if Story.ally() == "sunny" else 2
		for i in 2: add_near("fighter", war.me() - player.flight.vel.normalized() * 1500.0 + Vector3(i * 160.0, 120, 0), player.flight.vel, Unit.Team.RAIDERS, Color(0.1, 0.1, 0.1), Powers.color(traitor)).level = 3
		friends(3, Color(0.30, 0.30, 0.33), Powers.color(3 - traitor))
		if Story.ally() == "sunny": story.say([["oren", "The General was easy to buy, once you had insulted him."], ["sunny", "Then it's lucky that I came along uninvited!"]])
		else: story.say([["oren", "Smugglers have a price. I paid it."], ["brakk", "Then I will send back the change. Pact fighters, attack!"]])
	return ""


func _meet() -> void:
	go(1)
	part = 0
	var way := player.flight.vel.slide(Vector3.UP).normalized()
	if way.length() < 0.5: way = Vector3.FORWARD
	oren = add_near("ace", war.me() + way * 2200.0 + Vector3(0, 250, 0), -way, Unit.Team.RAIDERS, BLUE, TRIM)
	oren.title = "Commander Oren"
	oren.level = 5
	oren.spec = oren.spec.duplicate()
	oren.spec.hp = 430.0
	oren.spec.pay = 80
	oren.hp = 430.0
	oren.smoke = war.fx.trail(2.6, 5.0, Color(0.35, 0.7, 1.0, 0.7), 0.0, 2.0)
	for q: float in [-1.0, 1.0]: add_near("fighter", oren.pos + way.cross(Vector3.UP) * q * 170.0, -way, Unit.Team.RAIDERS, BLUE, TRIM).level = 3
	story.say([["oren", "There you are. No towns, no crowds. Only the weather."]])
	war.fx.heard.append(["radio", war.me(), 0.6])
