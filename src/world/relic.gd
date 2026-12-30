class_name Relic
extends RefCounted
## What the builders left behind: ribbed black hulls with light still running along them, and rings that hum.

const METAL := Color(0.10, 0.108, 0.12)


static func metal(glow: Color, cell := 12.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/world/relic.gdshader")
	m.set_shader_parameter(&"paint", METAL)
	m.set_shader_parameter(&"glow", glow)
	m.set_shader_parameter(&"cell", cell)
	return m


## A dead ship along z, bow at -long/2, as ribs round a spine. torn: a stretch in the middle is open.
static func hull(long: float, wide: float, glow: Color, torn := true, seed_ := 1) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var n := Node3D.new()
	var ribs := 22
	var skin := metal(glow, long / 34.0)
	for i in ribs:
		var v := (i + 0.5) / ribs
		var r := wide * pow(sin(PI * pow(v, 0.72)), 0.75) + wide * 0.06
		var gap := torn and v > 0.42 and v < 0.66
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var from := 0.0
		while from < TAU - 0.05:
			var w := rng.randf_range(0.5, 1.1)
			if not (gap and rng.randf() < 0.55) and rng.randf() > 0.05: Ancient.block(st, r * 0.80, r * rng.randf_range(0.97, 1.05), long / ribs * (0.30 if gap else 0.47), from, minf(from + w, TAU) - 0.015, rng.randf(), 5)
			from += w
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		m.material_override = skin
		m.position = Vector3(0, sin(v * PI) * wide * 0.25, (v - 0.5) * long)
		m.scale = Vector3(1.0, 0.62, 1.0)
		m.set_instance_shader_parameter(&"lit", 1.6 if not gap else 0.5)
		n.add_child(m)
	var fins := SurfaceTool.new()
	fins.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3: # long curved blades, sweeping back from the bow
		var turn := Basis(Vector3.BACK, TAU * k / 3.0 + PI / 6.0)
		for q in 16:
			var a := q / 16.0
			var b := (q + 1) / 16.0
			var at := func(t: float) -> Vector3: return turn * Vector3(0, wide * (0.75 + 1.1 * sin(t * PI * 0.62)), 0) * Vector3(1, 0.8, 1) + Vector3(0, 0, (t * 0.95 - 0.45) * long)
			Outposts._strut(fins, at.call(a), at.call(b), wide * 0.07 * (1.0 - a * 0.75))
	fins.generate_normals()
	var f := MeshInstance3D.new()
	f.mesh = fins.commit()
	f.material_override = skin
	n.add_child(f)
	var heart := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = wide * 0.22
	ball.height = wide * 0.44
	heart.mesh = ball
	var hot := StandardMaterial3D.new()
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hot.albedo_color = glow * 3.0
	heart.material_override = hot
	heart.position.z = long * 0.04
	n.add_child(heart)
	return n


## A ring of old metal round the z axis.
static func ring(r: float, thick: float, glow: Color, seed_ := 1) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var n := Node3D.new()
	var m := MeshInstance3D.new()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 14:
		var a := TAU * i / 14.0
		Ancient.block(st, r - thick, r + thick * rng.randf_range(0.85, 1.05), thick * 0.7, a + 0.012, a + TAU / 14.0 - 0.012, rng.randf(), 6)
	m.mesh = st.commit()
	m.material_override = metal(glow, thick * 0.6)
	m.set_instance_shader_parameter(&"lit", 2.0)
	n.add_child(m)
	return n
