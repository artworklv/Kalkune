extends RefCounted
## The dead on the vehicles (#224): a climb ends on its place, that on the turret goes round with the gun, and a body goes from the ground up,
## holds on, and comes down without a jump, on a page that saw all of it and on one that comes late.

const Ground := preload("res://tests/driving_ground.gd")
const FRAME := 1.0 / 60.0

class Cars extends Node:
	var world: World
	var me := 1
	var list: Array[Vehicle] = []

	func clock() -> float:
		return 0.0

	func yaw_of(_v: Vehicle) -> float:
		return 0.0

var t: Object
var _clock := 100.0
var _world: World
var _cars: Cars
var _riders: ZombiesOnCars


func _start(kind: VehicleKind) -> Vehicle:
	_world = World.new()
	t.root.add_child(_world)
	_cars = Cars.new()
	_cars.world = _world
	var v := Vehicle.new(_cars, Ground.models(), 0, kind)
	_cars.list.append(v)
	_world.modules[&"vehicles"] = _cars
	_riders = ZombiesOnCars.new(_world, func() -> float: return _clock)
	return v


func _stop() -> void:
	for v in _cars.list:
		v.body.free()
		v.free()
	_cars.free()
	_world.free()
	_riders = null                 # its clock holds this suite


func _kinds() -> Array[VehicleKind]:
	return [Ground.car_kind(), Ground.btr_kind()]


## The way of a climb and the place where it ends are two parts of the file: they have to meet in the axes of the game.
func test_each_climb_ends_on_its_place() -> bool:
	for kind in _kinds():
		var v := _start(kind)
		var climbs: Dictionary = ZombiesOnCars.data().climbs
		for title: String in climbs:
			var c: Dictionary = climbs[title]
			if int(c.vehicle) != kind.id:
				continue
			var start: Transform3D
			if c.start is Array:
				start = Transform3D(Basis(Vector3.UP, deg_to_rad(c.start[2])), Vector3(c.start[0], 0, c.start[1]))
			else:
				start = ZombiesOnCars.place(v, int(c.start))
				start.basis = Basis(Vector3.UP, deg_to_rad(ZombiesOnCars.data().slots[kind.id][int(c.start)].yaw))
			var end := start * ZombiesOnCars.way(c, c.s)
			var to := ZombiesOnCars.place(v, int(c.slot))
			t.check(end.origin.distance_to(to.origin) < 0.02 and end.basis.z.angle_to(to.basis.z) < 0.03, "%s ends at %s, its place is %s" % [title, end, to])
		_stop()
	return true


func _ride(z: Zombie, v: Vehicle, s: float, jump: float, drive := Vector3.ZERO) -> Dictionary:
	var last := {}
	var most := 0.0
	var turned := 0.0
	for n in roundi(s / FRAME):
		_clock += FRAME
		v.position += drive * FRAME
		var p := _riders.pose(z)
		if last:
			most = maxf(most, (p.at - last.at).length() - drive.length() * FRAME)
			turned = maxf(turned, p.basis.get_rotation_quaternion().angle_to(last.basis.get_rotation_quaternion()))
		last = p
		z.draw = p.at
	t.check(most < jump and turned < 0.25, "no jump: %.2f m and %.2f rad in a frame, %s" % [most, turned, last.clip])
	return last


func test_from_the_ground_up_and_down_again() -> bool:
	var v := _start(_kinds()[0])
	v.position = Vector3(20, 1, -30)
	v.rotation = Vector3(0.05, 1.1, 0)
	var z := Zombie.new({"id": 7, "k": 0, "v": 0, "p": [0, 0, 0], "yaw": 0.0, "hp": 100, "max": 100, "own": 1, "how": 4})
	z.draw = v.transform * Vector3(0.15, 0, -2.45)
	z.yaw = v.rotation.y + PI
	var ev := {"z": 7.0, "c": 0.0, "s": 0.0, "f": 0.0, "st": 0.0, "at": _clock}
	_riders.take(ev)
	var p := _riders.pose(z)
	t.check(p.at.distance_to(z.draw) < 0.02 and p.clip == "CarHoodF", "it begins where it stood")
	p = _ride(z, v, 2.4, 0.12)
	var hood := v.transform * ZombiesOnCars.place(v, 0)
	t.check(p.at.distance_to(hood.origin) < 0.02, "it is up on the hood")
	_riders.take(ev.merged({"st": 1.0, "at": _clock}, true))
	p = _ride(z, v, 0.5, 0.02)
	t.check(p.clip == "TopBeat", "it beats")
	v.velocity = Vector3(6, 0, 0)
	p = _ride(z, v, 0.5, 0.05, v.velocity)
	t.check(p.clip == "TopHold", "it only holds on while the car drives")
	var land := v.transform * Vector3(-1.9, 0, -1.3) + Vector3(3, 0, 0)
	_riders.take(ev.merged({"st": 2.0, "how": 0.0, "at": _clock, "p": [land.x, land.y, land.z]}, true))
	p = _ride(z, v, 1.5, 0.3, v.velocity)
	t.check(p.at.distance_to(land) < 0.01 and p.basis.y.dot(Vector3.UP) > 0.999, "it lies where the server says: %s, %s" % [p.at, land])
	t.check(p.clip == "TopSlideR", "on the hood it looks to the pane: the left of the car is its right (%s)" % p.clip)
	_riders.take(ev.merged({"st": 3.0}, true))
	t.check(not _riders.has(7) and _riders.on(0, 0) == 0, "the place is free")
	_stop()
	return true


func test_the_place_on_the_turret_goes_round_with_the_gun() -> bool:
	var v := _start(_kinds()[1])
	var z := Zombie.new({"id": 9, "k": 0, "v": 0, "p": [0, 0, 0], "yaw": 0.0, "hp": 100, "max": 100, "own": 1, "how": 4})
	_riders.take({"z": 9.0, "c": 0.0, "s": 3.0, "f": 0.0, "st": 1.0, "at": _clock})
	_riders.pose(z)
	v.turret_yaw = 1.2
	_riders.take({"z": 9.0, "c": 0.0, "s": 5.0, "f": 0.0, "st": 0.0, "at": _clock})
	var p := _riders.pose(z)
	t.check(p.at.distance_to(ZombiesOnCars.place(v, 3).origin) < 0.02, "it goes up from the right side: %s" % p.at)
	p = _ride(z, v, 2.4, 0.12)
	var sight: Vector3 = v.turret_point(v.kind.sight_at, false)
	var ahead: Vector3 = p.at - p.basis.z * 0.6
	t.check(Vector2(ahead.x - sight.x, ahead.z - sight.z).length() < 0.75 and p.at.y > 2.1, "it lies behind the sight of the turned turret: %s, %s" % [ahead, sight])
	# one that comes late has it there at once
	var late := ZombiesOnCars.new(_world, func() -> float: return _clock)
	late.take_all([{"z": 9.0, "c": 0.0, "s": 5.0, "f": 0.0, "st": 1.0, "at": _clock - 8.0}])
	var q := late.pose(z)
	t.check(q.clip == "TopSight" and q.at.distance_to(p.at) < 0.03, "a late page: %s, %s" % [q.at, p.at])
	_stop()
	return true
