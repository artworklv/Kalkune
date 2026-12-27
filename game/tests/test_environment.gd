extends RefCounted
## The clock, the sun and the weather against the old game (tools/old_lights.mjs).

const Stage := preload("res://tests/stage.gd")
var t: Object
var _e: Node


func _start() -> void:
	_e = (await Stage.open(t)).module(&"environment")


func test_sun_and_moon_stand_where_the_old_game_had_them() -> bool:
	await _start()
	for row: Array in Stage.old().sky:
		_e.set_env({"hour": 24.0 + row[0], "rate": 0.0, "weather": "clear"}, true)
		var light: Vector3 = _e.sun.global_basis.z      # the light comes from there
		var sun := Vector3(row[1], row[2], row[3])
		var moon := Vector3(row[4], row[5], row[6])
		if sun.y > sin(deg_to_rad(-4.0)) + 0.001:
			t.check(light.angle_to(sun) < deg_to_rad(0.3), "the sun at %.1f h: %s, was %s" % [row[0], light, sun])
		elif sun.y < sin(deg_to_rad(-4.0)) - 0.001:
			t.check(light.angle_to(moon) < deg_to_rad(0.3), "the moon at %.1f h: %s, was %s" % [row[0], light, moon])
	return true


func test_night_comes_and_goes() -> bool:
	await _start()
	_e.set_env({"hour": 12.0, "rate": 0.0, "weather": "clear"}, true)
	t.check(_e.night < 0.01, "noon is day")
	var day: float = _e.exposure
	_e.set_env({"hour": 23.0}, true)
	t.check(_e.night > 0.99, "23 h is night")
	t.check(is_equal_approx(day, 1.15) and is_equal_approx(_e.exposure, 1.5), "the exposure: %.2f by day, %.2f at night" % [day, _e.exposure])
	return true


## Without the light each material needs another program: the world was black at dusk until the driver had made them.
func test_the_light_with_its_shadow_is_there_at_each_hour() -> bool:
	await _start()
	for weather: String in ["clear", "overcast", "rain"]:
		for half_hour in 48:
			_e.set_env({"hour": 24.0 + half_hour / 2.0, "rate": 0.0, "weather": weather}, true)
			t.check(_e.sun.visible and _e.sun.shadow_enabled, "the light at %.1f h, %s" % [half_hour / 2.0, weather])
	return true


func test_rain_makes_wet_and_the_ground_dries_slowly() -> bool:
	await _start()
	_e.set_env({"hour": 12.0, "rate": 0.0, "weather": "clear"}, true)
	t.check(_e.wet < 0.16 and _e.rain == 0.0, "clear is dry")
	_e.set_env({"weather": "rain"})
	for i in 200:                         # 20 s
		_e._time += 0.1
		_e.refresh(0.1)
	t.check(_e.rain > 0.99 and _e.wet > 0.9, "after 20 s it rains: rain %.2f, wet %.2f" % [_e.rain, _e.wet])
	_e.set_env({"weather": "clear"})
	for i in 200:
		_e._time += 0.1
		_e.refresh(0.1)
	t.check(_e.rain < 0.01 and _e.wet > 0.6, "20 s later the rain is over, the ground is wet: %.2f" % _e.wet)
	for i in 1800:
		_e._time += 0.1
		_e.refresh(0.1)
	t.check(_e.wet < 0.16, "after 3 min it is dry: %.2f" % _e.wet)
	return true


func test_the_clock_runs_to_a_chosen_hour() -> bool:
	await _start()
	_e.set_env({"hour": 36.0, "rate": 0.0, "weather": "clear"}, true)
	_e.choose({"hour": 6.0})
	t.equal(_e.rushing, true, "it runs")
	for i in 80:
		_e._time += 0.1
		_e.refresh(0.1)
	t.equal(_e.rushing, false, "it is there after 8 s")
	t.check(absf(_e.abs - 54.0) < 0.01, "the next morning, not the last one: %.2f" % _e.abs)
	return true


func test_a_long_frame_does_not_stop_the_clock() -> bool:
	await _start()
	_e.set_env({"hour": 36.0, "rate": 1.0, "weather": "clear"}, true)
	await (t as SceneTree).process_frame
	var from: float = _e.abs
	OS.delay_msec(700)             # the engine gives such a frame a delta of 0.13 s
	await (t as SceneTree).process_frame
	await (t as SceneTree).process_frame
	t.check(_e.abs - from > 0.69, "0.7 s passed: the clock went %.2f" % (_e.abs - from))
	return true
