extends RefCounted
## The models of the sandbag walls: what #124 builds on, and the sizes that the server counts with (data/prices.json of the server).

const HEIGHTS: Array[float] = [1.10, 1.10, 0.55, 1.45]
const PARTS: Array[float] = [1.0, 1.0, 0.67, 0.35]

var t: Object


func _triangles(mesh: Mesh) -> int:
	return mesh.surface_get_array_index_len(0) / 3


func test_the_sacks_have_their_size_and_level() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	for shape in Sacks.SHAPES.size():
		for level in 2:
			var mesh := sacks.sack(shape, level)
			var box := mesh.get_aabb()
			t.check(_triangles(mesh) <= [420, 120][level], "%s %d: %d triangles" % [Sacks.SHAPES[shape], level, _triangles(mesh)])
			t.check(absf(box.position.y) < 0.02 or shape == 2, "%s %d stands on its origin: %s" % [Sacks.SHAPES[shape], level, box])
	var flat := sacks.sack(0, 0).get_aabb().size
	t.check(flat.distance_to(Vector3(0.54, 0.20, 0.32)) < 0.015, "a sack is 0.54 x 0.20 x 0.32 m: %s" % flat)
	t.check(sacks.sack(1, 0).get_aabb().end.x > sacks.sack(0, 0).get_aabb().end.x + 0.05, "the ear is at +x")
	t.check(sacks.sack(2, 0).get_aabb().position.y < -0.01, "the end of sack_c hangs down")
	return true


func test_a_far_piece_is_as_high_as_the_server_says() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	for kind in Sacks.KINDS.size():
		for stage in Sacks.STAGES:
			var mesh := sacks.piece(kind, stage)
			var high := HEIGHTS[kind] * PARTS[stage] if stage < 4 else 0.20
			t.check(absf(mesh.get_aabb().end.y - high) < 0.04, "%s %d: %.2f m high, not %.2f" % [Sacks.KINDS[kind], stage, mesh.get_aabb().end.y, high])
			t.check(_triangles(mesh) <= 90, "%s %d: %d triangles" % [Sacks.KINDS[kind], stage, _triangles(mesh)])
			t.check(mesh.surface_get_material(0) == sacks.far_material, "%s %d has the far material" % [Sacks.KINDS[kind], stage])
	return true


func test_the_textures_are_small() -> bool:
	var sacks: Sacks = await Sacks.open(t)
	var bytes := 0
	for material: ShaderMaterial in [sacks.near_material, sacks.far_material]:
		for map: String in ["albedo_map", "normal_map", "packed_map"]:
			var image: Image = (material.get_shader_parameter(map) as Texture2D).get_image()
			t.check(image.get_width() == (512 if material == sacks.near_material else 256), "%s of %s: %d px" % [map, material.resource_name, image.get_width()])
			bytes += image.get_data_size()
	t.check(bytes < 3_000_000, "the textures take %d bytes" % bytes)
	return true


# ---------------------------------------------------------------- the layout and the module

const Works := preload("res://works/works.gd")

var _room: SubViewport
var _world: World
var _works: Node3D


static func _free_ends() -> Array[WorksLayout.End]:
	return [WorksLayout.End.new(), WorksLayout.End.new()]


static func _flat(kind: Dictionary) -> PackedFloat32Array:
	var out := WorksLayout.ground_places(kind)
	out.fill(0.0)
	return out


static func _alone(id: int, k: int, stage := 0) -> Array[WorksLayout.Sack]:
	var kind: Dictionary = WorksLayout.WALLS.kinds[k]
	return WorksLayout.sacks(id, k, kind, stage, WorksLayout.standing(kind, stage, WorksLayout.WALLS), _free_ends(), _flat(kind))


## A world with a ground, `slope` = its rise along x.
func _open(slope := 0.0) -> void:
	_room = SubViewport.new()            # a space of its own: the bodies of the other suites are not in it
	_room.own_world_3d = true
	(t as SceneTree).root.add_child(_room)
	_world = World.new()
	_room.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	player.set_physics_process(false)
	player.set_process(false)
	player.position = Vector3(0, 0, -5)
	var ground := StaticBody3D.new()
	ground.collision_layer = Site.LAYER_WORLD
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200, 1, 200)
	shape.position = Vector3(0, -0.5, 0)
	ground.add_child(shape)
	ground.rotation.z = atan(slope)
	_world.add_child(ground)
	_works = Works.new()
	_world.modules[&"works"] = _works
	_world.add_child(_works)
	_works.setup(_world)
	await _steps(2)


func _steps(n: int) -> void:
	for i in n:
		await (t as SceneTree).physics_frame
	await (t as SceneTree).process_frame


func _settle() -> void:
	for i in 200:
		await _steps(1)
		if _works._queue.is_empty() and _works._sacks and not _works.cells.values().any(func(c: WorksHeap) -> bool: return c.dirty):
			break
	await _steps(2)


func _close() -> void:
	_room.free()
	await (t as SceneTree).process_frame


static func _row(id: int, k: int, x: float, z: float, yaw := 0.0, y := 0.0) -> Array:
	var full: int = WorksLayout.WALLS.kinds[k].sacks
	return [id, k, x, y, z, yaw, full * 10, full, 1, 0]


## A curve of 6 straight pieces, each turned by `turn` against the one before it.
static func _curve(turn: float) -> Array:
	var out := []
	var at := Vector3.ZERO
	for i in 6:
		var yaw := i * turn
		var way := Basis(Vector3.UP, yaw).x
		at += way
		out.append(_row(i + 1, 0, at.x, at.z, yaw))
		at += way
	return out


func test_a_piece_has_its_sacks_the_same_on_each_page() -> bool:
	for k in 4:
		var a := _alone(7, k)
		var b := _alone(7, k)
		t.equal(a.size(), int(WorksLayout.WALLS.kinds[k].sacks), "%s has the sacks of its price" % Sacks.KINDS[k])
		t.check(range(a.size()).all(func(i: int) -> bool: return a[i].pose == b[i].pose and a[i].shape == b[i].shape and a[i].four == b[i].four), "%s is the same twice" % Sacks.KINDS[k])
		var other := _alone(8, k)
		t.check(range(a.size()).any(func(i: int) -> bool: return a[i].pose != other[i].pose), "another number looks different")
	return true


## At least 60 % of each sack lies on the row below it, and no joint lies over a joint.
func test_no_sack_hangs_over_the_air() -> bool:
	for k in 4:
		var kind: Dictionary = WorksLayout.WALLS.kinds[k]
		for case in 9:
			var ends := _free_ends()
			for i in 2:
				ends[i].rows = [0, WorksLayout.rows_of(kind), 3][[case % 3, case / 3][i]]
				ends[i].own = true
			for stage in 4:
				var rows: Dictionary[int, Array] = {}
				for p in WorksLayout.places(k, kind, WorksLayout.standing(kind, stage, WorksLayout.WALLS), ends):
					var wide := 0.16 if p[2] else 0.27
					rows.get_or_add(p[0], []).append(Vector2(p[1] - wide, p[1] + wide))
				for i in 2:      # the other piece goes on behind a joint
					for row in ends[i].rows:
						if rows.has(row):
							var from := WorksLayout.half_of(kind) * (1 if i else -1)
							rows[row].append(Vector2(minf(from, from * 2.0), maxf(from, from * 2.0)))
				var worst := 1.0
				for row: int in rows:
					if row == 0:
						continue
					for sack: Vector2 in rows[row]:
						if sack.y - sack.x > 0.6:
							continue
						var held := 0
						for step in 54:
							var x := lerpf(sack.x, sack.y, (step + 0.5) / 54.0)
							held += int(rows[row - 1].any(func(b: Vector2) -> bool: return x >= b.x and x <= b.y))
						var least := 0.5 if k == 3 and row == 7 else 0.6      # over the slot a sack rests on one end
						worst = minf(worst, held / 54.0 / least * 0.6)
				t.check(worst >= 0.6, "%s, ends %d, stage %d: a sack lies on %.0f %% of its length" % [Sacks.KINDS[k], case, stage, worst * 100.0])
	return true


func test_two_pieces_become_one_wall() -> bool:
	await _open()
	var plans := {"straight": [_row(1, 0, 0, 0), _row(2, 0, 2, 0)], "curve": _curve(0.35), "turned": [_row(1, 0, 0, 0), _row(2, 0, 2, 0, PI)],
		"corner": [_row(1, 1, 0, 0), _row(2, 0, 1.237, 1.237, -PI / 4.0)], "low": [_row(1, 0, 0, 0), _row(2, 2, 2, 0)], "embrasure": [_row(3, 0, 0, 0), _row(2, 3, 2, 0), _row(1, 0, 4, 0)]}
	for title: String in plans:
		_works.demo(plans[title])
		await _settle()
		var middles: Array[Vector3] = []
		for p: Works.Piece in _works.pieces.values():
			var home: Vector3 = Works._origin(p.cell)
			for shape in p.near:
				for i in p.near[shape].size() / 16:
					var b: PackedFloat32Array = p.near[shape]
					middles.append(home + Vector3(b[i * 16 + 3], b[i * 16 + 7], b[i * 16 + 11]))
			t.check(p.ends[0].rows + p.ends[1].rows > 0, "%s: piece %d has a joint" % [title, p.id])
		var least := INF
		for i in middles.size():
			for k in i:
				least = minf(least, middles[i].distance_to(middles[k]))
		t.check(least > 0.10, "%s: two sacks are %.2f m apart" % [title, least])
		# the joint of an odd row is closed: a sack lies on it
		if title in ["straight", "turned"]:
			for row in 3:
				var at := Vector3(1, 0.18 * (2 * row + 1), 0)
				t.equal(middles.filter(func(m: Vector3) -> bool: return m.distance_to(at) < 0.09).size(), 1, "%s: one sack on the joint of row %d" % [title, 2 * row + 1])
	await _close()
	return true


func test_a_wall_stops_a_ray_and_its_slot_does_not() -> bool:
	await _open()
	_works.demo([_row(1, 0, 0, 0), _row(2, 3, 10, 0), _row(3, 2, 20, 0), _row(4, 1, 30, 0)])
	await _settle()
	var through := func(x: float, y: float) -> Dictionary: return _world.ray(Vector3(x, y, -3), Vector3(x, y, 3))
	var hit: Dictionary = through.call(0.0, 0.9)
	t.check(hit and hit.surface == "sandbag" and hit.collider.get_meta("work") == 1, "a ray at 0.9 m stops: %s" % hit)
	t.check(through.call(0.0, 1.2).is_empty(), "one at 1.2 m passes")
	t.check(through.call(0.8, 0.9).is_empty() and not through.call(0.8, 0.6).is_empty(), "the free end is lower")
	t.check(through.call(10.0, 1.0).is_empty(), "one through the slot passes")
	t.check([[10.0, 0.6], [10.0, 1.35], [9.6, 1.0], [10.4, 1.0]].all(func(p: Array) -> bool: return not through.call(p[0], p[1]).is_empty()), "round the slot it stops")
	t.check(not through.call(20.0, 0.5).is_empty() and through.call(20.0, 0.6).is_empty(), "the low wall")
	t.check(not through.call(30.4, 0.6).is_empty() and not through.call(29.9, 1.0).is_empty(), "the corner")
	t.equal([_works.piece_at(Vector3(0.5, 0.5, 0.1)), _works.piece_at(Vector3(0.5, 0.5, 2.0)), _works.near(Vector3(9, 0, 0), 1.0).size()], [1, 0, 1], "the pieces at a place")
	t.check(absf(_works.top_at(Vector3.ZERO) - 1.1) < 0.02 and is_nan(_works.top_at(Vector3(0, 0, 3))), "the top of the wall")
	await _close()
	return true


func test_the_server_changes_a_wall() -> bool:
	await _open()
	var ways := WayFinder.new()
	_world.add_child(ways)
	ways.setup(_world)
	var told: Array[Array] = []
	_works.changed.connect(func(id: int) -> void: told.append(["changed", id]))
	_works.gone.connect(func(id: int) -> void: told.append(["gone", id]))
	_works.take({"t": "welcome", "prices": {"walls": WorksLayout.WALLS}, "works": [_row(1, 0, 0, 0)]})
	await _settle()
	var knows := func(high: float) -> bool:
		for i in 300:
			ways.step(0.016, _world.player.position, [])
			await _steps(1)
			if ways.complete() and ways._solids.all(func(s: WayFinder.Solid) -> bool: return s.shape == s.node.shape and s.known):
				break
		var top := 0.0
		for s in ways._solids:
			if s.node.get_parent().has_meta("work"):
				top = maxf(top, s.box.end.y)
		return ways.complete() and absf(top - high) < 0.02
	t.check(await knows.call(1.1), "the way finder knows the wall")
	var heights := []
	for hp: float in [180.0, 170.0, 100.0, 40.0]:
		_works.take({"t": "bhp", "l": [[1, hp, 24, 16]]})
		await _settle()
		heights.append(snappedf(maxf(0.0, _works.top_at(Vector3.ZERO)), 0.01))
	t.equal(heights, [1.1, 1.1, 0.74, 0.38], "the height goes with the stage")
	t.equal(told.filter(func(e: Array) -> bool: return e[0] == "changed").size(), 4, "news only for another stage: %s" % [told])
	t.check(await knows.call(0.38), "the way finder has the new box")
	_works.take({"t": "bhp", "l": [[1, 0, 24, 16]]})
	await _settle()
	t.check(is_nan(_works.top_at(Vector3.ZERO)) and _works.pieces[1].stage == WorksLayout.HEAP, "a heap stops nobody")
	_works.take({"t": "bnew", "b": [[2, 0, 6, 0, 0, 0, 0, 0, 1, 0]]})
	await _settle()
	t.check(is_nan(_works.top_at(Vector3(6, 0, 0))), "a site without sacks")
	_works.take({"t": "bhp", "l": [[2, 120, 12, 0]]})
	await _settle()
	var sacks := 0
	for shape in _works.pieces[2].near:
		sacks += _works.pieces[2].near[shape].size() / 16
	t.equal([sacks, _works.pieces[2].rows], [12, 3], "half of a site")
	_works.take({"t": "bgone", "l": [[1, 0], [2, 0]]})
	await _settle()
	t.equal([_works.pieces.size(), _works.cells.size(), _works.get_child_count()], [0, 0, 0], "nothing stays")
	await _close()
	return true


func test_a_late_page_gets_all_pieces_in_steps() -> bool:
	await _open()
	var rows := []
	for i in 400:
		rows.append(_row(i + 1, i % 4, (i % 20) * 4.0 - 40.0, (i / 20) * 4.0 - 40.0))
	_works.demo(rows)
	var frames := 0
	while _works._queue.size() > 0 and frames < 2000:
		await (t as SceneTree).process_frame
		frames += 1
	print("works: 400 pieces in %d frames, the longest piece %d us" % [frames, _works._longest])
	t.check(frames > 5 and _works.pieces.values().all(func(p: Works.Piece) -> bool: return p.made), "in steps: %d frames" % frames)
	await _close()
	return true


func test_a_wall_follows_a_slope() -> bool:
	await _open(tan(deg_to_rad(10.0)))
	_works.demo([_row(1, 0, 0, 0)])
	await _settle()
	for x: float in [-0.9, 0.0, 0.4]:
		var top: float = _works.top_at(Vector3(x, x * tan(deg_to_rad(10.0)), 0))
		t.check(absf(top - (1.1 if x > -0.5 else 0.74) - x * tan(deg_to_rad(10.0))) < 0.03, "the top at %.1f m is %.2f" % [x, top])
	var p: Works.Piece = _works.pieces[1]
	var worst := 0.0
	for shape in p.near:
		var b: PackedFloat32Array = p.near[shape]
		for i in b.size() / 16:
			var x := b[i * 16 + 3] + Works._origin(p.cell).x
			var over := b[i * 16 + 7] - x * tan(deg_to_rad(10.0))
			worst = maxf(worst, absf(over - snappedf(over, WorksLayout.ROW)))
	t.check(worst < 0.03, "each sack lies in its row: %.3f m" % worst)
	await _close()
	return true


## A player walks along the joints of a straight wall and of a curve, pressed against it, in both directions.
func test_nobody_sticks_at_a_joint() -> bool:
	await _open()
	for turn: float in [0.0, 0.25, -0.25]:
		_works.demo(_curve(turn))
		await _settle()
		for back in 2:
			var body := CharacterBody3D.new()
			var shape := CollisionShape3D.new()
			shape.shape = CapsuleShape3D.new()
			shape.shape.radius = 0.3
			shape.shape.height = 1.75
			shape.position.y = 0.92
			body.add_child(shape)
			body.collision_mask = Site.LAYER_WORLD
			_world.add_child(body)
			var way := []
			for p: Works.Piece in _works.pieces.values():
				way.append(p.pose() * Vector3(0, 0.02, -0.5))
			if back:
				way.reverse()
			body.global_position = way[0]
			var frames := 0
			var at := 1
			while at < way.size() and frames < 400:
				var to: Vector3 = way[at] - body.global_position
				to.y = 0.0
				if to.length() < 0.4:
					at += 1
					continue
				var press := Basis(Vector3.UP, _works.pieces.values()[at if not back else 5 - at].yaw).z * 0.6
				body.velocity = (to.normalized() + press).normalized() * 4.5
				body.move_and_slide()
				frames += 1
				await (t as SceneTree).physics_frame
			t.check(at == way.size() and frames < 220, "turn %.2f, back %d: he came to piece %d in %d steps" % [turn, back, at, frames])
			body.free()
	await _close()
	return true
