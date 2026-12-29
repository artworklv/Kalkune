extends RefCounted
## Another task when players come back to a sector (#158), and a group of the horde on its way (#160): what the page says, shows and sends.

const Ground := preload("res://tests/front_ground.gd")
const Gifts := preload("res://tests/test_gifts.gd")
const Battles := preload("res://tests/test_battles.gd")

var t: Object
var _gifts: Object
var _far: Object
var _world: World


static func _rescue(more := {}) -> Dictionary:
	return {"k": "rescue", "p": [[100, 0, 0], [103, 0, 0]], "gate": [0, 0, 0]}.merged(more, true)


static func _pump(on: Array) -> Dictionary:
	return {"k": "pump", "p": [[10, 0, 0], [-40, 0, 0]], "on": on}


static func _stage(n: int, task := {}, more := {}) -> Dictionary:
	var out := {"n": n, "holes": [1, 1] if n < 3 else [0, 0], "zombies": 5, "lives": 0}
	if task:
		out.task = task
	return out.merged(more, true)


static func _man(id: int, x: float, st := "stand") -> Survivor:
	var e := {"id": id, "name": "Ilze", "look": 0, "w": 1, "p": [x, 0, 0], "yaw": 0.0, "hp": 100, "max": 100, "st": st, "quest": 3221225475}
	var n := Survivor.new(e)
	n.take(e, true)
	return n


func test_where_the_player_must_go() -> bool:
	var s := Ground.open()
	Ground.row(s, "manor", "contested", {"stage": _stage(2, _rescue({"folk": [60010, 60011]}))})
	var x := s.row("manor")
	var folk: Dictionary = {60010: _man(60010, 100), 60011: _man(60011, 103)}
	var a := SectorTask.state(x, Vector3(90, 0, 0), folk)
	t.equal([a.k, a.step, a.points.map(func(p: Array) -> String: return p[0]), a.least], ["rescue", "fetch", ["folk", "folk"], 10.0], "first to the survivors")
	folk[60010] = _man(60010, 60, "follow")
	a = SectorTask.state(x, Vector3(58, 0, 0), folk)
	t.equal([a.step, a.points[0][0], a.points.size(), a.least], ["go", "gate", 2, 58.0], "one follows: to the gate, and the other one still waits")
	folk.erase(60010)
	folk[60011] = _man(60011, 100, "down")
	a = SectorTask.state(x, Vector3.ZERO, folk)
	t.equal([a.step, a.points], ["fetch", []], "who lies wounded has the mark of a wounded person")
	Ground.row(s, "manor", "held", {"stage": _stage(1, _rescue())})
	t.equal(SectorTask.state(x, Vector3.ZERO, {}).points.size(), 2, "before the fight the places have marks")
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([1, 0]))})
	a = SectorTask.state(s.row("tower"), Vector3(-30, 0, 0), {})
	t.equal([a.step, a.on, a.points, a.least], ["pump", [true, false], [["switch", Vector3(-40, 0, 0)]], 10.0], "the switch that is left")
	Ground.row(s, "manor", "contested", {"stage": _stage(2, {"k": "rescue", "failed": true})})
	t.equal(SectorTask.state(x, Vector3.ZERO, {}), {}, "all are dead: only the holes")
	Ground.row(s, "manor", "contested", {"stage": _stage(2, {"k": "dance", "p": []})})
	t.equal(SectorTask.state(x, Vector3.ZERO, {}), {}, "a task of a newer server: only the holes")
	s.free()
	return true


func test_the_hud_and_the_titles() -> bool:
	var s := Ground.open()
	var at := s.row("tower").sp
	Ground.row(s, "tower", "held")
	s.watch.look(s, at)
	Ground.row(s, "tower", "held", {"stage": _stage(1, _pump([0, 0]))})
	var shown := s.watch.look(s, at)
	t.equal([shown.kind, shown.task, SectorHud._parts(shown)], ["held", "pump", [&"panel", "Start the pump"]], "the task shows before the fight")
	Ground.clock += 100
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([0, 0]))})
	s.watch.said.clear()
	shown = s.watch.look(s, at)
	t.equal(s.watch.said.map(func(e: Dictionary) -> Array: return [e.title, e.get("sub", "")]), [["task.pump", "task.or"]], "the title is the task")
	var parts := SectorHud._parts(shown)
	t.check(parts.slice(0, 3) == [&"panel", &"panel", "Start the pump"] and parts.slice(-3) == ["or", &"hole", &"hole"], "two switches, or the holes: %s" % [parts])
	Ground.clock += 100
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([1, 0]), {"work": [[9, 1.0, 1]]})})
	t.equal(SectorHud._parts(s.watch.look(s, at)).slice(0, 2), [&"check", &"panel"], "one is on")
	s.watch.said.clear()
	Ground.clock += 100
	Ground.row(s, "tower", "contested", {"stage": _stage(3)})
	s.watch.look(s, at)
	t.equal([s.row("tower").worked, s.watch.said[0].title], ["pump", "task.pump.done"], "the pump won the stage")
	# the holes can win it too
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([1, 0]))})
	s.watch.look(s, at)
	s.watch.said.clear()
	Ground.clock += 100
	Ground.row(s, "tower", "contested", {"stage": _stage(3)})
	s.watch.look(s, at)
	t.equal(s.watch.said[0].title, "war.allShut", "the holes won it")
	# a rescue: the survivors are gone from the page before the stage comes
	t.equal([SectorTask.won(_stage(2, _rescue()), 6.0), SectorTask.won(_stage(2, _rescue()), 60.0), SectorTask.won(_stage(2), 6.0)], ["rescue", "", ""], "who was at the gate")
	s.watch.said.clear()
	Ground.row(s, "manor", "contested", {"stage": _stage(2, _rescue({"folk": [1]}))})
	Ground.row(s, "manor", "contested", {"stage": _stage(2, {"k": "rescue", "failed": true})})
	Ground.row(s, "manor", "contested", {"stage": _stage(2, {"k": "rescue", "failed": true})})
	t.equal(s.watch.said.filter(func(e: Dictionary) -> bool: return e.title == "task.dead").size(), 1, "one title when all are dead")
	for lang: String in ["en", "lv", "ru"]:
		I18n.language = lang
		for key: String in ["task.rescue", "task.go", "task.pump", "task.switch", "task.or", "task.short", "task.dead", "march.line", "map.march"]:
			t.check(I18n._texts[lang].has(key), "%s in %s" % [key, lang])
	I18n.language = "en"
	s.free()
	return true


func test_the_work_at_a_switch() -> bool:
	var s := Ground.open()
	Ground.row(s, "tower", "held", {"stage": _stage(1, _pump([0, 0]))})
	t.equal(SectorWork.at(s, Vector3(10, 0, 1)), {}, "in stage 1 the server counts no work there")
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([0, 0]))})
	t.equal(SectorWork.at(s, Vector3(10, 0, 1)), {"id": "tower", "hole": 8}, "the first switch")
	s.work.press(s, Vector3(-40, 0, 2))
	t.equal(s.work.step(s, Vector3(-40, 0, 2), true, 0.1), {"t": "dig", "sector": "tower", "hole": 9}, "the second one goes to the server as hole 9")
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([0, 0]), {"work": [[9, 2.0, 1]]})})
	t.equal(SectorWork.part(s, {"id": "tower", "hole": 9}), 0.75, "6 of 8 s are done")
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([1, 0]))})
	t.equal(SectorWork.at(s, Vector3(10, 0, 1)), {}, "a switch that is on needs no hand")
	s.free()
	return true


func test_the_switches_and_the_gate_stand_in_the_world() -> bool:
	_gifts = Gifts.new()
	_gifts.t = t
	await _gifts._start()
	_world = _gifts._world
	await _gifts._join()
	var s: Sectors = _gifts._sectors
	s._world = _world
	s.tasks = SectorTask.new(_world)
	s.add_child(s.tasks)
	s.set_process(false)
	_gifts._works.models = await Sacks.open(t as SceneTree)
	var eye := Vector3(5, 1.6, 0)
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([0, 0]))})
	s.tasks.step(1.0, eye, s.rows)
	t.equal(s.tasks.stats(), [["tower 0", "switch", false, true], ["tower 1", "switch", false, true]], "two cabinets")
	var node: MultiMeshInstance3D = s.tasks.things["tower 0"].node
	var sacks: Sacks = _gifts._works.models
	t.equal([node.multimesh.mesh.surface_get_material(0), node.multimesh.mesh.surface_get_format(0), node.multimesh.use_custom_data, node.cast_shadow],
		[sacks.near_material, sacks.sack(0, 0).surface_get_format(0), true, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF], "the material and the vertices of the walls: no new pipeline")
	Ground.row(s, "tower", "contested", {"stage": _stage(2, _pump([1, 0]), {"work": [[9, 0.2, 1]]})})
	s.tasks.step(1.0, eye, s.rows)
	t.equal([s.tasks.things["tower 0"].lever, s.tasks.things["tower 1"].lever], [1.0, 0.0], "one lever is up")
	Ground.row(s, "tower", "contested", {"stage": _stage(3)})
	s.tasks.step(1.0, eye, s.rows)
	t.equal([s.tasks.things.size(), s.tasks.things["tower 1"].lever], [2, 1.0], "both are up, and nothing goes before the eyes of a player")
	s.tasks.step(1.0, Vector3(400, 0, 0), s.rows)
	t.equal(s.tasks.things.size(), 0, "gone when he is far away")
	Ground.row(s, "manor", "contested", {"stage": _stage(2, _rescue({"folk": [60010]}))})
	s.tasks.step(1.0, eye, s.rows)
	t.equal(s.tasks.stats(), [["manor gate", "gate", false, true]], "the gate")
	# its front looks to the survivors
	t.check((-s.tasks.things["manor gate"].node.transform.basis.z).dot(Vector3.RIGHT) > 0.99, "who comes sees the arrow")
	t.equal([s.leads(60010), s.leads(60011)], [true, false], "the use key leads this survivor")
	var marks := s.map_marks()
	t.equal(marks.map(func(m: Dictionary) -> Array: return [m.kind, m.name]), [], "nobody of his is on this page yet: no mark")
	s.take(Ground.welcome())
	t.equal(s.tasks.things.size(), 0, "a new link")
	return true


func test_a_group_walks_on_its_way() -> bool:
	var m := FarMarch.new()
	var ev := {"t": "march", "p": [0, 0, 0], "yaw": 0.0, "n": 30, "v": 0.65, "way": [[0, 0, -50], [40, 0, -90]]}
	t.check(m.take(ev) and not m.take(ev), "new once")
	t.check(m._dir.distance_to(Vector3.FORWARD) < 0.01, "yaw 0 looks to −z, as the next point does")
	for i in 40:
		m.walk(0.1)
	t.check(m.head.z < -1.5 and m.head.z > -2.7, "it walks on between two messages: %s" % m.head)
	var last := m.head
	var most := 0.0
	for k in 60:
		m.take(ev.merged({"p": [0, 0, -2.6 * (k + 1)] if k < 18 else [0, 0, -46.8]}, true))
		for i in 40:
			m.walk(0.1)
			most = maxf(most, m.head.distance_to(last))
			last = m.head
	t.check(most < 0.6, "without a jump: %.2f m in 0.1 s" % most)
	var feet := range(30).map(m.place)
	t.check(range(2, 30).all(func(k: int) -> bool: return feet[k].z > feet[k - 2].z), "pairs, one behind the other")
	t.check(feet.all(func(p: Vector3) -> bool: return absf(p.x) < 2.0), "on the way")
	# the way turns while the page still knows little of it
	var turning := FarMarch.new()
	turning.take(ev)
	turning.walk(0.1)
	var tail := turning.place(29)
	turning.take(ev.merged({"way": [[50, 0, 0]]}, true))
	turning.walk(0.1)
	t.check(turning.place(29).distance_to(tail) < 3.5, "the tail does not swing with the head: %.1f m" % turning.place(29).distance_to(tail))
	t.equal(m.map_marks()[0].kind, "march", "a sign on the maps")
	t.check(not m.take({"t": "march", "p": [0, 0, 0], "yaw": 0.0, "n": 0, "v": 0.0}) and m.map_marks().is_empty(), "gone")
	m.take(ev)
	for i in 130:
		m.walk(0.1)
	t.equal(m.n, 0, "no news for 13 s: it does not walk for ever")
	t.check(FarMarch.loudness(300.0, 30) > 0.02 and FarMarch.loudness(620.0, 30) == 0.0 and FarMarch.loudness(40.0, 30) == 0.0, "heard before contact, silent where the zombies speak")
	return true


func test_the_figures_of_a_group_and_the_real_zombies() -> bool:
	_far = Battles.new()
	_far.t = t
	_far._open(3000.0)
	var b: Node = _far._battles
	var eye: Vector3 = _far._camera.global_position
	var ev := {"t": "march", "p": [eye.x + 400.0, 0, eye.z], "yaw": 0.0, "n": 30, "v": 0.65, "way": [[eye.x + 400.0, 0, eye.z - 200.0]]}
	_far._net.time = 5000.0
	_far._net.event.emit(ev)
	b._process(0.05)
	t.equal([b.march.n, b.figures._drawn], [30, 30], "30 figures at 400 m")
	t.equal(_far._audio.loops.size(), 1, "and their voice")
	_far._net.event.emit(ev.merged({"p": [eye.x + 200.0, 0, eye.z]}, true))
	b._process(0.05)
	t.equal(b.figures._drawn, 0, "within 250 m only the real zombies show")
	_far._net.event.emit({"t": "march", "p": [0, 0, 0], "yaw": 0.0, "n": 0, "v": 0.0})
	b._process(0.05)
	t.equal([b.march.n, _far._audio.loops[0].stopped, b.map_marks()], [0, true, []], "it is gone: no sound, no sign")
	_far._close()
	return true
