class_name Boards
extends RefCounted
## Things made of boards, as instances of one box in the material and the vertex form of the walls (`Sacks.alike`): one draw call for a thing and
## no new render pipeline. A list of boards is [Transform3D of a box with the side 1, tone] for each one.

const WOOD := 0.0                  ## tones of the cloth: 12 % darker or lighter for each 1
const DARK := -5.5
const INSIDE := -7.0
const WHITE := 13.0


static func node(sacks: Sacks, place: Transform3D, area: AABB) -> MultiMeshInstance3D:
	var points := PackedVector3Array()
	SquadStore._plank(points, Transform3D.IDENTITY, Vector3.ZERO, Vector3.ONE)
	var out := MultiMeshInstance3D.new()
	out.multimesh = MultiMesh.new()
	out.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	out.multimesh.use_custom_data = true
	out.multimesh.mesh = sacks.alike(points)
	out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	out.custom_aabb = area
	out.transform = place
	return out


static func fill(on: MultiMeshInstance3D, boards: Array[Array]) -> void:
	var all := PackedFloat32Array()
	for b in boards:
		all.append_array(WorksHeap.instance(b[0], Color(b[1], 0.0, 0.0, 0.0)))
	on.multimesh.instance_count = boards.size()
	on.multimesh.buffer = all


static func add(out: Array[Array], on: Transform3D, at: Vector3, size: Vector3, tone: float) -> void:
	out.append([on * Transform3D(Basis.from_scale(size), at), tone])
