class_name RoadBlock
extends Node3D
## What blocks a road (#144, #163): beams on trestles from both edges of the carriageway, with a gap that a car can pass. The dead wait at it. A half that
## stands stops players and vehicles as a trunk does (the layers of `Trees`), so neither the zombies nor their ways know it. A BTR throws it
## aside: each page sees that by itself. When the road is open, both halves lie beside it until the player is away; what lies has no body.
## It is made of boards in the material of the walls (`Boards`): no new pipeline.

const Trees := preload("res://plants/trees.gd")
const SHOWS := 260.0               ## m from the eye
const LEAVES := 140.0              ## m: an open block goes where nobody sees it go
const ROAD := 45.0                 ## m: the server puts the pack on free ground near the road
const GAP := 1.9                   ## m from the middle of the road to a half
const LEAST := 2.2                 ## m: the shortest half
const CLASSES: Array[String] = ["main", "street", "service"]
const HIGH := 1.25
const DEEP := Vector2(-0.75, 0.35)  ## m along the road that a half covers
const PUSHES := 1.0                ## m/s: a faster BTR throws a half aside,
const AHEAD := 0.12                ## … s before it touches it
const AREA := AABB(Vector3(-6, -1, -3), Vector3(12, 4, 6))

var open := false
var at := Vector3.ZERO             ## of the server

var _world: World
var _place := {}                   ## {p, along, half} of the road; {} = there is none near
var _halves: Array[Node3D] = []
var _drawn := false                ## `open` at the last picture
var _solids: Array[StaticBody3D] = []      ## of the halves that stand, null = it lies
var _aside := [false, false]       ## a BTR was there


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
	if _halves and open != _drawn:      # a loose half on the road goes too
		_drop()
		_make()
	return false


func _drop() -> void:
	for n in _halves:
		n.queue_free()
	_halves.clear()
	for body in _solids:
		if body:
			body.collision_layer = 0      # in the next step too
			body.queue_free()
	_solids.clear()


func _make() -> void:
	var works := _world.module(&"works")
	var sacks: Sacks = works.sacks() if works else null
	if sacks == null:
		if works:
			works.load_models()
		return
	_drawn = open
	for i in 2:
		var side := 2.0 * i - 1.0
		var lies: bool = open or _aside[i]
		var place := half_place(_place, side, lies)
		var hit := _world.ray(Vector3(place.origin.x, at.y + 6.0, place.origin.z), Vector3(place.origin.x, at.y - 8.0, place.origin.z), Site.LAYER_WORLD)
		if hit.is_empty():
			_drop()      # the ground is not there yet
			return
		place.origin.y = hit.position.y + (0.3 if lies else 0.0)
		var n := Boards.node(sacks, place, AREA)
		Boards.fill(n, boards(half_length(_place), side))
		add_child(n)
		_halves.append(n)
		_solids.append(null if lies else solid(half_length(_place)))
		if not lies:
			_solids[i].transform = place
			add_child(_solids[i])


## The body of a half. It stops nobody until the place is free.
static func solid(long: float) -> StaticBody3D:
	var out := StaticBody3D.new()
	out.collision_layer = 0
	out.collision_mask = 0
	out.set_meta("surface", "wood")
	var node := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(long, HIGH, DEEP.y - DEEP.x)
	node.shape = box
	node.position = Vector3(0, HIGH / 2.0, (DEEP.x + DEEP.y) / 2.0)
	out.add_child(node)
	return out


## Before the vehicles take their step: a BTR throws a half aside, and a new half gets its body when nobody stands in it.
func _physics_process(_delta: float) -> void:
	if _solids.is_empty():
		return
	var vehicles := _world.module(&"vehicles")
	var list: Array = vehicles.list if vehicles else []
	var long := half_length(_place)
	var hit := -1
	for i in 2:
		var body := _solids[i]
		if body == null:
			continue
		var there := false
		for v: Vehicle in list:
			if v.position.distance_squared_to(body.global_position) > 400.0:
				continue
			var goes: Vector3 = v.body.linear_velocity if v.is_mine() else v.velocity
			if v.kind.armour and goes.length() > PUSHES and meets(body.global_transform, long, v, goes * AHEAD):
				hit = i
			there = there or meets(body.global_transform, long, v, Vector3.ZERO)
		if body.collision_layer == 0 and not there and not _in_it(body.global_transform.affine_inverse() * _world.player.global_position, long):
			body.collision_layer = Trees.LAYER_TRUNKS | Trees.LAYER_STOPS
	if hit >= 0:
		_throw(hit)


static func _in_it(p: Vector3, long: float) -> bool:
	var free := Player.RADIUS + 0.05
	return absf(p.x) < long / 2.0 + free and p.z > DEEP.x - free and p.z < DEEP.y + free and p.y > -2.0 and p.y < HIGH


## The box of the vehicle, moved by `way`, touches the half at `at`, seen from above.
static func meets(at: Transform3D, long: float, v: Vehicle, way: Vector3) -> bool:
	if absf(v.position.y - at.origin.y) > 3.0:
		return false
	var frame := at.affine_inverse() * v.global_transform.translated(way)
	var own := PackedVector2Array([Vector2(-long / 2.0, DEEP.x), Vector2(long / 2.0, DEEP.x), Vector2(long / 2.0, DEEP.y), Vector2(-long / 2.0, DEEP.y)])
	var other := PackedVector2Array()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var p := frame * Vector3(v.kind.half.x * c.x, 0, v.kind.box_z + v.kind.half.z * c.y)
		other.append(Vector2(p.x, p.z))
	return not Geometry2D.intersect_polygons(own, other).is_empty()


func _throw(i: int) -> void:
	_aside[i] = true
	var from := _halves[i].global_position
	_drop()
	_make()
	var audio := _world.module(&"audio")
	if audio:
		audio.play("door_split", from + Vector3(0, 0.6, 0))


static func half_length(road: Dictionary) -> float:
	return maxf(LEAST, road.half + 0.5 - GAP)


## The middle of the half on the `side` of the road, its x across the road; open = it lies along the edge.
static func half_place(road: Dictionary, side: float, opened: bool) -> Transform3D:
	var along: Vector2 = road.along
	var across := along.orthogonal() * side
	var out: Vector2 = road.p + across * (GAP + half_length(road) / 2.0)
	var x := along.orthogonal()
	if opened:
		out = road.p + across * (road.half + 1.2)
		x = along
	var basis_ := Basis(Vector3(x.x, 0, x.y), Vector3.UP, Vector3(x.x, 0, x.y).cross(Vector3.UP))
	return Transform3D(basis_ * Basis(Vector3.RIGHT, 1.45) if opened else basis_, Vector3(out.x, 0, out.y))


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
