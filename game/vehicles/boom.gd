class_name CameraBoom
extends RefCounted
## The arm of a camera that looks at a vehicle from outside: how far (m) the camera can go from `from` along `way`. Something solid
## between them brings it nearer in the same frame; when the way is free again it waits a moment and goes back softly.
##
## A ball goes along the arm, so the near plane of the camera stays out of a wall beside it. Posts, wires and rails do not count: at
## a row of them the camera would jump to and fro. The things of the streets (layer 128: fences, lamps, signs) and the trunks are
## left out for the same reason; the panes of the windows count, or the arm would go through a window into a room.

const MASK := Site.LAYER_WORLD | Site.LAYER_DOORS | Site.LAYER_PANES | Chassis.LAYER
const BALL := 0.2                         ## m: more than the corners of the near plane
const WIDE := 0.3                         ## m: free on both sides of the contact = a thin thing,
const DEEP := 0.6                         ## when its back is not farther than this (a wall seen along its length is deep)
const CEILING := 5.0                      ## m: only a place with something so near over it can be a room
const THIN_MOST := 8                      ## thin things one after the other
const WAIT := 0.3                         ## s, so that a row of trees or windows does not pump it
const BACK := 2.5                         ## 1/s

var indoors := Callable()                 ## (place) -> bool: a broken window or an open door lets the ball through; 0.2 ms on the web

var _room := INF
var _free_for := 0.0
var _own := RID()
var _ball := PhysicsShapeQueryParameters3D.new()
var _line := PhysicsRayQueryParameters3D.new()


func _init() -> void:
	var shape := SphereShape3D.new()
	shape.radius = BALL
	_ball.shape = shape
	_ball.collision_mask = MASK
	_line.collision_mask = MASK


## A new view: the camera is at once where it can be.
func reset() -> void:
	_room = INF
	_free_for = 0.0


## `own` = the body of the vehicle itself. `way` is a unit vector.
func reach(space: PhysicsDirectSpaceState3D, from: Vector3, way: Vector3, length: float, own: RID, dt: float) -> float:
	if own != _own:
		_own = own
		_ball.exclude = [own]
		_line.exclude = [own]
	var free := _cast(space, from, way, length)
	var end := from + way * free
	if indoors.is_valid() and _covered(end, space) and indoors.call(end) and not indoors.call(from):
		free = _doorstep(_covered.bind(space) if not _covered(from, space) else indoors, from, way, free)
	if free <= _room:
		_room = free
		_free_for = 0.0
	else:
		_free_for += dt
		if _free_for > WAIT:
			_room += (free - _room) * (1.0 - exp(-BACK * dt))
	return _room


func _cast(space: PhysicsDirectSpaceState3D, from: Vector3, way: Vector3, length: float) -> float:
	var start := 0.0
	for i in THIN_MOST:
		_ball.transform.origin = from + way * start
		_ball.motion = way * (length - start)
		var part := space.cast_motion(_ball)
		if part[1] >= 1.0:
			return length
		if part[1] <= 0.0:                    # the ball is in something already: the middle of the arm decides
			var hit := _ray(space, from + way * start, from + way * length)
			return maxf(0.0, start + (from + way * start).distance_to(hit.position) - BALL) if hit else length
		_ball.transform.origin += _ball.motion * part[1]
		_ball.motion = Vector3.ZERO
		var free := start + (length - start) * part[0]
		var touch := space.get_rest_info(_ball)
		if touch.is_empty():
			return free
		# a gate of a street fence has the layer of the doors
		var gate: bool = instance_from_id(touch.collider_id).has_meta("gate")
		var thick := 0.1 if gate else _thickness(space, touch.point, touch.point.direction_to(_ball.transform.origin))
		if thick < 0.0:
			return free
		start = free + thick + 2.0 * BALL + 0.05
		if start >= length:
			return length
	return start


## The thickness of a post, a wire or a rail at the contact, -1 = something solid.
func _thickness(space: PhysicsDirectSpaceState3D, at: Vector3, normal: Vector3) -> float:
	var side := normal.cross(Vector3.UP)
	side = side.normalized() if side.length_squared() > 1e-4 else Vector3.RIGHT
	if not (_passes(space, at, normal, side) or _passes(space, at, normal, side.cross(normal))):
		return -1.0
	var back := _ray(space, at - normal * DEEP, at - normal * 0.005)
	return at.distance_to(back.position) if back else -1.0


func _passes(space: PhysicsDirectSpaceState3D, at: Vector3, normal: Vector3, across: Vector3) -> bool:
	for k: float in [-WIDE, WIDE]:
		var beside := at + across * k
		if _ray(space, beside + normal * 0.1, beside - normal * DEEP):
			return false
	return true


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	_line.from = from
	_line.to = to
	return space.intersect_ray(_line)


func _covered(at: Vector3, space: PhysicsDirectSpaceState3D) -> bool:
	return not _ray(space, at, at + Vector3.UP * CEILING).is_empty()


## The arm ends in a room, the vehicle is outside: the last place before the room.
func _doorstep(is_room: Callable, from: Vector3, way: Vector3, length: float) -> float:
	var out := 0.0
	var inside := length
	for i in 7:
		var middle := (out + inside) / 2.0
		if is_room.call(from + way * middle):
			inside = middle
		else:
			out = middle
	return maxf(0.0, out - BALL)
