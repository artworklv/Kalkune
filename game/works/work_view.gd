class_name WorkView
extends ThrowView
## The own hands at a wall: the gun goes down, and while the player works they take a sack, put it down and press it flat, 0.25 s each (one
## sack of the server). The arms move as in a throw (ThrowView): keys in the space of the view, no clips.

signal stroke(title: String)      ## take, put, press: the sounds

const PART := 0.25
const AWAY := 0.4                 ## s: the gun is back
const LOW_L := {"at": Vector3(-0.2, -0.62, -0.3), "f": Vector3(0.1, -0.2, -1), "p": Vector3(0.6, -0.8, 0), "e": Vector3(-0.8, -1, 0.3), "o": 0.5}
const LOW_R := {"at": Vector3(0.2, -0.62, -0.3), "f": Vector3(-0.1, -0.2, -1), "p": Vector3(-0.6, -0.8, 0), "e": Vector3(0.8, -1, 0.3), "o": 0.5}
## A round: to the sack (low, at the right), with it to the wall, down, two pats.
const ROUND_L: Array[Array] = [
	[0.0, {"at": Vector3(-0.13, -0.36, -0.5), "f": Vector3(0.25, -0.25, -0.95), "p": Vector3(0.2, -1, 0), "e": Vector3(-0.8, -0.8, 0.3), "o": 0.8}],
	[0.16, {"at": Vector3(-0.1, -0.5, -0.42), "f": Vector3(0.1, -0.6, -0.8), "p": Vector3(0.95, 0.1, 0.1), "o": 0.4}],
	[0.25, {"at": Vector3(-0.12, -0.44, -0.44), "f": Vector3(0.1, -0.45, -0.9), "p": Vector3(0.95, 0.2, 0.1)}],
	[0.38, {"at": Vector3(-0.24, -0.27, -0.54), "f": Vector3(0.15, -0.25, -0.95), "p": Vector3(0.95, 0.2, 0.1)}],
	[0.5, {"at": Vector3(-0.24, -0.35, -0.6), "f": Vector3(0.2, -0.3, -0.95), "p": Vector3(0.9, -0.3, 0.1)}],
	[0.57, {"at": Vector3(-0.13, -0.25, -0.56), "f": Vector3(0.25, 0.0, -0.95), "p": Vector3(0.15, -1, 0), "o": 0.9}],
	[0.64, {"at": Vector3(-0.13, -0.33, -0.58), "f": Vector3(0.25, -0.15, -0.95), "p": Vector3(0.15, -1, 0)}],
	[0.75, {"at": Vector3(-0.13, -0.36, -0.5), "f": Vector3(0.25, -0.25, -0.95), "p": Vector3(0.2, -1, 0), "o": 0.8}]]
const SHOWS := Vector2(0.14, 0.52)      ## s of a round with the sack in the hands

var works := false                ## the use key is down
var _sack: Node3D
var _part_was := -1
var _weight := 0.0                ## 0 = the hands hang low, 1 = in the round
var _round_l: Array[Pose]
var _round_r: Array[Pose]
var _rest_l := Pose.new()
var _rest_r := Pose.new()


func _init(hands: FirstPerson, data: Dictionary) -> void:
	super(hands, data)
	var mirrored: Array[Array] = []
	for row in ROUND_L:
		var key: Dictionary = row[1].duplicate()
		for part: String in ["at", "f", "p", "e"]:
			if key.has(part):
				key[part] = key[part] * Vector3(-1, 1, 1)
		mirrored.append([row[0], key])
	_round_l = _ready_keys(ROUND_L, "l", Vector3.ZERO)
	_round_r = _ready_keys(mirrored, "r", Vector3.ZERO)
	_rest_l = _ready_keys([[0.0, LOW_L]] as Array[Array], "l", Vector3.ZERO)[0]
	_rest_r = _ready_keys([[0.0, LOW_R]] as Array[Array], "r", Vector3.ZERO)[0]


## The gun goes down. `mesh` = the sack in the hands, or null while the models load.
func begin(mesh: Mesh) -> void:
	if mesh == null and _sack:
		_sack.queue_free()
		_sack = null
	if mesh and _sack == null:
		var node := MultiMeshInstance3D.new()      # one sack, drawn with the pipeline of the walls
		node.multimesh = MultiMesh.new()
		node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		node.multimesh.use_custom_data = true
		node.multimesh.mesh = mesh
		node.multimesh.instance_count = 1
		node.multimesh.set_instance_transform(0, Transform3D.IDENTITY)
		node.multimesh.set_instance_custom_data(0, Color(0, 0, 0, 0))
		node.layers = GunModels.LAYER_OWN
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.visible = false
		_hands.add_child(node)
		_sack = node
	if active and phase != "return":
		return
	if not active and _hands.arms:
		var bones := _hands.skeleton()
		_clean.clear()
		for i in bones.get_bone_count():
			_clean.append(bones.get_bone_pose(i))
	_weight = 0.0
	_go("draw")


func cancel(now := false) -> void:
	works = false
	if not active:
		return
	if now:
		_end()
	elif phase != "return":
		_go("return")


func _end() -> void:
	if _sack:
		_sack.queue_free()
		_sack = null
	super()


func update(dt: float) -> void:
	if not active:
		return
	_clock += dt
	_t += dt
	if phase == "draw" and _t >= GUN_GONE:
		_go("hold")
	if phase == "return" and _t >= AWAY:
		_end()
		return
	_gun_k = 1.0 if _hands.gun == null or phase == "hold" else (_t / GUN_GONE) ** 1.7 if phase == "draw" else (1.0 - _t / AWAY) ** 1.5
	_hands.throwing = true
	_on_gun("l", _gun.l)
	_on_gun("r", _gun.r)
	var l: Pose = _now.l
	var r: Pose = _now.r
	var on := 1.0
	match phase:
		"draw":
			var k := _ease(_t / GUN_GONE)
			l.mix(_gun.l, _rest_l, k)
			r.mix(_gun.r, _rest_r, k)
			on = _ease(_t / 0.09)
		"hold":
			if works and _weight == 0.0:
				_t = 0.0
				_part_was = -1
			_weight = move_toward(_weight, 1.0 if works else 0.0, dt / 0.12)
			var at := fmod(_t, 3.0 * PART)
			_along(_round_l, at, l)
			_along(_round_r, at, r)
			l.mix(_rest_l, l, _ease(_weight))
			r.mix(_rest_r, r, _ease(_weight))
			var part := int(at / PART)
			if works and part != _part_was:
				_part_was = part
				stroke.emit(["take", "put", "press"][part])
			if _sack:
				_sack.visible = _weight > 0.9 and at > SHOWS.x and at < SHOWS.y
		"return":
			if _sack:
				_sack.visible = false
			var k := _ease(_t / AWAY)
			l.mix(_from.l, _gun.l, k)
			r.mix(_from.r, _gun.r, k)
			on = 1.0 - _ease((_t / AWAY - 0.75) / 0.25)
	if _hands.arms:
		for s: String in ["l", "r"]:
			_reach(s, _now[s], on)
			_open(s, _now[s].o * on)
	_hands.lower_gun(_pivot, _gun_k, on)
	if _sack and _sack.visible:
		var middle := (l.at + r.at) / 2.0
		_sack.transform = Transform3D(Basis(Vector3.RIGHT, 0.25), middle + Vector3(0, -0.12, -0.12))


## The local turns of a finger are the same in both hands of this skeleton.
func _open(s: String, o: float) -> void:
	var bones := _hands.skeleton()
	for title in FINGERS:
		var bone := bones.find_bone("%s_%s" % [title, s])
		bones.set_bone_pose_rotation(bone, bones.get_bone_pose_rotation(bone).slerp(_quat(_body().open[title + "_l"]), clampf(o, 0.0, 1.0)))
