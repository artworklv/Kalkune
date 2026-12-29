extends RefCounted
## The holes of the dead on a floor of 60 × 60 m: their states, the ground, `bblock`, the last hole after a blast.

const FRAME := 1.0 / 30.0

class Net:
	extends Node
	var mode := "play"
	var alive := true

class Players:
	extends Node
	var feet: Array[Vector3] = []

	func living() -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for p in feet:
			out.append({"feet": p})
		return out

class Hud:
	extends Node
	var notes: Array = []

	func note(parts: Array) -> void:
		notes.append(parts)

class Shakes:
	extends Node
	var count := 0

	func quake(_at: Vector3, _power: float) -> void:
		count += 1

## The ground that breaks: module `destruction`.
class Ground:
	extends Shakes
	var asked: Array[int] = []
	var opened: Array[int] = []
	var closed: Array[int] = []

	func prepare_burrow(id: int, _at: Vector3, _radius: float) -> bool:
		asked.append(id)
		return true

	func open_burrow(id: int) -> void:
		opened.append(id)

	func close_burrow(id: int) -> void:
		closed.append(id)

class Land:
	extends Node
	var loaded := true

	func ready_at(_x: float, _z: float, _y := NAN) -> bool:
		return loaded

var t: Object
var _world: World
var _holes: ZombieBurrows
var _players := Players.new()
var _hud := Hud.new()
var _territory := Land.new()
var _refused: Array[int] = []
var _now := 100.0


func _solid(at: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	body.add_child(shape)
	_world.add_child(body)
	body.position = at
	return body


func _start() -> void:
	if _world:
		_holes.clear()
		_refused.clear()
		_hud.notes.clear()
		_players.feet.clear()
		_territory.loaded = true
		return
	var tree: SceneTree = t
	_world = World.new()
	tree.root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.player = player
	_world.add_child(player)
	player.set_physics_process(false)
	camera.make_current()
	for row: Array in [[&"net", Net.new()], [&"players", _players], [&"hud", _hud], [&"territory", _territory]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_solid(Vector3(0, -0.5, 0), Vector3(60, 1, 60), Site.LAYER_WORLD)
	_solid(Vector3(10, 2.0, 0), Vector3(4, 0.2, 4), Site.LAYER_WORLD)      # a roof
	_solid(Vector3(-10, 0.2, 0), Vector3(1, 0.4, 1), 128)                 # a low thing of the street
	_holes = ZombieBurrows.new(_world, ZombieEffects.new(_world))
	_world.add_child(_holes)
	_holes.refuses.connect(func(id: int) -> void: _refused.append(id))
	await tree.physics_frame
	await tree.physics_frame


func _send(id: int, at: Vector3, st: String, more := {}) -> void:
	_holes.take([{"id": float(id), "p": [at.x, at.y, at.z], "r": 0.7, "g": 0.0, "st": st, "at": _now + 2.0}.merged(more, true)])


func _run(seconds: float) -> void:
	for i in roundi(seconds / FRAME):
		_now += FRAME
		_holes.step(FRAME, _now)


func test_the_states() -> bool:
	await _start()
	_send(1, Vector3(3, 0.1, 5), "sign")
	_run(1.0)
	var b := _holes.all[1]
	t.check(b.stands and b.swell > 0.5 and b.open == 0.0 and absf(b.place.origin.y) < 0.01, "a sign swells on the ground of the page: %s" % [_holes.stats()])
	_run(1.0)
	_send(1, Vector3(3, 0.1, 5), "open")
	_run(60.0)
	t.check(b.open == 1.0 and _holes._near.visible_instance_count + _holes._far.visible_instance_count == 1, "a hole that gives nothing for a minute stays open")
	_send(1, Vector3(3, 0.1, 5), "closed")
	_run(5.0)
	t.check(b.open == 0.0 and b.swell == 1.0, "closed: loose soil")
	_run(ZombieBurrows.LIES + ZombieBurrows.SINKS)
	t.equal([_holes.all.size(), _holes.visible], [0, false], "then nothing")
	_send(2, Vector3(3, 0, 5), "sign")
	_run(1.0)
	_send(2, Vector3(3, 0, 5), "closed")
	_run(1.0)
	t.equal(_holes.all.size(), 0, "a sign that moved is gone at once")
	return true


func test_the_ground_opens_at_the_break_and_closes_after_it() -> bool:
	await _start()
	var ground := Ground.new()
	_world.modules[&"destruction"] = ground
	_send(1, Vector3(3, 0.0, 5), "sign", {"at": _now + 3.0})
	_run(0.8)
	t.equal(ground.asked, [], "3 s before the break nobody asks for the hole")
	_run(0.5)
	t.equal([ground.asked, ground.opened], [[1], []], "2 s before it the hole is made, and waits")
	_run(1.8)
	_send(1, Vector3(3, 0.0, 5), "open", {"at": _now})
	_run(1.0)
	t.equal(ground.opened, [], "the crust still covers it")
	_run(0.5)
	t.equal([ground.opened, snappedf(_holes.all[1].since, 0.1)], [[1], 1.5], "it opens once, when the crust goes")
	_send(1, Vector3(3, 0.0, 5), "closed")
	_run(2.0)
	t.equal(ground.closed, [1], "closed: the ground is whole")
	_run(1.0)
	t.equal(ground.closed, [1], "once")
	_send(2, Vector3(3, 0.0, 5), "open", {"at": _now - 40.0})
	_run(0.5)
	t.equal([ground.asked, ground.opened], [[1, 2], [1, 2]], "a page that comes late gets the hole at once")
	_holes.clear()
	t.equal(ground.closed, [1, 2], "nothing stays after the link")
	_holes.clear()
	_world.modules.erase(&"destruction")
	ground.free()
	return true


## The rim of the soil and of the clips is the same circle.
func test_the_rim() -> bool:
	t.check(absf(ZombieBurrows.RIM_OF * 0.7 - float(ZombieClimb.data.rim)) < 1e-6 and absf(ZombieBurrows.RIM_OF * 1.4 - float(ZombieClimb.data.big_rim)) < 1e-6, "0.55 m, and 1.1 m for a boss")
	var plates := ZombieBurrows._plates()
	for p in plates:
		t.check(p.ring.size() >= 3 and Geometry2D.is_point_in_polygon(p.middle, p.ring), "a plate is round its middle")
	return true


func test_a_late_page_has_the_holes_as_they_are() -> bool:
	await _start()
	var row := func(id: int, x: float, st: String) -> Dictionary: return {"id": float(id), "p": [x, 0.0, 5.0], "r": 0.7, "g": 0.0, "st": st, "at": 50.0}
	_holes.take([row.call(1, 0.0, "open"), row.call(2, 4.0, "closed"), row.call(3, 8.0, "sign")], true)
	t.equal(_holes.all.keys(), [1, 3], "a closed one is no news")
	t.equal(_holes.all[1].open, 1.0, "the open one is open in the first picture")
	return true


func test_a_page_refuses_only_a_spot_that_it_can_judge() -> bool:
	await _start()
	_send(1, Vector3(10, 0, 0), "sign")
	_send(2, Vector3(-10, 0, 0.2), "sign")
	_send(3, Vector3(0, 0, 8), "sign")
	_run(0.5)
	t.equal(_refused.size(), 1, "one refusal in a second")
	_run(1.3)
	_refused.sort()
	t.equal(_refused, [1, 2], "under a roof, on a thing; the free one is good")
	_run(3.0)
	t.equal(_refused.size(), 2, "each one once")
	await _start()
	_players.feet = [Vector3(9, 0, 0)]
	_send(4, Vector3(10, 0, 0), "sign")
	_run(1.9)
	t.equal(_refused, [], "another player is nearer: his page looks")
	await _start()
	_territory.loaded = false
	_send(5, Vector3(0, 0, 8), "sign")
	_run(1.0)
	t.equal(_refused, [], "the ground can still load")
	_run(0.9)
	t.equal(_refused, [5], "shortly before the break it is too late")
	await _start()
	_territory.loaded = false
	_send(6, Vector3(0, 0, 8), "open")
	_run(3.0)
	t.equal(_refused, [], "an open hole is not refused")
	return true


func test_a_silent_link_leaves_no_shaking_ground() -> bool:
	await _start()
	var shakes := Shakes.new()
	_world.modules[&"destruction"] = shakes
	_world.add_child(shakes)
	_send(1, Vector3(0, 0, 8), "sign")
	_run(1.0)
	t.check(shakes.count > 1, "a sign shakes")
	_run(1.0 + ZombieBurrows.LOST + 0.5)
	var was := shakes.count
	_run(10.0)
	t.equal(shakes.count, was, "the answer never came: it is still")
	_world.modules.erase(&"destruction")
	shakes.free()
	return true


func test_a_thing_on_an_open_hole_does_not_hide_it() -> bool:
	await _start()
	_send(1, Vector3(-10, 0, 0.2), "open")
	_run(1.0)
	t.check(_holes.all[1].stands and absf(_holes.all[1].place.origin.y) < 0.01 and _holes._near.visible_instance_count + _holes._far.visible_instance_count == 1, "it lies on the ground under the thing")
	return true


## One grenade makes a hole narrower for all its life, the traces of a closed one stay, also for a page that comes late (#221).
func test_blasts_in_a_hole() -> bool:
	await _start()
	var ground := Ground.new()
	_world.modules[&"destruction"] = ground
	var at := Vector3(3, 0, 5)
	_send(1, at, "open", {"at": _now})
	_run(3.0)
	var b := _holes.all[1]
	t.check(_holes.mouth(at + Vector3(0.4, 0.05, 0)) == b and _holes.mouth(at + Vector3(0.7, 0.05, 0)) == null and _holes.mouth(at + Vector3(0, 0.6, 0)) == null, "what comes over the mouth falls in")
	var eye := at + Vector3(0, 1.6, 3.0)
	t.check(_holes.aimed(eye, eye.direction_to(at)) == b and _holes.aimed(eye, eye.direction_to(at + Vector3(1, 0, 0))) == null, "the eye looks into it")
	t.check(_holes.aimed(at + Vector3(0, 1.6, 6.0), Vector3(0, -1.6, -6.0).normalized()) == null, "too far away")
	_holes.blast(at - Vector3(0, 1.2, 0))
	_send(1, at, "open", {"d": 1.0})
	_run(2.0)
	t.equal([_hud.notes.size(), _hud.notes[0][1], b.open], [1, "The hole is damaged. One more grenade closes it", ZombieBurrows.HURT], "the edge fell in")
	_run(100.0)
	t.equal(b.open, ZombieBurrows.HURT, "nothing repairs it")
	_send(1, at, "closed", {"d": 2.0, "x": 1.0})
	_run(60.0)
	t.equal([ground.closed, b.open, b.swell], [[1], 0.0, ZombieBurrows.LEFT], "closed: its traces stay")
	_send(1, at, "healed")
	_run(10.0)
	t.equal(_holes.all.size(), 0, "until it heals")
	# C4
	_send(2, at, "open", {"at": _now})
	_run(3.0)
	var hole := _holes.cave_in(2)
	t.check(hole.kind == 0 and hole.at.distance_to(at) < 0.01 and ground.closed == [1, 2], "gone at once")
	_send(2, at, "closed", {"x": 2.0})
	_run(1.0)
	t.equal(_holes.cave_in(99), {}, "a hole that this page does not know")
	# a late page
	_holes.clear()
	_hud.notes.clear()
	var row := func(id: int, x: float, more: Dictionary) -> Dictionary: return {"id": float(id), "p": [x, 0.0, 5.0], "r": 0.7, "g": 0.0, "st": "open", "at": 0.0}.merged(more, true)
	_holes.take([row.call(3, 3.0, {"d": 1.0}), row.call(4, 6.0, {"st": "closed", "x": 1.0}), row.call(5, 9.0, {"st": "closed"})], true)
	_holes.take_scars([[6.0, 12.0, 0.0, 5.0, 0.0, 0.7], [7.0, 15.0, 0.0, 5.0, 0.0, 0.7, 1.0]])
	_run(30.0)
	t.equal(_holes.all.keys().map(func(id: int) -> Array: return [id, _holes.all[id].st, _holes.all[id].open, _holes.all[id].swell]),
		[[3, "open", ZombieBurrows.HURT, 1.0], [4, "closed", 0.0, ZombieBurrows.LEFT], [6, "open", 1.0, 1.0], [7, "closed", 0.0, ZombieBurrows.LEFT]], "it sees the same")
	t.equal(_hud.notes, [], "and hears nothing of the past")
	_holes.clear()
	_world.modules.erase(&"destruction")
	ground.free()
	return true


func test_the_last_hole_stays_open_after_a_blast() -> bool:
	await _start()
	_send(1, Vector3(0, 0, 8), "open")
	_send(2, Vector3(5, 0, 8), "open")
	_run(1.0)
	_holes.blast(Vector3(5, 0.3, 8))
	_run(0.1)
	_send(2, Vector3(5, 0, 8), "closed")
	_run(2.0)
	t.equal(_hud.notes, [], "it closed: nothing to say")
	_holes.blast(Vector3(0, 0, 9.8))
	_run(2.0)
	t.equal(_hud.notes, [], "1.8 m away is no hit")
	_holes.blast(Vector3(0, 0, 9.2))
	_run(1.0)
	t.equal([_hud.notes.size(), _hud.notes[0][1], _holes.all[1].open], [1, "The last hole stays open", 1.0], "the page says why it is open")
	_world.free()
	return true
