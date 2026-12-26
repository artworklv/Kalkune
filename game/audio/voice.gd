class_name Voice
extends RefCounted
## One sound that plays: a dry player at its place and a wet one into the reverb of the place of the ears, which falls off
## slower, so a far sound is mostly echo. The air takes the high tones with the distance, a wall muffles it.

const SOUND_SPEED := 343.0
const AIR := 200.0               ## m: the cut-off falls by e for each AIR m
const AIR_MIN := 500.0           ## Hz
const OCC_CUT := 700.0           ## Hz: the cut-off and the volume of a sound behind a wall
const OCC_GAIN := 0.45
const DOPPLER_MAX := 0.5         ## the pitch of a moving loop stays in 0.67 .. 2
const SHELF := -40.0             ## dB over the cut-off

var title: String
var at: Vector3
var placed: bool                 ## false = a sound of the own player: no direction
var outdoor := false
var stopped := false
var loops := false

var _audio: Node
var _dry: Node                   ## AudioStreamPlayer3D or AudioStreamPlayer
var _wet: AudioStreamPlayer
var _gain := 1.0                 ## of the mix table
var _ref := 1.0
var _far := 1.0
var _volume := 1.0               ## a part of the mix volume, and where it goes
var _goal := 1.0
var _pace := 0.0                 ## 1/s
var _cut := 20000.0
var _cut_goal := 20000.0
var _rate := 1.0
var _wall := false
var _wall_at := 0.0              ## s: the next look for a wall
var _to := Vector3.ZERO
var _from := Vector3.ZERO
var _sweep := 0.0                ## s of the way from `at` to its end; 0 = none
var _age := 0.0
var _move_to := Vector3.ZERO
var _move_pace := 0.0
var _distance := -1.0
var _free := false               ## the rate of the owner without the Doppler shift


func is_playing() -> bool:
	return _dry != null


## The volume (a part of the mix volume) and the cut-off, reached in about `s` s.
func set_mix(volume: float, cut := -1.0, s := 0.5) -> void:
	_goal = volume
	_pace = 3.0 / maxf(0.01, s)
	if cut > 0.0:
		_cut_goal = cut


func gain(volume: float) -> void:
	set_mix(volume, -1.0, 0.15)


func rate(value: float) -> void:
	_rate = value


## A new place; in `s` s when it is given.
func move(to: Vector3, s := 0.0) -> void:
	_move_to = to
	_move_pace = 3.0 / s if s > 0.0 else 0.0
	if s <= 0.0:
		at = to


func stop(fade := 0.3) -> void:
	if stopped:
		return
	stopped = true
	_goal = 0.0
	_pace = 3.0 / maxf(0.03, fade)


## Each frame, by the module.
func step(delta: float, ears: Vector3) -> void:
	_age += delta
	if _sweep > 0.0:
		at = _from.lerp(_to, minf(1.0, _age / _sweep))
	elif _move_pace > 0.0:
		at = at.lerp(_move_to, 1.0 - exp(-_move_pace * delta))
	if _pace > 0.0:
		var k := 1.0 - exp(-_pace * delta)
		_volume = lerpf(_volume, _goal, k)
		_cut = lerpf(_cut, _cut_goal, k)
	if stopped and _volume < 0.004:
		_audio.release(self)
		return
	if not is_instance_valid(_dry) or not _dry.playing:
		_audio.release(self)
		return
	_apply(delta, ears)


func _apply(delta: float, ears: Vector3) -> void:
	var level := _gain * _volume
	if not placed:
		_dry.volume_db = linear_to_db(maxf(0.0001, level))
		if loops:
			_dry.pitch_scale = maxf(0.05, _rate)
		return
	var d := at.distance_to(ears)
	var pitch := _rate
	if loops and not outdoor and _distance >= 0.0 and delta > 0.0:
		pitch *= clampf(1.0 - clampf((d - _distance) / delta / SOUND_SPEED, -DOPPLER_MAX * 2.0, DOPPLER_MAX), 0.5, 2.0)
	_distance = d
	_wall_at -= delta
	if _wall_at <= 0.0:
		_wall_at = 0.2
		_wall = _audio.behind_wall(at, d)
	var cut := minf(_cut, maxf(AIR_MIN, 20000.0 * exp(-d / AIR)))
	if _wall and not outdoor:
		level *= OCC_GAIN
		cut = minf(cut, OCC_CUT)
	if d > _far:
		level = 0.0
	var db := linear_to_db(maxf(0.0001, level))
	var dry := _dry as AudioStreamPlayer3D
	dry.global_position = at
	dry.volume_db = db
	dry.max_db = db
	dry.attenuation_filter_cutoff_hz = cut
	# the engine scales the filter by 1 − volume at the ears: the filter here does not count with the volume
	dry.attenuation_filter_db = maxf(-80.0, SHELF / maxf(0.05, 1.0 - minf(1.0, level * _ref / maxf(_ref, d)))) if cut < 18000.0 else 0.0
	if loops:
		dry.pitch_scale = maxf(0.05, pitch)
	if _wet:
		var send: float = _audio.wet * _ref / (_ref + 0.3 * d) * (_audio.outdoor_wet if outdoor else 1.0)
		_wet.volume_db = linear_to_db(maxf(0.0001, level * send * minf(1.0, 0.25 + cut / 8000.0)))
		_wet.pitch_scale = dry.pitch_scale
