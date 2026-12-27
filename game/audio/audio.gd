extends Node
## The sounds. mix.json has the tables: for each sound [volume, distance with the full volume (m), distance where it is not
## played (m)], its number of takes, the layers of the shots and blasts, the sounds of the hands. The files come from the
## page after the first choice of the player.
##
## The way of a sound with a place to the ears (Voice): it arrives distance / 343 m/s later, the air and the walls muffle it,
## a part goes into the reverb of the place of the ears (a room or the yard between the houses). A shot is a blend of 3
## recordings by the distance. Loud sounds of others near the ears dull the hearing for some seconds, a near blast makes
## the ears ring. Ears under water hear the world dull and low.
##
## Buses: World (the hearing) <- Outside (the open air, dull in a house), Reverb; Clear (the ringing, the water, the own
## breath) beside it; Master has the volume of the player and the limiter.

const SPEED := 343.0
const HEADROOM := 0.8                   ## of the bus World: many shots at one time must not clip
const OCC_RANGE := 120.0                ## m: nearer sounds test the line to the ears; farther: indoors or not
const REVERB := {"room": [0.55, 0.35], "yard": [0.3, 0.18]}      ## sends of a placed and of an own sound
const NEAR_END: Array[float] = [15, 50]      ## m: the near recording of a shot fades out
const FAR_START: Array[float] = [90, 250]    ## m: the far one fades in
const DEAF_TAU := 4.0                   ## s: the dulled hearing comes back
const DEAF_CUT := 350.0                 ## Hz: the cut-off at full dulling
const RING_AT := 0.32                   ## a dulling step above this makes the ears ring
const SHOT_DEAF_MAX := 0.55             ## shots alone dull at most this much
const QUIET_EXPOSE := 0.01              ## the dulling by a shot with a suppressor
const CRACK := 12.0                     ## m: the crack and the whiz of a bullet that passes nearer than this
const WHIZ := 4.0
const WHIZ_SWEEP := 3.0
const RICO_SWEEP := 15.0
const UNDER: Array[float] = [550.0, 0.7]     ## ears under water: cut-off, volume of the world above
const OUT_INDOORS: Array[float] = [0.3, 650.0]      ## the open air in a house: volume, cut-off
const CLEAR: Array[String] = ["bubbles", "choke"]   ## own sounds that the water does not dull
const INSIDE_RPM := 700.0
const LATE := "^(z|boss|siege|amb|call)_"      ## the sounds of the siege, the ambushes and the calls: they load when the first one starts
const IMPACTS: Dictionary[String, String] = {"flesh": "hit_flesh", "armor": "hit_armor", "wood": "hit_wood", "glass": "hit_glass", "metal": "hit_metal"}
const VOICES := 72                      ## players at one time
const LOADERS := 6                      ## files that download at one time

var world: World
var volume := 1.0:                      ## of all sounds, 0..1: the option of the player
	set(value):
		volume = value
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, value)))
var place := "yard"                     ## the reverb of the place of the ears
var wet := 0.3                          ## its send
var outdoor_wet := 1.0
var deaf := 0.0
var submerged := false
var inside := false
var played: Dictionary[String, int] = {}
var ambience: Ambience

var _t: Dictionary = (load("res://audio/mix.json") as JSON).data
var _late := RegEx.create_from_string(LATE)
var _takes: Dictionary[String, Array] = {}
var _last_take: Dictionary[String, int] = {}
var _loading: Array[Array] = []
var _loaders := 0
var _siege_asked := false
var _voices: Array[Voice] = []
var _free_3d: Array[AudioStreamPlayer3D] = []
var _free_2d: Array[AudioStreamPlayer] = []
var _pending: Array[Array] = []         ## [s left, Callable]
var _busy := 0
var _rain := AudioStreamPlayer.new()
var _hum := AudioStreamPlayer.new()
var _rain_mix := 0.0
var _hear := AudioEffectLowPassFilter.new()
var _out := AudioEffectLowPassFilter.new()
var _echo := AudioEffectDelay.new()
var _room := AudioEffectReverb.new()
var _hear_cut := 20000.0
var _angles := PackedFloat32Array()
var _own_steps: Walker
var _hisses: Array[Hiss] = []
var _whistle: AudioStreamWAV
var _inside_at := 0.0

## A smoke grenade that burns: only a near one has a voice.
class Hiss:
	extends RefCounted
	var at: Vector3
	var voice: Voice
	var done := false

	func stop() -> void:
		done = true
		if voice:
			voice.stop(1.5)
		voice = null


func _init() -> void:
	for row: Array in [["World", "Master"], ["Clear", "Master"], ["Outside", "World"], ["Reverb", "World"]]:
		if AudioServer.get_bus_index(row[0]) >= 0:
			continue
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, row[0])
		AudioServer.set_bus_send(i, row[1])
	var limiter := AudioEffectHardLimiter.new()
	limiter.pre_gain_db = 0.0
	limiter.ceiling_db = -0.5
	limiter.release = 0.15
	_put(&"Master", limiter)
	_put(&"World", _hear)
	_put(&"Outside", _out)
	_echo.dry = 1.0
	_echo.feedback_active = false
	_echo.tap1_active = true
	_echo.tap1_delay_ms = 80.0
	_echo.tap1_level_db = -4.0
	_echo.tap1_pan = -0.4
	_echo.tap2_active = true
	_echo.tap2_delay_ms = 200.0
	_echo.tap2_level_db = -7.0
	_echo.tap2_pan = 0.4
	_put(&"Reverb", _echo)
	_room.dry = 0.0
	_room.wet = 1.0
	_put(&"Reverb", _room)
	_set_place("yard")


func _put(bus: StringName, effect: AudioEffect) -> void:
	var i := AudioServer.get_bus_index(bus)
	AudioServer.add_bus_effect(i, effect)


func _exit_tree() -> void:
	for bus: StringName in [&"Reverb", &"Outside", &"Clear", &"World"]:
		var i := AudioServer.get_bus_index(bus)
		if i > 0:
			AudioServer.remove_bus(i)
	while AudioServer.get_bus_effect_count(0):
		AudioServer.remove_bus_effect(0, 0)


func setup(at: World) -> void:
	world = at
	_own_steps = Walker.new(self, true)
	for n: AudioStreamPlayer in [_rain, _hum]:
		add_child(n)
		n.volume_db = -80.0
	_rain.bus = &"Outside"
	_hum.bus = &"Clear"
	volume = Options.opts.volume / 100.0
	for title: String in _t.takes:
		if not _late.search(title):
			_queue(title)
	_load_more()
	ambience = Ambience.new()
	ambience.name = "Ambience"
	add_child(ambience)
	ambience.setup(world, self)


# ---------------------------------------------------------------- the files

func _queue(title: String) -> void:
	for i in int(_t.takes[title]):
		_loading.append([title, i])


## The game does not wait for the sounds.
func _load_more() -> void:
	while _loaders < LOADERS and _loading:
		_loaders += 1
		_load_one(_loading.pop_front())


func _load_one(row: Array) -> void:
	var title: String = row[0]
	var many: bool = _t.takes[title] > 1
	var stream := await Files.sound("models/sfx/%s%s.ogg" % [title, "_%d" % (row[1] + 1) if many else ""], title.ends_with("_loop") or title in ["car_idle", "car_low", "car_rev", "btr_idle", "btr_low", "btr_high", "car_skid", "car_horn"])
	_loaders -= 1
	if stream:
		if not _takes.has(title):
			_takes[title] = []
		_takes[title].append(stream)
		if title == "rain_loop":
			_rain.stream = stream
			_rain.play()
		elif title == "under_loop":
			_hum.stream = stream
			_hum.play()
	_load_more()


## The sounds of LATE.
func load_siege() -> void:
	if _siege_asked:
		return
	_siege_asked = true
	for title: String in _t.takes:
		if _late.search(title):
			_queue(title)
	_load_more()


## The sound `title` is loaded.
func has(title: String) -> bool:
	return _takes.has(title)


## {loaded takes, all takes that are asked for}.
func state() -> Dictionary:
	return {"loaded": _takes.values().reduce(func(n: int, l: Array) -> int: return n + l.size(), 0), "waiting": _loading.size() + _loaders, "voices": _voices.size(), "played": played, "deaf": deaf, "place": place, "peaks": _peaks()}


## The peak of each bus in the last mix, dB.
func _peaks() -> Dictionary:
	var out := {}
	for i in AudioServer.bus_count:
		out[str(AudioServer.get_bus_name(i))] = snappedf(maxf(AudioServer.get_bus_peak_volume_left_db(i, 0), AudioServer.get_bus_peak_volume_right_db(i, 0)), 0.1)
	return out


# ---------------------------------------------------------------- one sound

func ears() -> Vector3:
	var camera := get_viewport().get_camera_3d()
	return camera.global_position if camera else Vector3.ZERO


## A wall is between `at` and the ears.
func behind_wall(at: Vector3, d: float) -> bool:
	if d < 0.6 or world == null:
		return false
	if d > OCC_RANGE:
		return indoors(at) != inside
	var from := ears()
	var hit := world.ray(from, at, Site.LAYER_WORLD)
	return not hit.is_empty() and from.distance_to(hit.position) < d - 0.3      # the muzzle or the hit is at a surface


func indoors(at: Vector3) -> bool:
	var map := world.module(&"map") if world else null
	return map != null and map.places != null and map.indoors(at)


func _take(title: String) -> AudioStream:
	var list: Array = _takes[title]
	var i := randi() % list.size()
	if i == _last_take.get(title, -1):      # not the same take two times in sequence
		i = (i + 1) % list.size()
	_last_take[title] = i
	return list[i]


## Plays one take. `at` (Vector3) = the place, null = a sound of the own player. `delay` in s (the way to the ears adds its
## own). `to` = the sound moves there while the take plays. `rate` = the speed. Does nothing before the sound is loaded and
## for a place that is too far.
func play(title: String, at: Variant = null, level := 1.0, delay := 0.0, to: Variant = null, rate := 1.0) -> void:
	if level <= 0.0:
		return
	if not _t.mix.has(title):
		push_error("audio: no sound %s" % title)
		return
	if not _takes.has(title):
		if _late.search(title):
			load_siege()
		return
	var way := 0.0
	if at is Vector3:
		way = (at as Vector3).distance_to(ears())
		if way > _t.mix[title][2]:
			return
	var start := func() -> void: _start(title, at, {"volume": level, "to": to, "rate": rate * randf_range(0.95, 1.05)})
	var wait := delay + way / SPEED
	if wait > 0.012:
		_pending.append([wait, start])
	else:
		start.call()


## An ambient voice, or null before the sound is loaded. `options`: loop, volume, cut (Hz: a door, a window, a wall), fade (s),
## rate, outdoor (dull when the ears are in a house), to, take.
func voice(title: String, at: Variant = null, options: Dictionary = {}) -> Voice:
	if not _takes.has(title):
		if _late.search(title):
			load_siege()
		return null
	return _start(title, at, options.merged({"ambient": true}))


## A loop that moves (a rocket, an engine): with the Doppler shift. {move(at), stop(), rate(r), gain(g)} or null.
func loop(title: String, at: Vector3) -> Voice:
	if not _takes.has(title):
		return null
	return _start(title, at, {"loop": true})


func _start(title: String, at: Variant, o: Dictionary) -> Voice:
	if _busy >= VOICES:
		return null
	var mix: Array = _t.mix[title]
	var v := Voice.new()
	v._audio = self
	v.title = title
	v.placed = at is Vector3
	v.loops = o.get("loop", false)
	v.outdoor = o.get("outdoor", false)
	v._gain = mix[0]
	v._ref = maxf(0.1, mix[1])
	v._far = mix[2] if mix[2] > 0.0 else INF
	v._rate = o.get("rate", 1.0)
	v._goal = o.get("volume", 1.0)
	v._volume = v._goal
	v._cut = o.get("cut", 20000.0)
	v._cut_goal = v._cut
	var fade: float = o.get("fade", 0.0)
	if fade > 0.0:
		v._volume = 0.0
		v._pace = 3.0 / fade
	var stream: AudioStream = _takes[title][0] if v.loops and not o.get("ambient", false) else _take(title)
	var bus := &"Outside" if v.outdoor else &"Clear" if title in CLEAR or title == "ear_ring" else &"World"
	var from := randf() * stream.get_length() if v.loops and o.get("ambient", false) else 0.0
	if v.placed:
		v.at = at
		v._move_to = at
		if o.get("to") is Vector3:
			v._from = at
			v._to = o.to
			v._sweep = stream.get_length() / v._rate
		var dry := _player_3d()
		v._dry = dry
		dry.stream = stream
		dry.unit_size = v._ref
		dry.bus = bus
		dry.pitch_scale = v._rate
		v._wet = _player_2d()
	else:
		v._dry = _player_2d()
		v._dry.stream = stream
		v._dry.bus = bus
		v._dry.pitch_scale = v._rate
		if mix[1] > 0.0 and bus == &"World" and not o.get("ambient", false):      # not the sounds of the HUD
			v._wet = _player_2d()
			v._wet.volume_db = linear_to_db(v._gain * v._volume * REVERB[place][1])
	v._apply(0.0, ears())
	v._dry.play(from)
	if v._wet:
		v._wet.stream = stream
		v._wet.bus = &"Reverb"
		v._wet.pitch_scale = v._rate
		v._wet.play(from)
	_voices.append(v)
	played[title] = played.get(title, 0) + 1
	return v


func _player_3d() -> AudioStreamPlayer3D:
	_busy += 1
	if _free_3d:
		return _free_3d.pop_back()
	var n := AudioStreamPlayer3D.new()
	n.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	n.max_distance = 0.0
	add_child(n)
	return n


func _player_2d() -> AudioStreamPlayer:
	_busy += 1
	if _free_2d:
		return _free_2d.pop_back()
	var n := AudioStreamPlayer.new()
	add_child(n)
	return n


## The voice ended: its players are free. Called by Voice.
func release(v: Voice) -> void:
	for n: Node in [v._dry, v._wet]:
		if n == null:
			continue
		_busy -= 1
		n.stop()
		if n is AudioStreamPlayer3D:
			_free_3d.append(n)
		else:
			_free_2d.append(n)
	v._dry = null
	v._wet = null
	v.stopped = true


# ---------------------------------------------------------------- the hearing

func _set_place(to: String) -> void:
	place = to
	wet = REVERB[to][0]
	# decays of 0.75 s (a room) and 1.7 s (the facades of the yard)
	_room.room_size = 0.18 if to == "room" else 0.65
	_room.damping = 0.55 if to == "room" else 0.35
	_room.predelay_msec = 20.0 if to == "room" else 45.0
	_room.spread = 0.8 if to == "room" else 1.0
	AudioServer.set_bus_effect_enabled(AudioServer.get_bus_index(&"Reverb"), 0, to == "yard")


## The hearing dulls by `by` (0..1) and comes back; a step above RING_AT makes the ears ring.
func deafen(by: float, delay := 0.0, most := 1.0) -> void:
	if by <= 0.0:
		return
	if delay > 0.01:
		_pending.append([delay, deafen.bind(by, 0.0, most)])
		return
	if deaf < most:
		deaf = minf(most, deaf + by * (1.0 - deaf))      # each step dulls less of what is left
	if by < RING_AT:
		return
	var strength := minf(1.0, by)
	var len := 3.0 + 8.0 * strength
	if _whistle == null:
		_whistle = _tone()
	# a high whistle that drifts a little, with the recording of a ringing over it
	for row: Array in [[randf_range(0.93, 1.07), 1.0], [randf_range(1.9, 2.1), 0.25]]:
		var n := AudioStreamPlayer.new()
		n.stream = _whistle
		n.bus = &"Clear"
		n.pitch_scale = row[0]
		n.volume_db = -60.0
		add_child(n)
		n.play()
		var top := linear_to_db(strength * _t.mix.ear_ring[0] * 0.25 * row[1])
		var tween := create_tween()
		tween.tween_property(n, "volume_db", top, 0.1)
		tween.tween_property(n, "volume_db", top - 40.0, len)
		tween.parallel().tween_property(n, "pitch_scale", row[0] * 0.97, len)
		tween.tween_callback(n.queue_free)
	play("ear_ring", null, strength)


## A sine of 4200 Hz in a loop without a seam.
static func _tone() -> AudioStreamWAV:
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = 42000
	var data := PackedByteArray()
	data.resize(2000)
	for i in 1000:
		data.encode_s16(2 * i, int(26000.0 * sin(TAU * i / 10.0)))
	out.data = data
	out.loop_mode = AudioStreamWAV.LOOP_FORWARD
	out.loop_end = 1000
	return out


## The ears are under water, or above it again.
func submerge(on: bool) -> void:
	submerged = on


# ---------------------------------------------------------------- shots, bullets, blasts

## A shot of gun `w` (its index in arsenal.json, or 100 KPVT, 101 PKT of a BTR). `at` = the muzzle of another player; null = the
## own shot, which does not dull the ears. `quiet` = the gun has a suppressor (a built-in one is known here).
func shot(w: int, at: Variant = null, quiet := false) -> void:
	var gun: Dictionary = _t.guns[w] if w >= 0 and w < _t.guns.size() else _t.vehicle_guns.get(str(w), {})
	if gun.is_empty():
		return
	var layers: Dictionary = _t.shots.get(gun.id, {})
	var muffled := ""
	if quiet or gun.get("quiet", false):
		muffled = "supp_pistol" if gun.get("cls") == "pistol" or gun.id == "mp5" else "supp_rifle"
	if layers.is_empty() and muffled == "":
		return
	if at == null:
		if muffled:
			play(muffled)
			return
		play(layers.near, null, 1.0, 0.0, null, layers.rate)
		if layers.get("clank"):
			play("lmg_clank", null, layers.clank)
		return
	var d := (at as Vector3).distance_to(ears())
	if muffled:
		play(muffled, at)
	else:
		var near := 1.0 - smoothstep(NEAR_END[0], NEAR_END[1], d)
		var far := smoothstep(FAR_START[0], FAR_START[1], d)
		if near > 0.0:
			play(layers.near, at, near, 0.0, null, layers.rate)
			if layers.get("clank"):
				play("lmg_clank", at, near * layers.clank)
		if layers.mid != layers.near:
			play(layers.mid, at, maxf(0.0, 1.0 - near - far), 0.0, null, layers.rate)
		elif near < 1.0:
			play(layers.near, at, 1.0 - near - far, 0.0, null, layers.rate)
		if far > 0.0:
			play(layers.far, at, far * layers.farGain, 0.0, null, layers.farRate)
	if d < 5.0:
		deafen((QUIET_EXPOSE if muffled else float(layers.expose)) * 0.6 * (1.0 - d / 5.0), d / SPEED, SHOT_DEAF_MAX)


## A blast (`kind` = rocket, c4, grenade): the near and the far recording, and the ears dull when the sound arrives: more for
## C4, less behind a wall. `own` = the own rocket: the ears stay clear.
func blast(kind: String, at: Vector3, own := false) -> void:
	var b: Dictionary = _t.blasts[kind]
	var d := at.distance_to(ears())
	var far := smoothstep(60.0, 220.0, d)
	# in the water: a dull thump and the column of water that falls back
	var deep := water_over(at)
	var drowned := deep > 0.3
	if drowned:
		play("blast_water", at + Vector3(0, deep, 0), 1.0 - 0.5 * far)
	play(b.near, at, (1.0 - 0.7 * far) * (0.35 if drowned else 1.0))
	if b.get("over") and not drowned:
		play(b.over, at, 1.0 - 0.5 * far)
	if b.get("dirt") and not drowned and not indoors(at):
		play("dirt_rain", at, 1.0, 0.7)
	if far > 0.0:
		play(b.far, at, far * b.farGain)
	if not own:
		deafen(clampf(b.R / maxf(d, 1.0) - 0.25, 0.0, 1.2) * (0.4 if drowned or behind_wall(at, d) else 1.0), d / SPEED)


func grenade_blast(at: Vector3) -> void:
	blast("grenade", at)


## The magazine or the action of gun `id` at the event of a clip.
func foley(id: String, event: String, at: Variant = null) -> void:
	var sound: Variant = _t.foley.get(id, {}).get(event)
	if sound is Array:
		play(sound[0], at, 1.0, 0.0, null, sound[1])
	elif sound:
		play(sound, at, 1.0, 0.0, null, _t.foley_rate.get(id, 1.0))


## A bullet hits `surface` (a class of the site, `flesh` or `armor`); null = the own body.
func impact(surface: String, at: Variant) -> void:
	var dull := surface in ["soft", "grass"]
	play(IMPACTS.get(surface, "hit_wall"), at, 0.5 if dull else 1.0)
	if at != null and not dull and not IMPACTS.has(surface) and randf() < 0.3:
		play("wall_debris", at, 1.0, 0.1)


## A bullet flies the straight step from `from` along `way` for `len` m at `speed` m/s; `start` = the start of its leg. A step
## that passes the ears: the crack of a supersonic bullet and the whiz, which moves past the ears.
func flyby(from: Vector3, way: Vector3, len: float, speed: float, start: Vector3, skip: float) -> void:
	var ear := ears()
	var t := (ear - from).dot(way)
	if t < 0.0 or t > len or start.distance_squared_to(ear) < skip * skip:
		return
	var near := from + way * t
	var miss := near.distance_to(ear)
	var sonic := speed > SPEED
	if sonic and miss < CRACK:
		play("bullet_crack", near, clampf(1.5 / (miss + 0.5), 0.2, 1.0))
	if miss < WHIZ:
		play("bullet_whiz", near - way * WHIZ_SWEEP, (1.0 - miss / WHIZ) ** 0.7 * (0.6 if sonic else 1.0), 0.0, near + way * WHIZ_SWEEP)


## A bullet glanced off `surface` and flies on along `out`: the hit and the whine that flies away.
func ricochet(surface: String, at: Vector3, out: Vector3) -> void:
	play(IMPACTS.get(surface, "hit_wall"), at, 0.4 if surface in ["soft", "grass"] else 0.7)
	play("ricochet", at, 1.0, 0.0, at + out * RICO_SWEEP)


## A rocket glanced off a surface: a clang and a scrape.
func glance(at: Vector3, out: Vector3) -> void:
	play("rocket_glance", at)
	play("scrape", at, 0.8, 0.03, at + out * 3.0)


## A 14.5 mm bullet hits `surface`.
func heavy_impact(surface: String, at: Vector3) -> void:
	if surface == "metal":
		play("heavy_hit_metal", at)
	else:
		play("heavy_hit_earth", at)
		impact(surface, at)


## A bullet hits the armour of a BTR; `out` = it glances off that way.
func armor_hit(at: Vector3, out: Variant = null) -> void:
	play("armor_hit", at)
	if out is Vector3:
		play("ricochet", at, 1.0, 0.0, at + out * RICO_SWEEP)


# ---------------------------------------------------------------- grenades, the BTR

## The own hands with a grenade: gun_down, grab, pin, lever, throw, gun_up.
func throw_event(title: String) -> void:
	if _t.throw.has(title):
		play(_t.throw[title][0], null, _t.throw[title][1])


## A grenade hits a hard surface or earth; `level` 0..1 = how fast it was.
func grenade_bounce(at: Vector3, hard: bool, level := 1.0) -> void:
	play("nade_bounce_hard" if hard else "nade_bounce_soft", at, clampf(level, 0.08, 1.0), 0.0, null, 1.12 if hard else 1.0)


## A smoke grenade burns: it flares up, then it hisses until `stop()`.
func smoke(at: Vector3) -> Hiss:
	var h := Hiss.new()
	h.at = at
	play("smoke_start", at)
	_hisses.append(h)
	return h


## The crew changes the belt of gun `id` ("kpvt", "pkt") in `s` seconds; null = the own hands.
func belt_change(id: String, at: Variant = null, s := 7.0) -> void:
	for row: Array in _t.belt_change:
		play(row[1], at, 1.0, row[0] * s, null, _t.belt_rate[id])


func dry_gun(id: String, at: Variant = null) -> void:
	play("kpvt_dry", at, 1.0, 0.0, null, _t.belt_rate[id])


## The loops of a BTR besides its engine, each frame: `loops` = a Dictionary of its owner (who stops them), `speed` m/s, `turn` 0..1
## = the turret drive, `rpm`, `in_it` = the own player sits in it.
func btr_loops(loops: Dictionary, at: Vector3, speed := 0.0, turn := 0.0, rpm := 0.0, in_it := false) -> void:
	var d := at.distance_to(ears())
	var roll := smoothstep(0.5, 16.0, speed)
	if roll > 0.0 and d < _t.mix.btr_roll_loop[2]:
		if not loops.get("roll"):
			loops.roll = loop("btr_roll_loop", at)
		if loops.roll:
			loops.roll.move(at)
			loops.roll.rate(0.7 + 0.35 * roll)      # a tall, heavy tyre: deeper than that of the car in the recording
			loops.roll.gain(roll)
	elif loops.get("roll"):
		loops.roll.stop()
		loops.roll = null
	if turn > (0.08 if loops.get("turret") else 0.15) and d < _t.mix.turret_loop[2]:
		if not loops.get("turret"):
			loops.turret = loop("turret_loop", at)
		if loops.turret:
			loops.turret.move(at)
			loops.turret.rate(0.6 + 0.4 * minf(1.0, turn))
			loops.turret.gain(0.4 + 0.6 * minf(1.0, turn))
	elif loops.get("turret"):
		loops.turret.stop()
		loops.turret = null
		play("turret_stop", at)
	if in_it and rpm > 0.0:
		if not loops.get("inside"):
			loops.inside = voice("btr_inside_loop", null, {"loop": true, "fade": 0.6})
		if loops.inside:
			loops.inside.rate(minf(1.8, rpm / INSIDE_RPM))
	elif loops.get("inside"):
		loops.inside.stop(0.4)
		loops.inside = null


# ---------------------------------------------------------------- steps

## The steps of a player: `move(feet, delta, crouched)` each frame.
func walker(own := false) -> Walker:
	return Walker.new(self, own)


## One step on `surface`; null = of the own player.
func step(surface: String, at: Variant = null, level := 1.0) -> void:
	foot(surface, world.player.position if at == null else at, at, level, false)


## `at` = null for the own player; `deep` = the foot is in water.
func foot(surface: String, feet: Vector3, at: Variant, level: float, deep: bool) -> void:
	var env := world.module(&"environment")
	var rain: bool = env != null and env.wet > 0.5 and surface not in ["wood", "grass"] and not indoors(feet) and not _on_loggia(feet)
	play("step_wet" if deep or rain else Walker.STEPS.get(surface, "step_concrete"), at, level)


## The floor of a loggia of house 18 is under the roof: it stays dry.
func _on_loggia(p: Vector3) -> bool:
	var k: Dictionary = world.meta.k18
	return p.y > k.floors.F1 - 0.5 and p.y < k.roof - 0.3 and Places.in_any(k.loggias, p.x, p.z)


## The surface class below the feet: the finish of the floor, else the collision.
func floor_at(feet: Vector3) -> String:
	var finish := world.floors.at(feet) if world.floors else ""
	if finish:
		return finish
	var hit := world.ray(feet + Vector3(0, 0.3, 0), feet - Vector3(0, 0.5, 0), Site.LAYER_WORLD)
	return hit.surface if hit else "plaster"


## Metres of water over a point.
func water_over(at: Vector3) -> float:
	var map := world.module(&"map")
	var deep: float = map.places.pond_depth(at.x, at.z, at.y) if map and map.places else 0.0
	var territory := world.module(&"territory")
	return maxf(deep, territory.water_depth(at)) if territory and territory.has_method("water_depth") else deep


# ---------------------------------------------------------------- each frame

func _process(delta: float) -> void:
	if world == null:
		return
	for i in range(_pending.size() - 1, -1, -1):
		_pending[i][0] -= delta
		if _pending[i][0] <= 0.0:
			var act: Callable = _pending[i][1]
			_pending.remove_at(i)
			act.call()
	var ear := ears()
	_inside_at -= delta
	if _inside_at <= 0.0:
		_inside_at = 0.1
		inside = indoors(ear)
		submerge(water_over(ear) > 0.0)
		var where := "room" if inside else "yard"
		if where != place:
			_set_place(where)
	for v: Voice in _voices.duplicate():
		if v.is_playing():
			v.step(delta, ear)
	_voices = _voices.filter(func(v: Voice) -> bool: return v.is_playing())
	_hear_step(delta)
	_weather(delta)
	_doors()
	_hiss()
	var player := world.player
	if player.active or player.keys:
		_own_steps.move(player.position, delta, player.crouched, player.on_floor, player.on_ladder)


func _hear_step(delta: float) -> void:
	deaf *= exp(-delta / DEAF_TAU)
	var bus := AudioServer.get_bus_index(&"World")
	var cut := minf(UNDER[0] if submerged else 20000.0, 20000.0 * (DEAF_CUT / 20000.0) ** deaf)
	_hear_cut = lerpf(_hear_cut, cut, 1.0 - exp(-delta / 0.03))
	_hear.cutoff_hz = _hear_cut
	AudioServer.set_bus_effect_enabled(bus, 0, _hear_cut < 18000.0)
	AudioServer.set_bus_volume_db(bus, linear_to_db(HEADROOM * (1.0 - 0.7 * deaf) * (UNDER[1] if submerged else 1.0)))
	_hum.volume_db = move_toward(_hum.volume_db, linear_to_db(_t.mix.under_loop[0]) if submerged else -80.0, 600.0 * delta)


## The rain and the sounds of the open air: dull and low in a house.
func _weather(delta: float) -> void:
	var env := world.module(&"environment")
	var rain: float = env.rain if env and env.get("rain") != null else 0.0
	var k := 1.0 - exp(-delta / 0.4)
	_rain_mix = lerpf(_rain_mix, (0.65 + rain) * _t.mix.rain_loop[0] if rain > 0.0 else 0.0, k)
	_rain.volume_db = linear_to_db(maxf(0.0001, _rain_mix))
	_rain.stream_paused = _rain_mix < 0.001
	outdoor_wet = lerpf(outdoor_wet, 0.15 if inside else 1.0, k)
	var bus := AudioServer.get_bus_index(&"Outside")
	_out.cutoff_hz = lerpf(_out.cutoff_hz, OUT_INDOORS[1] if inside else 20000.0, k)
	AudioServer.set_bus_effect_enabled(bus, 0, _out.cutoff_hz < 18000.0)
	AudioServer.set_bus_volume_db(bus, lerpf(AudioServer.get_bus_volume_db(bus), linear_to_db(OUT_INDOORS[0]) if inside else 0.0, k))


## The latch at the start of the opening and at the end of the closing.
func _doors() -> void:
	var doors := world.site.doors
	if _angles.size() != doors.size():
		_angles.resize(doors.size())
		for d in doors:
			_angles[d.index] = d.angle
		return
	for i: int in world.site.moved:
		var d := doors[i]
		if d.angle == _angles[i]:
			continue
		if not world.site.moved[i] and (_angles[i] == 0.0 or d.angle == 0.0):
			var at := d.closed.origin + Vector3(0, 1, 0)
			var heavy := 1.0 if d.kind in ["entrance", "basement", "garage", "lift"] else 0.7
			if d.angle == 0.0:
				play("door_close", at, heavy)
			else:
				play("door_open", at, heavy)
				if randf() < 0.4:
					play("door_creak", at, heavy, 0.1)
		_angles[i] = d.angle
	world.site.moved.clear()


func _hiss() -> void:
	for h in _hisses:
		var on: bool = h.at.distance_to(ears()) < _t.mix.smoke_loop[2]
		if on and h.voice == null:
			h.voice = voice("smoke_loop", h.at, {"loop": true, "fade": 1.5})
		elif not on and h.voice:
			h.voice.stop(0.3)
			h.voice = null
	_hisses = _hisses.filter(func(h: Hiss) -> bool: return not h.done)
