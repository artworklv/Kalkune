extends RefCounted
## The Brute at the vehicles (#233): the vehicle turns away from him round its far wheels on both sides, a page that comes late has the same scene,
## a push that is broken off lets go, and he takes the gun only when his arms reach it.

const Ground := preload("res://tests/driving_ground.gd")

## What a scene needs of the module `vehicles`.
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
var _heaves: BruteHeaves


func _start(kind: VehicleKind) -> Vehicle:
	_world = World.new()
	t.root.add_child(_world)
	_cars = Cars.new()
	_cars.world = _world
	var v := Vehicle.new(_cars, Ground.models(), 0, kind)
	v.position = Vector3(12, 0, -7)
	v.rotation.y = 0.8
	_cars.list.append(v)
	_world.modules[&"vehicles"] = _cars
	_heaves = BruteHeaves.new(_world, func() -> float: return _clock)
	return v


func _stop() -> void:
	for v in _cars.list:
		v.body.free()
		v.free()
	_cars.free()
	_world.free()
	_heaves = null                 # its clock holds this suite


func _brute(v: Vehicle, plan: Dictionary) -> Zombie:
	var at := BruteHeaves.start_of(v, plan)
	return Zombie.new({"id": 5, "k": ZombieKinds.BRUTE, "v": 0, "p": [at.origin.x, at.origin.y, at.origin.z], "yaw": at.basis.get_euler().y, "hp": 100, "max": 100, "own": 1, "how": 4})


func _event(plan: Dictionary, st: int, at: float) -> Dictionary:
	return {"t": "heave", "z": 5.0, "c": 0.0, "do": float(plan.do), "side": float(plan.side), "f": float(plan.f), "st": float(st), "at": at}


func test_the_vehicle_turns_over_away_from_him() -> bool:
	for kind: VehicleKind in [Ground.car_kind(), Ground.btr_kind()]:
		for side: int in [-1, 1]:
			var v := _start(kind)
			var stood := v.transform
			var plan := {"do": BruteHeaves.Do.LIFT, "side": side, "f": 0}
			var z := _brute(v, plan)
			var row: Dictionary = BruteHeaves.data()[BruteHeaves.clip_of(kind.armour, plan.do)]
			var own := stood.affine_inverse() * z.draw
			t.check(signf(own.x) == side and (stood.basis * Vector3(-side, 0, 0)).dot(Basis(Vector3.UP, z.yaw) * Vector3.FORWARD) > 0.99, "he stands on side %d and looks at it: %s" % [side, own])
			_heaves.take(_event(plan, 0, _clock))
			var began := _clock
			var most := 0.0
			var last := v.transform
			while _clock - began < float(row.hands[1]) - 0.02:
				_clock += 1.0 / 60.0
				var p := _heaves.pose(z)
				var roll: Variant = _heaves.roll_of(0)
				if roll != null:
					v.transform = roll
				most = maxf(most, last.origin.distance_to(v.transform.origin))
				last = v.transform
				if p.is_empty() or p.at.y > 0.3:
					t.check(false, "he stays on the ground")
			var far := Vector3(-side * float(row.pivot), 0, 0.5)
			t.check((stood * far).distance_to(v.transform * far) < 0.02, "the far wheels stay on their line")
			var near := v.transform * Vector3(side * float(row.pivot), 0, 0)
			t.check(near.y > 1.0 and v.transform.basis.y.dot(stood.basis * Vector3(-side, 0, 0)) > 0.6, "his side is up, the roof goes away from him: %s" % near)
			t.check(most < 0.1, "no jump: %.3f m" % most)
			var turn := _heaves.turn_of(0)
			t.check(turn.length() > 0.3 and (turn.cross(stood.basis * Vector3(side, 0, 0))).y > 0.0, "it goes on in the same way: %s" % turn)
			# a page that comes now
			var clock := [INF]
			var late := BruteHeaves.new(_world, func() -> float: return clock[0])
			late.take_all([_event(plan, 0, began)])
			t.check(not late.has(5) and late.roll_of(0) == null, "its clock does not go yet")
			clock[0] = _clock
			t.check(late.has(5), "and then the scene is there")
			var there: Transform3D = late.roll_of(0)
			t.check(there.origin.distance_to(v.transform.origin) < 0.03 and late.pose(z).at.distance_to(_heaves.pose(z).at) < 0.03, "a late page has the same")
			_heaves.take(_event(plan, 1, began))
			t.check(_heaves.roll_of(0) == null and _heaves.turn_of(0) == Vector3.ZERO and not _heaves.has(5), "broken off: he lets go")
			_stop()
	return true


func test_he_takes_the_gun_only_in_his_reach() -> bool:
	var v := _start(Ground.btr_kind())
	var seen := {}
	for degrees in range(-180, 180, 7):
		v.turret_yaw = deg_to_rad(degrees)
		for side: int in [-1, 1]:
			for n in 24:
				var plan := BruteHeaves.choose(v, side)
				if plan.do != BruteHeaves.Do.GUN:
					continue
				seen[plan.f] = true
				var start := BruteHeaves.start_of(v, plan)
				var hit := v.turret_point(v.kind.guns_at + Vector3(0, 0, -1.2), true)
				var own := start.affine_inverse() * hit
				# from the ground both arms reach 1 m, from the knee on the deck 2.2 m
				t.check(own.z < 0.0 and Vector2(own.x, own.z).length() < (2.35 if plan.f else 1.0), "barrel at %d degrees, side %d: %s" % [degrees, side, own])
				var at := v.transform.affine_inverse() * start.origin
				t.check(signf(at.x) == side and absf(at.x) > 1.8, "he stands beside the hull: %s" % at)
	t.check(seen.size() == 2, "both blows come")
	v.gun_broken = true
	for n in 40:
		t.check(BruteHeaves.choose(v, -1).do != BruteHeaves.Do.GUN, "a broken gun is no goal")
	_stop()
	return true
