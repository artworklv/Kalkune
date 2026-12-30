class_name Cutter
extends Node
## The worker that cuts the world (web/src/destruction/index.js): in the page the worker that built the site, else a process of
## Bun with the same code. The answers come in the order of the questions.

signal again                     ## without a page: the process is new and knows only the file of the site (Helper)

var _helper: Helper              ## without a page
var _next := 0
var _open := 0
var _callbacks: Dictionary[int, JavaScriptObject] = {}

signal _arrived(id: int, bytes: PackedByteArray)


func _ready() -> void:
	if not OS.has_feature("web"):
		_helper = Helper.new("web/src/destruction/native.js", [Helper.root().path_join("build")], "holes")
		_helper.again.connect(again.emit)


## The answer to `question` ({op: …}), null after a fault.
func ask(question: Dictionary) -> Pack:
	_open += 1
	var bytes := await _helper.ask(question) if _helper else await _ask_page(question)
	_open -= 1
	return Pack.open(bytes)


func _ask_page(question: Dictionary) -> PackedByteArray:
	_next += 1
	var id := _next
	_callbacks[id] = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var bytes := PackedByteArray()
		if args[0] == null:
			push_error("destruction: %s" % args[1])
		else:
			bytes = JavaScriptBridge.js_buffer_to_packed_byte_array(args[0])
		_arrived.emit.call_deferred(id, bytes))
	JavaScriptBridge.get_interface("kalkune").ask(JSON.stringify(question), _callbacks[id])
	while true:
		var got: Array = await _arrived
		if got[0] == id:
			_callbacks.erase(id)
			return got[1]
	return PackedByteArray()


## No question waits for its answer.
func idle() -> bool:
	return _open == 0


## Numbers for a question.
static func packed(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes)
