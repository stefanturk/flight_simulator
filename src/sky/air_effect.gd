class_name AirEffect
extends CompositorEffect
## Runs air.glsl on the camera: atmosphere, clouds, light shafts, and cloud shadows.

const TidewaterRD := preload("res://addons/tidewater/core/tidewater_rd.gd")
const PERIOD := 32768.0
const DIV := 3
const SKY := 100000.0 # as in air.glsl

var clouds_on := true
var coverage := 0.47
var haze := 1.0
var dust := 0.0 # how brown the haze is
var tint := Vector3.ONE
var fronts: Array = [] # weather with its own place: [middle in the world, how wide, cloud cover, how much falls], four at most
var _state := PackedFloat32Array()
var _places := PackedFloat32Array()
var _mutex := Mutex.new()
var _r: TidewaterRD
var _rd: RenderingDevice
var _sh := {}
var _pl := {}
var _ubo: RID
var _lut: RID
var _noise: RID
var _smp: RID
var _rep: RID
var _l: RID
var _t: RID
var _size := Vector2i.ZERO
var _lut_done := false
var _n := 0


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	RenderingServer.call_on_render_thread(_rt_init)


## Air height on small worlds: thinner than Earth's, with the same total thickness overhead.
static func scale_height(radius: float) -> float:
	return 8000.0 * minf(1.0, sqrt(radius / 300000.0))


## The clouds hang about 2 km up, so there is always room to see under them; lower only over the very small worlds.
static func cloud_base(radius: float) -> float:
	return clampf(radius * 0.09, 1200.0, 2200.0)


static func cloud_top(radius: float) -> float:
	return cloud_base(radius) + maxf(1560.0 * scale_height(radius) / 4619.0, 450.0)


## Called every frame on the main thread, after the frame and camera have moved.
func update(f: PlanetFrame, cam: Vector3, sun: Vector3, illuminance: float, ambient: Vector3, time: float) -> void:
	var hr := scale_height(f.radius)
	var k := hr / 4619.0
	var y := f.radius + cam.y
	var pp := []
	for i in 3:
		pp.append(fposmod(f.ex[i] * cam.x + f.ey[i] * y + f.ez[i] * cam.z, PERIOD))
	var s := PackedFloat32Array([
		f.radius, hr * 11.0, hr, hr * 0.15,
		sun.x, sun.y, sun.z, illuminance,
		pp[0], pp[1], pp[2], fmod(time, 3600.0),
		f.ex[0], f.ex[1], f.ex[2], tint.x, f.ey[0], f.ey[1], f.ey[2], tint.y, f.ez[0], f.ez[1], f.ez[2], tint.z,
		cloud_base(f.radius), cloud_top(f.radius), coverage, 0.045,
		ambient.x, ambient.y, ambient.z, 8000.0 / hr * 0.75])
	var x := PackedFloat32Array()
	x.resize(33)
	x[0] = mini(fronts.size(), 4)
	for i in int(x[0]):
		var at: Vector3 = fronts[i][0]
		for j in 3: x[1 + i * 4 + j] = at[j]
		x[4 + i * 4] = fronts[i][1]
		x[17 + i * 4] = fronts[i][2]
		x[18 + i * 4] = fronts[i][3]
	_mutex.lock()
	_state = s
	_places = x
	_mutex.unlock()


func _rt_init() -> void:
	_r = TidewaterRD.new()
	_rd = _r.rd
	var file: RDShaderFile = load("res://src/sky/air.glsl")
	for v in [&"lut", &"march", &"composite"]:
		var sp := file.get_spirv(v)
		if sp.compile_error_compute != "":
			push_error("air %s: %s" % [v, sp.compile_error_compute])
			return
		_sh[v] = _rd.shader_create_from_spirv(sp)
		_pl[v] = _rd.compute_pipeline_create(_sh[v])
	_ubo = _r.uniform_buffer(432)
	_lut = _r.texture(256, 64, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	_noise = _r.texture_3d(128, 128, 128, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM)
	_smp = _r.sampler(false, false)
	_rep = _r.sampler(false, true)
	var ns := _r.uniform_set([TidewaterRD.u_image(0, _noise)], _r.shader("clouds.glsl", &"noise"))
	_r.dispatch(_r.pipeline("clouds.glsl", &"noise"), ns, Vector3i(32, 32, 32))


func _render_callback(_type: int, data: RenderData) -> void:
	_mutex.lock()
	var s := _state.duplicate()
	var places := _places.duplicate()
	_mutex.unlock()
	if _pl.size() < 3 or s.is_empty():
		return
	var buf := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var sd := data.get_render_scene_data()
	var size := buf.get_internal_size()
	if size.x == 0:
		return
	var half := Vector2i((size.x + DIV - 1) / DIV, (size.y + DIV - 1) / DIV)
	if size != _size:
		for t in [_l, _t]:
			if t.is_valid():
				_r._owned.erase(t)
				_rd.free_rid(t)
		_l = _r.texture(half.x, half.y, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
		_t = _r.texture(half.x, half.y, RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT)
		_size = size
	_n += 1
	var f := PackedFloat32Array()
	TidewaterUnderwaterEffect._append_projection(f, sd.get_view_projection(0).inverse())
	TidewaterUnderwaterEffect._append_transform(f, sd.get_cam_transform())
	f.append_array(s)
	f.append_array([size.x, size.y, half.x, half.y, _n % 4096, haze, 1.0 if clouds_on else 0.0, dust])
	f.append_array([_under(sd.get_cam_transform().origin.y), places[0], 0.0, 0.0])
	f.append_array(places.slice(1))
	f.resize(108)
	var bytes := f.to_byte_array()
	_rd.buffer_update(_ubo, 0, bytes.size(), bytes)
	var U := TidewaterRD
	if not _lut_done:
		_lut_done = true
		_go(&"lut", [U.u_ubo(0, _ubo), U.u_image(1, _lut)], Vector2i(256, 64))
	var depth := buf.get_depth_layer(0)
	# what lay behind the sea before the sea was drawn, for looking up from under water
	var back := depth
	if buf.has_texture(&"render_buffers", &"back_depth"): back = buf.get_texture_slice(&"render_buffers", &"back_depth", 0, 0, 1, 1)
	_go(&"march", [U.u_ubo(0, _ubo), U.u_texture(1, _smp, _lut), U.u_texture(2, _rep, _noise), U.u_texture(3, _smp, depth), U.u_image(4, _l), U.u_image(5, _t), U.u_texture(6, _smp, back)], half)
	_go(&"composite", [U.u_ubo(0, _ubo), U.u_texture(1, _smp, _l), U.u_texture(2, _smp, _t), U.u_texture(3, _smp, depth), U.u_image(4, buf.get_color_layer(0))], size)


## How deep the camera is under the waves (m), or 0 in the air.
static func _under(y: float) -> float:
	TidewaterUnderwaterEffect._shared_mutex.lock()
	var h := float(TidewaterUnderwaterEffect._shared.camera_water_height)
	TidewaterUnderwaterEffect._shared_mutex.unlock()
	return maxf(h - y, 0.0)


func _go(v: StringName, uniforms: Array[RDUniform], px: Vector2i) -> void:
	var us := UniformSetCacheRD.get_cache(_sh[v], 0, uniforms)
	_r.dispatch(_pl[v], us, Vector3i(ceili(px.x / 8.0), ceili(px.y / 8.0), 1))


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _r:
		var r := _r
		var sh := _sh
		RenderingServer.call_on_render_thread(func() -> void:
			r.free_all()
			for v in sh: r.rd.free_rid(sh[v]))
