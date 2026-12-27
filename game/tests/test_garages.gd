extends RefCounted
## The garages of the real site: the gates, the light and the cars in the boxes, and a car of the real physics at a gate.

const Ground := preload("res://tests/driving_ground.gd")

class Lamps extends Node:
	var sky: Dictionary[int, float] = {}

	func set_sky(lamp: int, part: float) -> void:
		sky[lamp] = part

class Destruction extends Node:
	signal hole_made(house: int, at: Vector3, radius: float)
	signal restored(house: int)

var t: Object
var _place: SubViewport
var _world: World
var _garages: Node
var _lamps := Lamps.new()
var _destruction := Destruction.new()


func _start() -> void:
	if _world:
		return
	_world = World.new()
	_place = Ground.room(t)
	_place.add_child(_world)
	Ground.fast(3)
	_world.site = Site.new()
	_world.add_child(_world.site)
	await _world.site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	_world.meta = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/k16_meta.json"))
	for m: Array in [[&"lamps", _lamps], [&"destruction", _destruction]]:
		_world.modules[m[0]] = m[1]
		_world.add_child(m[1])
	_garages = load("res://garages/garages.gd").new()
	_world.modules[&"garages"] = _garages
	_world.add_child(_garages)
	_garages.setup(_world)
	await _pass(0.2)


func _pass(s: float) -> void:
	for i in roundi(s * 60.0):
		await (t as SceneTree).physics_frame


## The middle of a box, `up` above its floor, `part` of the way from the gate to the back wall.
func _in(b: Object, up := 1.0, part := 0.5) -> Vector3:
	var p: Vector2 = b.corner + b.along * 0.5 + b.into * part
	return Vector3(p.x, b.heights.x + up, p.y)


func test_the_boxes() -> bool:
	await _start()
	t.equal(_garages.boxes.size(), 117, "117 boxes")
	var wrong := 0
	for b: Object in _garages.boxes:
		wrong += int(_garages.box_at(_in(b)) != b) + int(_garages.box_at(_in(b, 0.5, -0.4)) == b)
	t.check(wrong <= 1, "each middle is in its box (two boxes of the plan overlap), the place before the gate is not: %d" % wrong)
	t.equal(_garages.boxes.filter(func(b: Object) -> bool: return b.leaves.size() == 1).size() > 0, true, "some gates have one leaf that swings up")
	return true


func test_both_leaves_open_and_shut_together() -> bool:
	await _start()
	var b: Object = _garages.boxes.filter(func(x: Object) -> bool: return x.leaves.size() == 2)[0]
	var doors: Array = b.leaves.map(func(i: int) -> Site.Door: return _world.site.doors[i])
	var told := []
	var hear := func(i: int, angle: float) -> void: told.append([i, angle])
	_world.site.used.connect(hear)
	t.equal(_garages.openness(b), 0.0, "a gate begins shut")
	_world.site.use(b.leaves[1], _in(b, 1.6, -0.4))
	await _pass(2.0)
	t.check(is_equal_approx(_garages.openness(b), 1.0), "one key opens both leaves: %s" % _garages.openness(b))
	t.check(doors[0].angle * doors[1].angle < 0.0, "to the two sides")
	t.equal(told.size(), 2, "the server hears both leaves")
	_world.site.use(b.leaves[0], _in(b, 1.6, 0.5))
	await _pass(2.0)
	t.equal(_garages.openness(b), 0.0, "and from the inside shuts both")
	_world.site.used.disconnect(hear)
	return true


func test_the_day_and_the_car_in_a_box() -> bool:
	await _start()
	var b: Object = _garages.boxes.filter(func(x: Object) -> bool: return x.car != Vector3.INF and x.leaves.size() == 1)[0]
	t.check(absf(_lamps.sky[b.lamp] - 0.05) < 1e-6, "a shut box is dark")
	var out := _in(b, 1.6, -0.5)
	t.check(_garages.hides(b.car, out), "its car is not drawn for an eye outside")
	t.check(not _garages.hides(b.car, _in(b, 1.6)), "but for an eye in the box")
	t.check(not _garages.hides(b.car + Vector3(0, 0, 6), out) or _garages.box_at(b.car + Vector3(0, 0, 6)) != null, "a car on the road is drawn")
	_world.site.use(b.leaves[0], out)
	await _pass(2.0)
	t.check(not _garages.hides(b.car, out), "the open gate shows it")
	t.check(absf(_lamps.sky[b.lamp] - 0.5) < 0.01, "and lets the day in: %s" % _lamps.sky[b.lamp])
	_world.site.use(b.leaves[0], out)
	await _pass(2.0)
	_destruction.hole_made.emit(6, _in(b, 1.0, 1.0), 0.8)
	await _pass(0.3)
	t.check(not _garages.hides(b.car, out) and absf(_lamps.sky[b.lamp] - 0.5) < 0.01, "a hole in the back wall too")
	_destruction.restored.emit(-1)
	await _pass(0.3)
	t.check(_garages.hides(b.car, out), "until the houses are whole again")
	return true


func test_a_car_stops_at_a_shut_gate_and_drives_in_through_an_open_one() -> bool:
	await _start()
	var ground := Ground.new()
	_place.add_child(ground)
	var kind := Ground.car_kind()
	var b: Object = _garages.boxes.filter(func(x: Object) -> bool: return x.car != Vector3.INF and x.leaves.size() == 2)[3]
	var into: Vector2 = b.into.normalized()
	var yaw := atan2(-into.x, -into.y)
	var car: Chassis = null
	for open: bool in [false, true]:
		if open:
			_world.site.use(b.leaves[0], _in(b, 1.6, -0.4))
			await _pass(2.0)
			ground.all.clear()
			car.queue_free()
		var from := Vector3(b.car.x, b.car.y + 0.1, b.car.z) - Vector3(into.x, 0, into.y) * 6.5
		car = ground.add(kind, from, yaw)
		await _pass(0.7)
		car.driven = true
		car.throttle = 1.0
		for i in 240:
			await _pass(1.0 / 60.0)
			car.throttle = 1.0 if car.only_brake == 0.0 and Vector2(car.linear_velocity.x, car.linear_velocity.z).length() < 2.0 else 0.0
			if open and Vector2(car.position.x - b.car.x, car.position.z - b.car.z).dot(into) > -0.3:
				car.only_brake = 1.0
		var left := -Vector2(car.position.x - b.car.x, car.position.z - b.car.z).dot(into)
		if open:
			t.check(_garages.box_at(car.position + Vector3(0, 0.5, 0)) == b and left < 1.0, "it stands in the box, %s m before the place" % left)
		else:
			t.check(left > 1.5, "the shut gate stops it %s m before the place of the box" % left)
	Ground.fast(1)
	_place.queue_free()
	return true
