class_name ChainsawView
extends ThrowView
## The own hands with the chainsaw (#261): the left fist on the front handle, the right one on the rear handle or at the cord. The saw goes where
## `Chainsaw` says, the arms follow by 2-bone IK (ThrowView). All places are in the space of the view: +x right, +y up, -z ahead.

const FRONT := Vector3(-0.013, -0.034, -0.326)      ## the handles in the axes of the model (tools/chainsaw.py)
const REAR := Vector3(0.006, -0.094, 0.095)
const CORD := Vector3(-0.092, -0.118, -0.108)
const BAR := Vector3(0.05, -0.155, 0.0)             ## the line of the bar: the saw turns round it from an upright to a flat cut
## Where the right fist is, and pitch, yaw, roll. The saw goes from low right to the middle, so its side, both hands and what it cuts are in the view.
const IDLE_AT := Vector3(0.36, -0.285, -0.43)
const IDLE_TURN := Vector3(0.07, 0.62, -0.10)
const CUT_AT := Vector3(0.40, -0.275, -0.42)
const CUT_TURN := Vector3(0.265, 0.56, -0.04)
const PULL_AT := Vector3(0.38, -0.31, -0.46)
const PULL_TURN := Vector3(0.03, 0.78, -0.16)
const FILL_AT := Vector3(0.30, -0.40, -0.52)        ## while he fills the tank: it lies on its side, low
const FILL_TURN := Vector3(-0.12, 0.95, 0.75)
const LOW := 0.08                                   ## no fist comes higher than this: m down for each m ahead
const FIST_R := 0.045

var saw := Transform3D.IDENTITY      ## the model, in the axes of the camera
var thrust := 0.0                    ## m that the arms push it ahead, so the bar is in what it cuts
var hand := Vector3.ZERO             ## the right fist
var _time := 0.0
var _up := 0.0
var _flat := 0.0
var _at_cord := 0.0
var _fill := 0.0
var _jolt := Vector3.ZERO
var _jolt_v := Vector3.ZERO


static func pose(rear: Vector3, turn: Vector3, flat: float) -> Transform3D:
	var basis := Basis.from_euler(turn, EULER_ORDER_YXZ)
	var roll := Basis(Vector3.BACK, 0.5 * PI * flat)
	return Transform3D(basis * roll, rear - basis * REAR + basis * (BAR - roll * BAR))


## The front fist stays low, so the player sees what he cuts.
static func low(t: Transform3D) -> Transform3D:
	var p := t * FRONT
	t.origin.y -= maxf(0.0, p.y + FIST_R - LOW * p.z)
	return t


## The bar jumps: m/s.
func jolt(v: Vector3) -> void:
	_jolt_v += v


## `cut` 0..1 = he works with it, `flat` 0..1 = the bar lies, `pull` -1 = no pull, else 0..1 of it, `shake` = how much the engine moves it, `press` = the
## bar is in something that brakes it.
func show_saw(dt: float, cut: float, flat: float, pull: float, shake: float, press: float, fills := false) -> void:
	_fill = move_toward(_fill, 1.0 if fills else 0.0, dt / 0.45)
	_time += dt
	_up = lerpf(_up, cut, 1.0 - exp(-dt * 11.0))
	_flat = lerpf(_flat, flat, 1.0 - exp(-dt * 14.0))
	_at_cord = move_toward(_at_cord, 1.0 if pull >= 0.0 else 0.0, dt / 0.16)
	_jolt_v += (-170.0 * _jolt - 17.0 * _jolt_v) * dt
	_jolt += _jolt_v * dt
	var at := IDLE_AT.lerp(CUT_AT, _up).lerp(PULL_AT, smoothstep(0.0, 1.0, _at_cord))
	var turn := IDLE_TURN.lerp(CUT_TURN, _up).lerp(PULL_TURN, smoothstep(0.0, 1.0, _at_cord))
	at = at.lerp(FILL_AT, smoothstep(0.0, 1.0, _fill))
	turn = turn.lerp(FILL_TURN, smoothstep(0.0, 1.0, _fill))
	turn.x -= 0.055 * press
	at += Vector3(sin(_time * 0.9) * 0.002, sin(_time * 1.7) * 0.003, 0.0) * (1.0 - _up)
	at += Vector3(sin(_time * 151.0), cos(_time * 173.0), 0.6 * sin(_time * 131.0)) * 0.0038 * shake
	turn += Vector3(sin(_time * 143.0), 0.4 * sin(_time * 167.0), cos(_time * 127.0)) * 0.009 * shake
	at += Vector3(-0.05, 0.08, -0.02) * _flat
	at += _jolt + Vector3(-0.30, 0.10, -1.0) * thrust
	turn.x += _jolt.y * 2.2
	saw = low(pose(at, turn, _flat))
	var k := 0.0
	var cord := CORD
	if pull >= 0.0:      # the hand goes to the cord, pulls it far out, and lets it go back
		k = smoothstep(0.36, 0.62, pull) * (1.0 - smoothstep(0.72, 0.98, pull))
		cord = CORD + saw.basis.inverse() * Vector3(0.02, 0.20, 0.24) * k
		_jolt_v += Vector3(0.35, 0.5, 0.5) * dt * float(pull > 0.36 and pull < 0.62) * 10.0
	_dress(cord, k)


func _dress(cord: Vector3, k: float) -> void:
	hand = saw * REAR.lerp(cord, smoothstep(0.0, 1.0, _at_cord))
	var gun := _hands.gun
	if gun == null:
		return
	gun.transform = saw
	var handle := GunModels.part(gun, "cord")
	var rope := GunModels.part(gun, "rope")
	if handle and rope:
		handle.position = cord - CORD
		rope.visible = k > 0.01
		if rope.visible:
			var to := cord - CORD
			rope.transform = Transform3D(Basis.looking_at(-to.normalized(), Vector3.UP) * Basis.from_scale(Vector3(1, 1, to.length())), CORD)
	if _hands.arms == null:
		return
	var left := Pose.new()
	left.f = (saw.basis * Vector3(0.0, -0.30, -1.0)).normalized()
	left.p = left.f.cross(saw.basis.x).normalized()
	left.at = saw * FRONT - left.f * 0.088 - left.p * 0.032
	left.e = Vector3(-0.55, -1.0, 0.1)
	_reach("l", left, 1.0)
	_grasp("l")
	var right := Pose.new()
	var away := smoothstep(0.0, 1.0, _at_cord)
	var axis := -saw.basis.z
	right.f = (saw.basis * Vector3(-0.75, -0.55, -0.1)).normalized().slerp(Vector3(-0.75, 0.15, -0.6).normalized(), away)
	right.p = axis.cross(right.f).normalized().slerp(Vector3(-0.35, -0.85, 0.2).normalized(), away)
	right.p = (right.p - right.f * right.p.dot(right.f)).normalized()
	right.at = hand - right.f * 0.088 - right.p * 0.032
	right.e = Vector3(0.6, -1.0, 0.25)
	_reach("r", right, 1.0)
	_grasp("r")


## Both fists close as the right one round the grip of a gun.
func _grasp(s: String) -> void:
	var bones := _hands.skeleton()
	for title in FINGERS:
		var from := bones.find_bone("%s_r" % title.replace("index", "middle"))
		bones.set_bone_pose_rotation(bones.find_bone("%s_%s" % [title, s]), bones.get_bone_pose_rotation(from))
