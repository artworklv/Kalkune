extends "res://tests/vehicle_stage.gd"
## A straight drive to −z through things of the streets (tests/thing_road.gd), with the real module `vehicles`.

const Road := preload("res://tests/thing_road.gd")
const TICK := 1.0 / 60.0

class Run:
	var arrived := false
	var time := 0.0                       ## s to the end
	var at: Vector3
	var top := 0.0                        ## m, m/s: the highest place and the quickest way up of the vehicle
	var rise := 0.0
	var up := 1.0                         ## the least upright part of its up axis
	var slowest := INF                    ## km/h

var land: Road


## Vehicle `c` drives at `kmh` from z = `from` to z = −`length` through the things `rows`; it gives up after `most` s (0 = twice the
## time that it needs).
func course(c: int, rows: Dictionary, kmh: float, length: float, from := -6.0, most := 0.0) -> Run:
	await _join()
	Ground.fast(6)
	if land == null:
		land = Road.new()
		_world.modules[&"territory"] = land
		_world.add_child(land)
		land.setup(_world)
		land.things.loose.moved_here.connect(func(rows: Array) -> void: _net.send({"t": "tmove", "m": rows}))
		land.things.fell_here.connect(func(list: Array, speed: float) -> void: _net.send({"t": "tfell", "f": list, "v": speed}))
	await land.lay(rows)
	var v: Vehicle = _v.list[c]
	for o: Vehicle in _v.list:
		if o != v:
			o.put(Transform3D(Basis.IDENTITY, Vector3(100.0 + 10.0 * o.c, 0.02, 60.0)))
			o.body.put(o.transform)
	var speed := kmh / 3.6
	v.put(Transform3D(Basis.IDENTITY, Vector3(0.6, 0.02, from)))
	v.body.put(v.transform, Vector3(0, 0, -speed))
	v.body.drive = Drive.new(v.kind.engine)
	v.body.wake()
	v.body.driven = true
	_net.sent.clear()
	var run := Run.new()
	if most == 0.0:
		most = 2.0 * length / speed
	while run.time < most and not run.arrived:
		v.body.throttle = 1.0 if speed == 0.0 or v.body.linear_velocity.length() < speed else 0.0
		await _pass(TICK)
		run.time += TICK
		run.at = v.body.global_position
		run.arrived = run.at.z < -length
		if run.time > 0.3:                # it settles on its springs
			run.top = maxf(run.top, run.at.y)
			run.rise = maxf(run.rise, v.body.linear_velocity.y)
			run.up = minf(run.up, v.body.global_basis.y.y)
			run.slowest = minf(run.slowest, -v.body.linear_velocity.z * 3.6)
	v.body.throttle = 0.0
	v.body.driven = false
	return run
