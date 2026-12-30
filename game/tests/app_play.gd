extends SceneTree
## The game without a page as a player on a server of this computer (tools/app_play.mjs starts it). It enters as `-- join=<name>`
## says, or with `watch=1` as a spectator (the server gives a spectator nothing to move), and tells each second what it sees, as a line
## `play: {…}`. The other parameters, all in s after `welcome`:
##   siege=<s>             he starts a great siege: the server gives him zombies to move
##   sit=<s>               he takes the driver's seat of the nearest car, and each second the car gets a push up
##   hide=<s> show=<s>     the window goes away (minimized) and comes back
##   stall=<s> long=<s>    the thread of the game stands still for `long` s
##   shot=<file>           a picture of the window when the server refused him (`closed`)
##   end=<s>               the game ends

const PUSH := 2.5                ## m/s up for the car
const JUMP := 5.0                ## m in a frame: the server put the car at another place

var _opt := {}
var _net: Node
var _world: Node                 ## World; a script of the engine cannot name the classes that need an autoload
var _began := 0                  ## ms: `welcome`
var _told := 0
var _frames := 0
var _longest := 0                ## ms: the longest frame since the last line
var _frame_at := 0
var _zombies: Dictionary[int, Vector3] = {}
var _cars: Dictionary[int, Vector3] = {}
var _car_way: Array[float] = [0.0, 0.0]
var _done: Dictionary[String, bool] = {}
var _car := -1


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		_opt[arg.get_slice("=", 0)] = arg.get_slice("=", 1)
	change_scene_to_file("res://main.tscn")
	process_frame.connect(_frame)


func _due(what: String) -> bool:
	if not _opt.has(what) or _done.has(what) or Time.get_ticks_msec() - _began < float(_opt[what]) * 1000.0:
		return false
	_done[what] = true
	return true


func _frame() -> void:
	var now := Time.get_ticks_msec()
	_frames += 1
	_longest = maxi(_longest, now - _frame_at) if _frame_at else 0
	_frame_at = now
	if _net == null:
		var world: Variant = current_scene.get("world") if current_scene else null
		if world == null or world.module(&"net") == null:
			return
		_world = world
		_net = _world.module(&"net")
		_net.welcomed.connect(func() -> void:
			_began = Time.get_ticks_msec()
			_say({"welcome": _net.my_id, "there": _net.welcome.players.size(), "origin": _net._link.origin}))
		_net.closed.connect(_closed)
	if _opt.has("watch") and not _done.has("watch"):
		var menu: Node = _world.module(&"menu")
		if menu and menu.world:
			_done["watch"] = true
			menu._choose({"spectate": true})
	if _began == 0 or _net.my_id == 0:
		return
	if _due("siege"):
		_net.send({"t": "siege", "on": true})
	if _due("sit"):
		_sit()
	if _due("hide"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	if _due("show"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	if _due("stall"):
		_say({"stands": float(_opt.long)})
		OS.delay_msec(int(float(_opt.long) * 1000.0))
		_say({"stood": (Time.get_ticks_msec() - now) / 1000.0})
		_frame_at = Time.get_ticks_msec()
	for v: Node3D in _world.module(&"vehicles").list:      # each frame: a car that jumps is back at its place after a second
		if _cars.has(v.c) and v.position.distance_to(_cars[v.c]) < JUMP:
			_car_way[0 if v.is_mine() else 1] += v.position.distance_to(_cars[v.c])
		_cars[v.c] = v.position
	if now - _told >= 1000:
		_told = now
		_tell(now)
	if _due("end"):
		quit()


func _say(what: Dictionary) -> void:
	print("play: " + JSON.stringify(what, "", false))


func _closed(reason: String) -> void:
	_say({"closed": reason, "text": I18n.text(reason) if reason else "", "mode": _net.mode, "id": _net.my_id, "link": _net.connected})
	if _net.mode != "menu":          # the game tries again by itself
		return
	if _opt.has("shot") and reason:
		for i in 30:
			await process_frame
		root.get_texture().get_image().save_png(_opt.shot)
		_say({"shot": _opt.shot})
	if _opt.has("end"):
		quit()


## The nearest car: he stands beside it and asks the server for the seat of the driver.
func _sit() -> void:
	var vehicles: Node = _world.module(&"vehicles")
	var best: Node3D
	for v: Node3D in vehicles.list:
		if not v.kind.armour and (best == null or v.position.distance_squared_to(_world.player.position) < best.position.distance_squared_to(_world.player.position)):
			best = v
	if best == null:
		return
	_car = best.c
	_world.player.place(best.position + best.basis.x * 1.6 + Vector3.UP * 0.3, 0.0)
	create_timer(0.5).timeout.connect(func() -> void: _net.send({"t": "sit", "c": _car, "s": 0}))


func _tell(now: int) -> void:
	var zombies: Node = _world.module(&"zombies")
	var vehicles: Node = _world.module(&"vehicles")
	var players: Node = _world.module(&"players")
	var own := 0
	var moved := [0.0, 0.0]          # m in this second: the own zombies, those of the others
	for id: int in zombies.all:
		var z: RefCounted = zombies.all[id]
		var mine: bool = z.own == _net.my_id
		var at: Vector3 = z.position if mine else z.draw
		own += int(mine)
		if _zombies.has(id):
			moved[0 if mine else 1] += at.distance_to(_zombies[id])
		_zombies[id] = at
	var cars := [0, _car_way[0], _car_way[1]]      # the own cars, m in this second: the own ones, those of the others
	_car_way = [0.0, 0.0]
	for v: Node3D in vehicles.list:
		if v.is_mine() and v.c == _car:
			v.body.kick(Vector3.UP * v.kind.mass * PUSH, v.position)
		cars[0] += int(v.is_mine())
	_say({"s": snappedf((now - _began) / 1000.0, 0.1), "link": _net.connected, "ping": snappedf(_net.ping, 0.01), "players": players.list.values().map(func(p: RefCounted) -> String: return p.name),
		"zombies": zombies.all.size(), "own": own, "moved": [snappedf(moved[0], 0.01), snappedf(moved[1], 0.01)], "cars": [cars[0], snappedf(cars[1], 0.01), snappedf(cars[2], 0.01)],
		"frames": _frames, "longest": _longest, "window": DisplayServer.window_get_mode(), "draws": DisplayServer.window_can_draw()})
	_frames = 0
	_longest = 0
