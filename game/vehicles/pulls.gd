class_name CarPulls
extends Node
## A zombie pulls a player out of a car that stands (pulls.rs of the server, which decides about each step). Every page has the same
## scene: `players/pulls.json` (blender/build_pulls.py) has the ways of the two bodies, and the clock of the server says how far
## they are. The page of the victim says where he will lie, has his eye there, and sends the press of the use key.

enum St { WARN, DRAG, PIN, THROW, RISE, END }

const FILE := "res://players/pulls.json"
const WARN_S := 2.0
const PRESS_S := 1.2                     ## … both hands at the pane until then, then the door
const LATCH_S := 1.65
const EARLY_S := 0.5                     ## the server takes a press so long before he lies
const AGAIN_S := 0.4                     ## one more press goes out when the server did not answer the first one
const SEAT_S := 0.3                      ## the scene begins at the seat of the driver; the other seats come to it in this time
const EYE_S := 0.2
const LOOK_YAW := 0.96                   ## rad: how far he looks round
const LOOK_PITCH := 0.6
const RISE_AT := 0.8                     ## s of THROW: the kick is over, he gets up
const SAFE_S := 2.5                      ## s after the kick: the dead keep off
const SPOTS: Array[Vector2] = [Vector2(1.75, 0.0), Vector2(1.75, 0.35), Vector2(1.75, -0.35), Vector2(2.05, 0.0), Vector2(1.5, 0.0)]      ## from the middle of the car, along it

class Pull:
	var i: int
	var c: int
	var s: int
	var id: int
	var z: int
	var st := St.WARN
	var at := 0.0                        ## the time of the server when this step began
	var p := Vector3.INF
	var yaw := 0.0                       ## the way out of the car
	var seat := Transform3D.IDENTITY     ## the pelvis in the seat when he is grabbed
	var beat := -1                       ## the last blow on the pane that was heard
	var latch := false
	var fell := false
	var sent := -INF

var list: Dictionary[int, Pull] = {}
var own: Pull                            ## the own player is out of his seat because of this one
var safe := -INF                         ## the clock until which the dead keep off the own player

static var _data: Dictionary

var _vehicles: Node
var _player: Player
var _off := Vector2.ZERO                 ## the look against the face of the zombie
var _eye_from := Transform3D.IDENTITY
var _eye_t := 0.0
var _body: Actor
var _look := -1


static func data() -> Dictionary:
	if _data.is_empty():
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


func _init(module: Node) -> void:
	_vehicles = module
	_player = module.world.player
	name = "pulls"
	process_priority = -4


func _net() -> Node:
	return _vehicles.world.module(&"net")


func _now() -> float:
	var net := _net()
	var t: float = net.server_time() if net and net.has_method("server_time") else INF
	return t if is_finite(t) else 0.0


## s since the step of `p` began.
func age(p: Pull) -> float:
	return maxf(0.0, _now() - p.at)


# ---------------------------------------------------------------- the server

func take_all(rows: Array) -> void:
	clear()
	for row: Dictionary in rows:
		take(row)


func take(ev: Dictionary) -> void:
	var p: Pull = list.get(int(ev.i))
	if int(ev.st) == St.END:
		if p:
			_over(p, str(ev.get("why", "")))
		return
	if p == null:
		p = Pull.new()
		p.i = int(ev.i)
		p.c = int(ev.c)
		p.s = int(ev.s)
		p.id = int(ev.id)
		p.z = int(ev.z)
		list[p.i] = p
	p.st = int(ev.st)
	p.at = float(ev.at)
	if ev.get("p") is Array:
		p.p = VehicleKind.vec(ev.p)
		p.yaw = float(ev.get("yaw", 0.0))
	var mine: bool = p.id == _vehicles.me
	match p.st:
		St.WARN:
			if mine:
				_answer(p)
		St.DRAG:
			var v: Vehicle = _vehicles.list[p.c]
			p.seat = v.seat_pose(p.s, false)
			v.open_door(p.s, 2.6)
			if mine:
				_grabbed(p)
		St.THROW, St.RISE:
			if mine:
				safe = _vehicles.clock() + SAFE_S
	if mine and own == null and p.st > St.DRAG:            # this page joined again meanwhile
		_grabbed(p)


## Where he will lie: a free flat place beside his door. Nothing free: nobody pulls him.
func _answer(p: Pull) -> void:
	var v: Vehicle = _vehicles.list[p.c]
	var side := -1.0 if p.s in [0, 2, 3] else 1.0
	var out := v.basis.x * side
	out = Vector3(out.x, 0, out.z).normalized()
	for spot in SPOTS:
		var at := v.transform * Vector3(spot.x * side, 0.1, v.kind.seats[p.s].z + spot.y)
		var hit: Dictionary = _vehicles.world.ray(at + Vector3(0, 0.6, 0), at - Vector3(0, 0.6, 0), Site.LAYER_WORLD)
		if hit and hit.normal.y > 0.9 and _vehicles.water_depth(hit.position) < 0.1 and _vehicles.free_for_body(hit.position + Vector3(0, 0.05, 0)) and _room(hit.position, out):
			_tell({"t": "pullready", "i": p.i, "p": ZombieBrain.rounded(hit.position), "yaw": snappedf(atan2(-out.x, -out.z), 0.001)})
			return
	_tell({"t": "pullready", "i": p.i, "yaw": 0.0})


## A Brute is about to throw the car `c` away with the own player in it: a free place beside its way, for the server.
func land_beside(c: int, away: Vector3) -> void:
	var v: Vehicle = _vehicles.list[c]
	var from := v.transform * Vector3(0, 1.0, 0)
	for far: float in [4.2, 3.2]:
		for turn: float in [1.57, -1.57, 1.2, -1.2, 2.1, -2.1, PI]:
			var way := away.rotated(Vector3.UP, turn)
			var at := from + way * far
			var down: Dictionary = _vehicles.world.ray(at + Vector3(0, 0.8, 0), at - Vector3(0, 2.5, 0), Site.LAYER_WORLD)
			if down and down.normal.y > 0.8 and _vehicles.water_depth(down.position) < 0.3 and _vehicles.free_for_player(down.position + Vector3(0, 0.05, 0)) \
					and not _vehicles.world.ray(from, at + way * 0.5, Site.LAYER_WORLD | Site.LAYER_DOORS):
				_tell({"t": "heaveout", "c": c, "p": ZombieBrain.rounded(down.position)})
				return


## No wall where his head and the zombie come to be.
func _room(at: Vector3, out: Vector3) -> bool:
	var from := at + Vector3(0, 0.35, 0)
	for way: Vector3 in [out * 0.9, out * 0.3 + Vector3.UP.cross(out) * 1.0]:
		if _vehicles.world.ray(from, from + way, Site.LAYER_WORLD):
			return false
	return true


func _over(p: Pull, why: String) -> void:
	list.erase(p.i)
	if p != own:
		return
	own = null
	var at: Vector3 = root(p, "GroundRise", INF).at
	_player.seat = null
	_player.set_solid(true)
	if _body:
		_body.visible = false
	if why == "free":
		_player.place(at, _player.yaw)
		_player.reset_physics_interpolation()
		_player.stand_up()


func clear() -> void:
	for p: Pull in list.values():
		_over(p, "")
	list.clear()


func _tell(ev: Dictionary) -> void:
	var net := _net()
	if net:
		net.send(ev)


# ---------------------------------------------------------------- the scene

static func _row(rows: Array, t: float) -> Array:
	var f := clampf(t * float(_data.fps), 0.0, rows.size() - 1)
	var i := mini(int(f), rows.size() - 1)
	var a: Array = rows[i]
	var b: Array = rows[mini(i + 1, rows.size() - 1)]
	return [lerpf(a[0], b[0], f - i), lerpf(a[1], b[1], f - i), lerpf(a[2], b[2], f - i)]


## A place of the scene (x = away from the car, y = along it, z = up) in the world.
static func place(p: Pull, x: float, y: float, z: float) -> Vector3:
	var out := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	return p.p + out * x + Vector3.UP.cross(out) * y + Vector3(0, z, 0)


## The root of the body in `clip` at `t` s: {at, yaw}.
static func root(p: Pull, clip: String, t: float) -> Dictionary:
	var r := _row(data().ways[clip], t)
	var a := deg_to_rad(r[2])
	var out := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
	var way := out * sin(a) - Vector3.UP.cross(out) * cos(a)
	return {"at": place(p, r[0], r[1], 0.0), "yaw": atan2(-way.x, -way.z)}


static func _clip_of(st: int, t: float) -> Array:
	match st:
		St.DRAG:
			return ["SeatDragged", t]
		St.PIN:
			return ["GroundGuard", fmod(t, 1.6)]
		St.THROW:
			return ["KickFree", t] if t < RISE_AT else ["GroundRise", t - RISE_AT]
	return ["GroundRise", t]


## The body of the victim now: {clip, t, at, yaw}, {} = he sits.
func victim_pose(p: Pull) -> Dictionary:
	if p.st == St.WARN or not p.p.is_finite():
		return {}
	var t := age(p)
	var clip := _clip_of(p.st, t)
	var out := root(p, clip[0], clip[1])
	out.clip = clip[0]
	out.t = clip[1]
	if p.st == St.DRAG and t < SEAT_S:
		var k := smoothstep(0.0, 1.0, t / SEAT_S)
		var from := p.seat.origin - Vector3(0, 0.547, 0)
		out.at = from.lerp(out.at, k)
		out.yaw = lerp_angle(p.seat.basis.get_euler().y, out.yaw, k)
	return out


## The pose of player `id`, whom a zombie has.
func pose_of(id: int) -> Dictionary:
	for i in list:
		if list[i].id == id:
			return victim_pose(list[i])
	return {}


## The pull in which zombie `id` is, or null.
func of_zombie(id: int) -> Pull:
	for i in list:
		if list[i].z == id:
			return list[i]
	return null


## The zombie of `p` now: {clip, t}, and {at, yaw} from the grip until it is thrown off. {} = it goes its own way.
func zombie_pose(p: Pull) -> Dictionary:
	var t := age(p)
	var clip := ""
	match p.st:
		St.WARN:
			return {"clip": "CarPress", "t": fmod(t, 1.2)} if t < PRESS_S else {"clip": "CarOpen", "t": minf(t - PRESS_S, 0.8)}
		St.DRAG:
			clip = "CarDrag"
		St.PIN:
			clip = "GroundPin"
			t = fmod(t, 1.6)
		_:
			if t > 0.8:
				return {}
			clip = "KnockedBack"
	if not p.p.is_finite():
		return {}
	var out := root(p, clip, t)
	out.clip = clip
	out.t = t
	return out


## Where it stands at the door: {at, yaw}.
func door_spot(p: Pull) -> Dictionary:
	var v: Vehicle = _vehicles.list[p.c]
	var side := -1.0 if p.s in [0, 2, 3] else 1.0
	return {"at": v.transform * Vector3((v.kind.half.x + CarRing.OFF) * side, 0.0, v.kind.seats[p.s].z), "yaw": _vehicles.yaw_of(v) + side * PI / 2.0}


## The dead do not hit the own player now.
func keeps_off() -> bool:
	return own != null or _vehicles.clock() < safe


## The warning at the car `c`: {s, part (0..1 of its time)}, {} = none.
func warning(c: int) -> Dictionary:
	for i in list:
		if list[i].c == c and list[i].st == St.WARN:
			return {"s": list[i].s, "part": minf(1.0, age(list[i]) / WARN_S)}
	return {}


# ---------------------------------------------------------------- the own player

func _grabbed(p: Pull) -> void:
	own = p
	_eye_from = _player.camera.global_transform
	_eye_t = 0.0
	_off = Vector2.ZERO
	p.fell = p.st != St.DRAG
	_vehicles.seats.let_go()
	_player.seat = self
	_player.leave_stance()
	_player.set_solid(false)
	_player.velocity = Vector3.ZERO


## The mouse; `Player.look` calls it.
func look(d_yaw: float, d_pitch: float) -> void:
	_off = Vector2(clampf(_off.x + d_yaw, -LOOK_YAW, LOOK_YAW), clampf(_off.y + d_pitch, -LOOK_PITCH, LOOK_PITCH))


## Before all others: while he lies the use key does nothing else.
func _input(event: InputEvent) -> void:
	if own == null or not _player.active or event.is_echo() or not event.is_action_pressed("use"):
		return
	get_viewport().set_input_as_handled()
	press()


## The use key: he throws it off.
func press() -> void:
	var clock: float = _vehicles.clock()
	if own and (own.st == St.PIN or own.st == St.DRAG and age(own) > 1.2 - EARLY_S) and clock - own.sent > AGAIN_S:
		own.sent = clock
		_tell({"t": "pullfree", "i": own.i})


# ---------------------------------------------------------------- the frame

## For the checks in a browser: [the step (−1 = no pull), the zombie].
func probe() -> Array:
	for i in list:
		return [list[i].st, list[i].z]
	return [-1, 0]


func _process(dt: float) -> void:
	for i in list:
		_hear(list[i])
	var hud: Node = _vehicles.world.module(&"hud")
	if hud and hud.has_method("pulled"):
		hud.pulled(_shown())
	if own:
		_be_dragged(dt)


## What the HUD shows: {} or {warn (0..1), own (the own door), drives} or {key: true}.
func _shown() -> Dictionary:
	if own:
		return {"key": true} if own.st == St.PIN or own.st == St.DRAG and age(own) > 1.2 - EARLY_S else {}
	var seats: VehicleSeats = _vehicles.seats
	if seats.v == null:
		return {}
	var w := warning(seats.v.c)
	return {"warn": w.part, "s": w.s, "own": w.s == seats.s, "drives": seats.s == 0} if w else {}


## The blows, the rocking car, the latch, the fall.
func _hear(p: Pull) -> void:
	var t := age(p)
	var v: Vehicle = _vehicles.list[p.c]
	var at := v.eye(p.s, false) + v.basis.x * (0.45 if p.s in [1, 4] else -0.45)
	if p.st == St.WARN:
		var beat := 0 if t < 0.4 else 1 if t < 0.53 else 2 if t < 0.87 else 3
		if beat > p.beat:
			if p.beat >= 0 or beat == 1:
				_vehicles.sound("hit_glass" if beat < 3 else "heavy_hit_metal", at, 0.8)
				v.knock(-1.0 if p.s in [1, 4] else 1.0)
			p.beat = beat
		if t > LATCH_S and not p.latch:
			p.latch = true
			v.open_door(p.s, 1.0)
	elif p.st == St.DRAG and t > 1.07 and not p.fell:
		p.fell = true
		_vehicles.sound("body_fall", p.p)
		var fx: Node = _vehicles.world.module(&"fx")
		if fx and fx.has_method("particles"):
			fx.particles({"n": 4, "p": p.p, "jitter": 0.4, "dir": Vector3.UP, "cone": 1.2, "speed": [0.4, 1.2], "tile": VehicleEffects.SMOKE_BOOK, "color": 0x8a7a64, "alpha": 0.3, "size": [0.2, 0.7], "life": 0.9, "drag": 2.5})


func _be_dragged(dt: float) -> void:
	var pose := victim_pose(own)
	if pose.is_empty():
		return
	_eye_t += dt
	_player.position = pose.at
	_player.velocity = Vector3.ZERO
	_player.on_floor = true
	_player.reset_physics_interpolation()
	var net := _net()
	var which: int = net.look if net else 0
	var body: String = "f" if _body and _body.body.key == "f" else "m"
	var e := _row(data().eyes[body][pose.clip], pose.t)
	var rest := root(own, pose.clip, pose.t)
	var eye: Vector3 = place(own, e[0], e[1], maxf(0.24, e[2])) + (pose.at - rest.at)
	var them := zombie_pose(own)
	var to := own.p + Vector3(-sin(own.yaw), 0, -cos(own.yaw)) * -2.0 + Vector3(0, 1.0, 0)      # he looks back at the car when it is off him
	if them.has("at"):
		var f := _row(data().faces[them.clip], them.t)
		to = place(own, f[0], f[1], f[2])
	var way := (to - eye).normalized()
	var turn := Vector2(atan2(-way.x, -way.z), asin(clampf(way.y, -1.0, 1.0)))
	_player.yaw = lerp_angle(_player.yaw, turn.x + _off.x, 1.0 - exp(-12.0 * dt))
	_player.pitch = lerpf(_player.pitch, clampf(turn.y + _off.y, -1.45, 1.45), 1.0 - exp(-12.0 * dt))
	var view := Transform3D(Basis.from_euler(Vector3(_player.pitch, _player.yaw, 0)), eye)
	var k := smoothstep(0.0, 1.0, _eye_t / EYE_S)
	_player.camera.global_transform = _eye_from.interpolate_with(view, k) if k < 1.0 else view
	_show_body(dt, which)


## His own arms and legs: the whole body without its head, because the eye is in it.
func _show_body(dt: float, which: int) -> void:
	var players: Node = _vehicles.world.module(&"players")
	if players == null or players.bodies == null:
		return
	if _look != which:
		if _body:
			_body.queue_free()
		_body = players.body(which)
		players.add_child(_body)
		_look = which
	var st := Actor.State.new()
	st.pull = victim_pose(own)
	st.position = st.pull.at
	st.headless = true
	var eye := Actor.View.new()
	eye.eye = _player.camera.global_position
	eye.planes = _player.camera.get_frustum()
	_body.update(dt, st, eye)
