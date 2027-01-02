class_name Hud
extends Control
## Small and quiet: speed, height, boost, and what the keys do for the first few seconds.

var player: Player
var world_name := ""
var paused := false
var _torps := false # torpedoes are loaded in place of missiles
var _swapped := 0 # when that last changed
var asking := false # paused, and Enter was pressed: really to the main screen?
var _font: Font = SystemFont.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_font as SystemFont).font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
	queue_redraw()


## Text that would run past its space, or off the screen, is set smaller until it fits.
func _text(p: Vector2, s: String, size_px: int, a := 0.9, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0, tint := Color.WHITE) -> void:
	var room := (w - 48.0 * get_viewport_rect().size.y / 1080.0 if w > get_viewport_rect().size.x * 0.9 else w) if w > 0.0 else get_viewport_rect().size.x - p.x - 24.0
	if s.length() > 12 and room > 40.0:
		var long := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		if long > room: size_px = maxi(int(size_px * room / long), 9)
	draw_string(_font, p + Vector2(1, 2), s, align, w, size_px, Color(0, 0, 0, a * 0.45))
	draw_string(_font, p, s, align, w, size_px, Color(tint, a))


func _wreck_text(s: Vector2, k: float) -> void:
	var a := clampf((player.dead_for - 0.9) * 1.5, 0.0, 1.0)
	if a > 0.0:
		if player.law.wasted(player): # the police got you
			draw_rect(Rect2(Vector2(0, s.y * 0.38), Vector2(s.x, s.y * 0.20)), Color(0, 0, 0, 0.45 * a))
			_text(Vector2(0, s.y * 0.38 + 146 * k), "WASTED", int(lerpf(230.0, 130.0, minf(a * 1.4, 1.0)) * k), a, HORIZONTAL_ALIGNMENT_CENTER, s.x, Color(0.78, 0.10, 0.08))
		_text(Vector2(0, s.y * 0.80), player.flight.wreck_reason, int(42 * k), 0.95 * a, HORIZONTAL_ALIGNMENT_CENTER, s.x)
		_text(Vector2(0, s.y * 0.80 + 46 * k), "Hold Delete  go back in time" + ("  (free)" if player.toll() > 0 else "") + "        Enter  start over" + ("  (%d credits)" % player.toll() if player.toll() > 0 else ""), int(23 * k), 0.85 * a, HORIZONTAL_ALIGNMENT_CENTER, s.x)


## A message in the middle of the screen, on as many lines as it needs.
func _news(t: String, y: float, a: float, s: Vector2, k: float) -> void:
	var size := int((25 if t.length() < 90 else 22) * k)
	var line := ""
	for word: String in t.split(" "):
		var more := line + (" " if line != "" else "") + word
		if line.strip_edges() != "" and _font.get_string_size(more, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > minf(1180.0 * k, s.x * 0.66):
			_text(Vector2(0, y), line.strip_edges(), size, a, HORIZONTAL_ALIGNMENT_CENTER, s.x)
			y += size * 1.35
			line = word
		else: line = more
	_text(Vector2(0, y), line.strip_edges(), size, a, HORIZONTAL_ALIGNMENT_CENTER, s.x)


## What you are doing, and under it what to do now.
func _task(t: String, y: float, k: float, tone: Color) -> void:
	var cut := t.find("      ")
	_text(Vector2(64 * k, y * k), t if cut < 0 else t.left(cut), int(21 * k), 0.95, HORIZONTAL_ALIGNMENT_LEFT, -1, tone)
	if cut >= 0: _text(Vector2(64 * k, (y + 27.0) * k), t.substr(cut).strip_edges(), int(20 * k), 0.9, HORIZONTAL_ALIGNMENT_LEFT, -1, Color(1, 1, 1))


## Who is talking, and what the story wants from you.
func _story(s: Vector2, k: float) -> void:
	var st := player.story
	if st.line() != "" and (player.missions == null or not player.missions.busy()) and (player.jobs == null or player.jobs.line() == ""): _task(st.line(), 64.0, k, Story.GOLD)
	if st.now.is_empty() or player.rewinding > 0.0: return
	var who: Array = Story.WHO[st.now[0]]
	var tone := Color(String(who[1]))
	var a := clampf(minf(st.said_for, st.now_for - st.said_for) * 4.0, 0.0, 1.0)
	var w := 900.0 * k
	var x := (s.x - w) * 0.5
	var size := int(23 * k)
	var high := _font.get_multiline_string_size(st.now[1], HORIZONTAL_ALIGNMENT_LEFT, w - 48 * k, size).y
	var y := s.y - 84 * k - high
	draw_rect(Rect2(x, y - 40 * k, w, high + 56 * k), Color(0.02, 0.03, 0.05, 0.62 * a))
	draw_rect(Rect2(x, y - 40 * k, 5 * k, high + 56 * k), Color(tone, a))
	_text(Vector2(x + 24 * k, y - 12 * k), String(who[0]), int(18 * k), a, HORIZONTAL_ALIGNMENT_LEFT, -1, tone)
	draw_multiline_string(_font, Vector2(x + 24 * k, y + 16 * k), st.now[1], HORIZONTAL_ALIGNMENT_LEFT, w - 48 * k, size, -1, Color(1, 1, 1, 0.96 * a))


func _on_screen(p: Vector3, s: Vector2) -> Vector2:
	var c := player.cam
	if c.is_position_behind(p): return Vector2(-1, -1)
	return c.unproject_position(p) * s / c.get_viewport().get_visible_rect().size


## Where to look for a place, and how far it is. What lies round the planet is on the horizon in the direction of the
## shortest way there, not somewhere under your feet.
static func way_to(p: Vector3, me: Vector3, radius: float) -> Array:
	var q := p + Vector3(0, radius, 0)
	var flat := Vector2(q.x, q.z)
	var round_ := atan2(flat.length(), q.y)
	var dip := acos(clampf(radius / (radius + maxf(me.y, 1.0)), -1.0, 1.0))
	if round_ <= dip + acos(clampf(radius / maxf(q.length(), radius), -1.0, 1.0)) + 0.01 or flat.length() < 1.0: return [p, p.distance_to(me)]
	flat = flat.normalized()
	return [me + Vector3(flat.x, -tan(minf(dip, 1.2)), flat.y) * 20000.0, round_ * radius]


func _way(p: Vector3) -> Array:
	return way_to(p, player.war.me(), player.frame.radius)


const FOE := Color(1.0, 0.36, 0.26)
const PAL := Color(0.45, 1.0, 0.6)

## Enemies, your lock, incoming missiles, hull, and what you carry.
func _battle(s: Vector2, k: float) -> void:
	var war := player.war
	var mid := s * 0.5
	for u in war.units:
		if not u.alive or u.falling >= 0.0: continue
		var foe := war.hostile(0, u.team)
		if war.fair(u) and u.hidden and u != war.mark: continue # behind a mountain you do not see it either; the radar may
		var far := u.pos.distance_to(war.me())
		if far > 6500.0: continue
		var c := _on_screen(u.pos, s)
		var col := FOE if foe else PAL
		if u.team >= Unit.Team.HOLD and player.front and player.front.side < 0 and not player.front.over: col = player.front.color(u.team - Unit.Team.HOLD)
		if u == war.mark:
			var r := lerpf(34.0, 19.0, war.lock) * k
			if c.x >= 0.0 and Rect2(Vector2.ZERO, s).has_point(c):
				for q in 4: # brackets close in as the lock builds
					var a := q * PI / 2.0 + PI / 4.0 + (1.0 - war.lock) * 1.2
					draw_arc(c, r * 1.3, a - 0.42, a + 0.42, 8, Color(col, 0.95), (2.4 if war.lock >= 1.0 else 1.5) * k, true)
				var ready := (war.torpedoes_left if war.wants_torpedo() else war.missiles_left) >= 1.0
				if war.lock >= 1.0: _text(c + Vector2(-150 * k, r * 1.6 + 20 * k), "LOCKED    Shift  %s" % ("torpedo" if war.wants_torpedo() else "missile") if ready else "LOCKED    reloading", int(20 * k), 0.95 if ready else 0.6, HORIZONTAL_ALIGNMENT_CENTER, 300 * k)
				else: _text(c + Vector2(-150 * k, r * 1.6 + 20 * k), "locking" if far <= War.sight() else "too far for a missile", int(17 * k), 0.7, HORIZONTAL_ALIGNMENT_CENTER, 300 * k)
				if u.team >= Unit.Team.HOLD and player.front and player.front.open(): # who it is, and what a hit means
					var who: int = u.team - Unit.Team.HOLD
					_text(c + Vector2(r * 1.6, -18 * k), player.front.called(who), int(17 * k), 0.95, HORIZONTAL_ALIGNMENT_LEFT, -1, col)
					_text(c + Vector2(-220 * k, r * 1.6 + 42 * k), "Hit it to fight for  %s" % player.front.called(1 - who), int(16 * k), 0.8, HORIZONTAL_ALIGNMENT_CENTER, 440 * k, player.front.color(1 - who).lerp(Color.WHITE, 0.55))
				_text(c + Vector2(r * 1.6, 2 * k), "%s  %.1f km" % [u.title if u.title != "" else String(u.spec.say), far / 1000.0], int(16 * k), 0.85)
				draw_rect(Rect2(c + Vector2(r * 1.6, 9 * k), Vector2(70 * k, 3 * k)), Color(0, 0, 0, 0.4))
				draw_rect(Rect2(c + Vector2(r * 1.6, 9 * k), Vector2(70 * k * clampf(u.hp / float(u.spec.hp), 0, 1), 3 * k)), col)
				var lead := war.lead_for(u)
				if lead.length() < maxf(1900.0, float(player.guns.gear.get("reach", 0.0))):
					var lc := _on_screen(war.me() + lead, s)
					if lc.x >= 0.0:
						draw_line(c, lc, Color(col, 0.35), 1.2 * k, true)
						draw_arc(lc, 7 * k, 0, TAU, 20, Color(1, 0.9, 0.5, 0.95), 2.0 * k, true)
				continue
		if c.x >= 0.0 and Rect2(Vector2.ZERO, s).has_point(c):
			var q := 6.0 * k
			draw_polyline(PackedVector2Array([c + Vector2(-q, -q * 2.4), c + Vector2(0, -q * 1.4), c + Vector2(q, -q * 2.4)]), Color(col, clampf(1.2 - far / 6500.0, 0.25, 0.9)), 2.0 * k, true)
		if u.title != "" and c.x >= 0.0: _text(c + Vector2(-60 * k, -20 * k), u.title, int(14 * k), 0.9 if foe else 0.6, HORIZONTAL_ALIGNMENT_CENTER, 120 * k, FOE if foe else Color.WHITE)
		elif foe and c.x < 0.0 and far < 2600.0 and u.hunting and u.target == null: # someone behind or beside you
			_edge(u.pos, s, k, Color(col, 0.7), 9.0)
	# which way to turn: the one you have marked, or else the nearest enemy
	var next := war.mark if war.mark else war.nearest_foe(9000.0, true, true)
	if next == null: next = war.nearest_foe() # nobody in sight: which way to look
	if next:
		var nc := _on_screen(next.pos, s)
		if nc.x < 0.0 or not Rect2(Vector2.ZERO, s).has_point(nc):
			_edge(next.pos, s, k, Color(FOE, 0.95), 15.0, 0.28)
		elif next != war.mark and not next.hidden:
			draw_arc(nc, 24 * k, 0, TAU, 28, Color(FOE if war.hostile(0, next.team) else player.front.color(next.team - Unit.Team.HOLD), 0.8), 1.8 * k, true)
			var gap := next.pos.distance_to(war.me())
			_text(nc + Vector2(-170 * k, 48 * k), "%s  %.1f km    %s" % [next.spec.say, gap / 1000.0, "get closer to lock" if gap > War.sight() else "point at it to lock"], int(17 * k), 0.8, HORIZONTAL_ALIGNMENT_CENTER, 340 * k)
	for m in war.incoming():
		var far := m.pos.distance_to(war.me())
		_edge(m.pos, s, k, Color(1, 0.2, 0.1, 0.65 + 0.35 * sin(far * 0.1)), 17.0, 0.16)
	if not war.incoming().is_empty():
		var near := war.incoming()[0].pos.distance_to(war.me())
		_text(Vector2(0, s.y * 0.24), "MISSILE  %d m      Command  flares" % int(near) if war.flares_left >= 1.0 else "MISSILE  %d m      turn hard" % int(near), int(28 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	elif war.locking > 0.25:
		_text(Vector2(0, s.y * 0.24), "Being locked", int(22 * k), 0.8, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	# your shots landing: four short strokes round the sight, red and wider when it goes down
	if war.hit_mark > 0.0 or war.kill_mark > 0.0:
		var c := _on_screen(war.me() + player.flight.forward() * 900.0, s)
		if c.x >= 0.0:
			for i in 4:
				var d := Vector2.from_angle(PI / 4.0 + i * PI / 2.0)
				if war.kill_mark > 0.0:
					var r := lerpf(34.0, 16.0, war.kill_mark) * k
					draw_line(c + d * r, c + d * (r + 15 * k), Color(1.0, 0.25, 0.15, minf(war.kill_mark * 1.6, 1.0)), 3.4 * k, true)
				else: draw_line(c + d * 13 * k, c + d * 22 * k, Color(1, 1, 1, war.hit_mark), 2.4 * k, true)
	# right side: missiles, flares, hull
	var x := s.x - 64.0 * k
	var y := s.y - 70.0 * k
	var torps := war.wants_torpedo()
	if torps != _torps:
		_torps = torps
		_swapped = Time.get_ticks_msec()
	var fresh := clampf(1.0 - (Time.get_ticks_msec() - _swapped) / 1800.0, 0.0, 1.0) if _swapped > 0 else 0.0 # just swapped: they light up
	for i in War.carry("torpedo" if torps else "missile"):
		var full := clampf((war.torpedoes_left if torps else war.missiles_left) - i, 0.0, 1.0)
		var r := Rect2(x - (i + 1) * 20 * k, y - 30 * k, 8 * k, 34 * k)
		var tone := Color(0.45, 0.85, 1.0) if torps else Color.WHITE
		if torps: # fatter, with a round nose
			r = Rect2(r.position + Vector2(-2 * k, 6 * k), Vector2(12 * k, 28 * k))
			draw_circle(r.position + Vector2(6 * k, 0), 6 * k, Color(tone, 0.95) if full >= 1.0 else Color(0, 0, 0, 0.35))
		draw_rect(r, Color(0, 0, 0, 0.35))
		draw_rect(Rect2(r.position + Vector2(0, r.size.y * (1.0 - full)), Vector2(r.size.x, r.size.y * full)), Color(tone, 0.95 if full >= 1.0 else 0.35))
	_text(Vector2(x - 330 * k, y + 26 * k), "torpedoes" if torps else "missiles", int((17 + 7 * fresh) * k), 0.6 + 0.4 * fresh, HORIZONTAL_ALIGNMENT_RIGHT, 330 * k)
	# from left to right as the keys lie: flares, bombs, missiles
	for i in War.carry("flare"):
		var full := clampf(war.flares_left - i, 0.0, 1.0)
		var at := Vector2(x - (260 + i * 20) * k, y - 13 * k)
		for size: float in [9.0, 9.0 * sqrt(full)]:
			if size > 0.5: _star(at, size * k, Color(0, 0, 0, 0.35) if size == 9.0 and full < 1.0 else Color(1, 0.85, 0.5, 0.95 if full >= 1.0 else 0.4))
	_text(Vector2(x - 450 * k, y + 26 * k), "flares", int(17 * k), 0.6, HORIZONTAL_ALIGNMENT_RIGHT, 200 * k)
	for i in War.carry("bomb"):
		var full := clampf(war.bombs.left - i, 0.0, 1.0)
		var at := Vector2(x - (135 + i * 20) * k, y - 13 * k)
		draw_circle(at, 7 * k, Color(0, 0, 0, 0.35))
		draw_circle(at, 7 * k * sqrt(full), Color(1, 1, 1, 0.95 if full >= 1.0 else 0.35))
	_text(Vector2(x - 325 * k, y + 26 * k), "bombs", int(17 * k), 0.6, HORIZONTAL_ALIGNMENT_RIGHT, 200 * k)
	if player.fires and player.fires.tank > 0.02: # water aboard
		var w := Rect2(x - 340 * k, y - 104 * k, 340 * k, 5 * k)
		draw_rect(w, Color(0, 0, 0, 0.35))
		draw_rect(Rect2(w.position + Vector2(w.size.x * (1.0 - player.fires.tank), 0), Vector2(w.size.x * player.fires.tank, w.size.y)), Color(0.35, 0.7, 1.0, 0.95))
		if player.fires.tank >= 0.35 and player.fires.near(): _text(Vector2(0, s.y * 0.74), "Option  drop the water", int(24 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	if player.fires: # what burns
		for b in player.fires.fires:
			var bc := _on_screen(player.fires._place(b), s)
			if bc.x >= 0.0 and Rect2(Vector2.ZERO, s).has_point(bc): draw_arc(bc, 13 * k, 0, TAU, 3, Color(1.0, 0.5, 0.1, 0.9), 2.4 * k, true)
	if war.bombs.aim and war.bombs.left >= 1.0: # what a bomb let go now would steer onto
		var bc := _on_screen(war.bombs.aim.pos, s)
		if bc.x < 0.0 or not Rect2(Vector2.ZERO, s).grow(-60 * k).has_point(bc): bc = Vector2(s.x * 0.5, s.y * 0.80) # under your nose
		var q := 15.0 * k
		draw_polyline(PackedVector2Array([bc + Vector2(-q, -q), bc + Vector2(q, -q), bc + Vector2(q, q), bc + Vector2(-q, q), bc + Vector2(-q, -q)]), Color(1, 0.75, 0.2, 0.95), 2.2 * k, true)
		_text(bc + Vector2(-150 * k, -q - 9 * k), "Option  bomb the %s" % String(war.bombs.aim.spec.say).to_lower(), int(18 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, 300 * k)
	if player.earned_for > 0.0:
		var tint := FOE if player.earned < 0 else Color.WHITE
		draw_string(_font, Vector2(0, s.y * 0.70), "%+d credits" % player.earned + ("      " + player.earned_why if player.earned_why != "" else ""), HORIZONTAL_ALIGNMENT_CENTER, s.x, int(24 * k), Color(tint, 0.95 * clampf(player.earned_for, 0.0, 1.0)))
	if player.law.stars() > 0: # how badly the police want you
		var n := player.law.stars()
		for i in 5: _star(Vector2(s.x * 0.5 + (i - 2) * 34 * k, s.y * 0.165 + 34 * k), 12 * k, Color(1.0, 0.85, 0.3, (0.95 if not player.law.wanted or fmod(player.time, 0.6) < 0.42 else 0.4) if i < n else 0.16))
		if player.law.escaping: _text(Vector2(0, s.y * 0.165 + 76 * k), "Losing them:  %d" % ceili(player.law.left()), int(18 * k), 0.9, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	var hb := Rect2(x - 340 * k, y - 88 * k + 70 * k - 70 * k, 340 * k, 7 * k)
	draw_rect(hb, Color(0, 0, 0, 0.35))
	var hurt := player.hull / 100.0
	draw_rect(Rect2(hb.position + Vector2(hb.size.x * (1.0 - hurt), 0), Vector2(hb.size.x * hurt, hb.size.y)), Color(1, 1, 1, 0.9) if hurt > 0.35 else Color(1, 0.35, 0.2))
	if player.field_most > 0.0: # the force field, over the hull
		draw_rect(Rect2(hb.position + Vector2(hb.size.x * (1.0 - player.field / player.field_most), -7 * k), Vector2(hb.size.x * player.field / player.field_most, 4 * k)), Color(0.35, 0.8, 1.0, 0.95))
	var state := ""
	if player.mending > 0.0: state = "Repairing  %d%%" % int(player.hull) if player.hull < 100.0 else "Repaired"
	elif player.hull <= 22.0: state = "GOING DOWN.  Glide to a landing"
	elif player.hull <= 45.0: state = "Badly hit.  Land to repair"
	elif player.hull <= 70.0: state = "Damaged"
	if state != "": _text(Vector2(0, s.y * 0.87), state, int(24 * k), 0.95 if player.hull <= 45.0 or player.mending > 0.0 else 0.7, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	var cam := player.campaign
	if cam and player.hull <= 60.0: # the way to the nearest runway that will take you
		var help_at := cam.nearest_help()
		if help_at:
			var hw := _way(cam.place(help_at) + Vector3(0, 30, 0))
			var hp: Vector3 = hw[0]
			var hc := _on_screen(hp, s)
			if hc.x >= 0.0 and Rect2(Vector2.ZERO, s).grow(-40 * k).has_point(hc):
				draw_line(hc - Vector2(8 * k, 0), hc + Vector2(8 * k, 0), PAL, 3.0 * k)
				draw_line(hc - Vector2(0, 8 * k), hc + Vector2(0, 8 * k), PAL, 3.0 * k)
				_text(hc + Vector2(-150 * k, 28 * k), "repairs  %.1f km" % (float(hw[1]) / 1000.0), int(17 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, 300 * k)
			else: _edge(hp, s, k, Color(PAL, 0.9), 12.0, 0.33)
	if player.net and player.net.state != "off":
		var line := "Looking for a friend on this wifi.  Press N on the other Mac too" if player.net.state == "looking" else ("Duel" if player.net.duel else "Flying together")
		_text(Vector2(s.x - 764 * k, 94 * k), line, int(18 * k), 0.8, HORIZONTAL_ALIGNMENT_RIGHT, 700 * k)
	if cam:
		var g := cam.goal()
		if g:
			var gp := cam.place(g) + Vector3(0, (20.0 if g.form == "sunken" else 260.0) if g.kind == "base" else ({"port": 120.0, "capital": 240.0, "beast": 260.0, "warden": 0.0}.get(g.kind, 1500.0)), 0)
			var gw := _way(gp)
			gp = gw[0]
			var gc := _on_screen(gp, s)
			var away: float = gw[1]
			var tone := Color(1, 0.86, 0.5, 0.9)
			if gc.x >= 0.0 and Rect2(Vector2.ZERO, s).grow(-40 * k).has_point(gc):
				var q := 7.0 * k
				draw_polyline(PackedVector2Array([gc + Vector2(0, -q), gc + Vector2(q, 0), gc + Vector2(0, q), gc + Vector2(-q, 0), gc + Vector2(0, -q)]), tone, 1.8 * k, true)
				_text(gc + Vector2(-150 * k, -16 * k), "%s  %.1f km" % [g.title, away / 1000.0], int(17 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, 300 * k)
			else: _edge(gp, s, k, Color(tone, 0.7), 10.0, 0.40)
		if player.gates and player.gates.next >= 0: # the gate to fly through now, and the seconds left
			var np := player.gates.mark()
			var nc := _on_screen(np, s)
			var gold := Color(1.0, 0.8, 0.4, 0.95)
			if nc.x >= 0.0 and Rect2(Vector2.ZERO, s).grow(-40 * k).has_point(nc): draw_arc(nc, 26 * k, 0, TAU, 32, gold, 2.4 * k, true)
			else: _edge(np, s, k, gold, 15.0, 0.30)
			_text(Vector2(0, s.y * 0.19), "Gate %d of %d      %.1f" % [player.gates.passed + 1, Gates.COUNT, player.gates.left], int(24 * k), 0.9, HORIZONTAL_ALIGNMENT_CENTER, s.x)
		_front(s, k)
		_ledger(s, k)
		var raid := cam.raid()
		if raid and player.shop.site == null and not (player.front and player.front.fighting()):
			var left := cam._left(raid.raiders)
			var line := "Raid on %s      " % raid.title + ("" if cam.waves(raid) == 1 else "wave %d of %d      " % [raid.wave, cam.waves(raid)])
			_text(Vector2(0, 92 * k), line + ("%d left" % left if left > 0 else "more on the way"), int(20 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, s.x)
		if player.folk and player.folk.stolen:
			var rp := player.folk.stolen.pos + Vector3(0, 6, 0)
			var rc := _on_screen(rp, s)
			if rc.x >= 0.0 and Rect2(Vector2.ZERO, s).grow(-40 * k).has_point(rc):
				draw_arc(rc, 17 * k, 0, TAU, 28, Color(1, 0.3, 0.25, 0.95), 2.2 * k, true)
				_text(rc + Vector2(-150 * k, -26 * k), "stolen car  %.1f km" % (rp.distance_to(war.me()) / 1000.0), int(17 * k), 0.9, HORIZONTAL_ALIGNMENT_CENTER, 300 * k)
			else: _edge(rp, s, k, Color(1, 0.3, 0.25, 0.9), 13.0, 0.31)
		_compass(cam, s, k)
		if cam.said_for > 0.0: _news(cam.said, s.y * (0.13 if player.shop.site == null else 0.45), 0.95 * clampf(cam.said_for, 0.0, 1.0), s, k)
	# weapon, its heat, and its quirk for a few seconds
	var gun := player.guns
	var gc2 := Color(gun.gear.color[0], gun.gear.color[1], gun.gear.color[2]).lerp(Color.WHITE, 0.35)
	_text(Vector2(x - 500 * k, y - 104 * k), String(gun.gear.name), int(19 * k), 0.9, HORIZONTAL_ALIGNMENT_RIGHT, 500 * k)
	if player.named_for > 0.0: _text(Vector2(x - 700 * k, y - 130 * k), String(gun.gear.note), int(17 * k), 0.7 * clampf(player.named_for, 0, 1), HORIZONTAL_ALIGNMENT_RIGHT, 700 * k)
	if float(gun.gear.heat) > 0.0 or float(gun.gear.spin) > 0.0:
		var level := gun.heat if float(gun.gear.heat) > 0.01 else gun.spin
		draw_rect(Rect2(x - 340 * k, y - 76 * k, 340 * k * clampf(level, 0, 1), 3 * k), Color(1, 0.3, 0.15) if gun.jammed else gc2)
		if gun.cooled() < 1.0: draw_rect(Rect2(x - 340 * k, y - 76 * k, 340 * k * gun.cooled(), 3 * k), Color(0.4, 0.6, 1.0, 0.6))
	if player.hit_flash > 0.01: # red at the edges, strongest on the side it came from
		var a := player.hit_flash * 0.34
		for i in 10:
			draw_rect(Rect2(Vector2.ONE * i * 9 * k, s - Vector2.ONE * i * 18 * k), Color(1, 0.12, 0.05, a * (1.0 - i / 10.0)), false, 9 * k)
		_edge(player.hit_from, s, k, Color(1, 0.3, 0.2, player.hit_flash), 13.0, 0.2)


## The war here: how strong each side still is, and how to join.
## After a battle: what each of the three powers thinks of you now.
func _ledger(s: Vector2, k: float) -> void:
	var f := player.front
	if f == null or f.ledger_for <= 0.0: return
	var a := clampf(f.ledger_for, 0.0, 1.0)
	var x := s.x * 0.5 - 250 * k
	draw_rect(Rect2(x - 20 * k, 250 * k, 540 * k, 128 * k), Color(0.01, 0.016, 0.035, 0.5 * a))
	_text(Vector2(x, 276 * k), "What they think of you now", int(17 * k), 0.75 * a)
	for i in 3:
		var y := (306 + i * 27) * k
		var change := float(Powers.regard[i]) - float(f.ledger[i])
		_text(Vector2(x, y), Powers.title(i), int(19 * k), a, HORIZONTAL_ALIGNMENT_LEFT, -1, Powers.color(i))
		_text(Vector2(x + 190 * k, y), Powers.standing(i), int(19 * k), a)
		if absf(change) > 0.01: _text(Vector2(x + 380 * k, y), "%s%.1f" % ["+" if change > 0.0 else "-", absf(change)], int(19 * k), a, HORIZONTAL_ALIGNMENT_RIGHT, 120 * k, PAL if change > 0.0 else FOE)


func _front(s: Vector2, k: float) -> void:
	var f := player.front
	if f == null or f.over or f.waiting(): return
	var at := f.centre() + Vector3(0, 500, 0)
	var away := f.centre().distance_to(player.war.me())
	if away > 3000.0:
		var c := _on_screen(at, s)
		if c.x >= 0.0 and Rect2(Vector2.ZERO, s).grow(-40 * k).has_point(c):
			_swords(c, k * 1.5, FOE)
			_text(c + Vector2(-150 * k, 32 * k), "battle  %.1f km" % (away / 1000.0), int(17 * k), 0.9, HORIZONTAL_ALIGNMENT_CENTER, 300 * k)
		else: _edge(at, s, k, Color(FOE, 0.9), 13.0, 0.36)
	if not f.fighting(): return
	var y := 88.0 * k
	var w := 300.0 * k
	for i in 2:
		var left := i == 0
		var x := s.x * 0.5 - w - 14 * k if left else s.x * 0.5 + 14 * k
		var full := w * f.strength(i) / 100.0
		draw_rect(Rect2(x, y, w, 7 * k), Color(0, 0, 0, 0.4))
		draw_rect(Rect2(x + (w - full if left else 0.0), y, full, 7 * k), f.color(i))
		_text(Vector2(x, y - 8 * k), f.called(i) + ("   (you)" if f.side == i else ""), int(16 * k), 0.95 if f.side == i else 0.75, HORIZONTAL_ALIGNMENT_RIGHT if left else HORIZONTAL_ALIGNMENT_LEFT, w)
	_swords(Vector2(s.x * 0.5, y + 2 * k), k, Color.WHITE)
	if f.side < 0 and away < 6000.0: _text(Vector2(0, s.y * 0.24), "Shoot at the side you want to fight.  The other one hires you", int(24 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)


func _swords(c: Vector2, k: float, tone: Color) -> void:
	for q: float in [-1.0, 1.0]:
		draw_line(c + Vector2(-7 * q, -7) * k, c + Vector2(6 * q, 6) * k, tone, 2.0 * k, true)
		draw_line(c + Vector2(6.5 * q, 1.5) * k, c + Vector2(1.5 * q, 6.5) * k, tone, 1.6 * k, true)


const SECRET := Color(0.82, 0.62, 1.0)

## Everything there is to find: [place, sign, name, colour, how bright].
func places(cam: Campaign) -> Array:
	var list := []
	if cam == null: return list
	for x in cam.sites:
		var mine: bool = x.state in ["won", "friend"]
		list.append([cam.place(x), "market" if Style.is_market(x) else ("town" if x.kind == "base" else "fleet"), x.title + ("  capital" if x.capital else "") + ("  great market" if Style.is_market(x) else ""), PAL if mine else Color(1, 0.86, 0.5), 0.55 if mine else 1.0])
	if player.front and not player.front.over: list.append([player.front.centre(), "war", "Battle", FOE, 1.0])
	var old: Dictionary = Galaxy.taken.get(Galaxy.here, {})
	if player.hollow and not old.has("Hollow"): list.append([player.hollow.position, "?", "A strange moon", SECRET, 1.0])
	if player.gates and not player.gates.open and not player.gates._rings.is_empty(): list.append([player.gates._rings[0].position, "?", "Old stones", SECRET, 1.0])
	if player.lift and not player.lift.reached: list.append([player.lift.position, "?", "A cable into the sky", SECRET, 1.0])
	if player.oddity and not player.oddity.got: list.append([player.frame.to_world(player.oddity.at[0], player.oddity.at[1], player.oddity.at[2]), "?", "Something that should not be here", SECRET, 1.0])
	if player.surprises and not player.surprises.wreck_at.is_empty() and not player.surprises.wreck_met:
		var d := player.surprises.wreck_at
		list.append([player.frame.to_world(d[0], d[1], d[2]), "?", "Something in the deep", SECRET, 1.0])
	if player.gorge: list.append([player.gorge.place(6), "?", "The long canyon", Color(1.0, 0.7, 0.45), 0.8])
	if player.volcano: list.append([player.volcano.position, "?", "Volcano", Color(1.0, 0.5, 0.2), 0.8])
	if player.smugglers and player.smugglers.open(): list.append([player.smugglers.place(), "?", "Black sails" if player.smugglers.kind == "ship" else "A market on no map", SECRET, 1.0])
	if player.orbit:
		if player.orbit.whole(): list.append([player.orbit.place(), "fleet", "%s,  in orbit" % player.orbit.title, FOE, 1.0])
		if player.orbit.harbour: list.append([player.orbit.harbour.where.origin, "market", player.orbit.site.title, Color(1, 0.86, 0.5), 1.0])
	if player.outposts:
		for x in player.outposts.posts: if not x.gone: list.append([player.outposts.place(x), x.kind, Outposts.NAMES[x.kind], FOE, 0.9])
	return list


static func money(n: int) -> String:
	var t := str(n)
	return t if n < 1000 else t.left(-3) + "," + t.right(3)


## One of those signs.
func _mark(sign_: String, c: Vector2, k: float, tone: Color) -> void:
	match sign_:
		"town": draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 6) * k, c + Vector2(-6, -2) * k, c + Vector2(0, -8) * k, c + Vector2(6, -2) * k, c + Vector2(6, 6) * k]), tone)
		"market": # two roofs: there is more to buy
			for q: float in [-6.0, 6.0]: draw_colored_polygon(PackedVector2Array([c + Vector2(q - 5, 6) * k, c + Vector2(q - 5, -3) * k, c + Vector2(q, -9) * k, c + Vector2(q + 5, -3) * k, c + Vector2(q + 5, 6) * k]), tone)
		"war": _swords(c, k, tone)
		"fleet": draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7) * k, c + Vector2(7, 0) * k, c + Vector2(0, 7) * k, c + Vector2(-7, 0) * k]), tone)
		"dish":
			draw_arc(c + Vector2(0, -3) * k, 6 * k, 0.1, PI - 0.1, 12, tone, 2.4 * k, true)
			draw_line(c + Vector2(0, 3) * k, c + Vector2(0, 8) * k, tone, 2.0 * k, true)
		"depot": for q: float in [-4.0, 4.0]: draw_rect(Rect2(c + Vector2(q - 3, -5) * k, Vector2(6, 11) * k), tone)
		"relay":
			draw_line(c + Vector2(0, -8) * k, c + Vector2(-4, 7) * k, tone, 1.8 * k, true)
			draw_line(c + Vector2(0, -8) * k, c + Vector2(4, 7) * k, tone, 1.8 * k, true)
		_: _sign(c, k, tone)


## Everything around you, along the top: towns, fleets, and question marks for secrets.
func _compass(cam: Campaign, s: Vector2, k: float) -> void:
	var list := places(cam)
	var y := 30.0 * k
	var half := 430.0 * k
	draw_line(Vector2(s.x * 0.5 - half, y + 13 * k), Vector2(s.x * 0.5 + half, y + 13 * k), Color(1, 1, 1, 0.22), 1.2 * k)
	draw_line(Vector2(s.x * 0.5, y + 9 * k), Vector2(s.x * 0.5, y + 17 * k), Color(1, 1, 1, 0.8), 1.6 * k)
	var fwd := player._look * Vector3.FORWARD
	var way := Vector2(fwd.x, fwd.z)
	if way.length() < 0.05: return
	var name_of := ""
	var closest := 0.14
	for e: Array in list:
		var p: Vector3 = e[0] - player.war.me()
		var flat := Vector2(p.x, p.z)
		var off := way.angle_to(flat)
		var edge := absf(off) > PI * 0.5
		var c := Vector2(s.x * 0.5 + clampf(off / (PI * 0.5), -1.0, 1.0) * half, y)
		var tone := Color(e[3], float(e[4]) * (0.35 if edge else 1.0))
		_mark(e[1], c, k, tone)
		if absf(off) < closest:
			closest = absf(off)
			name_of = "%s   %.1f km" % [e[2], float(_way(e[0])[1]) / 1000.0]
	if name_of != "": _text(Vector2(0, y + 36 * k), name_of, int(17 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, s.x)


func _star(c: Vector2, r: float, tone: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10: pts.append(c + Vector2.from_angle(-PI / 2.0 + i * PI / 5.0) * r * (1.0 if i % 2 == 0 else 0.45))
	draw_colored_polygon(pts, tone)


func _sign(c: Vector2, k: float, tone: Color) -> void:
	draw_string(_font, c + Vector2(-20 * k, 8 * k), "?", HORIZONTAL_ALIGNMENT_CENTER, 40 * k, int(24 * k), tone)


## An arrow on a ring around the middle, pointing at something in the world.
func _edge(p: Vector3, s: Vector2, k: float, col: Color, size_px: float, ring := 0.36) -> void:
	var l := player.cam.global_basis.transposed() * (p - player.cam.position)
	var d := Vector2(l.x, -l.y)
	d = d.normalized() if d.length() > 0.01 else Vector2.DOWN
	var c := s * 0.5 + d * s.y * ring
	var q := size_px * k
	var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([c + d * q, c - d * q * 0.5 + n * q * 0.7, c - d * q * 0.5 - n * q * 0.7]), col)


## Cards while you stand in a town.
func _shop(s: Vector2, k: float) -> void:
	var shop := player.shop
	var row := shop.shelf()
	var shown := mini(row.size(), 5)
	var first := clampi(row.find(shop.pick) - 2, 0, row.size() - shown)
	var gap := 20.0 * k
	var w := minf(376.0 * k, (s.x - 130.0 * k - gap * 4.0) / 5.0)
	var h := 176.0 * k
	var x0 := (s.x - w * shown - gap * (shown - 1)) * 0.5
	var y := s.y * 0.17
	var all := shop.shelves()
	draw_rect(Rect2(0, y - 98 * k, s.x, h + 168 * k), Color(0.01, 0.015, 0.03, 0.42))
	_text(Vector2(0, y - 60 * k), "%s%s        %s Galactic Credits" % [shop.site.title, ("  capital" if shop.site.capital else "") + ("  great market" if Style.is_market(shop.site) else ""), money(Galaxy.salvage)], int(27 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	for i in all.size(): # the shelves, W and S go between them
		var here: bool = all[i] == shop.offers[shop.pick].shelf
		_text(Vector2(s.x * 0.5 + (i - all.size() * 0.5) * 230 * k, y - 20 * k), Shop.SHELVES[all[i]], int(20 * k), 0.95 if here else 0.4, HORIZONTAL_ALIGNMENT_CENTER, 230 * k)
		if here: draw_rect(Rect2(s.x * 0.5 + (i - all.size() * 0.5 + 0.5) * 230 * k - 40 * k, y - 13 * k, 80 * k, 2 * k), Color(1, 1, 1, 0.9))
	if first > 0: _text(Vector2(x0 - 44 * k, y + h * 0.55), "<", int(34 * k), 0.9)
	if first + shown < row.size(): _text(Vector2(x0 + shown * (w + gap) + 2 * k, y + h * 0.55), ">", int(34 * k), 0.9)
	for i in shown:
		var number: int = row[first + i]
		var o: Dictionary = shop.offers[number]
		var on := number == shop.pick
		var r := Rect2(x0 + i * (w + gap), y, w, h)
		var a := 0.4 if o.sold else 1.0
		draw_rect(r, Color(0.02, 0.03, 0.05, 0.86 if on else 0.70))
		draw_rect(r, Color(1, 1, 1, 0.95 if on else 0.16), false, (2.4 if on else 1.0) * k)
		var line := {"weapon": Color(1.0, 0.62, 0.25), "pilot": Color(0.3, 0.8, 1.0), "rumour": Color(0.8, 0.6, 1.0)}.get(o.what, Color(0.45, 1.0, 0.6)) as Color
		if o.has("rare"): line = Color(1.0, 0.82, 0.25)
		draw_rect(Rect2(r.position, Vector2(w, 4 * k)), Color(line, a))
		_text(r.position + Vector2(18, 46) * k, o.name, int((25 if String(o.name).length() < 24 else 20) * k), 0.95 * a)
		draw_multiline_string(_font, r.position + Vector2(18, 78) * k, o.say, HORIZONTAL_ALIGNMENT_LEFT, w - 36 * k, int(17 * k), 2, Color(1, 1, 1, 0.72 * a))
		if o.has("rare") and not o.sold: _text(r.position + Vector2(0, 154 * k), "only here" if o.what == "paint" else "rare", int(16 * k), 0.75, HORIZONTAL_ALIGNMENT_RIGHT, w - 18 * k)
		if o.what == "paint": # what it looks like
			for q in 3: draw_rect(Rect2(r.end.x - (104 - q * 29) * k, r.position.y + 112 * k, 26 * k, 14 * k), Color(String(Style.paint(Galaxy.here).colours[q])))
		var poor := Galaxy.salvage < int(o.cost) or o.has("where")
		_text(r.position + Vector2(18, 154) * k, "Yours" if o.sold else ("Made at %s" % o.where if o.where != "" else "Not made any more") if o.has("where") else String(o.tag) if o.has("tag") else ("Free" if int(o.cost) == 0 else "%s credits%s" % [money(int(o.cost)), ",  made here" if o.has("local") else ""]), int(20 * k), (0.5 if poor else 0.95) * a)
	if shop.note != "": _text(Vector2(0, y + h + 40 * k), shop.note, int(22 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)


var map_open := false
var map_pick := 0
var star_map: StarMap
var _y := 0.0 # where the next line of text goes

const SHUT := Color(1.0, 0.72, 0.36)

func _map(s: Vector2, k: float) -> void:
	if star_map == null: return
	star_map.pick = map_pick
	draw_texture_rect(star_map.get_texture(), Rect2(Vector2.ZERO, s), false)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0)
	var goal := Story.star()
	var errand := Missions.star()
	var order: Array = [] # the picked one first, then the nearest: they get their names, whoever is behind them does not
	for st in Galaxy.stars:
		if st.links.is_empty(): continue # nobody knows about it yet
		var x := star_map.spot(st.number, s)
		if not x.is_empty(): order.append([1e9 if st.number == map_pick else float(x[1]), st, x])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var full: Array[Rect2] = []
	for o: Array in order:
		var st: Galaxy.Star = o[1]
		var x: Array = o[2]
		var c: Vector2 = x[0]
		var r := maxf(x[1], 5.0 * k)
		if not Rect2(Vector2.ZERO, s).grow(60 * k).has_point(c): continue
		var open := Routes.is_open(st.number)
		var known := Routes.known(st.number)
		var mine := st.number == map_pick
		if Galaxy.done.has(st.number): draw_arc(c, r + 5 * k, 0, TAU, 40, PAL if Galaxy.done[st.number] == "friend" else Color(1, 0.86, 0.5), 2.0 * k, true)
		if not open: _lock(c + Vector2(0, -r - 14 * k), k * (1.2 if known else 0.8), Color(SHUT, 1.0 if known else 0.3))
		var name_ := st.title if known else "?"
		var words := Rect2(c + Vector2(-62 * k, r + 8 * k), Vector2(124, 40) * k)
		var caller: bool = open and errand < 0 and not Missions.at(st.number).is_empty()
		if full.any(func(q: Rect2) -> bool: return q.intersects(words)): # no room for words: only a sign that somebody wants you
			if caller or st.number in [goal, errand]: draw_circle(c + Vector2(-r - 7 * k, -r) , 4.5 * k, Story.GOLD if st.number == goal else Color(0.45, 1.0, 0.8))
			continue
		full.append(words)
		_text(c + Vector2(-110 * k, r + 24 * k), name_, int((19 if mine else 15) * k), 1.0 if mine else (0.85 if open else (0.6 if known else 0.3)), HORIZONTAL_ALIGNMENT_CENTER, 220 * k, Color(0.5, 1.0, 0.8) if st.number == Galaxy.here else Color.WHITE)
		_y = c.y + r + 44 * k
		var tag := func(t: String, tone: Color) -> void:
			_text(Vector2(c.x - 110 * k, _y), t, int(14 * k), 1.0, HORIZONTAL_ALIGNMENT_CENTER, 220 * k, tone)
			_y += 18 * k
		if st.number == goal:
			draw_arc(c, r + (13.0 + 4.0 * pulse) * k, 0, TAU, 40, Story.GOLD, 2.6 * k, true)
			tag.call("story", Story.GOLD)
		if st.number == errand: tag.call("%s's mission" % Missions.called(Missions.current().who), Color(0.45, 1.0, 0.8))
		elif caller: tag.call(Missions.called(Missions.at(st.number)[0].who) + " needs a pilot", Color(0.45, 1.0, 0.8))
		if not Powers.war_at(st.number).is_empty(): _swords(c + Vector2(r + 20 * k, -r), k * 1.4, Color(1.0, 0.36, 0.26))
		if Powers.deals.has(st.number) and open: tag.call("double pay" if Powers.deals[st.number].kind == "double" else "half price", Color(0.45, 1.0, 0.6))
		if st.number == Powers.flagship: tag.call(String(Giant.ALL[Powers.flag_kinds[0]].name) if Powers.flag_kinds.size() == 1 else "%d great ships" % Powers.flag_kinds.size(), Color(1.0, 0.45, 0.3))
	# what is known about the one you picked
	var p := Galaxy.stars[map_pick]
	var open := Routes.is_open(map_pick)
	var known := Routes.known(map_pick)
	var fight := Powers.war_at(map_pick)
	var far := Galaxy.hops(map_pick)
	var box := Rect2(s.x * 0.5 - 620 * k, s.y - 236 * k, 1240 * k, 216 * k)
	draw_rect(box, Color(0.01, 0.016, 0.035, 0.74))
	draw_rect(Rect2(box.position, Vector2(box.size.x, 2 * k)), Color(0.5, 0.75, 1.0, 0.5) if open else Color(SHUT, 0.7))
	_y = box.position.y + 44 * k
	var row := func(t: String, size: int, a: float, tone := Color.WHITE, gap := 28.0) -> void:
		if t == "": return
		var fit := int(size * k)
		while fit > 10 and _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fit).x > box.size.x - 40 * k: fit -= 1
		_text(Vector2(box.position.x, _y), t, fit, a, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, tone)
		_y += gap * k
	row.call(p.title if known else "Unknown world", 34, 0.98, Color.WHITE, 30.0)
	row.call("%s     %s" % [Routes.RINGS[Routes.ring(map_pick)] if map_pick < Galaxy.COUNT else "On no chart", ("%d km across" % int(p.radius / 500.0)) if known else ""], 17, 0.6, Color(0.7, 0.85, 1.0), 27.0)
	if not known: row.call("Too far to make out.   Open a world beside it first", 19, 0.8)
	else:
		row.call(p.clue, 18, 0.82)
		if not open: row.call(Routes.how(map_pick), 19, 1.0, SHUT)
		elif not fight.is_empty(): row.call("%s is %s  %s.   About %d jumps until it is decided without you" % [Powers.title(fight.by), "making a sneak attack on" if fight.kind == "sneak" else "at war here with", Powers.defenders(fight), maxi(int(fight.left), 1)], 18, 1.0, Color(1.0, 0.5, 0.4))
		elif Powers.deal_at(map_pick) != "": row.call(Powers.deal_at(map_pick), 18, 1.0, Color(0.45, 1.0, 0.6))
		else: row.call(Powers.title(Powers.owner(map_pick)), 18, 0.95, Powers.color(Powers.owner(map_pick)))
		if open: row.call(Style.known_for(map_pick), 17, 0.95, Color(1.0, 0.82, 0.35))
	var how := "Enter or click again  JUMP"
	var toll := Routes.cost(map_pick)
	if map_pick == Galaxy.here: how = "You are here"
	elif toll > 0 and known: how = "Enter  buy your way in for %s credits" % money(toll) if Galaxy.salvage >= toll else "You have %s of %s credits" % [money(Galaxy.salvage), money(toll)]
	elif not open: how = "The way there is closed"
	elif far > 90: how = "No open lane leads there yet"
	elif far > Galaxy.jump_range(): how = "%d jumps away, your drive reaches %d.   Stop on a world between" % [far, Galaxy.jump_range()]
	_text(Vector2(box.position.x, box.end.y - 14 * k), how, int(20 * k), 1.0, HORIZONTAL_ALIGNMENT_CENTER, box.size.x, Color(0.6, 1.0, 0.85))
	_text(Vector2(0, 40 * k), "Arrows  look around        W / S  closer, farther        A / D or click  choose        M  close", int(17 * k), 0.6, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	# you
	var l := 48.0 * k
	var know := Story.WHO.keys().filter(func(w: String) -> bool: return Missions.trust(w) > 0)
	var deep := 84.0 + 25.0 * know.size() + 22.0 * (Galaxy.abilities.size() + Galaxy.parts.size() + Galaxy.goods.size())
	draw_rect(Rect2(l - 18 * k, 56 * k, (330.0 if Galaxy.abilities.is_empty() else 640.0) * k, deep * k), Color(0.01, 0.016, 0.035, 0.5))
	draw_rect(Rect2(s.x - 350 * k, 56 * k, 320 * k, (134.0 + 24.0 * Galaxy.wing.size()) * k), Color(0.01, 0.016, 0.035, 0.5))
	_text(Vector2(l, 84 * k), "%d of %d worlds open" % [range(Galaxy.COUNT).filter(func(i: int) -> bool: return Routes.is_open(i)).size(), Galaxy.COUNT], int(20 * k), 0.9)
	_text(Vector2(l, 112 * k), "%d of them won over" % Galaxy.done.size() + ("" if Galaxy.keys() == 0 else "        Keys  %d of %d" % [mini(Galaxy.keys(), Galaxy.KEYS), Galaxy.KEYS]), int(17 * k), 0.7)
	var yy := 148.0
	for w: String in know:
		_text(Vector2(l, yy * k), "%s %s" % [Missions.called(w), Missions.TITLES[mini(Missions.trust(w), 4)]], int(16 * k), 0.85, HORIZONTAL_ALIGNMENT_LEFT, -1, Color(String(Story.WHO[w][1])))
		yy += 25.0
	yy += 8.0
	for i in Galaxy.abilities.size():
		_text(Vector2(l, yy * k), "%s:  %s" % [Gear.ABILITIES[Galaxy.abilities[i]].name, Gear.ABILITIES[Galaxy.abilities[i]].say], int(14 * k), 0.55)
		yy += 22.0
	for i in Galaxy.parts.size():
		_text(Vector2(l, yy * k), String(Style.PARTS[Galaxy.parts[i]].name), int(14 * k), 0.7, HORIZONTAL_ALIGNMENT_LEFT, -1, Color(1.0, 0.82, 0.35))
		yy += 22.0
	for i in Galaxy.goods.size():
		_text(Vector2(l, yy * k), String(Goods.called(Galaxy.goods[i]).get("name", "")), int(14 * k), 0.65, HORIZONTAL_ALIGNMENT_LEFT, -1, Color(0.8, 0.6, 1.0))
		yy += 22.0
	var rx := s.x - 448 * k
	_text(Vector2(rx, 84 * k), "%s Galactic Credits" % money(Galaxy.salvage), int(20 * k), 0.95, HORIZONTAL_ALIGNMENT_RIGHT, 400 * k, Color(1.0, 0.86, 0.5))
	for i in 3: _text(Vector2(rx, (116 + i * 26) * k), "%s  %s" % [Powers.title(i), Powers.standing(i)], int(16 * k), 0.9, HORIZONTAL_ALIGNMENT_RIGHT, 400 * k, Powers.color(i))
	for i in Galaxy.wing.size(): if not Galaxy.wing[i].has("lost"): _text(Vector2(rx, (204 + i * 24) * k), "%s  %s     rank %d,  %d kills" % [Galaxy.trade(i), Galaxy.wing[i].name, Galaxy.rank(i) + 1, int(Galaxy.wing[i].kills)], int(15 * k), 0.7, HORIZONTAL_ALIGNMENT_RIGHT, 400 * k)


func _lock(c: Vector2, k: float, tone: Color) -> void:
	draw_rect(Rect2(c + Vector2(-5, -3) * k, Vector2(10, 8) * k), tone)
	draw_arc(c + Vector2(0, -3) * k, 3.4 * k, PI, TAU, 12, tone, 1.8 * k, true)


var map_world := false # the map shows the planet you are on; M again shows the stars
var world_marks: Array = [] # [{dir, height, name, sign, tone}]
var world_pick := {} # the one in the middle
var world_high := 0.0

## Everything you know about on this planet, by its place on the globe.
func places_on_world() -> Array:
	var out := []
	var f := player.frame
	for e: Array in places(player.campaign):
		var p: Vector3 = e[0] + Vector3(0, f.radius, 0)
		var d := f.dir_to_planet(p.normalized())
		out.append({"dir": [float(d.x), float(d.y), float(d.z)], "height": p.length() - f.radius, "name": e[2], "sign": e[1], "tone": Color(e[3], e[4])})
	var u := f.up_dir()
	var way := f.dir_to_planet((player._look * Vector3.FORWARD).slide(Vector3.UP).normalized())
	out.append({"dir": [float(u.x), float(u.y), float(u.z)], "height": 0.0, "name": "", "sign": "you", "tone": Color.WHITE, "way": way})
	return out


func _world(s: Vector2, k: float) -> void:
	var f := player.frame
	var edge := f.radius / (f.radius + world_high) # farther round than this is behind the planet
	var best := 210.0 * k
	world_pick = {}
	var view := func(d: Array, h: float) -> Vector2:
		var r := f.radius + maxf(h, 0.0)
		return _on_screen(f.to_world(d[0] * r, d[1] * r, d[2] * r), s)
	if player.skyway:
		for l in player.skyway.links: # roads
			var pts := PackedVector2Array()
			for i in range(0, l.dirs.size(), maxi(l.dirs.size() / 24, 1)):
				if l.dirs[i].dot(f.up_dir()) > edge: pts.append(view.call([l.dirs[i].x, l.dirs[i].y, l.dirs[i].z], 0.0))
			if pts.size() > 1: draw_polyline(pts, Color(1, 1, 1, 0.35), 1.4 * k, true)
	if player.rail:
		for l in player.rail.links: # railways, dotted
			var last := Vector2.ZERO
			for i in range(0, l.dirs.size(), maxi(l.dirs.size() / 60, 1)):
				var seen: bool = l.dirs[i].dot(f.up_dir()) > edge
				var p: Vector2 = view.call([l.dirs[i].x, l.dirs[i].y, l.dirs[i].z], 0.0)
				if seen and last != Vector2.ZERO and i / maxi(l.dirs.size() / 60, 1) % 2: draw_line(last, p, Color(1, 0.85, 0.5, 0.6), 1.6 * k, true)
				last = p if seen else Vector2.ZERO
	if player.weather:
		for x: Dictionary in player.weather.fronts: # where the weather is bad
			if x.strong < 0.2 or x.dir.dot(f.up_dir()) < edge: continue
			var c: Vector2 = view.call([x.dir.x, x.dir.y, x.dir.z], 0.0)
			var rim: Vector3 = x.dir.rotated(x.dir.cross(Vector3(0.3, 0.9, 0.2)).normalized(), x.wide * 0.8 / f.radius)
			var r := c.distance_to(view.call([rim.x, rim.y, rim.z], 0.0))
			draw_circle(c, r, Color(0.35, 0.42, 0.55, 0.22 * x.strong))
			draw_arc(c, r, 0, TAU, 48, Color(0.75, 0.85, 1.0, 0.35 * x.strong), 1.3 * k, true)
			_text(c + Vector2(-80 * k, r + 16 * k), {"storm": "Thunderstorm", "dust": "Dust storm"}.get(x.kind, String(x.kind).capitalize()), int(14 * k), 0.7, HORIZONTAL_ALIGNMENT_CENTER, 160 * k)
	for m: Dictionary in world_marks:
		if Vector3(m.dir[0], m.dir[1], m.dir[2]).dot(f.up_dir()) < edge: continue
		var c: Vector2 = view.call(m.dir, m.height)
		if m.sign == "you":
			var w := f.dir_to_world(m.way)
			var d := Vector2(w.x, w.z).normalized()
			var n := d.orthogonal()
			draw_colored_polygon(PackedVector2Array([c + d * 17 * k, c - d * 11 * k + n * 11 * k, c - d * 5 * k, c - d * 11 * k - n * 11 * k]), Color.WHITE)
			_text(c + Vector2(-60 * k, 34 * k), "you", int(16 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, 120 * k)
			continue
		draw_circle(c, 13 * k, Color(0, 0, 0, 0.45))
		_mark(m.sign, c, k, m.tone)
		var off := c.distance_to(s * 0.5)
		if off < best:
			best = off
			world_pick = m
	_text(Vector2(0, 74 * k), world_name, int(38 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	draw_arc(s * 0.5, 24 * k, 0, TAU, 40, Color(1, 1, 1, 0.35), 1.4 * k, true)
	if not world_pick.is_empty():
		var c: Vector2 = view.call(world_pick.dir, world_pick.height)
		for q in 4: draw_arc(c, 21 * k, q * PI / 2 + 0.4, q * PI / 2 + 1.17, 8, Color.WHITE, 2.4 * k, true)
		var here := Vector3.ZERO
		for m: Dictionary in world_marks: if m.sign == "you": here = Vector3(m.dir[0], m.dir[1], m.dir[2])
		var far := here.angle_to(Vector3(world_pick.dir[0], world_pick.dir[1], world_pick.dir[2])) * f.radius / 1000.0
		_text(Vector2(0, s.y * 0.88), "%s     %.0f km from you" % [world_pick.name, far], int(30 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	_text(Vector2(0, s.y * 0.88 + 44 * k), "Arrows  turn the planet        Enter  set course        M  the stars        Esc  back", int(18 * k), 0.75, HORIZONTAL_ALIGNMENT_CENTER, s.x)


const RADAR_FAR := [1000.0, 2000.0, 3000.0, 4000.0, 5000.0]

## What the radar shows at each level. Without an upgrade: planes. 1: tanks, guns and boats. 2: submarines, and how high or low
## everything is. 3: what hides behind mountains, and who is after you. 4: how badly hurt everything is, and the strangest things around.
static func radar_sees(u: Unit, level: int, under: bool) -> bool:
	if u.spec.move == "deep": return level >= 2 or under
	if u.spec.move != "air" and u.spec.move != "friend" and level < 1 and u.team != Unit.Team.YOU: return false
	return not u.hidden or level >= 3 or u.team == Unit.Team.YOU


## What is around you, seen from above, with your nose up. Upgrades see farther.
func _radar(k: float, base: float) -> void:
	var level := mini(int(Galaxy.upgrades.get("radar", 0)), 4)
	var reach: float = RADAR_FAR[level]
	var c := Vector2(164.0 * k, base - 218.0 * k)
	var r := 96.0 * k
	draw_circle(c, r, Color(0.01, 0.03, 0.04, 0.45))
	for i in 2: draw_arc(c, r * (i + 1) * 0.5, 0, TAU, 48, Color(0.6, 0.95, 0.85, 0.35 if i else 0.16), 1.3 * k, true)
	var sweep := fmod(player.time * 2.0, TAU)
	draw_line(c, c + Vector2.from_angle(sweep) * r, Color(0.5, 1.0, 0.8, 0.25), 1.5 * k, true)
	var fwd := player._look * Vector3.FORWARD
	var turn := Vector2(fwd.x, fwd.z).angle() + PI / 2.0
	var me := player.war.me()
	var put := func(p: Vector3) -> Vector2: return Vector2(p.x - me.x, p.z - me.z).rotated(-turn) / reach * r
	for e: Array in places(player.campaign):
		var q: Vector2 = put.call(e[0])
		if q.length() < r - 5 * k: _mark(e[1], c + q, k * 0.75, Color(e[3], e[4]))
	if player.folk:
		for x in player.folk.ships:
			var q: Vector2 = put.call(x.pos)
			if x.dead < 0.0 and x.pos.y > -1e5 and q.length() < r: draw_rect(Rect2(c + q - Vector2(3, 1.5) * k, Vector2(6, 3) * k), Color(0.8, 0.85, 0.9, 0.8))
	if player.rail:
		for x in player.rail.trains:
			var q: Vector2 = put.call(x.at[0])
			if x.dead < 0.0 and x.at[0].y > -1e5 and q.length() < r: draw_rect(Rect2(c + q - Vector2(1.5, 3) * k, Vector2(3, 6) * k), Color(1, 0.85, 0.5, 0.8))
	for u in player.war.units:
		if not u.alive or u.falling >= 0.0 or u.spec.has("inert") or not radar_sees(u, level, player.flight.mode == Flight.Mode.WATER): continue
		var q: Vector2 = put.call(u.pos)
		if q.length() > r - 2 * k: continue
		var tone := FOE if player.war.hostile(0, u.team) else (PAL if u.team == Unit.Team.YOU else Color(0.9, 0.9, 0.7))
		if u.spec.move == "air":
			var d := Vector2(u.vel.x, u.vel.z).rotated(-turn).normalized() * 5 * k
			draw_colored_polygon(PackedVector2Array([c + q + d, c + q - d * 0.8 + d.orthogonal() * 0.7, c + q - d * 0.8 - d.orthogonal() * 0.7]), tone)
		else: draw_circle(c + q, 2.6 * k, tone)
		if level >= 2 and absf(u.pos.y - me.y) > 250.0: # above you or below
			var v := -1.0 if u.pos.y > me.y else 1.0
			draw_polyline(PackedVector2Array([c + q + Vector2(6, 1.5 * -v) * k, c + q + Vector2(8.5, 1.5 * v) * k, c + q + Vector2(11, 1.5 * -v) * k]), Color(tone, 0.9), 1.3 * k, true)
		if level >= 3 and u.hunting and u.target == null and player.war.hostile(0, u.team): draw_arc(c + q, 7.0 * k, 0, TAU, 16, Color(FOE, 0.9), 1.2 * k, true)
		if level >= 4 and u.hp < float(u.spec.hp): draw_rect(Rect2(c + q + Vector2(-5, 7) * k, Vector2(10.0 * clampf(u.hp / float(u.spec.hp), 0.0, 1.0), 1.6) * k), tone)
	if level >= 4 and player.weather: # star stones
		for m: Array in player.weather.marks():
			var q: Vector2 = put.call(m[0])
			if q.length() < r - 5 * k: _star(c + q, 5 * k, Color(0.45, 0.85, 1.0, 0.95))
	for m in player.war.incoming():
		var q: Vector2 = put.call(m.pos)
		if q.length() < r: draw_circle(c + q, 3.4 * k, Color(1, 1, 1) if fmod(player.time, 0.24) < 0.12 else Color(1, 0.2, 0.1))
	draw_colored_polygon(PackedVector2Array([c + Vector2(0, -7) * k, c + Vector2(5, 6) * k, c + Vector2(0, 3) * k, c + Vector2(-5, 6) * k]), Color.WHITE)
	_text(c + Vector2(-60 * k, r + 17 * k), "%.1f km" % (reach / 1000.0), int(13 * k), 0.6, HORIZONTAL_ALIGNMENT_CENTER, 120 * k)
	_climb(c + Vector2(r + 48 * k, r - 34 * k), k)


## Your plane from the side: is it going up or down?
func _climb(c: Vector2, k: float) -> void:
	var f := player.flight
	var up := asin(clampf(f.vel.normalized().y, -1.0, 1.0)) if f.vel.length() > 15.0 else 0.0
	var r := 32.0 * k
	draw_circle(c, r, Color(0.01, 0.03, 0.04, 0.45))
	var low := PackedVector2Array()
	for i in 17: low.append(c + Vector2.from_angle(PI * i / 16.0) * r)
	draw_colored_polygon(low, Color(0.55, 0.45, 0.3, 0.35)) # the ground
	draw_arc(c, r, 0, TAU, 40, Color(0.6, 0.95, 0.85, 0.35), 1.3 * k, true)
	draw_line(c - Vector2(r, 0), c + Vector2(r, 0), Color(1, 1, 1, 0.4), 1.2 * k, true)
	var tone := Color(1.0, 0.45, 0.3) if up < -0.35 and f.altitude - maxf(f.ground, f.water) < 900.0 else Color.WHITE
	var shape := PackedVector2Array()
	for q: Vector2 in [Vector2(22, 1), Vector2(6, -4), Vector2(-13, -4), Vector2(-20, -13), Vector2(-20, 3), Vector2(8, 4)]: shape.append(c + (q * k).rotated(-up))
	draw_colored_polygon(shape, tone)
	_text(c + Vector2(-50 * k, r + 17 * k), "%+d°" % roundi(rad_to_deg(up)), int(13 * k), 0.75, HORIZONTAL_ALIGNMENT_CENTER, 100 * k, tone)


func _draw() -> void:
	if player == null:
		return
	var f := player.flight
	var s := get_viewport_rect().size
	if s.y < 100.0:
		return
	var k := s.y / 1080.0
	var left := 64.0 * k
	var base := s.y - 70.0 * k
	if map_open:
		if map_world: _world(s, k)
		else: _map(s, k)
		return
	if f.mode == Flight.Mode.WRECKED:
		_wreck_text(s, k)
		return
	_text(Vector2(left, base), "%d" % int(f.vel.length() * 3.6), int(46 * k))
	_text(Vector2(left, base + 26 * k), "km/h", int(17 * k), 0.6)
	var h := f.altitude - maxf(f.ground, f.water)
	var alt := "%d m" % int(h) if absf(h) < 10000.0 else "%.1f km" % (h / 1000.0)
	_text(Vector2(left + 190 * k, base), alt, int(46 * k))
	_text(Vector2(left + 190 * k, base + 26 * k), "above %s" % ("ground" if f.ground > f.water else "sea"), int(17 * k), 0.6)
	# throttle, with the afterburner's fuel under it
	var tb := Rect2(left, base - 88 * k, 340 * k, 7 * k)
	draw_rect(tb, Color(0, 0, 0, 0.35))
	draw_rect(Rect2(tb.position, Vector2(tb.size.x * f.throttle, tb.size.y)), Color(1, 1, 1, 0.9))
	var bar := Rect2(left, base - 74 * k, 340 * k, 3 * k)
	draw_rect(bar, Color(0, 0, 0, 0.35))
	if f.sling > 0.0: # the dive's charge
		draw_rect(Rect2(left, base - 98 * k, 340 * k * f.sling, 4 * k), Color(1.0, 0.8, 0.35, 0.95 if f.sling > 0.3 else 0.5))
	var c := Color(0.75, 1.0, 0.85, 1.0) if f.skimming else Color(0.55, 0.8, 1.0, 0.95) if f.fuel > 0.2 else Color(1.0, 0.5, 0.25, 0.95)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * f.fuel, bar.size.y)), c)
	var say := ""
	if f.mode == Flight.Mode.LANDED:
		say = "A / D  choose        W / S  shelf        Space  buy        Up arrow  take off        Down arrow  back up" if player.shop.site else ("Backing up.  A / D  turn" if f.backing else "Landed.  Up arrow  take off        Down arrow  back up")
	elif player.campaign and player.campaign.docked:
		say = "A / D  choose        W / S  shelf        Space  buy        Up arrow  leave the dock" if player.shop.site else "Docked.   Up arrow  leave"
	elif player.smugglers and player.smugglers.near:
		say = "A / D  choose        Space  buy        Up arrow  fly on" if player.shop.site else "Hold the down arrow to stop and trade"
	elif player.orbit and player.orbit.near:
		say = "A / D  choose        W / S  shelf        Space  buy        Up arrow  fly on" if player.shop.site else "Hold the down arrow to stop and trade"
	elif f.cruising:
		say = "Cruise"
	elif f.gear_down and f.altitude - f.ground < 170.0 and player.rewinding <= 0.0: # talks you down
		var kmh := f.vel.length() * 3.6
		say = "Wheels down.   " + ("Too fast:  hold the down arrow" if kmh > 400.0 else ("Too steep:  ease up" if f.vel.y < -14.0 else ("Level the wings" if f.basis.y.y < 0.8 else "Good.  Let it sink")))
	if player.rewinding > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.35, 0.55, 0.85, 0.16))
		_text(Vector2(0, s.y * 0.40), "Rewinding", int(40 * k), 0.9, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	elif f.lost_wing != 0.0:
		_text(Vector2(0, s.y * 0.30), "Wing lost.  Steer against it, and land in a town for a new one", int(26 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	elif f.stalled:
		_text(Vector2(0, s.y * 0.30), "STALL.  Let go of S, add power", int(30 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	elif f.stall_warning:
		_text(Vector2(0, s.y * 0.30), "Too slow" if f.vel.length() < 85.0 else "Pulling too hard", int(26 * k), 0.8, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	if player.thieves and player.thieves.hooked():
		var w := 340.0 * k
		var y := s.y * 0.245
		_text(Vector2(0, y), "%s is reeling in %d credits" % [player.thieves.called(), Thieves.worth()], int(22 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x, Thieves.TRIM)
		draw_rect(Rect2((s.x - w) * 0.5, y + 12 * k, w, 6 * k), Color(0, 0, 0, 0.45))
		draw_rect(Rect2((s.x - w) * 0.5, y + 12 * k, w * player.thieves.grab, 6 * k), Thieves.TRIM)
	# where the guns point
	if f.mode != Flight.Mode.WRECKED and player.rewinding <= 0.0:
		var far := player.ship.position + player.aim * 900.0
		if not player.cam.is_position_behind(far):
			var vp := player.cam.get_viewport().get_visible_rect().size
			var c0 := player.cam.unproject_position(far) * s / vp
			draw_arc(c0, 9 * k, 0, TAU, 28, Color(1, 1, 1, 0.55), 1.6 * k, true)
			draw_circle(c0, 1.6 * k, Color(1, 1, 1, 0.8))
	if player.rewinding <= 0.0: _battle(s, k)
	if player.shop.site == null: _text(Vector2(s.x - 464 * k, 64 * k), "%s Galactic Credits" % money(Galaxy.salvage), int(22 * k), 0.95, HORIZONTAL_ALIGNMENT_RIGHT, 400 * k, Color(1.0, 0.86, 0.5)) # a shop shows them itself
	if player.shop.site: _shop(s, k)
	if not paused and player.campaign: _radar(k, base)
	var goals := []
	if not player.course.is_empty(): goals.append([player.course_at() + player.war.me() + Vector3(0, 120, 0), player.course.name, Color(0.35, 1.0, 0.85, 0.95)])
	var task := player.jobs.mark() if player.jobs else {}
	if not task.is_empty(): goals.append([task.at, task.name, Color(1.0, 0.82, 0.3, 0.95)])
	if player.story: for m: Array in player.story.marks(): goals.append([m[0], m[1], Story.GOLD])
	if player.missions: for m: Array in player.missions.marks(): goals.append([m[0], m[1], Color(0.45, 1.0, 0.8)])
	if player.fires and player.fires.duty and player.campaign:
		goals.append([player.campaign.place(player.fires.duty) + Vector3(0, 120, 0), "%s is burning" % player.fires.duty.title, Color(1.0, 0.55, 0.2)])
		if not player.shop.site and player.jobs.line() == "" and (player.missions == null or player.missions.line() == ""): _task(player.fires.line(), 122.0, k, Color(1.0, 0.55, 0.2))
	if player.orbit: for m: Array in player.orbit.marks(): goals.append([m[0], m[1], FOE])
	for g: Array in goals:
		var way := _way(g[0])
		var to: Vector3 = way[0]
		var cc := _on_screen(to, s)
		if cc.x >= 0.0 and Rect2(Vector2.ZERO, s).grow(-40 * k).has_point(cc):
			draw_arc(cc, 12 * k, 0, TAU, 4, g[2], 2.4 * k, true)
			_text(cc + Vector2(-200 * k, -20 * k), "%s   %.1f km" % [g[1], float(way[1]) / 1000.0], int(18 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, 400 * k, g[2])
		else: _edge(to, s, k, g[2], 15.0, 0.33)
	if player.jobs and player.jobs.line() != "" and not player.shop.site: _text(Vector2(64 * k, 64 * k), player.jobs.line(), int(22 * k), 0.95, HORIZONTAL_ALIGNMENT_LEFT, -1, Color(1.0, 0.82, 0.3))
	if player.story and not player.shop.site: _story(s, k)
	if player.missions and player.missions.line() != "" and not player.shop.site and player.jobs.line() == "": _task(player.missions.line(), 64.0 if player.story == null or player.story.line() == "" or player.missions.busy() else 122.0, k, Color(0.45, 1.0, 0.8))
	if player.orbit and player.orbit.line() != "": _text(Vector2(64 * k, 186 * k), player.orbit.line(), int(24 * k), 0.95, HORIZONTAL_ALIGNMENT_LEFT, -1, FOE)
	if player.flight.hovering and player.shop.site == null: _text(Vector2(0, s.y * 0.80), "Hovering.   Down  set it down     A D  turn     Up  fly on", int(18 * k), 0.8, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	if say != "":
		_text(Vector2(0, s.y - 44 * k), say, int(24 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	if player.rewind_hold > 0.08 and player.rewinding <= 0.0: # fills while Delete is held
		var rc := Vector2(s.x * 0.5, s.y * 0.62)
		draw_arc(rc, 34 * k, 0, TAU, 48, Color(1, 1, 1, 0.22), 6 * k, true)
		draw_arc(rc, 34 * k, -PI / 2, -PI / 2 - TAU * minf(player.rewind_hold, 1.0), 48, Color(1, 1, 1, 0.95), 6 * k, true)
		_text(Vector2(0, rc.y + 66 * k), "Going back in time", int(20 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	var a := 0.92 if paused else 0.0
	if a > 0.01:
		var lines := [
			["W / S", "nose down / up"], ["A / D", "turn"], ["Up / Down", "faster / slower,  keep holding Up for afterburner"], ["Left / Right", "roll"], ["Space", "fire"], ["Shift", "missile, best against planes  (torpedo under water)"], ["Option", "bomb, the hardest hit,  or water after skimming the sea"], ["Command", "flares"], ["Q", "next target"], ["E", "next weapon"], ["M", "planet map,  M again for the stars"], ["Delete", "hold for a second to go back in time"]]
		if Net.ON: lines.append(["N", "fly with a friend on this wifi (paused: leave)"])
		if paused:
			lines.append_array([["T", "time of day"], ["H", "hide the display"], ["Enter", "main screen (your game is saved)"], ["Esc", "back to flying"]])
		var y := s.y * 0.17
		draw_rect(Rect2(left - 24 * k, y - 78 * k, 640 * k, (lines.size() * 36 + 108) * k), Color(0.02, 0.03, 0.05, 0.42 * a))
		_text(Vector2(left, y - 26 * k), world_name, int(28 * k), a)
		for i in lines.size():
			_text(Vector2(left, y + (22 + i * 36) * k), lines[i][0], int(21 * k), a)
			_text(Vector2(left + 140 * k, y + (22 + i * 36) * k), lines[i][1], int(21 * k), a * 0.75)
	if asking:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.0, 0.0, 0.0, 0.55))
		_text(Vector2(0, s.y * 0.46), "Back to the main screen?", int(44 * k), 1.0, HORIZONTAL_ALIGNMENT_CENTER, s.x)
		_text(Vector2(0, s.y * 0.46 + 44 * k), "Your game is saved", int(22 * k), 0.75, HORIZONTAL_ALIGNMENT_CENTER, s.x)
		_text(Vector2(0, s.y * 0.46 + 104 * k), "Enter  yes        Esc  no", int(26 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
