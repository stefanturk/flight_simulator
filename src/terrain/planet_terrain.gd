class_name PlanetTerrain
extends Node3D
## Round terrain: a quadtree on six cube faces. Heights and normals of each tile are computed once
## on the GPU into texture arrays. Only tiles near or in view exist.

const TidewaterRD := preload("res://addons/tidewater/core/tidewater_rd.gd")
const LAYERS := 1100
const RES := 131
const PER_FRAME := 20
const PERIOD := 1024.0
const TEXTURES := ["rock_face_03", "aerial_rocks_02", "coast_sand_01", "aerial_grass_rock", "snow_field_aerial", "rocky_terrain_02"]
const FACES := [
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)]]


class Grove: # the trees of one kind on a tile, at four levels of detail made when needed
	var list := PackedFloat32Array()
	var sets: Array[MultiMesh] = [null, null, null, null] # near, middle, far, thin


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
	var wood: MultiMeshInstance3D # trees, only on tiles of the forest level
	var wood_frame := -1
	var groves: Array[Grove] = [] # pines, then leafy trees; none until the list arrives
	var trees_asked := false
	var tree_list := PackedFloat32Array()
	var rock_list := PackedFloat32Array()
	var rocks: MultiMesh
	var rocks_far: MultiMesh # only the big ones, with few faces
	var reef: Array = [] # four kinds of sea growth
	var reef_nodes: Array = []
	var reef_frame := -1
	var tree_cells := {} # which trees stand in which part of the tile, made when the ship comes near


var frame: PlanetFrame
var seed_value := 7.0
var mountain_height := 2600.0
var peaks := 1.0
var sea_bias := 0.04
var flora := Vector3.ONE
var leafy := 0.3 # how many trees are leafy: -1.5 none, 1.5 all
var rock := Vector3.ONE
var max_level := 11
var split_factor := 2.3
var material: ShaderMaterial
var visible_tiles := 0
var pending := 0
var forests := true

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
var _pads: RID
var _pad_data := PackedFloat32Array()
## While true no ground is made: used until the flat places for bases are known.
var hold := false
var _probe_in: RID
var _probe_out: RID
var _probe_busy := false
var _probe_mutex := Mutex.new()
var _probe_result := PackedFloat32Array()

const PROBES := 96
const PADS := 24
const TREE_REACH := 3800.0
var tree_reach := 2900.0 # drawn in when a scene is too heavy, see tune_trees
const TREE_NEAR := 200.0
const TREE_MID := 850.0
const TREE_THIN := 1900.0
const ROCK_REACH := 1700.0
var _rock_mesh: ArrayMesh
var _rock_far: ArrayMesh
static var skip := "" # parts left out, for measuring
var _rock_material := ShaderMaterial.new()
const TREE_TRIES := 1600
var _wood_level := 8
var _wood_material: ShaderMaterial
var _wood_material_near: ShaderMaterial # with ragged needles
var _tree_near: ArrayMesh
var _tree_mid: ArrayMesh
var _tree_far: ArrayMesh
var _tree_thin: ArrayMesh
var _leaf_mesh: Array[ArrayMesh] = []
var _wood_shown: Array[Tile] = []
var _wood_free: Array[MultiMeshInstance3D] = []
const REEF_REACH := 300.0
var _reef_mesh: Array[Mesh] = []
var _reef_mat: Array[ShaderMaterial] = []
var _reef_shown: Array[Tile] = []
var _reef_free: Array = []


func setup(p_frame: PlanetFrame) -> void:
	frame = p_frame
	# keep mountains in proportion on small worlds
	mountain_height = clampf(frame.radius * 0.045, 300.0, 3200.0) * peaks
	max_level = clampi(ceili(log(frame.radius * 1.6 / 80.0) / log(2.0)), 3, 12)
	for i in range(LAYERS - 1, -1, -1):
		_free_layers.append(i)
	_build_mesh()
	material = ShaderMaterial.new()
	material.shader = load("res://src/terrain/terrain.gdshader")
	material.set_shader_parameter(&"planet_radius", frame.radius)
	material.set_shader_parameter(&"flora", flora)
	material.set_shader_parameter(&"rock_tint", rock)
	material.set_shader_parameter(&"snow_line", mountain_height * 0.52)
	material.set_shader_parameter(&"tex_albedo", _load_array(["diff", "col"], true))
	material.set_shader_parameter(&"tex_normal", _load_array(["nor_gl"], false))
	material.set_shader_parameter(&"tex_arm", _load_array(["arm"], false))
	_build_forest()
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
	const N := 32 # shading detail comes from the 128-texel normals, so the mesh can stay light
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


func _build_forest() -> void:
	_wood_level = clampi(roundi(log(frame.radius * 1.6 / 600.0) / log(2.0)), 2, max_level)
	_wood_material = ShaderMaterial.new()
	_wood_material.shader = load("res://src/terrain/forest.gdshader")
	_wood_material.set_shader_parameter(&"planet_radius", frame.radius)
	_wood_material.set_shader_parameter(&"reach", TREE_REACH)
	_wood_material.set_shader_parameter(&"flora", flora)
	_wood_material_near = _wood_material.duplicate()
	var sh := Shader.new()
	sh.code = _wood_material.shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define NEAR")
	_wood_material_near.shader = sh
	_reef_mesh = [ReefMeshes.kelp(), ReefMeshes.branches(), ReefMeshes.tubes(), ReefMeshes.fan()]
	var looks := [ # smallest, largest, sway, skin, two glow colors, brightness
		[10.0, 34.0, 1.0, Color(0.10, 0.16, 0.05), Color(0.45, 1.0, 0.25), Color(0.1, 0.9, 0.6), 0.9],
		[4.0, 13.0, 0.05, Color(0.36, 0.14, 0.12), Color(1.0, 0.35, 0.15), Color(1.0, 0.2, 0.6), 1.5],
		[4.0, 15.0, 0.03, Color(0.18, 0.12, 0.30), Color(0.15, 0.8, 1.0), Color(0.6, 0.3, 1.0), 2.4],
		[4.0, 12.0, 0.25, Color(0.30, 0.10, 0.25), Color(1.0, 0.25, 0.7), Color(0.2, 0.7, 1.0), 1.4]]
	for l in looks:
		var rm := ShaderMaterial.new()
		rm.shader = load("res://src/sea/reef.gdshader")
		rm.set_shader_parameter(&"planet_radius", frame.radius)
		rm.set_shader_parameter(&"reach", REEF_REACH)
		var names := ["size_min", "size_max", "sway", "flesh", "glow_a", "glow_b", "glow"]
		for i in names.size():
			rm.set_shader_parameter(names[i], l[i])
		_reef_mat.append(rm)
	_rock_material.shader = load("res://src/terrain/rock.gdshader")
	_rock_material.set_shader_parameter(&"planet_radius", frame.radius)
	_rock_material.set_shader_parameter(&"reach", ROCK_REACH)
	_rock_material.set_shader_parameter(&"snow_line", mountain_height * 0.52)
	_rock_material.set_shader_parameter(&"rock", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
	_rock_material.set_shader_parameter(&"rock_n", load("res://assets/textures/rock_face_03_nor_gl_2k.jpg"))
	_rock_material.set_shader_parameter(&"rock_tint", rock)
	_rock_material.set_shader_parameter(&"flora", flora)
	_rock_mesh = _boulder(10, 6)
	_rock_far = _boulder(6, 2)
	_leaf_mesh = [_leafy(5), _leafy(3), _leafy(1)]
	_tree_near = _tree_mesh(6, 10)
	_tree_mid = _tree_mesh(3, 5)
	_tree_far = _tree_mesh(1, 3)
	# the same tree, 1.35 times wider and a little taller
	var wide := SurfaceTool.new()
	wide.append_from(_tree_far, 0, Transform3D(Basis.from_scale(Vector3(1.38, 1.08, 1.38)), Vector3.ZERO))
	_tree_thin = wide.commit()
	wide = SurfaceTool.new()
	wide.append_from(_leaf_mesh[2], 0, Transform3D(Basis.from_scale(Vector3(1.38, 1.08, 1.38)), Vector3.ZERO))
	_leaf_mesh.append(wide.commit())


func _grove(g: Grove, kind: int, level: int) -> MultiMesh:
	if g.sets[level] == null:
		var mesh: Mesh = [_tree_near, _tree_mid, _tree_far, _tree_thin][level] if kind == 0 else _leaf_mesh[level]
		var list := g.list
		if level == 3: # half as many, a little larger
			list = PackedFloat32Array()
			for i in range(0, g.list.size() - 15, 32): list.append_array(g.list.slice(i, i + 16))
			if list.is_empty(): list = g.list
		g.sets[level] = _tree_set(mesh, list)
	return g.sets[level]


func _tree_set(mesh: Mesh, list: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size() / 16
	if not list.is_empty():
		mm.buffer = list
	return mm


## A conifer 1 m tall: ragged skirts of branches on a trunk. Vertex red = how exposed the needle is.
func _tree_mesh(tiers: int, sides: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for s in (4 if tiers > 2 else 0):
		var a := TAU * s / 4.0
		var b := TAU * (s + 1) / 4.0
		for p: Vector3 in [Vector3(cos(a) * 0.018, 0, sin(a) * 0.018), Vector3(cos(b) * 0.018, 0, sin(b) * 0.018), Vector3(0, 0.3, 0)]:
			st.set_uv(Vector2.ZERO)
			st.set_color(Color(0.4, 0, 0))
			st.set_normal(Vector3(cos(a), 0, sin(a)))
			st.add_vertex(p * Vector3(1, 0.99, 1))
	for t in tiers:
		var f := float(t) / tiers
		var low := lerpf(0.11, 0.84, f)
		var high := minf(low + 1.75 / (tiers + 1.0), 1.0) if t < tiers - 1 else 1.0
		var r := lerpf(0.21, 0.055, f) * (0.8 if tiers == 1 else 1.0)
		var spin := rng.randf() * TAU
		var ring: Array[Vector3] = []
		for s in sides:
			var a := spin + TAU * s / sides
			var out := r * (1.0 if s % 2 == 0 or sides < 8 else 0.62) * rng.randf_range(0.85, 1.15)
			ring.append(Vector3(cos(a) * out, low + (0.0 if s % 2 == 0 else 0.03) + rng.randf_range(-0.012, 0.012), sin(a) * out))
		for s in sides:
			var p0 := ring[s]
			var p1 := ring[(s + 1) % sides]
			for p in [[p0, 1.0, float(s)], [p1, 1.0, s + 1.0], [Vector3(0, high, 0), 0.25, s + 0.5]]:
				var v: Vector3 = p[0]
				st.set_uv(Vector2(p[2], 1.0 if p[1] > 0.5 else 0.0))
				var side := (p0 + p1) * Vector3(0.5, 0, 0.5) if p[1] < 0.5 else v * Vector3(1, 0, 1)
				st.set_color(Color(p[1] * lerpf(0.75, 1.0, f), 0, 0))
				st.set_normal((side.normalized() + Vector3(0, 0.7, 0)).normalized())
				st.add_vertex(v)
	return st.commit()


## A leafy tree 1 m tall. Vertex red = how open to the sky, green = leafy tree, blue = bark.
func _leafy(detail: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var tiers := detail + 1
	var add := func(v: Vector3, n: Vector3, bark: float, open: float) -> void:
		st.set_uv(Vector2.ZERO)
		st.set_color(Color(open, 1.0, bark))
		st.set_normal(n)
		st.add_vertex(v)
	if tiers > 2:
		var n_ := 5 if tiers > 5 else 3
		for s in n_:
			var a := TAU * s / n_
			var b := TAU * (s + 1) / n_
			var o := [Vector3(cos(a), 0, sin(a)), Vector3(cos(b), 0, sin(b))]
			var p := [o[0] * 0.034, o[1] * 0.034, o[1] * 0.018 + Vector3(0.02, 0.5, 0), o[0] * 0.018 + Vector3(0.02, 0.5, 0)]
			for j: int in [0, 1, 2, 0, 2, 3]: add.call(p[j], o[1] if j in [1, 2] else o[0], 1.0, 0.5)
	var blobs := [[Vector3(0, 0.62, 0), Vector3(0.30, 0.36, 0.30)]]
	if tiers > 5:
		blobs = [[Vector3(0, 0.76, 0), Vector3(0.25, 0.24, 0.25)]]
		for i in 5:
			var a := TAU * i / 5.0 + rng.randf_range(-0.3, 0.3)
			var r := rng.randf_range(0.19, 0.27)
			blobs.append([Vector3(cos(a) * r, rng.randf_range(0.47, 0.68), sin(a) * r), Vector3(1.0, 0.85, 1.0) * rng.randf_range(0.17, 0.22)])
	elif tiers > 2:
		blobs = [[Vector3(0.03, 0.66, 0), Vector3(0.37, 0.33, 0.37)]]
	if tiers < 3: # far away a crown is a low tent of four faces
		for s in 4:
			var a := TAU * s / 4.0
			var b := TAU * (s + 1) / 4.0
			var o0 := Vector3(cos(a), 0, sin(a))
			var o1 := Vector3(cos(b), 0, sin(b))
			add.call(Vector3(0, 1.02, 0), Vector3.UP, 0.0, 1.0)
			add.call(o0 * 0.40 + Vector3(0, 0.38, 0), (o0 + Vector3(0, 0.35, 0)).normalized(), 0.0, 0.25)
			add.call(o1 * 0.40 + Vector3(0, 0.38, 0), (o1 + Vector3(0, 0.35, 0)).normalized(), 0.0, 0.25)
		blobs = []
	for b: Array in blobs:
		var ball := SphereMesh.new()
		ball.radius = 1.0
		ball.height = 2.0
		ball.radial_segments = 7 if tiers > 5 else (6 if tiers > 2 else 4)
		ball.rings = 3 if tiers > 5 else (2 if tiers > 2 else 1)
		var arr := ball.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		for n in idx.size():
			var i := idx[n]
			var c := n - n % 3
			if (v[idx[c + 1]] - v[idx[c]]).cross(v[idx[c + 2]] - v[idx[c]]).length() < 1e-4: continue # nothing to see at the poles
			var lump := 1.0 + 0.16 * sin(v[i].x * 5.0 + v[i].y * 3.0 + b[0].x * 40.0) * float(tiers > 2)
			var at: Vector3 = b[0] + v[i] * b[1] * lump
			add.call(at, (v[i] * 0.6 + (at - Vector3(0, 0.5, 0)).normalized() * 0.7).normalized(), 0.0, clampf(0.35 + (at.y - 0.4) * 1.2 + v[i].y * 0.25, 0.1, 1.0))
	st.index()
	return st.commit()


## A rough boulder about 1 m in radius.
func _boulder(around: int, up: int) -> ArrayMesh:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = around
	ball.rings = up
	var arr := ball.get_mesh_arrays()
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = 12
	noise.frequency = 0.55
	var cuts := [Vector3(0.7, 0.5, 0.2), Vector3(-0.6, 0.6, 0.4), Vector3(0.1, 0.8, -0.7), Vector3(-0.3, 0.2, -0.9), Vector3(0.9, -0.1, -0.4), Vector3(0.2, 0.3, 0.95), Vector3(-0.95, 0.1, -0.1)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in arr[Mesh.ARRAY_INDEX]:
		var p := v[i] * (1.0 + noise.get_noise_3dv(v[i]) * 0.45)
		for c: Vector3 in cuts: # flat broken faces
			var over := p.dot(c.normalized()) - 0.74
			if over > 0.0: p -= c.normalized() * over * 0.9
		st.set_smooth_group(0)
		st.add_vertex(p)
	st.index()
	st.generate_normals()
	return st.commit()


## The tree touching a ship at the frame's centre, as [sideways offset, true if it hits the body], or empty.
func hit_tree(at: Basis, height: float, ground: float, slope: Vector3) -> Array:
	var dir := frame.up_dir()
	for t in _wood_shown:
		if t.tree_list.is_empty() and t.rock_list.is_empty() or t.size <= 0.0:
			continue
		var f: Array = FACES[t.face]
		var along: float = dir.dot(f[0])
		if along <= 0.0:
			continue
		var gu: float = (dir.dot(f[1]) / along - t.u) / t.half * 0.5 + 0.5
		var gv: float = (dir.dot(f[2]) / along - t.v) / t.half * 0.5 + 0.5
		if gu < -0.02 or gu > 1.02 or gv < -0.02 or gv > 1.02:
			continue
		if t.tree_cells.is_empty():
			for i in t.tree_list.size() / 16:
				var c := Vector2i(int(t.tree_list[i * 16 + 12] * 40.0), int(t.tree_list[i * 16 + 13] * 40.0))
				if not t.tree_cells.has(c):
					t.tree_cells[c] = []
				t.tree_cells[c].append(i)
			for i in t.rock_list.size() / 16: # stones are counted below zero
				if t.rock_list[i * 16 + 14] < 0.72: continue # too small to matter
				t.tree_cells.get_or_add(Vector2i(int(t.rock_list[i * 16 + 12] * 40.0), int(t.rock_list[i * 16 + 13] * 40.0)), []).append(-1 - i)
		var b := frame.basis()
		var du: Vector3 = b * (f[1] as Vector3) * t.size
		var dv: Vector3 = b * (f[2] as Vector3) * t.size
		for y in range(-1, 2):
			for x in range(-1, 2):
				for i: int in t.tree_cells.get(Vector2i(int(gu * 40.0) + x, int(gv * 40.0) + y), []):
					if i < 0:
						var k := (-1 - i) * 16
						var gap := du * (t.rock_list[k + 12] - gu) + dv * (t.rock_list[k + 13] - gv)
						gap.y = 0.0
						var wide := 0.7 + 7.5 * pow(t.rock_list[k + 14], 5.0)
						if gap.length() < wide * 0.9 + 1.5 and height - ground < wide * 0.65: return [gap.dot(at.x), true, "Hit a boulder"]
						continue
					var off := du * (t.tree_list[i * 16 + 12] - gu) + dv * (t.tree_list[i * 16 + 13] - gv)
					off.y = 0.0
					var z: float = t.tree_list[i * 16 + 14]
					var tall := lerpf(8.0, 21.0, z * z)
					var foot := ground - (off.x * slope.x + off.z * slope.z) / maxf(slope.y, 0.3)
					var up := height - foot
					if up > tall * 0.9 or up < -4.0:
						continue
					var ahead := absf(off.dot(at.z))
					var side := off.dot(at.x)
					if ahead < 7.0 and absf(side) < 1.7:
						return [side, true]
					if ahead < 3.0 and absf(side) < 5.6:
						return [side, false]
	return []


## Keeps the frame rate steady: gpu_ms is how long the last pictures took to draw.
var _busy_ms := 14.0
func tune_trees(gpu_ms: float, dt: float) -> void:
	if gpu_ms <= 0.0 or gpu_ms > 60.0: return
	_busy_ms = lerpf(_busy_ms, gpu_ms, 1.0 - exp(-1.5 * dt))
	var go := clampf((13.9 - _busy_ms) / 1.0, -1.0, 1.0)
	if absf(go) < 0.35: return
	tree_reach = clampf(tree_reach + go * 900.0 * dt, 1700.0, TREE_REACH)
	for m: ShaderMaterial in [_wood_material, _wood_material_near]: m.set_shader_parameter(&"reach", tree_reach)


## Shows the trees of a forest tile that is on screen and near enough.
func _show_forest(t: Tile, d: float) -> void:
	if t.groves.is_empty():
		if not t.trees_asked:
			t.trees_asked = true
			RenderingServer.call_on_render_thread(_rt_trees.bind(_push(t), t))
		return
	if _cam.y < 25.0 and d < REEF_REACH and not t.reef.is_empty():
		_show_reef(t)
	if t.tree_list.is_empty() and t.rock_list.is_empty():
		return
	t.wood_frame = _frame_no
	if t.wood == null:
		if _wood_free.is_empty():
			var m := MultiMeshInstance3D.new()
			m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			# simple trees cast the shadows of the detailed ones: same outline, far cheaper
			var sh := MultiMeshInstance3D.new()
			sh.material_override = _wood_material
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			m.add_child(sh)
			var st := MultiMeshInstance3D.new()
			st.material_override = _rock_material
			st.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			m.add_child(st)
			for i in 2: # leafy trees, and their shadows
				var lf := MultiMeshInstance3D.new()
				lf.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				lf.material_override = _wood_material
				lf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if i == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				m.add_child(lf)
			_wood_free.append(m)
		t.wood = _wood_free.pop_back()
		t.wood.visible = true
		var f: Array = FACES[t.face]
		var c: Vector3 = f[0] + f[1] * t.u + f[2] * t.v
		var du: Vector3 = f[1] * t.half
		var dv: Vector3 = f[2] * t.half
		# a box that fits, so tiles outside a shadow slice or the screen are skipped
		var low := 1e9
		var high := -1e9
		for i in range(14, t.tree_list.size(), 16):
			low = minf(low, t.tree_list[i])
			high = maxf(high, t.tree_list[i])
		if low > high: # list not here yet
			low = -mountain_height
			high = mountain_height * 1.4
		var e := t.size + (high - low) * 0.5 + 45.0
		var mid_up := c.normalized() * (low + high) * 0.5
		for m: MultiMeshInstance3D in [t.wood, t.wood.get_child(0), t.wood.get_child(1), t.wood.get_child(2), t.wood.get_child(3)]:
			m.set_instance_shader_parameter(&"tile_center", Vector4(c.x, c.y, c.z, t.layer))
			m.set_instance_shader_parameter(&"tile_du", Vector4(du.x, du.y, du.z, 0))
			m.set_instance_shader_parameter(&"tile_dv", Vector4(dv.x, dv.y, dv.z, 0))
			m.custom_aabb = AABB(mid_up - Vector3(e, e, e), Vector3(e, e, e) * 2.0)
	for k in 2:
		var g := t.groves[k]
		# round crowns keep their shape with fewer faces; in heavy scenes detail is drawn in along with the forest
		var close := (1.0 if k == 0 else 0.6) * maxf(tree_reach / TREE_REACH, 0.75)
		var level := 0 if d < TREE_NEAR * close else (1 if d < TREE_MID * close else (3 if d > TREE_THIN * close else 2))
		var show_ := (t.wood if k == 0 else t.wood.get_child(2)) as MultiMeshInstance3D
		var shade := t.wood.get_child(0 if k == 0 else 3) as MultiMeshInstance3D
		if g.list.is_empty() or skip.contains("leaf") and k == 1 or skip.contains("pine") and k == 0:
			show_.multimesh = null
			shade.visible = false
			continue
		show_.multimesh = _grove(g, k, level)
		show_.material_override = _wood_material_near if level == 0 and not skip.contains("cut") else _wood_material
		shade.visible = level == 0 and not skip.contains("shade")
		if level == 0: shade.multimesh = _grove(g, k, 1)
	var stones := t.wood.get_child(1) as MultiMeshInstance3D
	stones.visible = not skip.contains("rock") and d < ROCK_REACH and not t.rock_list.is_empty()
	if stones.visible:
		if d < 350.0:
			if t.rocks == null: t.rocks = _tree_set(_rock_mesh, t.rock_list)
			stones.multimesh = t.rocks
		else:
			if t.rocks_far == null:
				var big := PackedFloat32Array()
				for i in range(0, t.rock_list.size(), 16): if t.rock_list[i + 14] > 0.62: big.append_array(t.rock_list.slice(i, i + 16))
				t.rocks_far = _tree_set(_rock_far, big)
			stones.multimesh = t.rocks_far
	stones.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d < 200.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wood_shown.append(t)


func _show_reef(t: Tile) -> void:
	t.reef_frame = _frame_no
	_reef_shown.append(t)
	if not t.reef_nodes.is_empty():
		return
	var set_: Array = _reef_free.pop_back() if not _reef_free.is_empty() else []
	if set_.is_empty():
		for k in 4:
			var m := MultiMeshInstance3D.new()
			m.material_override = _reef_mat[k]
			m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			set_.append(m)
	t.reef_nodes = set_
	var f: Array = FACES[t.face]
	var c: Vector3 = f[0] + f[1] * t.u + f[2] * t.v
	var du: Vector3 = f[1] * t.half
	var dv: Vector3 = f[2] * t.half
	var e := t.size + mountain_height * 1.4
	for k in 4:
		var m: MultiMeshInstance3D = set_[k]
		m.multimesh = t.reef[k]
		m.visible = t.reef[k] != null
		m.set_instance_shader_parameter(&"tile_center", Vector4(c.x, c.y, c.z, t.layer))
		m.set_instance_shader_parameter(&"tile_du", Vector4(du.x, du.y, du.z, 0))
		m.set_instance_shader_parameter(&"tile_dv", Vector4(dv.x, dv.y, dv.z, 0))
		m.custom_aabb = AABB(Vector3(-e, -e, -e), Vector3(e, e, e) * 2.0)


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
	if hold: return
	_frame_no += 1
	_cam = cam.global_position
	_planes.assign(cam.get_frustum())
	var r := frame.radius
	_horizon = sqrt(maxf(_cam.y, 5.0) * (2.0 * r + _cam.y)) + sqrt(mountain_height * 1.3 * (2.0 * r + mountain_height))
	if _cam.y < -1.5: # nothing shows through more water than this
		_horizon = 520.0
	_queue.clear()
	var last := _shown
	_shown = []
	var last_wood := _wood_shown
	_wood_shown = []
	var last_reef := _reef_shown
	_reef_shown = []
	for t in _roots:
		_visit(t)
	for t in last_reef:
		if t.reef_frame != _frame_no and not t.reef_nodes.is_empty():
			for m: MultiMeshInstance3D in t.reef_nodes:
				m.visible = false
			_reef_free.append(t.reef_nodes)
			t.reef_nodes = []
	for t in last:
		if t.used_frame != _frame_no and t.node:
			t.node.visible = false
			_free_nodes.append(t.node)
			t.node = null
	for t in last_wood:
		if t.wood_frame != _frame_no and t.wood:
			t.wood.visible = false
			_wood_free.append(t.wood)
			t.wood = null
	var b := frame.basis()
	for t in _reef_shown:
		for m: MultiMeshInstance3D in t.reef_nodes:
			m.transform = Transform3D(b, frame.to_world(t.c[0], t.c[1], t.c[2]))
	for t in _wood_shown:
		t.wood.transform = Transform3D(b, frame.to_world(t.c[0], t.c[1], t.c[2]))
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
	if forests and t.level == _wood_level and d < tree_reach and t.ready_frame <= _frame_no:
		_show_forest(t, d)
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
	if busy or t.node or t.wood or not t.reef_nodes.is_empty() or _frame_no - maxi(touched, t.ready_frame) < 60:
		return true
	if t.layer >= 0:
		_free_layers.append(t.layer)
		t.layer = -1
		t.groves = []
		t.rocks = null
		t.rocks_far = null
		t.rock_list = PackedFloat32Array()
		t.trees_asked = false
		t.reef.clear()
		t.tree_list = PackedFloat32Array()
		t.tree_cells = {}
	t.kids.clear()
	return false


func _shape(texel: float) -> Array:
	return [frame.radius * 0.75, mountain_height, sea_bias, texel]


func _push(t: Tile) -> PackedByteArray:
	var f: Array = FACES[t.face]
	var o: Vector3 = f[0] + f[1] * (t.u - t.half) + f[2] * (t.v - t.half)
	var du: Vector3 = f[1] * (t.half * 2.0 / 128.0)
	var dv: Vector3 = f[2] * (t.half * 2.0 / 128.0)
	var a := PackedFloat32Array([o.x, o.y, o.z, frame.radius, du.x, du.y, du.z, t.layer, dv.x, dv.y, dv.z, seed_value])
	a.append_array(PackedFloat32Array(_shape(t.size / 128.0)))
	return a.to_byte_array()


# ------------------------------------------------------------------ height probes (collision)

## Flat places: each is [direction, radius (m), height (m)]. Set before any ground is made.
func set_pads(list: Array) -> void:
	var a := PackedFloat32Array()
	a.resize(PADS * 8)
	for i in mini(list.size(), PADS):
		var d: Vector3 = list[i][0]
		a[i * 8] = d.x; a[i * 8 + 1] = d.y; a[i * 8 + 2] = d.z; a[i * 8 + 3] = list[i][1]; a[i * 8 + 4] = list[i][2]
	var b := a.to_byte_array()
	RenderingServer.call_on_render_thread(func() -> void: _rd.buffer_update(_pads, 0, b.size(), b))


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
	for v in [&"height", &"normal", &"probe", &"trees"]:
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
	var none := PackedByteArray()
	none.resize(PADS * 32)
	_pads = _rd.storage_buffer_create(none.size(), none)
	for v in [&"height", &"normal", &"trees"]:
		_sets[v] = _rd.uniform_set_create([_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, _h_tex), _u(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, _n_tex)] + ([_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, _pads)] if v != &"trees" else []), _shader[v], 0)
	_probe_in = _rd.storage_buffer_create(PROBES * 16)
	_probe_out = _rd.storage_buffer_create(PROBES * 4)
	_sets[&"probe"] = _rd.uniform_set_create([_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 0, _probe_in), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, _probe_out), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, _pads)], _shader[&"probe"], 0)
	_publish.call_deferred()


func _publish() -> void:
	_heights.texture_rd_rid = _h_tex
	_normals.texture_rd_rid = _n_tex
	material.set_shader_parameter(&"heights", _heights)
	material.set_shader_parameter(&"normals", _normals)
	_wood_material.set_shader_parameter(&"heights", _heights)
	_wood_material_near.set_shader_parameter(&"heights", _heights)
	_rock_material.set_shader_parameter(&"heights", _heights)
	for rm in _reef_mat:
		rm.set_shader_parameter(&"heights", _heights)


static func _u(type: int, binding: int, rid: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = type
	u.binding = binding
	u.add_id(rid)
	return u


func _rt_generate(jobs: Array) -> void:
	if _pipe.size() < 4:
		return
	for v in [&"height", &"normal"]:
		var l := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(l, _pipe[v])
		_rd.compute_list_bind_uniform_set(l, _sets[v], 0)
		for j: PackedByteArray in jobs:
			_rd.compute_list_set_push_constant(l, j, j.size())
			_rd.compute_list_dispatch(l, 17, 17, 1)
		_rd.compute_list_end()


func _rt_trees(push: PackedByteArray, t: Tile) -> void:
	if _pipe.size() < 4:
		t.trees_asked = false
		return
	var empty := PackedByteArray()
	empty.resize(64 + TREE_TRIES * 64)
	var buf := _rd.storage_buffer_create(empty.size(), empty)
	var set1 := _rd.uniform_set_create([_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 0, buf), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, _pads)], _shader[&"trees"], 1)
	var l := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(l, _pipe[&"trees"])
	_rd.compute_list_bind_uniform_set(l, _sets[&"trees"], 0)
	_rd.compute_list_bind_uniform_set(l, set1, 1)
	_rd.compute_list_set_push_constant(l, push, push.size())
	_rd.compute_list_dispatch(l, ceili(TREE_TRIES / 64.0), 1, 1)
	_rd.compute_list_end()
	var rd := _rd
	_rd.buffer_get_data_async(buf, func(data: PackedByteArray) -> void:
		_got_trees.call_deferred(t, data)
		RenderingServer.call_on_render_thread(func() -> void: rd.free_rid(buf)))


func _got_trees(t: Tile, data: PackedByteArray) -> void:
	if t.layer < 0:
		return
	var count := mini(data.decode_u32(0), TREE_TRIES)
	var all := data.slice(64, 64 + count * 64).to_float32_array()
	t.rock_list = PackedFloat32Array()
	t.tree_cells = {}
	var land := PackedFloat32Array()
	var kinds: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	for i in count:
		var one := all.slice(i * 16, i * 16 + 16)
		if one[14] < 0.0:
			one[14] = -one[14]
			kinds[int(one[15] * 3.999)].append_array(one)
		elif one[15] >= 2.0:
			one[15] -= 2.0
			t.rock_list.append_array(one)
		else:
			land.append_array(one)
	t.tree_list = land
	t.rocks = null
	t.rocks_far = null
	# leafy trees and pines grow in patches that run into each other
	var standing := PackedFloat32Array()
	var kin: Array[Grove] = [Grove.new(), Grove.new()]
	var face: Array = FACES[t.face]
	for i in range(0, land.size(), 16):
		var q: Vector3 = (face[0] + face[1] * (t.u + (land[i + 12] * 2.0 - 1.0) * t.half) + face[2] * (t.v + (land[i + 13] * 2.0 - 1.0) * t.half)).normalized() * frame.radius
		var blend := sin(q.x / 210.0) * sin(q.z / 170.0) + sin(q.y / 130.0 + q.x / 330.0) * 0.6 + (fposmod(land[i + 15] * 53.3, 1.0) - 0.5) * 1.1
		var one := land.slice(i, i + 16)
		if blend > -leafy:
			if fposmod(one[15] * 91.7, 1.0) < 0.38: continue # leafy crowns are wide: fewer stand on the same ground
			kin[1].list.append_array(one)
		else: kin[0].list.append_array(one)
		standing.append_array(one)
	t.tree_list = standing
	t.groves = kin
	t.reef.clear()
	for k in 4:
		t.reef.append(_tree_set(_reef_mesh[k], kinds[k]) if not kinds[k].is_empty() else null)


func _rt_probe(data: PackedByteArray) -> void:
	if _pipe.size() < 4:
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
	_rd.compute_list_dispatch(l, ceili(PROBES / 16.0), 1, 1)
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
	_wood_material.set_shader_parameter(&"heights", null)
	_wood_material_near.set_shader_parameter(&"heights", null)
	_rock_material.set_shader_parameter(&"heights", null)
	for rm in _reef_mat:
		rm.set_shader_parameter(&"heights", null)
	RenderingServer.call_on_render_thread(func() -> void:
		for v in _sets: _rd.free_rid(_sets[v])
		for r in [_h_tex, _n_tex, _probe_in, _probe_out, _pads]:
			if r.is_valid(): _rd.free_rid(r)
		for v in _shader: _rd.free_rid(_shader[v]))
