extends RefCounted
## An ambush from the first fog to its end, the fog itself, the engine that misses; the HUD of the raids.

const FRAME := 1.0 / 60.0

class Net extends Node:
	signal event(ev: Dictionary)
	signal closed(reason: String)
	var my_id := 1
	var seated := false
	var device := false

class Air extends Node:
	var night := 1.0
	var fog_color := Vector3(0.1, 0.1, 0.1)
	var bank := []

	func set_bank(at: Vector3, radius: float, color: Vector3, density: float) -> void:
		bank = [at, radius, color, density]

class Tone extends RefCounted:
	var stopped := false

	func set_mix(_k: float) -> void:
		pass

	func stop(_fade := 0.0) -> void:
		stopped = true

class Audio extends Node:
	var played: Array[String] = []
	var loops: Array[String] = []

	func has(_name: String) -> bool:
		return true

	func play(sound: String, _at: Variant = null, _volume := 1.0, _delay := 0.0, _more: Variant = null, _rate := 1.0) -> void:
		played.append(sound)

	func voice(sound: String, _at: Variant = null, _more := {}) -> Tone:
		loops.append(sound)
		return Tone.new()

	func load_siege() -> void:
		pass

class Hud extends Node:
	var titles: Array[String] = []

	func title(text: String, _mood := "", _sub := "") -> void:
		titles.append(text)

class Horde extends RefCounted:
	var ready_to_draw := false

	func load_models() -> void:
		pass

class Zombies extends Node:
	var horde := Horde.new()
	var lit := 0
	var lures := true

	func light_lamp() -> void:
		lit += 1

	func daze(_k: float) -> void:
		pass

	func lured() -> bool:
		return lures

var t: Object
var _world: World
var _net := Net.new()
var _air := Air.new()
var _audio := Audio.new()
var _hud := Hud.new()
var _zombies := Zombies.new()
var _ambush: Node


func _start() -> void:
	if _world:
		return
	_world = World.new()
	(t as SceneTree).root.add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	camera.make_current()
	_ambush = load("res://ambush/ambush.gd").new()
	for row: Array in [[&"net", _net], [&"environment", _air], [&"audio", _audio], [&"hud", _hud], [&"zombies", _zombies], [&"ambush", _ambush]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	_ambush.setup(_world)
	_ambush.set_process(false)
	await (t as SceneTree).process_frame


func _tell(ev: Dictionary) -> void:
	_net.event.emit(JSON.parse_string(JSON.stringify(ev)))


func _run(seconds: float) -> void:
	for i in int(seconds / FRAME):
		_ambush._process(FRAME)


func _phase(phase: String, more := {}) -> Dictionary:
	return {"t": "ambush", "id": 3, "k": 3, "p": [0, 0, 10], "r": 30, "phase": phase}.merged(more, true)


func test_an_ambush_from_the_fog_to_the_morning() -> bool:
	await _start()
	_tell({"t": "welcome", "id": 1})
	_tell(_phase("omen"))
	_run(4.5)
	t.check(_air.bank[3] > 0.05 and _air.bank[3] < 0.12, "the fog grows in 9 s: %.3f" % _air.bank[3])
	t.equal([_audio.played.has("amb_crows"), _zombies.lit], [true, 1], "the crows go up, the lamp goes on")
	_run(5.0)
	t.check(absf(_air.bank[3] - 0.17) < 0.001, "then it is as thick as before a wall: %.3f" % _air.bank[3])
	t.check(_audio.loops.has("amb_fog_loop") and _audio.loops.has("amb_lure_loop"), "the voice of the fog, a woman weeps: %s" % [_audio.loops])
	t.equal(_ambush.map_marks().size(), 1, "the map has the fog")
	t.check(_ambush.inside > 0.9, "the player is in it")
	t.equal(_ambush.chokes, false, "no engine on foot")
	_net.seated = true
	var missed := 0
	for i in 1200:
		_ambush._process(FRAME)
		missed += int(_ambush.chokes)
	_net.seated = false
	t.check(missed > 40 and missed < 240 and _audio.played.has("amb_engine"), "the engine misses for %d of 1200 frames" % missed)
	_tell(_phase("howl", {"from": 1.5}))
	t.equal(_audio.played.count("amb_howl"), 2, "a howl and its answer")
	_tell(_phase("fight", {"left": 12}))
	t.equal(_hud.titles, [I18n.text("amb.title")] as Array[String], "the title")
	_zombies.lures = false
	_run(0.1)
	t.equal(_ambush._weep, null, "she does not weep now")
	_tell(_phase("end", {"won": true}))
	t.equal(_hud.titles[-1], I18n.text("amb.won"), "over")
	_run(8.0)
	t.equal([_ambush.all.size(), _air.bank[3], _ambush.inside], [0, 0.0, 0.0], "the fog is gone in 7 s")
	return true


## The ambush that a real server of protocol 17 played for a bot (tests/data/proto17.json).
func test_a_recorded_ambush() -> bool:
	await _start()
	_hud.titles.clear()
	_world.player.position = Vector3(490, 2, 640)
	var phases: Array[String] = []
	for ev: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/proto17.json")).ambush:
		_net.event.emit(ev)
		_run(1.0)
		if ev.t == "ambush":
			phases.append(ev.phase)
			var bank: Array = _ambush.stats().banks[0]
			t.equal([bank[1], bank[2]], [3, ev.phase], "the phase %s" % ev.phase)
	t.equal(phases, ["omen", "howl", "fight", "end"] as Array[String], "all phases")
	t.equal(_hud.titles, [I18n.text("amb.title"), I18n.text("amb.won")] as Array[String], "the titles")
	_run(8.0)
	t.equal(_ambush.all.size(), 0, "it is over")
	_world.player.position = Vector3.ZERO
	return true


func test_an_ambush_of_others_far_away_is_silent() -> bool:
	await _start()
	_audio.played.clear()
	_hud.titles.clear()
	_tell({"t": "welcome", "id": 1, "ambush": [_phase("fight", {"id": 4, "p": [500, 0, 0]})]})
	_tell(_phase("omen", {"id": 5, "p": [400, 0, 0]}))
	_tell(_phase("fight", {"id": 5, "p": [400, 0, 0]}))
	_run(1.0)
	t.equal([_audio.played.size(), _hud.titles.size(), _ambush.inside], [0, 0, 0.0], "no sound, no title")
	t.check(_ambush.map_marks().size() == 2, "both are on the map")
	_net.closed.emit("")
	t.equal(_ambush.all.size(), 0, "the link is gone")
	_world.free()
	return true


func test_two_raids_and_a_siege_of_others() -> bool:
	var hud := SiegeHud.new()
	(t as SceneTree).root.add_child(hud)
	hud.show_raid({"id": 1, "p": [0, 0, -50], "left": 20.0, "n": 6})
	hud.show_raid({"id": 2, "p": [50, 0, 0], "left": 30.0, "n": 6})
	hud.show_raid({"id": 1, "p": [0, 0, -50], "left": 18.0, "n": 6})
	hud.tick(1.0, Vector3.ZERO, 0.0, true)
	t.equal([hud.raids.size(), hud.visible], [2, true], "two raids at once")
	t.check(hud._angles.size() == 2 and hud._angles.any(func(a: float) -> bool: return absf(a) < 0.01) and hud._angles.any(func(a: float) -> bool: return absf(a - PI / 2.0) < 0.01), "one from ahead, one from the right: %s" % [hud._angles])
	hud.show_raid({"id": 1, "p": [0, 0, -50], "left": 0.0, "n": 6})
	hud.show_raid({"id": 2, "p": [50, 0, 0], "left": 0.0, "n": 6})
	t.check(not hud.visible, "they are here: no countdown")
	hud.show_state({"st": "wave", "wave": 1, "waves": 10, "left": 5, "total": 9, "lives": 3})
	hud.tick(0.1, Vector3.ZERO, 0.0, false)
	t.check(not hud.visible, "the siege of others does not show")
	hud.tick(0.1, Vector3.ZERO, 0.0, true)
	t.check(hud.visible, "the own one does")
	hud.free()
	return true
