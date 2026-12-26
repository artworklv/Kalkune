class_name Track
extends RefCounted
## The poses of one player by server time (remote.js). The page shows a player BUFFER behind the newest snapshot,
## between two poses of the server, so that the rhythm of the network does not show as a stop and a jump.

const HOLD_GAP := 0.15      ## s without a new pose: the player stood all this time (a snapshot has changes only)
const STEP := 1.0 / 30.0    ## s: the tick of the server
const MOST := 32            ## poses of one track

class Pose:
	var t: float
	var at: Vector3
	var yaw: float

	func _init(time: float, place: Vector3, turn: float) -> void:
		t = time
		at = place
		yaw = turn

var poses: Array[Pose] = []           ## t rising
var rest := Vector3.ZERO              ## the velocity of a track with one pose
## The result of `sample`.
var at := Vector3.ZERO
var velocity := Vector3.ZERO
var yaw := 0.0


## One pose that holds at each time: a spawn, a jump.
func reset(place: Vector3, turn: float, speed := Vector3.ZERO) -> void:
	poses.assign([Pose.new(-INF, place, turn)])
	rest = speed


## The pose that the server got at its time `t`.
func push(t: float, place: Vector3, turn: float) -> void:
	if poses.is_empty():
		poses.append(Pose.new(t, place, turn))
		return
	var last := poses[-1]
	if place.distance_squared_to(last.at) > 25.0:
		reset(place, turn)            # farther than 5 m: no walk, a jump
		return
	if t <= last.t + 0.002:           # the same pose again (a key frame), or 2 poses of one moment
		last.at = place
		last.yaw = turn
		return
	# no pose for some time = the player stood: the move starts one tick before the new pose
	if t - last.t > HOLD_GAP:
		poses.append(Pose.new(t - STEP, last.at, last.yaw))
	poses.append(Pose.new(t, place, turn))
	while poses.size() > MOST:
		poses.pop_front()


## Writes the place at the server time `time` to `at`, `velocity` and `yaw`.
func sample(time: float) -> void:
	while poses.size() > 2 and poses[1].t <= time:
		poses.pop_front()
	var a := poses[0]
	var b: Pose = poses[1] if poses.size() > 1 else null
	# after the last pose the player stands: no guess of the way ahead
	var hold: Pose = a if b == null or time <= a.t else b if time >= b.t else a if a.t == -INF else null
	if hold:
		at = hold.at
		yaw = hold.yaw
		velocity = Vector3.ZERO if b else rest
		return
	var span := b.t - a.t
	var k := (time - a.t) / span
	at = a.at.lerp(b.at, k)
	velocity = (b.at - a.at) / span
	yaw = lerp_angle(a.yaw, b.yaw, k)
