class_name ZombieHulls
extends RefCounted
## No part of a zombie is in the hull or the cabin of a vehicle, on the pages of all players. First the feet stay before the box of the
## hull (`out`), also when the vehicle comes to them. Then the drawn body goes back as far as an arm, the chest or the head of its clip
## still reaches into the box (`clear`). The box has the wheels in it.

const FAR := 70.0                ## m from the eye: farther away nobody sees it
const ROOM := 0.33               ## m from the hull to the middle of a body: CarRing.OFF is a little more
const DECK := 0.35               ## m under the top of the hull: who stands there or higher is on it
const BACK := 1.5                ## 1/s: how quickly a body comes forward again after its arm

static var _boxes: Dictionary[VehicleKind, AABB] = {}

var _near: Array[Vehicle] = []


## The box of the hull and the wheels in the frame of the vehicle.
static func box(k: VehicleKind) -> AABB:
	if not _boxes.has(k):
		var b := AABB(Vector3(-k.half.x, k.box_y - k.half.y, k.box_z - k.half.z), 2.0 * k.half)
		for points: PackedVector3Array in k.hulls + k.plates:      # the bumpers of the car stand out of its box
			for p in points:
				b = b.expand(p)
		_boxes[k] = b
	return _boxes[k]


## Once in a frame: the vehicles that somebody can see.
func begin(vehicles: Node, eye: Vector3) -> void:
	_near.clear()
	if vehicles == null or vehicles.get("list") == null:
		return
	for v: Vehicle in vehicles.list:
		if v.position.distance_squared_to(eye) < FAR * FAR:
			_near.append(v)


## No vehicle is near.
func is_empty() -> bool:
	return _near.is_empty()


## The nearest place to `at` where a body of the height `tall` stands before all hulls, `room` m from them.
func out(at: Vector3, tall: float, room := ROOM) -> Vector3:
	for v in _near:
		if v.position.distance_squared_to(at) > 36.0:
			continue
		var b := box(v.kind)
		var l := v.transform.affine_inverse() * at
		if l.y > b.end.y - DECK or l.y + tall < b.position.y:
			continue
		var push := _push(b.grow(room), l)
		if push:
			var to := v.transform * (l + push)
			at = Vector3(to.x, at.y, to.z)
	return at


## The shortest way along x or z out of the box, zero = `l` is not in it.
static func _push(b: AABB, l: Vector3) -> Vector3:
	if l.x <= b.position.x or l.x >= b.end.x or l.z <= b.position.z or l.z >= b.end.z:
		return Vector3.ZERO
	var x := b.end.x - l.x if l.x > b.get_center().x else b.position.x - l.x
	var z := b.end.z - l.z if l.z > b.get_center().z else b.position.z - l.z
	return Vector3(x, 0, 0) if absf(x) < absf(z) else Vector3(0, 0, z)


## Puts the body of `z` back until no part of it is in a hull. `z.aside` = how far it stands from `z.draw`.
func clear(z: Zombie) -> void:
	var body := z.body
	for v in _near:
		if v.position.distance_squared_to(body.position) > 49.0:
			continue
		var b := box(v.kind)
		var back := v.transform.affine_inverse()
		var feet := back * body.position
		if feet.y > b.end.y - DECK:
			continue
		# the side before which it stands
		var x := maxf(b.position.x - feet.x, feet.x - b.end.x)
		var side := Vector3(signf(feet.x - b.get_center().x), 0, 0) if x > maxf(b.position.z - feet.z, feet.z - b.end.z) else Vector3(0, 0, signf(feet.z - b.get_center().z))
		var face := (b.end if side.x + side.z > 0.0 else b.position).dot(side)
		var deep := 0.0
		for p in body.parts:
			var ends := body.capsule(p)
			var r: float = p.r
			var one := back * ends[0]
			var two := back * ends[1]
			# only the piece of the part that is as high as the hull and beside the face
			var piece := _within(one, two, b.grow(r), side)
			if piece.size() == 2:
				deep = maxf(deep, face + r - minf(piece[0].dot(side), piece[1].dot(side)))
		if deep > 0.0:
			var by := v.basis * (side * deep)
			z.aside += by
			body.position += by


## The piece of the line from `a` to `b` in the box `c`, without a limit along `side`; empty = none.
static func _within(a: Vector3, b: Vector3, c: AABB, side: Vector3) -> PackedVector3Array:
	var lo := 0.0
	var hi := 1.0
	for i in 3:
		if side[i]:
			continue
		var d := b[i] - a[i]
		if absf(d) < 1e-6:
			if a[i] < c.position[i] or a[i] > c.end[i]:
				return PackedVector3Array()
			continue
		var p := (c.position[i] - a[i]) / d
		var q := (c.end[i] - a[i]) / d
		lo = maxf(lo, minf(p, q))
		hi = minf(hi, maxf(p, q))
	return PackedVector3Array([a.lerp(b, lo), a.lerp(b, hi)]) if lo <= hi else PackedVector3Array()
