class_name VaultView
extends ThrowView
## The own hands at a vault over a low fence: the gun goes aside in the right hand, the left hand lies on the top of the fence until the body is over it.

const ASIDE := 0.36               ## how far the gun goes down and aside (1 = under the view)
const PLANT := Vector2(0.1, 0.27)      ## parts of the time: the hand leaves the gun, it lies on the top …
const LEAVE := Vector2(0.52, 0.88)     ## … it lets go, it is on the gun
const GUN_UP := Vector2(0.62, 1.0)
const PALM := 0.01                ## m from the top to the wrist
const SEEN := Vector2(-0.4, -0.66)     ## the hand stays before the eye and in the picture: the most z (m), the least y as a part of the depth

var _top := Vector3.ZERO          ## the place of the hand (world)
var _out := Vector3.FORWARD
var _time := 0.6
var _plant := Pose.new()


func begin(top: Vector3, out: Vector3, time: float) -> void:
	_top = top
	_out = out
	_time = time
	if _hands.arms:
		var bones := _hands.skeleton()
		_clean.clear()
		for i in bones.get_bone_count():
			_clean.append(bones.get_bone_pose(i))
	_go("draw")


func cancel(_now := false) -> void:
	if active:
		_end()


func update(dt: float) -> void:
	if not active:
		return
	_t += dt
	var u := _t / _time
	if u >= 1.0:
		_end()
		return
	var on := _ease(u / 0.08) * (1.0 - _ease((u - 0.92) / 0.08))
	_gun_k = ASIDE * _ease(u / 0.25) * (1.0 - _ease((u - GUN_UP.x) / (GUN_UP.y - GUN_UP.x)))
	_hands.throwing = true
	_on_gun("r", _gun.r)                # the right one first: its wrist is the pivot
	_on_gun("l", _gun.l)
	var here := _hands.get_global_transform_interpolated().affine_inverse()
	_plant.at = here * (_top + Vector3(0, PALM, 0) - _out * 0.05)
	_plant.at.z = minf(_plant.at.z, SEEN.x)
	_plant.at.y = maxf(_plant.at.y, _plant.at.z * -SEEN.y)
	_plant.f = here.basis * (_out + Vector3(0, -0.1, 0))
	_plant.p = here.basis * Vector3.DOWN
	_plant.e = here.basis * (Vector3(_out.z, 0, -_out.x) * 0.8 + Vector3(0, -0.5, 0))
	_plant.o = 0.8
	var l: Pose = _now.l
	l.mix(_gun.l, _plant, _ease((u - PLANT.x) / (PLANT.y - PLANT.x)) * (1.0 - _ease((u - LEAVE.x) / (LEAVE.y - LEAVE.x))))
	if _hands.arms:
		_reach("r", _gun.r, on)
		_reach("l", l, on)
		_fingers("l", {}, 0.0, l.o * on)
	_hands.lower_gun(_pivot, _gun_k, on)
