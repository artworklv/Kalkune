class_name TownFiles
extends RefCounted
## The packs of web/src/territory/store.js by name ("tile/16_7"): from the worker of the page, else from build/tile, and what is
## missing there from a process (tools/tiles.mjs --serve).

## A pack that stays in the memory of the page: the game copies each run when it needs it.
class PagePack:
	extends Pack
	var _buffer: JavaScriptObject

	static func take(buffer: JavaScriptObject) -> PagePack:
		var pack := PagePack.new()
		pack._buffer = buffer
		var size := pack._part(0, 4).decode_u32(0)
		pack._base = (4 + size + 3) & ~3
		pack.doc = JSON.parse_string(pack._part(4, size).get_string_from_utf8())
		return pack

	func _part(at: int, n: int) -> PackedByteArray:
		return JavaScriptBridge.js_buffer_to_packed_byte_array(JavaScriptBridge.get_interface("kalkune").part(_buffer, at, n))

	func bytes(run: Array) -> PackedByteArray:
		return _part(_base + int(run[0]), int(run[1])) if run[1] > 0 else PackedByteArray()


signal arrived(name: String, pack: Pack, fault: String)

var _early: Dictionary[String, Array] = {}      # asked with `begin`: [pack, fault] when it is there
var _asked: Dictionary[String, Array] = {}      # name -> [number of the page, callback]
var _helper: Helper


func ask(name: String) -> void:
	if OS.has_feature("web"):
		var done := JavaScriptBridge.create_callback(func(args: Array) -> void:
			_come.call_deferred(name, null if args[0] == null else PagePack.take(args[0]), String(args[1])))
		_asked[name] = [int(JavaScriptBridge.get_interface("kalkune").tile(name, done)), done]
		return
	_asked[name] = []
	var path := Helper.root().path_join("build/tile").path_join(name)
	if FileAccess.file_exists(path):
		_come.call_deferred(name, Pack.open(FileAccess.get_file_as_bytes(path)), "")
	else:
		_ask_helper(name)


## The process writes the pack to a file: megabytes through its pipe would take many frames.
func _ask_helper(name: String) -> void:
	if _helper == null:
		var args: PackedStringArray = ["--serve"]
		if OS.has_feature("template"):      # the app is read-only; its models have the small textures already
			args.append_array([ProjectSettings.globalize_path("user://tiles"), Helper.root().path_join("models")])
		_helper = Helper.new("tools/tiles.mjs", args, "tiles", true)
	var bytes := await _helper.ask({"name": name})
	var answer: Dictionary = {"fault": "no process"} if bytes.is_empty() else JSON.parse_string(bytes.get_string_from_utf8())
	if answer.has("fault"):
		_come(name, null, answer.fault)
		return
	var pack := Pack.open(FileAccess.get_file_as_bytes(answer.path))
	if answer.has("once"):
		DirAccess.remove_absolute(answer.path)
	_come(name, pack, "")


func drop(name: String) -> void:
	if _asked.has(name) and OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").drop(_asked[name][0])
	_asked.erase(name)


func waits(name: String) -> bool:
	return _asked.has(name)


func _come(name: String, pack: Pack, fault: String) -> void:
	if _asked.erase(name):
		if _early.has(name):
			_early[name] = [pack, fault]
		arrived.emit(name, pack, fault)


## Asks for a pack that `fetch` takes later.
func begin(name: String) -> void:
	_early[name] = []
	ask(name)


## Waits for one pack; null after a fault.
func fetch(name: String) -> Pack:
	if not _early.has(name):
		begin(name)
	while _early[name].is_empty():
		await arrived
	var got: Array = _early[name]
	_early.erase(name)
	if got[1]:
		push_warning("territory: %s: %s" % [name, got[1]])
		if not Files.started:
			Files.stop(name)
	return got[0]
