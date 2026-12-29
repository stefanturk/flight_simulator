extends SceneTree
## Strange plants: every world has its own, they are solid or burst, and coral breaks when you hit it. Without graphics.

var bad := 0

func ok(good: bool, what: String) -> void:
	print("ok    " if good else "FAIL  ", what)
	bad += int(not good)


func _init() -> void:
	var seen := {}
	for i in range(1, 29): seen[str(Strange.pair(i))] = true
	ok(seen.size() == 28 and Strange.pair(0).is_empty(), "%d worlds, %d different pairs, none at home" % [28, seen.size()])
	var most := 0
	var most_far := 0
	for k: String in Strange.KINDS:
		for low: bool in [false, true]:
			var m := Strange._shape(k, 77, 1.0, low)
			var box := m.get_aabb()
			var tris := (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			if low: most_far = maxi(most_far, tris)
			else: most = maxi(most, tris)
			var wide := maxf(maxf(box.end.x, -box.position.x), maxf(box.end.z, -box.position.z))
			ok(absf(box.end.y - 1.0) < 0.03 and box.position.y > -0.08 and wide < 0.75 and wide > 0.05, "%s%s: %.2f tall, %.2f to the side, %d triangles" % [k, " far" if low else "", box.end.y, wide, tris])
	ok(most < 4000 and most_far < 420, "at most %d triangles close by, %d far off" % [most, most_far])
	var t := PlanetTerrain.new()
	t.frame = PlanetFrame.new()
	var up := t.frame.up_dir()
	var tile := PlanetTerrain.Tile.new()
	for f in 6: if up.dot(PlanetTerrain.FACES[f][0]) > 0.6: tile.face = f
	var face: Array = PlanetTerrain.FACES[tile.face]
	var along: float = up.dot(face[0])
	tile.u = up.dot(face[1]) / along
	tile.v = up.dot(face[2]) / along
	tile.half = 0.003
	tile.size = 600.0
	t._wood_shown = [tile]
	t._reef_shown = [tile]
	for k: String in Strange.KINDS:
		var s := Strange.new()
		s.kind = k
		t.strange = [s]
		var tall: float = Strange.SIZE[k][1]
		var set_up := func(off: float) -> void:
			tile.groves = [PlanetTerrain.Grove.new(), PlanetTerrain.Grove.new(), PlanetTerrain.Grove.new()]
			tile.groves[2].list = PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0.5 + off / 600.0, 0.5, 1.0, 0.4])
		set_up.call(1.0)
		var hit := t.hit_strange(Basis.IDENTITY, 100.0 + tall * (0.75 if k in Strange.SOFT else 0.2), 100.0, Vector3.UP)
		if k in Strange.SOFT:
			ok(hit.get("what", "") == "burst" and tile.groves[2].list.is_empty(), "%s bursts and is gone" % k)
			set_up.call(1.0)
			ok(t.hit_strange(Basis.IDENTITY, 100.0 + tall * 0.2, 100.0, Vector3.UP).is_empty(), "you can fly under its bag")
		else:
			ok(hit.get("what", "") == "stem", "%s is solid" % k)
		set_up.call(1.0)
		ok(t.hit_strange(Basis.IDENTITY, 100.0 + tall + 4.0, 100.0, Vector3.UP).is_empty(), "and you can fly over it")
		set_up.call(tall * 0.7)
		ok(t.hit_strange(Basis.IDENTITY, 100.0 + tall * 0.7, 100.0, Vector3.UP).is_empty(), "and past it")
	# the sea floor, 60 m down
	for k in 4:
		tile.weeds = [[0.501, 0.5, 1.0, 0.1, -60.0, k]]
		tile.weed_cells = {}
		var big := PlanetTerrain.weed_size(tile.weeds[0])
		ok(t.hit_reef(-60.0 + big + 3.0).is_empty(), "growth %d, %.0f m: you can pass over it" % [k, big])
		var hit := t.hit_reef(-60.0 + big * 0.5)
		ok(hit.size() == 2 and hit[0] == k, "but not through it")
		ok(tile.weeds.is_empty() == (k > 0), "kelp stays" if k == 0 else "coral breaks")
	ok(PlanetTerrain.weed_size([0, 0, 1.0, 0, -8.0, 0]) < 6.0, "nothing reaches the surface")
	t.strange = []
	t.free()
	print("FAIL" if bad else "PASS")
	quit()
