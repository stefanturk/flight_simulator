class_name PlanetTerrain
extends Node3D
## Round terrain: a quadtree on six cube faces. Heights and normals of each tile are computed once
## on the GPU into texture arrays. Only tiles near or in view exist.

const TidewaterRD := preload("res://addons/tidewater/core/tidewater_rd.gd")
const LAYERS := 1100
const RES := 131
const PER_FRAME := 20 # tiles, while a world loads
const STRIPS := [[0, 5], [5, 4], [9, 4], [13, 4]] # a tile is made in four strips of rows (of 8), so no single frame is slow
const PERIOD := 1024.0
const TEXTURES := ["rock_face_03", "aerial_rocks_02", "coast_sand_01", "forrest_ground_01", "snow_field_aerial", "rocky_terrain_02", "brown_mud_leaves_01"]
const FACES := [
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)]]


class Grove: # the trees of one kind on a tile
	var list := PackedFloat32Array()
	var set_: MultiMesh
	var thin: MultiMesh # every other tree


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
	var groves: Array[Grove] = [] # pines, leafy trees, then this world's two strange plants; none until the list arrives
	var low := 0.0 # lowest and highest foot of anything growing here
	var high := 0.0
	var weeds: Array = [] # sea growth: [u, v, size, random, height of its foot, kind]
	var weed_cells := {}
	var trees_asked := false
	var tree_list := PackedFloat32Array()
	var rock_list := PackedFloat32Array()
	var rocks: Array = [] # three shapes of stone, near and far, made when needed
	var brush: MultiMesh # bushes, ferns and grass
	var brush_far: MultiMesh # only the bushes
	var reef: Array = [] # four kinds of sea growth
	var reef_nodes: Array = []
	var reef_frame := -1
	var tree_cells := {} # which trees stand in which part of the tile, made when the ship comes near


var frame: PlanetFrame
var seed_value := 7.0
var mountain_height := 2600.0
var peaks := 1.0
var sea_bias := 0.04
var sea_deep := 0.0 # how much deeper the sea is than the shape of the land would make it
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
var _making: Array = [] # tiles under way: [tile, its numbers, next strip]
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
var _cover := Texture2DArrayRD.new()
# render thread only
var _r: TidewaterRD
var _rd: RenderingDevice
var _shader := {}
var _pipe := {}
var _h_tex: RID
var _n_tex: RID
var _c_tex: RID # what covers the land
var _sets := {}
var _pads: RID
var _pad_data := PackedFloat32Array()
## While true no ground is made: used until the flat places for bases are known.
var hold := false
var _probe_in: RID
var _probe_out: RID
var _probe_busy := false
var answers := 0 # how many times the ground has been measured
var _probe_mutex := Mutex.new()
var _probe_result := PackedFloat32Array()

const PROBES := 96
const PADS := 48
const TREE_REACH := 3800.0
var tree_reach := 2300.0 # drawn in when a scene is too heavy, see tune_trees
const TREE_NEAR := 350.0
const TREE_THIN := 850.0
const ODD_NEAR := 190.0
const TREE_SHADE := 330.0
const BRUSH_REACH := 600.0
const ROCK_REACH := 1700.0
var _rock_mesh: Array[Mesh] = [] # three shapes, each near then far
static var skip := "" # parts left out, for measuring
var _rock_material := ShaderMaterial.new()
const TREE_TRIES := 1600
var _wood_level := 8
var _plant_mat: Array[ShaderMaterial] = [] # firs, leafy or desert trees, undergrowth
var _plant_far: Array[ShaderMaterial] = [] # the same without the close-up work
var _plant_thin: Array[ShaderMaterial] = []
var number := 0 # which world this is: it has its own strange plants
var strange: Array[Strange] = []
var dry := false # a desert world: other trees
var _card: ArrayMesh
var _cards: ArrayMesh
var _cards_far: ArrayMesh
static var _plant_tex: Array = [] # shared by every world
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
	material.set_shader_parameter(&"dunes", 1.0 if dry else 0.0)
	material.set_shader_parameter(&"snow_line", mountain_height * (1.15 if dry else 0.52)) # deserts: only the very highest tops
	material.set_shader_parameter(&"tex_albedo", _load_array(["diff", "col"], true))
	material.set_shader_parameter(&"tex_normal", _load_array(["nor_gl"], false))
	material.set_shader_parameter(&"tex_arm", _load_array(["arm"], false))
	_build_forest()
	_build_grass()
	RenderingServer.call_on_render_thread(_rt_setup)
	for f in 6:
		_roots.append(_make_tile(f, 0, 0.0, 0.0, 1.0))


static var _ground := {} # the same for every world: unpacking them again froze each jump for two seconds

func _load_array(kinds: Array, _srgb: bool) -> Texture2DArray:
	if _ground.has(kinds[0]): return _ground[kinds[0]]
	var imgs: Array[Image] = []
	for t in TEXTURES:
		for k in kinds:
			var path := "res://assets/textures/%s_%s_2k.jpg" % [t, k]
			if ResourceLoader.exists(path):
				var img: Image = (load(path) as Texture2D).get_image()
				assert(img.is_compressed() and img.has_mipmaps() and img.get_width() == 2048, "import %s compressed for the graphics chip" % path)
				imgs.append(img)
				break
	assert(imgs.size() == TEXTURES.size(), "missing terrain textures")
	var arr := Texture2DArray.new()
	arr.create_from_images(imgs)
	_ground[kinds[0]] = arr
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
	for k in 3:
		var kind := 3 if k == 1 and dry else k
		_plant_mat.append(plant_material("", kind, flora))
		_plant_far.append(plant_material("#define FAR", kind, flora))
		_plant_thin.append(plant_material("#define FAR\n#define THIN", kind, flora))
	for m in _plant_mat + _plant_far + _plant_thin:
		m.set_shader_parameter(&"planet_radius", frame.radius)
		m.set_shader_parameter(&"reach", TREE_REACH)
	strange = Strange.grow(number, flora)
	for s in strange:
		s.mat.set_shader_parameter(&"planet_radius", frame.radius)
		s.mat.set_shader_parameter(&"reach", tree_reach)
	_card = _make_cards(1)
	_cards = _make_cards(7)
	_cards_far = _make_cards(2)
	_reef_mesh = [ReefMeshes.kelp(), ReefMeshes.branches(), ReefMeshes.tubes(), ReefMeshes.fan()]
	var looks := [ # smallest, largest, sway, skin, two glow colors, brightness
		[WEED[0][0], WEED[0][1], 1.0, Color(0.10, 0.16, 0.05), Color(0.45, 1.0, 0.25), Color(0.1, 0.9, 0.6), 0.9],
		[WEED[1][0], WEED[1][1], 0.05, Color(0.36, 0.14, 0.12), Color(1.0, 0.35, 0.15), Color(1.0, 0.2, 0.6), 1.5],
		[WEED[2][0], WEED[2][1], 0.03, Color(0.18, 0.12, 0.30), Color(0.15, 0.8, 1.0), Color(0.6, 0.3, 1.0), 2.4],
		[WEED[3][0], WEED[3][1], 0.25, Color(0.30, 0.10, 0.25), Color(1.0, 0.25, 0.7), Color(0.2, 0.7, 1.0), 1.4]]
	var drift := fposmod(number * 0.618, 1.0) * 0.8 if number > 0 else 0.0 # every sea has its own colours
	for l in looks:
		for i in [3, 4, 5]: l[i] = Color.from_hsv(fposmod((l[i] as Color).h + drift, 1.0), l[i].s, l[i].v)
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
	_rock_material.set_shader_parameter(&"snow_line", mountain_height * (1.15 if dry else 0.52)) # deserts: only the very highest tops
	_rock_material.set_shader_parameter(&"rock", load("res://assets/plants/boulders_diff_2k.jpg"))
	_rock_material.set_shader_parameter(&"rock_n", load("res://assets/plants/boulders_nor_gl_2k.jpg"))
	_rock_material.set_shader_parameter(&"rock_tint", rock)
	_rock_material.set_shader_parameter(&"flora", flora)
	_rock_material.set_shader_parameter(&"grain", load("res://assets/textures/rock_face_03_diff_2k.jpg"))
	var stones := (load("res://assets/plants/boulders.glb") as PackedScene).instantiate()
	for n in 3: for far in 2: _rock_mesh.append((stones.get_node("r%d_%d" % [n, far]) as MeshInstance3D).mesh)
	stones.free()


static var _shaders := {}
static func _plant_shader(defines: String) -> Shader:
	if not _shaders.has(defines):
		var sh := Shader.new()
		sh.code = (load("res://src/terrain/plants.gdshader") as Shader).code.replace("shader_type spatial;", "shader_type spatial;\n" + defines)
		_shaders[defines] = sh
	return _shaders[defines]


## A material that shows the scanned plants.
static func plant_material(defines: String, kind: int, tint: Vector3) -> ShaderMaterial:
	if _plant_tex.is_empty():
		for part in ["color", "shape"]:
			var imgs: Array[Image] = []
			for i in 16: imgs.append((load("res://assets/plants/%02d_%s.png" % [i, part]) as Texture2D).get_image())
			var arr := Texture2DArray.new()
			arr.create_from_images(imgs)
			_plant_tex.append(arr)
	var dims := PackedVector4Array()
	for e: Array in (load("res://assets/plants/sizes.json") as JSON).data["size"]: dims.append(Vector4(e[1], e[2], 0, 0))
	var m := ShaderMaterial.new()
	m.shader = _plant_shader(defines)
	m.set_shader_parameter(&"flora", tint)
	m.set_shader_parameter(&"kind", kind)
	m.set_shader_parameter(&"dims", dims)
	m.set_shader_parameter(&"plant_color", _plant_tex[0])
	m.set_shader_parameter(&"plant_shape", _plant_tex[1])
	return m


## Flat cards for the plant shader; z tells the plants of one group apart.
static func _make_cards(count: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in count:
		for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5), Vector2(-0.5, -0.5), Vector2(0.5, 0.5), Vector2(0.5, -0.5)]:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(c.x, c.y, k))
	st.index()
	return st.commit()


func _tree_set(mesh: Mesh, list: PackedFloat32Array) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = list.size() / 16
	if not list.is_empty():
		mm.buffer = list
	return mm


func _odd_mats() -> Array[ShaderMaterial]:
	var out: Array[ShaderMaterial] = []
	for s in strange: out.append(s.mat)
	return out


func _odd_here(t: Tile) -> bool:
	for k in strange.size(): if not t.groves[2 + k].list.is_empty(): return true
	return false


## Which of the two strange plants grows at this place (planet space): each keeps mostly to its own stands.
func _odd_at(q: Vector3, r: float) -> int:
	return 0 if sin(q.x / 410.0 + q.y / 290.0) + sin(q.z / 330.0 - q.y / 500.0) + (fposmod(r * 61.3, 1.0) - 0.5) * 0.7 > 0.0 else 1


## Where the ship is on a tile, as [u, v, one tile along u, one tile along v] in world metres, or empty.
func _on_tile(t: Tile) -> Array:
	if t.size <= 0.0: return []
	var dir := frame.up_dir()
	var f: Array = FACES[t.face]
	var along: float = dir.dot(f[0])
	if along <= 0.0: return []
	var gu: float = (dir.dot(f[1]) / along - t.u) / t.half * 0.5 + 0.5
	var gv: float = (dir.dot(f[2]) / along - t.v) / t.half * 0.5 + 0.5
	if gu < -0.04 or gu > 1.04 or gv < -0.04 or gv > 1.04: return []
	var b := frame.basis()
	return [gu, gv, b * (f[1] as Vector3) * t.size, b * (f[2] as Vector3) * t.size]


## The strange plant you are touching: {what: "stem", "crown" or "burst", side, name, size}, or empty.
## A soft one is gone afterwards.
func hit_strange(at: Basis, height: float, ground: float, slope: Vector3) -> Dictionary:
	for t in _wood_shown:
		if t.groves.size() < 2 + strange.size() or not _odd_here(t): continue
		var on := _on_tile(t)
		if on.is_empty(): continue
		for k in strange.size():
			var s := strange[k]
			var g := t.groves[2 + k]
			var far_: float = maxf(float(Strange.SIZE[s.kind][5]), float(Strange.SIZE[s.kind][2])) * s.wide * float(Strange.SIZE[s.kind][1]) + 6.0
			for i in range(0, g.list.size(), 16):
				var off: Vector3 = on[2] * (g.list[i + 12] - on[0]) + on[3] * (g.list[i + 13] - on[1])
				if absf(off.x) > far_ or absf(off.z) > far_: continue
				off.y = 0.0
				var foot := ground - (off.x * slope.x + off.z * slope.z) / maxf(slope.y, 0.3)
				var what := s.touch(g.list[i + 14], off.length(), height - foot, 1.6)
				if what == "": continue
				var hit := {"what": what, "side": off.dot(at.x), "name": Strange.NAMES.get(s.kind, ""), "size": s.size_of(g.list[i + 14])}
				if s.kind in Strange.SOFT:
					hit.what = "burst"
					g.list = g.list.slice(0, i) + g.list.slice(i + 16)
					g.set_ = null
					g.thin = null
				return hit
	return {}


## The growth on the sea floor you are touching: [kind, size (m)], or empty. Coral breaks: it is gone afterwards.
## Kinds: 0 kelp, 1 branches, 2 tubes, 3 fans.
func hit_reef(height: float) -> Array:
	for t in _reef_shown:
		var on := _on_tile(t)
		if on.is_empty() or t.weeds.is_empty(): continue
		if t.weed_cells.is_empty():
			for w: Array in t.weeds: t.weed_cells.get_or_add(Vector2i(int(w[0] * 40.0), int(w[1] * 40.0)), []).append(w)
		for y in range(-1, 2):
			for x in range(-1, 2):
				var cell := Vector2i(int(on[0] * 40.0) + x, int(on[1] * 40.0) + y)
				for w: Array in t.weed_cells.get(cell, []):
					var big := weed_size(w)
					var off: Vector3 = on[2] * (w[0] - on[0]) + on[3] * (w[1] - on[1])
					off.y = 0.0
					if height - w[4] > big * 0.92 + 0.8 or off.length() > big * WEED_WIDE[w[5]] + 1.4: continue
					if w[5] > 0:
						t.weed_cells[cell].erase(w)
						t.weeds.erase(w)
						_replant(t, w[5])
					return [w[5], big]
	return []


const WEED := [[10.0, 34.0], [4.0, 13.0], [4.0, 15.0], [4.0, 12.0]] # smallest and largest (m), as in _build_forest
const WEED_WIDE := [0.10, 0.34, 0.28, 0.42]

static func weed_size(w: Array) -> float:
	return minf(lerpf(WEED[w[5]][0], WEED[w[5]][1], w[2] * w[2]), maxf((-w[4] - 3.0) / 1.05, 0.5))


func _replant(t: Tile, k: int) -> void:
	var list := PackedFloat32Array()
	for w: Array in t.weeds: if w[5] == k: list.append_array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, w[0], w[1], w[2], w[3]])
	if t.reef.size() <= k: return
	t.reef[k] = _tree_set(_reef_mesh[k], list) if not list.is_empty() else null
	if t.reef_nodes.is_empty(): return
	t.reef_nodes[k].multimesh = t.reef[k]
	t.reef_nodes[k].visible = t.reef[k] != null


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
	tree_reach = clampf(tree_reach + go * 900.0 * dt, 1500.0, TREE_REACH)
	for m in _plant_mat + _plant_far + _plant_thin + _odd_mats(): m.set_shader_parameter(&"reach", tree_reach)


## Shows the trees of a forest tile that is on screen and near enough.
func _show_forest(t: Tile, d: float) -> void:
	if t.groves.is_empty():
		if not t.trees_asked:
			t.trees_asked = true
			RenderingServer.call_on_render_thread(_rt_trees.bind(_push(t, 1.0 if not strange.is_empty() else 0.0), t))
		return
	if _cam.y < 25.0 and d < REEF_REACH and not t.reef.is_empty():
		_show_reef(t)
	if t.tree_list.is_empty() and t.rock_list.is_empty() and not _odd_here(t):
		return
	t.wood_frame = _frame_no
	if t.wood == null:
		if _wood_free.is_empty():
			var m := MultiMeshInstance3D.new()
			m.material_override = _plant_mat[0]
			for i in 5 + strange.size(): # leafy trees, undergrowth, three shapes of stone, strange plants
				var c := MultiMeshInstance3D.new()
				c.material_override = _plant_mat[i + 1] if i < 2 else (_rock_material if i < 5 else strange[i - 5].mat)
				m.add_child(c)
			for c: MultiMeshInstance3D in [m] + m.get_children():
				c.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			_wood_free.append(m)
		t.wood = _wood_free.pop_back()
		t.wood.visible = true
		var f: Array = FACES[t.face]
		var c: Vector3 = f[0] + f[1] * t.u + f[2] * t.v
		var du: Vector3 = f[1] * t.half
		var dv: Vector3 = f[2] * t.half
		# a box that fits, so tiles outside a shadow slice or the screen are skipped
		var low := t.low
		var high := t.high
		var e := t.size + (high - low) * 0.5 + 45.0
		var mid_up := c.normalized() * (low + high) * 0.5
		for m: MultiMeshInstance3D in [t.wood] + t.wood.get_children():
			m.set_instance_shader_parameter(&"tile_center", Vector4(c.x, c.y, c.z, t.layer))
			m.set_instance_shader_parameter(&"tile_du", Vector4(du.x, du.y, du.z, 0))
			m.set_instance_shader_parameter(&"tile_dv", Vector4(dv.x, dv.y, dv.z, 0))
			m.custom_aabb = AABB(mid_up - Vector3(e, e, e), Vector3(e, e, e) * 2.0)
	var shade := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if d < TREE_SHADE and not skip.contains("shade") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 2:
		var g := t.groves[k]
		var show_ := (t.wood if k == 0 else t.wood.get_child(0)) as MultiMeshInstance3D
		if g.list.is_empty() or skip.contains("leaf") and k == 1 or skip.contains("pine") and k == 0:
			show_.multimesh = null
			continue
		if g.set_ == null: g.set_ = _tree_set(_card, g.list)
		if d > TREE_THIN and g.thin == null:
			var half := PackedFloat32Array()
			for i in range(0, g.list.size(), 32): half.append_array(g.list.slice(i, i + 16))
			g.thin = _tree_set(_card, half)
		show_.multimesh = g.thin if d > TREE_THIN else g.set_
		show_.material_override = (_plant_thin if d > TREE_THIN else (_plant_far if d > TREE_NEAR else _plant_mat))[k]
		show_.cast_shadow = shade
	for k in strange.size():
		var show_ := t.wood.get_child(5 + k) as MultiMeshInstance3D
		var g := t.groves[2 + k]
		show_.visible = not g.list.is_empty() and not skip.contains("odd")
		if not show_.visible: continue
		if d < ODD_NEAR:
			if g.set_ == null: g.set_ = _tree_set(strange[k].near, g.list)
			show_.multimesh = g.set_
		else:
			if g.thin == null: g.thin = _tree_set(strange[k].far, g.list)
			show_.multimesh = g.thin
		show_.cast_shadow = shade if d < ODD_NEAR else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var low_ := t.wood.get_child(1) as MultiMeshInstance3D
	low_.visible = d < BRUSH_REACH and not skip.contains("brush")
	if low_.visible:
		if t.brush == null:
			var spots := t.tree_list.duplicate()
			spots.append_array(t.rock_list)
			t.brush = _tree_set(_cards, spots)
			t.brush_far = _tree_set(_cards_far, spots)
		low_.multimesh = t.brush if d < 200.0 else t.brush_far
		low_.material_override = _plant_mat[2] if d < 200.0 else _plant_far[2]
		low_.cast_shadow = shade if d < 120.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var far := int(d > 260.0)
	var stony := not skip.contains("rock") and d < ROCK_REACH and not t.rock_list.is_empty()
	if stony and t.rocks.is_empty():
		var by: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
		for i in range(0, t.rock_list.size(), 16):
			var one := t.rock_list.slice(i, i + 16)
			var n := int(fposmod(one[15] * 37.7, 1.0) * 2.999) * 2
			by[n].append_array(one)
			if one[14] > 0.62: by[n + 1].append_array(one) # only the big ones show from afar
		for n in 6: t.rocks.append(_tree_set(_rock_mesh[n], by[n]))
	for n in 3:
		var stones := t.wood.get_child(2 + n) as MultiMeshInstance3D
		stones.visible = stony
		if stony: stones.multimesh = t.rocks[n * 2 + far]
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
	_show_grass(b)
	_queue.sort_custom(func(a: Array, c: Array) -> bool: return a[0] < c[0])
	pending = _queue.size() + _making.size()
	# strips this frame: few while flying, everything while the world is still empty
	var budget := 2 if pending <= 8 else (4 if pending <= 20 else (8 if pending <= 40 else PER_FRAME * STRIPS.size()))
	if skip.contains("strips"): budget = PER_FRAME * STRIPS.size() # the old way, to compare
	for q in _queue:
		if _making.size() * STRIPS.size() >= budget + STRIPS.size() - 1:
			break
		if _free_layers.is_empty():
			_evict()
			if _free_layers.is_empty():
				break
		var t: Tile = q[1]
		t.layer = _free_layers.pop_back()
		t.ready_frame = 1 << 60 # not before its last strip
		_making.append([t, _push(t), 0])
	var jobs: Array = []
	while budget > 0 and not _making.is_empty():
		var m: Array = _making[0]
		jobs.append([m[1], m[2]])
		m[2] += 1
		budget -= 1
		if m[2] == STRIPS.size():
			(m[0] as Tile).ready_frame = _frame_no + 1
			_making.pop_front()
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


# ---- holes where a tunnel comes out of a hill: only the tiles there pay for them
const BORES := 8
var _bore_mat: ShaderMaterial
var _bored: Array[MeshInstance3D] = []
var _holes := false

## `list`: pairs of points on the road in the world around you, nearest first. Cuts the ground away inside each stretch of tunnel.
func cut(list: Array) -> void:
	for n in _bored: if is_instance_valid(n): n.material_override = material
	_bored.clear()
	var grown: Array = [_grass_mat, _rock_material] + _plant_mat + _plant_far + _plant_thin + _odd_mats()
	if list.is_empty():
		if _holes: for m: ShaderMaterial in grown: m.set_shader_parameter(&"hole_count", 0)
		_holes = false
		return
	_holes = true
	if _bore_mat == null:
		var sh := Shader.new()
		sh.code = material.shader.code.replace("shader_type spatial;", "shader_type spatial;\n#define HOLES")
		_bore_mat = ShaderMaterial.new()
		_bore_mat.shader = sh
		for u: Dictionary in material.shader.get_shader_uniform_list(): _bore_mat.set_shader_parameter(u.name, material.get_shader_parameter(u.name))
	for k: StringName in [&"peak_at", &"peak_axes", &"peak_high"]: _bore_mat.set_shader_parameter(k, material.get_shader_parameter(k))
	var a := PackedVector3Array()
	var b := PackedVector3Array()
	for x: Array in list.slice(0, BORES):
		a.append(x[0])
		b.append(x[1])
	var many := a.size()
	a.resize(BORES)
	b.resize(BORES)
	for m: ShaderMaterial in grown + [_bore_mat]:
		m.set_shader_parameter(&"hole_count", many)
		m.set_shader_parameter(&"hole_a", a)
		m.set_shader_parameter(&"hole_b", b)
	for t in _shown:
		if t.node == null: continue
		var c := t.node.global_position
		for x: Array in list.slice(0, BORES):
			var m: Vector3 = (x[0] + x[1]) * 0.5
			if Vector2(m.x - c.x, m.z - c.z).length() < t.size * 0.75 + 90.0:
				t.node.material_override = _bore_mat
				_bored.append(t.node)
				break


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


# ---- grass: real blades, only right around you
const GRASS_REACH := 56.0
const GRASS_CUT := 5 # patches along the edge of a tile
var over_ground := 1e9 # how high the ship flies, set from outside
var grass_on := true
var grass_used := 0
var _grass_mesh: Array[ArrayMesh] = [] # thick close to you, thin further out
var _grass_mat := ShaderMaterial.new()
var _grass_nodes := {} # which piece of ground -> its grass
var _grass_free: Array[MeshInstance3D] = []


static var _blades: Array[ArrayMesh] = [] # the same on every world

func _build_grass() -> void:
	_grass_mat.shader = load("res://src/terrain/grass.gdshader")
	for k: StringName in [&"planet_radius", &"flora", &"dunes", &"snow_line", &"tex_albedo", &"tex_arm"]: _grass_mat.set_shader_parameter(k, material.get_shader_parameter(k))
	_grass_mat.set_shader_parameter(&"reach", GRASS_REACH)
	_grass_mat.set_shader_parameter(&"heights", _heights)
	_grass_mat.set_shader_parameter(&"normals", _normals)
	_grass_mat.set_shader_parameter(&"land_cover", _cover)
	_grass_mesh = _blades
	if not _blades.is_empty(): return
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for many: int in [5600, 1250]:
		var v := PackedVector3Array()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var idx := PackedInt32Array()
		var foot := Vector2.ZERO
		for i in many:
			if i % 4 == 0: foot = Vector2(rng.randf(), rng.randf()) # they grow in tufts
			var p := foot + Vector2(rng.randfn(), rng.randfn()) * 0.006
			var own := Vector2(rng.randf(), rng.randf())
			var turn := rng.randf()
			var from := v.size()
			for q: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 0.55), Vector2(1, 0.55), Vector2(0, 1)]:
				v.append(Vector3(p.x, q.y, p.y))
				uv.append(Vector2(q.x, turn))
				uv2.append(own)
			for k: int in [0, 1, 2, 2, 1, 3, 2, 3, 4]: idx.append(from + k)
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_TEX_UV2] = uv2
		a[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		_blades.append(m)


## Your ship and its exhaust, and the nearest town: [place, axes, radius, half its runway, a great city].
func blow(at: Vector3, way: Vector3, hard: float, town: Array) -> void:
	if _grass_mesh.is_empty(): return
	_grass_mat.set_shader_parameter(&"jet_at", at)
	_grass_mat.set_shader_parameter(&"jet_way", way)
	_grass_mat.set_shader_parameter(&"jet", hard)
	_grass_mat.set_shader_parameter(&"town", Vector3.ZERO if town.is_empty() else Vector3(town[2], town[3], 1.0 if town[4] else 0.0))
	if town.is_empty(): return
	_grass_mat.set_shader_parameter(&"town_at", town[0])
	_grass_mat.set_shader_parameter(&"town_axes", town[1])
	var more := Vector4(0, 0, 58, 58)
	_grass_mat.set_shader_parameter(&"town_one", town[5][0] + more)
	_grass_mat.set_shader_parameter(&"town_two", town[5][-1] + more)


func _show_grass(b: Basis) -> void:
	var used := 0
	var last := _grass_nodes
	_grass_nodes = {}
	if grass_on and over_ground < 85.0 and _cam.y > 0.0 and leafy > -1.45:
		for t in _shown:
			if t.level != max_level: continue
			var mid := frame.to_world(t.c[0], t.c[1], t.c[2])
			if Vector2(mid.x - _cam.x, mid.z - _cam.z).length() > GRASS_REACH + t.size * 0.75: continue
			var f: Array = FACES[t.face]
			var c: Vector3 = f[0] + f[1] * t.u + f[2] * t.v
			var du: Vector3 = f[1] * t.half
			var dv: Vector3 = f[2] * t.half
			var span := t.size / GRASS_CUT
			for i in GRASS_CUT:
				for j in GRASS_CUT:
					var u := (i + 0.5) / GRASS_CUT * 2.0 - 1.0
					var v := (j + 0.5) / GRASS_CUT * 2.0 - 1.0
					var p := mid + b * ((du * u + dv * v) * frame.radius / c.length())
					var far := Vector2(p.x - _cam.x, p.z - _cam.z).length() - span * 0.7
					if far > GRASS_REACH: continue
					p.y = _cam.y - over_ground
					var out := false
					for pl in _planes: if pl.distance_to(p) > span + 30.0: out = true
					if out: continue
					used += 1
					var thick := far < 17.0
					var key := t.layer * 128 + i * 16 + j * 2 + int(thick)
					var n: MeshInstance3D = last.get(key)
					if n:
						last.erase(key)
						_grass_nodes[key] = n
						n.transform = Transform3D(b, mid)
						continue
					if _grass_free.is_empty():
						n = MeshInstance3D.new()
						n.material_override = _grass_mat
						n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
						n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
						n.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
						add_child(n)
					else: n = _grass_free.pop_back()
					_grass_nodes[key] = n
					n.mesh = _grass_mesh[0 if thick else 1]
					n.visible = true
					n.transform = Transform3D(b, mid)
					n.set_instance_shader_parameter(&"tile_center", Vector4(c.x, c.y, c.z, t.layer))
					n.set_instance_shader_parameter(&"tile_du", Vector4(du.x, du.y, du.z, 0))
					n.set_instance_shader_parameter(&"tile_dv", Vector4(dv.x, dv.y, dv.z, 0))
					n.set_instance_shader_parameter(&"tile_wrap", Vector4(fposmod(t.c[0], PERIOD), fposmod(t.c[1], PERIOD), fposmod(t.c[2], PERIOD), 0.0))
					n.set_instance_shader_parameter(&"patch_at", Vector4(i / float(GRASS_CUT), j / float(GRASS_CUT), 1.0 / GRASS_CUT, 0.013 if thick else 0.030))
	grass_used = used
	for n: MeshInstance3D in last.values():
		n.visible = false
		_grass_free.append(n)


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
		t.rocks = []
		t.brush = null
		t.rock_list = PackedFloat32Array()
		t.trees_asked = false
		t.reef.clear()
		t.weeds = []
		t.weed_cells = {}
		t.tree_list = PackedFloat32Array()
		t.tree_cells = {}
	t.kids.clear()
	return false


## The sea floor as it is, from the one that the shape of the land would make. The same sum as in terrain_gen.glsl.
static func deep(h: float, k: float) -> float:
	if h >= -35.0: return h
	var x := -h - 35.0
	return -(35.0 + x + k * (x * x / (x + 25.0) + 160.0 * smoothstep(95.0, 175.0, x)))


## And back. Towns choose their places by this, so they are where they always were.
static func plain(h: float, k: float) -> float:
	if h >= -35.0 or k <= 0.0: return h
	var low := h
	var high := -35.0
	for i in 40:
		var mid := (low + high) * 0.5
		if deep(mid, k) < h: low = mid
		else: high = mid
	return (low + high) * 0.5


func _shape(texel: float) -> Array:
	return [frame.radius * 0.75, mountain_height, sea_bias, texel]


func _push(t: Tile, extra := -1.0) -> PackedByteArray:
	var f: Array = FACES[t.face]
	var o: Vector3 = f[0] + f[1] * (t.u - t.half) + f[2] * (t.v - t.half)
	var du: Vector3 = f[1] * (t.half * 2.0 / 128.0)
	var dv: Vector3 = f[2] * (t.half * 2.0 / 128.0)
	var a := PackedFloat32Array([o.x, o.y, o.z, frame.radius, du.x, du.y, du.z, t.layer, dv.x, dv.y, dv.z, seed_value])
	a.append_array(PackedFloat32Array(_shape(t.size / 128.0 if extra < 0.0 else extra))) # listing trees: are there strange ones?
	a.append_array(PackedFloat32Array([0, sea_deep, 0, 0, _peak.x, _peak.y, _peak.z, _peak.w]))
	return a.to_byte_array()


# ------------------------------------------------------------------ the volcano

var _peak := Vector4.ZERO

## Set before any ground is made.
func set_volcano(d: Vector3, high: float) -> void:
	_peak = Vector4(d.x, d.y, d.z, high)
	if material: material.set_shader_parameter(&"peak_high", high)


## Where it is now, in the world around you.
func place_volcano(at: Vector3, axes: Basis) -> void:
	if material: material.set_shader_parameter(&"peak_at", at)
	if material: material.set_shader_parameter(&"peak_axes", axes)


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


## A canyon along these points: each is [direction, height of its floor], 96 at most. Set before any ground is made.
func set_gorge(list: Array) -> void:
	if material == null: return
	var a := PackedFloat32Array()
	a.resize(98 * 4)
	var mid := Vector3.ZERO
	for x: Array in list: mid += x[0]
	mid = mid.normalized()
	var reach := 0.0
	for i in mini(list.size(), 96):
		var d: Vector3 = list[i][0]
		reach = maxf(reach, d.distance_to(mid) * frame.radius)
		a[8 + i * 4] = d.x; a[9 + i * 4] = d.y; a[10 + i * 4] = d.z; a[11 + i * 4] = list[i][1]
	a[0] = mid.x; a[1] = mid.y; a[2] = mid.z; a[3] = reach + 2400.0
	a[4] = mini(list.size(), 96)
	var b := a.to_byte_array()
	RenderingServer.call_on_render_thread(func() -> void: _rd.buffer_update(_pads, PADS * 32, b.size(), b))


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
	fmt.format = RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM
	_c_tex = _rd.texture_create(fmt, RDTextureView.new())
	var none := PackedByteArray()
	none.resize(PADS * 32 + 98 * 16)
	_pads = _rd.storage_buffer_create(none.size(), none)
	for v in [&"height", &"normal", &"trees"]:
		_sets[v] = _rd.uniform_set_create([_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 0, _h_tex), _u(RenderingDevice.UNIFORM_TYPE_IMAGE, 1, _n_tex)] + ([_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, _pads)] if v != &"trees" else []) + ([_u(RenderingDevice.UNIFORM_TYPE_IMAGE, 3, _c_tex)] if v == &"normal" else []), _shader[v], 0)
	_probe_in = _rd.storage_buffer_create(PROBES * 16)
	_probe_out = _rd.storage_buffer_create(PROBES * 4)
	_sets[&"probe"] = _rd.uniform_set_create([_u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 0, _probe_in), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 1, _probe_out), _u(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 2, _pads)], _shader[&"probe"], 0)
	_publish.call_deferred()


func _publish() -> void:
	_heights.texture_rd_rid = _h_tex
	_normals.texture_rd_rid = _n_tex
	_cover.texture_rd_rid = _c_tex
	material.set_shader_parameter(&"land_cover", _cover)
	material.set_shader_parameter(&"heights", _heights)
	material.set_shader_parameter(&"normals", _normals)
	for m in _plant_mat + _plant_far + _plant_thin + _odd_mats(): m.set_shader_parameter(&"heights", _heights)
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
		var work := jobs if v == &"height" else jobs.filter(func(j: Array) -> bool: return j[1] == STRIPS.size() - 1)
		if work.is_empty(): continue
		var l := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(l, _pipe[v])
		_rd.compute_list_bind_uniform_set(l, _sets[v], 0)
		for j: Array in work:
			var data: PackedByteArray = j[0].duplicate()
			var strip: Array = STRIPS[j[1]] if v == &"height" else [0, 17]
			data.encode_float(64, strip[0] * 8.0)
			_rd.compute_list_set_push_constant(l, data, data.size())
			_rd.compute_list_dispatch(l, 17, strip[1], 1)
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


var trees_ms := 0.0 # how long the last list took, for hitch=1
func _got_trees(t: Tile, data: PackedByteArray) -> void:
	if t.layer < 0:
		return
	var t0 := Time.get_ticks_usec()
	var count := mini(data.decode_u32(0), TREE_TRIES)
	var all := data.slice(64, 64 + count * 64).to_float32_array()
	t.rock_list = PackedFloat32Array()
	t.tree_cells = {}
	var land := PackedFloat32Array()
	var kinds: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
	t.weeds = []
	t.weed_cells = {}
	var first := true
	for i in count:
		var one := all.slice(i * 16, i * 16 + 16)
		var h := one[7]
		one[7] = 0.0
		if one[14] < 0.0:
			one[14] = -one[14]
			var k := int(one[15] * 3.999)
			kinds[k].append_array(one)
			t.weeds.append([one[12], one[13], one[14], one[15], h, k])
			continue
		t.low = h if first else minf(t.low, h)
		t.high = h if first else maxf(t.high, h)
		first = false
		if one[15] >= 2.0 and one[15] < 4.0:
			one[15] -= 2.0
			t.rock_list.append_array(one)
		else:
			land.append_array(one)
	t.tree_list = land
	t.rocks = []
	t.brush = null
	# leafy trees and pines grow in patches that run into each other
	var standing := PackedFloat32Array()
	var kin: Array[Grove] = [Grove.new(), Grove.new()]
	for k in strange: kin.append(Grove.new())
	var face: Array = FACES[t.face]
	for i in range(0, land.size(), 16):
		var q: Vector3 = (face[0] + face[1] * (t.u + (land[i + 12] * 2.0 - 1.0) * t.half) + face[2] * (t.v + (land[i + 13] * 2.0 - 1.0) * t.half)).normalized() * frame.radius
		var blend := sin(q.x / 210.0) * sin(q.z / 170.0) + sin(q.y / 130.0 + q.x / 330.0) * 0.6 + (fposmod(land[i + 15] * 53.3, 1.0) - 0.5) * 1.1
		var one := land.slice(i, i + 16)
		if one[15] >= 4.0:
			one[15] -= 4.0
			kin[2 + _odd_at(q, one[15])].list.append_array(one)
			continue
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
	trees_ms = (Time.get_ticks_usec() - t0) / 1000.0
	if trees_ms > 3.0 and OS.get_cmdline_user_args().has("hitch=1"): print("list of trees took %.1f ms" % trees_ms)


func _rt_probe(data: PackedByteArray) -> void:
	if _pipe.size() < 4:
		_probe_busy = false
		return
	_rd.buffer_update(_probe_in, 0, data.size(), data)
	var pc := PackedFloat32Array([0, 0, 0, frame.radius, 0, 0, 0, 0, 0, 0, 0, seed_value])
	pc.append_array(PackedFloat32Array(_shape(_finest_texel()) + [0, sea_deep, 0, 0, _peak.x, _peak.y, _peak.z, _peak.w]))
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
	answers += 1
	_probe_busy = false


func _exit_tree() -> void:
	for k: StringName in [&"heights", &"normals", &"land_cover"]: _grass_mat.set_shader_parameter(k, null)
	material.set_shader_parameter(&"heights", null)
	material.set_shader_parameter(&"normals", null)
	material.set_shader_parameter(&"land_cover", null)
	if _bore_mat: for k: StringName in [&"heights", &"normals", &"land_cover"]: _bore_mat.set_shader_parameter(k, null)
	for m in _plant_mat + _plant_far + _plant_thin + _odd_mats(): m.set_shader_parameter(&"heights", null)
	_rock_material.set_shader_parameter(&"heights", null)
	for rm in _reef_mat:
		rm.set_shader_parameter(&"heights", null)
	var rd := _rd # this node may be gone when the graphics side gets to it, so it must not be asked
	var sets := _sets
	var kept := [_h_tex, _n_tex, _c_tex, _probe_in, _probe_out, _pads]
	var shaders := _shader
	RenderingServer.call_on_render_thread(func() -> void:
		for v in sets: rd.free_rid(sets[v])
		for r: RID in kept:
			if r.is_valid(): rd.free_rid(r)
		for v in shaders: rd.free_rid(shaders[v]))
