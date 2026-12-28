extends RefCounted
## The own player at the windows, at a corner, in the water and as a spectator, in the real house 16.

## The window of the pane 5 of house 16 (1st floor, section A), as the module `glass` gives it.
class Glass extends Node:
	const LIFT := 0.04
	var smashed: Array[int] = []

	func window_at(feet: Vector3, forward: Vector3) -> Dictionary:
		var d := feet.z - 0.04
		if d < 0.0 or d > 1.2 or absf(feet.x - 10.685) > 0.53 or forward.z > -0.6 or feet.y < -0.2 or feet.y > 0.5:
			return {}
		return {"index": 5, "centre": Vector3(10.685, 1.57, 0.04), "along": Vector3.RIGHT, "out": Vector3.FORWARD, "width": 0.53, "height": 1.28, "dist": d,
			"lat": clampf(feet.x - 10.685, -0.02, 0.02), "sill": 0.93, "rest": true, "jump": true, "land": Vector3(10.685, 0.97, -0.81)}

	func window_point(w: Dictionary, out: float, lat: float, up: float) -> Vector3:
		return Vector3(w.centre.x, w.sill + up, w.centre.z) + w.along * lat + w.out * out

	func window_gone(_w: Dictionary) -> bool:
		return false

	func smash(w: Dictionary, _at: Vector3, _way: Vector3) -> void:
		smashed.append(w.index)

class Weapons extends Node:
	func sill_gun() -> String:
		return "bipod"

## Water with its surface at the height `level`.
class Water extends Node:
	var level := -100.0

	func water_depth(at: Vector3) -> float:
		return maxf(0.0, level - at.y)

var t: Object
var _world: World
var _player: Player
var _water: Water
var _glass: Glass


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	_player = Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	_player.add_child(camera)
	_world.add_child(_player)
	_world.player = _player
	_player.world = _world
	_player.site = _world.site
	_player.ladders = Player.ladders_of(JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/k16_meta.json")), JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/kvartal.json")))
	_glass = Glass.new()
	_water = Water.new()
	for m: Array in [[&"glass", _glass], [&"plants", _water], [&"weapons", Weapons.new()]]:
		_world.modules[m[0]] = m[1]
		_world.add_child(m[1])


func _run(seconds: float, held: Array[StringName] = []) -> void:
	for k in held:
		_player.keys[k] = true
	for i in int(seconds * 60.0):
		await (t as SceneTree).physics_frame
		_player._move_eye(1.0 / 60.0)
	_player.keys.clear()


func test_he_jumps_out_of_a_window() -> bool:
	await _start()
	_player.place(Vector3(10.685, 0.05, 0.9), 0.0)
	await _run(0.5)
	t.check(not _player.window.is_empty(), "he sees the window at %s" % _player.position)
	t.check(_player.start_vault(), "the key Space")
	await _run(0.2)
	t.check(_player.position.y > 0.3, "over the sill: %.2f" % _player.position.y)
	await _run(1.5)
	t.check(_player.position.z < -0.6 and absf(_player.position.y + 0.96) < 0.2, "he stands in the yard: %s" % _player.position)
	t.equal(_glass.smashed, [5] as Array[int], "the glass broke")
	t.check(not _player.crouched, "upright")
	return true


func test_the_gun_lies_on_the_sill() -> bool:
	await _start()
	_player.place(Vector3(10.685, 0.05, 1.0), 0.0)
	await _run(0.5)
	t.check(_player.start_mount(), "the key V")
	await _run(0.8)
	t.check(_player.mounted and absf(_player.sill - 0.93) < 0.05, "the sill is %.2f m over the feet" % _player.sill)
	t.check(absf(_player.position.z - 0.39) < 0.1, "he stands at it: z %.2f" % _player.position.z)
	t.check(absf(_player.camera.position.y - 1.33) < 0.05, "the eye is behind the gun: %.2f" % _player.camera.position.y)
	_player.look(3.0, -2.0)
	t.check(absf(_player.yaw) < 0.88 and _player.pitch > -0.81, "he turns only as far as the gun: %.2f, %.2f" % [_player.yaw, _player.pitch])
	_player._end_mount()
	t.check(not _player.mounted and is_nan(_player.sill), "up again")
	return true


func test_the_head_goes_round_a_corner_and_stops_at_a_wall() -> bool:
	await _start()
	_player.place(Vector3(24, -0.9, -9), PI)
	_player.pitch = 0.0
	await _run(0.5)
	await _run(0.6, [&"peek_left"])
	t.check(_player.peek < -0.95 and _player.camera.position.x > 0.4, "free to the left: %.2f, the eye at %s" % [_player.peek, _player.camera.position])
	_player.peek = 0.0
	# the facade of house 16 on his right side
	_player.place(Vector3(20.5, -0.9, -0.4), PI / 2.0)
	await _run(0.5)
	await _run(0.6, [&"peek_right"])
	var right := _player.peek
	_player.peek = 0.0
	_player.place(Vector3(20.5, -0.9, -0.4), -PI / 2.0)
	await _run(0.3)
	await _run(0.6, [&"peek_right"])
	t.check(minf(right, _player.peek) < 0.6 and maxf(right, _player.peek) > 0.95, "the wall stops the head on its side only: %.2f and %.2f" % [right, _player.peek])
	_player.peek = 0.0
	return true


func test_he_swims_and_dives_and_loses_air() -> bool:
	await _start()
	_player.place(Vector3(24, -0.9, -9), PI)
	_player.pitch = 0.0
	_water.level = 2.0
	await _run(4.0)
	t.check(_player.swims and absf(_water.level - _player.position.y - Player.FLOAT) < 0.15, "he floats: %.2f m of water over the feet" % (_water.level - _player.position.y))
	t.check(not _player.under and _player.air == Player.AIR, "with the head out")
	var from := _player.position
	await _run(2.0, [&"forward"])
	var way := Vector2(_player.position.x - from.x, _player.position.z - from.z).length()
	t.check(way > 1.5 and way < 4.0, "2 s of swimming: %.2f m" % way)
	await _run(2.0, [&"crouch"])
	t.check(_player.under and _player.air < Player.AIR - 0.5, "a dive takes air: %.1f s left" % _player.air)
	await _run(3.0, [&"jump"])
	t.check(not _player.under and _player.air > Player.AIR - 0.5, "up again he breathes: %.1f s" % _player.air)
	_water.level = -100.0
	await _run(1.0)
	t.check(not _player.swims and _player.on_floor, "on dry ground he stands")
	return true


func _press(action: StringName, down: bool) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = down
	if down:
		Input.action_press(action)
	else:
		Input.action_release(action)
	_player._unhandled_input(e)


func test_the_key_that_gets_up_does_nothing_more() -> bool:
	await _start()
	_water.level = -100.0
	_player.active = true
	_player.place(Vector3(24, -0.9, -9), PI)
	_player.pitch = 1.2
	await _run(0.6)
	_player.toggle_prone()
	_player.show_view(0.05)
	t.check(_player.prone and _player.pitch > 0.7, "the look goes down slowly: %.2f" % _player.pitch)
	for i in 10:
		_player.show_view(0.05)
	t.check(_player.pitch <= 0.61, "as far as a lying man looks up: %.2f" % _player.pitch)
	_press(&"jump", true)
	var high := _player.position.y
	for i in 12:
		await (t as SceneTree).physics_frame
		high = maxf(high, _player.position.y)
	t.check(not _player.prone and high < -0.6, "up from the ground, no jump: %.2f" % high)
	_press(&"jump", false)
	_press(&"jump", true)
	for i in 12:
		await (t as SceneTree).physics_frame
		high = maxf(high, _player.position.y)
	_press(&"jump", false)
	t.check(high > -0.5, "the next press jumps: %.2f" % high)
	_player.active = false
	_player.pitch = 0.0
	return true


func test_a_hand_reaches_through_the_wire_of_a_fence() -> bool:
	await _start()
	var wires := 0
	for node in _world.site.solids:
		if not node.get_parent().get_meta("see_through", false):
			continue
		var f := (node.shape as ConcavePolygonShape3D).get_faces()
		var middle := (f[0] + f[1] + f[2]) / 3.0
		var n := (f[1] - f[0]).cross(f[2] - f[0]).normalized() * 0.4
		# another suite can have its own site at the same place: the wire is known by its meta
		var wire := func(hit: Dictionary) -> bool: return not hit.is_empty() and hit.collider.get_meta("see_through", false)
		t.check(wire.call(_world.ray(middle + n, middle - n)), "the wire stops a body")
		t.check(not wire.call(_world.touch(middle + n, middle - n)), "and no hand")
		wires += 1
	t.check(wires > 0, "the fence of the water tower")
	return true


func test_a_spectator_flies_through_walls() -> bool:
	await _start()
	_player.place(Vector3(20.5, 1.0, -3.0), PI)
	_player.flies = true
	await _run(1.0, [&"forward"])
	t.check(absf(_player.position.z - 5.0) < 0.3, "8 m in one second, through the facade: z %.2f" % _player.position.z)
	t.equal(_player.aimed_door(), -1, "he opens no door")
	_player.active = true
	t.check(not _player.can_act(), "he uses nothing")
	await _run(0.5, [&"jump", &"sprint"])
	t.check(_player.position.y > 10.0, "fast up: %.1f" % _player.position.y)
	_player.flies = false
	_world.free()
	_world = null
	return true
