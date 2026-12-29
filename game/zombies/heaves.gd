class_name BruteHeaves
extends RefCounted
## The Brute at a vehicle (#233): he hits a car away, turns it over, heaves the BTR over, or breaks its gun. The server decides (event `heave`);
## this gives the place and the clip of the Brute and the pose of the vehicle in his hands, from the clock of the server. The clips, his places
## and the turn of the vehicle come from brute_clips.json (blender/build_heave.py of kalkune-16): his hands stay on the sill only when both use it.

enum Do { SWING, LIFT, GUN }
enum Step { RUNS, OFF, HIT }

const FILE := "res://zombies/brute_clips.json"
const COMES := 0.3                ## s: from where he stood to his start
const LATE := 0.25                ## s: an older sound is not heard
const LEVEL := deg_to_rad(12.0)   ## a barrel that looks up higher is out of his reach
const AHEAD := deg_to_rad(15.0)   ## the barrel looks over the nose: so far to his side …
const AHEAD_OFF := deg_to_rad(8.0)      ## … and so far to the other one
const SIDE := deg_to_rad(62.0)    ## it looks to his side: from here …
const ABEAM := deg_to_rad(118.0)  ## … up to here: farther round he would stand in the hull
const THUD := 1.2                 ## rad/s: a vehicle that turned faster and stops lies on the ground
const LANDS := 3.0                ## s after the blow in which this can be

## One Brute at one vehicle.
class Heave:
	extends RefCounted
	var z: int
	var c: int
	var does: Do
	var side: int                 ## of the vehicle where he stands: −1 left, 1 right
	var clip: String
	var at: float                 ## s of the server
	var hit := false
	var begun := false            ## a frame has shown it
	var from := Transform3D.IDENTITY      ## where he stood, against his start
	var hull := Transform3D.IDENTITY      ## the vehicle on its wheels: before the hands, in each frame …
	var held := false             ## … and then as it was
	var gun := 0.0                ## the barrel at the start
	var heard := -1.0
	var up := Vector3.UP          ## of the vehicle in the last frame, for its landing
	var fast := 0.0
	var t_up := 0.0

static var _data: Dictionary

var list: Dictionary[int, Heave] = {}
var _world: World
var _now: Callable


static func data() -> Dictionary:
	if _data.is_empty():
		_data = (load(FILE) as JSON).data
	return _data


func _init(world: World, now: Callable) -> void:
	_world = world
	_now = now


# ---------------------------------------------------------------- the messages

func take_all(rows: Array) -> void:
	list.clear()
	for r: Dictionary in rows:
		take(r)


func take(ev: Dictionary) -> void:
	var id := int(ev.z)
	match int(ev.st):
		Step.OFF:
			list.erase(id)
		Step.HIT when list.has(id):
			list[id].hit = true
		_:
			var h := Heave.new()
			h.z = id
			h.c = int(ev.c)
			h.does = int(ev.do) as Do
			h.side = -1 if float(ev.side) < 0.0 else 1
			h.at = float(ev.at)
			h.hit = int(ev.st) == Step.HIT
			var v := _vehicle(h.c)
			if v:
				h.clip = clip_of(v.kind.armour, h.does, int(ev.get("f", 0)))
				list[id] = h


func has(id: int) -> bool:
	if not list.has(id) or not is_finite(_now.call()):      # after `welcome` the clock of the server comes with the first snapshot
		return false
	if _t(list[id]) < float(data()[list[id].clip].s):
		return true
	list.erase(id)
	return false


static func clip_of(armour: bool, does: Do, f := 0) -> String:
	match does:
		Do.SWING:
			return "BruteSwing"
		Do.LIFT:
			return "BruteHeave" if armour else "BruteLift"
	return "BruteGunUp" if f == 1 else "BruteGun"


# ---------------------------------------------------------------- what he can do

## What a Brute on that side of the vehicle does: {do, side, f}.
static func choose(v: Vehicle, side: int) -> Dictionary:
	if not v.kind.armour:
		return {"do": Do.SWING if randf() < 0.75 else Do.LIFT, "side": side, "f": 0}
	if not v.gun_broken and v.turret_pitch < LEVEL and randf() < 0.5:
		var to := wrapf(v.turret_yaw, -PI, PI) * -side
		if to >= -AHEAD_OFF and to <= AHEAD:      # over the nose, or a little to his side
			return {"do": Do.GUN, "side": side, "f": 1}
		if to >= SIDE and to <= ABEAM:
			return {"do": Do.GUN, "side": side, "f": 0}
	return {"do": Do.LIFT, "side": side, "f": 0}


## His start in the world; he looks along −Z.
static func start_of(v: Vehicle, plan: Dictionary) -> Transform3D:
	var clip := clip_of(v.kind.armour, plan.do, plan.get("f", 0))
	return Transform3D(v.basis.orthonormalized(), v.position) * _start(v, clip, plan.side, v.turret_yaw)


static func _start(v: Vehicle, clip: String, side: int, gun: float) -> Transform3D:
	var s: Variant = data()[clip].start
	if s is Array:
		return Transform3D(Basis(Vector3.UP, deg_to_rad(-side * float(s[2]))), Vector3(-side * float(s[0]), 0, s[1]))
	var turned := Basis(Vector3.UP, gun)           # the barrel points at him, and he looks along it to the turret
	var back := turned * Basis(Vector3.UP, PI)
	var middle := Vector3(v.kind.turret_at.x, 0, v.kind.turret_at.z)
	return Transform3D(back, middle + turned * Vector3(0, 0, -float(s.gun[0])) + back * Vector3(float(s.gun[1]), 0, 0))


# ---------------------------------------------------------------- the scene in this frame

func _vehicle(c: int) -> Vehicle:
	var vehicles := _world.module(&"vehicles")
	var all: Variant = vehicles.get("list") if vehicles else null
	return all[c] if all is Array and c >= 0 and c < all.size() else null


func _t(h: Heave) -> float:
	return maxf(0.0, float(_now.call()) - h.at)


## The vehicle against its stand on the wheels at the second `t` of the clip.
static func turned(clip: String, side: int, t: float) -> Transform3D:
	var row: Dictionary = data()[clip]
	if not row.has("roll"):
		return Transform3D.IDENTITY
	var x := -side * float(row.pivot)
	var by := Basis(Vector3.BACK, side * deg_to_rad(_roll(row, t)))
	return Transform3D(by, Vector3(x, 0, 0) - by * Vector3(x, 0, 0))


static func _roll(row: Dictionary, t: float) -> float:
	var k := clampf((t - float(row.hands[0])) * 30.0, 0.0, row.roll.size() - 1.0)
	var i := mini(int(k), row.roll.size() - 2)
	return lerpf(row.roll[i], row.roll[i + 1], k - i)


## The vehicle on its wheels: as it is drawn until he has it in the hands, then as it was.
func _hull(h: Heave, v: Vehicle, t: float) -> Transform3D:
	if h.held:
		return h.hull
	h.hull = Transform3D(v.basis.orthonormalized(), v.position)
	var row: Dictionary = data()[h.clip]
	if t >= float(row.hands[0] if row.has("hands") else row.hit):
		h.held = true
		h.hull = h.hull * turned(h.clip, h.side, t).affine_inverse()      # a page that comes late sees it on its way
	return h.hull


func _of_vehicle(c: int) -> Heave:
	for h: Heave in list.values():
		if h.c == c and data()[h.clip].has("roll"):
			return h
	return null


## The pose of vehicle `c` in his hands, or null.
func roll_of(c: int) -> Variant:
	var h := _of_vehicle(c)
	var v := _vehicle(c) if h else null
	if v == null:
		return null
	var t := _t(h)
	var hands: Array = data()[h.clip].hands
	if t < float(hands[0]) or t > float(hands[1]):
		return null
	return _hull(h, v, t) * turned(h.clip, h.side, t)


## rad/s in the world.
func turn_of(c: int) -> Vector3:
	var h := _of_vehicle(c)
	if h == null or not h.held:
		return Vector3.ZERO
	var row: Dictionary = data()[h.clip]
	var t := clampf(_t(h), row.hands[0], float(row.hands[1]) - 1.0 / 30.0)
	return h.hull.basis * Vector3.BACK * h.side * deg_to_rad((_roll(row, t + 1.0 / 30.0) - _roll(row, t)) * 30.0)


## Where he is in this frame: {at, basis (he looks along −z), clip, t}, or {}.
func pose(z: Zombie) -> Dictionary:
	var h: Heave = list.get(z.id)
	var v := _vehicle(h.c) if h else null
	if v == null:
		return {}
	var t := _t(h)
	if not h.begun:
		h.begun = true
		h.gun = v.turret_yaw
		h.heard = t if t > LATE else -1.0
		h.up = v.basis.y
	var start := _hull(h, v, t) * _start(v, h.clip, h.side, h.gun)
	if h.from == Transform3D.IDENTITY:
		h.from = start.affine_inverse() * Transform3D(Basis(Vector3.UP, z.yaw), z.draw)
	var own := start * ZombiesOnCars.way(data()[h.clip], t) * Transform3D.IDENTITY.interpolate_with(h.from.orthonormalized(), 1.0 - smoothstep(0.0, COMES, t))
	var ahead := -own.basis.z                       # he stands upright on a slope
	_sound_and_dust(h, v, t, own)
	_landing(h, v, t)
	h.heard = maxf(h.heard, t)
	return {"at": own.origin, "basis": Basis(Vector3.UP, atan2(-ahead.x, -ahead.z)), "clip": h.clip, "t": minf(t, data()[h.clip].s)}


# ---------------------------------------------------------------- the sounds and the effects

func _now_is(h: Heave, t: float, at: float) -> bool:
	return h.heard < at and t >= at and t - at < LATE


func _sound_and_dust(h: Heave, v: Vehicle, t: float, own: Transform3D) -> void:
	var row: Dictionary = data()[h.clip]
	if _now_is(h, t, 0.0):
		_sound("boss_brute_roar", own.origin + Vector3(0, 2, 0))
	if row.has("hit"):
		var hit: float = row.hit
		if _now_is(h, t, hit - 0.15):
			_sound("z_swing", own * Vector3(0, 1.6, -0.6), 1.0, 0.7)
		if _now_is(h, t, hit) and h.does == Do.SWING:
			var at := own * Vector3(0, 0.8, -1.3)
			_sound("boss_brute_slam", at)
			_sound(v.kind.sounds.crash, at)
			v.effects.sparks(at, 22)
			v.effects.shards(at + Vector3(0, 0.4, 0), -own.basis.z)
			_dust(v.position, 1.2)
			_quake(at, 0.6)
		elif _now_is(h, t, hit):
			var at := v.turret_point(v.kind.guns_at + Vector3(0, 0, -1.2), true)
			_sound("boss_brute_slam", at, 0.7)
			_sound("heavy_hit_metal", at, 1.0, 0.75)
			_sound("door_bend", at, 1.0, 0.8)
			v.effects.sparks(at, 34)
			_quake(at, 0.4)
		return
	var on: float = row.hands[0]
	if _now_is(h, t, on):
		_sound("heavy_hit_metal", own * Vector3(0, 0.8, -0.8), 0.6, 0.8)
	var many := 3 if v.kind.armour else 1            # the plates groan while they go up
	for i in many:
		if _now_is(h, t, on + 0.15 + i * 0.95):
			_sound("door_bend", own * Vector3(0, 1.2, -0.8), 1.0, 0.6 if v.kind.armour else 0.8)
			_dust(v.position, 0.6)
	if _now_is(h, t, row.hands[1]):
		_sound("boss_brute_charge", own.origin + Vector3(0, 2, 0))


## The vehicle that he threw or let go comes down: its turn stops at once.
func _landing(h: Heave, v: Vehicle, t: float) -> void:
	var row: Dictionary = data()[h.clip]
	var from := float(row.hit if row.has("hit") else row.hands[1])
	var dt := t - h.t_up
	if dt <= 0.0:
		return
	var fast := h.up.angle_to(v.basis.y) / dt
	if h.does != Do.GUN and t > from + 0.1 and t < from + LANDS and h.fast > THUD and fast < 0.4 * h.fast:
		_sound(v.kind.sounds.crash, v.position, clampf(h.fast / 3.0, 0.5, 1.0), 0.75 if v.kind.armour else 1.0)
		_dust(v.position, 2.0 if v.kind.armour else 1.4)
		v.effects.sparks(v.position + Vector3(0, 0.2, 0), 14)
		_quake(v.position, 0.8 if v.kind.armour else 0.4)
		h.fast = 0.0
	else:
		h.fast = lerpf(h.fast, fast, minf(1.0, 20.0 * dt))
	h.up = v.basis.y
	h.t_up = t


func _dust(at: Vector3, wide: float) -> void:
	var fx := _world.module(&"fx")
	if fx:
		fx.particles({"n": 22, "p": at + Vector3(0, 0.15, 0), "jitter": wide, "dir": Vector3.UP, "cone": 1.4, "speed": [0.8, 3.2], "tile": ZombieEffects.Tile.DUST,
			"color": 0x7a6a55, "alpha": 0.5, "size": [0.3, 1.3 * wide], "life": 1.3, "drag": 2.6})


func _quake(at: Vector3, power: float) -> void:
	var destruction := _world.module(&"destruction")
	if destruction and destruction.has_method("quake"):
		destruction.quake(at, power)


func _sound(title: String, at: Vector3, volume := 1.0, rate := 1.0) -> void:
	var audio := _world.module(&"audio")
	if audio:
		audio.play(title, at, volume, 0.0, null, rate)


## For the checks in a browser: [zombie, vehicle, what, 0 winds up or 2 hit], or −1.
func probe() -> Vector4i:
	for h: Heave in list.values():
		return Vector4i(h.z, h.c, h.does, 2 if h.hit else 0)
	return Vector4i(-1, -1, -1, -1)
