extends RefCounted
## The territory with real tiles (build/tile, tools/tiles.mjs): the player walks, the doors and gates open, fences fall.

var t: Object
var _world: World
var _land: Territory
var _player: Player


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _world:
		_world.free()
		_player.free()


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	_player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	_player.add_child(camera)
	tree.root.add_child(_player)
	camera.make_current()      # not the one of another test
	_world.player = _player
	_player.world = _world
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	_player.site = _world.site
	_land = Territory.new()
	_land.name = "territory"
	_world.modules[&"territory"] = _land
	_world.add_child(_land)
	await _land.setup(_world)


## Puts the player there and waits until the ground is.
func _go(x: float, z: float, y := NAN) -> void:
	_player.place(Vector3(x, y if not is_nan(y) else 0.0, z), 0.0)
	_player.camera.position.y = 1.63
	await (t as SceneTree).process_frame
	await _until(func() -> bool: return _land.in_site(x, z) or _land.tiles.has(_land.key_at(x, z)) and _land.ready_at(x, z) and _land.tiles[_land.key_at(x, z)].shown)
	if is_nan(y):
		_player.place(Vector3(x, _land.ground(x, z) + 1.0, z), 0.0)


## Waits by the clock: on a busy machine a pack needs many frames or few.
func _until(there: Callable, seconds := 60.0) -> void:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while not there.call() and Time.get_ticks_msec() < end:
		await (t as SceneTree).process_frame


func _run(seconds: float, held: Array[StringName] = []) -> void:
	for k in held:
		_player.keys[k] = true
	for i in int(seconds * 60.0):
		await (t as SceneTree).physics_frame
	_player.keys.clear()


func test_a_surface_of_the_worker_is_that_of_the_engine() -> bool:
	# the same triangle, encoded by web/src/territory/surface.js (bun) and by the engine
	var script := "import { surfaces } from '%s'; const m = { pos: Float32Array.of(1,2,3,4,5,6,7,8,10), nor: Float32Array.of(0,1,0,0.6,0,0.8,-0.48,-0.6,-0.64), uv: Float32Array.of(0,1,2,3,4,5), col: Float32Array.of(1,0,0.5,0.2,0.3,0.4,1,1,1), idx: Uint32Array.of(0,1,2) }; const [p] = surfaces([m], (_m, v, out, at) => { out[at] = 2 * v + 1; out[at + 1] = 2 * v + 2; }); console.log(JSON.stringify({ v: Buffer.from(p.v).toString('hex'), a: Buffer.from(p.a).toString('hex'), i: Buffer.from(p.i.buffer).toString('hex'), f: p.format }));" % ProjectSettings.globalize_path("res://../web/src/territory/surface.js").simplify_path()
	var log: Array = []
	OS.execute("bun", ["-e", script], log)
	var own: Dictionary = JSON.parse_string(log[0])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	# the worker numbers the vertices in the order in which it meets them, and turns the triangle
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(1, 2, 3), Vector3(7, 8, 10), Vector3(4, 5, 6)])
	a[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3(0, 1, 0), Vector3(-0.48, -0.6, -0.64), Vector3(0.6, 0, 0.8)])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([Color(1, 0, 0.5), Color.WHITE, Color(0.2, 0.3, 0.4)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 1), Vector2(4, 5), Vector2(2, 3)])
	a[Mesh.ARRAY_CUSTOM0] = PackedFloat32Array([1, 2, 5, 6, 3, 4])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2])
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RG_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var s := RenderingServer.mesh_get_surface(mesh.get_rid(), 0)
	t.equal(int(own.f), s.format, "format")
	t.equal(own.i, (s.index_data as PackedByteArray).hex_encode(), "indices")
	var ours: PackedByteArray = String(own.v).hex_decode()
	var theirs: PackedByteArray = s.vertex_data
	t.equal(ours.slice(0, 36), theirs.slice(0, 36), "positions")
	for v in 3:
		for k in 2:
			t.check(absi(ours.decode_u16(36 + 8 * v + 2 * k) - theirs.decode_u16(36 + 8 * v + 2 * k)) <= 1, "normal %d" % v)
	var near := true
	var x: PackedByteArray = String(own.a).hex_decode()
	for k in x.size():
		near = near and absi(x[k] - s.attribute_data[k]) <= 1      # a colour rounds in another way
	t.check(near and x.size() == s.attribute_data.size(), "attributes")
	return true


func test_player_walks_from_the_site_into_a_tile() -> bool:
	await _start()
	await _go(-60, -236, 1.0)
	t.check(_land.in_site(-60, -236), "starts on the site")
	var under := _world.ray(Vector3(-60, 50, -236), Vector3(-60, -50, -236))
	t.check(absf(_land.ground(-60, -236) - under.position.y) < 0.3, "the site knows the height of its ground: %.2f" % _land.ground(-60, -236))
	await _go(-60, -262)
	await _run(1.0)
	t.check(_player.is_on_floor(), "stands in the tile: %s" % _player.position)
	t.check(absf(_player.position.y - _land.ground(_player.position.x, _player.position.z)) < 0.4, "on the ground: %.2f" % (_player.position.y - _land.ground(_player.position.x, _player.position.z)))
	var from := _player.position
	_player.yaw = PI      # back to the site
	await _run(9.0, [&"forward", &"sprint"])
	t.check(_player.position.z > -238.0 or _player.position.distance_to(from) > 8.0, "walks: %s -> %s" % [from, _player.position])
	return true


func test_house_with_rooms_opens() -> bool:
	await _start()
	# house 4891 (Kalkūni): 7 rooms, one interior
	await _go(-2, -298)
	var house: TownHouses.House = _land.houses.houses.get(4891)
	t.check(house != null and house.rooms.size() == 7, "the house is there with its rooms")
	await _until(func() -> bool: return house.interiors[0].ready)
	t.check(house.interiors[0].ready, "its interior came")
	var door: TownHouses.Door = null
	for d: TownHouses.Door in _land.houses.doors.values():
		if d.house == house and d.outside:
			door = d
	t.check(door != null, "it has a street door")
	var middle := door.pose() * Vector3(door.size.x / 2.0, 0, 0)
	var out := Vector3(middle.x - house.box.get_center().x, 0, middle.z - house.box.get_center().z).normalized()
	var way := door.pose().basis.z * signf(door.pose().basis.z.dot(out))
	_player.place(middle + way * 1.2 + Vector3.UP * 0.4, atan2(way.x, way.z))
	await _run(0.6)
	await _run(1.5, [&"forward"])
	t.check(_land.room_at(_player.position + Vector3.UP).is_empty() or (_player.position - middle).dot(way) > 0.0, "a closed door stops the player")
	var eye := _player.position + Vector3.UP * 1.4
	var used := _land.use(eye, eye - way * 2.4)
	t.equal(used.get("kind", ""), "house_door", "the key meets the door")
	await _run(1.2)
	t.check(absf(door.angle) > 1.0, "it opens: %.2f" % door.angle)
	await _run(2.0, [&"forward"])
	t.check((_player.position - middle).dot(way) < -0.4, "the player is inside: %.2f" % (_player.position - middle).dot(way))
	t.check(not _land.room_at(_player.position + Vector3.UP).is_empty(), "the place has a room: %s" % _land.room_at(_player.position + Vector3.UP))
	return true


func test_court_of_a_house_is_outside() -> bool:
	# the kindergarten 7398: three wings with two floors and three low links round a court
	var house := TownHouses.House.new()
	house.rect = [524.832, -271.557, 1.3333, 36.85, 43.4]
	house.roofs = [[538.234, -258.384, 1.3333, 17.55, 11.15, -3.527], [525.354, -281.257, 1.3333, 17.75, 11.25, -3.527], [506.896, -265.996, 1.3333, 17.6, 11.15, -3.527],
		[536.939, -270.641, 1.3333, 5.635, 16.235, -6.357], [523.011, -271.579, 1.3333, 2.135, 11.25, -6.357], [512.559, -276.568, 1.3333, 5.585, 11.385, -6.357]]
	for r: Array in house.roofs:
		t.check(house.holds(r[0], r[1]), "the middle of a part is in the house: %s" % [r])
	t.check(not house.holds(530.0, -268.0), "the court is not in the house")
	var plain := TownHouses.House.new()
	plain.roofs = [[600.0, -270.0, 0.0, 10.0, 6.0, 1.0]]
	t.check(plain.holds(604.0, -268.0) and not plain.holds(604.0, -266.0), "a house with one roof is its rectangle")
	var near := TownHouses.roofs_of([plain, house], Vector3(523, 0, -271))
	t.check(near.size() == 7 and near[0] == house.roofs[4] and near[6] == plain.roofs[0], "the environment gets the nearest roofs first")
	t.equal(TownHouses.roofs_of([plain], Vector3.ZERO), plain.roofs, "one roof for one house")
	return true


func test_switch_pane_and_lamp() -> bool:
	await _start()
	await _go(-2, -298)
	var house: TownHouses.House = _land.houses.houses[4891]
	await _until(func() -> bool: return house.interiors[0].ready)
	var room: TownHouses.Room = null
	for r in house.rooms:
		if r.has_switch and r.fixture:
			room = r
	var was := room.on
	_land.houses.toggle(room)
	t.check(room.on != was, "the switch turns the lamp")
	if not room.lit:
		_land.houses.toggle(room)
	t.check(room.lit, "the lamp is lit")
	var got := _land.shot(room.light + Vector3(0, -1, 0.0), room.light + Vector3(0, 0.05, 0))
	t.check(room.key in got.l and not room.lit, "a bullet breaks the lamp: %s" % got)
	var pane := TownHouses.pane_place(house.panes, 0)
	t.check(_land.glass_between(pane * Vector3(0, 0, 1), pane * Vector3(0, 0, -1)), "a whole pane")
	got = _land.shot(pane * Vector3(0, 0, 1), pane * Vector3(0, 0, -1))
	t.check(house.id * 1024 in got.g and not _land.glass_between(pane * Vector3(0, 0, 1), pane * Vector3(0, 0, -1)), "a bullet breaks the pane: %s" % got)
	_land.houses.mend_parts([house.id * 1024], [room.key])
	t.check(_land.glass_between(pane * Vector3(0, 0, 1), pane * Vector3(0, 0, -1)), "the server mends it")
	return true


func test_hole_goes_through_the_wall_of_a_house() -> bool:
	await _start()
	await _go(-2, -298)
	var house: TownHouses.House = _land.houses.houses[4891]
	var middle := house.box.get_center()
	var hit := _world.ray(Vector3(middle.x, house.y0 + 0.3, house.box.end.z + 2.0), Vector3(middle.x, house.y0 + 0.3, middle.z))
	t.check(not hit.is_empty() and hit.collider.has_meta("house_cut"), "a wall: %s" % hit)
	t.check(_land.add_hole(hit.position, 1.2), "the hole reaches a detailed house")
	await _run(0.1)
	var after := _world.ray(Vector3(middle.x, house.y0 + 0.3, house.box.end.z + 2.0), hit.position - hit.normal * 0.4)
	t.check(after.is_empty(), "nothing is left of the wall in the hole: %s" % after)
	_land.houses.heal(1)
	await _run(0.1)
	t.check(not _world.ray(Vector3(middle.x, house.y0 + 0.3, house.box.end.z + 2.0), hit.position - hit.normal * 0.4).is_empty(), "the server mends the wall")
	return true


func _first(kind: int, of := "") -> Array:
	for l: TownThings.Layer in _land.things.layers.values():
		for n in l.ids.size():
			if int(l.rows[n * 14 + 1]) == kind and not _land.things.fell.has(int(l.ids[n])) and (of == "" or _land.things.class_of(l, n).title == of):
				return [l, n]
	return []


func test_fence_falls_and_stands_again() -> bool:
	await _start()
	await _go(-60, -300)
	var things := _land.things
	await _until(_land.settled)
	var at := _first(TownThings.PANEL, "picket")
	t.check(not at.is_empty(), "a picket fence")
	var l: TownThings.Layer = at[0]
	var n: int = at[1]
	var id := int(l.ids[n])
	var box := things.boxes(l, n)[0]
	var middle: Vector3 = box[0].origin
	var side: Vector3 = box[0].basis.z
	var hit := _world.ray(middle + side, middle - side, TownTile.LAYER_THINGS)
	t.equal(_land.thing_of(hit), id, "a ray meets the panel")
	t.equal(TownThings.id_of(l.rows[n * 14 + 2], l.rows[n * 14 + 4]), id, "its number is its place")
	# a slow car stops, a quick one goes through and loses its energy
	var car := Transform3D(Basis(Vector3.UP, atan2(side.x, side.z)), middle + side * 2.3)
	var size := Vector4(0.84, 2.14, -1.5, 1.5)
	var slow := things.drive(car, -side * 1.0, 1100.0, size, 1.0 / 60.0)
	t.check(slow.is_equal_approx(-side * 1.0) and not things.is_down(id), "1 m/s fells nothing")
	var told: Array = []
	var listen := func(list: Array, _v: float) -> void: told.append_array(list)
	things.fell_here.connect(listen)
	var fast := things.drive(car, -side * 10.0, 1100.0, size, 1.0 / 60.0)
	t.check(things.is_down(id) and fast.length() < 10.0 and fast.length() > 9.0, "10 m/s goes through: %.2f" % fast.length())
	await _run(0.2)
	t.check(id in told, "the page tells the server")
	things.fell_here.disconnect(listen)
	t.check(_land.thing_of(_world.ray(middle + side, middle - side, TownTile.LAYER_THINGS)) != id, "it does not stop a ray any more")
	await _run(8.0)
	t.check(things.flying.is_empty(), "it lies still")
	things.up(id)
	await _run(0.1)
	t.equal(_land.thing_of(_world.ray(middle + side, middle - side, TownTile.LAYER_THINGS)), id, "the server puts it up again")
	return true


func test_gate_opens() -> bool:
	await _start()
	await _go(-60, -300)
	var at := _first(TownThings.GATE)
	t.check(not at.is_empty(), "a gate")
	var leaf: TownThings.Leaf = _land.things._leaves(at[0], at[1])[0]
	t.check(not _land.things.is_open(leaf), "a gate is closed")
	_land.things.use(leaf)
	await _run(1.0)
	t.check(is_equal_approx(leaf.angle, leaf.open_angle), "open: %.2f" % leaf.angle)
	_land.things.set_gate(leaf.id, false)
	await _run(1.0)
	t.check(leaf.angle == 0.0, "closed again")
	return true


func test_waters_have_a_depth() -> bool:
	await _start()
	await _go(790, -760)
	var s := _land.stream(790, -772, 60.0)
	t.check(not s.is_empty(), "the Laucesa runs at the mill: %s" % s)
	var on := Vector3(s.x, s.y - 0.2, s.z)
	t.check(_land.water_depth(on) > 0.05, "a point under its surface is wet: %.2f" % _land.water_depth(on))
	t.check(_land.water_depth(Vector3(790, 40, -760)) == 0.0, "the air is dry")
	return true
