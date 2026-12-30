extends RefCounted
## The dot, the ring and the X (issue 103): the table of `aim_marks`, then the real modules vehicles, weapons and hud on a flat
## ground with a car and a BTR.

const Ground := preload("res://tests/driving_ground.gd")
const ME := 7

## The module `net` without a link.
class Net extends Node:
	signal event(ev: Dictionary)
	signal cars(data: PackedByteArray)
	signal closed(reason: String)
	signal mode_changed(mode: String, problem: String)
	signal joining_again
	var my_id := ME
	var mode := "play"
	var alive := true
	var alone := false
	var unreached := false
	var welcome := {"id": ME}
	var ping := 0.0
	var time := INF
	var seated := false
	var lean := false
	var look := 0
	var weapon := 255
	var device := false
	var kit := {}
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

	func send_car(_frame: PackedByteArray) -> void:
		pass

	func got(type: String) -> Array[Dictionary]:
		return sent.filter(func(ev: Dictionary) -> bool: return ev.t == type)

var t: Object
var _world: World
var _net: Net
var _v: Node
var _guns: Combat
var _hud: Node


func _start() -> void:
	if _world:
		return
	Ground.fast(1)
	_world = World.new()
	Ground.room(t).add_child(_world)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	camera.fov = 72.0
	player.add_child(camera)
	_world.add_child(player)
	_world.player = player
	_world.site = Site.new()
	_world.add_child(_world.site)
	player.world = _world
	player.site = _world.site
	player.active = true
	var road := StaticBody3D.new()
	road.collision_layer = 1
	road.set_meta("surface", "asphalt")
	road.add_child(Chassis._box(AABB(Vector3(-300, -2, -300), Vector3(600, 2, 600))))
	_world.add_child(road)
	_net = Net.new()
	_world.modules[&"net"] = _net
	_world.add_child(_net)
	for title: StringName in [&"weapons", &"vehicles", &"hud"]:
		var node: Node = load("res://%s/%s.gd" % [title, title]).new()
		_world.modules[title] = node
		_world.add_child(node)
		await node.setup(_world)
	camera.make_current()
	_guns = _world.module(&"weapons")
	_guns.always_active = true
	_v = _world.module(&"vehicles")
	_hud = _world.module(&"hud")


## Player 7 stands beside car 0 with the AK-74M; vehicle 1 is a BTR 20 m east.
func _join() -> void:
	await _start()
	var rows := []
	for c in 2:
		rows.append({"c": c, "kind": c, "home": [20.0 * c, 0.0, 0.0, 0.0], "p": [20.0 * c, 0.02, 0.0], "q": [0, 0, 0, 1], "seats": [0, 0, 0, 0, 0, 0, 0, 0].slice(0, 8 if c else 5),
			"auth": ME, "hp": 1500 if c else 600, "flat": 0, "glass": 0, "st": 0, "left": 0, "lost": 0, "dents": [], "over": -1, "flood": 0, "deep": false, "arms": [50, 250]})
	_net.sent.clear()
	_net.mode = "play"
	_net.alive = true
	_net.event.emit({"t": "welcome", "id": ME, "cars": rows})
	_v.seats._last_view = "fp"
	_v.guns._last.fill(-INF)
	_world.player.flies = false
	_world.player.place(Vector3(-2.2, 0.0, 0.3), 0.0)
	_guns.hold_aim(false)
	_guns.revive()
	var ammo: Array = Arsenal.guns.map(func(_g: Variant) -> int: return 0)
	ammo[1] = 30
	_net.event.emit({"t": "inv", "hp": 100, "armor": 0, "ammo": ammo})
	_guns.select(1)
	await _pass(0.3)


func _pass(s: float) -> void:
	for i in roundi(s * 60.0):
		await (t as SceneTree).physics_frame
	await _frame()
	await _frame()


## The end of the next picture. All waits end here, so what a test does then counts in the picture after it.
func _frame() -> void:
	await (t as SceneTree).process_frame


func _press(action: StringName) -> void:
	for down: bool in [true, false]:
		var e := InputEventAction.new()
		e.action = action
		e.pressed = down
		_v.seats._unhandled_input(e)


## The server puts player `id` on a seat.
func _sit(c: int, s: int, id := ME) -> void:
	_net.event.emit({"t": "seat", "c": c, "s": s, "id": id})


func _view(want: String) -> void:
	while _v.seats.view != want:
		_press(&"camera")
	await _frame()


## [dot, ring, X] as the picture has them.
func _shown() -> Array:
	return [_hud._cross.visible, _hud._mark.visible, _hud._struck.visible]


## The server confirms a hit; the X shows for 0.12 s.
func _hit() -> void:
	_net.event.emit({"t": "hitok"})
	await _frame()


## Each row of the table of the issue, then the cases that it does not name: they stay as they were.
func test_each_case_has_its_marks() -> bool:
	const OLD := 9.0
	const NEW := 0.5
	var foot := {"seat": -1, "view": "fp", "btr": false, "lean": false, "works": false, "zoom": 0, "since": OLD, "moves": false, "aims": false, "sights": false, "alive": true, "flies": false, "away": false}
	var driver := foot.merged({"seat": 0}, true)
	var passenger := foot.merged({"seat": 1}, true)
	var gunner := foot.merged({"seat": 2, "btr": true, "works": true}, true)
	var btr_driver := foot.merged({"seat": 0, "btr": true, "works": true}, true)
	var commander := foot.merged({"seat": 1, "btr": true}, true)
	var troop := foot.merged({"seat": 5, "btr": true}, true)
	for row: Array in [
		["on foot", foot, {}, [true, false, true]],
		["on foot, the key is held, the gun is still low", foot, {"aims": true}, [true, false, true]],
		["on foot at the sights", foot, {"aims": true, "sights": true}, [false, false, true]],
		["driver, fp", driver, {}, [true, false, false]],
		["driver, tp", driver, {"view": "tp"}, [false, false, false]],
		["driver, tp, just after a shot on foot and with the aim key", driver, {"view": "tp", "since": NEW, "aims": true}, [false, false, false]],
		["driver, drone", driver, {"view": "drone"}, [false, false, false]],
		["passenger, fp", passenger, {}, [true, false, true]],
		["passenger, fp, at the sights", passenger, {"aims": true, "sights": true}, [false, false, true]],
		["passenger, tp, leans out", passenger, {"view": "tp", "lean": true}, [true, false, true]],
		["passenger, tp, holds aim", passenger, {"view": "tp", "aims": true}, [true, false, true]],
		["passenger, tp, 1.9 s after a shot", passenger, {"view": "tp", "since": 1.9}, [true, false, true]],
		["passenger, tp, 2 s after a shot", passenger, {"view": "tp", "since": 2.0}, [false, false, false]],
		["passenger, tp, no shot yet", passenger, {"view": "tp", "since": INF}, [false, false, false]],
		["passenger, drone", passenger, {"view": "drone", "lean": true, "aims": true, "since": NEW}, [false, false, false]],
		["gunner, the sight", gunner, {"zoom": 1}, [false, true, true]],
		["gunner, the near picture", gunner, {"zoom": 2}, [false, true, true]],
		["gunner, tp", gunner, {"view": "tp"}, [false, true, true]],
		["BTR driver with the guns, tp", btr_driver, {"view": "tp"}, [false, false, true]],
		["BTR driver with the guns, tp, 1.9 s after their use", btr_driver, {"view": "tp", "since": 1.9}, [false, true, true]],
		["BTR driver, the guns have a gunner, tp", btr_driver, {"view": "tp", "since": NEW, "works": false}, [false, false, false]],
		["gunner, drone", gunner, {"view": "drone", "since": NEW}, [false, false, false]],
		["BTR driver, drone", btr_driver, {"view": "drone", "since": NEW}, [false, false, false]],
		["commander, drone", commander, {"view": "drone"}, [false, false, false]],
		["commander, tp", commander, {"view": "tp", "aims": true, "since": NEW}, [false, false, false]],
		["troop, tp", troop, {"view": "tp", "aims": true, "since": NEW}, [false, false, false]],
		["way into a seat", passenger, {"moves": true}, [false, false, false]],
		["way into the seat of the gunner", gunner, {"moves": true}, [false, false, false]],
		["way out of a car", foot, {"moves": true}, [false, false, false]],
		["dead", foot, {"alive": false}, [false, false, false]],
		["dead in the sight", gunner, {"zoom": 1, "alive": false}, [false, false, false]],
		["spectator", foot, {"flies": true}, [false, false, false]],
		["a wheel or the world map, on foot", foot, {"away": true}, [false, false, false]],
		["a wheel or the world map, passenger", passenger, {"away": true}, [false, false, false]],
		["a wheel or the world map, gunner", gunner, {"zoom": 1, "away": true}, [false, false, false]],
		["gunner with his head out of the sight", gunner, {}, [true, true, true]],
		["BTR driver with the guns, fp", btr_driver, {}, [true, true, true]],
		["BTR driver with the guns, tp, he looks through the sight", btr_driver, {"view": "tp", "zoom": 2, "since": 0.0}, [false, true, true]],
		["commander, fp", commander, {}, [true, false, false]],
	]:
		var out: Dictionary = _hud_script().aim_marks((row[1] as Dictionary).merged(row[2], true))
		t.equal([out.dot, out.ring, out.hit], row[3], row[0])
	return true


func _hud_script() -> GDScript:
	return load("res://hud/hud.gd")


## This is the first test with a world: its page is less than 2 s old.
func test_a_passenger_of_a_new_page_did_not_shoot_yet() -> bool:
	await _join()
	_sit(0, 1)
	await _view("tp")
	t.check(not _hud._cross.visible, "no shot since the start of the page: no dot")
	return true


func test_the_camera_key_takes_the_dot_of_a_driver_and_gives_it_back() -> bool:
	await _join()
	t.equal(_shown(), [true, false, false], "on foot: the dot")
	_sit(0, 0)
	await _frame()
	t.check(_v.seats.boarding() and not _hud._cross.visible, "the eye goes in: no dot")
	await _pass(1.0)
	t.check(not _v.seats.boarding() and _hud._cross.visible, "in his seat: the dot")
	for step: Array in [["tp", false], ["drone", false], ["fp", true]]:
		_press(&"camera")
		await _frame()
		t.equal([_v.seats.view, _hud._cross.visible], step, "the first picture after the camera key")
	_press(&"camera")
	await _hit()
	t.equal(_shown(), [false, false, false], "he hits a zombie with the car: no X")
	_sit(0, 0, 0)
	await _frame()
	t.check(_hud._cross.visible, "out of the outer view the eye has no way: the dot at once")
	_sit(0, 0)
	for i in 5:
		await _frame()
		t.check(_v.seats.view == "tp" and not _hud._cross.visible, "the next car begins with the last view: no dot, picture %d" % i)
	return true


func test_the_way_out_of_a_car_has_no_dot() -> bool:
	await _join()
	_sit(0, 0)
	await _pass(1.0)
	_sit(0, 0, 0)
	await _frame()
	t.check(_v.seats.v == null and _v.seats.eye_moves() and not _hud._cross.visible, "the eye comes out: no dot")
	await _pass(0.7)
	t.check(not _v.seats.eye_moves() and _hud._cross.visible, "he stands: the dot")
	_world.player.place(Vector3(-2.2, 0.0, 0.3), 0.0)
	_sit(0, 0)
	await _pass(1.0)
	_net.event.emit({"t": "throw", "c": 0, "s": 0, "id": ME, "v": [0.0, 3.0, -14.0], "way": 0})
	await _pass(0.3)
	t.check(not _v.seats.thrown.is_empty() and not _hud._cross.visible, "he flies out of the car: no dot")
	await _pass(3.5)
	t.check(_v.seats.thrown.is_empty() and _hud._cross.visible, "he got up: the dot")
	return true


func test_a_passenger_behind_the_car_shoots_at_the_point_under_the_dot() -> bool:
	await _join()
	_sit(0, 1)
	await _pass(1.0)
	await _view("tp")
	t.equal(_shown(), [false, false, false], "he does not aim: no dot")
	_guns.hold_aim(true)
	await _frame()
	await _frame()
	t.check(_hud._cross.visible, "he holds aim: the dot")
	_guns.hold_aim(false)
	await _frame()
	await _frame()
	t.check(not _hud._cross.visible, "he lets it go")
	_press(&"lean")
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.add_child(Chassis._box(AABB(Vector3(-30, 0, -9), Vector3(60, 20, 1))))
	_world.add_child(wall)
	_world.player.look(0.0, -0.3)
	await _pass(2.0)
	t.check(_hud._cross.visible, "he leans out: the dot")
	var view := _guns.view
	var at := view.origin - view.basis.z * (view.origin.z + 8.0) / view.basis.z.z      # the dot on the wall
	var slack := Combat.spread(_guns.gun_stats(), Combat.STAND, 0.0, 0.0, false, true, 0.0) * view.origin.distance_to(at) * 1.1
	_net.sent.clear()
	_guns.trigger(true)
	_guns.trigger(false)
	var fired := _net.got("fire")
	t.equal(fired.size(), 1, "one shot")
	if fired:
		var from := Combat.vec(fired[0].o)
		var way := Combat.vec(fired[0].d)
		var miss := func(d: Vector3) -> float: return (from + d * (from.z + 8.0) / -d.z).distance_to(at)
		t.check(miss.call(way) < slack, "it goes to the point under the dot: %.2f m beside it, the gun spreads %.2f m" % [miss.call(way), slack])
		t.check(miss.call(-view.basis.z) > slack, "a shot from the seat along the view would miss it: %.2f m" % miss.call(-view.basis.z))
	_press(&"lean")
	await _hit()
	t.equal(_shown(), [true, false, true], "he sits again: the dot and the X for 2 s after the shot")
	await _pass(2.4)
	t.check(not _hud._cross.visible, "then the dot goes")
	wall.queue_free()
	return true


func test_the_crew_of_a_btr_has_the_ring_and_the_x() -> bool:
	await _join()
	_world.player.place(Vector3(17.5, 0.0, 0.0), 0.0)
	_sit(1, 2)
	await _pass(1.5)
	t.equal([_v.seats.sight_zoom(), _shown()], [1, [false, true, false]], "the gunner at the sight: only the ring")
	await _hit()
	t.equal(_shown(), [false, true, true], "his hit: the X in the sight")
	_press(&"camera")
	await _frame()
	t.equal([_v.seats.view, _hud._cross.visible, _hud._mark.visible], ["tp", false, true], "behind the hull: the ring, no dot")
	_press(&"camera")
	await _frame()
	t.equal([_v.seats.view, _hud._cross.visible, _hud._mark.visible], ["drone", false, false], "from the drone: nothing")
	_net.sent.clear()
	_hud._clear(_hud._note)
	_v.guns.trigger(true)
	await _pass(0.3)
	t.check(_net.got("fire").is_empty() and _v.list[1].arms[0] == 50 and _hud._note.get_child_count() > 0, "the guns do not fire there, and a note says it")
	_press(&"camera")
	await _pass(0.2)
	t.check(_net.got("fire").is_empty(), "back at the sight the old press does not fire")
	_v.guns.trigger(true)
	await _pass(0.3)
	t.check(not _net.got("fire").is_empty(), "a new one does")
	_press(&"camera")
	_press(&"camera")
	await _frame()
	_net.sent.clear()
	await _pass(0.3)
	t.check(_net.got("fire").is_empty(), "the camera key to the drone ends a burst")
	return true


func test_the_driver_of_a_btr_has_the_ring_while_he_uses_the_guns() -> bool:
	await _join()
	_v.guns.since_use = INF
	_sit(1, 0)
	await _view("tp")
	t.equal(_shown(), [false, false, false], "he drives: no mark")
	_v.guns.next()
	await _frame()
	t.equal(_shown(), [false, true, false], "the other gun: the ring")
	_sit(1, 2, 9)
	await _frame()
	t.equal(_shown(), [false, false, false], "a gunner sits down: the ring goes in the next picture")
	_sit(1, 2, 0)
	await _frame()
	t.check(_hud._mark.visible, "the gunner leaves within the 2 s: the driver has his ring again")
	await _pass(2.4)
	t.check(not _hud._mark.visible, "2 s later it is gone")
	return true


func test_the_camera_key_on_the_way_into_a_btr_leaves_the_guns_ready() -> bool:
	await _join()
	_world.player.place(Vector3(17.5, 0.0, 0.0), 0.0)
	_sit(1, 2)
	await _pass(0.2)
	t.check(_v.seats.boarding() and not _hud._cross.visible and not _hud._mark.visible, "the eye goes in: no mark")
	_press(&"camera")
	await _pass(0.2)
	t.check(not _v.seats.boarding() and _hud._mark.visible, "the view behind the hull ends its way: the ring")
	_v.guns.trigger(true)
	await _pass(0.2)
	_v.guns.trigger(false)
	t.check(not _net.got("fire").is_empty(), "and the guns fire")
	return true


func test_no_mark_lies_over_a_death_a_spectator_a_wheel_or_the_map() -> bool:
	await _join()
	_world.player.place(Vector3(17.5, 0.0, 0.0), 0.0)
	_sit(1, 2)
	await _pass(1.5)
	_net.alive = false
	_guns.die()
	_hud._on_died(0, 1, 5.0)
	_hud.hit()
	var seen := 0
	for i in 70:
		if i == 30:
			_net.event.emit({"t": "seat", "c": 1, "s": 2, "id": 0, "eject": true})
		elif i == 50:
			_hud.title("lost")            # it takes the place of the line of the death
		await _frame()
		seen += _shown().count(true)
	t.equal(seen, 0, "he dies in the sight: no mark in 70 pictures")
	_hud._dead_from = {}
	_hud._timers.erase(&"title")
	await _join()
	t.check(_hud._cross.visible, "alive again: the dot")
	_world.player.blind[&"map"] = true
	await _frame()
	t.check(not _hud._cross.visible, "the world map")
	_world.player.blind.clear()
	_v.seats.open_wheel(0)
	await _frame()
	t.check(not _hud._cross.visible, "the wheel of the seats")
	_v.seats._close_wheel()
	_guns._open_wheel()
	await _frame()
	t.check(_guns.wheel_open and not _hud._cross.visible, "the wheel of the guns")
	_guns.wheel.close()
	await _frame()
	t.check(_hud._cross.visible, "closed: the dot")
	_net.mode = "spec"
	_net.alive = false
	_world.player.flies = true
	await _hit()
	t.equal(_shown(), [false, false, false], "a spectator")
	return true


## All outside of this radius is black (hud/sight.gdshader), and the page draws nothing there (core/occlusion.gd). The shader has the same numbers.
func test_the_sight_of_the_btr_tells_what_it_leaves_of_the_picture() -> bool:
	var code := FileAccess.get_file_as_string("res://hud/sight.gdshader")
	var part: float = minf(_hud._view.size.x, _hud._view.size.y) / _hud._view.size.y
	for row: Array in [[1, 0.47, "vec3(0.41, 0.445, 0.47)"], [2, 0.465, "vec3(0.43, 0.45, 0.465)"], [0, 0.0, "mix(half_way, black"]]:
		_hud.sight(row[0])
		t.check(is_equal_approx(_hud.sight_field(), row[1] * part) and row[2] in code, "picture %d: %s" % [row[0], _hud.sight_field()])
	return true


## The next suites build their own world.
func test_the_world_can_be_closed() -> bool:
	_v.seats.leave_all()
	_world.get_parent().queue_free()
	_world = null
	await _frame()
	await _frame()
	return true
