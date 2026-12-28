extends Node3D
## The sacks in the light of the game, for the pictures of tools/sacks.mjs. No module: #124 draws the walls of the players.

const ROW := 0.18
## The places of the 24 sacks along the wall in each row, m. A sack at one of ACROSS lies across the wall: so no row ends over the air,
## and no joint lies over a joint.
const ROWS: Array[Array] = [[-0.75, -0.25, 0.25, 0.75], [-0.88, -0.5, 0.0, 0.5, 0.88], [-0.75, -0.25, 0.25, 0.75], [-0.88, -0.5, 0.0, 0.5, 0.88], [-0.64, -0.25, 0.25, 0.64], [-0.33, 0.19]]
const ACROSS: Array[float] = [-0.88, 0.88, -0.64, 0.64]

var sacks: Sacks
var _world: World


## `what`: "sacks" = the 4 shapes, "wall" = 24 sacks with a free end, "pieces" = each piece in each stage from far,
## "straight" .. = the stages of one piece. `level` = 0 or 1.
## They stand round `at` (`turn` = the yaw of their front), on the ground.
func show_at(world: World, what: String, at: Vector3, turn: float, level := 0) -> void:
	_world = world
	if get_parent() == null:
		world.add_child(self)
	for child in get_children():
		child.queue_free()
	if sacks == null:
		sacks = await Sacks.open(get_tree())
	global_transform = Transform3D(Basis(Vector3.UP, turn), at)
	match what:
		"sacks":
			for shape in 4:
				for dirty in 2:
					_put(sacks.sack(shape, level), [_stand(Vector3(-1.2 + 0.8 * shape, 0, -0.9 * dirty))], [Color(0, 0.9 * dirty, 0, 0.9 * dirty)])
		"wall":
			_wall(level)
		"pieces":
			for kind in 4:
				for stage in 5:
					_piece(kind, stage, 3.0 * kind)
		_:
			for stage in 5:
				_piece(Sacks.KINDS.find(what), stage, 0.0)


func _piece(kind: int, stage: int, z: float) -> void:
	_put(sacks.piece(kind, stage), [_stand(Vector3(2.7 * (stage - 2), 0, z))], [Color(0, 0.5, 0, 0.2 * stage)])


## The two ends of the top row hang down.
func _wall(level: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 24
	var ground := _stand(Vector3.ZERO).origin.y
	var places: Dictionary[int, Array] = {}
	for row in 6:
		for x: float in ROWS[row]:
			var end := row == 5
			var across := x in ACROSS
			var shape := 2 if end else (1 if across or rng.randf() < 0.2 else 0)
			var pose := Basis(Vector3.UP, rng.randf_range(-0.07, 0.07) + (PI if (x < 0.0 if end else rng.randf() < 0.5) else 0.0) + (PI / 2.0 if across else 0.0)) * Basis(Vector3.BACK, rng.randf_range(-0.035, 0.035))
			var one := Transform3D(pose, Vector3(x, ground + ROW * row, rng.randf_range(-0.02, 0.02)))
			var four := Color(rng.randf_range(-1, 1), 0.8 if row == 0 else 0.0, 0.8 if row == 5 else 0.0, rng.randf() * 0.7)
			places.get_or_add(shape, []).append([one, four])
	for shape in places:
		_put(sacks.sack(shape, level), places[shape].map(func(p: Array) -> Transform3D: return p[0]), places[shape].map(func(p: Array) -> Color: return p[1]))


func count() -> int:
	var n := 0
	for child: MultiMeshInstance3D in get_children():
		if not child.is_queued_for_deletion():
			n += child.multimesh.instance_count
	return n


func _stand(place: Vector3) -> Transform3D:
	var from := to_global(place) + Vector3.UP * 3.0
	var hit := _world.ray(from, from + Vector3.DOWN * 8.0)
	return Transform3D(Basis.IDENTITY, to_local(hit.position) if hit else place)


func _put(mesh: Mesh, poses: Array, fours: Array) -> void:
	var node := MultiMeshInstance3D.new()
	node.multimesh = MultiMesh.new()
	node.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	node.multimesh.use_custom_data = true
	node.multimesh.mesh = mesh
	node.multimesh.instance_count = poses.size()
	for i in poses.size():
		node.multimesh.set_instance_transform(i, poses[i])
		node.multimesh.set_instance_custom_data(i, fours[i])
	add_child(node)
