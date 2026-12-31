extends Act
## Something black is broadcasting from the hills near Home. Three drones guard it.

var spot: Array
var mast: Unit
var tower: Node3D
var lamp: MeshInstance3D
var light: MeshInstance3D
var _began := 0.0


func begin() -> void:
	var town := campaign.sites[0]
	var m := await meadow(town.dir, 5200.0, 8000.0)
	spot = Unit.spot(frame, m[0], 0.0, 0.0, float(m[1]))
	tower = Node3D.new()
	add_child(tower)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var a := TAU * i / 3.0
		var foot := Vector3(cos(a) * 9.0, -1.0, sin(a) * 9.0)
		Outposts._strut(st, foot, Vector3(cos(a) * 1.2, 34.0, sin(a) * 1.2), 0.55)
		for k in 4:
			var b := a + TAU / 3.0
			var t0 := k / 4.0
			var t1 := (k + 1) / 4.0
			var p0 := foot.lerp(Vector3(cos(a) * 1.2, 34.0, sin(a) * 1.2), t0)
			var p1 := Vector3(cos(b) * 9.0, -1.0, sin(b) * 9.0).lerp(Vector3(cos(b) * 1.2, 34.0, sin(b) * 1.2), t1)
			Outposts._strut(st, p0, p1, 0.22)
	Outposts._tube(st, 1.6, 0.25, 34.0, 58.0)
	Outposts._tube(st, 5.5, 5.5, 26.0, 27.2)
	for i in 5: Outposts._box(st, Vector3(3.6, 5.0, 0.5), Vector3(cos(TAU * i / 5.0) * 5.2, 27.5, sin(TAU * i / 5.0) * 5.2), Basis(Vector3.UP, -TAU * i / 5.0 + PI / 2.0))
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	Heist._paint()
	n.material_override = Heist._dark
	tower.add_child(n)
	lamp = MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 1.5
	ball.height = 3.0
	lamp.mesh = ball
	var red := StandardMaterial3D.new()
	red.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	red.albedo_color = Color(6.0, 0.3, 0.12)
	lamp.material_override = red
	lamp.position.y = 59.0
	tower.add_child(lamp)
	light = beacon()
	light.visible = false


func _wake() -> void:
	go(1)
	var top := Unit.spot(frame, spot, 0.0, 0.0, 0.0)
	var h := Vector3(spot[0], spot[1], spot[2]).length() - frame.radius
	mast = add("mast", Unit.spot(frame, spot, 0.0, 0.0, h + 24.0), Vector3.FORWARD)
	for i in 3:
		var u := add("fighter", Unit.spot(frame, top, sin(i * 2.1) * 700.0, cos(i * 2.1) * 700.0, h + 380.0 + i * 50.0), Vector3.FORWARD)
		u.level = 1
	campaign.say("Three black drones.  Shoot them down, and the antenna", 7.0)


func marks() -> Array:
	if stage == 2: return [[world(spot) + Vector3(0, 20, 0), "Fly low over the wreck"]]
	return [[world(spot) + Vector3(0, 40, 0), "The signal"]] if stage == 0 or up(mast) else []


func line() -> String:
	return super() + ["      Fly to the gold beam:  The signal     %.1f km" % (away(spot) / 1000.0), "      %d left" % left(), "      Fly low over what is left of it"][stage]


func update(_dt: float) -> String:
	rewound()
	stand(tower, spot)
	tower.visible = away(spot) < 14000.0 and (stage == 0 or up(mast))
	lamp.visible = fmod(war.clock, 1.1) < 0.55
	light.visible = stage != 1
	stand(light, spot, 210.0)
	match stage:
		0: if away(spot) < 4200.0 and story.idle() or away(spot) < 1500.0 and player.flight.mode != Flight.Mode.WRECKED: _wake()
		1: if left() == 0:
			go(2)
			story.say([["tam", "Good shooting. Now fly low over what is left. I want to see who built it."]])
		2:
			var d := world(spot) - war.me()
			if Vector2(d.x, d.z).length() < 140.0 and absf(d.y) < 150.0 and player.flight.mode != Flight.Mode.WRECKED: return "done"
	return ""
