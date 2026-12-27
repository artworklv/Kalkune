class_name TownFiles
extends RefCounted
## The packs of web/src/territory/store.js by name ("tile/16_7"): from the worker of the page, else from build/tile
## (tools/tiles.mjs makes what is missing there).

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


func ask(name: String) -> void:
	if OS.has_feature("web"):
		var done := JavaScriptBridge.create_callback(func(args: Array) -> void:
			_come.call_deferred(name, null if args[0] == null else PagePack.take(args[0]), String(args[1])))
		_asked[name] = [int(JavaScriptBridge.get_interface("kalkune").tile(name, done)), done]
		return
	_asked[name] = []
	var root := ProjectSettings.globalize_path("res://").path_join("..").simplify_path()
	var path := root.path_join("build/tile").path_join(name)
	var log: Array = []
	if not FileAccess.file_exists(path) and OS.execute("bun", [root.path_join("tools/tiles.mjs"), name], log, true) != 0:
		_come.call_deferred(name, null, "".join(log))
		return
	_come.call_deferred(name, Pack.open(FileAccess.get_file_as_bytes(path)), "")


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
