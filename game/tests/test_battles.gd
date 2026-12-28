extends RefCounted
## The battles far away (#155): the places of the figures are those of the server, the list of events has the numbers of the step, and
## what a page shows depends only on the clock of the server.

const Ground := preload("res://tests/front_ground.gd")
const FRAME := 1.0 / 60.0

class Net extends Node:
	signal event(ev: Dictionary)
	signal closed(reason: String)
	var time := INF
	var ping := 0.0

class Audio extends Node:
	var heard: Array[Array] = []         ## [title, its time, volume, hidden]
	var net: Net

	func far(title: String, _at: Vector3, volume: float, hidden := false, _rate := 1.0) -> void:
		heard.append([title, net.time, volume, hidden])

	var loops: Array[Loop] = []

	func voice(_title: String, _at: Variant, _more: Dictionary) -> Object:
		loops.append(Loop.new())
		return loops[-1]

	func load_siege() -> void:
		pass

	func shot(w: int, at: Vector3) -> void:
		heard.append(["gun %d" % w, net.time, 0.0, false, at])

class Zombies extends Node:
	var all: Dictionary[int, Zombie] = {}

class Loop extends RefCounted:
	var stopped := false

	func set_mix(_volume: float, _cut := 0.0, _s := 0.5) -> void:
		pass

	func move(_to: Vector3, _s := 1.0) -> void:
		pass

	func stop(_fade := 0.5) -> void:
		stopped = true

class Folk extends Node:
	var all: Dictionary[int, Survivor] = {}

class People extends Node:
	var quests := Quests.new()

var t: Object
var _net: Net
var _audio: Audio
var _zombies: Zombies
var _world: World
var _sectors: Sectors
var _battles: Node
var _camera: Camera3D


static func _step(more := {}) -> Dictionary:
	return {"t": "battle", "sec": "manor", "step": 3, "seed": 3259099162, "at": 5000.0, "s": 20.0, "from": 1, "z": [14, 9], "d": [60, 48], "men": 4, "rounds": 100}.merged(more, true)


## A page whose eye is `far` m from the strongpoint of `manor`; its clock is `time` of the server.
func _open(far: float, time := 5000.0) -> void:
	_close()
	_world = World.new()
	_net = Net.new()
	_audio = Audio.new()
	_audio.net = _net
	_zombies = Zombies.new()
	_sectors = Sectors.new()
	_battles = load("res://battles/battles.gd").new()
	_world.modules = {&"net": _net, &"audio": _audio, &"zombies": _zombies, &"sectors": _sectors, &"battles": _battles}
	t.root.add_child(_world)
	_camera = Camera3D.new()
	_world.add_child(_camera)
	for title in _world.modules:
		_world.add_child(_world.modules[title])
	_camera.make_current()
	_sectors.setup(_world)
	_battles.setup(_world)
	_battles.set_process(false)
	_sectors.set_process(false)
	_net.event.emit(Ground.welcome())
	_go(far)
	_net.time = time


func _go(far: float) -> void:
	_camera.position = _sectors.row("manor").sp + Vector3(far, 2, 0)


func _close() -> void:
	if _world:
		_world.free()
		_world = null


func _run(s: float) -> void:
	for i in roundi(s / FRAME):
		_net.time += FRAME
		_battles._process(FRAME)


func _fight() -> Object:
	return _battles.fights.get("manor")


func _figures() -> int:
	return _battles.figures.multimesh.visible_instance_count if _battles.figures.visible else 0


func test_the_figures_walk_as_on_the_server() -> bool:
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/battle.json")).place
	var worst := 0.0
	for c: Dictionary in cases:
		var p := FarBattle.Walk.new(int(c.k), int(c.seed), c.from[0], c.from[1], c.sp[0], c.sp[1]).at(c.t)
		worst = maxf(worst, Vector2(p.x - c.p[0], p.y - c.p[1]).length())
	t.equal(cases.size(), 200, "cases")
	t.check(worst < 0.003, "all places of battle.json: the worst is %f m away" % worst)
	return true


func test_a_thousand_steps_have_the_numbers_of_the_server() -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = 155
	var wrong: Array[String] = []
	for i in 1000:
		var z := rng.randi_range(0, 45)
		var men := rng.randi_range(0, 5)
		var end: String = ["", "", "held", "lost"][rng.randi_range(0, 3)]
		var ev := _step({"step": i, "seed": rng.randi(), "z": [z, rng.randi_range(0, z)], "men": men, "rounds": rng.randi_range(0, 400) if men else 0})
		if end:
			ev.end = end
		var b := FarBattle.whole(ev)
		var shots := b.events.filter(func(e: FarBattle.Event) -> bool: return e.kind == FarBattle.SHOT)
		var falls := b.events.filter(func(e: FarBattle.Event) -> bool: return e.kind == FarBattle.KILL)
		var nades := b.events.filter(func(e: FarBattle.Event) -> bool: return e.kind == FarBattle.GRENADE)
		if shots.size() != ev.rounds or falls.size() != ev.z[0] - ev.z[1]:
			wrong.append("%d: %d of %d rounds, %d falls" % [i, shots.size(), ev.rounds, falls.size()])
		if nades.size() != (ev.z[0] / 10 - ev.z[1] / 10 if ev.rounds else 0):
			wrong.append("%d: %d grenades" % [i, nades.size()])
		if b.events.any(func(e: FarBattle.Event) -> bool: return e.at < 0.0 or e.at > b.s) or shots.any(func(e: FarBattle.Event) -> bool: return e.gun >= men or e.k < 0):
			wrong.append("%d: an event outside the step, or a gun of nobody" % i)
		if falls and not end and shots and shots[-1].at > falls[-1].at + 1e-6:
			wrong.append("%d: a shot after the last zombie" % i)
		if not end:
			for k in 21:
				if absi(b.left(k) - roundi(lerpf(ev.z[0], ev.z[1], k / 20.0))) > 1:
					wrong.append("%d: %d zombies at %d s" % [i, b.left(k), k])
	t.equal(wrong.slice(0, 5), [] as Array[String], "rounds, falls and grenades of 1000 steps")
	return true


func test_a_late_page_and_a_hidden_tab_show_only_the_present() -> bool:
	_open(1000.0)
	_net.event.emit(_step())
	_run(19.0)
	var all := _audio.heard.duplicate()
	t.check(all.size() > 60, "a full step is heard: %d" % all.size())
	# another page joins 12 s after the start
	_open(1000.0, 5012.0)
	var ev := Ground.welcome()
	ev.war.battles = [_step()]
	_net.time = INF
	_net.event.emit(ev)
	_battles._process(FRAME)
	_net.time = 5012.0
	_run(7.0)
	var late := all.filter(func(x: Array) -> bool: return x[1] > 5012.02)
	var mine := _audio.heard.filter(func(x: Array) -> bool: return x[1] > 5012.02)
	var titles := func(list: Array) -> Array: return list.filter(func(x: Array) -> bool: return x[0] != "call_fight_far").map(func(x: Array) -> String: return x[0])
	t.equal(titles.call(mine), titles.call(late), "who joins late hears what the first page hears")
	var shots := func(list: Array) -> Array: return list.filter(func(x: Array) -> bool: return x[0] == "shot_far")
	var a: Array = shots.call(late)
	var b: Array = shots.call(mine)
	t.check(range(a.size()).all(func(i: int) -> bool: return absf(a[i][1] - b[i][1]) < 0.05), "… within 50 ms")
	# the tab was hidden for 6 s
	_open(1000.0)
	_net.event.emit(_step())
	_run(3.0)
	_audio.heard.clear()
	_net.time += 6.0
	_battles._process(6.0)
	t.equal(_audio.heard, [] as Array[Array], "nothing of the hidden time sounds")
	_run(1.0)
	var n := all.filter(func(x: Array) -> bool: return x[1] > 5009.0 and x[1] < 5010.0).size()
	t.check(absi(_audio.heard.size() - n) <= 1, "then the present goes on: %d and %d" % [_audio.heard.size(), n])
	_close()
	return true


func test_the_next_step_waits_for_the_end_of_this_one() -> bool:
	_open(400.0)
	_net.event.emit(_step())
	_run(19.8)
	_net.event.emit(_step({"step": 4, "at": 5020.0, "z": [9, 6]}))
	t.equal(_fight().now.step, 3, "the step of the server is 0.2 s early for the picture")
	_run(0.3)
	t.equal([_fight().now.step, _fight().now.left(0.0)], [4, 9], "then it takes over")
	_net.event.emit({"t": "battleoff", "sec": "manor", "why": "off"})
	_audio.heard.clear()
	_run(1.0)
	t.equal([_battles.fights.size(), _audio.heard.size()], [0, 0], "an attack without a base ends at once")
	_close()
	return true


func test_a_lost_link_plays_the_step_to_its_end() -> bool:
	_open(1000.0)
	_net.event.emit(_step())
	_run(5.0)
	_net.time = INF
	_audio.heard.clear()
	var own: float = _battles.clock()
	t.check(absf(own - 5005.0) < 0.2, "the clock goes on without the server")
	_net.time = 5006.0
	_net.ping = 120.0
	t.check(absf(_battles.clock() - 5006.06) < 0.001, "a page with a long way to the server is not behind")
	_net.time = INF
	_battles._offset -= 1.06
	_battles._offset += 15.2             # as if 15.2 s went by
	_battles._process(FRAME)
	_battles._offset += 1.6
	for i in 30:
		_battles._process(FRAME)
	t.equal([_battles.fights.size(), _audio.heard.size()], [0, 0], "after the step the battle is quiet")
	_close()
	return true


## 0.3 s after the end of a step the next one comes: the way from the server is long.
func test_a_slow_link_does_not_break_the_horde() -> bool:
	_open(500.0)
	_net.event.emit(_step({"z": [30, 25]}))
	_run(20.3)
	var before := _figures()
	_net.event.emit(_step({"step": 4, "at": 5020.0, "z": [25, 20]}))
	_run(2.0)
	t.check(before >= 18 and _fight().shown == 1.0 and _fight().now.step == 4, "the figures stay: %d" % before)
	t.equal([_audio.loops.size(), _audio.loops[0].stopped], [1, false], "one loop goes on")
	# three battles that are nearer take its place
	for id in ["tower", "home", "strad"]:
		_sectors.row(id).sp = _camera.position + Vector3(0, 0, 300)
		_net.event.emit(_step({"sec": id, "at": 5022.0}))
	_run(0.5)
	t.check(_audio.loops[0].stopped and _fight().horde == null, "the fourth battle is silent")
	_battles._frame_at = Time.get_ticks_msec() - 5000
	_net.event.emit({"t": "other"})
	t.check(_audio.loops.all(func(x: Loop) -> bool: return x.stopped), "a hidden tab has no loop")
	_close()
	return true


func test_a_call_for_help_is_heard_before_the_fight() -> bool:
	for wanted: Array in [[600.0, "reach", true], [80.0, "reach", false], [600.0, "fight", false], [1500.0, "reach", false]]:
		_open(1000.0)
		var folk := Folk.new()
		var people := People.new()
		_world.modules[&"folk"] = folk
		_world.modules[&"people"] = people
		_world.add_child(folk)
		_world.add_child(people)
		people.quests.list[7] = Quests.Quest.new()
		people.quests.list[7].data = {"id": 7, "step": {"type": wanted[1]}}
		folk.all[60001] = Survivor.new({"id": 60001, "p": [0, 0, 0]})
		folk.all[60001].take({"name": "Anna", "look": 0, "w": 1, "st": "stand", "hp": 160, "quest": 7, "p": [_camera.position.x + wanted[0], 0, _camera.position.z]}, true)
		_run(24.0)
		var guns := _audio.heard.filter(func(x: Array) -> bool: return x[0] == "gun 1").size()
		t.check(guns >= 6 and guns <= 12 if wanted[2] else guns == 0, "%d m, step %s: %d shots in 24 s" % [wanted[0], wanted[1], guns])
	_close()
	return true


func test_a_server_without_the_front() -> bool:
	_open(1000.0)
	_net.event.emit({"t": "welcome"})
	_net.event.emit(_step())
	_run(0.5)
	t.equal([_battles.fights.size(), _battles.sparks.visible, _figures(), _audio.heard.size()], [0, false, 0, 0], "no sector, no battle")
	_close()
	return true


func test_the_rings() -> bool:
	_open(400.0)
	_net.event.emit(_step({"z": [30, 25]}))
	_run(1.0)
	t.check(_figures() >= 18, "at 400 m up to 20 figures: %d" % _figures())
	_go(1000.0)
	_run(0.5)
	t.equal(_figures(), 0, "none at 1000 m")
	t.check(not _audio.heard.is_empty(), "but its sound")
	_go(2300.0)
	_audio.heard.clear()
	_run(3.0)
	t.equal(_audio.heard.size(), 0, "nothing at 2300 m")
	_go(200.0)
	_run(1.0)
	t.check(_figures() > 0, "at 200 m they wait for the fight on the ground")
	_run(1.5)
	_audio.heard.clear()
	t.equal([_figures(), _battles.sparks.sparks.size()], [0, 0], "and go when it stays numbers")
	_run(2.0)
	t.equal(_audio.heard.size(), 0, "no sound of the numbers there")
	_close()
	return true


func test_nobody_shoots_without_men() -> bool:
	_open(600.0)
	_net.event.emit(_step({"men": 0, "rounds": 100}))
	_run(19.0)
	t.check(not _audio.heard.any(func(x: Array) -> bool: return x[0] in ["shot_far", "nade_blast_far", "call_fight_far", "call_shout_m", "call_shout_f"]), "no shot, no blast, no shout")
	_close()
	return true


## The zombies of the server take the places of the figures; the rest comes from the holes.
func test_a_figure_becomes_a_zombie_without_a_jump() -> bool:
	_open(300.0)
	_net.event.emit(_step({"z": [12, 7]}))
	_run(8.0)
	var f: Object = _fight()
	var left: int = f.now.left(8.0)
	var was: Array[Vector4] = []
	for k in left:
		was.append(f.walk(k).at(_net.time))
	_go(248.0)
	_run(0.2)
	# the first zombie comes before the end of the numbers
	var early: Vector4 = f.walk(0).at(_net.time)
	_zombies.all[1] = _zombie(1, Vector3(early.x, 0, early.y))
	_run(0.05)
	_net.event.emit({"t": "battleoff", "sec": "manor", "why": "live"})
	_run(0.1)
	t.equal(_figures(), left + _battles._fallen.size(), "the cards stay until the zombies are there, one for each")
	var worst := 0.0
	for k in left:
		var p: Vector4 = f.walk(k).at(_net.time)
		worst = maxf(worst, Vector2(p.x - was[k].x, p.y - was[k].y).length() if p.z > was[k].z else 0.0)
		_zombies.all[k + 1] = _zombie(k + 1, Vector3(p.x, 0, p.y))
	t.check(worst < 2.0, "nobody jumps: %f m" % worst)
	_run(0.05)
	t.equal([_battles._leavers.size(), _battles._cards.size()], [0, left], "each card found its zombie")
	for id in _zombies.all:
		_zombies.all[id].draw = _camera.position + Vector3(-150, 0, id)      # near enough for its body
	_run(6.0)                            # those who fell lie for some seconds
	t.equal([_figures(), _battles._cards.size()], [0, 0], "then the bodies are alone")
	_close()
	return true


static func _zombie(id: int, at: Vector3) -> Zombie:
	var z := Zombie.new({"id": id, "k": 0, "v": 1, "how": 0, "hp": 100, "max": 100, "own": 2, "p": [at.x, at.y, at.z], "yaw": 0.0, "lost": 0})
	z.draw = at
	return z


func test_the_map_does_not_tell_the_end_early() -> bool:
	_open(1000.0)
	Ground.row(_sectors, "manor", "assault", {"S": 50, "D": 20})
	_net.event.emit(_step({"end": "lost", "d": [20, 0]}))
	Ground.row(_sectors, "manor", "held", {"S": 40, "D": 0})
	Ground.row(_sectors, "tower", "held", {"S": 40, "D": 0})
	_run(19.0)
	t.equal([_sectors.row("manor").st, _sectors.row("tower").st], ["assault", "held"], "the picture of the fight goes on, another sector does not wait")
	_run(1.1)
	t.equal([_sectors.row("manor").st, _sectors.row("manor").strength], ["held", 40], "after the last step the row is there")
	# the picture of the last step is cut
	Ground.row(_sectors, "manor", "assault", {"S": 50, "D": 20})
	_net.event.emit(_step({"end": "lost", "at": _net.time}))
	Ground.row(_sectors, "manor", "held", {"S": 45, "D": 0})
	_net.event.emit({"t": "battleoff", "sec": "manor", "why": "off"})
	_run(0.05)
	t.equal([_sectors.row("manor").st, _sectors.row("manor").strength], ["held", 45], "without its picture the end shows at once")
	# who joins in the last step
	var ev := Ground.welcome()
	ev.war.battles = [_step({"end": "held", "at": 6000.0})]
	_net.time = INF
	_net.event.emit(ev)
	t.equal(_sectors.row("manor").st, "assault", "a late page sees the fight, not its end")
	_net.time = 6020.1
	_run(0.1)
	t.equal(_sectors.row("manor").st, "free", "… and then the end")
	_close()
	return true


func test_a_hill_hides_the_battle() -> bool:
	var data := PackedByteArray()
	data.resize(10 + 2 * 100 * 10)
	for i in 5:
		data.encode_s16(2 * i, [0, -40, 8, 100, 10][i])
	for i in 1000:
		data.encode_s16(10 + 2 * i, 1144 + (300 if i % 100 == 50 else 0))      # a ridge of 30 m at 400 m
	var r := BattleRelief.new(data)
	t.check(absf(r.at(8.0, 0.0)) < 0.01 and absf(r.at(400.0, 0.0) - 30.0) < 0.01 and is_nan(r.at(-100.0, 0.0)), "heights of the game")
	var low := r.hidden_below(Vector3(0, 2, 0), Vector3(700, 3, 0))
	t.check(absf(low - 51.0) < 2.0, "behind the ridge the eye sees from %f m" % low)
	t.check(r.hidden_below(Vector3(0, 2, 0), Vector3(300, 3, 0)) < 3.0, "before it all")
	r.add_ring([[90.0, -20.0], [120.0, -20.0], [120.0, 20.0], [90.0, 20.0]], 15.0)
	t.check(absf(r.hidden_below(Vector3(0, 2, 0), Vector3(200, 3, 0)) - 30.3) < 0.1, "a house of 15 m at 92 m: %f" % r.hidden_below(Vector3(0, 2, 0), Vector3(200, 3, 0)))
	return true


func test_a_tracer_glances_and_burns_out() -> bool:
	var sparks := BattleSparks.new()
	sparks.tracer(Vector3(0, 2, 0), Vector3(1, -0.02, 0).normalized(), 100.0, Vector3(1, 0.5, 0).normalized(), 0.0)
	var s := sparks.sparks[0]
	t.check(BattleSparks.fly(s, 0.05).distance_to(Vector3(38, 1.2, 0)) < 3.0, "780 m/s from the muzzle")
	var high := 0.0
	for i in 150:
		high = maxf(high, BattleSparks.fly(s, i / 60.0).y)
	t.check(high > 60.0 and high < 400.0, "it climbs over the trees: %f m" % high)
	t.check(BattleSparks.fly(s, 2.5).x < 900.0, "and burns out within 900 m")
	sparks.free()
	return true
