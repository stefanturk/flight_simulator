class_name Wonder
extends Node3D
## A place so odd that it has a shape of its own: a hollow mountain, a living island. Everything in the town's own space.

var site: Campaign.Site
var c: Campaign


func setup(_c: Campaign, s: Campaign.Site) -> void:
	c = _c
	site = s


## What you hit by being here, or "".
func bump(_p: Vector3) -> String:
	return ""


## Is there something between these two places?
func blocks(_a: Vector3, _b: Vector3) -> bool:
	return false


## A shot. True if it ends here.
func shot(_a: Vector3, _b: Vector3, _much: float, _team: int) -> bool:
	return false


## How high planes must stay to pass over.
func top(_p: Vector3) -> float:
	return 0.0


func step(_dt: float) -> void:
	pass
