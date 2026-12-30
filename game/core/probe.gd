class_name Probe
extends Node
## For tests in the browser: with ?debug in the address the page has `k16(code)`, which runs a GDScript expression with the
## `world` as its base and gives its value as text: k16('module("environment").choose({"hour": 2})'). Only with a server on
## this computer (`?server=ws://127.0.0.1:...`): no cheats (owner requirement 13).
## A run without a page has no address and no JavaScript: KALKUNE_PORT=<port> (0 = a free one) is its `?debug`, and the same
## commands come through a port of this computer (core/probe_door.gd). Only a debug build listens.

const PORT := "KALKUNE_PORT"
const NAMES: Array[String] = ["world", "Engine", "RenderingServer", "Performance"]

static var _run: JavaScriptObject


static func open(world: World) -> void:
	if not OS.has_feature("web"):
		var net := world.module(&"net")
		var own := door(world) if net != null and net.is_local(net._url) else null
		if own:
			own.commands["k16"] = func(code: String) -> String: return run(world, code)
		return
	if not str(JavaScriptBridge.eval("location.search")).contains("debug"):
		return
	var net := world.module(&"net")
	if net == null or not net.is_local(net._url):
		return
	_run = JavaScriptBridge.create_callback(func(args: Array) -> void:
		JavaScriptBridge.get_interface("window").k16text = run(world, str(args[0])))
	JavaScriptBridge.get_interface("window").k16run = _run
	JavaScriptBridge.eval("window.k16 = (code) => { k16run(code); return k16text; };")
	print("programs: %s" % JavaScriptBridge.eval("kalkune.programs ? JSON.stringify(kalkune.programs.file()) : 'plain'"))


## The value of the expression `code` as text, or the fault in it.
static func run(world: World, code: String) -> String:
	var e := Expression.new()
	var answer := e.parse(code, NAMES)
	var value: Variant = e.execute([world, Engine, RenderingServer, Performance], world) if answer == OK else null
	return e.get_error_text() if answer != OK or e.has_execute_failed() else str(value)


## The port that a run without a page opens for the tests, −1 = none: a release build and a page have none, whatever is asked.
static func port_of(debug_build: bool, web: bool, asked: String) -> int:
	if not debug_build or web or not asked.is_valid_int() or int(asked) < 0 or int(asked) > 65535:
		return -1
	return int(asked)


## This run has a door for the tests: it starts without the menu, as a page with ?debug.
static func wanted() -> bool:
	return port_of(OS.is_debug_build(), OS.has_feature("web"), OS.get_environment(PORT)) >= 0


## The door of this run, null = it has none. A module gives it its command: `door.commands[name]`.
static func door(world: World) -> ProbeDoor:
	if not wanted():
		return null
	var found := world.get_node_or_null(^"ProbeDoor") as ProbeDoor
	if found == null:
		found = ProbeDoor.new()
		found.name = "ProbeDoor"
		world.add_child(found)
		found.open(port_of(true, false, OS.get_environment(PORT)))
	return found if found.port else null
