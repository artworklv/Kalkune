extends RefCounted
## The legs of the bot: they move the player only with his keys and the turn of his head.

const STEP := 4              ## frames between two looks at the way
const STUCK := 0.05          ## m in one look: he stands still
const STOP := 0.45           ## m: how far he slides after the key

var track: Array[Array] = []          ## [x, z] each 1.5 m
var deepest := Callable()             ## (x, z) -> the height under which he fell through the ground
var fell := false                     ## he did, and stays there until `place`

var _tree: SceneTree
var _player: Player


func _init(tree: SceneTree, player: Player) -> void:
	_tree = tree
	_player = player


static func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func frames(n: int) -> void:
	for i in n:
		await _tree.physics_frame
		if deepest.is_valid() and not fell and _player.position.y < deepest.call(_player.position.x, _player.position.z):
			fell = true
	var p := _player.position
	if track.is_empty() or Vector2(p.x - track[-1][0], p.z - track[-1][1]).length() > 1.5:
		track.append([snappedf(p.x, 0.1), snappedf(p.z, 0.1)])


func place(feet: Vector3, turn := 0.0) -> void:
	_player.keys.clear()
	_player.place(feet, turn)
	_player.pitch = 0.0
	fell = false
	await frames(20)


func face(to: Vector3) -> void:
	_player.yaw = atan2(_player.position.x - to.x, _player.position.z - to.z)
	_player.pitch = 0.0


## Turns the eye to a point.
func look(at: Vector3) -> void:
	for i in 2:
		var d := at - _player.camera.global_position
		_player.yaw = atan2(-d.x, -d.z)
		_player.pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.5, 1.5)
		await frames(2)


## Goes straight to a point, and a step aside when something stops him. True when he came within `near` m or `there` (a test of
## his feet) says so.
func walk(to: Vector3, near := 0.45, seconds := 9.0, run := false, there := Callable()) -> bool:
	var still := 0
	var side: StringName = &"left"
	_player.keys[&"sprint"] = run
	for i in int(seconds * 60.0 / STEP):
		if fell:
			break
		var from := _player.position
		if flat(from, to) < near or (there.is_valid() and there.call(from)):
			_player.keys.clear()
			return true
		_player.keys[&"forward"] = true
		face(to)
		await frames(STEP)
		still = still + 1 if flat(from, _player.position) < STUCK else 0
		if still >= 8:
			_player.keys[side] = true
			await frames(27)
			_player.keys.erase(side)
			side = &"right" if side == &"left" else &"left"
			still = 0
	_player.keys.clear()
	return false


## Walks along a way of way.gd as a person: he looks some steps ahead and does not go back to a point that he passed.
## `stop` (points, the number of the nearest) may open a gate on the way and says true when the way is another one now.
func follow(way: RefCounted, points: PackedVector3Array, stop := Callable()) -> bool:
	var end := points[-1]
	var at := 0
	var still := 0
	for i in int(points.size() * 0.4 + 200):
		var p := _player.position
		if fell or (stop.is_valid() and await stop.call(points, at)):
			break
		if flat(p, end) < STOP:
			_player.keys.clear()
			await frames(20)
			return true
		for k in range(at, mini(points.size(), at + 25)):
			if flat(p, points[k]) < flat(p, points[at]):
				at = k
		var to := at
		while to + 1 < points.size() and (to < at + 2 or (flat(p, points[to]) < 1.0 and way.straight(p, points[to + 1]))):
			to += 1
		face(points[to])
		_player.keys[&"forward"] = flat(p, end) > 1.2 or i % 2 == 0      # slower at the end
		await frames(STEP)
		still = still + 1 if flat(p, _player.position) < 0.02 else 0
		if still > 25:
			break
	_player.keys.clear()
	return false
