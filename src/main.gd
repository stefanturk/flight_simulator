extends Node3D
## Stage 1 world. For now: the round ocean, viewed from fixed test positions.
## Test args: -- shot=<name> r=<radius m> alt=<m> pitch=<deg> yaw=<deg> time=<h> speed=<m/s> frames=<n>

var frame := PlanetFrame.new()
var ocean: TidewaterOcean
var sky: TidewaterSky
var terrain: PlanetTerrain
var air := AirEffect.new()
## Toward the sun, fixed in planet space: flying around the planet changes the time of day.
var sun_planet := Vector3.UP
var clock := 0.0
var cam: Camera3D
var opts := {}
var n := 0
var times: Array[float] = []
var last_us := 0


func _ready() -> void:
	process_priority = 10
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
	# render fewer pixels and let MetalFX rebuild the picture from several frames
	var scale := float(opts.get("scale", "0.6"))
	if scale < 1.0:
		get_viewport().scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
		get_viewport().scaling_3d_scale = scale
	sky = TidewaterSky.new()
	sky.time_of_day = float(opts.get("time", "16.8"))
	sky.camera = cam
	sky.haze_distance = 0.0
	sun_planet = TidewaterSky.sun_direction_from_time(sky.time_of_day)
	air.coverage = float(opts.get("clouds", "0.47"))
	air.clouds_on = air.coverage > 0.0
	cam.compositor = Compositor.new()
	cam.compositor.compositor_effects = [air]
	add_child(sky)
	var sl := sky._get_light()
	sl.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sl.directional_shadow_max_distance = float(opts.get("shadow", "7000"))
	sl.directional_shadow_split_1 = 0.02
	sl.directional_shadow_split_2 = 0.1
	sl.directional_shadow_split_3 = 0.35
	sl.directional_shadow_fade_start = 0.85
	ocean = TidewaterOcean.new()
	ocean.planet_radius = frame.radius
	ocean.camera = cam
	ocean.lod_levels = 14
	add_child(ocean)
	terrain = PlanetTerrain.new()
	add_child(terrain)
	terrain.seed_value = float(opts.get("seed", "7"))
	terrain.setup(frame)
	# start somewhere else on the planet: degrees travelled along x and z
	frame.advance(deg_to_rad(float(opts.get("east", "0"))) * frame.radius, 0.0, 0.0)
	frame.advance(0.0, deg_to_rad(float(opts.get("south", "0"))) * frame.radius, 0.0)
	sun_planet = frame.dir_to_planet(sun_planet)
	if opts.has("shot"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _process(delta: float) -> void:
	var sp := float(opts.get("speed", "0"))
	var fwd := -cam.global_basis.z
	frame.advance(fwd.x * sp * delta, fwd.z * sp * delta, cam.position.y)
	ocean.travel_x = frame.travel_x
	ocean.travel_z = frame.travel_z
	terrain.update(cam)
	clock += delta
	var sun := frame.dir_to_world(sun_planet)
	sky.sun_override = sun
	air.update(frame, cam.global_position, sun, sky.sun_illuminance, sky.get_sky_irradiance(), clock)
	if sky._sky_material:
		sky._sky_material.set_shader_parameter(&"star_basis", frame.basis().transposed())
	terrain.request_probes(PackedVector3Array([frame.up_dir()]))
	n += 1
	match opts.get("debug", ""):
		"nosun": sky._get_light().visible = false
		"nosky":
			sky._get_environment().ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
			sky._get_environment().reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		"noshadow": sky.shadows = false
	if not opts.has("shot"):
		return
	var now := Time.get_ticks_usec()
	var total := int(opts.get("frames", "400"))
	if n > total / 2:
		times.append((now - last_us) / 1000.0)
	last_us = now
	if n == total:
		print("  sun colour %s sky %s exposure %.2f mode %d" % [sky.get_key_light_irradiance(), sky.get_sky_irradiance(), sky.get_effective_exposure(), get_viewport().scaling_3d_mode])
		times.sort()
		DirAccess.make_dir_absolute("res://shots")
		var img := get_viewport().get_texture().get_image()
		print("  land pixel %s" % img.get_pixel(img.get_width() * 2 / 5, img.get_height() * 24 / 25))
		get_viewport().get_texture().get_image().save_png("res://shots/%s.png" % opts.shot)
		print("  tiles %d pending %d ground %.1f m" % [terrain.visible_tiles, terrain.pending, terrain.get_probes()[0] if terrain.get_probes() else NAN])
		print("%s median %.2f ms, slowest 1%% %.2f ms, travelled %.0f m" % [opts.shot, times[times.size() / 2], times[int(times.size() * 0.99)], frame.travel_x])
		get_tree().quit()
