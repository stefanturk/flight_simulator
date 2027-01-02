class_name Title
extends Control
## The main screen: your own plane, just as it is now, on the runway at Home. Load your game or start a new one.
## There is one save. Starting a new game writes over it, after asking.

const LONGEST := 14 # letters in a name
const FAR := 21.0 # metres from the camera to the plane
static var straight := false # the next world starts flying at once: a new game was just chosen
static var back_to := 0 # the world your save is on, while Home is shown

signal chosen(what: String)

var player: Player
var loading := true
var gone := false # a choice was made
var pick := 0
var asking := false # really write over the save?
var naming := false # a new game: what are you called?
var typed := ""
var _font := SystemFont.new()
var _thin := SystemFont.new()
var _turn := 2.45 # where the camera stands around the plane
var _high := 0.17
var _idle := 9.0 # seconds since you last turned it
var _t := 0.0
var _shown := 0.0
var _town: Campaign.Site


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for f: SystemFont in [_font, _thin]: f.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	_font.font_weight = 700


func items() -> Array:
	if asking: return ["Keep my saved game", "Start new and lose it"]
	return ["Continue", "New game", "Quit"] if Galaxy.saved() else ["New game", "Quit"]


func key(code: Key, letter := 0) -> void:
	if loading or gone: return
	if naming:
		_type(code, letter)
		return
	match code:
		KEY_UP: _move(-1)
		KEY_DOWN: _move(1)
		KEY_ESCAPE when asking:
			asking = false
			pick = 1
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			match String(items()[pick]):
				"New game" when Galaxy.saved():
					asking = true
					pick = 0
				"Keep my saved game":
					asking = false
					pick = 0
				"New game", "Start new and lose it": naming = true
				var what:
					gone = true
					chosen.emit(what)


func _type(code: Key, letter: int) -> void:
	match code:
		KEY_ESCAPE: naming = false
		KEY_BACKSPACE, KEY_DELETE: typed = typed.left(-1)
		KEY_ENTER, KEY_KP_ENTER:
			gone = true
			chosen.emit("New game")
		_:
			var c := char(letter) if letter >= 32 else ""
			if c != "" and typed.length() < LONGEST and (c.to_upper() != c.to_lower() or c in " -'.0123456789") and not (c == " " and (typed == "" or typed.ends_with(" "))): typed += c


func _move(by: int) -> void:
	pick = posmod(pick + by, items().size())


# ------------------------------------------------------------------ the plane on the runway

## Parks the plane at one end of the runway at Home, looking down it.
func park(c: Campaign) -> void:
	var towns := c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base" and s.form == "")
	if towns.is_empty(): towns = c.sites.filter(func(s: Campaign.Site) -> bool: return s.kind == "base")
	_town = towns[0]
	player.frame.go_to(_town.dir)
	for go in 3: # closer each time, as the ground is round
		var way := (player.frame.basis() * c._axes(_town)).z.slide(Vector3.UP).normalized()
		var at := c.place(_town) + way * _town.run * 0.36
		player.frame.advance(at.x, at.z, 0.0)
	_hide(true)
	stand()


## Things that only find their place while you fly would stand right on top of the plane.
func _hide(on: bool) -> void:
	var p := player
	for x: Node in [p.gates, p.hollow, p.oddity, p.outposts, p.secrets, p.surprises, p.cable, p.fires, p.front]:
		if is_instance_valid(x) and x is Node3D: (x as Node3D).visible = not on


func leave() -> void:
	_hide(false)


func stand() -> void:
	var f := player.flight
	var way := (player.frame.basis() * player.campaign._axes(_town)).z.slide(Vector3.UP).normalized()
	f.mode = Flight.Mode.LANDED
	f.gear_down = true
	f.vel = Vector3.ZERO
	f.omega = Vector3.ZERO
	f.throttle = 0.0
	f.ground = _town.height
	f.ground_normal = Vector3.UP
	f.altitude = _town.height + 1.0
	f.basis = Basis.looking_at(-way, Vector3.UP)
	player._look = f.basis


## The town lives on behind you, but nothing comes for you and no time passes in the game.
func step(dt: float) -> void:
	_t += dt
	var p := player
	p.ship.daylight = clampf(0.12 + p.sun_height * 5.0, 0.12, 1.0)
	p.ship.update(dt)
	p.war.step(dt, Vector3.ZERO)
	p.campaign.update(dt)
	for s in p.campaign.sites: s.calm = 0.0
	if p.volcano: p.volcano.update(dt)
	if p.skyway: p.skyway.update()
	if p.rail: p.rail.run(dt)
	if p.folk: p.folk.update(dt, p)
	if p.lift: p.lift.update(dt, p)
	if p.landmarks: p.landmarks.update(p)
	if p.sky_life: p.sky_life.update(dt, p)
	if p.weather: p.weather.update(dt, Vector3.ZERO)
	p.war.fx.heard.clear() # the main screen makes no sound at all
	if not gone and not naming:
		var go := Vector2(Input.get_axis(&"ui_left", &"ui_right"), 0.0)
		for x: Array in [[KEY_A, Vector2.LEFT], [KEY_D, Vector2.RIGHT], [KEY_W, Vector2.UP], [KEY_S, Vector2.DOWN]]:
			if Input.is_physical_key_pressed(x[0]): go += x[1]
		_idle = 0.0 if go != Vector2.ZERO else _idle + dt
		_turn += clampf(go.x, -1.0, 1.0) * 1.5 * dt + 0.10 * dt * smoothstep(4.0, 8.0, _idle)
		_high = clampf(_high - go.y * 0.9 * dt, 0.02, 1.25)
	look(p.cam)


func look(cam: Camera3D) -> void:
	var middle := Vector3(0, player.flight.altitude + 0.35, 0)
	var way := player.flight.basis * (Basis(Vector3.UP, _turn) * Basis(Vector3.RIGHT, -_high) * Vector3(0, 0, FAR))
	cam.position = middle + way
	cam.position.y = maxf(cam.position.y, player.flight.ground + 0.7)
	cam.basis = Basis.looking_at(middle - cam.position, Vector3.UP)
	cam.fov = 46.0
	cam.position -= cam.basis.x * 3.6 # the plane stands right of the menu


## Called every frame while the plane takes off by itself. True once it is yours.
static func take_off(p: Player, secs: float) -> bool:
	var f := p.flight
	f.faster = f.throttle < 1.0 or f.mode == Flight.Mode.LANDED
	f.pitch = 0.55 if f.vel.length() > 64.0 and f.forward().y < 0.24 else 0.0
	return secs > 9.0 or f.mode == Flight.Mode.FLY and f.altitude > f.ground + 45.0


# ------------------------------------------------------------------ the text

func _process(dt: float) -> void:
	_shown = move_toward(_shown, 0.0 if gone else 1.0, dt * 1.6)
	if gone and _shown <= 0.0: visible = false
	queue_redraw()


## What is bolted to the plane.
static func fitted() -> Array:
	var out := []
	for k: String in ["gunner", "shield", "armour", "nimble", "engine", "hover", "radar"]:
		var many := int(Galaxy.upgrades.get(k, 0))
		if many > 0 and Shop.UPGRADES.has(k): out.append(String(Shop.UPGRADES[k].name) + ("  x%d" % many if many > 1 else ""))
	return out


func _draw() -> void:
	var s := get_viewport_rect().size
	var k := s.y / 1080.0
	var x := 110.0 * k
	var a := _shown
	if not loading: # shade behind the words, so they read over a bright sky
		for i in 6:
			var dark := func(at: float) -> Color: return Color(0.01, 0.02, 0.04, 0.6 * a * pow(1.0 - at / 6.0, 1.6))
			var from := i * 150.0 * k
			var to := from + 150.0 * k
			draw_polygon(PackedVector2Array([Vector2(from, 0), Vector2(to, 0), Vector2(to, s.y), Vector2(from, s.y)]), PackedColorArray([dark.call(i), dark.call(i + 1), dark.call(i + 1), dark.call(i)]))
	_say(Vector2(x, 236 * k), "FLIGHT", 92 * k, a, _font)
	_say(Vector2(x, 322 * k), "SIMULATOR", 92 * k, a, _font)
	if loading:
		_say(Vector2(x + 4 * k, 390 * k), "Loading" + ".".repeat(int(Time.get_ticks_msec() / 400) % 4), 26 * k, 0.7 * a, _thin)
		return
	var y := 470.0 * k
	if naming:
		_say(Vector2(x + 4 * k, y), "What is your name?", 27 * k, 0.9 * a, _thin)
		var blink := "|" if int(_t * 2.0) % 2 == 0 else ""
		_say(Vector2(x + 4 * k, y + 70 * k), typed + blink, 54 * k, a, _font)
		draw_rect(Rect2(x + 4 * k, y + 88 * k, 460 * k, 3 * k), Color(1.0, 0.72, 0.25, a))
		_say(Vector2(x + 4 * k, s.y - 70 * k), "Type your name        Enter  start        Esc  back", 20 * k, 0.6 * a, _thin)
		return
	if asking:
		_say(Vector2(x + 4 * k, y), "This replaces your saved game for good.", 27 * k, 0.9 * a, _thin)
		y += 64 * k
	var list := items()
	for i in list.size():
		var on := i == pick
		if on: draw_rect(Rect2(x, y - 27 * k, 5 * k, 34 * k), Color(1.0, 0.72, 0.25, a))
		_say(Vector2(x + 24 * k, y), list[i], 36 * k, a * (1.0 if on else 0.55), _font if on else _thin)
		y += 44 * k
		if list[i] == "Continue":
			var where := Galaxy.stars[back_to].title
			_say(Vector2(x + 24 * k, y - 8 * k), "%s%s      %s Galactic Credits      %d %s won over" % [Galaxy.pilot + "      " if Galaxy.pilot != "" else "", where, Hud.money(Galaxy.salvage), Galaxy.done.size(), "world" if Galaxy.done.size() == 1 else "worlds"], 21 * k, 0.7 * a, _thin)
			y += 28 * k
		y += 18 * k
	_say(Vector2(x + 4 * k, s.y - 70 * k), "Up  Down  choose        Enter  go        W A S D  look around", 20 * k, 0.6 * a, _thin)
	# the plane's own name, and what you put on it
	var right := s.x - 90 * k
	_say(Vector2(right - 900 * k, s.y - 104 * k), Hangar.title(Hangar.now()), 40 * k, 0.95 * a, _font, HORIZONTAL_ALIGNMENT_RIGHT, 900 * k)
	_say(Vector2(right - 1100 * k, s.y - 70 * k), "      ".join(fitted()) if not fitted().is_empty() else "as built", 20 * k, 0.7 * a, _thin, HORIZONTAL_ALIGNMENT_RIGHT, 1100 * k)


func _say(at: Vector2, t: String, big: float, a: float, f: Font, side := HORIZONTAL_ALIGNMENT_LEFT, wide := -1.0) -> void:
	draw_string(f, at + Vector2(1, 2), t, side, wide, int(big), Color(0, 0, 0, a * 0.4))
	draw_string(f, at, t, side, wide, int(big), Color(1, 1, 1, a))
