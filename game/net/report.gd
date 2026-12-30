class_name Report
extends Node
## What the page tells the server about itself (the message `clog`): the errors and warnings of the engine, the speed in each minute, and
## once the load. web/src/faults.js sums, bounds and sends them; nothing goes out before `welcome.clog` says that the server knows the
## message, because an older one ends the link at an unknown event. A game without a page (the app) has `Faults` (faults.gd) for the same
## work, and its load says that it is the app, with its version and its graphics card.
##
## A release build tells `push_error`, `push_warning` and the checks inside the engine. The errors of the script machine itself (a call on
## nothing, an index past the end) are not compiled into it: only a debug build tells those (tools/build.sh --debug).

const MINUTE := 60.0
const WAIT := 1.0                ## s: the errors go to the page together
const KINDS := 32                ## different texts in that time
const STEP := 0.5                ## ms
const STEPS := 500               ## up to 250 ms; a longer frame counts as the last one
const LEAST := 60                ## a minute with fewer frames is a hidden page
const HIDDEN := 1.0              ## s: a longer frame is a hidden page too
const LATE := 1.5                ## times the usual frame

## Takes each error of the engine. It may be called on any thread and in any place: it only counts.
class Ear extends Logger:
	var _lock := Mutex.new()
	var _heard := {}             ## [kind, text] -> how often

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		var said := rationale if rationale else code
		if not file.ends_with("variant_utility.cpp"):      # push_error and push_warning: the text tells the place
			said += " (%s:%d)" % [file.get_file(), line]
		var key := ["warn" if error_type == ERROR_TYPE_WARNING else "error", said.left(300)]
		_lock.lock()
		if _heard.size() < KINDS or _heard.has(key):
			_heard[key] = _heard.get(key, 0) + 1
		_lock.unlock()

	func take() -> Dictionary:
		if _heard.is_empty():
			return _heard
		_lock.lock()
		var out := _heard
		_heard = {}
		_lock.unlock()
		return out

## The stages of the loading (main.gd): ms at the end of each, and what each module took.
static var stages := {}
static var modules := {}

var tell := Callable()           ## (kind, text, count); a test sets it
var faults: Faults               ## without a page: what web/src/faults.js is for the page
var chosen := 0                  ## ms: the player chose to play, the load of the world begins

var _ear := Ear.new()
var _page: JavaScriptObject
var _in := WAIT
var _left := MINUTE
var _frames := PackedInt32Array()
var _loaded := false


func _init() -> void:
	name = "Report"
	_frames.resize(STEPS)
	if OS.has_feature("web"):
		_page = JavaScriptBridge.get_interface("kalkune").faults
		tell = func(kind: String, text: String, n: int) -> void: _page.note(kind, text, n)
	else:
		faults = Faults.new()
		tell = func(kind: String, text: String, n: int) -> void: faults.note(kind, text + (app_words() if kind == "load" else ""), n)
	OS.add_logger(_ear)


func _exit_tree() -> void:
	OS.remove_logger(_ear)


## The server of this link takes the reports. The first one is the load.
func open(yes: bool) -> void:
	if yes and not _loaded:
		_loaded = true
		_tell("load", load_of(chosen, Time.get_ticks_msec(), stages, modules))
	if _page:
		_page.open(yes)
	else:
		faults.open(yes)


static func mark(stage: StringName) -> void:
	stages[stage] = Time.get_ticks_msec()


## " version=947aedd77b4f on app run 52617138586 / macOS 15.2 / Apple M2, 4.1 Metal - 89.3": the end of the load line of a game without a
## page, where the page has " version=<commit> on Chrome 143 / mac / webgl2". `build` = `version.json` of the app (AppUpdate.build).
static func app_of(build: Dictionary, system: String, card: String) -> String:
	return " version=%s on app%s / %s / %s" % [str(build.sha).left(12) if build.has("sha") else "dev", " run %d" % int(build.run) if build.has("run") else "", system, card if card else "no card"]


static func app_words() -> String:
	var card := RenderingServer.get_video_adapter_name()
	var driver := RenderingServer.get_video_adapter_api_version()
	var version := OS.get_version().get_slice(" ", 0)      # macOS: "15.2"; a Linux without a number gives the build line of its kernel
	return app_of(AppUpdate.build(), OS.get_name() + (" " + version if version.left(1).is_valid_int() else ""), ", ".join([card, driver].filter(func(word: String) -> bool: return word != "")))


## "play=30.1 s file=0.2 site=3.0 modules=10.1(players 2.0 plants 1.7 glass 1.2) shaders=11.0 calm=0.4 click=58.2 join=0.5": the seconds after Play,
## one after the other. `click` = the world was ready and the page waited for the click that takes the mouse. The page adds its own (web/src/stages.js): both are 300 letters at most.
static func load_of(from: int, now: int, at: Dictionary, took: Dictionary) -> String:
	var out := "play=%.1f s" % ((now - from) / 1000.0)
	var last := from
	for stage: StringName in [&"file", &"site", &"modules", &"shaders", &"calm", &"click"]:
		if at.has(stage):
			out += " %s=%.1f" % [stage, maxi(at[stage] - last, 0) / 1000.0]
			last = at[stage]
			if stage == &"modules":
				var names := took.keys()
				names.sort_custom(func(a: StringName, b: StringName) -> bool: return took[a] > took[b])
				out += "(%s)" % " ".join(names.slice(0, 3).map(func(n: StringName) -> String: return "%s %.1f" % [n, took[n] / 1000.0]))
	return out + " join=%.1f" % ((now - last) / 1000.0)


## `world` = null before the game runs: then the frames do not count.
func step(delta: float, world: World) -> void:
	if faults:
		faults.step()
	_in -= delta
	if _in <= 0.0:
		_in = WAIT
		take_all()
	if world == null or delta > HIDDEN:
		return
	_frames[mini(int(delta * 1000.0 / STEP), STEPS - 1)] += 1
	_left -= delta
	if _left <= 0.0:
		_left = MINUTE
		var speed := speed_of(_frames)
		_frames.fill(0)
		if speed:
			_tell("perf", "%s %s" % [speed, _sight(world)])


## The errors since the last call go to the page.
func take_all() -> void:
	var heard := _ear.take()
	for key: Array in heard:
		_tell(key[0], key[1], heard[key])


## "fps=60 late=1.2%" of the frames by their length; "" = too few.
static func speed_of(frames: PackedInt32Array) -> String:
	var all := 0
	for n in frames:
		all += n
	if all < LEAST:
		return ""
	var usual := 0
	var before := 0
	while before + frames[usual] <= all / 2:
		before += frames[usual]
		usual += 1
	var ms := (usual + 0.5) * STEP
	var late := 0
	for i in range(ceili(ms * LATE / STEP), frames.size()):
		late += frames[i]
	return "fps=%d late=%.1f%%" % [roundi(1000.0 / ms), 100.0 * late / all]


func _sight(world: World) -> String:
	var view := DisplayServer.window_get_size()
	var env := world.module(&"environment")
	var zombies := world.module(&"zombies")
	var camera := get_viewport().get_camera_3d()
	var seen := 0
	if zombies and camera:
		for z: Zombie in zombies.all.values():
			seen += int(camera.is_position_in_frustum(z.position))
	return "picture=%dx%d@%d%% %szombies=%d video=%dMB" % [view.x, view.y, roundi((env.picture_scale() if env else 1.0) * 100.0), env.picture_told() + " " if env else "", seen, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0]


func _tell(kind: String, text: String, n := 1) -> void:
	if tell.is_valid():
		tell.call(kind, text, n)
