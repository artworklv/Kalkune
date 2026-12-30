class_name Voice
extends RefCounted
## One sound that stays: a loop that moves (`Audio.loop`) or a voice of the place (`Audio.voice`). web/src/audio.js has its nodes,
## game/audio/godot_sound.gd its player and bus in the app.

const LOOK := 0.2                ## s: the next look for a wall between a moving loop and the ears

var id := 0                      ## of the page or of `GodotSound`; 0 = no sound
var title: String
var stopped := false
var moves := false               ## a loop of an engine or a rocket: a wall can come between it and the ears
var wall := false

var _audio: Node
var _page: Object                ## web/src/audio.js, or `GodotSound`
var _look_at := 0
var _rate := NAN
var _volume := NAN
var _mixed := 1.0
var part := 1.0                  ## of the volume: the place is hushed


func _init(audio: Node, page: Object, name: String) -> void:
	_audio = audio
	_page = page
	title = name


func is_playing() -> bool:
	return not stopped


## The volume (a part of the mix volume) and the cut-off, reached in about `s` s.
func set_mix(volume: float, cut := 0.0, s := 0.5) -> void:
	_mixed = volume
	if _page:
		_page.mix(id, volume * part, cut, s)


## Only the part `to` of its volume for now, in `s` s.
func quiet(to: float, s: float) -> void:
	if part != to:
		part = to
		set_mix(_mixed, 0.0, s)


func gain(volume: float) -> void:
	if volume != _volume:
		_volume = volume
		set_mix(volume)


func rate(value: float) -> void:
	if _page and value != _rate:
		_rate = value
		_page.rate(id, value)


## A new place; a voice reaches it in about `s` s, a loop at once.
func move(to: Vector3, s := 1.0) -> void:
	if _page == null:
		return
	_page.move(id, to.x, to.y, to.z, s)
	var now := Time.get_ticks_msec()
	if moves and now >= _look_at:
		_look_at = now + int(LOOK * 1000.0)
		var hidden: bool = _audio.behind_wall(to, to.distance_to(_audio.ears()))
		if hidden != wall:
			wall = hidden
			_page.wall(id, hidden)


func stop(fade := 0.5) -> void:
	if stopped:
		return
	stopped = true
	if _page:
		_page.stop(id, fade)
