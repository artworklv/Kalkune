class_name Helper
extends RefCounted
## A worker of the page as a process of Bun, for a run without a page (the editor, the tests, the app of tools/app.sh). Frames on its
## stdin and stdout: [length, uint32][JSON of a question, or {file} with a long one] -> [length][answer], in the order of the questions.
## A process that ends is started again once. A second end is final: each question gets an empty answer and the player reads why.

const PIPE := 32768              ## bytes: a longer question goes through a file, a pipe does not take it at once
const STARTS := 1                ## new starts after an end

## The process is new and knows nothing of the questions before. The questions that waited get their empty answers after this signal,
## so what the owner tells the process here arrives first.
signal again

var _script := ""
var _args: PackedStringArray = []
var _title := ""
var _plain := false
var _starts := STARTS
var _pipe := {}
var _have := PackedByteArray()
var _sent := 0
var _answered := 0
var _open: Dictionary[int, PackedByteArray] = {}      ## `_plain`: the questions without an answer

signal _arrived(id: int, bytes: PackedByteArray)


## The directory with `build/` and `data/`: the checkout, or the resources in the app.
static func root() -> String:
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join("../Resources/kalkune").simplify_path()
	return ProjectSettings.globalize_path("res://").path_join("..").simplify_path()


## `script` = its path in the checkout; the app has it as one file without imports, and its own Bun. `title` = the text
## `app.lost.<title>` for the player after the last end. `plain` = the process keeps nothing between two questions: a new one gets
## the questions that waited, and nobody sees the end.
func _init(script: String, args: PackedStringArray = [], title := "", plain := false) -> void:
	_script = script
	_args = args
	_title = title
	_plain = plain
	if _start():
		(Engine.get_main_loop() as SceneTree).process_frame.connect(_read)


func _start() -> bool:
	var bun := "bun"
	if OS.has_feature("template"):
		bun = OS.get_executable_path().get_base_dir().path_join("bun")
	_pipe = OS.execute_with_pipe(bun, PackedStringArray([root().path_join(_script)]) + _args, false)
	if _pipe.is_empty():
		push_error("helper: no Bun for %s" % _script)
	return not _pipe.is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and not _pipe.is_empty():
		OS.kill(_pipe.pid)


## The process runs, or can start again.
func alive() -> bool:
	return not _pipe.is_empty()


## The answer to `question`, empty without a process.
func ask(question: Dictionary) -> PackedByteArray:
	_watch()      # a pipe without a reader would end the game with the question
	if _pipe.is_empty():
		return PackedByteArray()
	_sent += 1
	var id := _sent
	var raw := JSON.stringify(question).to_utf8_buffer()
	if _plain:
		_open[id] = raw
	_send(id, raw)
	while true:
		var got: Array = await _arrived
		if got[0] == id:
			return got[1]
	return PackedByteArray()


func _send(id: int, raw: PackedByteArray) -> void:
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


func _read() -> void:
	_take()
	_watch()


func _take() -> void:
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
		_open.erase(_answered)
		_arrived.emit(_answered, bytes)


## Looks if the process is there. One that ended is started again, but only STARTS times.
func _watch() -> void:
	if _pipe.is_empty() or OS.is_process_running(_pipe.pid):
		return
	_take()      # what it said before its end
	var first := _answered + 1
	var last := _sent
	_have.clear()
	var starts := _starts > 0 and _start()
	if starts:
		_starts -= 1
		push_warning("helper: %s ended, it starts again" % _script)
		if _plain:
			for id in range(first, last + 1):
				_send(id, _open[id])
			return
	else:
		_pipe = {}
		(Engine.get_main_loop() as SceneTree).process_frame.disconnect(_read)
		push_warning("helper: %s ended again, it stays off" % _script)
		_open.clear()
		if _title:
			Files.warn("app.lost.%s" % _title)
	_answered = last
	if starts:
		again.emit()
	for id in range(first, last + 1):
		_arrived.emit(id, PackedByteArray())
