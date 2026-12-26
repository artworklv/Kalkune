extends RefCounted
## The flats that the ears hear: each flat door leads to its flat and to the stair hall of its own section.

const Stage := preload("res://tests/stage.gd")
var t: Object


func test_each_flat_door_has_the_stair_hall_of_its_section() -> bool:
	var world: World = await Stage.open(t)
	var flats := Ambience.new()
	flats._world = world
	flats._lamps = world.module(&"lamps")
	flats._find_flats()
	var doors: Dictionary[int, int] = {}      # house -> its flats with a door
	var wrong: Array[String] = []
	for f in flats._door_flats:
		var house := int(f.key.get_slice(":", 0))
		doors[house] = doors.get(house, 0) + 1
		if house == world.meta.houses.size():      # the quarter: its lamps name no stair halls, as in the old game
			if f.hall != "":
				wrong.append("%s -> %s" % [f.key, f.hall])
			continue
		# a flat is `<section>-<floor>-<side>`; houses 16 and 20 count their sections from 0
		var section := f.key.get_slice(":", 1).get_slice("-", 0)
		var hall := f.hall.get_slice(":", 1)
		if hall.is_valid_int() and section.length() == 1:
			hall = "ABCD"[int(hall)] if section in "ABCD" else hall
		if f.hall.get_slice(":", 0) != str(house) or hall != section:
			wrong.append("%s -> %s" % [f.key, f.hall])
	flats.free()
	t.check(doors.get(0, 0) > 0 and doors.get(0, 0) == doors.get(2, 0), "house 20 has the flats of house 16: %s" % doors)
	t.check(wrong.is_empty(), "%d flats have a wrong hall: %s" % [wrong.size(), wrong.slice(0, 8)])
	return true
