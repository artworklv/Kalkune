extends RefCounted
## Holes, craters, balconies and glass in the real houses: the player walks, falls and is stopped.

var t: Object
static var _world: World
static var _home: Node3D
static var _glass: Node3D
var _player: Player


func _start() -> void:
	if _world:
		_player = _world.player
		return
	var tree: SceneTree = t
	_player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	_player.add_child(camera)
	tree.root.add_child(_player)
	_world = World.new()
	_world.player = _player
	_world.meta = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/k16_meta.json"))
	_world.kv = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/kvartal.json"))
	tree.root.add_child(_world)
	_world.position.y = 0.0
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	_player.site = _world.site
	_player.ladders = Player.ladders_of(_world.meta, _world.kv)
	_home = load("res://destruction/destruction.gd").new()
	_world.modules[&"destruction"] = _home
	_world.add_child(_home)
	await _home.setup(_world)
	_glass = load("res://glass/glass.gd").new()
	_world.modules[&"glass"] = _glass
	_world.add_child(_glass)
	await _glass.setup(_world)


func _run(seconds: float, held: Array[StringName] = []) -> void:
	for k in held:
		_player.keys[k] = true
	for i in int(seconds * 60.0):
		await (t as SceneTree).physics_frame
	_player.keys.clear()


func _settle() -> void:
	for i in 1200:
		await (t as SceneTree).process_frame
		if _home.idle():
			break
	await _run(0.1)


func _restore() -> void:
	_home.restore()
	await _settle()


## Straight at the facade of house 16 from the drive, at the wall between two windows.
func _walk_at_facade(x: float) -> float:
	_player.place(Vector3(x, -0.9, -1.6), PI)
	await _run(0.4)
	await _run(2.2, [&"forward", &"jump"])
	return _player.position.z


func test_a_player_walks_through_a_hole_and_not_beside_it() -> bool:
	await _start()
	var before: float = await _walk_at_facade(28.0)
	t.check(before < 0.0, "the whole wall stops him: z %.2f" % before)
	_home.blast(Vector3(28.0, 0.6, 0.0), 1.5, 0.0, &"heat", Vector3(0, 0, 1))
	await _settle()
	t.check(_home.in_hole(Vector3(28.0, 0.6, 0.0)), "the hole is in the field")
	var through: float = await _walk_at_facade(28.0)
	t.check(through > 0.6, "through the hole: z %.2f" % through)
	var beside: float = await _walk_at_facade(24.6)
	t.check(beside < 0.0, "the wall beside the hole stops him: z %.2f" % beside)
	await _restore()
	var after: float = await _walk_at_facade(28.0)
	t.check(after < 0.0, "the restored wall stops him: z %.2f" % after)
	return true


func test_a_player_falls_through_a_cut_floor() -> bool:
	await _start()
	# a place of the 3rd floor with no furniture on it and below it
	var at := Vector3(0, 5.6, 7.5)
	for x in range(20, 62):
		var over := _world.ray(Vector3(x, 7.4, 7.5), Vector3(x, 5.3, 7.5))
		var under := _world.ray(Vector3(x, 5.3, 7.5), Vector3(x, 2.0, 7.5))
		if over and under and absf(over.position.y - 5.6) < 0.02 and absf(under.position.y - 2.8) < 0.02:
			at.x = x
			break
	_player.place(at + Vector3(0, 0.1, 0), 0.0)
	await _run(0.6)
	t.check(absf(_player.position.y - 5.6) < 0.1, "stands on the 3rd floor: %.2f" % _player.position.y)
	_home.blast(at, 1.5, 0.0, &"heat")
	await _settle()
	await _run(1.2)
	t.check(_player.position.y < 3.1 and _player.position.y > 2.7, "lies one storey below: %.2f" % _player.position.y)
	await _restore()
	return true


func test_stairs_stay_in_a_hole_of_c4() -> bool:
	await _start()
	_home.blast(Vector3(8.0, 2.9, 4.2), 4.5, 0.0, &"c4")
	await _settle()
	_player.place(Vector3(8.0, 2.95, 4.2), 0.0)
	await _run(0.8)
	t.check(absf(_player.position.y - 2.8) < 0.1, "the landing carries him: %.2f" % _player.position.y)
	await _restore()
	return true


func test_a_ray_meets_what_is_left() -> bool:
	await _start()
	var from := Vector3(28.0, 0.6, -3.0)
	t.check(not _world.ray(from, from + Vector3(0, 0, 3.4)).is_empty(), "a shot meets the wall")
	_home.blast(Vector3(28.0, 0.6, 0.0), 1.5, 0.0, &"heat")
	await _settle()
	t.check(_world.ray(from, from + Vector3(0, 0, 3.4)).is_empty(), "a shot goes through the hole")
	t.check(not _world.ray(from + Vector3(1.75, 0, 0), from + Vector3(1.75, 0, 3.4)).is_empty(), "and not beside it")
	await _restore()
	return true


## Something of an occluder of the house `house` is between the two points (core/occluders.gd).
func _hidden(walls: Occluders, house: int, from: Vector3, to: Vector3) -> bool:
	for shape: Shape3D in walls.walls[house].shapes:
		var faces := (shape as ConcavePolygonShape3D).get_faces() if shape else PackedVector3Array()
		for i in range(0, faces.size(), 3):
			if Geometry3D.segment_intersects_triangle(from, to, faces[i], faces[i + 1], faces[i + 2]) != null:
				return true
	return false


## The engine has the new walls `Occluders.HOLD` s after their last change.
func _rest(walls: Occluders) -> void:
	for i in 3000:
		await (t as SceneTree).process_frame
		if walls.hides():
			break


## Without a page the engine does not draw what the walls hide: a hole must open the view at once, and only there.
func test_a_hole_opens_the_view_through_the_walls() -> bool:
	await _start()
	var walls := Occluders.open(_world)
	var house: int = _home.house_at(Vector3(28.0, 0.6, 0.0), 1.5)
	var from := Vector3(28.0, 0.6, -3.0)
	var to := from + Vector3(0, 0, 3.4)
	var beside := Vector3(3.4, 0, 0)
	t.check(walls.walls.size() > 3 and walls.walls.size() <= Occluders.MOST, "an occluder for each house: %d" % walls.walls.size())
	t.check(walls.walls[house].triangles > 10000, "house 16 has its walls: %d triangles" % walls.walls[house].triangles)
	for wall: Occluders.Wall in walls.walls.values():
		for i in wall.bodies:
			var body := _world.site.solids[i].get_parent()
			if not body.get_meta(&"hides", false) or body.has_meta(&"ground") or body.has_meta(&"see_through") or int(body.get_meta(&"house")) < 0:
				t.check(false, "the body %d hides nothing: the ground, a wire fence, or a body that is not drawn" % i)
	t.check(_hidden(walls, house, from, to), "the whole wall hides what is behind it")
	await _rest(walls)
	t.check(walls.hides(), "the walls hide things")
	_home.blast(Vector3(28.0, 0.6, 0.0), 1.5, 0.0, &"heat")
	var drew_all := false      # while the hole shows and the bodies do not have it yet
	var wrong := false         # the walls hide things with the old faces
	for i in 1200:
		await (t as SceneTree).process_frame
		drew_all = drew_all or not walls.hides()
		wrong = wrong or (walls.hides() and _home.in_hole(Vector3(28.0, 0.6, 0.0)) and _hidden(walls, house, from, to))
		if _home.idle() and walls.hides():
			break
	t.check(drew_all, "all is drawn while the hole comes")
	t.check(not wrong, "no frame hides a thing behind the hole")
	t.check(walls.hides(), "then the walls hide things again")
	t.check(not _hidden(walls, house, from, to), "the hole opens the view")
	t.check(_hidden(walls, house, from + beside, to + beside), "and not beside it")
	var current := true
	for i in walls.walls[house].bodies.size():
		var node := _world.site.solids[walls.walls[house].bodies[i]]
		current = current and walls.walls[house].shapes[i] == (null if node.disabled else node.shape)
	t.check(current, "the occluder has the faces that the collision has now")
	await _restore()
	await _rest(walls)
	t.check(walls.hides() and _hidden(walls, house, from, to), "the restored wall hides again")
	walls.free()
	return true


func test_a_crater_holds_the_player_below_the_street() -> bool:
	await _start()
	var at := Vector3(26.0, 0.0, -9.0)
	at.y = _home.surface(at.x, at.z)
	t.equal(_home.ground_kind(at, 4.5), 1, "asphalt on the drive")
	t.equal(_home.blast(at, 0.0, 4.5, &"c4"), 1, "the blast tells the ground")
	await _settle()
	t.check(_home.dug(at.x, at.z), "the ground changed")
	_player.place(at + Vector3(0, 1.0, 0), 0.0)
	await _run(1.2)
	var deep: float = at.y - _player.position.y
	t.check(deep > 1.0 and deep < 2.2, "in the pit: %.2f m deep" % deep)
	t.check(absf(_player.position.y - _home.surface(_player.position.x, _player.position.z)) < 0.15, "on the soil of the map")
	t.equal(_home.ground_kind(Vector3(at.x, _home.surface(at.x, at.z), at.z), 1.5), 7, "a pit has no cover")
	t.equal(_home.ground_kind(at + Vector3(0, 3, 0), 1.5), -1, "a blast in the air digs nothing")
	await _restore()
	_player.place(at + Vector3(0, 0.3, 0), 0.0)
	await _run(0.6)
	t.check(absf(_player.position.y - at.y) < 0.1, "the street is whole again: %.2f" % (_player.position.y - at.y))
	return true


## The hole of a burrow: made before the break, open at the break, a player walks through it, and it heals.
func test_a_player_crosses_an_open_burrow() -> bool:
	await _start()
	var at := Vector3(-23.75, 0.0, 18.25)
	at.y = _home.surface(at.x, at.z)
	for r: float in [0.7, 1.4]:
		t.check(_home.prepare_burrow(5, at, r), "the ground is there")
		await _settle()
		t.check(not _home.dug(at.x, at.z), "it waits for the break")
		_home.open_burrow(5)
		var frames := 0
		while not _home.dug(at.x, at.z) and frames < 20:
			await (t as SceneTree).process_frame
			frames += 1
		t.check(frames <= 2, "open after %d frames" % frames)
		await _settle()
		for side: float in [0.0, 0.35]:
			_player.place(at + Vector3(side, 0.3, r + 2.2), 0.0)
			await _run(0.3)
			var deep := 0.0
			_player.keys[&"forward"] = true
			for i in 240:
				await (t as SceneTree).physics_frame
				deep = maxf(deep, at.y - _player.position.y)
			_player.keys.clear()
			t.check(_player.position.z < at.z - r - 1.0, "r %.1f, %.2f m beside its middle: he is %.1f m on" % [r, side, at.z - _player.position.z])
			t.check(deep > 0.15 and deep < 1.0, "he goes %.2f m down in it" % deep)
		_home.close_burrow(5)
		await _settle()
		t.check(not _home.dug(at.x, at.z) and absf(_home.surface(at.x, at.z) - at.y) < 0.02, "the ground is whole")
	_player.place(at + Vector3(0, 0.3, 0), 0.0)
	await _run(0.6)
	t.check(absf(_player.position.y - at.y) < 0.1, "and carries him")
	return true


func test_a_hole_in_the_basement_wall_shows_earth() -> bool:
	await _start()
	_home.blast(Vector3(3.0, -1.8, 9.85), 1.5, 0.0, &"heat")
	await _settle()
	var hit := _world.ray(Vector3(3.0, -1.8, 8.5), Vector3(3.0, -1.8, 11.5))
	t.check(hit and hit.collider.has_meta("pit"), "the earth stands behind the wall: %s" % hit)
	await _restore()
	return true


func test_a_balcony_falls_and_breaks() -> bool:
	await _start()
	var b: Dictionary = _world.meta.balconies[5]
	var middle := Vector3((b.X0 + b.X1) / 2.0, b.Y, (b.Z0 + b.Z1) / 2.0)
	t.check(not _world.ray(middle + Vector3(0, 0.5, 0), middle - Vector3(0, 0.5, 0)).is_empty(), "the slab is there")
	_home.blast(middle, 1.5, 0.0, &"heat")
	await _settle()
	t.check(_home.falls.moving() > 0, "it falls")
	await _run(7.0)
	t.check(_home.falls._pieces.size() >= 6, "pieces: %d" % _home.falls._pieces.size())
	var low := 0
	for p: Object in _home.falls._pieces:
		low += int(p.body.position.y < b.Y - 1.0)
	t.check(low >= 5, "they lie below: %d" % low)
	t.check(_world.ray(middle + Vector3(1.3, 0.5, 0), middle + Vector3(1.3, -0.5, 0)).is_empty(), "the slab is gone")
	await _restore()
	t.equal(_home.falls._pieces.size(), 0, "no piece after the restore")
	t.check(not _world.ray(middle + Vector3(0, 0.5, 0), middle - Vector3(0, 0.5, 0)).is_empty(), "the slab is there again")
	return true


func test_a_gate_of_a_garage_flies_off() -> bool:
	await _start()
	var g: Dictionary = _world.meta.gar.gates[0]
	var index := int(g.d[0])
	var door := _world.site.doors[index]
	var middle := door.closed * door.box.get_center()
	_home.blast(middle, 1.5, 0.0, &"heat")
	await _settle()
	await _run(2.0)
	t.check(_home.gates.torn(index) and door.gone, "the leaf is torn off")
	t.check(_home.gates._torn[index].pose.origin.distance_to(door.closed.origin) > 1.0, "it lies away from its gate")
	t.check(_world.ray(middle + Vector3(g.n[0], 0, g.n[1]) * 0.5, middle - Vector3(g.n[0], 0, g.n[1]) * 0.5).is_empty(), "the gate is open")
	await _restore()
	t.check(not door.gone and not _home.gates.torn(index), "the restored gate hangs")
	return true


func test_a_door_in_a_hole_lets_through() -> bool:
	await _start()
	var door: Site.Door
	for d in _world.site.doors:
		if d.house == 0 and d.kind == "door" and absf(d.closed.origin.y - 2.8) < 0.1 and d.closed.origin.x < 6.0:
			door = d
	var at := door.closed * door.box.get_center()
	var n := door.closed.basis.z if door.box.size.z < door.box.size.x else door.closed.basis.x
	t.equal(_world.ray(at + n * 0.4, at - n * 0.4).get("door", -1), door.index, "the leaf stops a ray")
	_home.blast(at, 1.5, 0.0, &"heat")
	await _settle()
	t.check(_world.ray(at + n * 0.4, at - n * 0.4).is_empty(), "nothing is left of it")
	await _restore()
	t.equal(_world.ray(at + n * 0.4, at - n * 0.4).get("door", -1), door.index, "it hangs again")
	return true


func test_glass_stops_breaks_and_mends() -> bool:
	await _start()
	# a window of the 1st floor of house 16 that is not in a door
	var pane: Object = _glass.panes[0]
	for p: Object in _glass.panes:
		if p.door == null and p.house == 0 and p.width > 0.55 and p.height > 1.2 and p.centre().y > 0 and p.centre().y < 2.5:
			pane = p
			break
	var c: Vector3 = pane.centre()
	var n: Vector3 = pane.place().basis.z
	var list: Array = _glass.shot(c + n, c - n)
	t.check(list.size() >= 1 and list.any(func(s: Dictionary) -> bool: return s.index == pane.index), "a shot meets the pane")
	_glass.break_pane(pane.index, c + Vector3(0.1, 0.1, 0), -n)
	await _run(0.3)
	t.check(_glass.is_broken(pane.index) and pane.parts.shards.size() > 20, "shards")
	t.check(pane.parts.remains != null, "jagged shards stay in the frame")
	t.check(not _glass.shot(c + n, c - n).any(func(s: Dictionary) -> bool: return s.index == pane.index), "a shot goes through")
	await _run(3.0)
	t.check(_glass._bodies < 48, "the shards come to rest: %d" % _glass._bodies)
	t.check(_glass.knock_out(pane.index) and not _glass.knock_out(pane.index), "the last shards fall once")
	_glass.mend(pane.index)
	t.check(not _glass.shot(c + n, c - n).is_empty() and _glass._bodies == 0, "whole again")
	return true


func test_a_window_offers_the_jump_and_the_sill() -> bool:
	await _start()
	var found := 0
	var rests := 0
	var both := 0
	for p: Object in _glass.panes:
		if p.door != null or p.house != 0 or p.width < 0.5 or p.height < 1.1 or p.centre().y < 0 or p.centre().y > 2.5 or p.centre().z > 1.0:
			continue
		var c: Vector3 = p.centre()
		var inside := Vector3(c.x, 0.02, c.z + 0.75)
		found += 1
		var win: Dictionary = _glass.window_at(inside, Vector3(0, 0, -1))
		rests += int(not win.is_empty() and win.rest)
		both += int(not win.is_empty() and win.jump and win.land.z < c.z)
		t.check(_glass.window_at(inside, Vector3(0, 0, 1)).is_empty() or _glass.window_at(inside, Vector3(0, 0, 1)).index != p.index, "not with the back to it")
	t.check(found > 8 and both > found / 2, "windows with a jump: %d of %d, with a rest %d" % [both, found, rests])
	return true


func test_the_state_of_the_server_comes_at_once() -> bool:
	await _start()
	var holes: Array = []
	for i in 40:
		holes.append([2.0 + i * 1.5, 1.2 + 2.8 * (i % 5), 0.0 if i % 2 else 9.8, 1.5])
	_home.set_state(holes, [[24.0, -0.95, -9.0, 1.5], [70.0, -0.9, 20.0, 4.5]])
	await _settle()
	t.check(_home.in_hole(Vector3(2.0, 1.2, 9.8)) and _home.in_hole(Vector3(60.5, 12.4, 0.0)), "the holes are there")
	t.check(_home.crater_list().size() >= 1, "craters: %d" % _home.crater_list().size())
	print("40 holes: %.0f ms, worker %.0f ms, longest work in a frame %.1f ms (%s)" % [_home.stats.hole, _home.stats.worker, _home.stats.frame / 1000.0, _home.stats.name])
	_home.set_state([], [])
	await _settle()
	t.check(not _home.in_hole(Vector3(2.0, 1.2, 9.8)) and _home.crater_list().is_empty(), "an empty state restores")
	return true


class Net extends Node:
	signal event(ev: Dictionary)
	var welcome := {}
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)


## The events of the protocol: `welcome` of a player who comes late, `mend`, `smash`, `rebuild`.
func test_the_events_of_the_server() -> bool:
	await _start()
	var net := Net.new()
	_world.add_child(net)
	_world.modules[&"net"] = net
	net.event.connect(_home._on_event)
	net.event.connect(_glass._on_event)
	net.event.emit({"t": "welcome", "holes": [[28.0, 0.6, 0.0, 1.5]], "craters": [[24.0, -0.95, -9.0, 1.5]], "glass": [3, 7]})
	await _settle()
	t.check(_home.in_hole(Vector3(28.0, 0.6, 0.0)) and _home.dug(24.0, -9.0), "the world of the server")
	t.check(_glass.is_broken(3) and _glass.is_broken(7) and _glass._bodies == 0, "its glass is broken, nothing falls")
	net.event.emit({"t": "mend", "i": [3]})
	t.check(not _glass.is_broken(3) and _glass.is_broken(7), "a pane mends")
	net.event.emit({"t": "smash", "id": 5, "g": [3]})
	t.check(_glass.is_broken(3), "another player went through it")
	var pane: Object = _glass.panes[11]
	_glass.smash({"town": false, "index": 11}, pane.centre(), pane.place().basis.z)
	t.check(_glass.is_broken(11) and net.sent.any(func(e: Dictionary) -> bool: return e.t == "smash" and e.g == [11]), "the server hears of the own jump")
	var level: float = _home._sample(24.0, -9.0).w
	_world.player.place(Vector3(24.0, _home.surface(24.0, -9.0), -9.0), 0.0)
	for h in 8:
		net.event.emit({"t": "rebuild", "h": h, "items": [], "by": 1})
	await _settle()
	t.check(_world.player.position.y > level - 0.05, "who stood in the crater stands on the ground: %.2f, level %.2f" % [_world.player.position.y, level])
	t.check(not _home.in_hole(Vector3(28.0, 0.6, 0.0)) and not _home.dug(24.0, -9.0) and _home._holes.is_empty(), "the map is restored")
	t.check(not _glass.is_broken(3) and not _glass.is_broken(7) and not _glass.is_broken(11), "with its glass")
	_world.modules.erase(&"net")
	net.queue_free()
	return true


## Two craters that touch come in the order of the server; the second one finds a pit.
func test_craters_make_each_other_deeper() -> bool:
	await _start()
	var y: float = _home.surface(40.0, -9.0)
	_home.blast(Vector3(40.0, y, -9.0), 0.0, 1.5, &"heat")
	await _settle()
	var one: float = _home.surface(40.0, -9.0)
	_home.blast(Vector3(40.0, one, -9.0), 0.0, 1.5, &"heat")
	await _settle()
	t.check(one < y - 0.3 and _home.surface(40.0, -9.0) < one - 0.2, "%.2f, %.2f, %.2f" % [y, one, _home.surface(40.0, -9.0)])
	t.equal(_home.crater_list().map(func(c: Dictionary) -> int: return c.kind), [1, 7], "asphalt, then a pit")
	await _restore()
	return true


## The houses of the territory: a wall and a floor of 40 x 40 pieces with one hole.
func test_a_foreign_body_is_cut() -> bool:
	await _start()
	var wall := PackedVector3Array()
	var ground := PackedVector3Array()
	for i in 40:
		for k in 40:
			var a := Vector3(i, k, 0) * 0.25
			wall.append_array([a, a + Vector3(0, 0.25, 0), a + Vector3(0.25, 0, 0), a + Vector3(0.25, 0, 0), a + Vector3(0, 0.25, 0), a + Vector3(0.25, 0.25, 0)])
			var b := Vector3(i, 0, k) * 0.25
			ground.append_array([b, b + Vector3(0.25, 0, 0), b + Vector3(0, 0, 0.25), b + Vector3(0.25, 0, 0), b + Vector3(0.25, 0, 0.25), b + Vector3(0, 0, 0.25)])
	var area := func(faces: PackedVector3Array) -> float:
		var sum := 0.0
		for i in range(0, faces.size(), 3):
			sum += (faces[i + 1] - faces[i]).cross(faces[i + 2] - faces[i]).length() / 2.0
		return sum
	var hole := PackedVector4Array([Vector4(5, 5, 0, 1.5)])
	var left: float = area.call(await _home.cut(wall, hole))
	t.check(absf(100.0 - left - PI * 2.25) < 0.15, "a hole of 1.5 m in the wall: %.2f m2" % (100.0 - left))
	left = area.call(await _home.cut(ground, PackedVector4Array([Vector4(5, 0, 5, 1.5)]), 0.35))
	t.check(absf(100.0 - left - PI * 1.15 * 1.15) < 0.15, "1.15 m in the floor: %.2f m2" % (100.0 - left))
	return true


func test_the_ladder_of_the_water_tower_stays_in_a_hole() -> bool:
	await _start()
	var wt: Dictionary = _world.meta.wt
	var frame := Player.frame(wt)
	var l: Dictionary = wt.ladder
	var foot := frame * Vector3((l.X0 + l.X1) / 2.0, l.Z0 + 0.1, (l.Y0 + l.Y1) / 2.0)
	_home.blast(foot + Vector3(0, 6.0, 0), 1.5, 0.0, &"heat")
	await _settle()
	t.check(_home.in_hole(foot + Vector3(0, 6.0, 0)), "a hole at the ladder")
	_player.place(foot, wt.yaw + PI / 2.0)
	await _run(8.0, [&"forward"])
	t.check(_player.position.y > foot.y + 10.0, "he climbs past the hole: %.1f m" % (_player.position.y - foot.y))
	await _restore()
	return true


## A tile of the territory: flat ground in strips of 16 m, one for each kind, and a house without rules.
class Town extends Node3D:
	signal tile_loaded(key: String, rect: Rect2)
	signal tile_unloaded(key: String)
	const AT := Vector3(600, -5, 300)
	const RECT := Rect2(500, 200, 256, 256)
	const S := 0.8
	var here := false

	func ground_grid(x: float, z: float) -> Dictionary:
		if not here or not RECT.has_point(Vector2(x, z)):
			return {}
		var h := PackedFloat32Array()
		h.resize(129 * 129)
		h.fill(AT.y)
		return {"x0": RECT.position.x, "z0": RECT.position.y, "cell": 2.0, "nx": 129, "nz": 129, "h": h}

	func blocks() -> Array[PackedFloat32Array]:
		return [PackedFloat32Array([596, 308, 604, 308, 604, 316, 596, 316])]

	func come() -> void:
		for kind in 7:
			var a := AT + Vector3(kind * 16 - 8, 0, -8)
			var faces := PackedVector3Array()
			for i in 20:          # as fine as a real tile: one body has more faces than a query of the physics gives hits
				for k in 20:
					var c := Vector3(i, 0, k) * S
					faces.append_array([c, c + Vector3(S, 0, 0), c + Vector3(0, 0, S), c + Vector3(S, 0, 0), c + Vector3(S, 0, S), c + Vector3(0, 0, S)])
			var shape := ConcavePolygonShape3D.new()
			shape.set_faces(faces)
			var node := CollisionShape3D.new()
			node.shape = shape
			var body := StaticBody3D.new()
			body.position = a
			body.set_meta("ground", kind)
			body.set_meta("tile", "9,9")
			body.set_meta("surface", "asphalt")
			body.add_child(node)
			add_child(body)
		here = true


func test_craters_of_each_ground_in_the_territory() -> bool:
	await _start()
	var town := Town.new()
	_world.add_child(town)
	_world.modules[&"territory"] = town
	await _home.meet(town)
	var at := func(kind: int) -> Vector3: return Town.AT + Vector3(kind * 16, 0, 0)
	# the tile is not here: the crater waits
	_home.set_state([], [[Town.AT.x, Town.AT.y, Town.AT.z, 1.5]])
	await _settle()
	t.check(_home.crater_list().is_empty() and _home._waiting.size() == 1, "a crater waits for its tile")
	town.come()
	await _run(0.1)
	town.tile_loaded.emit("9,9", Town.RECT)
	await _settle()
	t.equal(_home.crater_list().size(), 1, "it comes with the tile")
	var deep: Array[float] = [Town.AT.y - _home.surface(Town.AT.x, Town.AT.z)]
	for kind in range(1, 7):
		var p: Vector3 = at.call(kind)
		t.equal(_home.blast(p, 0.0, 1.5, &"heat"), kind, "the kind of the ground")
		await _settle()
		deep.append(Town.AT.y - _home.surface(p.x, p.z))
	t.equal(_home.crater_list().map(func(c: Dictionary) -> int: return c.kind), [0, 1, 2, 3, 4, 5, 6], "all kinds")
	t.check(deep.min() > 0.25 and deep.max() < 0.8 and deep[4] < deep[1] and deep[1] < deep[0], "depths: %s" % [deep])
	for kind in 7:
		var p: Vector3 = at.call(kind)
		_player.place(p + Vector3(0, 0.5, 0), 0.0)
		await _run(0.7)
		t.check(absf(Town.AT.y - _player.position.y - deep[kind]) < 0.12, "the player in the pit of kind %d: %.2f, %.2f" % [kind, Town.AT.y - _player.position.y, deep[kind]])
	_player.place(at.call(0) + Vector3(6, 0.5, 4), 0.0)
	await _run(0.7)
	t.check(absf(Town.AT.y - _player.position.y) < 0.05, "the ground beside a pit carries him")
	# no crater under a house without rules
	_home.blast(Town.AT + Vector3(0, 0, 12), 0.0, 1.5, &"heat")
	await _settle()
	t.equal(_home.crater_list().size(), 7, "none in the house")
	_home.restore()
	await _settle()
	_player.place(Town.AT + Vector3(0, 0.5, 0), 0.0)
	await _run(0.7)
	t.check(absf(Town.AT.y - _player.position.y) < 0.05, "the ground is whole again: %.2f" % (Town.AT.y - _player.position.y))
	# more faces in the reach than one query gives hits: no body is missing, else its crater is one in earth
	_home._tile_shapes.clear()
	var ground := {"bodies": []}
	_home._bodies_in(Rect2(Town.AT.x - 8, Town.AT.z - 8, 112, 16), ground)
	t.equal(ground.bodies.size(), 7, "all bodies of the ground go to the worker")
	_world.modules.erase(&"territory")
	town.queue_free()
	return true


## Without a page the cutter is a process (Helper). A new one knows only the whole houses: it gets the holes again.
func test_the_holes_stay_after_a_new_process_of_the_cutter() -> bool:
	await _start()
	await _restore()
	var at := Vector3(28.0, 0.6, 0.0)
	var whole: int = (await _home.faces_near(at, 3.0)).size()
	_home.blast(at, 1.5, 0.0, &"heat", Vector3(0, 0, 1))
	await _settle()
	var cut: int = (await _home.faces_near(at, 3.0)).size()
	t.check(cut != whole and cut > 0, "the process knows the hole: %d faces, %d of the whole wall" % [cut, whole])
	var helper: Helper = _home._cutter._helper
	var first: int = helper._pipe.pid
	OS.execute("kill", ["-9", str(first)])      # as a fault of its own; `OS.kill` would take it out of the list of the engine
	for i in 600:
		await (t as SceneTree).process_frame
		if helper._pipe.get("pid", first) != first:
			break
	await _settle()
	t.check(helper.alive() and helper._pipe.pid != first and Files.sign == null, "a new process, and the player reads nothing")
	t.equal((await _home.faces_near(at, 3.0)).size(), cut, "the new process has the same faces round the hole")
	t.check(_home.in_hole(at), "the hole is in the field")
	var through: float = await _walk_at_facade(28.0)
	t.check(through > 0.6, "through the hole: z %.2f" % through)
	await _restore()
	t.equal((await _home.faces_near(at, 3.0)).size(), whole, "… and it mends the wall as before")
	return true


func test_z_the_world_goes() -> bool:
	_world.queue_free()
	_player.queue_free()
	await (t as SceneTree).process_frame
	return true
