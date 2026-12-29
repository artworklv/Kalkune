class_name Helper
extends RefCounted
## A worker of the page as a process of Bun, for a run without a page (the editor, the tests, the app of tools/app.sh). Frames on its
## stdin and stdout: [length, uint32][JSON of a question, or {file} with a long one] -> [length][answer], in the order of the questions.

const PIPE := 32768              ## bytes: a longer question goes through a file, a pipe does not take it at once

var _pipe := {}
var _have := PackedByteArray()
var _sent := 0
var _answered := 0

signal _arrived(id: int, bytes: PackedByteArray)


## The directory with `build/` and `data/`: the checkout, or the resources in the app.
static func root() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join("../Resources/kalkune").simplify_path()
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()


## `script` = its path in the checkout; the app has it as one file without imports, and its own Bun.
func _init(script: String, args: PackedStringArray = []) -> void:
	var bun := "bun"
	var path := root().path_join(script)
	if OS.has_feature("template"):
		bun = OS.get_executable_path().get_base_dir().path_join("bun")
	_pipe = OS.execute_with_pipe(bun, PackedStringArray([path]) + args, false)
	if _pipe.is_empty():
		push_error("helper: no Bun for %s" % script)
		return
	(Engine.get_main_loop() as SceneTree).process_frame.connect(_read)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and not _pipe.is_empty():
		OS.kill(_pipe.pid)


## The answer to `question`, empty without a process.
func ask(question: Dictionary) -> PackedByteArray:
	if _pipe.is_empty():
		return PackedByteArray()
	_sent += 1
	var id := _sent
	var raw := JSON.stringify(question).to_utf8_buffer()
	if raw.size() > PIPE:
		var path := OS.get_cache_dir().path_join("kalkune-%d-%d.json" % [_pipe.pid, id])
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_buffer(raw)
		file.close()
		raw = JSON.stringify({"file": path}).to_utf8_buffer()
	var head := PackedByteArray()
	head.resize(4)
	head.encode_u32(0, raw.size())
	_pipe.stdio.store_buffer(head)
	_pipe.stdio.store_buffer(raw)
	while true:
		var got: Array = await _arrived
		if got[0] == id:
			return got[1]
	return PackedByteArray()


func _read() -> void:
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
