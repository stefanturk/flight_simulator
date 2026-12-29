class_name SpaceLift
extends Node3D
## A cable from the edge of a city up out of the air, with cabins climbing it, and a ring at the top.
## You can see it from half a world away. Fly through the ring for a reward.

const HIGH := 26000.0
const RING := 210.0
const PAY := 120

var player: Player
var site: Campaign.Site
var at: Array # planet space, on the ground
var axes := Basis.IDENTITY
var reached := false
var _cabins: Array[MeshInstance3D] = []
var _top := Node3D.new()
var _wheel := Node3D.new()
var _mats: Array[ShaderMaterial] = []
var _t := 0.0
var _was := Vector3.ZERO


func setup(p: Player, s: Campaign.Site) -> void:
	player = p
	site = s
	var ax := p.campaign._axes(s)
	var flank := -signf(s.lobes[1].x) if s.lobes.size() > 1 else 1.0
	at = Unit.spot(p.frame, s.dir, flank * (Layout.reach(s, flank, -420.0) + 280.0), -420.0, s.height)
	var up := Vector3(at[0], at[1], at[2]).normalized()
	axes = Basis(ax.z.cross(up).normalized() * -1.0, up, ax.z)
	axes = Basis(up.cross(ax.z).normalized(), up, up.cross(ax.z).normalized().cross(up))
	reached = Galaxy.taken.get(Galaxy.here, {}).has("Lift")
	var trim := p.campaign.accent
	var cable := ShaderMaterial.new()
	cable.shader = load("res://src/world/cable.gdshader")
	cable.set_shader_parameter(&"trim", trim)
	_mats.append(cable)
	var st := SurfaceTool.new() # four lines and a core, 26 km long
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 60
	for x: Array in [[Vector3.ZERO, 2.6], [Vector3(9, 0, 9), 0.7], [Vector3(-9, 0, 9), 0.7], [Vector3(9, 0, -9), 0.7], [Vector3(-9, 0, -9), 0.7]]:
		for j in rows:
			for i in 6:
				for q: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(1, 0), Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var a := TAU * (i + q.x) / 6.0
					var v := (j + q.y) / float(rows)
					var o := Vector3(cos(a), 0, sin(a))
					st.set_normal(o)
					st.set_uv(Vector2(x[1], v * v * HIGH))
					st.add_vertex((x[0] as Vector3) + o * float(x[1]) + Vector3(0, v * v * HIGH, 0))
	var line := MeshInstance3D.new()
	line.mesh = st.commit()
	line.material_override = cable
	line.custom_aabb = AABB(Vector3(-400, 0, -400), Vector3(800, HIGH, 800))
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line)
	# the station on the ground
	var b := p.campaign.builder
	var g := Builder.Shape.new()
	var stone := Builder.ink(Builder.CONCRETE, 0, 0.0, 0.5)
	b.walls(g, b.ngon(24, 58.0), -30.0, 9.0, stone)
	b.lid(g, b.ngon(24, 58.0), 9.0, Builder.ink(Builder.PAVING))
	for i in 3:
		b.walls(g, b.ngon(24, 40.0 - i * 9.0), 9.0 + i * 13.0, 22.0 + i * 13.0, Builder.ink(Builder.METAL, Builder.CURTAIN))
		b.slab(g, b.ngon(24, 41.5 - i * 9.0), 21.4 + i * 13.0, 22.4 + i * 13.0, stone, true)
		b.walls(g, b.ngon(24, 41.6 - i * 9.0), 21.7 + i * 13.0, 22.0 + i * 13.0, Builder.ink(Builder.METAL, 0, 1.0))
	for i in 8:
		var a := TAU * i / 8.0
		var c := Vector2(cos(a), sin(a))
		var n := 9
		for j in n: # arms that reach up to hold the cable
			var t0 := j / float(n)
			var t1 := (j + 1) / float(n)
			var r0 := 52.0 * pow(1.0 - t0, 1.8) + 5.0
			var r1 := 52.0 * pow(1.0 - t1, 1.8) + 5.0
			for e: Array in [[1.0, 0.0], [-1.0, 0.0], [0.0, 1.0], [0.0, -1.0]]:
				var side := Vector2(-c.y, c.x)
				var pt := func(r: float, h: float, u: float) -> Vector3:
					var q := c * (r + float(e[1]) * 1.8 + (u if e[0] != 0.0 else 0.0)) + side * (float(e[0]) * 1.6 + (u if e[0] == 0.0 else 0.0))
					return Vector3(q.x, 9.0 + h * 150.0, q.y)
				var o := c * float(e[1]) + side * float(e[0])
				p.skyway._face(g, pt.call(r0, t0, -1.7), pt.call(r0, t0, 1.7), pt.call(r1, t1, 1.7), pt.call(r1, t1, -1.7), Vector3(o.x, 0, o.y), Builder.ink(Builder.METAL), Vector2.ZERO, Vector2(3.4, 17.0))
	var base := MeshInstance3D.new()
	base.mesh = g.done(b.material)
	add_child(base)
	for i in 7:
		var cab := MeshInstance3D.new()
		cab.mesh = _cabin(b)
		add_child(cab)
		_cabins.append(cab)
	_make_top(b, trim)


func _cabin(b: Builder) -> ArrayMesh:
	var g := Builder.Shape.new()
	b.slab(g, b.ngon(12, 9.0), 0.0, 1.2, Builder.ink(Builder.METAL), true)
	b.walls(g, b.ngon(12, 8.6), 1.2, 1.2 + Builder.FLOOR * 3.0, Builder.ink(Builder.METAL, Builder.CURTAIN, 0.0, 0.5))
	b.slab(g, b.ngon(12, 9.0), 11.4, 12.8, Builder.ink(Builder.METAL), true)
	b.walls(g, b.ngon(12, 9.05), 11.8, 12.3, Builder.ink(Builder.METAL, 0, 1.0))
	b.walls(g, b.ngon(12, 9.05), 0.3, 0.8, Builder.ink(Builder.METAL, 0, 1.0))
	return g.done(b.material)


func _make_top(b: Builder, trim: Color) -> void:
	add_child(_top)
	_top.position.y = HIGH
	_top.add_child(_wheel)
	var plate := ShaderMaterial.new()
	plate.shader = load("res://src/world/cable.gdshader")
	plate.set_shader_parameter(&"trim", trim)
	plate.set_shader_parameter(&"plates", 1.0)
	_mats.append(plate)
	for x: Array in [[RING, 26.0], [RING * 0.45, 12.0]]:
		var t := TorusMesh.new()
		t.inner_radius = x[0]
		t.outer_radius = x[0] + x[1]
		t.rings = 96
		t.ring_segments = 14
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = plate
		mi.position.y = 0.0 if x[0] == RING else -150.0
		_wheel.add_child(mi)
	var spoke := CylinderMesh.new() # from the big ring down to the small one
	spoke.top_radius = 4.0
	spoke.bottom_radius = 4.0
	for i in 6:
		var a := TAU * i / 6.0
		var p := Vector3(cos(a) * (RING + 13.0), 0, sin(a) * (RING + 13.0))
		var q := Vector3(cos(a) * (RING * 0.45 + 6.0), -150, sin(a) * (RING * 0.45 + 6.0))
		var mi := MeshInstance3D.new()
		mi.mesh = spoke
		mi.material_override = plate
		mi.transform = Transform3D(Basis(Quaternion(Vector3.UP, (p - q).normalized())).scaled_local(Vector3(1, p.distance_to(q) * 0.5, 1)), (p + q) * 0.5)
		_wheel.add_child(mi)
	var sail := BoxMesh.new() # sun panels
	sail.size = Vector3(260, 2, 80)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.02, 0.03, 0.09)
	dark.metallic = 0.8
	dark.roughness = 0.18
	for i in 4:
		var mi := MeshInstance3D.new()
		mi.mesh = sail
		mi.material_override = dark
		mi.rotation.y = TAU * i / 4.0
		mi.position = Basis(Vector3.UP, TAU * i / 4.0) * Vector3(RING + 190.0, 0, 0)
		_wheel.add_child(mi)


func update(dt: float, p: Player) -> void:
	_t += dt
	var w := p.frame.to_world(at[0], at[1], at[2])
	transform = Transform3D(p.frame.basis() * axes, w)
	visible = Vector2(w.x, w.z).length() < 90000.0
	if not visible: return
	var night := smoothstep(0.16, -0.06, p.sun_height)
	for m in _mats: m.set_shader_parameter(&"night", night)
	for i in _cabins.size():
		var k := fposmod(_t * 0.0105 + i / float(_cabins.size()), 1.0)
		k = 1.0 - absf(k * 2.0 - 1.0) # up, then down
		_cabins[i].position = Vector3(0, 55.0 + k * k * (3.0 - 2.0 * k) * (HIGH - 330.0), 0)
	_wheel.rotation.y = _t * 0.05
	var l := transform.affine_inverse() * p.war.me()
	var f := p.flight
	if f.mode in [Flight.Mode.FLY, Flight.Mode.LANDED]:
		var r := Vector2(l.x, l.z).length()
		if l.y > -5.0 and l.y < HIGH - 160.0 and r < (5.0 if l.y > 170.0 else lerpf(57.0, 9.0, pow(clampf(l.y / 160.0, 0.0, 1.0), 0.45))) and f.vel.length() > 14.0: f.wreck("Hit the space lift")
		if r < RING and _was.y * (l.y - HIGH) <= 0.0 and _was != Vector3.ZERO and absf(_was.y) < 900.0 and not reached:
			reached = true
			Galaxy.taken.get_or_add(Galaxy.here, {})["Lift"] = "friend"
			p.campaign.say("The top of the space lift.  Not many people come this way", 9.0)
			p.earn(PAY, "Top of the world")
			p.sound.chime(9)
	_was = Vector3(l.x, l.y - HIGH, l.z)
