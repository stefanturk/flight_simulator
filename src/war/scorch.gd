class_name Scorch
extends Node3D
## Burnt ground where something blew up. It stays where it is while you fly on, glows for a few seconds, and is gone
## again when you go back in time to before the blast.

const MANY := 48
var _marks: Array = [] # [decal, place on the planet, when, seconds it glows]
var _spare: Array[Decal] = []
static var _black: ImageTexture
static var _glow: ImageTexture


static func _paint() -> void:
	var n := FastNoiseLite.new()
	n.seed = 12
	n.frequency = 0.035
	n.fractal_octaves = 4
	var a := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var b := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	for y in 128: for x in 128:
		var p := Vector2(x - 63.5, y - 63.5) / 63.5
		var r := p.length()
		var rays := n.get_noise_2d(cos(p.angle()) * 60.0, sin(p.angle()) * 60.0) # thrown outwards
		var rough := n.get_noise_2d(x * 1.6, y * 1.6)
		var k := smoothstep(0.95, 0.25, r + rays * 0.55 + rough * 0.18) * smoothstep(1.0, 0.86, r)
		var tone := 0.018 + 0.03 * clampf(rough + 0.5, 0.0, 1.0)
		a.set_pixel(x, y, Color(tone, tone * 0.92, tone * 0.85, k * 0.93))
		var hot := smoothstep(0.42, 0.05, r + rough * 0.5) * smoothstep(0.05, 0.4, n.get_noise_2d(x * 4.0, y * 4.0) + 0.25)
		b.set_pixel(x, y, Color(hot, hot * hot * 0.32, hot * hot * hot * 0.05, 1.0))
	a.generate_mipmaps()
	b.generate_mipmaps()
	_black = ImageTexture.create_from_image(a)
	_glow = ImageTexture.create_from_image(b)


func _ready() -> void:
	if _black == null: _paint()
	for i in MANY:
		var d := Decal.new()
		d.texture_albedo = _black
		d.texture_emission = _glow
		d.upper_fade = 0.2
		d.lower_fade = 0.2
		d.normal_fade = 0.25
		d.distance_fade_enabled = true
		d.distance_fade_begin = 2600.0
		d.distance_fade_length = 900.0
		d.visible = false
		add_child(d)
		_spare.append(d)


func count() -> int: return _marks.size()


func add(frame: PlanetFrame, at: Vector3, size: float, clock: float) -> void:
	if at.y > 9000.0 or at.length_squared() > 4.0e7: return
	var here := frame.dir_to_planet(at + Vector3(0, frame.radius, 0))
	if here.length() - frame.radius < 1.0: return # the sea does not burn
	var wide := clampf(15.0 * size, 7.0, 70.0)
	for m: Array in _marks: # one on top of another only grows
		if ((m[1] as Vector3) - here).length() < wide * 0.35 and (m[0] as Decal).size.x >= wide:
			m[3] = maxf(m[3], clock - float(m[2]) + 4.0)
			return
	if _spare.is_empty(): _drop(_marks[0])
	var d: Decal = _spare.pop_back()
	d.size = Vector3(wide, maxf(wide * 0.8, 24.0), wide)
	d.set_meta(&"turn", randf() * TAU)
	d.visible = true
	_marks.append([d, here, clock, 5.0 + size * 2.0])
	_put(_marks[-1], frame)


func _drop(m: Array) -> void:
	(m[0] as Decal).visible = false
	_spare.append(m[0])
	_marks.erase(m)


func _put(m: Array, frame: PlanetFrame) -> void:
	var p := frame.dir_to_world(m[1]) # 64-bit is not needed: a mark may be a few centimetres off
	var up := p.normalized()
	var side := up.cross(frame.dir_to_world(Vector3(0.36, 0.48, 0.8))).normalized()
	(m[0] as Decal).transform = Transform3D(Basis(side, up, side.cross(up)).rotated(up, (m[0] as Decal).get_meta(&"turn")), p - Vector3(0, frame.radius, 0))


func update(frame: PlanetFrame, clock: float) -> void:
	for m: Array in _marks.duplicate():
		var age := clock - float(m[2])
		if age < -0.01: _drop(m)
		else:
			_put(m, frame)
			(m[0] as Decal).emission_energy = 5.0 * pow(maxf(1.0 - age / float(m[3]), 0.0), 2.0)
