class_name Greens
extends RefCounted
## Trees that grow on roofs and ledges. They stand wherever a building has a level place, and go when it falls.

static var _spots := {} # mesh -> level places on it


## Level places high up on a building's mesh, about evenly spread.
static func ledges(m: Mesh) -> PackedVector3Array:
	if _spots.has(m): return _spots[m]
	var out := PackedVector3Array()
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var tris := []
	var total := 0.0
	for i in range(0, v.size(), 3):
		var n := (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
		var area := n.length() * 0.5
		if area < 0.6 or n.y / (area * 2.0) < 0.75 or v[i].y < 6.0: continue
		total += area
		tris.append([total, v[i], v[i + 1], v[i + 2]])
	var rng := RandomNumberGenerator.new()
	rng.seed = v.size()
	if total > 4.0:
		for k in 48:
			var want := total * (k + rng.randf()) / 48.0
			for t: Array in tris:
				if float(t[0]) < want: continue
				var p := rng.randf()
				var q := rng.randf()
				if p + q > 1.0:
					p = 1.0 - p
					q = 1.0 - q
				out.append((t[1] as Vector3).lerp(t[1] as Vector3, 0.0) + ((t[2] as Vector3) - (t[1] as Vector3)) * p + ((t[3] as Vector3) - (t[1] as Vector3)) * q)
				break
	_spots[m] = out
	return out


static func plant(s: Campaign.Site, rng: RandomNumberGenerator, tall: float) -> void:
	var all := []
	for i in s.solids.size():
		var o: Array = s.solids[i]
		if o[6] == null or float(o[3]) < 9.0: continue
		var on := ledges((o[6] as MultiMesh).mesh)
		if on.is_empty(): continue
		var many := clampi(int(float(o[2]) * 0.42), 2, 22)
		s.greens[i] = [all.size(), many]
		var from := rng.randi() % on.size()
		for k in many:
			var p: Vector3 = on[(from + k * 7) % on.size()]
			all.append(Transform3D(Basis.from_scale(Vector3.ONE * tall * rng.randf_range(0.55, 1.3)), (o[8] as Transform3D) * p - Vector3(0, 0.3, 0)))
	if all.is_empty(): return
	var star := Galaxy.now()
	var kinds := [9.0, 9.0, 5.0] if star.kind in ["amber", "ember"] else [5.0, 6.0, 7.0, 8.0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = PlanetTerrain._make_cards(1)
	mm.instance_count = all.size()
	for i in all.size():
		mm.set_instance_transform(i, all[i])
		mm.set_instance_custom_data(i, Color(kinds[rng.randi() % kinds.size()], 0, 0.5, rng.randf()))
	s.green = mm
	s.green_at = all
	var r := Layout.bound(s) + 60.0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = PlanetTerrain.plant_material("#define CROWN\n#define TOWN", 1, star.soft_flora())
	mi.custom_aabb = AABB(Vector3(-r, -80, -r), Vector3(r * 2.0, 900, r * 2.0))
	s.node.add_child(mi)


## A building fell, or stands again.
static func show(s: Campaign.Site, i: int, on: bool) -> void:
	if not s.greens.has(i): return
	var x: Array = s.greens[i]
	for k in range(x[0], int(x[0]) + int(x[1])): s.green.set_instance_transform(k, s.green_at[k] if on else Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), (s.green_at[k] as Transform3D).origin))
