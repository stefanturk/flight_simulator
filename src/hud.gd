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
	if say != "":
		_text(Vector2(0, s.y - 120 * k), say, int(24 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	var a := 0.92 if paused else clampf(help / 2.0, 0.0, 1.0) * 0.92
	if a > 0.01:
		var lines := [
			["W / S", "nose down / up"], ["A / D", "turn"], ["Q / E", "roll"], ["Shift", "faster,  keep holding for afterburner"], ["Control", "slower"], ["Arrows", "look and aim"], ["Space", "fire"], ["R", "go back in time"]]
		if paused:
			lines.append_array([["1 2 3", "planet size: 10, 40, 100 km"], ["T", "time of day"], ["I", "flip up and down"], ["H", "hide the display"], ["Esc", "back to flying"]])
		var y := s.y * 0.20
		draw_rect(Rect2(left - 24 * k, y - 78 * k, 610 * k, (lines.size() * 36 + 108) * k), Color(0.02, 0.03, 0.05, 0.42 * a))
		_text(Vector2(left, y - 26 * k), world_name, int(28 * k), a)
		for i in lines.size():
			_text(Vector2(left, y + (22 + i * 36) * k), lines[i][0], int(21 * k), a)
			_text(Vector2(left + 110 * k, y + (22 + i * 36) * k), lines[i][1], int(21 * k), a * 0.75)
