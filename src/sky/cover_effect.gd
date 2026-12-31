class_name CoverEffect
extends CompositorEffect
## Runs cover.glsl before see-through things are drawn, so AirEffect knows how much of them covers the sky.

var _rd: RenderingDevice
var _sh: RID
var _pl: RID
var _smp: RID


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	RenderingServer.call_on_render_thread(_rt_init)


func _rt_init() -> void:
	_rd = RenderingServer.get_rendering_device()
	if _rd == null: return
	var file: RDShaderFile = load("res://src/sky/cover.glsl")
	_sh = _rd.shader_create_from_spirv(file.get_spirv())
	_pl = _rd.compute_pipeline_create(_sh)
	_smp = _rd.sampler_create(RDSamplerState.new())


func _render_callback(_type: int, data: RenderData) -> void:
	if not _pl.is_valid(): return
	var buf := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var size := buf.get_internal_size()
	if size.x == 0: return
	var d := RDUniform.new()
	d.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	d.binding = 0
	d.add_id(_smp)
	d.add_id(buf.get_depth_layer(0))
	var c := RDUniform.new()
	c.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	c.binding = 1
	c.add_id(buf.get_color_layer(0))
	var us := UniformSetCacheRD.get_cache(_sh, 0, [d, c])
	var p := data.get_render_scene_data().get_cam_projection() * Vector4(0, 0, -AirEffect.SKY, 1)
	var far := PackedFloat32Array([maxf(p.z / p.w, 0.0), 0.0, 0.0, 0.0]).to_byte_array()
	var l := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(l, _pl)
	_rd.compute_list_bind_uniform_set(l, us, 0)
	_rd.compute_list_set_push_constant(l, far, far.size())
	_rd.compute_list_dispatch(l, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		var rd := _rd
		var ids := [_smp, _sh] # the pipeline goes with its shader
		RenderingServer.call_on_render_thread(func() -> void:
			for i: RID in ids:
				if i.is_valid(): rd.free_rid(i))
