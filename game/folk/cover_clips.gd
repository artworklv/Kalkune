class_name CoverClips
extends RefCounted
## The clips of a person at a sandbag wall (#133): he kneels behind it, comes up, runs bent, carries and puts down a sack, kneels at a
## wounded person. The page makes them from the clips that a body has, by key poses and inverse kinematics: no file, no download.
##
## All in the space of the skeleton: the origin between the feet, the face to +z (the wall), +x to his left. The balls of the feet stay on
## their places of the clip `Idle`, so nobody slides when he kneels, rises or bends.

const RATE := 20.0                ## keys in 1 s
const STEP_MS := 4                ## of a frame for this work, at most
const KNEEL := 4.0                ## s of the loops
const RISE := 0.45
const LIFT := 1.2
const PUT := 1.9                  ## down (PUT_DOWN), then two pats
const PUT_DOWN := 1.1
const HELP := 2.5
const FLAT := 0.1                 ## m: the ankle of a foot on the ground
const PUTS: Array[float] = [0.2, 0.6, 1.0]      ## m: the bottom of the sack, SackPut0..2
const GRIP := Vector3(0.25, 0.07, 0.0)          ## m from the bottom middle of a sack to the left palm
const PALM := 0.085               ## m from the wrist to the middle of the palm
const BELLY := Vector3(0, 0.86, 0.33)           ## a carried sack
const NAMES: Array[StringName] = [&"CoverIdle", &"CoverRise", &"CoverRun", &"SackLift", &"SackCarry", &"SackPut0", &"SackPut1", &"SackPut2", &"LiftKneel"]
const LEGS: Array[StringName] = [&"CoverIdle", &"CoverRise", &"CoverRun"]      ## with a gun only the legs come from them

## A leg or an arm of the reference pose: two bones that bend in one plane.
class Limb:
	var bones: Array[int] = []        ## upper, lower, end
	var long: Array[float] = []
	var frames: Array[Basis] = []     ## of both bones: y along the bone, z to the side of the joint
	var turns: Array[Quaternion] = []

var _body: Bodies.Body
var _s: Skeleton3D
var _limbs: Dictionary[String, Limb] = {}
var _idle: Array[Quaternion] = []     ## the local turns of the clip `Idle` at 0
var _ball: Dictionary[String, Vector3] = {}
var _foot: Dictionary[String, Transform3D] = {}
var _keys: Array[PackedFloat32Array] = []
var _hips := PackedFloat32Array()
var _done: Dictionary[StringName, Animation] = {}
var _until := 0

static var _busy: Dictionary[String, bool] = {}


static func ready(body: Bodies.Body) -> bool:
	return body.library.has_animation(NAMES[-1])


## Makes the clips of a body in the pauses of the frames. More than one call does the work once.
static func make(body: Bodies.Body, tree: SceneTree) -> void:
	if ready(body) or _busy.has(body.key):
		return
	_busy[body.key] = true
	var maker := CoverClips.new(body)
	await maker._make_all(tree)
	_busy.erase(body.key)


func _init(body: Bodies.Body) -> void:
	_body = body
	_s = body.skeleton.duplicate()


func _make_all(tree: SceneTree) -> void:
	tree.root.add_child(_s)             # outside of the tree a skeleton does not renew its poses
	_until = Time.get_ticks_msec() + STEP_MS
	_read_limbs()
	for title in NAMES:
		await _clip(title, tree)
	for title in _done:
		_body.library.add_animation(title, _done[title])
		if title in LEGS:
			_body.library.add_animation(title + "_lower", _legs_of(_done[title]))
	_s.queue_free()


# ---------------------------------------------------------------- the skeleton

func _b(title: String) -> int:
	return _s.find_bone(title)


func _at(bone: int) -> Vector3:
	return _s.get_bone_global_pose(bone).origin


func _turn_of(bone: int) -> Quaternion:
	return _s.get_bone_global_pose(bone).basis.get_rotation_quaternion()


## The bone gets the turn `q` of the space of the skeleton.
func _set_turn(bone: int, q: Quaternion) -> void:
	_s.set_bone_pose_rotation(bone, (_turn_of(_s.get_bone_parent(bone)).inverse() * q).normalized())


func _sample(clip: StringName, t: float) -> void:
	_s.reset_bone_poses()
	var a := _body.library.get_animation(clip)
	for i in a.get_track_count():
		var bone := _s.find_bone(a.track_get_path(i).get_concatenated_subnames())
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D:
			_s.set_bone_pose_position(bone, a.position_track_interpolate(i, t))
		else:
			_s.set_bone_pose_rotation(bone, a.rotation_track_interpolate(i, t))


## y along the way, z to the side of `pole`.
static func _frame(way: Vector3, pole: Vector3) -> Basis:
	var y := way.normalized()
	var z := (pole - y * pole.dot(y)).normalized()
	return Basis(y.cross(z), y, z)


func _limb(key: String, titles: Array[String], pole := Vector3.ZERO) -> void:
	var l := Limb.new()
	for title in titles:
		l.bones.append(_b(title))
	var a := _at(l.bones[0])
	var b := _at(l.bones[1])
	var c := _at(l.bones[2])
	l.long = [a.distance_to(b), b.distance_to(c)]
	if pole == Vector3.ZERO:
		pole = b - (a + c) / 2.0
	l.frames = [_frame(b - a, pole), _frame(c - b, pole)]
	l.turns = [_turn_of(l.bones[0]), _turn_of(l.bones[1])]
	_limbs[key] = l


func _read_limbs() -> void:
	_sample(&"CrouchIdle", 0.0)
	for side: String in ["l", "r"]:
		_limb("leg_" + side, ["thigh_" + side, "calf_" + side, "foot_" + side])
	_s.reset_bone_poses()
	for side: String in ["l", "r"]:
		_limb("arm_" + side, ["upperarm_" + side, "lowerarm_" + side, "hand_" + side])
	_sample(&"Idle", 0.0)
	for i in _s.get_bone_count():
		_idle.append(_s.get_bone_pose_rotation(i))
	for side: String in ["l", "r"]:
		_ball[side] = _at(_b("ball_" + side))
		_foot[side] = _s.get_bone_global_pose(_b("foot_" + side))


## The end of the limb goes to `to`; its joint looks to `pole`.
func _reach(key: String, to: Vector3, pole: Vector3) -> void:
	var l := _limbs[key]
	var from := _at(l.bones[0])
	var a := l.long[0]
	var b := l.long[1]
	var way := to - from
	var d := clampf(way.length(), absf(a - b) + 0.01, a + b - 0.003)
	way = way.normalized()
	var along := (a * a + d * d - b * b) / (2.0 * d)
	var frame := _frame(way, pole)
	var joint := way * along + frame.z * sqrt(maxf(0.0, a * a - along * along))
	_set_turn(l.bones[0], (_frame(joint, frame.z) * l.frames[0].inverse()).get_rotation_quaternion() * l.turns[0])
	_set_turn(l.bones[1], (_frame(way * d - joint, frame.z) * l.frames[1].inverse()).get_rotation_quaternion() * l.turns[1])


# ---------------------------------------------------------------- a pose

## The hips at `at`, turned by `turn` (+ = to his right) and leaned ahead by `lean`.
func _put_hips(at: Vector3, turn: float, lean: float) -> void:
	var hips := _b("pelvis")
	var up := _s.get_bone_global_pose(_s.get_bone_parent(hips))
	_s.set_bone_pose_position(hips, up.affine_inverse() * at)
	_set_turn(hips, Quaternion(Vector3.UP, -turn) * Quaternion(Vector3.RIGHT, lean) * _s.get_bone_global_rest(hips).basis.get_rotation_quaternion())


## The foot stands on its ball; the heel goes up by `heel`.
func _stand(side: String, heel: float, pole: Vector3) -> void:
	var foot := _foot[side]
	var ball := _ball[side]
	var toe := Vector3(ball.x - foot.origin.x, 0, ball.z - foot.origin.z).normalized()
	var by := Quaternion(Vector3.UP.cross(toe), heel)
	_reach("leg_" + side, ball + by * (foot.origin - ball), pole)
	_set_turn(_b("foot_" + side), by * foot.basis.get_rotation_quaternion())
	_set_turn(_b("ball_" + side), Quaternion(Vector3.UP.cross(toe), heel * 0.1) * foot.basis.get_rotation_quaternion() * _idle[_b("ball_" + side)])


func _bend_spine(ahead: float, aside := 0.0) -> void:
	for title: String in ["spine_01", "spine_02", "spine_03"]:
		var bone := _b(title)
		_set_turn(bone, Quaternion(Vector3.RIGHT, ahead / 3.0) * Quaternion(Vector3.UP, aside / 3.0) * _turn_of(bone))


## The palm of a hand at `at`: `fingers` = their way, `palm` = what the palm looks at.
func _hand(side: String, at: Vector3, fingers: Vector3, palm: Vector3, elbow: Vector3) -> void:
	_reach("arm_" + side, at - fingers.normalized() * PALM, elbow)
	var hand := _b("hand_" + side)
	var rest := _s.get_bone_global_rest(hand)
	var middle := _s.get_bone_global_rest(_b("middle_01_" + side)).origin - rest.origin
	var across := _s.get_bone_global_rest(_b("index_01_" + side)).origin - _s.get_bone_global_rest(_b("pinky_01_" + side)).origin
	var inner := middle.cross(across) * (1.0 if side == "l" else -1.0)
	_set_turn(hand, (_frame(fingers, palm) * _frame(middle, inner).inverse()).get_rotation_quaternion() * rest.basis.get_rotation_quaternion())


func _look(nod: float) -> void:
	for title: String in ["neck_01", "head"]:
		var bone := _b(title)
		_set_turn(bone, Quaternion(Vector3.RIGHT, -nod / 2.0) * _turn_of(bone))


# ---------------------------------------------------------------- the poses of the clips

static func _wave(t: float, long: float, times := 1.0, part := 0.0) -> float:
	return sin(TAU * (times * t / long + part))


## `k` = 0: he kneels on the left knee, the left shoulder at the wall; 1 = he stands as in `Idle`.
func _kneel(k: float, t := 0.0) -> void:
	_sample(&"Idle", 0.0)
	var hips := _at(_b("pelvis"))
	var turn := _turn_of(_b("pelvis"))
	var poles: Dictionary[String, Vector3] = {}
	for side: String in ["l", "r"]:
		poles[side] = _at(_b("calf_" + side)) - (_at(_b("thigh_" + side)) + _at(_b("foot_" + side))) / 2.0
	var down := Vector3(0.10 + 0.008 * _wave(t, KNEEL, 1.0, 0.1), 0.215 + 0.004 * _wave(t, KNEEL, 2.0), 0.0)
	var way := down.lerp(hips, k)
	way.y += 0.05 * sin(PI * k)          # first the legs push, then the chest comes ahead
	_put_hips(way, 1.6 + 0.05 * _wave(t, KNEEL), (0.85 if _body.key == "m" else 1.02) + 0.025 * _wave(t, KNEEL, 2.0, 0.3))
	if k > 0.0:
		_set_turn(_b("pelvis"), _turn_of(_b("pelvis")).slerp(turn, k))
	_stand("l", lerpf(1.15, 0.0, k), Vector3(-1.0, 0.0, -0.6).lerp(poles.l.normalized(), k))
	_stand("r", 0.0, Vector3(-0.8, 0.9, 0.25).lerp(poles.r.normalized(), k))
	if k > 0.92:                         # the last part ends in the clip itself
		var into := smoothstep(0.92, 1.0, k)
		for title: String in Bodies.LOWER:
			var bone := _b(title)
			_s.set_bone_pose_rotation(bone, _s.get_bone_pose_rotation(bone).slerp(_idle[bone], into))


## The steps of `Jog` under a low back: the feet move as there.
func _run_bent(t: float) -> void:
	_sample(&"Jog", t)
	var hips := _at(_b("pelvis"))
	var feet: Dictionary[String, Transform3D] = {}
	var toes: Dictionary[String, Quaternion] = {}
	for side: String in ["l", "r"]:
		feet[side] = _s.get_bone_global_pose(_b("foot_" + side))
		toes[side] = _turn_of(_b("ball_" + side))
	_put_hips(Vector3(hips.x, hips.y - 0.43, hips.z - 0.14), 0.0, 1.22 if _body.key == "m" else 1.4)
	for side: String in ["l", "r"]:
		var foot := feet[side].origin      # low steps: on the ground as there, in the air a third as high
		foot.y = minf(foot.y, FLAT + (foot.y - FLAT) * 0.33)
		_reach("leg_" + side, foot, Vector3(0.12 if side == "l" else -0.12, 0.15, 1))
		_set_turn(_b("foot_" + side), feet[side].basis.get_rotation_quaternion())
		_set_turn(_b("ball_" + side), toes[side])


## Both hands at a sack whose bottom middle is at `sack`.
func _hold_sack(sack: Vector3) -> void:
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		_hand(side, sack + GRIP * Vector3(x, 1, 1), Vector3(-0.35 * x, -0.45, 1), Vector3(-x, 0.35, 0.1), Vector3(x, -0.6, -0.5))


## He stands on both feet and bends: `low` = how much the hips go down, 0..1.
func _labour(low: float, lean: float, bent: float, back := 0.0) -> void:
	_sample(&"Idle", 0.0)
	var hips := _at(_b("pelvis"))
	_put_hips(Vector3(hips.x, lerpf(hips.y - 0.02, 0.46, low), hips.z - 0.05 - back), 0.0, lean)
	_stand("l", 0.0, Vector3(0.35, 0.1, 1))
	_stand("r", 0.75 * low, Vector3(-0.55, 0.1, 1))
	_bend_spine(bent)
	_look(0.45 * (lean + bent))


## … and so far that both hands reach the sack.
func _bow_to(sack: Vector3, bow: Vector3, back: float) -> void:
	var least := 0.0
	var most := 1.0
	for i in 7:
		var more := 0.0 if i == 0 else (least + most) / 2.0
		_labour(minf(1.0, bow.x + 0.35 * more), bow.y + 0.6 * more, bow.z + 0.7 * more, back)
		var far := 0.0
		for side: String in ["l", "r"]:
			var wrist := sack + GRIP * Vector3(1.0 if side == "l" else -1.0, 1, 1) - Vector3(-0.35 if side == "l" else 0.35, -0.45, 1).normalized() * PALM
			far = maxf(far, _at(_b("upperarm_" + side)).distance_to(wrist))
		if far < _limbs.arm_l.long[0] + _limbs.arm_l.long[1] - 0.02:
			if i == 0:
				return
			most = more
		else:
			least = more


func _carry(t: float, long: float) -> void:
	_sample(&"Walk", t)
	_bend_spine(-0.14)
	_look(-0.1)
	_hold_sack(BELLY + Vector3(0, 0.012 * _wave(t, long, 2.0), 0))


## How deep he bends for a sack whose bottom is `y` m over the ground: [low, lean, bent].
static func _bow(y: float) -> Vector3:
	var k := clampf((BELLY.y - y) / BELLY.y, 0.0, 1.0)
	return Vector3(k * k, 0.08 + 0.75 * k, 0.75 * k)


func _lift(t: float) -> void:
	var k := smoothstep(0.0, 0.42, t / LIFT) - smoothstep(0.5, 1.0, t / LIFT)
	var sack := BELLY.lerp(Vector3(0, 0.05, 0.5), k)
	var bow := _bow(sack.y)
	_bow_to(sack, bow, 0.12 * k)
	if t / LIFT < 0.42:                # the hands go down open, then they have it
		var open := 0.10 * (1.0 - smoothstep(0.25, 0.42, t / LIFT))
		_open_hands(sack, open)
	else:
		_hold_sack(sack)


func _open_hands(sack: Vector3, open: float) -> void:
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		_hand(side, sack + (GRIP + Vector3(open, 0.5 * open, 0)) * Vector3(x, 1, 1), Vector3(-0.35 * x, -0.45, 1), Vector3(-x, 0.35, 0.1), Vector3(x, -0.6, -0.5))


func _put(t: float, height: float) -> void:
	var there := Vector3(0, height, 0.55)
	if t <= PUT_DOWN:
		var k := smoothstep(0.0, 0.92, t / PUT_DOWN)
		var sack := BELLY.lerp(there, k)
		sack.y += 0.16 * sin(PI * k) * clampf(height, 0.3, 1.0)
		var bow := _bow(minf(sack.y, BELLY.y))
		_bow_to(sack, bow, 0.10 * k * (1.0 - height))
		_hold_sack(sack)
		return
	# the right hand beats it flat twice, the left one holds it
	var u := (t - PUT_DOWN) / (PUT - PUT_DOWN)
	var bow := _bow(minf(height, BELLY.y))
	_bow_to(there, bow, 0.10 * (1.0 - height))
	var up := absf(sin(TAU * u)) * 0.17 * minf(1.0, 8.0 * u)
	_hand("r", there + Vector3(-0.08, 0.215 + up, 0.0).lerp(GRIP * Vector3(-1, 1, 1), 1.0 - smoothstep(0.0, 0.15, u)), Vector3(0.1, -0.2, 1), Vector3(0, -1, 0.1), Vector3(-1, 0.1, -0.5))
	_hand("l", there + GRIP, Vector3(-0.35, -0.45, 1), Vector3(-1, 0.35, 0.1), Vector3(1, -0.6, -0.5))


## On the right knee beside somebody who lies ahead; the hands work at him.
func _help(t: float) -> void:
	_sample(&"Idle", 0.0)
	var push := _wave(t, HELP, 2.0)
	_put_hips(Vector3(0.0, 0.40 + 0.008 * push, -0.10), 0.0, 0.42 + 0.03 * push)
	_stand("l", 0.0, Vector3(0.25, 0.6, 1))
	_stand("r", 1.1, Vector3(-0.15, -0.35, 1))
	_bend_spine(0.55 + 0.03 * push, 0.06 * _wave(t, HELP))
	_look(0.25)
	for side: String in ["l", "r"]:
		var x := 1.0 if side == "l" else -1.0
		var at := Vector3(0.10 * x + 0.03 * _wave(t, HELP, 1.0, 0.25), 0.20 + 0.035 * _wave(t, HELP, 2.0, 0.0 if x > 0.0 else 0.5), 0.52 + 0.05 * _wave(t, HELP, 1.0, 0.1 * x))
		_hand(side, at, Vector3(-0.3 * x, -0.55, 0.8), Vector3(-0.2 * x, -1, -0.2), Vector3(x, -0.1, -0.4))


# ---------------------------------------------------------------- the clips

func _clip(title: StringName, tree: SceneTree) -> void:
	var long := RISE
	var pose := func(t: float) -> void: _kneel(smoothstep(0.0, 1.0, t / RISE))
	match title:
		&"CoverIdle":
			long = KNEEL
			pose = func(t: float) -> void: _kneel(0.0, t)
		&"CoverRun":
			long = _body.library.get_animation(&"Jog").length
			pose = _run_bent
		&"SackCarry":
			long = _body.library.get_animation(&"Walk").length
			pose = _carry.bind(long)
		&"SackLift":
			long = LIFT
			pose = _lift
		&"SackPut0", &"SackPut1", &"SackPut2":
			long = PUT
			pose = _put.bind(PUTS[int(String(title)[-1])])
		&"LiftKneel":
			long = HELP
			pose = _help
	var count := roundi(long * RATE)
	_keys.clear()
	_keys.resize(_s.get_bone_count())
	_hips.clear()
	for i in count + 1:
		var t := long * i / count
		pose.call(t)
		_store(t)
		if Time.get_ticks_msec() > _until:
			await tree.process_frame
			_until = Time.get_ticks_msec() + STEP_MS
	_done[title] = _animation(long)


## The keys of `Animation`: time, ease, then the value.
func _store(t: float) -> void:
	var hips := _s.get_bone_pose_position(_b("pelvis"))
	_hips.append_array([t, 1.0, hips.x, hips.y, hips.z])
	for bone in _s.get_bone_count():
		var q := _s.get_bone_pose_rotation(bone)
		var n := _keys[bone].size()
		if n and Quaternion(_keys[bone][n - 4], _keys[bone][n - 3], _keys[bone][n - 2], _keys[bone][n - 1]).dot(q) < 0.0:
			q = -q
		_keys[bone].append_array([t, 1.0, q.x, q.y, q.z, q.w])


func _animation(long: float) -> Animation:
	var a := Animation.new()
	a.length = long
	a.loop_mode = Animation.LOOP_LINEAR
	var i := a.add_track(Animation.TYPE_POSITION_3D)
	a.track_set_path(i, ^"S:pelvis")
	a.set("tracks/%d/keys" % i, _hips.duplicate())
	for bone in _s.get_bone_count():
		if _s.get_bone_name(bone) == "Root":
			continue
		i = a.add_track(Animation.TYPE_ROTATION_3D)
		a.track_set_path(i, NodePath("S:" + _s.get_bone_name(bone)))
		a.track_set_interpolation_loop_wrap(i, false)
		var keys := _keys[bone]
		if _still(keys):
			keys = keys.slice(0, 6)
		a.set("tracks/%d/keys" % i, keys)
	return a


static func _still(keys: PackedFloat32Array) -> bool:
	for i in range(6, keys.size(), 6):
		for c in range(2, 6):
			if absf(keys[i + c] - keys[c]) > 1e-5:
				return false
	return true


static func _legs_of(from: Animation) -> Animation:
	var a: Animation = from.duplicate()
	for i in range(a.get_track_count() - 1, -1, -1):
		if String(a.track_get_path(i).get_concatenated_subnames()) not in Bodies.LOWER:
			a.remove_track(i)
	return a
