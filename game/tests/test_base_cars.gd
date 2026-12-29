extends "res://tests/vehicle_stage.gd"
## The cars that stand at a strongpoint for who comes back to life there: `cbase`, `cbaseoff`, `welcome.bases`.

const HOME := [40.0, 0.0, 30.0, 0.0]


func _row(c: int, at: Array, more := {}) -> Dictionary:
	return {"c": c, "kind": 0, "home": at, "p": [at[0], 0.02, at[2]], "q": [0, 0, 0, 1], "seats": [0, 0, 0, 0, 0], "auth": 0, "hp": 600, "flat": 0, "glass": 0, "st": 0, "left": 0,
		"lost": 0, "dents": [], "over": -1, "flood": 0, "deep": false, "arms": []}.merged(more, true)


func _coat(v: Vehicle) -> Color:
	var c: Vector3 = v.materials.body.get_shader_parameter("coat")
	return Color(c.x, c.y, c.z).linear_to_srgb()


func test_a_car_of_a_base_comes_in_its_colour_and_goes() -> bool:
	await _join()
	var before: int = _v.list.size()
	_net.event.emit({"t": "cbase", "c": before, "home": HOME, "paint": "2f5d8a"})
	_net.event.emit({"t": "cbase", "c": before + 1, "home": [46.0, 0.0, 30.0, 0.0], "paint": "6f1d1b"})
	await _pass(0.3)
	var a: Vehicle = _v.list[before]
	var b: Vehicle = _v.list[before + 1]
	t.check(a.visible and a.position.distance_to(Vector3(40, 0, 30)) < 0.1, "it stands there: %s" % a.position)
	t.check(_coat(a).is_equal_approx(Color("2f5d8a")) and _coat(b).is_equal_approx(Color("6f1d1b")), "two colours: %s %s" % [_coat(a).to_html(false), _coat(b).to_html(false)])
	t.equal(a.materials.body.shader, _v.list[0].materials.body.shader, "the shader of the other cars")
	t.equal(_v.near(Vector3(41.5, 0, 30), 2.0), before, "somebody beside it can take it")
	t.equal(_v.map_marks().size(), before + 2, "it is on the map")
	# this page lets it come to rest and gives it back
	_net.event.emit({"t": "cauth", "c": before, "id": 7})
	await _pass(2.0)
	t.check(not _net.sent.filter(func(e: Dictionary) -> bool: return e.t == "crest" and e.c == before).is_empty(), "it rests")
	t.check(absf(a.position.y) < 0.1, "on the ground: %.2f" % a.position.y)
	_net.event.emit({"t": "cauth", "c": before, "id": 0})
	_net.event.emit({"t": "cbaseoff", "c": before})
	await _pass(0.2)
	t.check(not a.visible and a.off and _v.near(Vector3(41.5, 0, 30), 2.0) == -1, "it is gone")
	t.equal(_v.map_marks().size(), before + 1, "also from the map")
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	t.check(space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(40, 5, 30), Vector3(40, 0.2, 30), Chassis.LAYER_SHELL)).is_empty(), "nothing solid stays")
	# the same vehicle comes somewhere else, in another colour, whole
	a.hp = 10.0
	_net.event.emit({"t": "cbase", "c": before, "home": [60.0, 0.0, 30.0, 1.0], "paint": "b9851f"})
	await _pass(0.2)
	t.check(a.visible and a.hp == 600.0 and _coat(a).is_equal_approx(Color("b9851f")) and a.position.distance_to(Vector3(60, 0, 30)) < 0.1, "and it comes again")
	return true


func test_a_later_page_has_the_cars_of_the_bases() -> bool:
	await _join()
	var rows := [_row(0, [0.0, 0.0, 0.0, 0.0]), _row(1, [20.0, 0.0, 0.0, 0.0])]
	_net.event.emit({"t": "welcome", "id": 7, "cars": rows, "bases": [_row(3, HOME, {"paint": "5d6f4a", "hp": 300, "seats": [9, 0, 0, 0, 0]})]})
	await _pass(0.2)
	var v: Vehicle = _v.list[3]
	t.check(v.visible and v.hp == 300.0 and v.seats[0] == 9 and _coat(v).is_equal_approx(Color("5d6f4a")), "as it is on the server")
	t.check(_v.list[2].off and not _v.list[2].visible, "the number between them is off")
	# the next welcome has none: no car stays
	_net.event.emit({"t": "welcome", "id": 7, "cars": rows})
	await _pass(0.2)
	t.equal(_v.list.size(), 2, "only the cars of the yard")
	_net.event.emit({"t": "cbase", "c": 2, "home": HOME, "paint": "5d6f4a"})
	_net.closed.emit("")
	await _pass(0.2)
	t.equal(_v.list.size(), 2, "without a server too")
	return true


func test_cars_far_away_cost_nothing() -> bool:
	await _join()
	var first: int = _v.list.size()
	for k in 24:
		_net.event.emit({"t": "cbase", "c": first + k, "home": [250.0 - 3.0 * (k % 8), 0.0, 200.0 + 6.0 * (k / 8), 0.0], "paint": "c9c2ae"})
	await _pass(3.0)
	var rests: int = _v.list.filter(func(v: Vehicle) -> bool: return v.base and v.still()).size()
	t.equal(rests, 24, "all of them rest without the physics of this page")
	# one that wakes far away moves with its frames
	var v: Vehicle = _v.list[first]
	v.asleep = false
	t.check(not v.still(), "one that drives does not")
	return true
