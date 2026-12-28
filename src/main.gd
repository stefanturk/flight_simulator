extends Node3D
## Stage 1 world. For now: the round ocean, viewed from fixed test positions.
## Test args: -- shot=<name> r=<radius m> alt=<m> pitch=<deg> yaw=<deg> time=<h> speed=<m/s> frames=<n>

var frame := PlanetFrame.new()
var ocean: TidewaterOcean
var sky: TidewaterSky
var cam: Camera3D
var opts := {}
var n := 0
var times: Array[float] = []
var last_us := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	frame.radius = float(opts.get("r", "100000"))
	cam = Camera3D.new()
	cam.far = 400000.0
	cam.near = 0.2
	cam.fov = 65.0
	cam.position.y = float(opts.get("alt", "30"))
	cam.rotation_degrees = Vector3(float(opts.get("pitch", "-5")), float(opts.get("yaw", "0")), 0)
	add_child(cam)
	sky = TidewaterSky.new()
	sky.time_of_day = float(opts.get("time", "16.8"))
	sky.camera = cam
	add_child(sky)
	ocean = TidewaterOcean.new()
	ocean.planet_radius = frame.radius
	ocean.camera = cam
	add_child(ocean)
	if opts.has("shot"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _process(delta: float) -> void:
	var sp := float(opts.get("speed", "0"))
	var fwd := -cam.global_basis.z
	frame.advance(fwd.x * sp * delta, fwd.z * sp * delta, cam.position.y)
	ocean.travel_x = frame.travel_x
	ocean.travel_z = frame.travel_z
	n += 1
	if not opts.has("shot"):
		return
	var now := Time.get_ticks_usec()
	var total := int(opts.get("frames", "400"))
	if n > total / 2:
		times.append((now - last_us) / 1000.0)
	last_us = now
	if n == total:
		times.sort()
		DirAccess.make_dir_absolute("res://shots")
		get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % opts.shot)
		print("%s median %.2f ms, slowest 1%% %.2f ms, travelled %.0f m" % [opts.shot, times[times.size() / 2], times[int(times.size() * 0.99)], frame.travel_x])
		get_tree().quit()
