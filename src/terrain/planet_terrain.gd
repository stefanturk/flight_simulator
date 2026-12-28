class_name PlanetTerrain
extends Node3D
## Round terrain: a quadtree on six cube faces. Heights and normals of each tile are computed once
## on the GPU into texture arrays. Only tiles near or in view exist.

const TidewaterRD := preload("res://addons/tidewater/core/tidewater_rd.gd")
const LAYERS := 640
const RES := 131
const PER_FRAME := 20
const PERIOD := 1024.0
const TEXTURES := ["rock_face_03", "aerial_rocks_02", "coast_sand_01", "aerial_grass_rock", "snow_field_aerial", "rocky_terrain_02"]
const FACES := [
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)]]


class Tile:
	var face: int
	var level: int
	var u: float # centre, -1..1
	var v: float
	var half: float
	var size: float # edge length (m)
	var c := [0.0, 0.0, 0.0] # planet-space centre on the sphere (m, 64-bit)
	var layer := -1
	var ready_frame := -1
	var used_frame := -1
	var kids: Array = []
	var node: MeshInstance3D


var frame: PlanetFrame
var seed_value := 7.0
var mountain_height := 2600.0
var max_level := 11
var split_factor := 2.2
var material: ShaderMaterial
var visible_tiles := 0
var pending := 0

var _roots: Array[Tile] = []
var _queue: Array = []
var _free_layers: Array[int] = []
var _free_nodes: Array[MeshInstance3D] = []
var _mesh: ArrayMesh
var _frame_no := 0
var _shown: Array[Tile] = []
var _planes: Array[Plane] = []
var _cam := Vector3.ZERO
var _horizon := 1e9
var _heights := Texture2DArrayRD.new()
var _normals := Texture2DArrayRD.new()
# render thread only
var _r: TidewaterRD
var _rd: RenderingDevice
var _shader := {}
var _pipe := {}
var _h_tex: RID
var _n_tex: RID
var _sets := {}
var _probe_in: RID
var _probe_out: RID
var _probe_busy := false
var _probe_mutex := Mutex.new()
var _probe_result := PackedFloat32Array()

const PROBES := 16


func setup(p_frame: PlanetFrame) -> void:
	frame = p_frame
	# keep mountains in proportion on small worlds
	mountain_height = clampf(frame.radius * 0.045, 300.0, 3200.0)
	max_level = clampi(ceili(log(frame.radius * 1.6 / 80.0) / log(2.0)), 3, 12)
	for i in range(LAYERS - 1, -1, -1):
		_free_layers.append(i)
	_build_mesh()
	material = ShaderMaterial.new()
	material.shader = load("res://src/terrain/terrain.gdshader")
	material.set_shader_parameter(&"planet_radius", frame.radius)
	material.set_shader_parameter(&"snow_line", mountain_height * 0.52)
	material.set_shader_parameter(&"tex_albedo", _load_array(["diff", "col"], true))
	material.set_shader_parameter(&"tex_normal", _load_array(["nor_gl"], false))
	material.set_shader_parameter(&"tex_arm", _load_array(["arm"], false))
	RenderingServer.call_on_render_thread(_rt_setup)
	for f in 6:
		_roots.append(_make_tile(f, 0, 0.0, 0.0, 1.0))


func _load_array(kinds: Array, _srgb: bool) -> Texture2DArray:
	var imgs: Array[Image] = []
	for t in TEXTURES:
		for k in kinds:
			var path := "res://assets/textures/%s_%s_2k.jpg" % [t, k]
			if ResourceLoader.exists(path):
				var img: Image = (load(path) as Texture2D).get_image()
				if img.is_compressed():
					img.decompress()
				img.convert(Image.FORMAT_RGB8)
				img.resize(2048, 2048)
				img.generate_mipmaps()
				imgs.append(img)
				break
	assert(imgs.size() == TEXTURES.size(), "missing terrain textures")
	var arr := Texture2DArray.new()
	arr.create_from_images(imgs)
	return arr


func _build_mesh() -> void:
	const N := 64
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in N + 1:
		for i in N + 1:
			v.append(Vector3(i, 0, j))
	for j in N:
		for i in N:
			var a := j * (N + 1) + i
			idx.append_array([a, a + N + 1, a + 1, a + 1, a + N + 1, a + N + 2])
	# skirts hide cracks between detail levels
	for side in 4:
		var start := v.size()
		for i in N + 1:
			var p: Vector3 = [Vector3(i, 1, 0), Vector3(N, 1, i), Vector3(N - i, 1, N), Vector3(0, 1, N - i)][side]
			v.append(p)
		for i in N:
			var p0 := v[start + i]
			var p1 := v[start + i + 1]
			var a := int(p0.z) * (N + 1) + int(p0.x)
			var b := int(p1.z) * (N + 1) + int(p1.x)
			idx.append_array([a, b, start + i, b, start + i + 1, start + i])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_INDEX] = idx
	_mesh = ArrayMesh.new()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _make_tile(face: int, level: int, u: float, v: float, half: float) -> Tile:
	var t := Tile.new()
	t.face = face
	t.level = level
	t.u = u
	t.v = v
	t.half = half
	var f: Array = FACES[face]
	var x := [0.0, 0.0, 0.0]
	var l := 0.0
	for i in 3:
		x[i] = float(f[0][i]) + float(f[1][i]) * u + float(f[2][i]) * v
		l += x[i] * x[i]
	l = sqrt(l)
	for i in 3:
		t.c[i] = x[i] / l * frame.radius
	t.size = 2.0 * half * frame.radius / l
	return t


# ------------------------------------------------------------------ per frame

func update(cam: Camera3D) -> void:
	_frame_no += 1
	_cam = cam.global_position
	_planes.assign(cam.get_frustum())
	var r := frame.radius
	_horizon = sqrt(maxf(_cam.y, 5.0) * (2.0 * r + _cam.y)) + sqrt(mountain_height * 1.3 * (2.0 * r + mountain_height))
	_queue.clear()
	var last := _shown
	_shown = []
	for t in _roots:
		_visit(t)
	for t in last:
		if t.used_frame != _frame_no and t.node:
			t.node.visible = false
			_free_nodes.append(t.node)
			t.node = null
	var b := frame.basis()
	for t in _shown:
		t.node.transform = Transform3D(b, frame.to_world(t.c[0], t.c[1], t.c[2]))
	visible_tiles = _shown.size()
	_queue.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
	pending = _queue.size()
	var jobs: Array = []
	for q in _queue:
		if jobs.size() >= PER_FRAME:
			break
		if _free_layers.is_empty():
			_evict()
			if _free_layers.is_empty():
				break
		var t: Tile = q[1]
		t.layer = _free_layers.pop_back()
		t.ready_frame = _frame_no + 1
		jobs.append(_push(t))
	if not jobs.is_empty():
		RenderingServer.call_on_render_thread(_rt_generate.bind(jobs))


func _visit(t: Tile) -> void:
	var p := frame.to_world(t.c[0], t.c[1], t.c[2])
	var rad := t.size * 0.72 + mountain_height * 0.5
	# distance to the tile's surface patch, not to its centre
	var d := maxf(p.distance_to(_cam) - t.size * 0.71, 0.0)
	if t.level > 1 and d > _horizon:
		return
	var mid := p + (p + Vector3(0, frame.radius, 0)).normalized() * mountain_height * 0.35
	if t.level > 1:
		for pl in _planes:
			if pl.distance_to(mid) > rad:
				return
	if t.layer < 0:
		_request(t, d)
		return
	t.used_frame = _frame_no if t.node else t.used_frame
	if t.level < max_level and d < t.size * split_factor:
		if t.kids.is_empty():
			var h := t.half * 0.5
			for o in [[-h, -h], [h, -h], [-h, h], [h, h]]:
				t.kids.append(_make_tile(t.face, t.level + 1, t.u + o[0], t.v + o[1], h))
		var all_ready := true
		for k: Tile in t.kids:
			if k.layer < 0 or k.ready_frame > _frame_no:
				all_ready = false
				if k.layer < 0:
					_request(k, d)
		if all_ready:
			t.used_frame = -1 if t.node else t.used_frame
			for k: Tile in t.kids:
				k.set_meta(&"touch", _frame_no)
				_visit(k)
			return
	if t.ready_frame <= _frame_no:
		_show(t)


func _request(t: Tile, d: float) -> void:
	_queue.append([float(t.level) * 1e7 + d, t])


func _show(t: Tile) -> void:
	t.used_frame = _frame_no
	if t.node == null:
		if _free_nodes.is_empty():
			var m := MeshInstance3D.new()
			m.mesh = _mesh
			m.material_override = material
			m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(m)
			_free_nodes.append(m)
		t.node = _free_nodes.pop_back()
		t.node.visible = true
		var f: Array = FACES[t.face]
		var c: Vector3 = f[0] + f[1] * t.u + f[2] * t.v
		var far_d := t.size * 2.0 * split_factor + t.size
		t.node.set_instance_shader_parameter(&"tile_center", Vector4(c.x, c.y, c.z, t.layer))
		var du: Vector3 = f[1] * t.half
		var dv: Vector3 = f[2] * t.half
		t.node.set_instance_shader_parameter(&"tile_du", Vector4(du.x, du.y, du.z, far_d * 0.72))
		t.node.set_instance_shader_parameter(&"tile_dv", Vector4(dv.x, dv.y, dv.z, far_d * 0.95))
		t.node.set_instance_shader_parameter(&"tile_wrap", Vector4(fposmod(t.c[0], PERIOD), fposmod(t.c[1], PERIOD), fposmod(t.c[2], PERIOD), 0.0))
		var e := t.size + mountain_height * 1.4
		t.node.custom_aabb = AABB(Vector3(-e, -e, -e), Vector3(e, e, e) * 2.0)
	_shown.append(t)


## Frees the layers of tiles that have not been needed for a while, deepest first.
func _evict() -> void:
	for t in _roots:
		_evict_below(t)


func _evict_below(t: Tile) -> bool:
	var busy := false
	for k: Tile in t.kids:
		busy = _evict_below(k) or busy
	if t.level < 2:
		return true
	var touched: int = t.get_meta(&"touch", -1000)
	if busy or t.node or _frame_no - maxi(touched, t.ready_frame) < 60:
		return true
	if t.layer >= 0:
		_free_layers.append(t.layer)
		t.layer = -1
	t.kids.clear()
	return false


func _shape(texel: float) -> Array:
	return [frame.radius * 0.75, mountain_height, 0.04, texel]


func _push(t: Tile) -> PackedByteArray:
	var f: Array = FACES[t.face]
	var o: Vector3 = f[0] + f[1] * (t.u - t.half) + f[2] * (t.v - t.half)
	var du: Vector3 = f[1] * (t.half * 2.0 / 128.0)
	var dv: Vector3 = f[2] * (t.half * 2.0 / 128.0)
	var a := PackedFloat32Array([o.x, o.y, o.z, frame.radius, du.x, du.y, du.z, t.layer, dv.x, dv.y, dv.z, seed_value])
	a.append_array(PackedFloat32Array(_shape(t.size / 128.0)))
	return a.to_byte_array()


# ------------------------------------------------------------------ height probes (collision)

## Asks for the ground height at up to PROBES planet-space directions. The answer arrives a few
## frames later in get_probes().
func request_probes(dirs: PackedVector3Array) -> void:
	if _probe_busy:
		return
	_probe_busy = true
	var a := PackedFloat32Array()
	for i in PROBES:
		var d := dirs[mini(i, dirs.size() - 1)]
		a.append_array([d.x, d.y, d.z, 0.0])
	RenderingServer.call_on_render_thread(_rt_probe.bind(a.to_byte_array()))


func get_probes() -> PackedFloat32Array:
	_probe_mutex.lock()
	var r := _probe_result
	_probe_mutex.unlock()
	return r


# ------------------------------------------------------------------ render thread

func _rt_setup() -> void:
	_rd = RenderingServer.get_rendering_device()
	var file: RDShaderFile = load("res://src/terrain/terrain_gen.glsl")
	for v in [&"height", &"normal", &"probe"]:
		var sp := file.get_spirv(v)
		if sp.compile_error_compute != "":
			push_error("terrain_gen %s: %s" % [v, sp.compile_error_compute])
			return
		_shader[v] = _rd.shader_create_from_spirv(sp)
		_pipe[v] = _rd.compute_pipeline_create(_shader[v])
	var fmt := RDTextureFormat.new()
	fmt.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	fmt.width = RES
	fmt.height = RES
	fmt.array_layers = LAYERS
	fmt.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	fmt.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	_h_tex = _rd.texture_create(fmt, RDTextureView.new())
	fmt.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	_n_tex = _rd.texture_create(fmt, RDTextureView.new())
	for v in [&"height", &"normal"]:
		_sets[v] = _rd.uniform_set_create([_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, _h_tex), _u(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, _n_tex)], _shader[v], 0)
	_probe_in = _rd.storage_buffer_create(PROBES * 16)
	_probe_out = _rd.storage_buffer_create(PROBES * 4)
	_sets[&"probe"] = _rd.uniform_set_create([_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 0, _probe_in), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, _probe_out)], _shader[&"probe"], 0)
	_publish.call_deferred()


func _publish() -> void:
	_heights.texture_rd_rid = _h_tex
	_normals.texture_rd_rid = _n_tex
	material.set_shader_parameter(&"heights", _heights)
	material.set_shader_parameter(&"normals", _normals)


static func _u(type: int, binding: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	u.add_id(rid)
	return u


func _rt_generate(jobs: Array) -> void:
	if _pipe.size() < 3:
		return
	for v in [&"height", &"normal"]:
		var l := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(l, _pipe[v])
		_rd.compute_list_bind_uniform_set(l, _sets[v], 0)
		for j: PackedByteArray in jobs:
			_rd.compute_list_set_push_constant(l, j, j.size())
			_rd.compute_list_dispatch(l, 17, 17, 1)
		_rd.compute_list_end()


func _rt_probe(data: PackedByteArray) -> void:
	if _pipe.size() < 3:
		_probe_busy = false
		return
	_rd.buffer_update(_probe_in, 0, data.size(), data)
	var pc := PackedFloat32Array([0, 0, 0, frame.radius, 0, 0, 0, 0, 0, 0, 0, seed_value])
	pc.append_array(PackedFloat32Array(_shape(_finest_texel())))
	var b := pc.to_byte_array()
	var l := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(l, _pipe[&"probe"])
	_rd.compute_list_bind_uniform_set(l, _sets[&"probe"], 0)
	_rd.compute_list_set_push_constant(l, b, b.size())
	_rd.compute_list_dispatch(l, 1, 1, 1)
	_rd.compute_list_end()
	_rd.buffer_get_data_async(_probe_out, _rt_probe_done)


func _finest_texel() -> float:
	return 2.0 * frame.radius / pow(2.0, max_level) / 128.0


func _rt_probe_done(data: PackedByteArray) -> void:
	_probe_mutex.lock()
	_probe_result = data.to_float32_array()
	_probe_mutex.unlock()
	_probe_busy = false


func _exit_tree() -> void:
	material.set_shader_parameter(&"heights", null)
	material.set_shader_parameter(&"normals", null)
	RenderingServer.call_on_render_thread(func() -> void:
		for v in _sets: _rd.free_rid(_sets[v])
		for r in [_h_tex, _n_tex, _probe_in, _probe_out]:
			if r.is_valid(): _rd.free_rid(r)
		for v in _shader: _rd.free_rid(_shader[v]))
