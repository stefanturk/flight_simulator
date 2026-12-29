class_name Hangar
extends RefCounted
## The planes you own. You begin with one; the others are prototypes, and you have to steal one before a great market can build you a copy.

const PLANES := {
	"wasp": {"name": "Wasp", "say": "Turns 25% harder.  Thin skin", "nimble": 0.25, "harm": 1.2},
	"hammer": {"name": "Hammer", "say": "Hits hurt 35% less, guns hit 15% harder.  Turns a little slower", "nimble": -0.1, "harm": 0.65, "guns": 1.15},
	"ghost": {"name": "Ghost", "say": "Hard to lock on to, and the police lose you twice as fast", "veil": 0.5, "hide": 2.0},
	"comet": {"name": "Comet", "say": "30% more thrust, and the afterburner lasts longer", "thrust": 0.3, "burn": 1.6},
}
const FIRST := "Falcon"


static func now() -> String:
	return String(Galaxy.look.get("plane", ""))


static func get_of(what: String, normal: float) -> float:
	return float((PLANES.get(now(), {}) as Dictionary).get(what, normal))


static func title(kind: String) -> String:
	return PLANES[kind].name if PLANES.has(kind) else FIRST


## A prototype you do not have yet, or "".
static func wanted() -> String:
	for k: String in PLANES: if not k in Galaxy.planes and not Galaxy.knows({"plane": k}): return k
	return ""


static func next() -> void:
	var all := [""] + Galaxy.planes
	Galaxy.look.plane = all[(all.find(now()) + 1) % all.size()]


static func span(kind: String) -> float:
	return {"wasp": 0.68, "ghost": 1.28, "comet": 0.8}.get(kind, 1.0)


## Changes the shape of a plane. Call again to change it back.
static func dress(model: Node3D, kind: String) -> void:
	for n in model.find_children("Extra*", "MeshInstance3D", true, false): n.free()
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not m.has_meta(&"was"): m.set_meta(&"was", m.transform)
		m.transform = m.get_meta(&"was")
		var nm := String(m.name)
		var side := -1.0 if nm.ends_with("L") else 1.0
		if nm.begins_with("Wing") or nm.begins_with("Tip"): m.scale = Vector3(span(kind), 1.0, {"ghost": 1.3, "wasp": 0.9}.get(kind, 1.0))
		if nm.begins_with("Fin"):
			match kind:
				"ghost": m.transform = Transform3D(Basis(Vector3.BACK, -side * 0.85).scaled(Vector3(1, 0.85, 1)), m.position)
				"hammer": m.scale = Vector3(1.0, 1.3, 1.15)
				"comet": m.scale = Vector3(1.0, 0.72, 0.95)
	var copy := func(nm: String, at: Vector3, size: Vector3, turn := 0.0) -> void:
		var from := model.find_child(nm, true, false) as MeshInstance3D
		if from == null: return
		var c := MeshInstance3D.new()
		c.mesh = from.mesh
		c.material_override = from.material_override
		c.name = "Extra" + nm
		c.transform = Transform3D(Basis(Vector3.BACK, turn).scaled(size), at)
		from.get_parent().add_child(c)
	match kind:
		"wasp": # small wings beside the nose
			for s: String in ["L", "R"]: copy.call("Wing" + s, Vector3(-0.75 if s == "L" else 0.75, 0.12, -4.5), Vector3(0.36, 0.8, 0.42))
		"hammer": # two more engines under the wings
			for s: String in ["L", "R"]:
				for part: String in ["Nacelle", "Nozzle", "Glow", "Collar", "Intake"]: copy.call(part + s, Vector3(-3.0 if s == "L" else 3.0, -0.45, 1.6), Vector3(0.6, 0.6, 0.6))
		"comet": # a third engine on its back
			for part: String in ["NozzleL", "GlowL", "CollarL"]: copy.call(part, Vector3(1.7, 0.92, -0.7), Vector3(1.2, 1.2, 1.2))
		"ghost":
			for s: String in ["L", "R"]: copy.call("Wing" + s, Vector3(-1.2 if s == "L" else 1.2, 0.02, 4.3), Vector3(0.4, 0.8, 0.5))
