extends "res://tests/vehicle_stage.gd"
## The vehicles: the engine, the gearbox and the dents against the old JS (tools/vehicle_cases.mjs), the drive on a flat ground
## against the numbers of the old game, crashes, water, seats, damage, and the messages of the server.

const DATA := "res://tests/data/vehicles.json"

var _data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))


# ---------------------------------------------------------------- the rules against the old code

func _replay(e: Drive.Motor, row: Dictionary, title: String) -> void:
	var d := Drive.new(e)
	var v := 0.0
	var worst := [0.0, 0.0, 0.0, 0.0]
	var gears := 0
	for i in row.keys.size() * 60:
		var k: Array = row.keys[i / 60]
		var load: float = row.drag * v * absf(v) + row.roll + k[4] * row.mass * 9.81
		d.step(e, k[0], k[1], k[2], v, load, true, true, 1.0 / 60.0)
		d.turn(e, k[3], v, 0.1 * k[3], 1.0, 1.0 / 60.0)
		v += (d.force - load) / row.mass / 60.0
		v -= signf(v) * minf(absf(v), d.brake * 8.0 / 60.0)
		if i % 15 == 14:
			var want: Array = row.out[i / 15]
			gears += int(d.gear != int(want[0]))
			for j in 4:
				worst[j] = maxf(worst[j], absf([d.rpm, d.force, d.steer, v][j] - want[[1, 2, 4, 5][j]]))
	t.equal(gears, 0, "%s: the same gear at each time of a minute" % title)
	t.check(worst[0] < 0.5 and worst[1] < 3.0 and worst[2] < 1e-4 and worst[3] < 1e-3, "%s: rpm, force, steering, speed: the largest differences %s" % [title, worst])


func test_the_gearbox_is_that_of_the_old_game() -> bool:
	var car := Ground.car_kind().engine
	_replay(car, _data.car, "Moskvich")
	_replay(Ground.btr_kind().engine, _data.btr, "BTR")
	for g in 5:
		for i in 4:
			var want: float = _data.pull[g][i]
			t.check(absf(car.pull(g, [1.0, 8.0, 20.0, 40.0][i]) - want) < 0.01, "the pull of gear %d" % g)
	return true


func test_a_dent_is_that_of_the_old_game() -> bool:
	var worst := 0.0
	var moved := 0
	for c: Dictionary in _data.dents:
		var d := Dent.of(c.dent)
		for p: Array in c.points:
			var to := d.bend(Vector3(p[0], p[1], p[2]))
			worst = maxf(worst, to.distance_to(Vector3(p[3], p[4], p[5])))
			moved += int(p[6] > 0.0)
	t.check(moved > 100, "the cases have points in the dents")
	t.check(worst < 1e-5, "24 dents, 480 points: the largest difference %s m" % worst)
	return true


# ---------------------------------------------------------------- the drive on a flat ground

func _empty() -> void:
	if _ground:
		_ground.queue_free()
	Ground.fast(10)
	_ground = Ground.new()
	_room().add_child(_ground)


func _road(surface := "asphalt") -> Node3D:
	_empty()
	_ground.lay(surface)
	return _ground


func _car(kind: VehicleKind, at := Vector3(0, 0.02, 0), yaw := 0.0) -> Chassis:
	var c: Chassis = _ground.add(kind, at, yaw)
	c.driven = true
	await _ground.run(1.0)
	return c


func _until(c: Chassis, kmh: float) -> float:
	return await _ground.run(60.0, func(_s: float) -> bool: return Ground.kmh(c) < kmh)


func test_the_moskvich_drives_as_in_the_old_game() -> bool:
	_road()
	var c := await _car(Ground.car_kind())
	t.check(absf(c.position.y) < 0.02 and c.global_basis.y.y > 0.999, "it stands on its springs")
	c.throttle = 1.0
	var s := await _until(c, 100.0)
	t.check(s > 15.5 and s < 18.0, "0-100 km/h in %s s (old: 17.1)" % s)
	await _ground.run(40.0)
	t.check(Ground.kmh(c) > 136.0 and Ground.kmh(c) < 142.0, "top speed %s km/h (old: 139.4)" % Ground.kmh(c))
	t.equal(c.drive.gear, 4, "in the 4th gear")

	_road()
	c = await _car(Ground.car_kind())
	c.throttle = 1.0
	await _until(c, 100.0)
	var from := c.position.z
	c.throttle = 0.0
	c.only_brake = 1.0
	await _ground.run(20.0, func(_s: float) -> bool: return Ground.kmh(c) > 0.3)
	var way := from - c.position.z
	t.check(way > 35.0 and way < 40.0, "100-0 km/h in %s m (old: 37.6)" % way)

	_road()
	c = await _car(Ground.car_kind())
	var x := [INF, -INF]
	var outside := [INF, -INF]
	await _ground.run(25.0, func(s_: float) -> void:
		c.throttle = 1.0 if Ground.kmh(c) < 10.0 else 0.0
		c.steer_key = 1.0 if s_ > 2.0 else 0.0
		if s_ > 8.0:
			var corner := c.global_transform * Vector3(0.75, 0, -2.0)
			for pair: Array in [[x, c.position.x], [outside, corner.x]]:
				pair[0][0] = minf(pair[0][0], pair[1])
				pair[0][1] = maxf(pair[0][1], pair[1]))
	t.check(absf(x[1] - x[0] - 9.2) < 0.4, "the circle of its middle at 10 km/h: %s m (old: 9.2)" % (x[1] - x[0]))
	t.check(outside[1] - outside[0] > 10.8 and outside[1] - outside[0] < 12.5, "the turning circle of its corner: %s m" % (outside[1] - outside[0]))
	return true


func test_flat_tyres_the_handbrake_and_a_swerve() -> bool:
	for flat in [1, 2]:
		_road()
		var c := await _car(Ground.car_kind())
		c.flat = flat
		c.throttle = 1.0
		await _until(c, 60.0)
		var from := c.position
		c.throttle = 0.6
		await _ground.run(30.0, func(_s: float) -> bool: return from.z - c.position.z < 100.0)
		var pull := c.position.x - from.x
		t.check(absf(pull + (20.2 if flat == 1 else -20.2)) < 1.5, "a flat front tyre pulls %s m in 100 m (old: %s)" % [pull, -20.2 if flat == 1 else 20.2])
	_road()
	var c := await _car(Ground.car_kind())
	c.throttle = 1.0
	await _until(c, 60.0)
	var from := c.position.z
	c.throttle = 0.0
	c.hand_key = true
	await _ground.run(10.0, func(_s: float) -> bool: return Ground.kmh(c) > 0.3)
	t.check(absf(from - c.position.z - 22.5) < 1.5, "60-0 km/h with the handbrake in %s m (old: 22.5)" % (from - c.position.z))
	_road()
	c = await _car(Ground.car_kind())
	c.throttle = 1.0
	await _until(c, 130.0)
	var up := [1.0]
	for key: float in [1.0, -1.0, 1.0]:
		c.steer_key = key
		await _ground.run(1.5, func(_s: float) -> void: up[0] = minf(up[0], c.global_basis.y.y))
	t.check(up[0] > 0.97, "a swerve at 130 km/h does not roll it over: up %s" % up[0])
	return true


## Holes of 8 cm under the left wheels, then under the right ones: they shake the car and do not turn it.
func test_potholes_shake_a_car_and_do_not_turn_it() -> bool:
	_empty()
	var holes: Array[Vector4] = []
	for side: float in [-1.0, 1.0]:
		for i in 5:
			holes.append(Vector4(side * (0.62 + [0.0, 0.12, -0.12, 0.2, -0.2][i]), -10.0 - 8.3 * holes.size(), [0.3, 0.45, 0.6, 0.35, 0.5][i], 0.08))
	_ground.lay_holes(holes, -140.0)
	var c := await _car(Ground.car_kind())
	var speed := 80.0 / 3.6
	c.linear_velocity = Vector3(0, 0, -speed)
	var most := {"aside": 0.0, "jump": 0.0, "hit": 0.0}
	var before := [0.0, 0.0]
	await _ground.run(10.0, func(_s: float) -> bool:
		c.throttle = 1.0 if -c.linear_velocity.z < speed else 0.0
		most.aside = maxf(most.aside, absf(c.position.x))
		most.jump = maxf(most.jump, absf(c.angular_velocity.y - before[0]))
		most.hit = maxf(most.hit, absf(c.linear_velocity.y - before[1]) * 60.0)
		before[0] = c.angular_velocity.y
		before[1] = c.linear_velocity.y
		return c.position.z > -100.0)
	t.check(c.position.z < -99.0 and most.aside < 0.5, "100 m at 80 km/h over 10 potholes: %s m from its line, at %s" % [most.aside, c.position])
	t.check(most.jump < 0.15, "the largest jump of its turn rate in one step: %s rad/s" % most.jump)
	t.check(most.hit > 5.0, "the car still shakes: a vertical hit of %s m/s2" % most.hit)
	return true


func test_a_slow_car_climbs_a_curb_but_no_high_step() -> bool:
	for flat in [0, 3]:
		for h: float in [0.135, 0.24]:
			for yaw: float in [0.0, 0.7]:
				_road()
				_ground.wall(AABB(Vector3(-40, -1, -44), Vector3(80, 1.0 + h, 40)))
				var c := await _car(Ground.car_kind(), Vector3(0, 0.02, 0), yaw)
				c.flat = flat
				var top := [0.0]
				await _ground.run(8.0, func(_s: float) -> void:
					c.throttle = 1.0 if Ground.kmh(c) < 10.0 else 0.0
					top[0] = maxf(top[0], c.position.y))
				var title := "a step of %s m at 10 km/h, yaw %s, flat tyres %d: at %s, highest %s" % [h, yaw, flat, c.position, top[0]]
				t.check(top[0] > h - 0.08 and c.position.z < -6.0 if h < 0.2 else top[0] < 0.06, title)
	return true


## A car across an island of 1.5 m: its near face is before the rear wheels, its far face before the front ones.
func test_a_car_across_a_narrow_island_gets_off_it() -> bool:
	for flat in [0, 3, 12]:
		for back: bool in [false, true]:
			_road()
			var h := 0.2 if flat else 0.24
			_ground.wall(AABB(Vector3(-40, -1, -0.75), Vector3(80, 1.0 + h, 1.5)))
			var c := await _car(Ground.car_kind(), Vector3(0, 0.02, 0))
			c.flat = flat
			await _ground.run(10.0, func(_s: float) -> bool:
				var go := 1.0 if Ground.kmh(c) < 9.0 else 0.0
				c.throttle = 0.0 if back else go
				c.back = go if back else 0.0
				return absf(c.position.z) < 5.0)
			t.check(absf(c.position.z) >= 5.0 and (c.position.z > 0.0) == back, "off an island of %s m, flat tyres %d, back %s: at %s" % [h, flat, back, c.position])
	return true


func test_the_stop_at_a_step_is_no_crash() -> bool:
	for kmh: float in [6.0, 10.4]:                  # 10.4 km/h = 2.9 m/s, just below `hit_dv`
		_road()
		_ground.wall(AABB(Vector3(-40, -1, -44), Vector3(80, 1.24, 40)))
		var c := await _car(Ground.car_kind())
		var crashes := []
		c.crashed.connect(func(report: Dictionary) -> void: crashes.append(report))
		c.linear_velocity = Vector3(0, 0, -kmh / 3.6)
		await _ground.run(5.0, func(_s: float) -> void: c.throttle = 1.0 if Ground.kmh(c) < kmh else 0.0)
		t.check(crashes.is_empty() and c.position.z > -4.0, "%s km/h against a step of 0.24 m: %s crashes, at %s" % [kmh, crashes.size(), c.position])
	return true


## The bowl of terrain.js after one rocket, in cells of 0.25 m; for the BTR a step of 0.5 m too. The stop at steps holds nobody there.
func test_the_stop_at_steps_is_no_trap() -> bool:
	for pit: Array in [[Ground.car_kind(), 1.2, 0.65], [Ground.btr_kind(), 1.2, 0.65]]:
		for yaw: float in [0.0, 0.25, 0.75]:
			for back: bool in [false, true]:
				_empty()
				_ground.height = func(x: float, z: float) -> float: return -pit[2] * maxf(0.0, 1.0 - (x * x + z * z) / pit[1] ** 2)
				_ground.lay("grass", Rect2(-14, -14, 28, 28), 0.25)
				var c := await _car(pit[0], Vector3(0, 0.05, 0), yaw)
				var s: float = await _ground.run(15.0, func(_s: float) -> bool:
					var go := 1.0 if c.linear_velocity.length() * 3.6 < 9.0 else 0.0
					c.throttle = 0.0 if back else go
					c.back = go if back else 0.0
					return Vector2(c.position.x, c.position.z).length() < 7.0)
				t.check(s < 15.0, "%s leaves a pit of %s m, yaw %s, back %s: at %s" % ["the BTR" if pit[0].id else "the car", pit[2], yaw, back, c.position])
	_road()
	_ground.wall(AABB(Vector3(-40, -1, -50), Vector3(80, 1.5, 42)))
	var btr := await _car(Ground.btr_kind())
	await _ground.run(8.0, func(_s: float) -> void: btr.throttle = 1.0 if Ground.kmh(btr) < 9.0 else 0.0)
	t.check(btr.position.y > 0.45 and btr.position.z < -12.0, "the BTR climbs 0.5 m at 9 km/h: %s" % btr.position)
	return true


## The hole of a burrow (0.59 m deep, 1 m to its edge) under the wheels of one side: a car crosses it and drives on.
func test_a_car_crosses_a_burrow() -> bool:
	for kmh: float in [12.0, 40.0]:
		_empty()
		var holes: Array[Vector4] = [Vector4(-0.62, -12.0, 1.0, 0.59)]
		_ground.lay_holes(holes, -140.0)
		var c := await _car(Ground.car_kind())
		c.linear_velocity = Vector3(0, 0, -kmh / 3.6)
		c.throttle = 0.7
		await _ground.run(12.0, func(_s: float) -> bool: return c.position.z > -26.0)
		t.check(c.position.z < -25.0 and c.global_basis.y.y > 0.9, "at %.0f km/h it is at %.1f m, up %.2f" % [kmh, c.position.z, c.global_basis.y.y])
	return true


func test_the_btr_drives_as_in_the_old_game() -> bool:
	_road()
	var c := await _car(Ground.btr_kind())
	await _ground.run(1.0)
	t.check(absf(c.position.y) < 0.03 and c.susp.all(func(s: float) -> bool: return absf(s - 0.24) < 0.03), "each wheel is in the middle of its travel")
	c.throttle = 1.0
	await _ground.run(45.0)
	t.check(Ground.kmh(c) > 77.0 and Ground.kmh(c) < 85.0, "%s km/h on the road" % Ground.kmh(c))
	var from := c.position.z
	c.throttle = 0.0
	c.only_brake = 1.0
	await _ground.run(20.0, func(_s: float) -> bool: return Ground.kmh(c) > 0.5)
	t.check(from - c.position.z > 35.0 and from - c.position.z < 55.0, "it stops in %s m" % (from - c.position.z))
	_road("grass")
	c = await _car(Ground.btr_kind())
	c.throttle = 1.0
	await _ground.run(75.0)
	t.check(Ground.kmh(c) > 52.0 and Ground.kmh(c) < 66.0, "%s km/h off the road" % Ground.kmh(c))
	return true


func test_the_btr_climbs_and_swims() -> bool:
	Ground.fast(10)
	if _ground:
		_ground.queue_free()
	_ground = Ground.new()
	_room().add_child(_ground)
	_ground.height = func(_x: float, z: float) -> float: return maxf(0.0, (-20.0 - z) * tan(PI / 6.0))
	_ground.lay("grass", Rect2(-20, -120, 40, 140))
	var c := await _car(Ground.btr_kind())
	c.throttle = 1.0
	await _ground.run(30.0)
	t.check(c.position.y > 12.0 and Ground.kmh(c) > 3.0, "it climbs 30 degrees: y %s, %s km/h" % [c.position.y, Ground.kmh(c)])
	c.throttle = 0.0
	await _ground.run(2.0)
	var y := c.position.y
	await _ground.run(4.0)
	t.check(absf(c.position.y - y) < 0.3 and c.global_basis.y.y > 0.8, "it stands on the slope")

	if _ground:
		_ground.queue_free()
	_ground = Ground.new()
	_room().add_child(_ground)
	_ground.height = func(_x: float, z: float) -> float: return -clampf(minf((-z - 10.0) * 0.25, (z + 110.0) * 0.25), 0.0, 4.0)
	_ground.water = func(_x: float, _z: float) -> float: return -0.6
	_ground.lay("grass", Rect2(-30, -180, 60, 200))
	c = await _car(Ground.btr_kind())
	c.throttle = 1.0
	await _ground.run(14.0)
	t.check(c.position.y > -2.4 and c.position.y < -1.6, "it swims: y %s" % c.position.y)
	t.check(Ground.kmh(c) > 7.0 and Ground.kmh(c) < 11.0, "at %s km/h" % Ground.kmh(c))
	t.check(not c.stalled and c.flood == 0.0, "its engine runs, no water comes in")
	await _ground.run(60.0, func(_s: float) -> bool: return c.position.z > -126.0)
	t.check(c.position.z < -125.0 and c.position.y > -0.2, "it comes out on the other bank: %s" % c.position)
	return true


# ---------------------------------------------------------------- crashes and water

func test_crashes_into_a_wall_and_a_car() -> bool:
	for kmh: float in [30.0, 50.0, 70.0]:
		_road()
		_ground.wall(AABB(Vector3(-10, -1, -31), Vector3(20, 6, 1)))
		var c := await _car(Ground.car_kind())
		var list: Array[Dictionary] = []
		c.crashed.connect(func(r: Dictionary) -> void: list.append(r))
		c.put(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, -26)), Vector3(0, 0, -kmh / 3.6))
		await _ground.run(4.0)
		t.equal(list.size(), 1, "%d km/h into a wall: one crash" % kmh)
		if list:
			t.check(absf(list[0].v - kmh / 3.6) < 0.8, "its speed: %s m/s" % list[0].v)
			t.check(list[0].p[2] < -1.8 and list[0].d[2] > 0.98, "at the nose, the push goes back: %s %s" % [list[0].p, list[0].d])
		t.check(c.position.z > -29.0 and c.global_basis.y.y > 0.95, "it stands before the wall: %s" % c.position)
	_road()
	var a := await _car(Ground.car_kind())
	var b: Chassis = _ground.add(Ground.car_kind(), Vector3(0, 0.02, -15), PI / 2.0)
	await _ground.run(1.0)
	var list: Array[Dictionary] = []
	for c: Chassis in [a, b]:
		c.crashed.connect(func(r: Dictionary) -> void: list.append(r))
	a.linear_velocity = Vector3(0, 0, -50.0 / 3.6)
	await _ground.run(4.0)
	t.equal(list.size(), 1, "50 km/h into another car: one report for both")
	if list:
		t.check(list[0].has("o") and absf(absf(list[0].o.p[0]) - 0.8) < 0.15, "the side of the other car: %s" % list[0].get("o"))
	t.check(b.position.z < -17.0, "the other car is pushed away: %s" % b.position)
	return true


## web/test/btr.test.mjs: a tree that falls is gone between two steps; the crash still counts.
func test_a_crash_with_something_that_is_gone() -> bool:
	_road()
	_ground.wall(AABB(Vector3(-0.35, -0.5, -9.35), Vector3(0.7, 4, 0.7)))
	var post: Node = _ground.get_child(-1)
	var c := await _car(Ground.car_kind())
	var list: Array[Dictionary] = []
	c.crashed.connect(func(r: Dictionary) -> void: list.append(r))
	c.put(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, 0)), Vector3(0, 0, -9))
	for i in 180:
		await (t as SceneTree).physics_frame
		if post and c.linear_velocity.z > -5.0:
			post.free()
			post = null
	t.check(post == null, "it met the post")
	t.equal(list.size(), 1, "one crash")
	return true


func test_the_btr_pushes_a_car_away() -> bool:
	_road()
	_ground.wall(AABB(Vector3(-10, -1, -61), Vector3(20, 6, 1)))
	var btr := await _car(Ground.btr_kind())
	var car: Chassis = _ground.add(Ground.car_kind(), Vector3(0, 0.02, -30), PI / 2.0)
	var list: Array[Dictionary] = []
	for c: Chassis in [btr, car]:
		c.crashed.connect(func(r: Dictionary) -> void: list.append(r))
	btr.throttle = 1.0
	await _ground.run(14.0)
	t.check(car.position.z < -34.0, "the car goes before it: %s" % car.position)
	t.check(car.position.y < 1.0 and btr.global_basis.y.y > 0.97, "the car is not on its nose, and it does not climb the car: %s, up %s" % [car.position, btr.global_basis.y.y])
	t.check(not list.is_empty(), "the crash is told")
	t.check(btr.position.z > -60.0, "the wall stops it: %s" % btr.position)
	return true


func test_a_car_in_the_water() -> bool:
	Ground.fast(10)
	if _ground:
		_ground.queue_free()
	_ground = Ground.new()
	_room().add_child(_ground)
	_ground.height = func(_x: float, z: float) -> float: return -clampf((-z - 20.0) * 0.2, 0.0, 3.0)
	_ground.water = func(_x: float, _z: float) -> float: return -0.6
	_ground.lay("grass", Rect2(-20, -80, 40, 100))
	var c := await _car(Ground.car_kind())
	c.throttle = 1.0
	await _ground.run(5.0)
	t.check(c.stalled and not c.engine_on, "the water stalls the engine")
	t.check(c.position.z < -24.0 and c.position.z > -40.0, "the car stays in the water: %s" % c.position)
	await _ground.run(5.0)
	var part := c.flood
	t.check(part > 0.05 and part < 0.8, "the cabin fills: %s" % part)
	await _ground.run(35.0)
	t.check(c.flood == 1.0 and c.deep and c.position.y < -2.2, "it is full and lies on the bottom: %s, y %s" % [c.flood, c.position.y])
	return true


# ---------------------------------------------------------------- the module

func _press(action: StringName) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		_v.pulls._input(e)
		_v.seats._unhandled_input(e)


func test_key_e_the_wheel_of_the_seats_and_the_views() -> bool:
	await _join()
	_press(&"use")
	t.check(_v.seats.wheel.open and _v.seats.wheel.hover == 0, "the use key beside the car opens the wheel on the free driver seat")
	_v.seats.wheel.move(Vector2(60, -5))
	t.equal(_v.seats.wheel.hover, 1, "the mouse to the right points to the seat front right")
	_press(&"fire")
	t.equal(_net.got("sit"), [{"t": "sit", "c": 0, "s": 1}], "a click asks the server for this seat")
	_net.event.emit({"t": "seat", "c": 0, "s": 1, "id": 7})
	await _pass(1.2)
	var seat: Dictionary = _v.seat_state()
	t.check(seat.c == 0 and seat.s == 1 and _net.seated, "the own player sits there")
	var car: Vehicle = _v.list[0]
	t.check(_world.player.camera.global_position.distance_to(car.eye(1, false)) < 0.02, "his eye is at the eye of the seat")
	_press(&"lean")
	await _pass(0.6)
	t.check(_v.seat_state().lean and _net.lean and car.panes[3].drop == 1.0, "Q: he leans out, the window is down")
	_world.player.look(0.4, 0.0)
	await _pass(0.1)
	_press(&"camera")
	await _pass(0.1)
	t.equal(_v.seat_state().view, "tp", "V: the view behind the car")
	t.check(_world.player.camera.global_position.distance_to(car.position) > 4.0, "the camera is behind it")
	_press(&"camera")
	await _pass(0.1)
	t.equal(_v.seat_state().view, "drone", "V again: the drone")
	_press(&"camera")
	_press(&"use")
	t.equal(_net.got("unsit").size(), 1, "E: he asks to get out")
	_net.event.emit({"t": "seat", "c": 0, "s": 1, "id": 0})
	await _pass(0.8)
	t.check(_v.seat_state().is_empty() and not _net.seated, "he is out")
	t.check(_world.player.position.x > 1.0 and _world.player.position.x < 2.0 and absf(_world.player.position.y) < 0.1, "beside the right door: %s" % _world.player.position)
	return true


# ---- the firing ports of the BTR

## He leaves the BTR: the next test begins on foot.
func _out_of_btr() -> void:
	for s in 8:
		if _v.list[2].seats[s]:
			_net.event.emit({"t": "seat", "c": 2, "s": s, "id": 0})
	await _pass(0.6)


## The own player in seat `s` of the BTR.
func _in_btr(s: int) -> Vehicle:
	await _join()
	_world.player.place(Vector3(40.0, 0.0, 5.0), 0.0)
	_net.event.emit({"t": "seat", "c": 2, "s": s, "id": 7})
	await _pass(1.4)
	return _v.list[2]


func test_the_lean_key_puts_the_gun_into_the_port_of_the_seat() -> bool:
	var btr := await _in_btr(3)
	var seats: VehicleSeats = _v.seats
	var port := btr.kind.ports[3]
	t.check(not _v.seat_state().port and seats.aim_state().btr, "he sits down without a gun")
	_press(&"lean")
	t.check(seats.eye_moves(), "the eye is on its way: no shot")
	await _pass(0.5)
	t.check(_v.seat_state().port and _net.lean and not seats.eye_moves(), "Q: the gun is in the port, the server knows it")
	t.check(_world.player.camera.global_position.distance_to(btr.transform * port.eye) < 0.02, "his eye is at the port")
	var turned := func() -> float: return rad_to_deg(wrapf(_v.yaw_of(btr) - _world.player.yaw, -PI, PI))
	for case: Array in [[-3.0, 60.0], [6.0, 25.0]]:
		_world.player.look(case[0], 0.0)
		await _pass(0.05)
		t.check(absf(turned.call() - case[1]) < 0.5, "the look stops %.0f degrees to the right of the front: %.1f" % [case[1], turned.call()])
	_world.player.look(0.0, 3.0)
	await _pass(0.05)
	t.check(absf(rad_to_deg(_world.player.pitch) - 30.0) < 0.5, "and 30 degrees up: %.1f" % rad_to_deg(_world.player.pitch))
	var out: Vector3 = seats.in_port(btr.basis.orthonormalized() * Vector3.FORWARD)
	t.check(absf(rad_to_deg(atan2(out.x, -out.z)) - 25.0) < 0.1, "the spread of a gun takes no bullet out of the angle")
	_press(&"camera")
	await _pass(0.5)
	t.check(not _v.seat_state().port and _v.seat_state().view == "tp" and not _net.lean, "V takes the gun out of the port")
	for s: int in [0, 2]:
		await _in_btr(s)
		_press(&"lean")
		await _pass(0.5)
		t.check(not _v.seat_state().port, "seat %d has no port" % s)
		await _out_of_btr()
	await _out_of_btr()
	return true


func test_the_ports_lie_on_the_hull_and_look_out_of_it() -> bool:
	var btr := await _in_btr(3)
	for s: int in btr.kind.ports:
		var port := btr.kind.ports[s]
		t.check(signf(port.at.x) == signf(btr.kind.exits[s].x), "the port of seat %d is on its side" % s)
		var blocked := 0
		for i in 9:
			for k in 6:
				var look := port.held(port.middle + port.half * (i / 4.0 - 1.0), lerpf(port.pitch.x, port.pitch.y, k / 5.0))
				var way := btr.basis.orthonormalized() * (Basis.from_euler(Vector3(look.y, look.x, 0)) * Vector3.FORWARD)
				blocked += int(not btr.ray(btr.eye(s, true), way, 6.0).is_empty())
		t.equal(blocked, 0, "no bullet of seat %d meets the own hull" % s)
		var gun: Dictionary = _v.port_gun(2, s, _v.yaw_of(btr) + port.middle, 0.15)
		t.check(gun.at.distance_to(btr.transform * port.at) < 0.001 and btr.ray(gun.at + gun.way * Actor.PORT_OUT, gun.way, 3.0).is_empty(), "the others see the barrel of seat %d outside" % s)
	await _out_of_btr()
	return true


func test_shots_through_a_port_make_smoke_in_the_hull() -> bool:
	var btr := await _in_btr(3)
	for i in 30:
		_v.port_shot(2, true)
	var full := btr.fumes
	t.check(full > 0.5, "a magazine: %.2f" % full)
	await _pass(1.0)
	t.check(btr.fumes < full and btr.fumes > 0.5 * full, "it goes away slowly")
	await _out_of_btr()
	return true


# ---- the camera behind the vehicle

var _built: Array[Node] = []


func _block(box: AABB, layer := 1) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.add_child(Chassis._box(box))
	_world.add_child(body)
	_built.append(body)


func _clear() -> void:
	for node in _built:
		node.free()
	_built.clear()


func test_the_camera_behind_a_car_stays_out_of_solid_things() -> bool:
	await _join()
	var seats: VehicleSeats = _v.seats
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(1.2)
	while _v.seat_state().view != "tp":
		_press(&"camera")
	await _pass(3.0)                          # the camera turned behind the car: +z
	var camera: Camera3D = _world.player.camera
	var whole := camera.global_position.z
	t.check(whole > 6.0, "nothing behind the car: the camera is %.2f m behind it" % whole)
	_block(AABB(Vector3(-3, 0, 4.0), Vector3(6, 3, 0.2)))
	await _pass(0.05)
	t.check(camera.global_position.z < 3.9 and camera.global_position.z > 3.0, "a wall 4 m behind: at once before it (%.2f)" % camera.global_position.z)
	_clear()
	await _pass(0.1)
	t.check(camera.global_position.z < 4.2, "the wall is gone: no jump back (%.2f)" % camera.global_position.z)
	var last := camera.global_position.z
	var step := 0.0
	for i in 180:
		await (t as SceneTree).process_frame
		step = maxf(step, camera.global_position.z - last)
		last = camera.global_position.z
	await _pass(2.0)
	t.check(step < 0.7 and absf(camera.global_position.z - whole) < 0.1, "it goes back softly (%.2f m in the largest step) to its place (%.2f)" % [step, camera.global_position.z])
	# a post, a wire, a rail and a mesh gate do not move it
	_block(AABB(Vector3(-0.05, 0, 3.0), Vector3(0.1, 4, 0.1)))
	_block(AABB(Vector3(-4, 1.75, 4.0), Vector3(8, 0.02, 0.02)))
	_block(AABB(Vector3(-4, 1.95, 5.0), Vector3(8, 0.12, 0.06)))
	_block(AABB(Vector3(-2, 0, 5.8), Vector3(4, 3, 0.1)), 2)
	_built[-1].set_meta("gate", 1)
	await _pass(0.1)
	t.check(absf(camera.global_position.z - whole) < 0.1, "a post, a wire, a rail and a gate of a fence do not move it (%.2f)" % camera.global_position.z)
	_block(AABB(Vector3(-3, 0, 4.4), Vector3(6, 3, 0.2)))
	await _pass(0.05)
	t.check(camera.global_position.z < 4.3 and camera.global_position.z > 3.0, "a wall behind the post counts (%.2f)" % camera.global_position.z)
	_clear()
	# the end of a wall is as narrow as a post, but deep
	_block(AABB(Vector3(-0.12, 0, 4.0), Vector3(0.24, 3, 8)))
	await _pass(0.05)
	t.check(camera.global_position.z < 3.9, "the narrow end of a wall counts (%.2f)" % camera.global_position.z)
	_clear()
	# a window: its pane has its own layer
	_block(AABB(Vector3(-3, 0, 4.0), Vector3(6, 3, 0.02)), Site.LAYER_PANES)
	await _pass(0.05)
	t.check(camera.global_position.z < 3.9, "a pane counts (%.2f)" % camera.global_position.z)
	_clear()
	_block(AABB(Vector3(-3, 2.6, 4.0), Vector3(6, 0.2, 8)))      # the ceiling behind an open door
	seats._boom.indoors = func(at: Vector3) -> bool: return at.z > 4.0
	await _pass(0.05)
	t.check(camera.global_position.z < 3.9, "it does not go into a room by an open door (%.2f)" % camera.global_position.z)
	seats._boom.indoors = seats._indoors
	_clear()
	# a hill behind the car
	_block(AABB(Vector3(-8, 0, 5.0), Vector3(16, 1.9, 20)))
	await _pass(0.05)
	var at := camera.global_position
	t.check(at.z < 5.0 or at.y > 1.9 + 0.15, "it stays over the ground (%s)" % at)
	_clear()
	# another car behind this one
	_v.list[1].body.put(Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 5.2)))
	await _pass(0.1)
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	ball.shape.radius = 0.15
	ball.transform.origin = camera.global_position
	ball.collision_mask = Chassis.LAYER
	t.check(camera.global_position.z < whole - 0.5 and _world.get_world_3d().direct_space_state.intersect_shape(ball).is_empty(), "it is not in another car (%s)" % camera.global_position)
	_v.list[1].body.put(Transform3D(Basis.IDENTITY, Vector3(20, 0.6, 0)))
	while _v.seat_state().view != "fp":       # the next seat begins with the last view
		_press(&"camera")
		await _pass(0.05)
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 0})
	await _pass(0.2)
	return true


class Fog extends Node:
	var chokes := true


func test_in_the_fog_of_an_ambush_the_engine_misses() -> bool:
	await _join()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(1.0)
	var fog := Fog.new()
	_world.modules[&"ambush"] = fog
	_v.seats.keys[&"forward"] = true
	await _pass(0.1)
	var car: Vehicle = _v.list[0]
	t.equal(car.body.throttle, 0.0, "no throttle now")
	fog.chokes = false
	await _pass(0.1)
	t.equal(car.body.throttle, 1.0, "then it goes on")
	_v.seats.keys.clear()
	_world.modules.erase(&"ambush")
	fog.free()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 0})
	return true


func test_the_driver_drives_and_the_frames_go_out() -> bool:
	await _join()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(1.0)
	_net.frames.clear()
	_v.seats.keys[&"forward"] = true
	await _pass(3.0)
	var car: Vehicle = _v.list[0]
	t.check(car.position.z < -8.0 and car.gear >= 1, "W: the car drives: %s" % car.position)
	t.check(_net.frames.size() > 60 and _net.frames.size() < 110, "30 frames in a second: %d in 3 s" % _net.frames.size())
	_press(&"lights")
	_v.seats.keys.clear()
	_v.seats.keys[&"horn"] = true
	await _pass(0.2)
	t.check(car.lights and car.horn, "L: the lamps, H: the horn")
	# another page draws it from the frame
	var other := Vehicle.new(_v, _v.models, 1, car.kind)
	other.body.set_mine(false)
	other.apply_remote(1.0, car.pack_state().slice(2))
	other.take_pose(1.0, 1.0)
	t.check(other.position.distance_to(car.body.position) < 0.01 and other.lights and other.horn and other.gear == car.gear, "the frame has the place, the lamps, the horn and the gear")
	t.check(absf(other.rpm - car.body.drive.rpm) <= 20.0 and absf(other.susp[2] - car.body.susp[2]) < 0.006, "the engine speed and the springs")
	other.gone()
	_v.seats.keys.clear()
	_v.seats.keys[&"brake"] = true
	await _pass(3.0)
	t.check(car.velocity.length() < 0.1, "Space: it stands")
	_v.seats.keys.clear()
	_net.sent.clear()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 0})
	await _pass(3.0)
	t.equal(_net.got("crest").filter(func(e: Dictionary) -> bool: return e.c == 0).size(), 1, "without a driver it comes to rest and the server hears it once")
	return true


func test_a_frame_of_the_server_moves_the_car_of_another_page() -> bool:
	await _join([9, 0, 0])
	var car: Vehicle = _v.list[0]
	t.check(not car.is_mine() and car.body.freeze, "the car of player 9 is not simulated here")
	var data := PackedByteArray()
	data.resize(10 + 36)
	data[0] = 7
	data.encode_double(1, 100.0)
	data[9] = 1
	data.encode_s32(12, 300)
	data.encode_s32(16, 2)
	data.encode_s32(20, -400)
	data.encode_s16(30, 32767)
	data.encode_s16(12 + 24, -500)
	data[12 + 29] = 2
	_v._on_cars(data)
	data.encode_double(1, 100.1)
	data.encode_s32(20, -500)
	_net.time = 100.05
	_v._on_cars(data)
	await _pass(0.1)
	t.check(car.position.distance_to(Vector3(3, 0.02, -4.5)) < 0.01, "it is where the frame says: %s" % car.position)
	t.check(car.body.global_position.distance_to(car.position) < 0.05, "and its body too")
	_net.event.emit({"t": "cauth", "c": 0, "id": 7})
	_net.time = INF
	await _pass(0.3)
	t.check(car.is_mine() and not car.body.freeze, "with the authority this page simulates it")
	t.check(car.position.z < -4.9, "and it rolls on with its velocity: %s" % car.position)
	return true


func test_the_damage_from_the_server() -> bool:
	await _join()
	var car: Vehicle = _v.list[0]
	var nose := car.body.hull_points[0].duplicate()
	var holes := Node3D.new()                # as FxMarks makes it
	holes.name = "Holes"
	car.add_child(holes)
	_net.event.emit({"t": "crash", "c": 0, "v": 19.4, "p": [0.0, 0.6, -2.05], "d": [0.0, 0.0, 1.0], "w": 0.8, "lost": 16, "dent": true})
	var front := 0.0
	var before := 0.0
	for p in car.body.hull_points[0]:
		front = minf(front, p.z)
	for p in nose:
		before = minf(before, p.z)
	t.check(car.dents.size() == 1 and front > before + 0.4, "70 km/h: the nose is %s m shorter, also in the physics" % (front - before))
	t.check(car.get_node_or_null(^"Holes") == null, "no bullet hole hangs over the bent body")
	t.check(car.panes[0].gone, "the windshield is gone")
	var hit: Array = _v.ray(car.position + Vector3(0, 0.6, -5), Vector3(0, 0, 1), 10.0)
	t.check(hit and hit[-1].dist > 3.2, "a bullet meets the bent body: %s" % [hit])
	_net.event.emit({"t": "crash", "c": 0, "v": 18.0, "p": [-0.8, 0.6, 0.0], "d": [1.0, 0.0, 0.0], "w": 0.8, "lost": 16 | 2 | 8, "dent": true})
	t.check(car.doors.door_FR.lost and car.doors.door_RR.lost and not car.doors.door_FL.lost, "a side impact from the left: the doors of the right side fly off")
	t.equal(car._flying.size(), 2, "2 doors fly")
	_net.event.emit({"t": "cdmg", "c": 0, "hp": 200, "flat": 5, "glass": 0b110001})
	t.check(car.hp == 200 and car.body.flat == 5, "flat tyres count in the physics")
	_net.event.emit({"t": "cover", "c": 0, "left": 9.0})
	t.check(car.hud().over and car.hud().boom == null, "overturned: it does not explode")
	_net.event.emit({"t": "cover", "c": 0, "left": -1})
	t.check(not car.hud().over, "it stands again")
	_net.event.emit({"t": "cfire", "c": 0, "left": 10})
	t.check(car.st == 1 and car.hud().boom > 9.0, "it burns")
	_net.event.emit({"t": "cboom", "c": 0, "p": [0, 0.8, 0], "by": 9})
	await _pass(0.4)
	t.check(car.st == 2 and car.body.wreck and car.position.y > 0.5, "the explosion throws the wreck up: %s" % car.position)
	_net.event.emit({"t": "cspawn", "c": 0, "home": [0.0, 0.0, 0.0, 0.0]})
	await _pass(0.5)
	t.check(car.st == 0 and car.dents.is_empty() and car.lost == 0 and car._flying.is_empty() and not car.panes[0].gone, "a new car stands at home")
	t.check(car.body.hull_points[0] == nose and absf(car.position.y) < 0.03, "with a straight nose")
	return true


func test_bullets_meet_panes_panels_wheels_and_armour() -> bool:
	await _join()
	var side: Array = _v.ray(Vector3(-5, 0.6, 0.3), Vector3(1, 0, 0), 20.0)
	t.check(side.size() == 1 and side[0].kind == "body" and absf(side[0].position.x + 0.78) < 0.08 and side[0].normal.x < -0.8, "the door from the left: %s" % [side])
	var glass: Array = _v.ray(Vector3(-5, 1.15, -0.1), Vector3(1, 0, 0), 20.0)
	t.check(glass.size() >= 1 and glass[0].kind == "pane" and glass[0].pane == 2, "the window of the driver: %s" % [glass])
	var nose: Array = _v.ray(Vector3(0, 0.6, -6), Vector3(0, 0, 1), 20.0)
	t.check(nose and nose[-1].part == 1, "the engine bay behind the grille: %s" % [nose])
	var wheel: Array = _v.ray(Vector3(-5, 0.25, -1.2), Vector3(1, 0, 0), 20.0)
	t.check(wheel and wheel[-1].part == 3, "the tyre front left: %s" % [wheel])
	_v.break_pane(0, 2)
	glass = _v.ray(Vector3(-5, 1.15, -0.1), Vector3(1, 0, 0), 20.0)
	t.check(glass.is_empty() or glass[0].get("pane", -1) != 2, "a broken pane does not stop the next one")
	var hull: Array = _v.ray(Vector3(34, 1.2, 1.0), Vector3(1, 0, 0), 20.0)
	t.check(hull and hull[-1].armour and hull[-1].car == 2, "the armour of the BTR: %s" % [hull])
	t.equal(_v.ray(Vector3(34, 1.2, 1.0), Vector3(1, 0, 0), 20.0, 2).size(), 0, "not the own vehicle of a gun")
	return true


func test_a_passenger_shoots_through_his_own_panes() -> bool:
	await _join()
	var car: Vehicle = _v.list[0]
	var out: Array = _v.ray(car.eye(1, false), Vector3(0, 0, -1), 20.0)
	t.check(out and out[0].kind == "pane" and out[0].pane == 0 and out[0].car == 0, "ahead: his own windshield: %s" % [out])
	out = _v.ray(car.eye(1, false), Vector3(1, 0, 0), 20.0)
	t.check(out and out[0].kind == "pane" and out[0].pane == 3, "to the side: the window of his door: %s" % [out])
	return true


func test_a_wreck_smokes_for_a_page_that_comes_later() -> bool:
	await _join()
	var rows := []
	for c in 3:
		rows.append({"c": c, "kind": 1 if c == 2 else 0, "home": [20.0 * c, 0.0, 0.0, 0.0], "p": [20.0 * c, 0.02, 0.0], "q": [0, 0, 0, 1], "seats": [0, 0, 0, 0, 0, 0, 0, 0].slice(0, 8 if c == 2 else 5),
			"auth": 0, "hp": 0 if c < 2 else 1500, "flat": 0, "glass": 0, "st": 2 if c == 0 else 1 if c == 1 else 0, "left": 8.0, "lost": 0, "dents": [], "over": -1, "flood": 0, "deep": false, "arms": [50, 250]})
	_v._on_event({"t": "welcome", "id": 7, "cars": rows})
	_fx.calls.clear()
	await _pass(1.0)
	var smoke := func(c: int) -> int: return _fx.calls.filter(func(e: Array) -> bool: return e[1] == VehicleEffects.SMOKE_BOOK and e[2].p.distance_to(Vector3(20.0 * c, 1, 0)) < 4.0).size()
	t.check(smoke.call(0) >= 4, "the wreck: %d puffs in a second" % smoke.call(0))
	t.check(smoke.call(1) >= 8 and _fx.count("particles", VehicleEffects.FIRE_BOOK) >= 8, "the car that burns: smoke and flames")
	t.equal(smoke.call(2), 0, "the BTR is whole")
	_net.event.emit({"t": "cdmg", "c": 2, "hp": 500})
	_v.list[2].asleep = true
	await _pass(2.5)
	_fx.calls.clear()
	await _pass(1.0)
	t.check(smoke.call(2) >= 4, "a parked one with a third of its hp smokes without gaps: %d" % smoke.call(2))
	return true


func test_a_mark_on_a_btr_lies_on_its_plates() -> bool:
	await _join()
	var btr: Vehicle = _v.list[2]
	while _v.models.btr_parts.is_empty():
		await _pass(0.1)
	_world.player.place(Vector3(36, 0, 6), 0.0)
	await _pass(0.2)
	var far := 0.0
	var moved := 0
	for i in 40:
		var from := btr.position + Vector3(-8, 0.9 + 0.03 * i, -3.0 + 0.15 * i)
		var hit: Array = _v.ray(from, Vector3(1, 0, 0), 20.0)
		if hit.is_empty() or hit[-1].kind != "body":
			continue
		var hull := btr.shell().intersect_ray(btr.transform.affine_inverse() * from, Vector3(1, 0, 0))
		var off: float = hit[-1].position.distance_to(btr.transform * (hull.position as Vector3))
		moved += int(off > 0.002)
		far = maxf(far, off)
	t.check(moved > 5 and far < 0.41, "%d of 40 marks moved from the hull to a plate, at most %.3f m" % [moved, far])
	return true


func test_a_charge_and_a_blast_move_a_car() -> bool:
	await _join()
	var car: Vehicle = _v.list[0]
	var charge := Node3D.new()
	_v.body_of(0).add_child(charge)
	charge.position = Vector3(0, 1.4, 0)
	_v.blast(Vector3(2.5, 0.2, 0), 9.0, true)
	await _pass(0.5)
	t.check(car.position.x < -0.5, "C4 at its side pushes it away: %s" % car.position)
	t.check(charge.global_position.distance_to(car.transform * Vector3(0, 1.4, 0)) < 0.01, "a charge on it goes with it")
	charge.queue_free()
	await _join()
	_v.blast(Vector3(2.5, 0.2, 0), 2.5, true)
	await _pass(0.3)
	t.check(absf(car.position.x) < 0.05, "a hand grenade does not")
	return true


func test_a_car_runs_a_player_over() -> bool:
	await _join()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(0.3)
	_players.who.feet = Vector3(0.2, 0, -9)
	_v.list[0].body.linear_velocity = Vector3(0, 0, -12)
	await _pass(1.0)
	var runs := _net.got("run")
	t.equal(runs.size(), 1, "one message for one victim")
	if runs:
		t.check(runs[0].id == 9 and runs[0].c == 0 and runs[0].v > 10.0 and runs[0].v < 13.0, "at the speed of the car: %s" % runs[0])
	return true


func test_a_car_without_a_page_wakes_before_the_contact() -> bool:
	await _join([7, 0, 0])
	var other: Vehicle = _v.list[1]
	other.put(Transform3D(Basis.IDENTITY, Vector3(0, 0.02, -12)))
	_v.list[0].body.wake()
	_v.list[0].body.linear_velocity = Vector3(0, 0, -10)
	for i in 90:
		await _pass(1.0 / 60.0)
		if not _net.got("cwake").is_empty():
			break
	t.check(not _net.got("cwake").is_empty(), "the page asks for the car that it touches")
	_net.event.emit({"t": "cauth", "c": 1, "id": 7})
	await _pass(1.0)
	t.check(other.position.z < -12.2, "and gives it the push: %s" % other.position)
	return true


func test_a_thrown_player_flies_lies_and_gets_up() -> bool:
	await _join()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(1.0)
	_net.event.emit({"t": "throw", "c": 0, "s": 0, "id": 7, "v": [0.0, 3.0, -14.0], "way": 0})
	var player := _world.player
	t.check(_v.seat_state().is_empty() and player.position.z < -1.2, "he is before the windshield: %s" % player.position)
	await _pass(0.2)
	t.check(player.position.z < -3.5 and player.position.y > 0.4, "he flies: %s" % player.position)
	player.keys[&"forward"] = true
	var yaw := player.yaw
	player.look(0.5, 0.0)
	t.check(absf(wrapf(player.yaw - yaw - 0.5, -PI, PI)) < 1e-4, "he looks round in the flight")
	await _pass(0.6)
	t.check(not _v.seats.thrown.is_empty(), "he lies and has no control")
	await _pass(2.0)
	t.check(_v.seats.thrown.is_empty() and not player.crouched and player.on_floor, "then he stands up")
	player.keys.clear()
	return true


## A pull of the own player out of seat 0 of car 0, the zombie 5, up to the step `st`.
func _pull(st: int, more := {}) -> Dictionary:
	var ev := {"t": "pull", "i": 3, "c": 0, "s": 0, "id": 7, "z": 5, "st": st, "at": _net.clock}
	ev.merge(more)
	_net.event.emit(ev)
	return ev


func test_a_zombie_pulls_the_driver_out_and_the_key_throws_it_off() -> bool:
	await _join()
	_net.clock = 100.0
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(1.0)
	var car: Vehicle = _v.list[0]
	var player := _world.player
	_net.sent.clear()
	_pull(0)
	var ready: Array = _net.got("pullready")
	t.check(ready.size() == 1 and ready[0].has("p"), "the page says where he will lie: %s" % [ready])
	var at := Vector3(ready[0].p[0], ready[0].p[1], ready[0].p[2])
	var l := car.transform.affine_inverse() * at
	t.check(-l.x > 1.2 and -l.x < 2.4 and absf(l.y) < 0.6, "beside the door of the driver: %s" % l)
	t.check(_v.pulls._shown().own and _v.seat_state().view != "", "he sees the warning, and he can still drive")
	var where := {"p": ready[0].p, "yaw": ready[0].yaw}
	_pull(1, where)
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 0})
	t.check(player.seat == _v.pulls and _v.seats.v == null and _v.seat_state().s == 0, "he is out of the seat, and has no gun")
	_press(&"use")
	t.equal(_net.got("pullfree").size(), 0, "too early in the fall")
	_net.clock += 1.2
	await _pass(0.3)
	t.check(player.position.distance_to(at) < 0.05, "he lies at his place: %s, %s" % [player.position, at])
	_pull(2, where)
	await _pass(0.2)
	t.check(player.camera.global_position.y < at.y + 0.6, "his eye is near the ground: %s" % player.camera.global_position)
	t.check(_v.pulls._shown().has("key"), "he sees the key")
	_press(&"use")
	_press(&"use")
	t.equal(_net.got("pullfree").size(), 1, "one press, one message")
	_pull(3, where)
	_net.clock += 1.7
	await _pass(0.1)
	_pull(5, {"why": "free"})
	await _pass(0.2)
	t.check(player.seat == null and not player.crouched and _v.pulls.list.is_empty() and _v.seat_state().is_empty(), "he stands and has control again")
	t.check(_v.pulls.keeps_off(), "the dead keep off for a moment")
	return true


func test_a_wall_beside_the_door_saves_the_driver() -> bool:
	await _join()
	_net.clock = 100.0
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(1.0)
	var car: Vehicle = _v.list[0]
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.add_child(Chassis._box(AABB(Vector3(-0.5, -1, -6), Vector3(1, 4, 12))))
	wall.transform = car.transform.translated_local(Vector3(-2.0, 0, 0))
	_world.add_child(wall)
	await _pass(0.1)
	_net.sent.clear()
	_pull(0)
	var ready: Array = _net.got("pullready")
	t.check(ready.size() == 1 and not ready[0].has("p"), "no room for him: %s" % [ready])
	_pull(5, {"why": "away"})
	t.check(_v.seats.v == car, "he sits")
	wall.free()
	return true


## All come from the front of the car, as after a drive into them.
func test_the_dead_take_places_round_a_slow_car() -> bool:
	await _join()
	var car: Vehicle = _v.list[0]
	for seat in 5:
		for count: int in [3, 8]:
			var ring: CarRing
			var all: Dictionary[int, Zombie] = {}
			for i in count:
				var at := car.transform * Vector3(-2.0 + 0.5 * i, 0, -6.0 - 0.3 * (i % 3))
				all[i + 1] = Zombie.new({"id": i + 1, "k": 0, "v": 0, "p": [at.x, at.y, at.z], "yaw": 0.0, "hp": 100, "max": 100, "own": 7, "how": 0})
			var inside := 0
			for n in 400:
				var next := CarRing.of(car, seat)
				next.share(all, func(_z: Zombie) -> bool: return true, ring)
				ring = next
				for id in all:
					var z := all[id]
					z.position = z.position.move_toward(ring.step(z.position, ring.places[id]), 0.05)
					var l := car.transform.affine_inverse() * z.position
					inside += int(absf(l.x) < car.kind.half.x and absf(l.z) < car.kind.half.z)
			var corners := {}
			var door := INF
			for id in all:
				var l := car.transform.affine_inverse() * all[id].position
				t.check(maxf(absf(l.x) - car.kind.half.x, absf(l.z) - car.kind.half.z) < 0.6, "seat %d, %d of them: one stands away from the car: %s" % [seat, count, l])
				corners[Vector2(signf(l.x), signf(l.z))] = true
				door = minf(door, Vector2(l.x, l.z).distance_to(ring.spots[0]))
			t.check(corners.size() >= 3 and door < 0.1 and inside == 0, "seat %d, %d of them: %d corners, %.2f m to the door, %d steps in the hull" % [seat, count, corners.size(), door, inside])
	return true


func test_deep_water_keeps_the_doors_shut() -> bool:
	await _join()
	var car: Vehicle = _v.list[0]
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(1.0)
	car.body.deep = true
	car.body.flood = 0.5
	car.deep = true
	car.flood = 0.5
	t.check(car.locked(), "the door does not open while the cabin fills")
	_net.sent.clear()
	_v.seats.leave()
	t.check(_net.got("unsit").is_empty(), "E does nothing then")
	car.flood = 1.0
	t.check(not car.locked(), "in a full cabin it opens")
	return true


func test_the_turret_and_the_guns_of_the_btr() -> bool:
	await _join()
	var btr: Vehicle = _v.list[2]
	btr.slew(-3.0, 0.0, 1.0)
	t.check(absf(btr.turret_yaw + PI / 3.0) < 1e-5, "60 degrees in a second: %s" % btr.turret_yaw)
	btr.turret_yaw = 3.0
	btr.slew(-3.0, 9.0, 1.0)
	t.check(absf(btr.turret_yaw + 3.0) < 1e-5 and absf(btr.turret_pitch - PI / 4.0) < 1e-5, "over the back, not through the front: %s" % btr.turret_yaw)
	btr.slew(-3.0, -9.0, 9.0)
	t.check(absf(rad_to_deg(btr.turret_pitch) + 4.0) < 0.01, "not lower than 4 degrees")
	btr.turret_yaw = 0.0
	btr.turret_pitch = 0.0
	_net.event.emit({"t": "seat", "c": 2, "s": 0, "id": 7})
	await _pass(1.4)
	t.equal(btr.operator(), 0, "without a gunner the driver has the guns")
	_v.seats.move_seat(2)
	t.equal(_net.got("sit"), [{"t": "sit", "c": 2, "s": 2}], "key 3: the seat of the gunner")
	_net.event.emit({"t": "seat", "c": 2, "s": 0, "id": 0})
	_net.event.emit({"t": "seat", "c": 2, "s": 2, "id": 7})
	await _pass(0.3)
	t.check(_v.seat_state().s == 2 and _v.seats.mode == "sight", "he moves inside and looks through the sight")
	t.check(btr.doors.values().all(func(d: Vehicle.Door) -> bool: return d.a == 0.0), "no hatch opens for it")
	Options.opts.aimToggle = true
	_press(&"aim")
	t.check(_v.seats.aim_held, "with the option aimToggle a press opens the near picture of the sight, and it stays")
	_press(&"aim")
	t.check(not _v.seats.aim_held, "the next press closes it")
	Options.opts.aimToggle = false
	_press(&"aim")
	t.check(not _v.seats.aim_held, "without it the button must be held")
	_players.who.feet = Vector3(40, 0, -60)
	_weapons.shots.all = 0
	_weapons.shots.bright = 0
	var to: Vector3 = _players.who.feet + Vector3(0, 1.2, 0) - btr.turret_point(btr.kind.sight_at, true)
	_v.seats._crew = Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await _pass(0.6)
	_v.guns.trigger(true)
	var end := Time.get_ticks_msec() + 500          # the rate of fire keeps the clock of the computer
	while Time.get_ticks_msec() < end:
		await _pass(0.02)
	_v.guns.trigger(false)
	await _pass(0.3)
	var fired := _net.got("fire")
	t.check(fired.size() >= 4 and fired.size() <= 6 and fired[0].w == 100, "14.5 mm: %d shots in half a second" % fired.size())
	t.equal(btr.arms[0], 50 - fired.size(), "each takes a round of the belt")
	t.check(_weapons.shots.all >= fired.size() and _weapons.shots.bright < _weapons.shots.all, "each round has a streak, not only the tracers: %d lines for %d rounds" % [_weapons.shots.all, fired.size()])
	var ends := _net.got("land")
	t.check(ends.size() == fired.size() and ends.any(func(e: Dictionary) -> bool: return e.hit == 9), "they hit the man at 60 m: %s" % [ends.map(func(e: Dictionary) -> Variant: return e.hit)])
	_players.who.feet = Vector3(0, -50, 0)
	_water.shore = -INF
	_water.level = 0.5
	_audio.calls.clear()
	var btr_at := btr.turret_point(btr.kind.guns_at, false)
	_v.guns._add(true, 1, 7, 1, Vector3(60, 3, -40), Vector3(0, -1, -0.2), 2)
	await _pass(0.2)
	t.check(_audio.count("play", "bullet_water") == 1 and _audio.calls[-1][2].y == 0.5, "a round into the water: the splash on its surface, no sound of the bottom: %s" % [_audio.calls])
	_water.shore = INF
	_audio.calls.clear()
	_fx.calls.clear()
	_v.guns._add(true, 2, 7, 1, btr_at + Vector3(-9, -0.9, 0), Vector3(1, 0, 0), -1)
	await _pass(0.2)
	t.check(_audio.count("armor_hit") == 1 and _audio.count("impact") == 0 and _fx.count("sparks") == 1, "a round on the armour rings: %s" % [_audio.calls])
	_v.guns.next()
	_v.guns.trigger(true)
	await _pass(0.4)
	_v.guns.trigger(false)
	t.check(btr.arms[1] < 250 and _net.got("fire")[-1].w == 101, "X: the 7.62 mm gun")
	_v.guns.reload()
	t.equal(_net.got("reload"), [{"t": "reload", "w": 101}], "R asks for a belt")
	_net.event.emit({"t": "carms", "c": 2, "ammo": [44, 0], "left": [0, 6.0]})
	t.check(_v.guns.belts(btr)[1].part != null and _v.guns.belts(btr)[1].part < 0.1, "the belt change runs")
	_v.seats.leave_all()
	return true


func test_a_player_on_the_deck_goes_with_the_btr() -> bool:
	await _join()
	var btr: Vehicle = _v.list[2]
	var player := _world.player
	player.place(Vector3(40, 1.95, 2.0), 0.0)
	await _pass(1.0)
	t.check(player.on_floor and player.position.y > 1.7, "he stands on the roof: %s" % player.position)
	_net.event.emit({"t": "seat", "c": 2, "s": 0, "id": 9})
	btr.body.driven = true
	btr.body.throttle = 1.0
	btr.body.steer_key = 1.0
	await _pass(3.0)
	btr.body.driven = false
	btr.body.throttle = 0.0
	var on := btr.transform.affine_inverse() * player.position
	t.check(btr.position.distance_to(Vector3(40, 0, 0)) > 5.0, "the BTR drove: %s" % btr.position)
	t.check(on.distance_to(Vector3(0, 1.9, 2.0)) < 0.5, "he stands at the same place of the roof: %s" % on)
	t.check(player.yaw > 0.1, "and turned with it: %s" % player.yaw)
	return true


func test_a_page_without_a_server_plays_alone() -> bool:
	await _join()
	_v._go_offline()
	_net.alive = false               # mode "play" without an answer of a server
	_net.sent.clear()
	var car: Vehicle = _v.list[0]
	car.respawn()
	_world.player.place(car.transform * Vector3(-1.5, 0.0, 0.0), 0.0)
	await _pass(0.6)
	_press(&"use")
	_press(&"fire")
	await _pass(1.2)
	t.check(_v.seat_state().get("c", -1) == 0 and _v.seat_state().s == 0, "he sits down at once: %s" % _v.seat_state())
	var from := car.position
	_v.seats.keys[&"forward"] = true
	await _pass(2.0)
	_v.seats.keys.clear()
	t.check(car.position.distance_to(from) > 3.0, "he drives: %s" % car.position)
	_v.crash(0, {"v": 14.0, "p": [0.0, 0.6, -2.05], "d": [0.0, 0.0, 1.0], "w": 0.8, "lost": 0, "dent": true})
	t.equal(car.dents.size(), 1, "a crash bends it")
	_press(&"use")
	await _pass(0.3)
	t.check(_v.seat_state().is_empty(), "he gets out")
	t.equal(_net.sent.size(), 0, "nothing goes to a server")
	_net.alive = true
	return true


## The module `plants` takes 6 m/s from the car at once: the trunk breaks.
class Trees extends Water:
	var steps := 0

	func vehicle(id: int, _kind: int, _own: bool, _mass: float, _pose: Transform3D, velocity: Vector3, _delta: float) -> Vector3:
		steps += int(id == 0)
		return velocity * (1.0 - 6.0 / velocity.length()) if id == 0 and steps == 12 else velocity


class StruckHud extends Node:
	var notes: Array[String] = []
	var struck := 0

	func btr_struck() -> void:
		struck += 1

	func note(parts: Array, _words := "") -> void:
		notes.append(parts[1])


func test_a_blow_throws_the_car_and_hands_put_it_right() -> bool:
	await _join()
	var car: Vehicle = _v.list[0]
	await _pass(0.5)
	_net.sent.clear()
	var from := car.position
	var side := car.basis.x
	_net.event.emit({"t": "shove", "c": 0, "v": [side.x * 5.6, 4.0, side.z * 5.6], "w": [-2.8 * car.basis.z.x, 0.0, -2.8 * car.basis.z.z]})
	var high := 0.0
	for i in 30:
		await _pass(0.1)
		high = maxf(high, car.position.y - from.y)
	t.check(high > 0.5, "it goes up: %.1f" % high)
	var flew := Vector2(car.position.x - from.x, car.position.z - from.z).length()
	t.check(flew > 4.0 and flew < 7.0, "it flies some meters: %.1f, up %.2f" % [flew, car.basis.y.y])
	t.check(_net.got("crash").is_empty(), "and its landing is no crash")
	car.body.put(Transform3D(Basis(Vector3.BACK, PI), car.position + Vector3(0, 1.6, 0)))
	await _pass(1.5)
	t.check(car.basis.y.y < 0.0 and _v.work.what(0) == VehicleWork.Act.RIGHT, "it lies on its roof")
	_world.player.place(car.position + Vector3(2.2, 0.2, 0), PI / 2.0)
	await _pass(0.3)
	t.check(_v.work.begin(0), "the key begins the work")
	await _pass(0.6)
	t.equal(_net.got("vhold").map(func(e: Dictionary) -> Array: return [e.do, e.on]), [[0, true]], "after a moment the server hears of it")
	t.equal(_v.work.release(), -1, "a long press opens no wheel")
	_net.event.emit({"t": "upright", "c": 0})
	await _pass(2.5)
	t.check(car.basis.y.y > 0.95 and car.position.y < 1.0, "it stands on its wheels: %s, %s" % [car.basis.y, car.position])
	var btr: Vehicle = _v.list[2]
	_net.event.emit({"t": "gun", "c": 2, "broken": true})
	t.check(btr.gun_broken and _v.work.what(2) == VehicleWork.Act.GUN, "the gun is broken")
	_net.event.emit({"t": "gun", "c": 2, "broken": false})
	var hud := StruckHud.new()
	_world.modules[&"hud"] = hud
	for step: Array in [[1440.0, 0], [840.0, 1], [240.0, 2]]:
		_v.seats.v = btr
		_net.event.emit({"t": "cdmg", "c": 2, "hp": step[0], "flat": 0, "glass": 0, "by": 0})
		t.equal(hud.notes.size(), step[1], "%d hp: only a blow has a sign" % step[0])
	_v.seats.v = null
	t.check(hud.notes.back() == "−40 %" and hud.struck == 2, "it says what it cost: %s" % [hud.notes])
	_world.modules.erase(&"hud")
	hud.free()
	t.check(not btr.gun_broken and _v.work.what(2) == VehicleWork.Act.HULL, "and mended: the blows are left")
	btr.hp = 600.0
	_v.seats.v = null
	_world.player.place(btr.transform * Vector3(-2.2, 0.2, 0), 0.0)
	await _pass(0.2)
	t.equal(_v.work.what(2), VehicleWork.Act.HULL, "a blow is left on it")
	_net.sent.clear()
	t.check(_v.work.begin(2) and _v.work.waits_for_wheel(), "the key begins")
	await _pass(0.3)
	t.check(_net.got("vhold").is_empty(), "a short press has no work")
	await _pass(0.5)
	t.equal(_net.got("vhold").map(func(e: Dictionary) -> Array: return [e.do, e.on]), [[3, true]], "a long one has")
	_net.event.emit({"t": "cdmg", "c": 2, "hp": 900.0, "flat": 0, "glass": 0, "by": 7})
	_net.event.emit({"t": "vwork", "c": 2, "do": 3, "n": 0, "done": 8.0, "need": 8.0, "at": 0.0})
	await _pass(0.2)
	t.equal(_net.got("vhold").size(), 2, "he holds it: the next part")
	_net.event.emit({"t": "cdmg", "c": 2, "hp": 1200.0, "flat": 0, "glass": 0, "by": 7})
	await _pass(0.2)
	t.check(_v.work.what(2) == -1 and not _v.work.working(), "80 %: more is not possible here")
	btr.hp = btr.kind.hp
	return true


func test_a_car_that_the_dead_beat_to_pieces_does_not_drive() -> bool:
	await _join()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	await _pass(1.0)
	var car: Vehicle = _v.list[0]
	_net.event.emit({"t": "cdmg", "c": 0, "hp": 30, "flat": 0, "glass": 0, "by": 0})
	var from := car.position
	_world.player.keys[&"forward"] = true
	_v.seats.keys[&"forward"] = true
	await _pass(2.0)
	t.check(car.broken() and car.hud().stalled and car.position.distance_to(from) < 0.3, "30 hp: the engine is dead: %.2f m" % car.position.distance_to(from))
	_net.event.emit({"t": "cdmg", "c": 0, "hp": 600, "flat": 0, "glass": 0, "by": 0})
	await _pass(2.0)
	t.check(not car.broken() and car.position.distance_to(from) > 1.0, "mended it drives: %.2f m" % car.position.distance_to(from))
	_v.seats.keys.clear()
	_world.player.keys.clear()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 0})
	await _pass(1.0)
	return true


func test_a_tree_that_a_car_fells_bends_it() -> bool:
	await _join()
	var trees := Trees.new()
	_world.modules[&"plants"] = trees
	_v.list[0].body.wake()
	_v.list[0].body.linear_velocity = Vector3(0, 0, -15)
	await _pass(0.5)
	_world.modules[&"plants"] = _water
	trees.free()
	var told := _net.got("crash")
	t.check(told.size() == 1 and absf(told[0].v - 6.0) < 1.5 and told[0].p[2] < -1.8, "one crash at the nose with the speed that the trunk took: %s" % [told])
	t.check(_v.list[0].velocity.length() > 5.0, "and it drives on")
	return true


func test_the_warm_up_leaves_nothing() -> bool:
	await _join()
	var before := _v.get_child_count()
	await _v.warm_up()
	await (t as SceneTree).process_frame
	t.equal(_v.get_child_count(), before, "its grains are gone")
	return true


func test_the_marks_of_the_tyres() -> bool:
	var none := TyreMarks.mark_of("asphalt", 15, 0, 0, false, false, false, 0, 0)
	t.equal(none, Vector2.ZERO, "a wheel that only rolls leaves nothing")
	t.equal(TyreMarks.mark_of("asphalt", 15, 0, 3, false, false, false, 0, 0), Vector2.ZERO, "a gentle stop too")
	for a: Array in [[15.0, 0.0, 9.0, false, false], [15.0, 5.0, 0.0, false, false], [15.0, 0.0, 0.0, true, false], [1.5, 0.0, 0.0, false, true]]:
		t.check(TyreMarks.mark_of("asphalt", a[0], a[1], a[2], a[3], a[4], false, 0, 0).x > 0.5, "rubber: %s" % [a])
	t.check(TyreMarks.mark_of("asphalt", 15, 0, 9, false, false, false, 0, 1).x < TyreMarks.mark_of("asphalt", 15, 0, 9, false, false, false, 0, 0).x, "less on a wet road")
	var soft := TyreMarks.mark_of("grass", 15, 0, 0, false, false, false, 0, 0)
	t.check(soft.y > 0.2 and soft.x == 0.0, "a print in soft ground")
	t.check(TyreMarks.mark_of("asphalt", 15, 0, 0, false, false, false, 1, 0).y > 0.3, "earth on the road")
	await _join()
	_net.event.emit({"t": "seat", "c": 0, "s": 0, "id": 7})
	_v.marks.clear()
	_v.list[0].body.linear_velocity = Vector3(0, 0, -20)
	_v.seats.keys[&"brake"] = true
	await _pass(2.5)
	_v.seats.keys.clear()
	t.check(_v.marks.count() > 60, "a hard stop from 72 km/h leaves %d quads" % _v.marks.count())
	_v.seats.leave_all()
	Ground.fast(1)
	_place.queue_free()
	return true
