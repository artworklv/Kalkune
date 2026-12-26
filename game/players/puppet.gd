class_name Puppet
extends Node3D
## A skeleton with the meshes of one look. Any number of clips play at the same time with weights; a bone gets the mean of
## the clips that move it, by their weights. So a clip with the weight `over(k)` over a base of weight 1 has the part k.
## The origin is between the feet, the face looks to +z.

## One clip on its way.
class Act:
	var clip: StringName
	var length: float
	var time := 0.0
	var speed := 1.0
	var weight := 0.0
	var once := false
	var gone := false

	func step(delta: float) -> void:
		time += delta * speed
		time = clampf(time, 0.0, length) if once else fposmod(time, length)

## The root of the animation tree: the native code mixes, this gives it the list.
class Mix extends AnimationRootNode:
	var acts: Array[Act] = []

	func _process(_time: float, _seek: bool, _external: bool, _test_only: bool) -> float:
		for a in acts:
			if a.weight > 0.0:
				blend_animation(a.clip, a.time, 0.0, true, true, a.weight)
		return 1e6

const BOUNDS := AABB(Vector3(-1.6, -0.7, -1.6), Vector3(3.2, 3.2, 3.2))      ## each pose is in it

var body: Bodies.Body
var skeleton: Skeleton3D
var meshes: Dictionary[String, MeshInstance3D] = {}
var bones: Dictionary[String, int] = {}

var _mix := Mix.new()
var _tree := AnimationTree.new()


static func over(k: float) -> float:
	return 1e4 if k > 0.9999 else k / (1.0 - k)


static func ease_in_out(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)


func _init(from: Bodies.Body, names: Array) -> void:
	body = from
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	skeleton = from.skeleton.duplicate()
	add_child(skeleton)
	for i in skeleton.get_bone_count():
		bones[skeleton.get_bone_name(i)] = i
	for title: String in names:
		var m := MeshInstance3D.new()
		m.name = title
		m.mesh = from.meshes[title]
		m.skin = from.skin
		m.custom_aabb = BOUNDS
		skeleton.add_child(m)
		m.skeleton = NodePath("..")
		meshes[title] = m
	var player := AnimationPlayer.new()
	player.name = "Clips"
	player.add_animation_library("", from.library)
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	add_child(player)
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.deterministic = false
	_tree.tree_root = _mix
	_tree.anim_player = NodePath("../Clips")
	_tree.active = true
	add_child(_tree)


func has_clip(clip: StringName) -> bool:
	return body.library.has_animation(clip)


## Starts a clip with the weight 0.
func play(clip: StringName, once := false, weight := 0.0) -> Act:
	var a := Act.new()
	a.clip = clip
	a.length = body.library.get_animation(clip).length
	a.once = once
	a.weight = weight
	_mix.acts.append(a)
	return a


func stop(act: Act) -> void:
	if act:
		act.gone = true
		_mix.acts.erase(act)


func stop_all() -> void:
	for a in _mix.acts:
		a.gone = true
	_mix.acts.clear()


## The clocks go on by `delta`, then the bones get the mean of the clips.
func advance(delta: float) -> void:
	for a in _mix.acts:
		a.step(delta)
	_tree.advance(maxf(delta, 0.0001))


## The pose of a bone in the space of the skeleton.
func bone_pose(bone: int) -> Transform3D:
	return skeleton.get_bone_global_pose(bone)


func bone_world(bone: String) -> Transform3D:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bones[bone])


## Turns a bone by the rotation `q` of the space of the skeleton.
func turn(bone: int, q: Quaternion) -> void:
	var up := skeleton.get_bone_global_pose(skeleton.get_bone_parent(bone)).basis.get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(bone, up.inverse() * q * up * skeleton.get_bone_pose_rotation(bone))
