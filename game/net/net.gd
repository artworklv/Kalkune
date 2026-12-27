extends Node
## The link to the game server (kalkune-16-server, protocol 17). Text frames carry JSON events; binary frames (little
## endian, byte 0 = type): 1 = the own state (out), 2 = the snapshot of the players that moved (in), 3 / 4 / 5 = `shot`,
## `land`, `rico` of the bullets of the others (in, they come as `event`), 6 = the state of a car that this page drives
## (out), 7 = the cars that changed (in), 8 = the zombies (in), 9 = the zombies that this page moves (out).

signal opened
signal closed(reason: String)                          ## the text key of the old game, or ""
signal mode_changed(mode: String, problem: String)
signal welcomed                                        ## after `welcome` of the server
signal event(ev: Dictionary)
signal snapshot(data: PackedByteArray)
signal cars(data: PackedByteArray)
signal zombies(data: PackedByteArray)

const PROTO := 17                ## another number of the server: it answers `stale`, and the player reloads the page
const PRODUCTION := "wss://k16.70-34-221-126.sslip.io/ws"
const PARTS := ["doors", "panes", "lamps", "switches", "panels", "meters", "curtains"]      ## the order of the server
const SEND := 1.0 / 30.0         ## s: the tick of the server
const SEND_SPECTATOR := 0.25
const PING := 2.0                ## s; the server closes a link that is silent for 30 s
const RETRY := 3.0               ## s: a spectator joins again
const CAR_FRAME := 36
const NONE := 255                ## no weapon

var my_id := 0
var welcome := {}
var mode := "menu"               ## menu, play, spec
var alive := false               ## the own player; module `players` sets it
var alone := false               ## he plays or watches without a server (`is_alone`): no `welcome`, no other players
var player_name := ""
var look := 0
var signed := false              ## this connection has the profile
var profile := Profile.new()
var language := "en": set = _set_language
var ping := -1.0                 ## ms, the smoothed round trip; −1 = no answer yet
var weapon := NONE               ## the gun in the hand; `weapons` sets it
var device := false              ## its laser or light is on
var kit := {}                    ## {k, m}, sent with `join`
var seated := false              ## `vehicles`: the own player sits in a car
var lean := false                ## … and leans out of the window
var playout := Playout.new()
var time := INF                  ## the server time to show in this frame (100 ms behind the newest snapshot)

var connected: bool: get = _is_connected

## The modules that a page needs before it may join the players (`complete`).
var modules: Array[StringName] = load("res://main.gd").MODULES

var _world: World
var _page := {}                  ## the parameters of the address
var _url := PRODUCTION
var _socket: WebSocketPeer
var _access := {}
var _was_open := false
var _ping_in := 0.0
var _send_in := 0.0
var _retry := 0.0
var _seen := 0                   ## ms: the last poll
var _state := PackedByteArray()
var _sent := PackedByteArray()
var _car_sent: Dictionary[int, PackedByteArray] = {}
var _keep: JavaScriptObject


func _init() -> void:
	if OS.has_feature("web"):
		_page = JSON.parse_string(JavaScriptBridge.eval("JSON.stringify(Object.fromEntries(new URLSearchParams(location.search)))", true))
	_url = _page.get("server", OS.get_environment("KALKUNE_SERVER") if OS.has_environment("KALKUNE_SERVER") else PRODUCTION)


func setup(world: World) -> void:
	_world = world
	_state.resize(18)
	_state[0] = 1
	world.site.used.connect(func(index: int, angle: float) -> void: send_part("door", index, angle))
	event.connect(_table)
	if OS.has_feature("web"):
		# a hidden tab draws no frame: the link lives on a timer of the page then
		_keep = JavaScriptBridge.create_callback(func(_args: Array) -> void:
			if Time.get_ticks_msec() - _seen > 900:
				_poll(1.0))
		JavaScriptBridge.get_interface("window").setInterval(_keep, 1000)
	if _page.has("debug"):
		var debug: Node = load("res://net/debug.gd").new()
		debug.world = world
		debug.may_change = is_local(_url)
		add_child(debug)
	# for tests: `?join=<name>&look=<n>` enters without the menu
	if _page.has("join"):
		world.built.connect(func() -> void: play(_page.join, int(_page.get("look", 0)), {}))


## All modules of the game are in this build.
func complete() -> bool:
	return modules.all(func(title: StringName) -> bool: return ResourceLoader.exists("res://%s/%s.gd" % [title, title]))


## The owner's acceptance of the whole port (docs/parity.md). All modules can be there before it, and the server of the players can
## have a newer protocol: then it would refuse the page. Only the pull request of the acceptance sets this to true.
const ACCEPTED := false
var accepted := ACCEPTED            ## a test changes it


## The server of the players gives a page the zombies and the cars near it to move. A page without all modules cannot move
## them: they would stand still for everybody. So it stays alone; only a server for tests takes it.
func is_alone() -> bool:
	return not is_local(_url) and not (accepted and complete())


## Joins the game. `access`: {"pass"} or {"token"} of the profile, or {} = a guest.
func play(title: String, body: int, access: Dictionary) -> void:
	_start("play", title, body, access)


func spectate() -> void:
	_start("spec", "", 0, {})


## Back to the menu.
func leave() -> void:
	_end("")


func forget() -> void:
	send({"t": "forget"})


func _start(to: String, title: String, body: int, access: Dictionary) -> void:
	_drop()
	_access = access
	player_name = title
	look = body
	mode = to
	alone = is_alone()
	if alone:
		_access = {}
		alive = mode == "play"
		if alive and _world:
			var spawn: Dictionary = _world.meta.spawn
			_world.player.place(Vector3(spawn.x, spawn.y + 0.05, spawn.z), PI)
	mode_changed.emit(mode, "")
	_connect()


## The only place that makes a socket.
func _connect() -> void:
	if is_alone():
		return
	_drop()
	_socket = WebSocketPeer.new()
	# `welcome` of a full game has some 100 KB; a hidden tab gets the frames of a whole second at once
	_socket.inbound_buffer_size = 4 << 20
	_socket.outbound_buffer_size = 1 << 20
	_socket.max_queued_packets = 8192
	if not OS.has_feature("web"):
		_socket.handshake_headers = ["Origin: http://127.0.0.1:5173"]
	var err := _socket.connect_to_url(_url)
	if err != OK:
		push_warning("net: %s: %s" % [_url, error_string(err)])
		_lost.call_deferred()


## Forgets the link without a report.
func _drop() -> void:
	if _socket:
		_socket.close()
	_socket = null
	_was_open = false
	_retry = 0.0
	ping = -1.0
	signed = false
	alive = false
	alone = false
	my_id = 0
	welcome = {}
	time = INF
	playout.reset()
	_sent.clear()
	_car_sent.clear()


func _is_connected() -> bool:
	return _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN


## The link is gone: a player goes back to the menu, a spectator tries again.
func _lost() -> void:
	if mode == "spec":
		_drop()
		closed.emit("net.offline")
		_retry = RETRY
	else:
		_end("net.offline")


func _end(reason: String) -> void:
	_drop()
	mode = "menu"
	closed.emit(reason)
	mode_changed.emit(mode, reason)


func send(ev: Dictionary) -> void:
	if connected:
		_socket.send_text(JSON.stringify(ev, "", false, true))


## A binary frame that the caller packed.
func send_bytes(data: PackedByteArray) -> void:
	if connected:
		_socket.send(data)


## A part of a house that all players see in the same state: door, sw, panel, meter, curtain.
func send_part(kind: String, index: int, value: Variant) -> void:
	if mode == "play" and alive:
		send({"t": "set", "k": kind, "i": index, "v": value})


## A car frame (type 6, byte 1 = the car): goes out when bytes 2..35 differ from the last one of that car.
func send_car(frame: PackedByteArray) -> void:
	if not connected or frame.size() != CAR_FRAME or _car_sent.get(frame[1]) == frame:
		return
	_car_sent[frame[1]] = frame.duplicate()
	_socket.send(frame)


func _set_language(to: String) -> void:
	if to == language:
		return
	language = to
	send({"t": "lang", "l": to})
	if signed:
		send({"t": "save", "lang": to})


func _process(delta: float) -> void:
	_poll(delta)
	time = playout.time(Time.get_ticks_usec() / 1e6, delta)
	if not connected or my_id == 0:
		return
	_send_in -= delta
	if _send_in > 0.0 or not (mode == "spec" or (mode == "play" and alive)):
		return
	# a steady 30 Hz also when the frames do not divide it
	var step := SEND if mode == "play" else SEND_SPECTATOR
	_send_in = maxf(_send_in + step, 0.0)
	_send_state()


func _poll(delta: float) -> void:
	_seen = Time.get_ticks_msec()
	if _retry > 0.0:
		_retry -= delta
		if _retry <= 0.0 and mode == "spec":
			_connect()
	if _socket == null:
		return
	var socket := _socket
	socket.poll()
	if socket.get_ready_state() == WebSocketPeer.STATE_OPEN and not _was_open:
		_was_open = true
		_ping_in = 0.0
		opened.emit()
		_join()
	while socket.get_available_packet_count() > 0:
		var data := socket.get_packet()
		if socket.was_string_packet():
			_text(JSON.parse_string(data.get_string_from_utf8()))
		elif data.size() > 0:
			_binary(data)
		if socket != _socket:             # an event closed this link
			return
	if socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_lost()
		return
	_ping_in -= delta
	if _was_open and _ping_in <= 0.0:
		_ping_in = PING
		send({"t": "ping", "c": Time.get_ticks_usec() / 1000.0})


## The server at `url` runs on this computer: a server for tests. All others are servers of players.
static func is_local(url: String) -> bool:
	var host := url.get_slice("://", 1).get_slice("/", 0)
	return not host.contains("@") and host.get_slice(":", 0) in ["127.0.0.1", "localhost"]


func _join() -> void:
	var ev := {"t": "join", "name": player_name, "spec": mode == "spec", "look": look, "lang": language, "v": PROTO, "n": part_counts(_world.meta, _world.kv)}
	if kit.has("k"):
		ev.k = kit.k
		ev.m = kit.m
	ev.merge(_access)
	_access = {}             # the code word does not stay in the memory
	send(ev)


## How many parts of each kind each house has: the server refuses a page with other numbers.
static func part_counts(meta: Dictionary, kv: Dictionary) -> Array[int]:
	var out: Array[int] = []
	for house: Dictionary in meta.houses + [kv.houses]:
		for kind: String in PARTS:
			out.append(int(house.get(kind, 0)))
	for pane: Dictionary in meta.get("extraPanes", []):
		out[int(pane.h) * PARTS.size() + PARTS.find("panes")] += 1
	return out


func _text(ev: Variant) -> void:
	if not ev is Dictionary or not ev.has("t"):
		return
	match ev.t:
		"pong":
			var trip := Time.get_ticks_usec() / 1000.0 - float(ev.c)
			ping = trip if ping < 0.0 else ping + (trip - ping) * 0.3
			return
		"full":
			_end("net.fullSpec" if mode == "spec" else "net.full")
			return
		"stale":
			push_warning("net: the server has protocol %s, this page %d" % [ev.v, PROTO])
			_end("net.stale")
			return
		"auth":
			if ev.ok:
				signed = true
				profile.accept(player_name, ev.get("token"))
			else:
				profile.refuse(ev.why)
				_end("")
				return
		"profile":
			if not profile.take(ev):
				send({"t": "save", "look": look})
			elif my_id == 0:
				look = int(ev.get("look", look))
		"welcome":
			if not ev.has("tables"):
				_end("net.updating")
				return
			my_id = int(ev.id)
			welcome = ev
			playout.reset()
			event.emit(ev)
			welcomed.emit()
			return
	event.emit(ev)


func _binary(data: PackedByteArray) -> void:
	match data[0]:
		2, 7, 8:
			if data.size() < 10:
				return
			if data[0] != 8:
				playout.arrive(data.decode_double(1), Time.get_ticks_usec() / 1e6)
			(snapshot if data[0] == 2 else cars if data[0] == 7 else zombies).emit(data)
		_:
			var ev := bullet_event(data)
			if not ev.is_empty():
				event.emit(ev)


## A binary bullet frame as the event that `event` gives.
static func bullet_event(data: PackedByteArray) -> Dictionary:
	var size := data.size()
	if data[0] == 3 and size >= 32:
		return {"t": "shot", "id": data.decode_u16(1), "w": data[3], "s": data.decode_u32(4), "o": _vec(data, 8), "d": _vec(data, 20)}
	if data[0] == 4 and size >= 37:
		var n := [data[34], data[35], data[36]]
		if size < 37 + 2 * (n[0] + n[1] + n[2]):
			return {}
		var ev := {"t": "land", "id": data.decode_u16(1), "w": data[3], "s": data.decode_u32(4), "o": _vec(data, 8), "p": _vec(data, 20)}
		var at := 37
		for i in 3:
			var list: Array[int] = []
			for k: int in n[i]:
				list.append(data.decode_u16(at))
				at += 2
			ev["glm"[i]] = list
		if data.decode_u16(32):
			ev.hit = data.decode_u16(32)
		return ev
	if data[0] == 5 and size >= 47:
		return {"t": "rico", "id": data.decode_u16(1), "s": data.decode_u32(3), "p": _vec(data, 7), "d": _vec(data, 19), "n": _vec(data, 31), "v": data.decode_float(43)}
	return {}


## As in the JSON events: a list of 3 numbers.
static func _vec(data: PackedByteArray, at: int) -> Array[float]:
	return [data.decode_float(at), data.decode_float(at + 4), data.decode_float(at + 8)]


## The doors of `welcome` and of `set`.
func _table(ev: Dictionary) -> void:
	if ev.t == "welcome":
		for d in _world.site.doors:
			if d.target != 0.0 or d.angle != 0.0:
				_world.site.turn(d.index, 0.0, true)
		for row: Array in ev.tables.door:
			_world.site.turn(int(row[0]), float(row[1]), true)
	elif ev.t == "set" and ev.k == "door":
		_world.site.turn(int(ev.i), float(ev.v))
	elif ev.t == "gates":
		for row: Array in ev.d:
			_world.site.turn(int(row[0]), float(row[1]), true)


func _send_state() -> void:
	var p := _world.player
	var flags := 0
	if mode == "play":
		# on foot bit 1 = looks round a corner, to the right with bit 6, else to the left; at a sill nobody does it
		var side := 0.0 if seated or absf(p.peek) < 0.35 else p.peek
		flags = int(p.crouched) | (2 if (seated and lean) or side != 0.0 else 0) | (4 if p.prone else 0) | (8 if device else 0) \
			| (16 if p.under else 0) | (32 if p.swims else 0) | (64 if p.mounted or side > 0.0 else 0)
	pack_state(_state, p.position, p.yaw, p.pitch, flags, weapon if mode == "play" else NONE)
	# the server sends a player to the others only when its state changed
	if _state == _sent:
		return
	_sent = _state.duplicate()
	_socket.send(_state)


static func pack_state(to: PackedByteArray, at: Vector3, yaw: float, pitch: float, flags: int, gun: int) -> void:
	for i in 3:
		to.encode_s32(1 + 4 * i, roundi(at[i] * 100.0))
	to.encode_s16(13, roundi(wrapf(yaw, -PI, PI) * 10000.0))
	to.encode_s8(15, clampi(roundi(pitch * 80.0), -127, 127))
	to[16] = flags
	to[17] = gun
