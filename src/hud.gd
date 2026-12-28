class_name Hud
extends Control
## Small and quiet: speed, height, boost, and what the keys do for the first few seconds.

var player: Player
var world_name := ""
var help := 14.0
var paused := false
var _font: Font = SystemFont.new()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_font as SystemFont).font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(dt: float) -> void:
	help = maxf(help - dt, 0.0)
	queue_redraw()


func _text(p: Vector2, s: String, size_px: int, a := 0.9, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
	draw_string(_font, p + Vector2(1, 2), s, align, w, size_px, Color(0, 0, 0, a * 0.45))
	draw_string(_font, p, s, align, w, size_px, Color(1, 1, 1, a))


func _wreck_text(s: Vector2, k: float) -> void:
	var a := clampf((player.dead_for - 0.9) * 1.5, 0.0, 1.0)
	if a > 0.0:
		_text(Vector2(0, s.y * 0.80), player.flight.wreck_reason, int(42 * k), 0.95 * a, HORIZONTAL_ALIGNMENT_CENTER, s.x)
		_text(Vector2(0, s.y * 0.80 + 46 * k), "R  go back in time        Enter  start over", int(23 * k), 0.85 * a, HORIZONTAL_ALIGNMENT_CENTER, s.x)


func _on_screen(p: Vector3, s: Vector2) -> Vector2:
	var c := player.cam
	if c.is_position_behind(p): return Vector2(-1, -1)
	return c.unproject_position(p) * s / c.get_viewport().get_visible_rect().size


const FOE := Color(1.0, 0.36, 0.26)
const PAL := Color(0.45, 1.0, 0.6)

## Enemies, your lock, incoming missiles, hull, and what you carry.
func _battle(s: Vector2, k: float) -> void:
	var war := player.war
	var mid := s * 0.5
	for u in war.units:
		if not u.alive or u.falling >= 0.0: continue
		var foe := war.hostile(0, u.team)
		var far := u.pos.distance_to(war.me())
		if far > 6500.0: continue
		var c := _on_screen(u.pos, s)
		var col := FOE if foe else PAL
		if u == war.mark:
			var r := lerpf(34.0, 19.0, war.lock) * k
			if c.x >= 0.0 and Rect2(Vector2.ZERO, s).has_point(c):
				for q in 4: # brackets close in as the lock builds
					var a := q * PI / 2.0 + PI / 4.0 + (1.0 - war.lock) * 1.2
					draw_arc(c, r * 1.3, a - 0.42, a + 0.42, 8, Color(col, 0.95), (2.4 if war.lock >= 1.0 else 1.5) * k, true)
				_text(c + Vector2(r * 1.6, 2 * k), "%s  %.1f km" % [u.spec.say, far / 1000.0], int(16 * k), 0.85)
				draw_rect(Rect2(c + Vector2(r * 1.6, 9 * k), Vector2(70 * k, 3 * k)), Color(0, 0, 0, 0.4))
				draw_rect(Rect2(c + Vector2(r * 1.6, 9 * k), Vector2(70 * k * clampf(u.hp / float(u.spec.hp), 0, 1), 3 * k)), col)
				var lead := war.lead_for(u, Guns.SPEED)
				if lead.length() < 1900.0:
					var lc := _on_screen(war.me() + lead, s)
					if lc.x >= 0.0:
						draw_line(c, lc, Color(col, 0.35), 1.2 * k, true)
						draw_arc(lc, 7 * k, 0, TAU, 20, Color(1, 0.9, 0.5, 0.95), 2.0 * k, true)
				continue
		if c.x >= 0.0 and Rect2(Vector2.ZERO, s).has_point(c):
			var q := 6.0 * k
			draw_polyline(PackedVector2Array([c + Vector2(-q, -q * 2.4), c + Vector2(0, -q * 1.4), c + Vector2(q, -q * 2.4)]), Color(col, clampf(1.2 - far / 6500.0, 0.25, 0.9)), 2.0 * k, true)
		elif foe and far < 2600.0 and u.hunting and u.target == null: # someone behind or beside you
			_edge(u.pos, s, k, Color(col, 0.7), 9.0)
	for m in war.incoming():
		var far := m.pos.distance_to(war.me())
		_edge(m.pos, s, k, Color(1, 0.2, 0.1, 0.65 + 0.35 * sin(far * 0.1)), 17.0, 0.16)
	if not war.incoming().is_empty():
		var near := war.incoming()[0].pos.distance_to(war.me())
		_text(Vector2(0, s.y * 0.24), "MISSILE  %d m      C  flares" % int(near) if war.flares_ready >= 1.0 else "MISSILE  %d m      turn hard" % int(near), int(28 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	elif war.locking > 0.25:
		_text(Vector2(0, s.y * 0.24), "Being locked", int(22 * k), 0.8, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	# right side: missiles, flares, hull
	var x := s.x - 64.0 * k
	var y := s.y - 70.0 * k
	for i in 4:
		var full := clampf(war.missiles_left - i, 0.0, 1.0)
		var r := Rect2(x - (i + 1) * 20 * k, y - 30 * k, 8 * k, 34 * k)
		draw_rect(r, Color(0, 0, 0, 0.35))
		draw_rect(Rect2(r.position + Vector2(0, r.size.y * (1.0 - full)), Vector2(r.size.x, r.size.y * full)), Color(1, 1, 1, 0.95 if full >= 1.0 else 0.35))
	_text(Vector2(x - 330 * k, y + 26 * k), "missiles", int(17 * k), 0.6, HORIZONTAL_ALIGNMENT_RIGHT, 330 * k)
	draw_arc(Vector2(x - 122 * k, y - 13 * k), 13 * k, -PI / 2, -PI / 2 + TAU * war.flares_ready, 24, Color(1, 0.85, 0.5, 0.95 if war.flares_ready >= 1.0 else 0.4), 4 * k, true)
	_text(Vector2(x - 160 * k, y + 26 * k), "flares", int(17 * k), 0.6)
	var hb := Rect2(x - 340 * k, y - 88 * k + 70 * k - 70 * k, 340 * k, 7 * k)
	draw_rect(hb, Color(0, 0, 0, 0.35))
	var hurt := player.hull / 100.0
	draw_rect(Rect2(hb.position + Vector2(hb.size.x * (1.0 - hurt), 0), Vector2(hb.size.x * hurt, hb.size.y)), Color(1, 1, 1, 0.9) if hurt > 0.35 else Color(1, 0.35, 0.2))
	var cam := player.campaign
	if cam:
		var g := cam.goal()
		if g:
			var gp := cam.place(g) + Vector3(0, 260.0 if g.kind == "base" else (120.0 if g.kind == "port" else 1500.0), 0)
			var gc := _on_screen(gp, s)
			var away := (cam.place(g) - war.me()).length()
			var tone := Color(1, 0.86, 0.5, 0.9)
			if gc.x >= 0.0 and Rect2(Vector2.ZERO, s).grow(-40 * k).has_point(gc):
				var q := 7.0 * k
				draw_polyline(PackedVector2Array([gc + Vector2(0, -q), gc + Vector2(q, 0), gc + Vector2(0, q), gc + Vector2(-q, 0), gc + Vector2(0, -q)]), tone, 1.8 * k, true)
				_text(gc + Vector2(-150 * k, -16 * k), "%s  %.1f km" % [g.title, away / 1000.0], int(17 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, 300 * k)
			else: _edge(gp, s, k, Color(tone, 0.7), 10.0, 0.40)
		if cam.said_for > 0.0: _text(Vector2(0, s.y * 0.13), cam.said, int(27 * k), 0.95 * clampf(cam.said_for, 0.0, 1.0), HORIZONTAL_ALIGNMENT_CENTER, s.x)
	if player.hit_flash > 0.01: # red at the edges, strongest on the side it came from
		var a := player.hit_flash * 0.34
		for i in 10:
			draw_rect(Rect2(Vector2.ONE * i * 9 * k, s - Vector2.ONE * i * 18 * k), Color(1, 0.12, 0.05, a * (1.0 - i / 10.0)), false, 9 * k)
		_edge(player.hit_from, s, k, Color(1, 0.3, 0.2, player.hit_flash), 13.0, 0.2)


## An arrow on a ring around the middle, pointing at something in the world.
func _edge(p: Vector3, s: Vector2, k: float, col: Color, size_px: float, ring := 0.36) -> void:
	var l := player.cam.global_basis.transposed() * (p - player.cam.position)
	var d := Vector2(l.x, -l.y)
	d = d.normalized() if d.length() > 0.01 else Vector2.DOWN
	var c := s * 0.5 + d * s.y * ring
	var q := size_px * k
	var n := Vector2(-d.y, d.x)
	draw_colored_polygon(PackedVector2Array([c + d * q, c - d * q * 0.5 + n * q * 0.7, c - d * q * 0.5 - n * q * 0.7]), col)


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
	var c := Color(0.55, 0.8, 1.0, 0.95) if f.fuel > 0.2 else Color(1.0, 0.5, 0.25, 0.95)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * f.fuel, bar.size.y)), c)
	var say := ""
	if f.mode == Flight.Mode.LANDED:
		say = "Landed.  Hold Shift to take off"
	elif f.cruising:
		say = "Cruise"
	if player.rewinding > 0.0:
		draw_rect(Rect2(Vector2.ZERO, s), Color(0.35, 0.55, 0.85, 0.16))
		_text(Vector2(0, s.y * 0.40), "Rewinding", int(40 * k), 0.9, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	elif f.lost_wing != 0.0:
		_text(Vector2(0, s.y * 0.30), "Wing lost.  R to go back", int(30 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	elif f.stalled:
		_text(Vector2(0, s.y * 0.30), "STALL.  Let go of S, add power", int(30 * k), 0.95, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	elif f.stall_warning:
		_text(Vector2(0, s.y * 0.30), "Too slow" if f.vel.length() < 85.0 else "Pulling too hard", int(26 * k), 0.8, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	# where the guns point
	if f.mode != Flight.Mode.WRECKED and player.rewinding <= 0.0:
		var far := player.ship.position + player.aim * 900.0
		if not player.cam.is_position_behind(far):
			var vp := player.cam.get_viewport().get_visible_rect().size
			var c0 := player.cam.unproject_position(far) * s / vp
			draw_arc(c0, 9 * k, 0, TAU, 28, Color(1, 1, 1, 0.55), 1.6 * k, true)
			draw_circle(c0, 1.6 * k, Color(1, 1, 1, 0.8))
	if player.rewinding <= 0.0: _battle(s, k)
	if say != "":
		_text(Vector2(0, s.y - 44 * k), say, int(24 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	var a := 0.92 if paused else clampf(help / 2.0, 0.0, 1.0) * 0.92
	if a > 0.01:
		var lines := [
			["W / S", "nose down / up"], ["A / D", "turn"], ["Q / E", "roll"], ["Shift", "faster,  keep holding for afterburner"], ["Control", "slower"], ["Arrows", "look and aim"], ["Space", "fire"], ["F", "missile"], ["C", "flares"], ["R", "go back in time"]]
		if paused:
			lines.append_array([["1 2 3", "planet size: 10, 40, 100 km"], ["T", "time of day"], ["I", "flip up and down"], ["H", "hide the display"], ["Esc", "back to flying"]])
		var y := s.y * 0.20
		draw_rect(Rect2(left - 24 * k, y - 78 * k, 610 * k, (lines.size() * 36 + 108) * k), Color(0.02, 0.03, 0.05, 0.42 * a))
		_text(Vector2(left, y - 26 * k), world_name, int(28 * k), a)
		for i in lines.size():
			_text(Vector2(left, y + (22 + i * 36) * k), lines[i][0], int(21 * k), a)
			_text(Vector2(left + 110 * k, y + (22 + i * 36) * k), lines[i][1], int(21 * k), a * 0.75)
