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
	_text(Vector2(left, base), "%d" % int(f.vel.length() * 3.6), int(46 * k))
	_text(Vector2(left, base + 26 * k), "km/h", int(17 * k), 0.6)
	var h := f.altitude - maxf(f.ground, f.water)
	var alt := "%d m" % int(h) if absf(h) < 10000.0 else "%.1f km" % (h / 1000.0)
	_text(Vector2(left + 190 * k, base), alt, int(46 * k))
	_text(Vector2(left + 190 * k, base + 26 * k), "above %s" % ("ground" if f.ground > f.water else "sea"), int(17 * k), 0.6)
	# boost
	var bar := Rect2(left, base - 74 * k, 340 * k, 5 * k)
	draw_rect(bar, Color(0, 0, 0, 0.35))
	var c := Color(0.55, 0.8, 1.0, 0.95) if f.fuel > 0.2 else Color(1.0, 0.5, 0.25, 0.95)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * f.fuel, bar.size.y)), c)
	var say := ""
	if f.mode == Flight.Mode.LANDED:
		say = "Landed.  W to take off"
	elif f.cruising:
		say = "Cruise"
	if say != "":
		_text(Vector2(0, s.y - 120 * k), say, int(24 * k), 0.85, HORIZONTAL_ALIGNMENT_CENTER, s.x)
	var a := 0.92 if paused else clampf(help / 2.0, 0.0, 1.0) * 0.92
	if a > 0.01:
		var lines := [
			["Arrows", "steer"], ["W", "go fast,  let go to glide"], ["S", "brake"], ["Q / E", "barrel roll"]]
		if paused:
			lines.append_array([["1 2 3", "planet size: 10, 40, 100 km"], ["T", "time of day"], ["I", "flip up and down"], ["H", "hide the display"], ["Esc", "back to flying"]])
		var y := s.y * 0.27
		draw_rect(Rect2(left - 24 * k, y - 78 * k, 610 * k, (lines.size() * 36 + 108) * k), Color(0.02, 0.03, 0.05, 0.42 * a))
		_text(Vector2(left, y - 26 * k), world_name, int(28 * k), a)
		for i in lines.size():
			_text(Vector2(left, y + (22 + i * 36) * k), lines[i][0], int(21 * k), a)
			_text(Vector2(left + 110 * k, y + (22 + i * 36) * k), lines[i][1], int(21 * k), a * 0.75)
