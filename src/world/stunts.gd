class_name Stunts
extends RefCounted
## Showing off pays a little: through arches, under giant trees, between towers, low and upside down. Several in a row multiply.

const CHAIN := 14.0 # seconds to the next one

var chain := 0
var chain_for := 0.0
var _rest := {} # name -> seconds until it counts again
var _held := {} # name -> seconds kept up


func did(p: Player, what: String, pay: int, rest := 0.0) -> bool:
	if float(_rest.get(what, 0.0)) > 0.0: return false
	if rest > 0.0: _rest[what] = rest
	chain = mini(chain + 1, 5) if chain_for > 0.0 else 1
	chain_for = CHAIN
	p.earn(pay * chain, what if chain == 1 else "%s  x%d" % [what, chain])
	p.sound.chime(chain + 1)
	return true


func _keep(what: String, on: bool, dt: float, secs: float) -> bool:
	_held[what] = float(_held.get(what, 0.0)) + dt if on else 0.0
	if _held[what] < secs: return false
	_held[what] = 0.0
	return true


func update(dt: float, p: Player) -> void:
	chain_for = maxf(chain_for - dt, 0.0)
	for k: String in _rest: _rest[k] = maxf(float(_rest[k]) - dt, 0.0)
	var f := p.flight
	if f.mode != Flight.Mode.FLY or p.rewinding > 0.0: 
		_held.clear()
		return
	var over := f.altitude - maxf(f.ground, f.water)
	var speed := f.vel.length()
	if _keep("Upside down", over < 60.0 and f.basis.y.y < -0.7 and speed > 70.0, dt, 1.6): did(p, "Low and upside down", 10, 25.0)
	if _keep("Low", over < 13.0 and speed > 170.0, dt, 3.0): did(p, "Paint scraper", 6, 30.0)
	if p.campaign and _gap(p, over): did(p, "Between the towers", 10, 20.0)
	if p.skyway and p.skyway.under: did(p, "Under the skyway", 8, 25.0)
	if p.campaign: _city(p)
	if p.landmarks: _nature(p)


## Is there a tall building close by on both sides?
func _gap(p: Player, over: float) -> bool:
	if over > 420.0 or p.flight.vel.length() < 70.0: return false
	for s in p.campaign.sites:
		if s.node == null or s.solids.is_empty(): continue
		var l := s.node.basis.transposed() * (p.war.me() - s.node.position)
		if Vector2(l.x, l.z).length() > s.pad: continue
		var here := Vector2(l.x, l.z)
		var v := s.node.basis.transposed() * p.flight.vel
		var side := Vector2(-v.z, v.x).normalized()
		var sides := [false, false]
		for i: int in p.campaign._near(s, here - side * 55.0, here + side * 55.0):
			var o: Array = s.solids[i]
			var to := Vector2(o[0], o[1]) - here
			if o[5] >= 0.0 or float(o[3]) < l.y + 12.0 or absf(to.dot(Vector2(v.x, v.z).normalized())) > float(o[2]) + 6.0: continue
			var gap := absf(to.dot(side)) - float(o[2])
			if gap < 38.0: sides[0 if to.dot(side) > 0.0 else 1] = true
		if sides[0] and sides[1]: return true
	return false


## Under a sky bridge, or behind the water of a floating garden.
func _city(p: Player) -> void:
	for s in p.campaign.sites:
		if s.node == null or not s.city: continue
		var l := s.node.basis.transposed() * (p.war.me() - s.node.position)
		if Vector2(l.x, l.z).length() > s.pad: continue
		for x: Dictionary in s.bridges:
			if x.fell >= 0.0: continue
			var q := Geometry3D.get_closest_point_to_segment(Vector3(l.x, (x.a as Vector3).y, l.z), x.a, x.b)
			var gap := q.y - l.y
			if gap > 6.0 and gap < 45.0 and Vector2(q.x - l.x, q.z - l.z).length() < 7.0: did(p, "Under the sky bridge", 12, 8.0)
		for x: Array in s.isles:
			var d: Vector3 = l - (x[0] as Vector3)
			if d.y < -float(x[2]) - 2.0 and d.y > -float(x[2]) - 45.0 and Vector2(d.x, d.z).length() < 16.0: did(p, "Under the floating garden", 15, 20.0)


func _nature(p: Player) -> void:
	var lm := p.landmarks
	for key: Vector3i in lm._cells:
		var c: Landmarks.Cluster = lm._cells[key]
		if c == null or c.node == null: continue
		var l := c.node.basis.transposed() * (p.war.me() - c.node.position)
		if l.length() > 2200.0: continue
		for t: Array in c.things:
			var kind: String = lm.shapes[t[0]][2]
			if t.size() > 6 or not kind in ["arch", "canopy", "ribs"]: continue
			var q := Basis(Vector3.UP, t[4]).transposed() * (l - Vector3(t[1], t[5], t[2])) / float(t[3])
			var inside := false
			match kind:
				"arch": inside = absf(q.z) < 9.0 and absf(q.x) < 58.0 and q.y > 0.0 and q.y < 78.0 - absf(q.x) * 0.5
				"canopy": inside = Vector2(q.x, q.z).length() < 34.0 and q.y > 0.0 and q.y < 72.0
				"ribs": inside = absf(q.x) < 30.0 and absf(q.z) < 45.0 and q.y > 2.0 and q.y < 60.0
			if not inside: continue
			t.append(true) # each one counts once while you are near
			did(p, {"arch": "Through the arch", "canopy": "Under the giant tree", "ribs": "Through the bones"}[kind], {"arch": 15, "canopy": 12, "ribs": 20}[kind])
