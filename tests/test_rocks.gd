extends SceneTree
## Boulders are solid, small stones are not, and you can fly over them.

func _init() -> void:
	var bad := 0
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
	var stone := func(z: float) -> void:
		tile.rock_list = PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0.503, 0.5, z, 0.4])
		tile.tree_cells = {}
	t._wood_shown = [tile]
	for c: Array in [[1.0, 3.0, true], [1.0, 12.0, false], [0.3, 1.0, false]]:
		stone.call(c[0])
		var hit := t.hit_tree(Basis.IDENTITY, 100.0 + c[1], 100.0, Vector3.UP)
		var ok: bool = hit.is_empty() != c[2]
		print("ok    " if ok else "FAIL  ", "stone %.1f, %.0f m up: %s" % [c[0], c[1], hit])
		bad += int(not ok)
	print("FAIL" if bad else "PASS")
	t.free()
	quit()
