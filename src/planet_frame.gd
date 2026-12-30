class_name PlanetFrame
extends RefCounted
## The moving tangent frame. World space stays put around the ship: +Y is local up, sea level is
## y = 0, and the planet centre is at (0, -radius, 0). Travelling turns the planet, not the ship.
## All state is 64-bit (GDScript floats), so nothing shakes on a 100 km planet.

var radius := 100000.0
## Rows of the planet-to-world rotation: world axes written in planet coordinates.
var ex := [1.0, 0.0, 0.0]
var ey := [0.0, 1.0, 0.0]
var ez := [0.0, 0.0, 1.0]
## Distance travelled over the sea along world x and z (m). Drives the wave pattern.
var travel_x := 0.0
var travel_z := 0.0


## Moves the frame by a horizontal world offset flown at the given altitude.
## Straight to a place on the planet, however far round it is.
func go_to(dir: Array) -> void:
	for i in 2: # the second time only takes away the last centimetres
		var d := dir_to_world(Vector3(dir[0], dir[1], dir[2])).normalized()
		var flat := Vector2(d.x, d.z)
		var turn := atan2(flat.length(), d.y)
		if flat.length() < 1e-7:
			if d.y > 0.0: return
			flat = Vector2(1, 0)
		flat = flat.normalized() * turn * radius
		advance(flat.x, flat.y, 0.0)


func advance(dx: float, dz: float, altitude: float) -> void:
	var d := sqrt(dx * dx + dz * dz)
	if d < 1e-9:
		return
	var a := d / (radius + altitude)
	var ux := dx / d
	var uz := dz / d
	var c := cos(a)
	var s := sin(a)
	# t = heading in planet space; up and t turn together, the sideways axis stays (parallel transport)
	for i in 3:
		var t: float = ex[i] * ux + ez[i] * uz
		var side: float = ex[i] * uz - ez[i] * ux
		var up: float = ey[i]
		var t2 := t * c - up * s
		ey[i] = up * c + t * s
		ex[i] = t2 * ux + side * uz
		ez[i] = t2 * uz - side * ux
	_orthonormalize()
	travel_x += dx * radius / (radius + altitude)
	travel_z += dz * radius / (radius + altitude)


func _orthonormalize() -> void:
	_normalize(ey)
	var d: float = ex[0] * ey[0] + ex[1] * ey[1] + ex[2] * ey[2]
	for i in 3:
		ex[i] -= ey[i] * d
	_normalize(ex)
	ez[0] = ex[1] * ey[2] - ex[2] * ey[1]
	ez[1] = ex[2] * ey[0] - ex[0] * ey[2]
	ez[2] = ex[0] * ey[1] - ex[1] * ey[0]


static func _normalize(v: Array) -> void:
	var l := sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
	for i in 3:
		v[i] /= l


## Planet-space point (m from the centre, 64-bit) to world space.
func to_world(x: float, y: float, z: float) -> Vector3:
	return Vector3(
		ex[0] * x + ex[1] * y + ex[2] * z,
		ey[0] * x + ey[1] * y + ey[2] * z - radius,
		ez[0] * x + ez[1] * y + ez[2] * z)


## Rotation from planet space to world space.
func basis() -> Basis:
	return Basis(Vector3(ex[0], ey[0], ez[0]), Vector3(ex[1], ey[1], ez[1]), Vector3(ex[2], ey[2], ez[2]))


func dir_to_world(d: Vector3) -> Vector3:
	return basis() * d


func dir_to_planet(d: Vector3) -> Vector3:
	return basis().transposed() * d


## Unit direction from the planet centre to the point under the frame.
func up_dir() -> Vector3:
	return Vector3(ey[0], ey[1], ey[2])
