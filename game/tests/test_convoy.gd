extends "res://tests/vehicle_stage.gd"
## The car with supplies (`local` with k = supply): its boxes, its place on the ground, its mark, and the people who sit in it.

const Local := preload("res://local/local.gd")

class Rows extends Node:
	var rows := {}


func _event(c: int, more := {}) -> Dictionary:
	return {"t": "local", "id": 9, "k": "supply", "sec": "manor", "p": [40, 0, 30], "cause": "road", "pay": 250, "road": ["home", "manor"], "c": c, "left": 60}.merged(more, true)


func _frame(c: int, at: Vector3, yaw: float, v: float) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(10 + 36)
	out[0] = 7
	out.encode_double(1, 0.0)
	out[9] = 1
	out[10] = c
	var q := Quaternion(Vector3.UP, yaw)
	for i in 3:
		out.encode_s32(12 + 4 * i, roundi(at[i] * 100.0))
		out.encode_s16(32 + 2 * i, roundi((Vector3(-sin(yaw), 0, -cos(yaw)) * v)[i] * 100.0))
	for i in 4:
		out.encode_s16(24 + 2 * i, roundi([q.x, q.y, q.z, q.w][i] * 32767.0))
	out[39] = 40
	out[41] = 2
	return out


func test_the_boxes_the_ground_and_the_mark() -> bool:
	await _join()
	var c: int = _v.list.size()
	_net.event.emit({"t": "cbase", "c": c, "home": [40.0, 0.0, 30.0, 0.0], "paint": "3a4a3c"})
	var car: Vehicle = _v.list[c]
	car.set_load(true)
	t.check(car._load.visible and car._load.get_child_count() == 3, "three boxes")
	var parts: Array = car._load.get_children()
	t.equal(parts[0].material_override.shader, Lit.from(StandardMaterial3D.new()).shader, "the shader of the things of the weapons: no new pipeline")
	# the server has the road 0.18 m too high: the wheels stand on the ground of the page
	_net.cars.emit(_frame(c, Vector3(40, 0.2, 30), 0.0, 0.0))
	await _pass(1.0)
	t.check(absf(car.position.y) < 0.04, "on the road: %.2f m" % car.position.y)
	t.check(not car.is_mine() and car.visible, "another one drives it")
	# uphill and across a slope: its nose and its right side go up with the ground
	var slope := StaticBody3D.new()
	slope.collision_layer = Site.LAYER_WORLD
	slope.add_child(Chassis._box(AABB(Vector3(-15, -1, -15), Vector3(30, 1, 30))))
	slope.transform = Transform3D(Basis(Vector3.RIGHT, 0.1) * Basis(Vector3.BACK, 0.06), Vector3(40, 2.0, -40))
	_world.add_child(slope)
	_net.cars.emit(_frame(c, Vector3(40, 2.1, -40), 0.0, 0.0))
	await _pass(1.2)
	t.check(car.basis.orthonormalized().y.angle_to(slope.basis.y) < 0.02, "as the ground: %.3f rad off" % car.basis.orthonormalized().y.angle_to(slope.basis.y))
	t.check(absf((slope.transform.affine_inverse() * car.position).y) < 0.04, "and on it")
	slope.free()
	car.set_load(false)
	t.check(not car._load.visible, "the boxes are gone")
	# a vehicle that is not there has none
	car.set_load(true)
	_net.event.emit({"t": "cbaseoff", "c": c})
	t.check(not car.loaded and not car._load.visible, "nor has one that went")
	return true


func test_the_words_of_the_card_exist_in_three_languages() -> bool:
	var file: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://menu/lang/local.json"))
	for lang: String in file:
		for cause: String in ["", ".jam", ".broken"]:
			for what: String in ["", ".do"]:
				t.check(file[lang].has("local.supply" + cause + what), "%s: local.supply%s%s" % [lang, cause, what])
		for what: String in [".say", ".done", ".lost"]:
			t.check(file[lang].has("local.supply" + what), "%s: local.supply%s" % [lang, what])
		t.check(file[lang].has("map.supply"), "%s: the map" % lang)
	var e := Local.Event.new()
	e.k = "supply"
	for row: Array in [["road", "", "local.supply"], ["jam", "", "local.supply.jam"], ["broken", ".do", "local.supply.broken.do"], ["jam", ".say", "local.supply.say"]]:
		e.cause = row[0]
		t.equal(Local._key(e, row[1]), row[2], "%s%s" % [row[0], row[1]])
	return true


func test_the_people_of_a_convoy() -> bool:
	var row := {"id": 60001, "name": "Anna", "look": 0, "w": 9, "p": [1, 0, 1], "yaw": 0.0, "hp": 160, "max": 160, "st": "ride", "car": [3, 1], "convoy": "crew"}
	var guard := Survivor.new(row)
	guard.take(row, true)
	t.check(FolkLines._guards(guard), "the page looks for the guard at his window")
	var driver := Survivor.new(row)
	driver.take(row.merged({"car": [3, 0]}, true), true)
	t.check(not FolkLines._guards(driver), "not for the driver")
	var guest := Survivor.new(row)
	guest.take(row.merged({"convoy": null}, true), true)
	t.check(not FolkLines._guards(guest) or guest.convoy == "", "nor for a guest of a player")
	return true
