class_name Ride
extends RefCounted
## The way into a car seat and out of it, as the others see it. The server frees or gives a seat at once; here the body
## walks to the door and sits down, or gets up beside the car. All places are in the space of the car: it can drive on.

const IN := 1.0             ## s
const OUT := 0.75
const HALF_X := 0.8         ## m: the box of the car
const HALF_Z := 2.1
const WALK := 3.2           ## m/s: the steps to the door
const WALK_MOST := 0.6      ## s
const WALK_FROM := 2.6      ## m: from farther away he starts at the door
const FACE := PI / 4.0      ## rad: beside the door he turns to the car
const RUSH := 2.0           ## out: faster by RUSH for each m that the player is farther than NEAR from the door
const NEAR := 0.4
const DRIFT := 0.25         ## s: from the end of the clip to the place where the player is by then

enum Phase { WALK, SEAT, DONE }

var car: int
var seat: int
var into: bool
var right: bool
## The result of `step`: in WALK the place, the velocity and the yaw of the body; in SEAT `k` = 0 beside the door .. 1 sits;
## `at` = the feet beside the door.
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var yaw := 0.0
var k := 0.0
var at := Vector3.ZERO

var _door: Vector3
var _from := Vector3.ZERO
var _yaw := 0.0
var _walk := 0.0
var _t := 0.0


## +1 = the right side of the car (the seats 1 and 4), −1 = the left one.
static func side_of(s: int) -> int:
	return 1 if s == 1 or s == 4 else -1


static func _make(pose: Transform3D, c: int, s: int, door: Vector3, inward: bool) -> Ride:
	var p := pose.affine_inverse() * door
	# the free place is on another side, on the roof or behind the car: no clip for it
	if p.x * side_of(s) < HALF_X or absf(p.z) > HALF_Z:
		return null
	var r := Ride.new()
	r.car = c
	r.seat = s
	r.into = inward
	r.right = side_of(s) > 0
	r._door = p
	return r


## The player at `feet` with the look `turn` takes the seat; `door` = the free place beside it. null = at once in the seat.
static func enter(pose: Transform3D, c: int, s: int, door: Vector3, feet: Vector3, turn: float) -> Ride:
	var from := pose.affine_inverse() * feet
	if absf(from.x) < HALF_X and absf(from.z) < HALF_Z:
		return null                 # from another seat
	var r := _make(pose, c, s, door, true)
	if r == null:
		return null
	var d := Vector2(from.x - r._door.x, from.z - r._door.z).length()
	# else the car stands between him and the door: he starts there
	if from.x * side_of(s) > HALF_X - 0.1 and d > 0.12 and d < WALK_FROM:
		r._walk = minf(WALK_MOST, d / WALK)
		r._from = from
		r._yaw = turn
	return r


static func leave(pose: Transform3D, c: int, s: int, door: Vector3) -> Ride:
	return _make(pose, c, s, door, false)


## s until the door can close.
func door_time() -> float:
	return _walk + 0.95 * IN if into else 0.7 * OUT


## He left this seat a moment ago.
func fresh() -> bool:
	return not into and _t < 0.2


## `feet` = the real place of the player.
func step(delta: float, pose: Transform3D, feet: Vector3) -> Phase:
	at = pose * _door
	if not into:
		_t += delta * (1.0 + RUSH * maxf(0.0, at.distance_to(feet) - NEAR))
		k = maxf(0.0, 1.0 - _t / OUT)
		return Phase.SEAT if k > 0.0 else Phase.DONE
	_t += delta
	if _t < _walk:
		var part := _t / _walk
		var from := pose * _from
		velocity = (at - from) / _walk
		velocity.y = 0.0
		position = from.lerp(at, part)
		yaw = lerp_angle(_yaw, pose.basis.get_euler().y + (FACE if right else -FACE), Puppet.ease_in_out(part))
		return Phase.WALK
	k = minf(1.0, (_t - _walk) / IN)
	return Phase.SEAT if k < 1.0 else Phase.DONE
