extends "res://tests/vehicle_stage.gd"
## A vehicle runs over zombies (issue 183): what the page of the driver does before the server answers.

## The module `zombies` with bodies that stand where the test puts them.
class Horde extends Node:
	var stand: Array[Dictionary] = []
	var dead := PackedVector3Array()
	var hits: Array[Array] = []
	var all := {}
	var vehicles: Node                 ## with it, those with `hull` stand before the hulls, as `_keep_out` of the real zombies
	var hulls := ZombieHulls.new()

	func _process(_delta: float) -> void:
		if vehicles:
			hulls.begin(vehicles, Vector3.ZERO)
			for z in stand:
				if z.get("hull", false):
					z.feet = hulls.out(z.feet, 0.7 if z.crouched else 1.7)

	func put(at: Vector3, kg := 75.0, heavy := 1.0, low := false) -> void:
		stand.append({"id": stand.size() + 1, "feet": at, "velocity": Vector3.ZERO, "crouched": low, "kg": kg, "r": 0.3, "heavy": heavy})

	func car_bodies(at: Vector3, reach: float) -> Array[Dictionary]:
		return stand.filter(func(z: Dictionary) -> bool: return z.feet.distance_to(at) <= reach)

	func lying(_at: Vector3, _reach: float) -> PackedVector3Array:
		return dead

	func run_over(id: int, push: Vector3, _at: Vector3, damage: float, _armour: bool) -> void:
		hits.append([id, push, damage])
		stand = stand.filter(func(z: Dictionary) -> bool: return z.id != id)

const TICK := 1.0 / 60.0

var _horde: Horde


## Vehicle `c` at the origin with `speed` m/s to −z.
func _drive(c: int, speed: float) -> Vehicle:
	await _join()
	if _horde:
		_horde.free()
	_horde = Horde.new()
	_world.modules[&"zombies"] = _horde
	_world.add_child(_horde)
	for o: Vehicle in _v.list:
		o.put(Transform3D(Basis.IDENTITY, Vector3(100.0 + 10.0 * o.c, 0.02, 60.0)))
		o.body.put(o.transform)
	var v: Vehicle = _v.list[c]
	v.put(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)))
	v.body.put(v.transform, Vector3(0, 0, -speed))
	v.body.wake()
	v.body.driven = true
	v.body.throttle = 0.0
	v.body.back = 0.0
	v.velocity = Vector3(0, 0, -speed)
	_net.sent.clear()
	return v


func test_a_car_loses_speed_at_a_body_and_shakes_over_it() -> bool:
	var v := await _drive(0, 15.0)
	_horde.put(Vector3(0.1, 0, -5))
	var before := 0.0
	var after := 0.0
	var shake := 0.0
	var was := 0.0
	for i in 40:
		await _pass(TICK)
		var goes := -v.body.linear_velocity.z
		if _horde.hits.is_empty():
			before = goes
		elif after == 0.0:
			after = goes
		else:
			shake = maxf(shake, absf(v.body.linear_velocity.y - was) / TICK)
		was = v.body.linear_velocity.y
	t.check(absf(before - after - 2.0) < 0.3, "15 m/s: it loses 2 m/s: %.2f, then %.2f" % [before, after])
	t.check(shake > 3.0 and v.body.global_basis.y.y > 0.97, "its wheels climb over the body: %.1f m/s², upright %.3f" % [shake, v.body.global_basis.y.y])
	var told := _net.got("zrun")
	t.equal(told.size(), 1, "one message for one body")
	if told:
		t.check(absf(told[0].v - before) < 0.4 and absf(told[0].s - 0.12) < 0.05 and told[0].w == 0, "its speed and the place on the bumper: %s" % told[0])
	t.check(_horde.hits[0][2] > 100.0, "this page expects the death: %.0f" % _horde.hits[0][2])
	t.equal(_net.got("crash").size(), 0, "a body is no crash")
	return true


func test_many_bodies_stop_a_car_and_it_can_go_back() -> bool:
	var v := await _drive(0, 12.0)
	for i in 6:
		_horde.put(Vector3(0.3 * (i % 3 - 1), 0, -4.5 - 1.1 * i))
	v.body.throttle = 1.0
	var least := INF
	for i in 70:
		await _pass(TICK)
		least = minf(least, -v.body.linear_velocity.z)
	t.check(_horde.hits.size() >= 5 and least < 0.5, "%d bodies stop it: %.2f m/s" % [_horde.hits.size(), least])
	t.equal(_net.got("crash").size(), 0, "nobody flies out")
	v.body.throttle = 0.0
	v.body.back = 1.0
	await _pass(1.5)
	t.check(v.body.linear_velocity.z > 1.0, "back it is free: %.2f m/s" % v.body.linear_velocity.z)
	return true


func test_a_crowd_holds_a_slow_car_but_no_btr() -> bool:
	for c: int in [0, 2]:
		var v := await _drive(c, 0.0)
		var nose := v.kind.half.z - v.kind.box_z + 0.3
		for i in 8:
			_horde.put(Vector3(0.4 * (i % 4 - 1.5), 0, -nose - 0.35 * (i / 4)))
		v.body.throttle = 1.0
		await _pass(2.5)
		if c == 0:
			t.check(v.position.z > -1.0 and _net.got("zrun").is_empty(), "8 of them hold a car that starts: z %.2f" % v.position.z)
		else:
			t.check(v.position.z < -2.0, "the BTR goes on: z %.2f" % v.position.z)
	return true


func test_the_btr_rolls_over_a_crowd() -> bool:
	var v := await _drive(2, 10.0)
	for i in 20:
		_horde.put(Vector3(0.5 * (i % 4 - 1.5), 0, -6.0 - 0.8 * i))
	v.body.throttle = 1.0
	var least := INF
	var up := 1.0
	for i in 150:
		await _pass(TICK)
		least = minf(least, -v.body.linear_velocity.z)
		up = minf(up, v.body.global_basis.y.y)
	t.equal(_horde.hits.size(), 20, "it hits all 20")
	t.check(least > 9.0 and up > 0.99, "without a loss of speed: %.2f m/s, upright %.3f" % [least, up])
	return true


func test_the_dead_are_no_wall() -> bool:
	var v := await _drive(0, 8.0)
	for i in 6:
		_horde.dead.append(Vector3(-0.6 + 1.2 * (i % 2), 0.2, -6.0 - 1.5 * i))
	var shake := 0.0
	var was := 0.0
	v.body.throttle = 1.0
	for i in 120:
		await _pass(TICK)
		shake = maxf(shake, absf(v.body.linear_velocity.y - was) / TICK)
		was = v.body.linear_velocity.y
	t.check(v.position.z < -15.0 and -v.body.linear_velocity.z > 7.0, "over 6 dead: z %.1f, %.1f m/s" % [v.position.z, -v.body.linear_velocity.z])
	t.check(shake > 1.5 and v.body.global_basis.y.y > 0.97, "it shakes: %.1f m/s²" % shake)
	t.equal(_net.got("zrun").size(), 0, "nobody is told")
	return true


func test_the_rules_are_those_of_the_server() -> bool:
	var car: VehicleKind = Ground.car_kind()
	var btr: VehicleKind = Ground.btr_kind()
	t.check(car.crush(4.0, false, false) == 0.0 and absf(car.crush(12.0, false, false) - 105.3) < 0.1 and car.crush(40.0, false, false) == 225.0, "a car")
	t.check(car.crush(7.0, false, true) == 120.0 and absf(car.crush(7.0, true, true) - 37.8) < 0.1, "under a wheel; a boss")
	t.check(btr.crush(1.4, false, false) == 0.0 and btr.crush(1.5, false, false) == 350.0 and btr.crush(3.0, true, false) == 0.0 and btr.crush(5.0, false, false) == 350.0 and absf(btr.crush(5.0, true, false) - 10.8) < 0.1, "a BTR")
	var falls: Array[int] = [VehicleKind.fall_of(3, 0, false), VehicleKind.fall_of(7, 0.2, false), VehicleKind.fall_of(12, -0.5, false), VehicleKind.fall_of(12, -0.9, false), VehicleKind.fall_of(7, 0.7, true), VehicleKind.fall_of(20, 0, false)]
	t.equal(falls, [0, 1, 2, 3, 4, 5] as Array[int], "what the body does, as `impact.k`")
	t.check(VehicleKind.launch(VehicleKind.Fall.SPIN, Vector3(0, 0, -10), 0.9).x > 2.0, "hit at the right corner it flies to the right")
	return true


## The real zombies never touch the plates of the BTR: `ZombieHulls` keeps them before its box in each frame.
func test_the_btr_rolls_over_who_crawls_and_who_stands_behind_it() -> bool:
	for way: float in [1.0, -1.0]:
		for low: bool in [true, false]:
			for x: float in [0.0, -1.0, 1.25]:
				var v := await _drive(2, 0.0)
				_horde.vehicles = _v
				_horde.put(Vector3(x, 0, -4.6 * way), 75.0, 1.0, low)
				_horde.stand[0].hull = true
				v.body.throttle = 1.0 if way > 0.0 else 0.0
				v.body.back = 1.0 if way < 0.0 else 0.0
				await _pass(3.0)
				var what := "%s, %s at x %.2f" % ["forward" if way > 0.0 else "back", "crawling" if low else "standing", x]
				t.check(v.body.linear_velocity.length() > 1.5, "%s: the BTR goes" % what)
				t.equal(_horde.hits.size(), 1, "%s: one hit" % what)
				if _horde.hits:
					t.equal(_horde.hits[0][2], 350.0, "%s: it dies" % what)
	return true


func test_a_btr_that_stands_or_passes_by_hurts_nobody() -> bool:
	var v := await _drive(2, 0.0)
	_horde.put(Vector3(0, 0, -4.4), 75.0, 1.0, true)
	_horde.stand[0].velocity = Vector3(0, 0, 5.0)
	await _pass(1.0)
	t.equal(_horde.hits.size(), 0, "a runner at a BTR that stands")
	v = await _drive(2, 8.0)
	_horde.put(Vector3(2.4, 0, -9.0))
	await _pass(1.5)
	t.check(v.position.z < -8.0, "it went by")
	t.equal(_horde.hits.size(), 0, "1 m beside its side")
	return true
