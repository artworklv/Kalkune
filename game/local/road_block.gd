class_name RoadBlock
extends Node3D
## What blocks a road (#144, #163): beams on trestles from both edges of the carriageway, with a gap that a car can pass. The dead wait at it; the server
## knows no body of it. When the road is open, both halves lie beside it until the player is away.
## It is made of boards in the material of the walls (`Boards`): no new pipeline.

const SHOWS := 260.0               ## m from the eye
const LEAVES := 140.0              ## m: an open block goes where nobody sees it go
const ROAD := 45.0                 ## m: the server puts the pack on free ground near the road
const GAP := 1.9                   ## m from the middle of the road to a half
const LEAST := 2.2                 ## m: the shortest half
const CLASSES: Array[String] = ["main", "street", "service"]
const AREA := AABB(Vector3(-6, -1, -3), Vector3(12, 4, 6))

var open := false
var at := Vector3.ZERO             ## of the server

var _world: World
var _place := {}                   ## {p, along, half} of the road; {} = there is none near
var _halves: Array[Node3D] = []
var _drawn := false                ## `open` at the last picture


func _init(world: World, where: Vector3) -> void:
	_world = world
	at = where
	var territory := world.module(&"territory")
	var meta: Dictionary = territory.meta if territory and territory.get("meta") else {}
	_place = road_at(meta.get("roads", []), Vector2(at.x, at.z))


## The nearest carriageway of the map: its point, its direction and half its width.
static func road_at(roads: Array, p: Vector2) -> Dictionary:
	var best := {}
	var least := ROAD
	for road: Dictionary in roads:
		if road.cls not in CLASSES:
			continue
		var pts: Array = road.pts
		for i in range(0, pts.size() - 2, 2):
			var a := Vector2(pts[i], pts[i + 1]) / 10.0
			var b := Vector2(pts[i + 2], pts[i + 3]) / 10.0
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			if a != b and q.distance_to(p) < least:
				least = q.distance_to(p)
				best = {"p": q, "along": a.direction_to(b), "half": float(road.w) / 2.0}
	return best


## True = it can go.
func look(eye: Vector3) -> bool:
	var far := at.distance_to(eye)
	if open and (_halves.is_empty() or far > LEAVES):
		return true
	if far > SHOWS + 20.0:
		_drop()
	elif _halves.is_empty() and far < SHOWS and _place:
		_make()
	if _halves and open != _drawn:
		_drop()
		_make()
	return false


func _drop() -> void:
	for n in _halves:
		n.queue_free()
	_halves.clear()


func _make() -> void:
	var works := _world.module(&"works")
	var sacks: Sacks = works.sacks() if works else null
	if sacks == null:
		if works:
			works.load_models()
		return
	_drawn = open
	for side: float in [-1.0, 1.0]:
		var place := half_place(_place, side, open)
		var hit := _world.ray(Vector3(place.origin.x, at.y + 6.0, place.origin.z), Vector3(place.origin.x, at.y - 8.0, place.origin.z), Site.LAYER_WORLD)
		if hit.is_empty():
			_drop()      # the ground is not there yet
			return
		place.origin.y = hit.position.y
		var n := Boards.node(sacks, place, AREA)
		Boards.fill(n, boards(half_length(_place), side))
		add_child(n)
		_halves.append(n)


static func half_length(road: Dictionary) -> float:
	return maxf(LEAST, road.half + 0.5 - GAP)


## The middle of the half on the `side` of the road, its x across the road; open = along the edge.
static func half_place(road: Dictionary, side: float, opened: bool) -> Transform3D:
	var along: Vector2 = road.along
	var across := along.orthogonal() * side
	var out: Vector2 = road.p + across * (GAP + half_length(road) / 2.0)
	var x := along.orthogonal()
	if opened:
		out = road.p + across * (road.half + 1.2)
		x = along
	return Transform3D(Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(x.x, 0, x.y).cross(Vector3.UP)), Vector3(out.x, 0, out.y))


## Two trestles, three beams with a white end each, and planks that lie against them.
static func boards(long: float, side: float) -> Array[Array]:
	var out: Array[Array] = []
	var here := Transform3D.IDENTITY
	for x: float in [-long * 0.34, long * 0.34]:
		for lean: float in [-0.5, 0.5]:
			var leg := Transform3D(Basis(Vector3.RIGHT, lean), Vector3(x, 0.52, 0))
			Boards.add(out, leg, Vector3.ZERO, Vector3(0.11, 1.35, 0.11), Boards.DARK)
	for row: Array in [[0.42, 0.24, 0.02], [0.8, -0.04, -0.03], [1.12, 0.05, 0.02]]:
		var beam := Transform3D(Basis(Vector3.BACK, row[2] * side), Vector3(0, row[0], row[1]))
		Boards.add(out, beam, Vector3.ZERO, Vector3(long, 0.17, 0.12), Boards.WOOD)
		Boards.add(out, beam, Vector3(-side * (long / 2.0 - 0.18), 0, 0), Vector3(0.37, 0.19, 0.14), Boards.WHITE)
	for i in 3:
		var plank := Transform3D(Basis(Vector3.UP, 0.25 * (i - 1)) * Basis(Vector3.RIGHT, 0.75 + 0.1 * i), Vector3((i - 1) * long * 0.3, 0.36, -0.5))
		Boards.add(out, plank, Vector3.ZERO, Vector3(0.24, 1.2, 0.05), Boards.WOOD - 1.5 * i)
	return out


func stats() -> Array:
	return [snappedf(at.x, 0.1), snappedf(at.z, 0.1), _halves.size(), open]
