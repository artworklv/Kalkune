class_name ZombieRagdoll
extends Ragdoll
## The fall of a dead zombie: the capsules and joints of a dead player in the size of the zombie. The shader moves the skin with
## them, so the bones cost nothing here.

const LIMP := 10.0           ## s: then it lies still in any case

var _body: ZombieBody
var _home: Transform3D       ## of the body at its death
var _back: Transform3D
var _starts: Array[Transform3D] = []


func _init(body: ZombieBody, cause: Dictionary) -> void:
	_body = body
	_home = body.transform()
	_back = _home.affine_inverse()
	super(body, cause, body.parts)
	for p in body.parts:
		_starts.append(parts[p.part].transform.affine_inverse())
	body.frozen.resize(12 * body.parts.size())


func follow() -> void:
	if frozen:
		return
	var moves: Array[Transform3D] = []
	for i in _body.parts.size():
		moves.append(_back * parts[_body.parts[i].part].get_global_transform_interpolated() * _starts[i] * _home)
	_body.pose_parts(moves)


## Where the body lies now.
func middle() -> Vector3:
	return parts.pelvis.position


func age() -> float:
	return _age
