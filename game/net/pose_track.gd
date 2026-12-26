class_name PoseTrack
extends RefCounted
## The poses of one car by server time (the frames of type 7): place, rotation, velocity and the 34 bytes of the frame
## (engine speed, lamps, gear, steering, suspension), which `sample` gives back from the newer pose.

class Pose:
	var t: float
	var at: Transform3D
	var velocity: Vector3
	var bytes: PackedByteArray

	func _init(time: float, place: Transform3D, speed: Vector3, data: PackedByteArray) -> void:
		t = time
		at = place
		velocity = speed
		bytes = data

var poses: Array[Pose] = []
## The result of `sample`.
var at := Transform3D.IDENTITY
var velocity := Vector3.ZERO
var bytes := PackedByteArray()


## One pose that holds at each time (a spawn, the start).
func reset(place: Transform3D, speed := Vector3.ZERO, data := PackedByteArray()) -> void:
	poses.assign([Pose.new(-INF, place, speed, data)])


func push(t: float, place: Transform3D, speed: Vector3, data: PackedByteArray) -> void:
	if poses.is_empty():
		poses.append(Pose.new(t, place, speed, data))
		return
	var last := poses[-1]
	if place.origin.distance_squared_to(last.at.origin) > 100.0:
		reset(place, speed, data)
		return
	if t <= last.t + 0.002:
		last.at = place
		last.velocity = speed
		last.bytes = data
		return
	if t - last.t > Track.HOLD_GAP:
		poses.append(Pose.new(t - Track.STEP, last.at, Vector3.ZERO, last.bytes))
	poses.append(Pose.new(t, place, speed, data))
	while poses.size() > Track.MOST:
		poses.pop_front()


## Writes the pose at the server time `time` to `at`, `velocity`, `bytes`. False: there is none yet.
func sample(time: float) -> bool:
	while poses.size() > 2 and poses[1].t <= time:
		poses.pop_front()
	if poses.is_empty():
		return false
	var a := poses[0]
	var b: Pose = poses[1] if poses.size() > 1 else null
	var hold: Pose = a if b == null or time <= a.t else b if time >= b.t else a if a.t == -INF else null
	if hold:
		at = hold.at
		velocity = Vector3.ZERO if b else hold.velocity
		bytes = hold.bytes
		return true
	var k := (time - a.t) / (b.t - a.t)
	at = Transform3D(Basis(a.at.basis.get_rotation_quaternion().slerp(b.at.basis.get_rotation_quaternion(), k)), a.at.origin.lerp(b.at.origin, k))
	velocity = a.velocity.lerp(b.velocity, k)
	bytes = b.bytes
	return true
