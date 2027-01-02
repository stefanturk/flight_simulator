class_name Jump
extends CanvasLayer
## The lightspeed tunnel. It lives outside the scene, so it keeps moving while the next world is made.

static var now: Jump
var arrived := false
var _rect := ColorRect.new()
var _mat := ShaderMaterial.new()
var _name := Label.new()
var _roar := AudioStreamPlayer.new()
var _t := 0.0
var _out := 0.0
var _gaps: Array = [] # frozen moments, for switch=1
var _last := 0


static func go(tree: SceneTree, to: Galaxy.Star) -> void:
	if now: return
	now = Jump.new()
	now._name.text = to.title
	var c := (to.air / maxf(maxf(to.air.x, to.air.y), to.air.z)).lerp(Vector3.ONE, 0.25)
	now._mat.set_shader_parameter(&"tint", c)
	tree.root.add_child(now)


func _ready() -> void:
	layer = 50
	process_mode = Node.PROCESS_MODE_ALWAYS
	_mat.shader = load("res://src/world/tunnel.gdshader")
	_mat.set_shader_parameter(&"amount", 0.0)
	_rect.material = _mat
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Avenir Next", "Helvetica Neue"])
	_name.add_theme_font_override(&"font", f)
	_name.add_theme_font_size_override(&"font_size", 44)
	_name.add_theme_color_override(&"font_color", Color.WHITE)
	_name.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_name.add_theme_constant_override(&"outline_size", 14)
	_name.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_name.modulate.a = 0.0
	add_child(_name)
	var s: AudioStreamWAV = (load("res://assets/sounds/lightspeed.wav") as AudioStreamWAV).duplicate()
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	_roar.stream = s
	_roar.volume_linear = 0.0
	add_child(_roar)
	_roar.play()


func _process(dt: float) -> void:
	var ms := Time.get_ticks_msec()
	if _last > 0 and ms - _last > 60: _gaps.append([snappedf(_t, 0.1), ms - _last])
	_last = ms
	_t += minf(dt, 0.05)
	if arrived and _t > 2.6: _out += minf(dt, 0.05)
	var amount := clampf(_t * 1.6, 0.0, 1.0) * clampf(1.0 - _out * 0.9, 0.0, 1.0)
	var s := get_viewport().get_visible_rect().size
	_mat.set_shader_parameter(&"wide", s.x / maxf(s.y, 1.0))
	_mat.set_shader_parameter(&"amount", amount)
	_mat.set_shader_parameter(&"t", _t)
	_mat.set_shader_parameter(&"rush", maxf(smoothstep(0.0, 0.5, _t) * smoothstep(1.3, 0.6, _t), smoothstep(0.0, 0.35, _out) * smoothstep(1.2, 0.6, _out)))
	_name.modulate.a = clampf(_t - 1.0, 0.0, 1.0) * amount
	_roar.volume_linear = amount * 0.7
	_roar.pitch_scale = lerpf(0.55, 1.0, smoothstep(0.0, 1.8, _t)) * lerpf(1.0, 0.5, clampf(_out * 0.9, 0.0, 1.0)) # winds up, and down again
	if _t > 0.7 and _t - dt <= 0.75 and not has_meta(&"left"):
		set_meta(&"left", true)
		get_tree().paused = false
		get_tree().reload_current_scene()
	if _out > 1.2:
		if OS.get_cmdline_user_args().has("switch=1"): print("  jump took %.1f s, frozen (at s, ms): %s" % [_t, _gaps])
		now = null
		queue_free()
