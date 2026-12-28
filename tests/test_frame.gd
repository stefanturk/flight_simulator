extends SceneTree
## Run: godot --headless --path . -s tests/test_frame.gd
func _init() -> void:
	var fails := 0
	for r: float in [10000.0, 40000.0, 100000.0]:
		var f := PlanetFrame.new()
		f.radius = r
		var n := 20000
		var lap := TAU * r
		for i in n:
			f.advance(lap / n * 0.6, lap / n * 0.8, 0.0)
		# every axis component, in 64-bit: the diagonal alone hides small rotations
		var sq := 0.0
		for i in 3:
			sq += (f.ex[i] - float(i == 0)) ** 2 + (f.ey[i] - float(i == 1)) ** 2 + (f.ez[i] - float(i == 2)) ** 2
		var err: float = sqrt(sq) * r
		var dist := sqrt(f.travel_x ** 2 + f.travel_z ** 2)
		print("R=%d lap error %.6f m, travelled %.1f of %.1f m" % [r, err, dist, lap])
		if err > 0.01 or absf(dist - lap) > 0.01: fails += 1
		# a point ahead must come closer and pass underneath
		f = PlanetFrame.new(); f.radius = r
		var a := 1000.0 / r
		f.advance(1000.0, 0.0, 0.0)
		var p := f.to_world(sin(a) * r, cos(a) * r, 0.0)
		if p.length() > 0.01: fails += 1; print("FAIL point under frame: ", p)
	print("PASS" if fails == 0 else "FAIL")
	quit(fails)
