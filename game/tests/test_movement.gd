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


# ---------------------------------------------------------------- over a low fence

## The middle of an empty field high over the site.
const FIELD := Vector3(300, 60, 300)


## A field with boxes [middle, size, turn about X], the player on it at `z` m before its middle: he looks along −Z.
func _field(boxes: Array[Array], z := 1.0, slope := 0.0) -> Node3D:
	await _start()
	var field := Node3D.new()
	_world.add_child(field)
	field.position = FIELD
	for b: Array in [[Vector3(0, -0.5, 0), Vector3(30, 1, 30)]] + boxes:
		var body := StaticBody3D.new()
		var node := CollisionShape3D.new()
		node.shape = BoxShape3D.new()
		node.shape.size = b[1]
		body.add_child(node)
		body.position = b[0]
		if b[1].z < 30.0:
			body.rotation.x = -slope         # a fence stands upright on a slope
		field.add_child(body)
	field.rotation.x = slope
	_player.active = false
	_player.place(FIELD + Vector3(0, 0.05 - tan(slope) * z, z), 0.0)
	_player.reset_physics_interpolation()
	await _run(0.3)
	return field


## A fence across the way, `high` m.
func _panel(high: float, thick := 0.16) -> Array:
	return [Vector3(0, high / 2.0, 0), Vector3(8, high, thick)]


## The time of the vault that runs.
func _flight() -> float:
	var ticks := 0
	while _player._vault and ticks < 120:
		await _run(1.0 / 60.0)
		ticks += 1
	return ticks / 60.0


func test_he_vaults_over_low_fences() -> bool:
	for high: float in [0.8, 1.2, 1.35, 1.5]:
		for thick: float in [0.05, 0.16, 0.4]:
			var field := await _field([_panel(high, thick)], 0.8)
			t.check(_player.start_vault(), "Space before %.2f m, %.2f m thick" % [high, thick])
			var top := -INF
			var ticks := 0
			while _player._vault and ticks < 120:
				await _run(1.0 / 60.0)
				ticks += 1
				if absf(_player.position.z - FIELD.z) < 0.12:
					top = maxf(top, _player.position.y - FIELD.y)
			t.check(ticks >= 30 and ticks <= 42, "%.2f m in %.2f s" % [high, ticks / 60.0])
			t.check(top >= high and top < high + 0.1, "the feet pass over it at %.2f m" % top)
			await _run(0.4)
			var at := _player.position - FIELD
			t.check(at.z < -0.5 and at.z > -1.6 and absf(at.y) < 0.05 and _player.on_floor, "he stands behind it: %s" % at)
			t.check(not _player.crouched and _player._tilt.length() < 0.01, "upright, the view is level")
			field.free()
	return true


func test_a_wire_without_thickness_is_a_fence_too() -> bool:
	for high: float in [1.2, 1.8]:
		var field := await _field([], 0.8)
		var wire := ConcavePolygonShape3D.new()
		wire.backface_collision = true
		var a := Vector3(-4, 0, 0)
		var b := Vector3(4, high, 0)
		wire.set_faces([a, Vector3(4, 0, 0), b, a, b, Vector3(-4, high, 0)])
		var body := StaticBody3D.new()
		var node := CollisionShape3D.new()
		node.shape = wire
		body.add_child(node)
		field.add_child(body)
		await _run(0.1)
		t.equal(_player.start_vault(), high < 1.4, "a wire of %.1f m" % high)
		await _flight()
		field.free()
	return true


func test_a_run_keeps_its_speed_over_a_fence() -> bool:
	var field := await _field([_panel(1.2)], 6.0)
	var ticks := 0
	while _player.window.is_empty() and ticks < 180:
		await _run(1.0 / 60.0, [&"forward", &"sprint"])
		ticks += 1
	var before := -_player.velocity.z
	t.check(before > 4.0 and _player.start_vault(), "he runs at it with %.1f m/s" % before)
	var last := _player.position.z
	var most := 0.0
	var least := INF
	ticks = 0
	while _player._vault and ticks < 120:
		await _run(1.0 / 60.0, [&"forward", &"sprint"])
		most = maxf(most, (last - _player.position.z) * 60.0)
		least = minf(least, (last - _player.position.z) * 60.0)
		last = _player.position.z
		ticks += 1
	t.check(ticks >= 28 and ticks <= 42, "over it in %.2f s" % (ticks / 60.0))
	t.check(least > 2.0 and most < before * 1.6, "no jerk: %.1f to %.1f m/s" % [least, most])
	t.check(-_player.velocity.z > before * 0.9, "behind it %.1f m/s" % -_player.velocity.z)
	field.free()
	return true


func test_what_he_cannot_vault() -> bool:
	var no: Array[Array] = [
		["a fence of 1.8 m", [_panel(1.8)]],
		["a wall 0.5 m behind it", [_panel(1.2), [Vector3(0, 1.5, -0.6), Vector3(8, 3, 0.2)]]],
		["a window behind it: free air from 1 m to 2 m", [_panel(1.0), [Vector3(0, 0.5, -0.6), Vector3(8, 1.0, 0.2)], [Vector3(0, 2.5, -0.6), Vector3(8, 1.0, 0.2)]]],
		["an opening in a wall", [_panel(0.9), [Vector3(0, 2.6, 0), Vector3(8, 1.0, 0.16)]]],
		["a box where he lands", [_panel(1.2), [Vector3(0, 0.5, -1.0), Vector3(8, 1.0, 1.6)]]],
		["a table", [[Vector3(0, 0.4, -0.6), Vector3(3, 0.8, 1.4)]]],
		["a terrace", [[Vector3(0, 0.5, -5), Vector3(8, 1.0, 10)]]],
		["a step", [_panel(0.3)]]]
	for n: Array in no:
		var boxes: Array[Array] = []
		boxes.assign(n[1])
		var field := await _field(boxes, 0.8)
		t.check(not _player.start_vault(), "%s stops him: %s" % [n[0], _player.window])
		field.free()
	# he looks along the fence
	var field := await _field([_panel(1.2)], 0.5)
	_player.yaw = PI / 2.0
	await _run(0.1)
	t.check(not _player.start_vault(), "no vault beside a fence")
	field.free()
	return true


func test_he_vaults_beside_a_post_and_over_a_picket_fence() -> bool:
	var field := await _field([_panel(1.2), [Vector3(0.1, 1.0, 0), Vector3(0.1, 2.0, 0.1)]], 0.8)
	t.check(_player.start_vault() and absf(_player.window.centre.x - FIELD.x) > 0.15, "beside the post")
	await _flight()
	t.check(_player.position.z < FIELD.z - 0.4, "over it")
	field.free()
	var pickets: Array[Array] = [[Vector3(0, 0.35, 0), Vector3(8, 0.1, 0.05)], [Vector3(0, 0.8, 0), Vector3(8, 0.1, 0.05)]]
	for i in range(-15, 16):
		pickets.append([Vector3(i * 0.14, 0.5 + 0.02 * (i % 2), 0.04), Vector3(0.08, 1.0 + 0.04 * (i % 2), 0.03)])
	field = await _field(pickets, 0.8)
	t.check(_player.start_vault(), "pickets with gaps")
	await _flight()
	t.check(_player.position.z < FIELD.z - 0.4, "over them")
	field.free()
	return true


func test_he_vaults_on_a_slope() -> bool:
	for slope: float in [0.25, -0.25]:
		var field := await _field([_panel(1.2)], 0.8, slope)
		t.check(_player.start_vault(), "a fence on a slope of 14°, %s" % ("up" if slope > 0.0 else "down"))
		var time := await _flight()
		t.check(time > 0.48 and time < 0.72, "in %.2f s" % time)
		await _run(0.5)
		var at := field.to_local(_player.position)
		t.check(at.z < -0.4 and at.y > -0.05 and at.y < 0.15, "he stands on the ground behind it: %s" % at)
		field.free()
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
