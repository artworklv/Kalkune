class_name ClimbVoices
extends RefCounted
## What is heard and felt of the climbs: which of them sound, and the marks in their chains (the palm on the rim, the crust, the head,
## the shake). At most 3 climbs sound in full, the nearest ones and those before the eye; of the others only the ground is heard.

const FULL := 3
const HUMS := 2
const HUM_FAR := 80.0              ## m
const PUSH_FAR := 40.0
const NEAR := 6.0                  ## m: crumbs on the picture
const PAD := 15.0                  ## m: the gamepad trembles
## By the kind of the ground (module destruction).
const BREAKS: Array[String] = ["earth", "hard", "hard", "hard", "hard", "loose", "loose"]
const HARD: Array[int] = [1, 2, 3, 4]

var _effects: ZombieEffects
var _hums: Dictionary[int, Object] = {}      ## burrow -> its loop
var _pushes: Dictionary[int, int] = {}
var _done: Dictionary[int, int] = {}         ## zombie -> the marks that it passed, bits
var _crumbs := 0.0
var _crumb_in := 0.0
var _crowd := 1.0                            ## the part of its volume that the next break has


func _init(effects: ZombieEffects) -> void:
	_effects = effects


func clear() -> void:
	for id: int in _hums.keys():
		_end_hum(id, 0.4)
	_pushes.clear()
	_done.clear()
	_crumbs = 0.0


# ---------------------------------------------------------------- the ground

func _end_hum(id: int, fade: float) -> void:
	if _hums[id]:
		_hums[id].stop(fade)
	_hums.erase(id)


## Once in a frame, all burrows of the page.
func ground(all: Dictionary[int, ZombieBurrows.Burrow], delta: float) -> void:
	var ears := _effects.ears()
	var hum: Array[ZombieBurrows.Burrow] = []
	for id in all:
		var b := all[id]
		if b.st != "sign":
			continue
		var d := b.at.distance_to(ears)
		if d < HUM_FAR:
			hum.append(b)
		var push := int(b.swell * 3.0)
		if push > _pushes.get(id, 0) and push < 3:
			_pushes[id] = push
			if d < PUSH_FAR:
				_effects.sound("dig_push", b.place.origin)
	hum.sort_custom(func(a: ZombieBurrows.Burrow, b: ZombieBurrows.Burrow) -> bool: return a.at.distance_squared_to(ears) < b.at.distance_squared_to(ears))
	hum.resize(mini(hum.size(), HUMS))
	for b in hum:
		if _hums.get(b.id) == null:
			_hums[b.id] = _effects.voice("dig_rumble_loop", b.at, {"loop": true, "fade": 0.8})
	for id: int in _hums.keys():
		if not hum.any(func(b: ZombieBurrows.Burrow) -> bool: return b.id == id):
			_end_hum(id, 0.6)
	for id: int in _pushes.keys():
		if not all.has(id):
			_pushes.erase(id)
	_dirt(delta)


## The crust goes: all of them are heard.
func crust(at: Vector3, kind: int, boss: bool) -> void:
	# many at one time are not many times as loud
	_effects.sound("dig_break_%s" % BREAKS[kind], at, _crowd)
	_crowd *= 0.6
	_effects.quake(at, 0.55 if boss else 0.3)
	if boss:
		_effects.sound("dig_boss", at)
	if kind in HARD:
		_effects.sound("dig_slab", at, 1.0, 0.45)
		_effects.quake(at, 0.4)
	var d := at.distance_to(_effects.ears())
	if d < NEAR:
		_crumbs = 1.5
	if d < PAD:
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, 0.4, 0.6, 0.2)


## Crumbs before the eye, as they hit the picture; the option "dirt on the picture" switches it off.
func _dirt(delta: float) -> void:
	_crowd = move_toward(_crowd, 1.0, delta)
	if _crumbs <= 0.0:
		return
	_crumbs -= delta
	_crumb_in -= delta
	if _crumb_in > 0.0 or not Options.opts.splash:
		return
	_crumb_in = 0.09
	var eye := _effects.world.get_viewport().get_camera_3d()
	if eye:
		var at := eye.global_transform * Vector3(randf_range(-0.35, 0.35), 0.28, -0.55)
		_effects.particles({"n": 1, "p": at, "jitter": 0.02, "dir": Vector3.DOWN, "cone": 0.2, "speed": [0.2, 0.9], "tile": ZombieEffects.Tile.CHIP, "color": 0x2b2016, "size": 0.007, "life": 0.5, "gravity": 0.6, "drag": 0.2})


# ---------------------------------------------------------------- the climbs

## Once in a frame, all zombies that climb now.
func climbs(list: Array[Zombie]) -> void:
	var camera := _effects.world.get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	var ahead := -camera.global_basis.z
	var rank := func(z: Zombie) -> float:
		var way := z.draw - eye
		return way.length() * (0.6 if way.normalized().dot(ahead) > 0.7 else 1.0)
	list.sort_custom(func(a: Zombie, b: Zombie) -> bool: return rank.call(a) < rank.call(b))
	for i in list.size():
		_marks(list[i], i < FULL)
	for id: int in _done.keys():
		if not list.any(func(z: Zombie) -> bool: return z.id == id):
			_done.erase(id)


func _marks(z: Zombie, sounds: bool) -> void:
	var c := z.climb
	var first := not _done.has(z.id)
	var done: int = _done.get(z.id, 0)
	var now := done
	if c.phase > ZombieClimb.Phase.HAND or c.clip.ends_with("Reach") or c.clip.begins_with("Reach") and c.time > c.steps[0].length * 0.8:
		now |= 1                      # the palm
	if c.phase > ZombieClimb.Phase.BREAK or c.phase == ZombieClimb.Phase.BREAK and c.time > 0.45:
		now |= 2                      # the head
	if c.phase >= ZombieClimb.Phase.HAUL and c.time > 0.1:
		now |= 4
	if c.clip == "Shake" and c.time > 0.15:
		now |= 8
	_done[z.id] = now
	if first or not sounds:           # what was before this page came is over
		return
	var new := now & ~done
	if new & 1:
		_effects.sound("dig_hand", z.hole.origin)
	if new & 2:
		var rig: String = z.body.look.rig if z.body else "avg"
		_effects.sound("dig_gasp_%s" % ("fat" if rig in ["fat", "glutton", "brute"] else "f" if rig in ["fem", "siren"] else "m"), z.body.joint("head") if z.body else z.draw)
	if new & 12:
		_effects.sound("dig_soil_fall", z.hole.origin)
