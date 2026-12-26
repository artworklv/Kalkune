class_name Drive
extends RefCounted
## The driver, the engine and the gearbox of a vehicle (drive.js): pure rules on its own state and the numbers of a `Motor`.
##
## The gearbox is an automatic one over the real ratios: it shifts by the engine speed and by `demand` (the pedal of the
## last seconds: a driver who taps the key to hold a speed keeps his gear), holds a gear for `hold` s, and goes up only when
## the next gear can carry the vehicle (drag and slope). So it does not hunt between two gears. The gears below `first` are
## crawlers (the low range of the BTR): it goes there only when `first` cannot carry the load.

const DEMAND_UP := 0.9             ## 1/s
const DEMAND_DOWN := 0.12
const REVERSE_WAIT := 0.25         ## s at a stop with the brake before the reverse gear

class Motor:
	var torque: Array[Vector2]     ## rpm, N m
	var idle: float
	var cutoff: float
	var gears: Array[float]        ## 0 = reverse
	var names: Array[String]
	var first := 1
	var final: float
	var eff: float
	var radius: float              ## m: of the driven wheels
	var engine_brake: float        ## N m
	var reverse_max: float         ## m/s
	## For each gear [no demand, full demand]: the engine speed to go up and to go down. The speed after a change up is always
	## above the limit to go down again, with each demand.
	var up: Array[Vector2]
	var down: Array[Vector2]
	var margin: float              ## the next gear must pull this much more than the load
	var shift: float               ## s
	var bite: float
	var hold: float
	var hold_braking: float
	var clutch: float              ## rpm over idle that the clutch lets the engine turn at a start
	var rev: Vector2               ## rpm/s: the engine that follows a new gear, up and down
	var foot: Vector2              ## 1/s: the brakes come on, let go
	var wheelbase: float
	var lock: float                ## rad
	var turn_grip: float           ## the part of the grip for a turn at speed; with the whole grip it rolls over in a swerve
	var steer_s: float             ## s from the middle to the lock
	var steer_back: float          ## the way back is faster
	var kick := 0.0                ## rpm: it goes down early on a slope while the lower gear stays under this; 0 = never
	var mass := 0.0                ## kg: a heavy vehicle loses speed while the clutch is open; 0 = does not count

	func to_rpm() -> float:
		return final / radius * 60.0 / TAU

	func to_force() -> float:
		return final * eff / radius

	func torque_at(rpm: float) -> float:
		var a := torque[0]
		if rpm <= a.x:
			return a.y
		for b in torque:
			if rpm <= b.x:
				return a.y + (b.y - a.y) * (rpm - a.x) / (b.x - a.x)
			a = b
		return a.y * clampf((cutoff - rpm) / (cutoff - a.x), 0.0, 1.0)

	## The force (N) at the driven wheels with the full pedal in gear `g` at `v` m/s.
	func pull(g: int, v: float) -> float:
		return torque_at(maxf(idle, v * to_rpm() * gears[g])) * gears[g] * to_force()


var gear := 1
var rpm := 0.0
var pedal := 0.0
var demand := 0.0
var foot := 0.0
var steer := 0.0                   ## rad, + = left
## The result of `step`: the force (N, + = forward) and the brake (0..1).
var force := 0.0
var brake := 0.0

var _shift_t := 0.0
var _hold_t := 0.0
var _stop_t := 0.0
var _load := 0.0


func _init(e: Motor) -> void:
	gear = e.first


# the full pedal in gear `g` does not carry the load
func _weak(e: Motor, g: int, v: float) -> bool:
	return pedal > 0.5 and e.pull(g, v) < 0.98 * _load


# a heavy vehicle on a slope: after the change up it must not go back at once
func _keeps(e: Motor, g: int, v: float) -> bool:
	return e.mass == 0.0 or g <= e.first or (v - _load / e.mass * (e.shift + e.bite)) * e.to_rpm() * e.gears[g] > lerpf(e.down[g].x, e.down[g].y, demand)


## One step of the pedals, the engine and the gearbox. `back` brakes and is the pedal of the reverse gear at a stop, `only_brake`
## only brakes. `vf` = the forward speed (m/s), `load` = the force against the vehicle in N (drag, slope), `on` = the engine runs,
## `grounded` = the driven wheels touch the ground.
func step(e: Motor, throttle: float, back: float, only_brake: float, vf: float, load: float, on: bool, grounded: bool, dt: float) -> void:
	var v := absf(vf)
	var per_v := e.to_rpm()
	_stop_t = _stop_t + dt if back > 0.0 and throttle == 0.0 and only_brake == 0.0 and v < 0.5 else 0.0
	if gear != 0 and _stop_t > REVERSE_WAIT:
		gear = 0
	elif gear == 0 and throttle > 0.0 and vf > -1.0:
		gear = e.first
	var rev := gear == 0
	var stop := maxf(maxf(only_brake, throttle if rev else back), throttle if vf < -1.0 else 0.0)
	foot += clampf(stop - foot, -e.foot.y * dt, e.foot.x * dt)
	pedal += clampf((0.0 if stop > 0.0 else back if rev else throttle) - pedal, -9.0 * dt, 5.0 * dt)
	demand += clampf(pedal - demand, -DEMAND_DOWN * dt, DEMAND_UP * dt)
	_load += (load - _load) * minf(1.0, 2.0 * dt)
	brake = foot
	force = 0.0
	if not on:
		rpm = 0.0
		_shift_t = 0.0
		return
	_shift_t = maxf(0.0, _shift_t - dt)
	_hold_t = maxf(0.0, _hold_t - dt)
	if not rev and grounded and _hold_t == 0.0:
		var g := gear
		var turns := v * per_v * e.gears[g]
		if g < e.gears.size() - 1 and stop == 0.0 and (g < e.first or turns > lerpf(e.up[g].x, e.up[g].y, demand)) and e.pull(g + 1, v) > e.margin * _load and _keeps(e, g + 1, v):
			gear += 1
		elif g > e.first and (turns < lerpf(e.down[g].x, e.down[g].y, demand) or (e.kick > 0.0 and _weak(e, g, v) and v * per_v * e.gears[g - 1] < e.kick)):
			gear -= 1
		elif g > 1 and g == e.first and turns < e.idle + e.clutch and _weak(e, g, maxf(v, (e.idle + e.clutch) / per_v / e.gears[g])):
			gear -= 1
		if gear != g:
			_shift_t = e.shift
			_hold_t = e.hold_braking if stop > 0.0 else e.hold
	# the engine: at the speed of the wheels, or on the clutch at a start; its flywheel makes it follow a new gear
	var turns := maxf(v * per_v * e.gears[gear], e.idle + e.clutch * pedal if gear <= e.first else e.idle)
	rpm = e.idle if rpm == 0.0 else rpm + clampf(turns - rpm, -e.rev.y * dt, e.rev.x * dt)
	var bite := clampf((e.bite - _shift_t) / e.bite, 0.0, 1.0)
	force = e.torque_at(turns) * pedal * bite
	if rev:
		force *= -clampf((e.reverse_max - v) / 1.5, 0.0, 1.0)
	if v > 1.0:
		force -= signf(vf) * e.engine_brake * (1.0 - pedal) * bite
	force *= e.gears[gear] * e.to_force()


## The steering for the key `key` (−1..1). The lock falls with the speed to the angle that the grip `mu` can use: the front
## wheels do not slide over the road at speed. `slide` = the angle of the drift (rad, + = the vehicle moves to the left of its
## nose): the wheels can turn into it by this much more.
func turn(e: Motor, key: float, vf: float, slide: float, mu: float, dt: float) -> void:
	var v := maxf(1.0, absf(vf))
	var most := minf(e.lock, atan(e.wheelbase * e.turn_grip * mu * 9.81 / (v * v)))
	var rate := most / e.steer_s * dt
	if key * slide > 0.0:
		most = minf(e.lock, most + absf(slide))
	var by := rate * (e.steer_back if key * steer <= 0.0 and steer != 0.0 else 1.0)
	steer += clampf(key * most - steer, -by, by)
	# a vehicle that gets faster: its wheels must not stay at the angle of the slow turn
	steer -= signf(steer) * minf(maxf(0.0, absf(steer) - most), 4.0 * rate)
