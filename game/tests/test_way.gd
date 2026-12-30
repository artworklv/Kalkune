extends RefCounted
## The search of the bot (walk/way.gd) in a yard of boxes, and that it knows what the player can do: he walks what it finds.

const Way := preload("res://tests/walk/way.gd")
const Legs := preload("res://tests/walk/legs.gd")

var t: Object
var _yard: Node3D
var _player: Player
var _way: Way


## A yard far from the worlds of the other tests: a floor, and a wall across it with a gap of 0.8 m at x = 3.
func _start() -> void:
	_yard = Node3D.new()
	_yard.position = Vector3(5000, 0, 5000)
	(t as SceneTree).root.add_child(_yard)
	_box(Vector3(30, 1, 30), Vector3(0, -0.5, 0))
	_box(Vector3(17.6, 2, 0.1), Vector3(-6.2, 1, 0))
	_box(Vector3(11.6, 2, 0.1), Vector3(9.2, 1, 0))
	_player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	_player.add_child(camera)
	_player.site = Site.new()
	(t as SceneTree).root.add_child(_player)
	await _frames(2)


func _stop() -> void:
	_player.site.free()
	_player.free()
	_yard.free()


func _box(size: Vector3, at: Vector3) -> StaticBody3D:
	var shape := BoxMesh.new()
	shape.size = size
	var faces := ConcavePolygonShape3D.new()
	faces.backface_collision = true
	faces.set_faces(shape.get_faces())
	var node := CollisionShape3D.new()
	node.shape = faces
	var body := StaticBody3D.new()
	body.add_child(node)
	body.position = at
	_yard.add_child(body)
	return body


func _frames(n: int) -> void:
	for i in n:
		await (t as SceneTree).physics_frame


func _search(to: Vector3, from := Vector3(0, 0.02, 4)) -> Dictionary:
	await _frames(2)
	var goals: Array[Vector3] = [_yard.position + to]
	_way = Way.new(_yard.get_world_3d().direct_space_state, Site.LAYER_WORLD, 0.3)
	return _way.search(_yard.position + from, goals)


## The player walks it.
func _walks(found: Dictionary) -> bool:
	_player.place(_yard.position + Vector3(0, 0.02, 4), 0.0)
	await _frames(5)
	var legs := Legs.new(t as SceneTree, _player)
	return await legs.follow(_way, found.points)


func test_the_way_goes_through_the_gap_and_a_fence_closes_it() -> bool:
	await _start()
	var found := await _search(Vector3(0, 0, -4))
	t.check(not found.points.is_empty(), "a way")
	t.check(await _walks(found), "the player walks it: %s" % (_player.position - _yard.position))
	var fence := _box(Vector3(1.0, 0.6, 0.1), Vector3(3, 0.3, 0))
	found = await _search(Vector3(0, 0, -4))
	t.check(found.points.is_empty(), "no way through a fence")
	t.check(absf(found.near.z - _yard.position.z - 0.35) < 0.2, "it tells how far one comes: %s" % (found.near - _yard.position))
	fence.free()
	_box(Vector3(0.18, 2, 0.1), Vector3(2.69, 1, 0))
	t.check(not (await _search(Vector3(0, 0, -4))).points.is_empty(), "a gap of 0.62 m is wide enough")
	_box(Vector3(0.05, 2, 0.1), Vector3(2.8, 1, 0))
	t.check((await _search(Vector3(0, 0, -4))).points.is_empty(), "a gap of 0.575 m is not")
	_stop()
	return true


func test_it_climbs_what_the_player_climbs() -> bool:
	await _start()
	for height: float in [0.2, 0.23, 0.3]:
		var sill := _box(Vector3(1.0, height, 1.0), Vector3(3, height / 2.0, 0))
		var found := await _search(Vector3(0, 0, -4))
		# what he really does, straight on
		_player.place(_yard.position + Vector3(3, 0.02, 2), 0.0)
		_player.keys[&"forward"] = true
		await _frames(120)
		_player.keys.clear()
		var climbs := _player.position.z < _yard.position.z - 1.0
		t.check(climbs == (height <= Way.STEP), "the player and a sill of %.2f m: %s" % [height, climbs])
		t.equal(not found.points.is_empty(), climbs, "the search and a sill of %.2f m" % height)
		sill.free()
	_stop()
	return true


func test_stairs_a_porch_and_a_hole() -> bool:
	await _start()
	# a platform of 1 m behind the wall: from the ground nobody comes up, a stair makes the way
	_box(Vector3(4, 1, 2), Vector3(0, 0.5, -5))
	var found := await _search(Vector3(0, 1, -5))
	t.check(found.points.is_empty(), "no way up a platform of 1 m")
	for i in 5:
		_box(Vector3(1, 0.2 * i + 0.001, 0.28), Vector3(-1, 0.1 * i, -2.6 - 0.28 * i))
	found = await _search(Vector3(0, 1, -5))
	t.check(not found.points.is_empty(), "a way over the stair")
	t.check(await _walks(found), "the player climbs it: %s" % (_player.position - _yard.position))
	# a door whose sill is too high over the ground
	found = await _search(Vector3(6, 0.5, -5))
	t.check(found.points.is_empty() and absf(found.low - 0.5) < 0.05, "a sill of 0.5 m is told: %s" % found.low)
	found = await _search(Vector3(0, 0, -20))
	t.check(found.points.is_empty() and not _way.bottomless.is_empty(), "no way over the end of the ground, and it tells of it")
	_stop()
	return true


## A doorway of the houses: 0.752 m in a wall of 0.12 m, 2.0 m high, a sill of 2 cm, its leaf open. In each turn to the cells.
func test_an_oblique_doorway_with_its_open_leaf() -> bool:
	await _start()
	var gate := Node3D.new()
	_yard.add_child(gate)
	for part: Array in [[Vector3(4, 2.5, 0.12), Vector3(-2.376, 1.25, 0)], [Vector3(4, 2.5, 0.12), Vector3(2.376, 1.25, 0)], [Vector3(0.76, 0.5, 0.12), Vector3(0, 2.274, 0)],
			[Vector3(0.76, 0.02, 0.12), Vector3(0, 0.01, 0)], [Vector3(0.04, 2, 0.752), Vector3(-0.376, 1.02, -0.43)]]:
		_box(part[0], part[1]).reparent(gate, false)
	gate.position = Vector3(-8, 0, 8)
	var missed := []
	for turn in 24:
		gate.rotation.y = turn * 0.13
		await _frames(2)
		for cell: float in [0.1, 0.15, 0.3]:
			_way = Way.new(_yard.get_world_3d().direct_space_state, Site.LAYER_WORLD, cell)
			var goals: Array[Vector3] = [gate.global_transform * Vector3(0, 0, -1.2)]
			if _way.search(gate.global_transform * Vector3(0.2, 0.02, 1.3), goals, 0.3, 3.0).points.is_empty():
				missed.append([turn, cell])
	t.check(missed.is_empty(), "a way through the door: not in %s" % [missed])
	_stop()
	return true


## The town has 12 000 bodies: only the near ones are looked at all the time. One that comes near must not be missed, also when a tile goes away
## in the middle of the look at all of them.
func test_the_look_finds_each_body_that_comes_near() -> bool:
	var root := Node3D.new()
	(t as SceneTree).root.add_child(root)
	var ways := WayFinder.new()
	var shapes: Array[CollisionShape3D] = []
	for i in 400:
		var body := StaticBody3D.new()
		body.collision_layer = Site.LAYER_WORLD
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		body.add_child(shape)
		root.add_child(body)
		body.position = Vector3(10.0 * i, 0, 0)
		ways._on_added(shape)
		shapes.append(shape)
	var gone := {}
	for to: float in [0.0, 2000.0, 3900.0]:
		for frame in 200:
			ways._scan(Vector3(to, 0, 0))
			if frame == 10:
				for k in 30:      # some that the look has passed: the last ones of the list take their places
					gone[shapes[k]] = true
					ways._on_removed(shapes[k])
				shapes = shapes.slice(30)
		var missing := shapes.filter(func(s: CollisionShape3D) -> bool: return absf(s.global_position.x - to) < WayFinder.RADIUS - 1.0 and not ways._of_node[s.get_instance_id()].waits)
		t.equal(missing.size(), 0, "all near %d m wait for the worker" % to)
		t.check(ways._near.size() < 40, "only near ones are looked at all the time: %d" % ways._near.size())
	ways.free()
	root.free()
	return true


## The way finder looks only at the squares round the player: on a drive with fixed dice it must know each near body, and forget each far one,
## as after a look at all of them.
func test_the_squares_lose_no_body() -> bool:
	var root := Node3D.new()
	(t as SceneTree).root.add_child(root)
	var ways := WayFinder.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 16
	for i in 1500:
		var body := StaticBody3D.new()
		body.collision_layer = Site.LAYER_WORLD
		var node := CollisionShape3D.new()
		node.shape = BoxShape3D.new()
		node.shape.size = Vector3(rng.randf_range(0.5, 20.0), 2.0, rng.randf_range(0.5, 20.0)) if i % 50 else Vector3(400, 1, 400)
		body.add_child(node)
		root.add_child(body)
		body.position = Vector3(rng.randf_range(-500, 500), 0, rng.randf_range(-500, 500))
		ways._on_added(node)
	var eye := Vector3(-300, 0, 0)
	var missing := 0
	var kept := 0
	var known := 0
	for step in 120:
		eye += Vector3(rng.randf_range(0.0, 9.0), 0, rng.randfn() * 4.0)
		for frame in 60:
			ways._scan(eye)
			for s: WayFinder.Solid in ways._queue:      # as `_tell`
				s.waits = false
				s.pieces = int(s.near >= 0)
			ways._queue.clear()
			ways._dropped.clear()
		for s in ways._solids:
			var d := Vector2(maxf(maxf(s.low.x - eye.x, eye.x - s.high.x), 0.0), maxf(maxf(s.low.z - eye.z, eye.z - s.high.z), 0.0)).length()
			missing += int(d < WayFinder.RADIUS and s.pieces == 0)
			kept += int(d > WayFinder.LEAVE and s.pieces > 0)
			known += int(s.pieces > 0)
	t.check(known > 2000, "the worker has bodies on the way: %d" % known)
	t.equal([missing, kept], [0, 0], "near bodies that it does not know, far ones that it still has")
	ways.free()
	root.free()
	return true
