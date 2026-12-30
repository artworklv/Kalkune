class_name KatanaView
extends ThrowView
## The own hands with the katana (#259): both fists on the handle, and the blade where the stroke has it. The arms follow by 2-bone IK
## (ThrowView); no clips. All places are in the space of the view: +x right, +y up, -z ahead.

## The blade in the axes of the model (tools/katana.py): +y to the point, -z the edge, 0 = the guard.
const LEAN := deg_to_rad(24.0)
const FIST := Vector3(0.0, -0.045, 0.045)
const GRIP := -0.055
const LEFT := -0.19                  ## the left fist on the handle
const LONG := 0.70
const CORE := Vector3(0.03, -0.26, -0.50)      ## the guard in the middle of a stroke
const LOW := 0.26
const NEAR := 0.32
const FIST_R := 0.05
const REST_U := Vector3(-0.34, 0.80, -0.50)
const REST_E := Vector3(-0.35, -0.45, -0.82)
const REST_AT := Vector3(0.13, -0.27, -0.40)
const BLOCK_U := Vector3(-0.93, 0.36, -0.08)
const BLOCK_E := Vector3(-0.25, 0.30, -0.92)
const BLOCK_AT := Vector3(0.24, -0.16, -0.42)

var blade := Transform3D.IDENTITY    ## the guard, in the axes of the camera
var steel: Node3D                    ## the parts of the model in the hands
var _was := Transform3D.IDENTITY     ## where the phase began
var _phase := ""
var _model := (Transform3D(Basis(Vector3.RIGHT, -LEAN), FIST) * Transform3D(Basis.IDENTITY, Vector3(0, -GRIP, 0))).affine_inverse()
var _time := 0.0


static func frame_of(u: Vector3, e: Vector3, at: Vector3) -> Transform3D:
	var y := u.normalized()
	var z := -(e - y * e.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


## The blade in the plane of the stroke `a`, turned by `angle` from the aim towards the way of the stroke. The point goes along the line
## through the dot; the fists stay low, so the player sees what he cuts.
static func on_way(a: float, angle: float) -> Transform3D:
	var way := Vector3(cos(a), sin(a), 0.0)
	var turn := clampf(angle, -1.45, 1.45)
	var ray := Vector3.FORWARD * cos(turn) + way * sin(turn)
	var at := CORE + Vector3(0.24 * sin(turn) * way.x, 0.05 * sin(turn) * way.y, 0.05 * (1.0 - cos(turn)))
	var u := (ray * 1.02 - at).normalized()
	at.y -= 0.17 * maxf(0.0, -u.y)           # it points down: the left fist is the higher one
	return frame_of(u, way * cos(turn) - Vector3.FORWARD * sin(turn), low(at, u))


## No fist comes nearer than NEAR (m) to the eye, or higher than the lower third of the view (LOW = down for each m ahead).
static func low(at: Vector3, u: Vector3) -> Vector3:
	for m: float in [GRIP, LEFT]:
		at.z -= maxf(0.0, at.z + u.z * m + NEAR)
	for m: float in [GRIP, LEFT]:
		var p := at + u * m
		at.y -= maxf(0.0, p.y + FIST_R - LOW * p.z)
	return at


static func _between(a: Transform3D, b: Transform3D, k: float) -> Transform3D:
	return Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), k)), a.origin.lerp(b.origin, k))


## The hands go to `phase`: idle, charge, sweep, back, block. `a` = the angle of the stroke, `k` = 0..1 of the phase, `half` = half of the sweep.
func show_blade(phase_: String, a: float, k: float, half: float, dt: float) -> void:
	_time += dt
	if phase_ != _phase:
		_phase = phase_
		_was = blade
	var rest := frame_of(REST_U, REST_E, REST_AT)
	var drawn := on_way(a, -half - 1.05)
	match phase_:
		"charge":
			# it follows the line on the screen while the mouse draws it
			blade = _between(blade, drawn, 1.0 - exp(-dt * (13.0 if k < 1.0 else 22.0)))
			if k >= 1.0:
				blade.origin += Vector3(sin(_time * 47.0), cos(_time * 53.0), 0.0) * 0.0012      # he holds a heavy cut
		"sweep":
			var angle := lerpf(-half - 1.05, half + 0.55, k)
			blade = _between(_was, on_way(a, angle), smoothstep(0.0, 0.18, k))
		"back":
			blade = _between(_was, rest, smoothstep(0.0, 1.0, k))
		"block":
			blade = _between(_was, frame_of(BLOCK_U, BLOCK_E, BLOCK_AT), smoothstep(0.0, 1.0, minf(1.0, k * 4.0)))
		_:
			blade = _between(blade, rest, 1.0 - exp(-dt * 10.0))
	_dress()


## After FirstPerson.update: the arms and the model go to `blade`.
func _dress() -> void:
	blade.origin = low(blade.origin, blade.basis.y)
	if _hands.gun == null:
		return
	_hands.gun.transform = blade * _model
	if _hands.arms == null:
		return
	for s: String in ["r", "l"]:
		var pose := Pose.new()
		var u := blade.basis.y
		# the knuckles look ahead and up, so the wrist and the arm are under the handle and not before the eye; the thumb looks to the guard
		var ahead := Vector3(0.12 if s == "l" else -0.12, 0.55, -1.0)
		pose.f = (ahead - u * ahead.dot(u)).normalized()
		pose.p = u.cross(pose.f) if s == "r" else pose.f.cross(u)
		pose.at = blade * Vector3(0, GRIP if s == "r" else LEFT, 0) - pose.f * 0.088 - pose.p * 0.032
		pose.e = Vector3(0.45, -1.0, 0.1) if s == "r" else Vector3(-0.45, -1.0, 0.1)
		_reach(s, pose, 1.0)
		_grasp(s)


## Both fists close as the right one round the grip of the pistol; the forefinger, which was at the trigger, goes with the others.
func _grasp(s: String) -> void:
	var bones := _hands.skeleton()
	for title in FINGERS:
		var from := bones.find_bone("%s_r" % title.replace("index", "middle"))
		bones.set_bone_pose_rotation(bones.find_bone("%s_%s" % [title, s]), bones.get_bone_pose_rotation(from))


## The point of the blade and a place `m` over the guard, in the axes of the camera.
func along(m: float) -> Vector3:
	return _hands.transform * (blade * Vector3(0, m, 0))
