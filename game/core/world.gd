class_name World
extends Node3D
## What the modules of the game share (docs/modules.md). main.gd makes it, loads the site and starts the modules.

## All modules are set up.
signal built

var meta: Dictionary          ## k16_meta.json
var kv: Dictionary            ## kvartal.json
var site: Site
var player: Player
var floors: Floors            ## the finishes of the floors
var modules: Dictionary[StringName, Node] = {}


## The module `title`, or null while its script is not in the project.
func module(title: StringName) -> Node:
	return modules.get(title)


## The first solid thing on the way: {position, normal, collider, surface, door} or {}. `door` = its number or −1.
func ray(from: Vector3, to: Vector3, mask := Site.LAYER_WORLD | Site.LAYER_DOORS, without: Array[RID] = []) -> Dictionary:
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask, without))
	if hit.is_empty():
		return hit
	hit.door = hit.collider.get_meta("door", -1)
	hit.surface = hit.collider.get_meta("surface", "wood" if hit.door >= 0 else "plaster")
	return hit


## What a hand meets on the way: it reaches through the wire of a fence.
func touch(from: Vector3, to: Vector3) -> Dictionary:
	var hit := ray(from, to)
	while hit and hit.collider.get_meta("see_through", false):
		var at: Vector3 = hit.position + from.direction_to(to) * 0.01
		hit = ray(at, to) if at.distance_to(from) < to.distance_to(from) else {}
	return hit


## The square of the distance (m²) from `at` to the way from `from` along `way` (length 1) for `length` m.
static func off_the_way(at: Vector3, from: Vector3, way: Vector3, length: float) -> float:
	return at.distance_squared_to(from + way * clampf((at - from).dot(way), 0.0, length))
