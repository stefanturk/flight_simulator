extends Act
## Fetch Doctor Sand from the city while something in orbit fires at you, and get the two of you to the next town.
## The beam comes in bursts: a thin line shows where, then it burns and crawls after you, and towers fall.

const REACH := 9500.0 # from the city: further out it cannot see you
const PAUSE := 4.0
const WARN := 2.2
const HOT := 6.5
const FAST := 88.0 # metres a second, slower than you

var city: Campaign.Site
var haven: Campaign.Site
var ray: MeshInstance3D
var glow := OmniLight3D.new()
var began := 0.0
var _path: Array = [] # [clock, where it stands: direction in planet space]
var _turn := -1
var _burnt := 0.0
var _boom := 0.0
var _fell := 0
var _next := 0.0
var _chased := false


func begin() -> void:
	var towns := campaign.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form == "")
	for s: Campaign.Site in towns: if s.city and city == null: city = s
	if city == null and not towns.is_empty(): city = towns[0]
	towns.erase(city)
	var best := 1e12
	for s: Campaign.Site in towns:
		var d := campaign._apart(s.dir, city.dir)
		if d < best and d > 6000.0:
			best = d
			haven = s
	if haven == null and not towns.is_empty(): haven = towns[0]
	ray = Ancient.beam(7000.0, 15.0, Color(1.0, 0.45, 0.18), 1.0)
	ray.visible = false
	add_child(ray)
	glow.light_color = Color(1.0, 0.55, 0.25)
	glow.omni_range = 700.0
	glow.light_energy = 0.0
	add_child(glow)


func marks() -> Array:
	if stage == 0: return [[campaign.place(city) + Vector3(0, 40, 0), "Land here:  Doctor Sand"]]
	return [[campaign.place(haven) + Vector3(0, 40, 0), "Bring Doctor Sand to %s" % haven.title]]


func line() -> String:
	if stage == 0: return super() + "      Land at %s and pick up Doctor Sand" % city.title
	return super() + ("      Get out of the city!  Keep turning, away from the light" if campaign.place(city).length() < REACH else "      Land at %s" % haven.title)


func _ground(d: Vector3) -> Vector3:
	var p := frame.to_world(float(d.x) * frame.radius, float(d.y) * frame.radius, float(d.z) * frame.radius)
	var up := (p + Vector3(0, frame.radius, 0)).normalized()
	return p + up * maxf(player.flight.ground, 0.0)


func update(dt: float) -> String:
	if city == null or haven == null: return "done"
	rewound()
	while not _path.is_empty() and float(_path[-1][0]) > war.clock: _path.pop_back()
	if stage == 0:
		ray.visible = false
		glow.light_energy = 0.0
		if landed_at(city) and story.idle():
			go(1)
			began = war.clock + 7.0
			_turn = -1
			story.hush()
			story.say([["sand", "I'm in! I'm in. Thank you. Now please go, before..."], ["sand", "Do you see that light? That's it. That is what I built. FLY!"]])
		return ""
	if landed_at(haven): return "done"
	_shoot(dt)
	var out := campaign.place(city).length()
	if out > REACH * 0.7 and not _chased:
		_chased = true
		note(func() -> void: _chased = false)
		var way := player.flight.vel.slide(Vector3.UP).normalized()
		for i in 3: add_near("fighter", war.me() + way * 2300.0 + way.cross(Vector3.UP) * (i - 1) * 200.0 + Vector3(0, 150, 0), -way).level = 2
		campaign.say("Black fighters ahead.  They want the Doctor", 6.0)
	return ""


func _shoot(dt: float) -> void:
	var t := war.clock - began
	var near := campaign.place(city).length() < REACH and player.flight.mode != Flight.Mode.WRECKED
	if t < 0.0 or not near:
		ray.visible = false
		glow.light_energy = 0.0
		return
	var turn := floori(t / (PAUSE + WARN + HOT))
	var k := fmod(t, PAUSE + WARN + HOT)
	var me := frame.dir_to_planet((war.me() + Vector3(0, frame.radius, 0)).normalized())
	if turn != _turn: # it aims at where you are going
		_turn = turn
		var side := player.flight.vel.slide(Vector3.UP).normalized().cross(Vector3.UP) * (170.0 if turn % 2 else -170.0)
		me = frame.dir_to_planet((war.me() + player.flight.vel * (PAUSE + WARN + 1.4) + side + Vector3(0, frame.radius, 0)).normalized())
		_path.append([war.clock, me])
	if _path.is_empty(): return
	var d: Vector3 = _path[-1][1]
	var spot := _ground(d)
	ray.visible = k > PAUSE
	var hot := k > PAUSE + WARN
	if not ray.visible:
		glow.light_energy = 0.0
		return
	var up := (spot + Vector3(0, frame.radius, 0)).normalized()
	var thin := lerpf(0.05, 0.14, (k - PAUSE) / WARN) if not hot else 1.0 + 0.12 * sin(war.clock * 31.0)
	ray.transform = Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis.from_scale(Vector3(thin, 1, thin)), spot + up * 3500.0)
	ray.set_instance_shader_parameter(&"lit", 3.4 if hot else 1.5)
	glow.position = spot + up * 60.0
	glow.light_energy = 22.0 if hot else 2.0
	if not hot: return
	var to := (war.me() - spot).slide(up)
	if to.length() > 1.0:
		spot += to.normalized() * minf(FAST * dt, to.length())
		_path.append([war.clock, frame.dir_to_planet((spot + Vector3(0, frame.radius, 0)).normalized())])
		if _path.size() > 3000: _path = _path.slice(1500)
	_burnt -= dt
	if to.length() < 24.0 and _burnt <= 0.0:
		_burnt = 0.8
		player.hurt(24.0, spot)
	war.fx.shake = maxf(war.fx.shake, clampf(120.0 / maxf(to.length(), 100.0), 0.0, 0.7))
	_boom -= dt
	if _boom <= 0.0:
		_boom = 0.28
		war.fx.boom("ground", spot, 2.4)
		war.fx.blaze(spot, 25.0, 2.0)
	_topple(spot, dt)


## Whatever it touches comes down, and now and then a tower beside your way.
func _topple(spot: Vector3, dt: float) -> void:
	if city.node == null or _fell > 70: return
	var back := city.node.transform.affine_inverse()
	var a := back * spot
	for i in campaign._near(city, Vector2(a.x, a.z) - Vector2(40, 40), Vector2(a.x, a.z) + Vector2(40, 40)):
		var o: Array = city.solids[i]
		if float(o[5]) >= 0.0 or Vector2(float(o[0]) - a.x, float(o[1]) - a.z).length() > float(o[2]) + 26.0: continue
		campaign.fell(city, i)
		_fell += 1
	_next -= dt
	if _next > 0.0: return
	_next = 1.6
	var m := back * (war.me() + player.flight.vel * 3.0)
	var best := -1
	var tall := 40.0
	for i in campaign._near(city, Vector2(m.x, m.z) - Vector2(170, 170), Vector2(m.x, m.z) + Vector2(170, 170)):
		var o: Array = city.solids[i]
		var far := Vector2(float(o[0]) - m.x, float(o[1]) - m.z).length()
		if float(o[5]) < 0.0 and float(o[3]) > tall and far > 60.0 and far < 320.0:
			tall = o[3]
			best = i
	if best >= 0:
		campaign.fell(city, best)
		_fell += 1


func rest(_dt: float) -> bool:
	ray.visible = false
	glow.light_energy = 0.0
	return false
