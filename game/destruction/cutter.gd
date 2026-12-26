class_name Cutter
extends Node
## The worker that cuts the world (web/src/destruction/index.js): in the page the worker that built the site, else a process of
## Bun with the same code. The answers come in the order of the questions.

var _pipe: Dictionary = {}
var _have := PackedByteArray()
var _next := 0
var _answered := 0
var _open := 0
var _callbacks: Dictionary[int, JavaScriptObject] = {}

signal _arrived(id: int, bytes: PackedByteArray)


func _ready() -> void:
	set_process(not OS.has_feature("web"))
	if OS.has_feature("web"):
		return
	var root := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	_pipe = OS.execute_with_pipe("bun", [root.path_join("web/src/destruction/native.js"), root.path_join("build")], false)
	if _pipe.is_empty():
		push_error("destruction: no Bun for the native run")


func _exit_tree() -> void:
	if not _pipe.is_empty():
		OS.kill(_pipe.pid)


## The answer to `question` ({op: …}), null after a fault.
func ask(question: Dictionary) -> Pack:
	_next += 1
	_open += 1
	var id := _next
	var text := JSON.stringify(question)
	if OS.has_feature("web"):
		_callbacks[id] = JavaScriptBridge.create_callback(func(args: Array) -> void:
			var bytes := PackedByteArray()
			if args[0] == null:
				push_error("destruction: %s" % args[1])
			else:
				bytes = JavaScriptBridge.js_buffer_to_packed_byte_array(args[0])
			_arrived.emit.call_deferred(id, bytes))
		JavaScriptBridge.get_interface("kalkune").ask(text, _callbacks[id])
	else:
		var raw := text.to_utf8_buffer()
		if raw.size() > 32768:      # more than a pipe takes at once
			var path := OS.get_cache_dir().path_join("kalkune-%d-%d.json" % [OS.get_process_id(), id])
			FileAccess.open(path, FileAccess.WRITE).store_buffer(raw)
			raw = JSON.stringify({"file": path}).to_utf8_buffer()
		var head := PackedByteArray()
		head.resize(4)
		head.encode_u32(0, raw.size())
		_pipe.stdio.store_buffer(head)
		_pipe.stdio.store_buffer(raw)
	while true:
		var got: Array = await _arrived
		if got[0] == id:
			_callbacks.erase(id)
			_open -= 1
			return Pack.open(got[1])
	return null


func _process(_delta: float) -> void:
	while true:
		var part: PackedByteArray = _pipe.stdio.get_buffer(1 << 20)
		if part.is_empty():
			break
		_have.append_array(part)
	while _have.size() >= 4 and _have.size() >= 4 + _have.decode_u32(0):
		var size := _have.decode_u32(0)
		var bytes := _have.slice(4, 4 + size)
		_have = _have.slice(4 + size)
		_answered += 1
		_arrived.emit(_answered, bytes)


## No question waits for its answer.
func idle() -> bool:
	return _open == 0


## Numbers for a question.
static func packed(bytes: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(bytes)
