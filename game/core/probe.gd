class_name Probe
extends Node
## For tests in the browser: with ?debug in the address the page has `k16(code)`, which runs a GDScript expression with the
## `world` as its base and gives its value as text: k16('module("environment").choose({"hour": 2})'). Only with a server on
## this computer (`?server=ws://127.0.0.1:...`): no cheats (owner requirement 13).

static var _run: JavaScriptObject


static func open(world: World) -> void:
	if not OS.has_feature("web") or not str(JavaScriptBridge.eval("location.search")).contains("debug"):
		return
	var net := world.module(&"net")
	if net == null or not net.is_local(net._url):
		return
	_run = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var e := Expression.new()
		var answer := e.parse(str(args[0]), ["world", "Engine", "RenderingServer", "Performance"])
		var value: Variant = e.execute([world, Engine, RenderingServer, Performance], world) if answer == OK else null
		JavaScriptBridge.get_interface("window").k16text = e.get_error_text() if answer != OK or e.has_execute_failed() else str(value))
	JavaScriptBridge.get_interface("window").k16run = _run
	JavaScriptBridge.eval("window.k16 = (code) => { k16run(code); return k16text; };")
	print("programs: %s" % JavaScriptBridge.eval("kalkune.programs ? JSON.stringify(kalkune.programs.file()) : 'plain'"))
