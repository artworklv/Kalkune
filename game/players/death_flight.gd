class_name DeathFlight
extends RefCounted
## The view after the own death, in the manner of GTA V: the camera leaves the body, looks down at it, goes up over the
## roofs, flies to the place of the respawn and comes down into the eyes of the new body. The server tells the place at
## the death (`next`); without it the camera waits over the body.

const TOTAL := 5.0          ## s from the death to the respawn, as on the server
const OVER := 1.3           ## s after the death: the camera is over the body
const HIGH := 2.4
const DOWN := 3.8
const OVER_BODY := 3.2      ## m, less under a ceiling
const LOW := 55.0           ## m over the higher of the two places: grows with the way
const TOP := 200.0
const STEEP := -1.5         ## rad: the look down
const CUT := 0.18           ## s: the light round the cut from a room to the air over the roof
const EYE := 1.63
const SWING := 0.8          ## s: from the way to one place onto the way to another

## The result of `at`.
var position := Vector3.ZERO
var yaw := 0.0
var pitch := 0.0
var gray := 0.0
var flash := 0.0

var _from: Vector3
var _yaw: float
var _pitch: float
var _over: float
var _roof: float
var _to := Vector3.INF
var _to_yaw: float
var _was := Vector3.INF     ## the end of the way before the last `aim`
var _was_yaw := 0.0
var _aimed := -INF
var _t := 0.0


## `room` = the free height over the eye (m); `roof` = the height over which the sky is free, NAN = the body lies under the sky.
func _init(eye: Vector3, turn: float, nod: float, room: float, roof: float) -> void:
	_from = eye
	_yaw = turn
	_to_yaw = turn
	_pitch = nod
	_over = eye.y + clampf(room - 0.3, 0.0, OVER_BODY)
	_roof = roof


## The place of the respawn (the feet) and its look. A second one turns the camera on its way.
func aim(feet: Vector3, turn: float) -> void:
	if _to.is_finite():
		_was_yaw = lerpf(_was_yaw, _to_yaw, _swing())
		_was = _was.lerp(_to, _swing()) if _was.is_finite() else _to
		_aimed = _t
	_to = feet + Vector3(0, EYE, 0)
	_to_yaw = _yaw + wrapf(turn - _yaw, -PI, PI)


func _swing() -> float:
	return smoothstep(_aimed, _aimed + SWING, _t) if _was.is_finite() else 1.0


func at(t: float) -> void:
	_t = t
	var known := _to.is_finite()
	var end := _from if not known else _was.lerp(_to, _swing()) if _was.is_finite() else _to
	var inside := not is_nan(_roof)
	var way := Vector2(end.x - _from.x, end.z - _from.z).length()
	var top := maxf(maxf(_from.y, end.y), _roof if inside else -INF) + clampf(LOW + 0.12 * way, LOW, TOP)
	var go := smoothstep(HIGH - 0.4, DOWN + 0.4, t) if known else 0.0
	var down := smoothstep(DOWN, TOTAL, t) if known else 0.0
	# the way up starts slowly at the body, or over the roof after the cut
	var y := lerpf(_from.y, _over, smoothstep(0.0, OVER, t)) if t < OVER else lerpf(_roof + 2.0 if inside else _over, top, smoothstep(OVER, HIGH + 0.3, t))
	position = Vector3(lerpf(_from.x, end.x, go), lerpf(y, end.y, down), lerpf(_from.z, end.z, go))
	pitch = lerpf(lerpf(_pitch, STEEP, smoothstep(0.0, OVER * 0.8, t)), 0.0, smoothstep(TOTAL - 0.8, TOTAL, t) if known else 0.0)
	yaw = lerpf(_yaw, lerpf(_was_yaw, _to_yaw, _swing()), smoothstep(HIGH, TOTAL, t))
	gray = smoothstep(0.0, 0.5, t) * (1.0 - (smoothstep(DOWN, TOTAL, t) if known else 0.0))
	flash = maxf(0.0, 1.0 - absf(t - OVER) / CUT) if inside else 0.0
