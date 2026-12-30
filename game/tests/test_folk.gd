extends RefCounted
## The survivors: they stand on the ground of this page, shoot, fall, are lifted, follow, die; the signal rockets; a call for
## help, an ambush and a journey as the server of protocol 17 sent them (tests/data/proto17.json).

const FRAME := 1.0 / 60.0

class Net extends Node:
	signal event(ev: Dictionary)
	signal snapshot(data: PackedByteArray)
	signal closed(reason: String)
	signal mode_changed(mode: String, problem: String)
	var my_id := 1
	var mode := "play"
	var alive := true
	var seated := false
	var welcome := {}
	var player_name := "me"
	var look := 0
	var weapon := 255
	var kit := {}
	var lean := false
	var time := INF
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

class Zombies extends Node:
	var all: Dictionary[int, Zombie] = {}

	func fight() -> Dictionary:
		return {"st": "idle"}

	func hit(_from: Vector3, _to: Vector3) -> Dictionary:
		return get_meta("hit", {})

class Audio extends Node:
	var played: Array[String] = []
	var shots: Array[int] = []

	func has(_name: String) -> bool:
		return true

	func play(sound: String, _at: Variant = null, _volume := 1.0, _delay := 0.0, _more: Variant = null, _rate := 1.0) -> void:
		played.append(sound)

	func shot(w: int, _at: Variant = null) -> void:
		shots.append(w)

	func impact(_kind: String, _at: Variant = null) -> void:
		pass

	func load_siege() -> void:
		pass

class Hud extends Node:
	var notes: Array = []
	var lines: Array = []
	var offers: Array = []

	func note(parts: Array, _words := "") -> void:
		notes.append(parts)

	func feed(parts: Array) -> void:
		lines.append(parts)

	func offer(action: StringName, _pic: String, _cls: String, text: String) -> void:
		offers.append([action, text])

## A car that stands at 20 m and looks to −z.
class Vehicles extends Node:
	func has_vehicle(c: int) -> bool:
		return c == 2

	func pose(_c: int) -> Transform3D:
		return Transform3D(Basis.IDENTITY, Vector3(20, 0, 0))

	func kind(_c: int) -> int:
		return 0

	func flood(_c: int) -> float:
		return 0.0

	func facing(_c: int, _s: int, _lean := false) -> float:
		return 0.0

	func seat_pose(_c: int, s: int, _leans: bool) -> Transform3D:
		return Transform3D(Basis.IDENTITY, Vector3(20.0 + 0.36 * Ride.side_of(s), 0.55, 0.1))

	func foot_points(_c: int, _s: int) -> Array[Vector3]:
		return [Vector3(20.2, 0.25, -0.6), Vector3(20.4, 0.25, -0.6)]

var t: Object
var room: Node                   ## the parent of the world, null = the root
var _world: World
var _net: Net
var _audio: Audio
var _hud: Hud
var _folk: Node
var _people: Node
var _zombies: Zombies


func _start() -> void:
	if _world:
		return
	var tree: SceneTree = t
	_world = World.new()
	(room if room else tree.root).add_child(_world)
	_world.site = Site.new()
	_world.add_child(_world.site)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	camera.make_current()
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(300, 1, 300)
	shape.position.y = -0.5
	ground.add_child(shape)
	_world.add_child(ground)
	_net = Net.new()
	_audio = Audio.new()
	_hud = Hud.new()
	_zombies = Zombies.new()
	for row: Array in [[&"net", _net], [&"audio", _audio], [&"hud", _hud], [&"zombies", _zombies]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
	var players: Node = load("res://players/players.gd").new()
	_folk = load("res://folk/folk.gd").new()
	_people = load("res://people/people.gd").new()
	for row: Array in [[&"players", players], [&"folk", _folk], [&"people", _people]]:
		_world.modules[row[0]] = row[1]
		_world.add_child(row[1])
		await row[1].setup(_world)
	_folk.set_process(false)
	_people.set_process(false)
	await tree.physics_frame
	await tree.physics_frame


func _tell(ev: Dictionary) -> void:
	_net.event.emit(JSON.parse_string(JSON.stringify(ev)))


func _run(seconds: float) -> void:
	for i in int(seconds / FRAME):
		_folk._process(FRAME)


func _one(more := {}) -> Dictionary:
	return {"id": 60001, "name": "Ruta", "look": 8, "w": 9, "p": [4, 2.5, -3], "yaw": 1.0, "hp": 90, "max": 90, "st": "shoot", "quest": 7}.merged(more, true)


func test_a_survivor_shoots_falls_is_lifted_and_dies() -> bool:
	await _start()
	_tell({"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": [_one()]})
	_run(0.2)
	var n: Survivor = _folk.all[60001]
	t.check(n.actor != null, "he has a body near the player")
	t.check(absf(n.position.y) < 0.01, "the server had 2.5 m, the ground of this page is at 0: %.2f" % n.position.y)
	t.equal([_folk.name_of(60001), _folk.prey(60001).folk, _folk.prey(60001).eye], ["Ruta", true, 1.3], "the zombies find him")
	t.equal(_folk.use_at(n.position), {}, "nothing to do while he shoots")
	var z := Zombie.new({"id": 5, "k": 0, "v": 0, "p": [4, 0, -12], "yaw": 0, "hp": 100, "max": 100, "lost": 0, "how": 0, "own": 1})
	_zombies.all[5] = z
	z.draw = Vector3(4, 0, -12)
	_tell({"t": "fshot", "f": 60001, "z": 5, "hit": 2})
	t.equal(_audio.shots, [9] as Array[int], "his gun is heard")
	t.equal(_folk._tracers.size(), 1, "and seen")
	_run(1.0)
	t.equal(_folk._tracers.size(), 0, "for a moment")
	t.check(absf(n._yaw) < 0.1, "he looks at the zombie: %.2f" % n._yaw)
	_tell({"t": "fhurt", "f": 60001, "hp": 30})
	t.equal(n.hp, 30.0, "a hit")
	# down: a held key lifts him
	_audio.played.clear()
	_tell({"t": "folk", "list": [_one({"st": "down", "hp": 0, "left": 60})]})
	t.check(_audio.played.has("call_pain_f") or _audio.played.has("call_pain_m"), "he screams: %s" % [_audio.played])
	t.equal(_hud.notes.size(), 1, "the line in the feed")
	t.equal([_folk.wounded().size(), _folk.prey(60001).eye], [1, 0.3], "the mark over him; the dead see him low")
	var u: Dictionary = _folk.use_at(n.position + Vector3(1, 0, 0))
	t.equal([u.get("text"), u.get("hold"), u.get("event")], ["call.lift", 4.0, {"t": "lift", "f": 60001}], "the key holds 4 s")
	t.equal(_folk.use_at(n.position + Vector3(4, 0, 0)), {}, "too far")
	# another one stands nearer, listed before him and after him
	for id: int in [60000, 60002]:
		_tell({"t": "folk", "list": [_one({"id": id, "st": "help", "quest": 0, "p": [4 + 1.9, 2.5, -3]})]})
		var both: Dictionary = _folk.use_at(n.position + Vector3(1.8, 0, 0))
		t.equal([both.get("text"), both.get("rank")], ["call.lift", UseKey.WOUNDED], "the wounded one goes first")
		_tell({"t": "fgone", "f": id, "why": "away"})
	_audio.played.clear()
	_tell({"t": "folk", "list": [_one({"st": "down", "hp": 0, "left": 40})]})
	t.equal(_audio.played, [] as Array[String], "news of him while he lies: no word")
	# up again, he walks after a player
	_tell({"t": "folk", "list": [_one({"st": "follow", "hp": 45, "lead": 1})]})
	_tell({"t": "fmove", "f": [[60001, 8, 2.5, -3, 0]]})
	t.check(_audio.played.has("call_relief_f") or _audio.played.has("call_relief_m"), "he is glad to stand")
	_run(1.5)
	t.check(absf(n.position.x - 8.0) < 0.05 and absf(n.position.y) < 0.01, "he follows on the ground: %s" % n.position)
	_tell({"t": "fgone", "f": 60001, "why": "dead"})
	t.equal([n.state, _folk.prey(60001)], ["dead", null], "the dead leave him")
	_run(10.0)
	t.check(_folk.all.has(60001), "his body lies")
	_run(16.0)
	t.check(not _folk.all.has(60001), "25 s")
	return true


## The server turns him, waits 0.25 s and shoots (`folk_fight`): then the barrel is on the way of the round.
func test_the_barrel_of_a_survivor_is_on_the_way_of_his_round() -> bool:
	await _start()
	_tell({"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": [_one({"p": [0, 0, 0], "yaw": 0}), _one({"id": 60002, "p": [3, 0, 0], "yaw": 0, "w": 1})]})
	for i in 200:                          # until the files of the guns are here
		_run(0.05)
		if _folk.all[60001].actor.has_model() and _folk.all[60002].actor.has_model():
			break
		await (t as SceneTree).process_frame
	_world.player.position = Vector3(0, 12, 0)      # no streak shows near a player
	var places: Array[Vector3] = []
	for far: float in [5.0, 10.0, 25.0]:
		for up: float in [-0.35, 0.0, 0.3]:
			places.append(Vector3(0, up * far, -far).rotated(Vector3.UP, places.size() * 1.3))
	places.append_array([Vector3(0, -30, -100), Vector3(-200, 20, 0), Vector3(0, 0, 200)])
	for id: int in [60001, 60002]:         # one kneels, one stands
		seed(id)                           # the same chances in each run
		var n: Survivor = _folk.all[id]
		for i in places.size():
			_zombies.all.clear()
			var at := n.position + places[i]
			var z := Zombie.new({"id": 5, "k": 0, "v": 0, "p": [at.x, at.y, at.z], "yaw": 0, "hp": 100, "max": 100, "lost": 0, "how": 0, "own": 1})
			_zombies.all[5] = z
			var title := "%s at %s" % ["kneels" if n._st.crouched else "stands", places[i]]
			_tell({"t": "fmove", "f": [[id, n.position.x, 0, n.position.z, atan2(-places[i].x, -places[i].z)]]})
			var was := n.actor.muzzle_way()
			var most := 0.0
			for k in 15:
				_run(FRAME * 1.01)
				most = maxf(most, rad_to_deg(was.angle_to(n.actor.muzzle_way())))
				was = n.actor.muzzle_way()
			t.check(most < 24.0, "%s: no jump to the target: %.1f° in a frame" % [title, most])
			for round in 3:
				if places[i].length() > 32.0 and round == 0:
					_tell({"t": "fshot", "f": id, "z": 5, "hit": 1})      # the page finds only what the server lets him see
					_run(0.4)
				_folk._tracers.clear()
				var barrel := n.actor.muzzle_way()
				_tell({"t": "fshot", "f": id, "z": 5, "hit": round})
				var line: Array = _folk._tracers[0]
				var off := rad_to_deg(barrel.angle_to(line[0].direction_to(line[1])))
				# he aims at the chest and hits a point of chance in the body: from 5 m this is more than 5°
				t.check(off < maxf(5.0, rad_to_deg(atan(0.5 / places[i].length())) + 1.5), "%s, round %d: the barrel is %.3f° beside it" % [title, round, off])
				_run(0.6)
	_zombies.all.clear()
	return true


func test_a_survivor_rides_in_a_car_and_gets_out() -> bool:
	await _start()
	var car := Vehicles.new()
	_world.modules[&"vehicles"] = car
	_tell({"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": [_one({"st": "follow", "p": [18, 0, 0]})]})
	_run(0.2)
	_tell({"t": "folk", "list": [_one({"st": "ride", "p": [18, 0, 0], "car": [2, 1]})]})
	_run(0.2)
	var n: Survivor = _folk.all[60001]
	t.check(n.position.distance_to(Vector3(20.36, 0.55, 0.1)) < 0.01 and n.actor != null, "he sits beside the driver: %s" % n.position)
	t.equal([_folk.prey(60001), _folk.use_at(n.position)], [null, {}], "the dead lose him, no key does something")
	_tell({"t": "folk", "list": [_one({"st": "follow", "p": [22, 1, 0]})]})
	_run(0.2)
	t.check(Vector2(n.position.x - 22.0, n.position.z).length() < 0.01 and absf(n.position.y) < 0.01, "he stands beside the car: %s" % n.position)
	_world.modules.erase(&"vehicles")
	car.free()
	return true


func test_who_is_far_has_no_body() -> bool:
	await _start()
	_tell({"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": [_one({"p": [900, 3, 0]})]})
	_run(0.1)
	var n: Survivor = _folk.all[60001]
	t.equal([n.actor, n.position], [null, Vector3(900, 3, 0)], "he is where the server has him")
	_tell({"t": "fgone", "f": 60001, "why": "gone"})
	t.equal(_folk.all.size(), 0, "gone")
	return true


func test_a_helper_and_a_signal_rocket() -> bool:
	await _start()
	_tell({"t": "welcome", "id": 1, "players": [], "npcs": [], "quests": [], "crates": [], "folk": [_one({"st": "stand", "quest": null, "p": [1, 0, 0]})]})
	_run(0.1)
	t.equal(_folk.use_at(Vector3.ZERO).get("event"), {"t": "greet", "f": 60001}, "a word with one who helps at the house")
	# one without a gun and without a mission: he stands in the yard where the server has him
	_tell({"t": "folk", "list": [_one({"id": 60002, "name": "Anna", "w": 255, "st": "stand", "quest": null, "p": [-3, 2, 5]})]})
	_run(0.2)
	var calm: Survivor = _folk.all[60002]
	t.check(calm.actor != null and not calm.actor.has_model() and calm.position.is_equal_approx(Vector3(-3, 0, 5)), "a person without a gun stands on the ground: %s" % calm.position)
	t.check(not calm._st.prone and not calm._st.crouched and _folk.use_at(calm.position).get("text") == "call.greet", "upright, with a word for him")
	_tell({"t": "fgone", "f": 60002, "why": "gone"})
	_audio.played.clear()
	_tell({"t": "flare", "p": [100, 0, 0]})
	t.equal(_audio.played, ["call_flare"] as Array[String], "the pop")
	_run(2.7)
	var f = _folk._flares[0]
	t.check(f.node.position.y > 68.0, "70 m up: %.1f" % f.node.position.y)
	_run(5.0)
	t.check(f.node.position.y < 55.0 and f.node.position.y > 40.0, "it comes down slowly: %.1f" % f.node.position.y)
	_run(6.0)
	t.equal(_folk._flares.size(), 0, "13 s")
	return true


## All events of three scenes of a real server, in their order: no error, and at each moment the page has the survivors of the server.
func test_recorded_scenes_of_the_server() -> bool:
	await _start()
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/proto17.json"))
	for scene: String in data:
		var there: Dictionary[int, bool] = {}
		var seen: Dictionary[String, bool] = {}
		var wrong := 0
		var last := {}
		for ev: Dictionary in data[scene]:
			seen[ev.t] = true
			_net.event.emit(ev)
			match ev.t:
				"welcome":
					there.clear()
				"folk":
					for e: Dictionary in ev.list:
						there[int(e.id)] = true
				"fgone":
					there.erase(int(ev.f))
				"quest":
					last = ev.q
			_folk._process(FRAME)
			_people._process(FRAME)
			for id in there:
				if not _folk.all.has(id):
					wrong += 1
			for id: int in _folk.all:
				if not there.has(id) and _folk.all[id].state != "dead":
					wrong += 1
		t.equal(wrong, 0, "%s: the survivors of the server" % scene)
		if last:
			t.check(_people.quests.list.has(int(last.id)) or _people.quests.list.is_empty(), "%s: the quest" % scene)
		if scene == "call":
			for kind: String in ["welcome", "quest", "folk", "say", "ztgt", "fshot", "fhurt", "fgone", "qend"]:
				t.check(seen.has(kind), "the call has %s" % kind)
	_folk.clear()
	_world.free()
	return true
