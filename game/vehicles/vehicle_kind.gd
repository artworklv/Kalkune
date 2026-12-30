class_name VehicleKind
extends RefCounted
## The numbers in which the two kinds of vehicles differ: 0 = Moskvich-2140 SL, 1 = BTR-80. No number of one kind stands in the
## common code. All places are in the frame of the vehicle: forward −Z, up +Y, right +X, the origin on the ground midway
## between the first and the last axle.

## A firing port with the seat behind it.
class Port:
	var at: Vector3                    ## the middle of its ball
	var eye: Vector3                   ## before the plate: what the shooter sees through the glass
	var middle: float                  ## rad against the front of the hull, + = left: the middle of its angle, and half of it
	var half: float
	var pitch: Vector2                 ## how far the gun goes down and up

	## The way of a look (yaw against the hull, pitch) that the ball allows.
	func held(yaw: float, up: float) -> Vector2:
		return Vector2(clampf(yaw, middle - half, middle + half), clampf(up, pitch.x, pitch.y))

const G := 9.81
const NIBBLE := 0.03                   ## m of suspension length for 1 in a frame of the BTR
const HULL_FLOOR := 0.28               ## m: the hulls of the car start here: a bump of the road meets the wheels, not the sills
const BTR_MASS := 13600.0
## A zombie before a vehicle, as the server (`Contact` in cars.rs). Below FALL_MIN (m/s) it is only pushed, from RUN_MIN it is hurt.
const FALL_MIN := 2.0
const RUN_MIN := 4.2
const ROLL_MIN := 1.5                  ## m/s: from here the BTR rolls over all but a boss, forward and back
enum Fall { DOWN, FOLD, BONNET, SPIN, WHEEL, THROW }
## m/s that a body costs the car: from this speed so many
const BODY_LOSS: Array[Vector2] = [Vector2(16.0, 2.6), Vector2(9.0, 2.0), Vector2(RUN_MIN, 1.4), Vector2(FALL_MIN, 0.6)]

## The ports of the BTR-80, by seat: x, y, z of the ball and the angle of the gun from the front of the hull to the right, how far it
## goes down and up (degrees).
## Places: the model (`PORTS` of blender/build_btr.py). Angles: figure 5.31 of the Soviet manual. `PORTS` in cars.rs of the server is the
## same table. The ports in the right cheek and in the left door have no seat of the game behind them.
const PORTS: Dictionary[int, Array] = {
	1: [0.663, 1.591, -2.926, -10.0, 30.0, -15.0, 35.0],
	3: [1.169, 1.562, -1.195, 25.0, 60.0, -20.0, 30.0],
	4: [-1.169, 1.562, -1.195, -68.0, -28.0, -20.0, 30.0],
	5: [1.148, 1.590, -0.478, 55.0, 90.0, -20.0, 30.0],
	6: [-1.148, 1.590, -0.478, -95.0, -45.0, -20.0, 30.0],
	7: [1.215, 1.501, 0.031, 55.0, 85.0, -20.0, 30.0],
}
const PORT_BACK := 1.10                ## m: the seat of the shooter behind the ball
const PORT_HIPS := 1.0

var id: int
var hp: float
var half: Vector3                      ## the box, as the server
var box_y: float
var box_z: float
var wheels: Array[Vector2]             ## x, z
var connect_y: float
var rest: float
var radius: float
var flat_radius: float
var wheel_w: float
var stops_at_steps := false            ## a slow wheel does not climb a high curb. The BTR does: it must also get out of a deep pit
var mass: float
var com: Vector3
var inertia: Vector3
var anti_roll: float                   ## N for each m of the difference of the two suspension lengths of an axle
var lean_h := 0.0                      ## m: the turn tips a high hull with this arm (its wheels push almost without one)
var stiffness: float
var compression: float
var relaxation: float
var travel: float
var most_force: float
var steer_by: Array[float]             ## the part of the steering angle of each wheel
var drives: Array[float]               ## the part of the force of each wheel; [] = all with contact, locked differentials
var driven: Array[int]
var brakes: Array[float]               ## N
var handbrake: float
var hand: Array[bool]
var hand_side: float                   ## the part of the side grip that the wheels keep with the handbrake: the tail slides
var parked: float
var parks: Array[bool]
var flat_drag: float                   ## N: a flat tyre brakes its wheel, so the car pulls to its side
var flat_slip: float
var flat_side: float
var flat_pull: float                   ## rad of steering at 10 m/s and more
var cd_a: float
var roll_n := 0.0                      ## N, or `roll` = a part of the weight for each surface
var roll: Dictionary[String, float]
var roll_else := 0.0
var slip: float                        ## the grip of a tyre on dry asphalt
var wet: float
var grip: Dictionary[String, float]
var grip_else: float
var engine: Drive.Motor
var loops: Array[Array]                ## [sound, the engine speed of the recording]
var bands: Array[Vector2]              ## rpm: two neighbours mix only here
var sounds: Dictionary[String, String]
var sphere: float                      ## m: round the vehicle, for the bullets
# deep water: the cabin is `cabin_h` high with its middle at `cabin_y`. The closed car floats (`lift` × its weight), the water
# fills it, and then it sinks (`lift_full`). The lift never fits a level at which the water stops: a deep car fills to the end
var swims: bool
var cabin_y: float
var cabin_h: float
var lift: float
var lift_full: float
var nose: float                        ## the part of the lift in front: the engine pulls the nose down
var floats: Array[Vector2]
var drag: Vector2                      ## of the water: 1/m of the speed, 1/s for 1 m of water
var jet_force := 0.0
var jet_turn := 0.0
var jet_back := 0.0
var floor_y: float
var doors_of: Array[Array]             ## the doors of each seat
var hit_dv: float                      ## m/s in one step: a crash
var body_h: float                      ## m: so high a wheel climbs over a body that lies
var shove: float                       ## kJ: the engine pushes over what needs less (things.gd); it costs only the weight of the thing …
var shove_loss := INF                  ## m/s: … and no more than this
var armour: bool
var flames: float
var push: float                        ## the part of a blast that moves it
var lifts: float                       ## m/s: the wreck jumps
var wreck_turn: float
var hulls: Array[PackedVector3Array]
var plates: Array[PackedVector3Array]  ## more hulls for the players: the wheels of the BTR
var bumper := AABB()
var seats: Array[Vector3]
var seat_yaw: Array[float]
var eyes: Array[Vector3]
var leans: Dictionary[int, Vector3]
var ports: Dictionary[int, Port]       ## by seat
var exits: Array[Vector3]              ## [] = `exit_l`, `exit_r`
var exit_l: Vector3
var exit_r: Vector3
var lamp_at: Vector3
var engine_at: Vector3
var fuel_at: Vector3
var exhaust: Array[Vector3]
var turret_at: Vector3
var guns_at: Vector3
var muzzles: Array[Vector3]
var sight_at: Vector3
var eject_at: Vector3
var eject_way: Vector3
var meta: Dictionary


static func _car_engine() -> Drive.Motor:
	var e := Drive.Motor.new()
	e.torque = [Vector2(800, 70), Vector2(1500, 88), Vector2(2500, 100), Vector2(3600, 108), Vector2(4500, 104), Vector2(5200, 96), Vector2(5800, 91), Vector2(6200, 80)]
	e.idle = 800
	e.cutoff = 6300
	e.gears = [3.39, 3.49, 2.04, 1.33, 1.00]
	e.names = ["R", "1", "2", "3", "4"]
	e.final = 4.22
	e.eff = 0.88
	e.radius = 0.30
	e.engine_brake = 25
	e.reverse_max = 25 / 3.6
	e.up = [Vector2.ZERO, Vector2(2600, 5400), Vector2(2500, 5100), Vector2(2500, 4500)]
	e.down = [Vector2.ZERO, Vector2.ZERO, Vector2(1200, 2000), Vector2(1350, 2300), Vector2(1400, 2400)]
	e.margin = 1.15
	e.shift = 0.3
	e.bite = 0.15
	e.hold = 1.0
	e.hold_braking = 0.45
	e.clutch = 1700
	e.rev = Vector2(8000, 6500)
	e.foot = Vector2(7, 12)
	e.wheelbase = 2.4
	e.lock = 0.52
	e.turn_grip = 0.55
	e.steer_s = 0.4
	e.steer_back = 1.6
	return e


## The diesel V8 KamAZ-7403, its 5 gears, and the low range of the transfer case as a crawler gear.
static func _btr_engine() -> Drive.Motor:
	var e := Drive.Motor.new()
	e.torque = [Vector2(600, 480), Vector2(1000, 660), Vector2(1500, 785), Vector2(1900, 780), Vector2(2300, 740), Vector2(2600, 700)]
	e.idle = 650
	e.cutoff = 2720
	e.gears = [7.38, 14.1, 7.82, 4.03, 2.50, 1.53, 1.00]
	e.names = ["R", "L", "1", "2", "3", "4", "5"]
	e.first = 2
	e.final = 6.86
	e.eff = 0.85
	e.radius = 0.56
	e.engine_brake = 190
	e.reverse_max = 11 / 3.6
	e.up = [Vector2.ZERO, Vector2.ZERO, Vector2(1900, 2450), Vector2(1750, 2450), Vector2(1700, 2450), Vector2(1700, 2450)]
	e.down = [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2(850, 1150), Vector2(950, 1350), Vector2(950, 1400), Vector2(1000, 1450)]
	e.kick = 2350
	e.margin = 1.03
	e.shift = 0.45
	e.bite = 0.25
	e.hold = 1.1
	e.hold_braking = 0.5
	e.clutch = 1000
	e.mass = BTR_MASS
	e.rev = Vector2(2600, 1700)
	e.foot = Vector2(3.2, 6)          # the air brakes come on and let go with a delay
	e.wheelbase = 3.7                 # from the first axle to the middle of the two rear ones: these do not steer
	e.lock = 0.38
	e.turn_grip = 0.42
	e.steer_s = 0.65
	e.steer_back = 1.5
	return e


## The Moskvich. `places` = the empties of car.glb, `shell` = the points of its bullet shell.
static func car(places: Dictionary[String, Vector3], shell: PackedVector3Array) -> VehicleKind:
	var k := VehicleKind.new()
	k.id = 0
	k.hp = 600
	k.half = Vector3(0.80, 0.78, 2.10)
	k.box_y = 0.78
	k.wheels = [Vector2(-0.6235, -1.20), Vector2(0.6235, -1.20), Vector2(-0.6185, 1.20), Vector2(0.6185, 1.20)]
	k.connect_y = 0.41
	k.rest = 0.22
	k.radius = 0.30
	k.flat_radius = 0.24
	k.wheel_w = 0.17
	k.stops_at_steps = true
	k.mass = 1100
	# lower than the real 0.50 m, and with anti-roll bars: else a camber change of a road at speed rolls the car over
	k.com = Vector3(0, 0.32, -0.15)
	k.inertia = Vector3(1797, 1810, 426)
	k.anti_roll = 26000
	# the force cap (about 4 × the static load of a wheel) and the damping keep a bump at speed from launching the car
	k.stiffness = 22
	k.compression = 3.0
	k.relaxation = 4.5
	k.travel = 0.18
	k.most_force = 12000
	k.steer_by = [1, 1, 0, 0]
	k.drives = [0, 0, 0.5, 0.5]
	k.driven = [2, 3]
	k.brakes = [3700, 3700, 1900, 1900]
	k.handbrake = 3000
	k.hand = [false, false, true, true]
	k.hand_side = 0.06
	k.parked = 2500
	k.parks = [false, false, true, true]
	k.flat_drag = 1200
	k.flat_slip = 0.35
	k.flat_side = 0.5
	k.flat_pull = 0.0011
	k.cd_a = 0.5 * 1.2 * 0.55 * 1.95
	k.roll_n = 162
	k.slip = 1.2
	k.wet = 0.8
	k.grip = {"asphalt": 1.0, "tile": 0.9, "plaster": 0.9, "brick": 0.9, "metal": 0.7, "wood": 0.7, "soft": 0.6, "grass": 0.55}
	k.grip_else = 0.9
	k.engine = _car_engine()
	k.loops = [["car_idle", 800.0], ["car_low", 2400.0], ["car_rev", 4800.0]]
	k.bands = [Vector2(1000, 1600), Vector2(2700, 3300)]
	k.sounds = {"start": "car_start", "open": "car_door_open", "close": "car_door_close", "horn": "car_horn", "skid": "car_skid", "crash": "car_crash"}
	k.sphere = 2.4
	k.cabin_y = 0.82
	k.cabin_h = 1.10
	k.lift = 2.2
	k.lift_full = 0.5
	k.nose = 0.88
	k.floats = [Vector2(-0.6, -1.5), Vector2(0.6, -1.5), Vector2(-0.6, 1.5), Vector2(0.6, 1.5)]
	k.drag = Vector2(0.68, 1.5)
	k.floor_y = 0.24
	k.doors_of = [["door_FL"], ["door_FR"], ["door_RL"], ["door_RL"], ["door_RR"]]
	k.hit_dv = 3.0
	k.body_h = 0.15
	k.shove = 5                           # each light fence, a sign, a bin; no brick, no concrete, no lamp post
	k.flames = 1
	k.push = 1
	k.lifts = 6
	k.wreck_turn = 600
	k.seat_yaw = [0, 0, 0, 0, 0]
	for s in 5:
		k.seats.append(places["seat_%d" % s])
		k.eyes.append(places["eye_%d" % s])
	for s: int in [1, 2, 4]:
		k.leans[s] = places["lean_%d" % s]
	k.exit_l = places.exit_L
	k.exit_r = places.exit_R
	k.lamp_at = places.light_front
	k.engine_at = places.engine
	k.fuel_at = places.fuel
	k.exhaust = [places.exhaust]
	# three hulls of the shell above the wheels: nose, cabin, tail
	k.hulls = [PackedVector3Array(), PackedVector3Array(), PackedVector3Array()]
	var seen: Dictionary[Vector3i, bool] = {}
	for p in shell:
		var cell := Vector3i((p * 25.0).round())
		if p.y < HULL_FLOOR or seen.has(cell):
			continue
		seen[cell] = true
		k.hulls[0 if p.z < -0.9 else 1 if p.z <= 1.4 else 2].append(p)
	return k


## The BTR-80 from btr_meta.json (blender/build_btr.py). Wheels: FL FR 2L 2R 3L 3R RL RR; seats: 0 driver, 1 commander, 2 gunner,
## 3..7 troops.
static func btr(m: Dictionary) -> VehicleKind:
	var k := VehicleKind.new()
	var r: float = m.wheel.radius
	var ride := 8 * NIBBLE               # m: standing (the nibble 8)
	k.id = 1
	k.hp = 1500
	k.meta = m
	var box := AABB()
	for h: Array in m.hulls:
		var points := PackedVector3Array()
		for p: Array in h:
			points.append(vec(p))
			box = AABB(points[0], Vector3.ZERO) if k.hulls.is_empty() and points.size() == 1 else box.expand(points[-1])
		k.hulls.append(points)
	k.half = box.size / 2.0
	k.box_y = box.get_center().y
	k.box_z = box.get_center().z
	# the players also stand against the wheels: a plate over the 4 wheels of each side
	for side in 2:
		var x: float = m.wheel.positions[side][0]
		var near: float = m.wheel.positions[side][2] - 0.8 * r
		var far: float = m.wheel.positions[6 + side][2] + 0.8 * r
		var plate := PackedVector3Array()
		for i in 8:
			plate.append(Vector3(x + (0.5 if i & 1 else -0.5) * m.wheel.width, 2.0 * r if i & 2 else 0.12, far if i & 4 else near))
		k.plates.append(plate)
	for p: Array in m.wheel.positions:
		k.wheels.append(Vector2(p[0], p[2]))
	k.connect_y = r + ride
	k.rest = 0.42
	k.radius = r
	k.flat_radius = r - 0.07
	k.wheel_w = m.wheel.width
	k.mass = BTR_MASS
	k.com = Vector3(0, 0.80, 0)
	k.inertia = Vector3(68000, 75000, 14500)
	k.stiffness = 0.935 * G / (8.0 * (k.rest - ride))
	k.compression = 0.95
	k.relaxation = 1.35
	k.travel = 0.40
	k.most_force = 68000
	k.anti_roll = 30000
	k.lean_h = 0.55
	k.steer_by = [1, 1, 0.62, 0.62, 0, 0, 0, 0]
	k.driven = [0, 1, 2, 3, 4, 5, 6, 7]
	k.hand = [false, false, false, false, true, true, true, true]
	k.hand_side = 0.45
	for i in 8:
		k.brakes.append(9600.0)
		k.parks.append(true)
	k.handbrake = 9000
	k.parked = 13000
	k.flat_drag = 1100
	k.flat_slip = 0.8
	k.flat_side = 0.85
	k.flat_pull = 0.0004
	k.cd_a = 3.3
	k.slip = 1.1
	k.wet = 0.88
	# big lugged tyres with the air let down: more grip on the ground than a car; 80 km/h on the road, about 60 off it
	k.grip = {"asphalt": 1.0, "tile": 0.9, "plaster": 0.9, "brick": 0.9, "metal": 0.75, "wood": 0.75, "soft": 0.8, "grass": 0.86}
	k.grip_else = 0.85
	k.roll = {"asphalt": 0.022, "tile": 0.022, "plaster": 0.022, "brick": 0.022, "metal": 0.022, "wood": 0.03, "soft": 0.055, "grass": 0.051}
	k.roll_else = 0.045
	k.engine = _btr_engine()
	k.loops = [["btr_idle", 680.0], ["btr_low", 1260.0], ["btr_high", 1680.0]]
	k.bands = [Vector2(850, 1050), Vector2(1400, 1600)]
	k.sounds = {"start": "btr_start", "stop": "btr_stop", "open": "hatch_open", "close": "hatch_close", "horn": "car_horn", "skid": "car_skid", "crash": "car_crash"}
	k.sphere = 4.6
	k.swims = true
	k.cabin_y = 1.25
	k.cabin_h = 1.55
	k.lift = 1.62
	k.lift_full = 1.62
	k.nose = 1
	for x: float in [-1.05, 1.05]:
		for z: float in [-2.9, 0.0, 2.9]:
			k.floats.append(Vector2(x, z))
	k.drag = Vector2(0.13, 0.03)
	k.jet_force = BTR_MASS * 0.89
	k.jet_turn = 0.42
	k.jet_back = 0.6
	k.floor_y = 0.56
	k.doors_of = [["hatch_driver"], ["hatch_commander"]]
	for s in range(2, 8):
		var side := "L" if m.seats[s][0] < 0 else "R"
		k.doors_of.append(["door_%s_up" % side, "door_%s_down" % side])
	k.hit_dv = 0.18                       # a car that it rams hardly slows it
	k.shove = INF
	k.body_h = 0.1
	k.shove_loss = 0.1
	k.armour = true
	k.flames = 2
	k.push = 0.1
	k.lifts = 1.2
	k.wreck_turn = 5000
	# what a car meets: an upright box, only for cars. On the sloped nose it would ride up onto the roof
	k.bumper = AABB(Vector3(-1.36, 0.22, box.position.z + 0.25), Vector3(2.72, 1.08, box.size.z - 0.4))
	for s in 8:
		k.seats.append(vec(m.seats[s]))
		k.seat_yaw.append(atan2(-m.looks[s][0], -m.looks[s][2]))
		# the two at the front lean to their windows: they see more of the road
		k.eyes.append(vec(m.eyes[s]) - Vector3(0, 0, 0.2 if s < 2 else 0.0))
		k.exits.append(vec(m.exits[s]))
	for s in PORTS:
		var row := PORTS[s]
		var port := Port.new()
		port.at = Vector3(row[0], row[1], row[2])
		port.eye = port.at + (Vector3(0, 0.105, -0.058) if s == 1 else Vector3(0.096 * signf(row[0]), 0.073, 0))      # along the normal of the plate
		port.middle = -deg_to_rad((row[3] + row[4]) / 2.0)
		port.half = deg_to_rad((row[4] - row[3]) / 2.0)
		port.pitch = Vector2(deg_to_rad(row[5]), deg_to_rad(row[6]))
		k.ports[s] = port
	# the smoke and the fire come out of the engine deck
	k.engine_at = Vector3(m.points.engine[0], 1.95, m.points.engine[2])
	k.fuel_at = vec(m.points.fuel)
	for p: Array in m.points.exhaust:
		k.exhaust.append(vec(p))
	k.lamp_at = Vector3(0, 1.3, box.position.z - 7.0)
	k.turret_at = vec(m.turret.origin)
	k.guns_at = vec(m.guns.origin)
	k.muzzles = [vec(m.guns.muzzle_kpvt), vec(m.guns.muzzle_pkt)]
	k.sight_at = vec(m.guns.sight)
	k.eject_at = vec(m.guns.eject)
	k.eject_way = vec(m.guns.ejectDir)
	return k




static func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## m/s that it loses when it knocks down a zombie at `speed`; `heavy`: 1, of a fat one or a boss more.
func body_loss(speed: float, heavy: float) -> float:
	if armour:
		return 0.0
	for row in BODY_LOSS:
		if speed > row.x:
			return row.y * heavy
	return 0.0


## The damage of the zombie that it hits at `speed`.
func crush(speed: float, boss: bool, under_wheel: bool) -> float:
	var plain := clampf((speed - RUN_MIN) * 13.5, 0.0, 225.0)
	if boss:
		return plain
	if armour:
		return maxf(plain, 350.0) if speed >= ROLL_MIN else 0.0
	return maxf(plain, 120.0) if under_wheel and speed >= 6.0 else plain


## What the body does; `side`: its place on the bumper, −1 left to 1 right.
static func fall_of(speed: float, side: float, under_wheel: bool) -> Fall:
	if under_wheel:
		return Fall.WHEEL
	if speed <= RUN_MIN:
		return Fall.DOWN
	if absf(side) > 0.6:
		return Fall.SPIN
	return Fall.THROW if speed > 16.0 else Fall.BONNET if speed > 9.0 else Fall.FOLD


## The velocity of a body that a vehicle with the velocity `way` hit.
static func launch(fall: Fall, way: Vector3, side: float) -> Vector3:
	match fall:
		Fall.BONNET:
			return way * 0.45 + Vector3(0, 2.5, 0)
		Fall.SPIN:
			return way * 0.4 + way.normalized().cross(Vector3.UP) * signf(side) * 3.0 + Vector3(0, 1, 0)
		Fall.WHEEL:
			return way * 0.15
		Fall.THROW:
			return way * 0.55 + Vector3(0, 3.2, 0)
	return way * 0.55 + Vector3(0, 0.3, 0)


## The box round the vehicle.
func box() -> AABB:
	return AABB(Vector3(-half.x, box_y - half.y, box_z - half.z), 2.0 * half)
