class_name MenuSound
extends Node
## The sound behind the first page in a run without a page (the app): quiet wind, and a shot far away now and then. It is
## web/src/menuSound.js for the mixer of Godot, with the numbers of graph.json. The sound graph of the game (godot_sound.gd)
## begins only with the world, so this one is small and its own. The app needs no click before it sounds.

var _n: Dictionary = (load("res://audio/graph.json") as JSON).data.menu
var _volume := 0.0               ## the goal; 0 = no sound
var _level := 0.0                ## as it is now
var _tau := 1.0
var _turn := 0                   ## of the players: files that come for older ones are not played
var _buses: Array[StringName] = []
var _pan: AudioEffectPanner
var _wind: AudioStreamPlayer
var _shot: AudioStreamPlayer
var _shots: Array[AudioStream] = []
var _pause := INF
var _ends := INF
var _thread: Thread


## 0 = no sound: the game runs, or the player wants none.
func front(to: float) -> void:
	_volume = to
	if to <= 0.0:
		if is_on() and _ends == INF:
			_tau = _n.fade / 4.0
			_ends = _n.fade
	elif is_on():
		_tau = 0.1
		_ends = INF
	else:
		_begin()


## For tests: are there buses and players?
func is_on() -> bool:
	return not _buses.is_empty()


func _begin() -> void:
	for title: String in ["Menu", "Menu shot"]:
		var i := AudioServer.bus_count
		AudioServer.add_bus()
		AudioServer.set_bus_name(i, "K16 " + title)
		AudioServer.set_bus_send(i, _buses[0] if _buses else &"Master")
		_buses.append(StringName(AudioServer.get_bus_name(i)))
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(_buses[0]), 0.0)
	_pan = AudioEffectPanner.new()
	AudioServer.add_bus_effect(AudioServer.get_bus_index(_buses[1]), _pan)
	_wind = AudioStreamPlayer.new()
	_wind.bus = _buses[0]
	_wind.volume_linear = _n.wind
	add_child(_wind)
	_shot = AudioStreamPlayer.new()
	_shot.bus = _buses[1]
	add_child(_shot)
	_level = 0.0
	_tau = _n.fade
	_ends = INF
	_pause = INF
	_turn += 1
	if _thread:
		_thread.wait_to_finish()
	_thread = Thread.new()
	_thread.start(_read.bind(_turn))
	set_process(true)


## The other thread.
func _read(turn: int) -> void:
	var dir := Helper.root().path_join("build/raw/sfx")
	var got: Array[AudioStream] = []
	for title: String in ["wind_loop"] + Array(_n.shots):
		var file := dir.path_join(title + ".ogg")
		got.append(AudioStreamOggVorbis.load_from_file(file) if FileAccess.file_exists(file) else null)
	_came.call_deferred(turn, got)


func _came(turn: int, got: Array[AudioStream]) -> void:
	if turn != _turn or not is_on():      # the game began meanwhile
		return
	if got.has(null):
		push_warning("menu sound: a file is not there")      # the menu is only silent
		return
	(got[0] as AudioStreamOggVorbis).loop = true
	_wind.stream = got[0]
	_wind.play()
	_shots = got.slice(1)
	_pause = randf_range(_n.pause[0], _n.pause[1])


func _process(delta: float) -> void:
	if not is_on():
		set_process(false)
		return
	_level += (_volume - _level) * (1.0 - exp(-delta / _tau))
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(_buses[0]), _level)
	_ends -= delta
	if _ends <= 0.0:
		_end()
		return
	_pause -= delta
	if _pause <= 0.0 and _volume > 0.0:
		_pause = randf_range(_n.pause[0], _n.pause[1])
		var turn := 0.25 * PI * (1.0 + randf_range(_n.pan[0], _n.pan[1]))
		var sides := GodotSound.panned(cos(turn), sin(turn))
		_pan.pan = sides.y
		_shot.stream = _shots.pick_random()
		_shot.pitch_scale = randf_range(_n.rate[0], _n.rate[1])
		_shot.volume_linear = sides.x * randf_range(_n.shot[0], _n.shot[1])
		_shot.play()


func _end() -> void:
	_wind.queue_free()
	_shot.queue_free()
	for i in range(_buses.size() - 1, -1, -1):
		AudioServer.remove_bus(AudioServer.get_bus_index(_buses[i]))
	_buses.clear()
	_shots.clear()
	_ends = INF


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _thread:
		_thread.wait_to_finish()
		_thread = null


func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()
		_thread = null
	if is_on():
		_end()
