extends Node3D
## Stage 1: one round world and one ship. Without arguments you play; with shot= it takes a test picture.
## fly=<manoeuvre> puts the test pilot in the ship (see pilot.gd).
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
var player: Player
var hud: Hud
## Kept between restarts of the scene, when you pick another planet size.
static var picked_radius := 0.0


func _ready() -> void:
	process_priority = 10
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		opts[kv[0]] = kv[1] if kv.size() > 1 else "1"
	frame.radius = picked_radius if picked_radius > 0.0 else float(opts.get("r", "100000"))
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
	# this sky is only seen in reflections and ambient light, so it can be small and slow
	sky.clouds_quality = 0
	sky.clouds_refresh_frames = 16
	sky.clouds_shadows = false
	sun_planet = TidewaterSky.sun_direction_from_time(sky.time_of_day)
	air.coverage = float(opts.get("clouds", "0.47"))
	air.clouds_on = air.coverage > 0.0
	cam.compositor = Compositor.new()
	cam.compositor.compositor_effects = [air]
	add_child(sky)
	sky._get_environment().ambient_light_energy = float(opts.get("amb", "1.8"))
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
	if not opts.has("shot") or opts.has("fly"):
		_add_player()
	if opts.has("shot"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)


func _add_player() -> void:
	player = Player.new()
	player.frame = frame
	player.terrain = terrain
	player.ocean = ocean
	player.cam = cam
	player.air_scale = AirEffect.scale_height(frame.radius)
	player.flight.altitude = float(opts.get("alt", "1400"))
	add_child(player)
	if opts.has("fly"):
		player.autopilot = Pilot.get_pilot(opts.fly, player)
	hud = Hud.new()
	hud.player = player
	hud.world_name = "%d km world" % int(frame.radius / 1000.0)
	var layer := CanvasLayer.new()
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(hud)
	add_child(layer)
	if opts.has("shot"):
		hud.help = 0.0
		hud.visible = opts.has("hud")
	else:
		process_mode = Node.PROCESS_MODE_ALWAYS
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if not opts.has("window") else DisplayServer.WINDOW_MODE_WINDOWED)


## profile=1: switches one part off at a time while flying and prints what each one costs.
const PARTS := ["all", "clouds", "air", "sun shadows", "sea", "land", "ship", "underwater pass", "reflection sky", "sea waves", "everything", "all again"]
func _profile() -> void:
	var now := Time.get_ticks_usec()
	var part := (n - 60) / 70
	if n >= 60 and (n - 60) % 70 == 0:
		if not times.is_empty():
			times.sort()
			print("without %-16s %6.2f ms" % [PARTS[part - 1], times[times.size() / 2]])
			times.clear()
		if part >= PARTS.size():
			get_tree().quit()
			return
		var off: String = PARTS[part]
		var none := off == "everything"
		sky.set_process(off != "reflection sky" and not none)
		ocean.set_process(off != "sea waves" and not none)
		air.clouds_on = off != "clouds"
		air.enabled = off != "air" and not none
		sky.shadows = off != "sun shadows"
		sky._get_light().shadow_enabled = off != "sun shadows"
		ocean.visible = off != "sea" and not none
		terrain.visible = off != "land" and not none
		player.ship.visible = off != "ship"
		for e in cam.compositor.compositor_effects:
			if e is TidewaterUnderwaterEffect:
				e.enabled = off != "underwater pass"
	elif n > 60 and (n - 60) % 70 > 25:
		times.append((now - last_us) / 1000.0)
	last_us = now


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if player == null or opts.has("shot") or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_ESCAPE:
			get_tree().paused = not get_tree().paused
			hud.paused = get_tree().paused
		KEY_H:
			hud.visible = not hud.visible
		KEY_T:
			# about 1.5 hours later each press
			sun_planet = frame.dir_to_planet(frame.dir_to_world(sun_planet).rotated(Vector3(0.35, 0, 1).normalized(), TAU / 16.0))
		KEY_1, KEY_2, KEY_3:
			picked_radius = {KEY_1: 10000.0, KEY_2: 40000.0, KEY_3: 100000.0}[k.physical_keycode]
			get_tree().paused = false
			get_tree().reload_current_scene.call_deferred()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	var sp := float(opts.get("speed", "0"))
	var fwd := -cam.global_basis.z
	if player:
		# test flights use an even step so every run is the same
		player.step(1.0 / 60.0 if opts.has("shot") else delta)
	else:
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
	if player == null:
		terrain.request_probes(PackedVector3Array([frame.up_dir()]))
	n += 1
	match opts.get("debug", ""):
		"nosun": sky._get_light().visible = false
		"nosky":
			sky._get_environment().ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
			sky._get_environment().reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		"noshadow": sky.shadows = false
	if opts.has("profile"):
		_profile()
		return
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
