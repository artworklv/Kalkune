extends "res://tests/vehicle_stage.gd"
## The beams of a road block (#163) stop a player and a car, a BTR throws them aside, a car fits through the gap, and the zombies do not know them.

const Trees := preload("res://plants/trees.gd")

class Walls extends Node:
	var models: Sacks

	func sacks() -> Sacks:
		return models

	func drive(_at: Transform3D, velocity: Vector3, _mass: float, _size: Vector4, _dt: float, _broken: Array) -> Vector3:
		return velocity


## A road along z with 7 m of width; the block is at z = −20.
func _block() -> RoadBlock:
	await _join()
	if not _world.modules.has(&"works"):
		var walls := Walls.new()
		walls.models = await Sacks.open(t as SceneTree)
		_world.modules[&"works"] = walls
		_world.add_child(walls)
		_world.player.collision_mask |= Trees.LAYER_TRUNKS      # as the module `plants`
	var b := RoadBlock.new(_world, Vector3(0, 0, -20))
	b._place = {"p": Vector2(0, -20), "along": Vector2(0, -1), "half": 3.5}
	_world.add_child(b)
	b.look(Vector3.ZERO)
	await _pass(0.1)
	return b


func _drive(v: Vehicle, x: float, speed: float, seconds: float) -> void:
	v.body.put(Transform3D(Basis.IDENTITY, Vector3(x, 0.05, -9)), Vector3(0, 0, -speed))
	v.velocity = Vector3(0, 0, -speed)
	await _pass(seconds)


func test_the_beams_stop_a_car_and_not_a_btr() -> bool:
	var b := await _block()
	t.equal(b._solids.map(func(s: StaticBody3D) -> int: return s.collision_layer), [768, 768], "two halves with a body")
	var car: Vehicle = _v.list[0]
	await _drive(car, 3.0, 8.0, 4.0)
	t.check(car.position.z > -20.0, "the car stands before the beams: %s" % car.position)
	t.equal(b._aside, [false, false], "and they stand")
	await _drive(car, 0.0, 10.0, 3.0)
	t.check(car.position.z < -24.0, "it fits through the gap: %s" % car.position)
	t.equal(b._aside, [false, false], "without a touch")
	car.body.put(Transform3D(Basis.IDENTITY, Vector3(60, 0.05, 0)), Vector3.ZERO)
	var btr: Vehicle = _v.list[2]
	var side := 1 if b._solids[1].position.x > 0.0 else 0
	await _drive(btr, 3.4, 8.0, 0.2)
	await _pass(2.5)
	t.check(btr.position.z < -22.0, "the BTR goes on: %s" % btr.position)
	t.check(b._aside[side] and b._solids[side] == null and not b._aside[1 - side], "its half lies beside the road: %s" % [b._aside])
	t.check(absf(b._halves[side].position.x) > 4.0, "off the carriageway")
	btr.body.put(Transform3D(Basis.IDENTITY, Vector3(80, 0.05, 0)), Vector3.ZERO)
	b.open = true
	b.look(Vector3.ZERO)
	t.equal([b._halves.size(), b._solids], [2, [null, null]], "an open road: nothing holds anybody up")
	b.free()
	return true


func test_the_beams_stop_a_player() -> bool:
	var b := await _block()
	var p := _world.player
	p.place(Vector3(3.2, 0.0, -17.0), 0.0)
	for i in 120:
		await (t as SceneTree).physics_frame
		p.velocity = Vector3(0, 0, -3)
		p.move_and_collide(Vector3(0, 0, -0.05))
	t.check(p.position.z > -19.7, "he stands before them: %s" % p.position)
	# a block that comes while he stands at its place does not hold him
	b.free()
	p.place(Vector3(3.2, 0.0, -20.0), 0.0)
	b = RoadBlock.new(_world, Vector3(0, 0, -20))
	b._place = {"p": Vector2(0, -20), "along": Vector2(0, -1), "half": 3.5}
	_world.add_child(b)
	b.look(Vector3.ZERO)
	await _pass(0.1)
	var side := 1 if b._solids[1].position.x > 0.0 else 0
	t.equal([b._solids[side].collision_layer, b._solids[1 - side].collision_layer], [0, 768], "he is in it: no body yet")
	p.place(Vector3(0, 0, -10), 0.0)
	await _pass(0.1)
	t.equal(b._solids[side].collision_layer, 768, "he went out")
	b.free()
	return true


## The masks of the zombies: their touch, their rays (`ZombieBrain` sets them to the world or the doors for each one), the ways of the worker, the ground of a burrow. And those of players and vehicles.
func test_who_knows_the_beams() -> bool:
	var layers := Trees.LAYER_TRUNKS | Trees.LAYER_STOPS
	await _start()
	var brain := ZombieBrain.new(_world, null, null)
	for mask: int in [brain._touch.collision_mask, Site.LAYER_WORLD, Site.LAYER_DOORS, ZombieBurrows.THINGS]:
		t.equal(layers & mask, 0, "the zombies do not feel them")
	t.check(layers & Chassis.MEETS != 0 and layers & Chassis.GROUND == 0, "a vehicle meets them, and its wheels do not climb them")
	return true
