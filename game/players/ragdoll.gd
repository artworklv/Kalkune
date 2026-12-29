class_name Ragdoll
extends Node3D
## A dead body: 11 capsules and their joints. The bones follow them. The pose of the death holds for a moment (the tone of
## the muscles), then the body goes limp.

## [parent, child, joint bone, kind, limit of each axis of a ball (rad, from the pose of the death)]
const JOINTS := [
	["pelvis", "chest", "spine_02", "ball", 0.5], ["chest", "head", "neck_01", "ball", 0.6],
	["chest", "upperarm_l", "upperarm_l", "ball", 1.5], ["chest", "upperarm_r", "upperarm_r", "ball", 1.5],
	["pelvis", "thigh_l", "thigh_l", "ball", 1.2], ["pelvis", "thigh_r", "thigh_r", "ball", 1.2],
	["upperarm_l", "lowerarm_l", "lowerarm_l", "elbow", 0.0], ["upperarm_r", "lowerarm_r", "lowerarm_r", "elbow", 0.0],
	["thigh_l", "calf_l", "calf_l", "knee", 0.0], ["thigh_r", "calf_r", "calf_r", "knee", 0.0],
]
## The capsule that moves each bone; parents first. Fingers and toes keep their pose.
const FOLLOWS := [
	["pelvis", "pelvis"], ["spine_01", "pelvis"], ["spine_02", "chest"], ["spine_03", "chest"], ["clavicle_l", "chest"], ["clavicle_r", "chest"],
	["neck_01", "head"], ["head", "head"], ["upperarm_l", "upperarm_l"], ["upperarm_r", "upperarm_r"], ["lowerarm_l", "lowerarm_l"],
	["lowerarm_r", "lowerarm_r"], ["hand_l", "lowerarm_l"], ["hand_r", "lowerarm_r"], ["thigh_l", "thigh_l"], ["thigh_r", "thigh_r"],
	["calf_l", "calf_l"], ["calf_r", "calf_r"], ["foot_l", "calf_l"], ["foot_r", "calf_r"], ["ball_l", "calf_l"], ["ball_r", "calf_r"],
]
const LAYER := 32
const MASK := 1 | 2 | Chassis.LAYER_SHELL          ## the world, the door leaves, the vehicles: their shells do not feel it
const TONE := 1.0                 ## s
const BLAST := 5.0                ## m
const BEND := 2.6                 ## rad: the most of a knee or an elbow

var frozen := false
var parts: Dictionary[String, RigidBody3D] = {}

var _actor: Object                    ## an Actor, or a body with the same functions (game/zombies/body.gd)
var _capsules: Array                 ## as Actor.BODY
var _age := 0.0
var _offsets: Array[Array] = []      ## [bone, body, the bone in the space of the body]
var _balls: Array[Array] = []


## `cause` = {part, point, way, w} of the killing shot, {blast: Vector3}, {push: Vector3} = its velocity after a vehicle hit it, or {}: a small push along the facing.
func _init(actor: Object, cause: Dictionary, capsules: Array = Actor.BODY) -> void:
	name = "Ragdoll"
	_actor = actor
	_capsules = capsules
	top_level = true
	var ends: Dictionary[String, PackedVector3Array] = {}
	for p: Dictionary in _capsules:
		var two: PackedVector3Array = actor.capsule(p)
		ends[p.part] = two
		var body := RigidBody3D.new()
		body.name = p.part
		body.mass = p.mass
		body.collision_layer = LAYER
		body.collision_mask = MASK
		body.continuous_cd = true
		body.linear_damp = 0.05
		body.angular_damp = 1.5
		body.physics_material_override = PhysicsMaterial.new()
		body.physics_material_override.friction = 0.9
		body.physics_material_override.bounce = 0.05
		body.position = (two[0] + two[1]) / 2.0
		body.linear_velocity = actor.velocity
		var shape := CapsuleShape3D.new()
		shape.radius = p.r
		shape.height = maxf(two[0].distance_to(two[1]) + p.r, 2.0 * p.r + 0.02)
		var node := CollisionShape3D.new()
		node.shape = shape
		var way := (two[1] - two[0]).normalized()
		if way != Vector3.ZERO:      # a cut can leave only the round end of a part: a ball has no direction
			node.basis = Basis(Quaternion(Vector3.UP, way))
		body.add_child(node)
		add_child(body)
		parts[p.part] = body
	for f: Array in FOLLOWS if actor is Actor else []:
		var body := parts[f[1]]
		_offsets.append([actor.bones[f[0]], body, body.transform.affine_inverse() * actor.bone_world(f[0])])
	for j: Array in JOINTS:
		if parts.has(j[0]) and parts.has(j[1]):      # a piece of a body has only some of them
			_join(j, ends)
	_push.call_deferred(cause)


func _join(j: Array, ends: Dictionary[String, PackedVector3Array]) -> void:
	var a := parts[j[0]]
	var b := parts[j[1]]
	var joint: Joint3D
	if j[3] == "ball":
		var ball := Generic6DOFJoint3D.new()
		for axis: String in ["x", "y", "z"]:
			ball.set("angular_limit_%s/enabled" % axis, true)
			ball.set("angular_limit_%s/lower_angle" % axis, -j[4])
			ball.set("angular_limit_%s/upper_angle" % axis, j[4])
		joint = ball
		_balls.append([a, b, 80.0 if j[1] == "chest" else 40.0])
	else:
		# the axis of the hinge: across the bend of the limb; of a straight limb: across the facing
		var u := (ends[j[0]][1] - ends[j[0]][0]).normalized()
		var v := (ends[j[1]][1] - ends[j[1]][0]).normalized()
		var axis := u.cross(v)
		var bend := u.angle_to(v)
		if axis.length_squared() < 0.03:
			# the elbow folds the forearm forward, the knee folds the shin back
			var ahead := Vector3(-sin(_actor.yaw), 0, -cos(_actor.yaw))
			axis = u.cross(ahead if j[3] == "elbow" else -ahead)
			if axis.is_zero_approx():      # a cut left no length above the joint: across the facing
				axis = Vector3(cos(_actor.yaw), 0, -sin(_actor.yaw))
			bend = 0.0
		var hinge := HingeJoint3D.new()
		hinge.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
		# Godot counts the angle of a hinge against its axis
		hinge.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, bend - BEND)
		hinge.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, bend)
		hinge.basis = Basis(Quaternion(Vector3.BACK, axis.normalized()))
		joint = hinge
	joint.position = _actor.joint(j[2])
	joint.exclude_nodes_from_collision = true
	add_child(joint)
	joint.node_a = NodePath("../" + a.name)
	joint.node_b = NodePath("../" + b.name)


func _push(cause: Dictionary) -> void:
	if cause.has("slide"):                 # a blade went through it: `slide` = m/s of the piece, `spin` = rad/s about its middle
		var middle := Vector3.ZERO
		for title in parts:
			middle += parts[title].position / parts.size()
		for title in parts:
			parts[title].linear_velocity += cause.slide + (cause.spin as Vector3).cross(parts[title].position - middle)
			parts[title].angular_velocity = cause.spin
	elif cause.has("blast"):
		for p: Dictionary in _capsules:
			var body := parts[p.part]
			var d := body.position.distance_to(cause.blast)
			if d < BLAST:
				var way: Vector3 = (body.position - cause.blast).normalized()
				body.apply_central_impulse((way * 120.0 + Vector3(0, 40, 0)) * (1.0 - d / BLAST) * p.mass / 22.0)
	elif cause.has("push"):                   # a vehicle: the legs go with the bumper, the head stays behind
		for p: Dictionary in _capsules:
			var low: bool = p.part.begins_with("calf") or p.part.begins_with("thigh")
			var push: Vector3 = cause.push
			parts[p.part].linear_velocity = Vector3(push.x, 0, push.z) * (1.3 if low else 0.9) + Vector3(0, push.y, 0)
	elif cause.has("part"):
		var body: RigidBody3D = parts.get(cause.part, parts.values()[0])
		body.apply_impulse(cause.way.normalized() * float(Guns.list[cause.w].get("push", 8.0) if cause.w < Guns.list.size() else 25.0), cause.point - body.global_position)
	elif parts.has("chest"):
		parts.chest.apply_central_impulse(Vector3(-sin(_actor.yaw), 0, -cos(_actor.yaw)) * 8.0)


func _physics_process(delta: float) -> void:
	if frozen:
		return
	_age += delta
	var tone := maxf(0.0, 1.0 - _age / TONE)
	if tone > 0.0:
		for j in _balls:
			var a: RigidBody3D = j[0]
			var b: RigidBody3D = j[1]
			var qa := a.global_basis.get_rotation_quaternion()
			var q := qa.inverse() * b.global_basis.get_rotation_quaternion()
			if q.w < 0.0:
				q = -q
			var error := qa * (Vector3(q.x, q.y, q.z) * 2.0)
			var torque: Vector3 = (error * -j[2] * tone - (b.angular_velocity - a.angular_velocity) * 4.0 * tone) * delta
			b.apply_torque_impulse(torque)
			a.apply_torque_impulse(-torque)
	elif _age > 15.0 or (_age > 1.5 and parts.values().all(func(p: RigidBody3D) -> bool: return p.sleeping)):
		freeze()


## The bones follow the capsules; the root of the actor goes with the pelvis, so that its bounds stay right.
func follow() -> void:
	if frozen:
		return
	_actor.global_position = parts.pelvis.get_global_transform_interpolated().origin - Vector3(0, 0.9, 0)
	var into: Transform3D = _actor.skeleton.global_transform.affine_inverse()
	for o in _offsets:
		_actor.skeleton.set_bone_global_pose(o[0], into * (o[1] as RigidBody3D).get_global_transform_interpolated() * o[2])


func freeze() -> void:
	if frozen:
		return
	follow()
	frozen = true
	for c in get_children():
		c.queue_free()
	parts.clear()
	_balls.clear()
	_offsets.clear()
