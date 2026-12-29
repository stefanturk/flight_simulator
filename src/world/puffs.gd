class_name Puffs
extends RefCounted
## Clouds under things that float.

static var _mat: ShaderMaterial
static var _card: ArrayMesh


## A ring and a heap of clouds under something: how wide it is, where its underside starts, how deep it goes.
static func under(host: Node3D, wide: float, top: float, deep: float, many: int, size: float, seed_: int) -> void:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://src/world/puff.gdshader")
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, -1, 0), Vector3(1, -1, 0), Vector3(1, 1, 0), Vector3(-1, 1, 0)])
		a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK])
		a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
		_card = ArrayMesh.new()
		_card.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _card
	mm.instance_count = many
	for i in many:
		var t := rng.randf() # 0 at the rim, 1 at the tip
		var a := i * 2.39996 + rng.randf_range(-0.3, 0.3)
		var r := wide * (1.0 - t * 0.85) * rng.randf_range(0.75, 1.12)
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size * rng.randf_range(0.6, 1.35)), Vector3(cos(a) * r, top - deep * t * rng.randf_range(0.8, 1.15) - size * 0.25, sin(a) * r)))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1, 0, -1) * (wide + size) * 1.3 + Vector3(0, top - deep * 1.3 - size, 0), Vector3((wide + size) * 2.6, deep * 1.3 + size * 2.0, (wide + size) * 2.6))
	host.add_child(mi)
