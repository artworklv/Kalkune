extends Node
## The files that are not in the build: models and data from the page (web) or from `build/` of the checkout (editor, tests).

const FLAT := "flat"      ## for Glb: static models
const SCENE := "scene"    ## for GLTFDocument: skeletons and clips
const SITE := "site"      ## the site as a Pack; the path is the directory of the models
const NOISE := "noise"    ## the noise of the weather as RGB bytes
const LAMPS := "lamps"    ## the lamps of the site as a Pack
const CURTAINS := "curtains"
const PLANTS := "plants"
const RAW := "raw"

var _callbacks: Dictionary[int, JavaScriptObject] = {}
var _next := 0

signal _arrived(id: int, bytes: PackedByteArray)


## The bytes of `path` ("models/k16.glb"), empty after a fault.
func fetch(path: String, how := RAW) -> PackedByteArray:
	if not OS.has_feature("web"):
		var local := ProjectSettings.globalize_path("res://").path_join("../build/%s" % how).path_join(path.get_file())
		if not FileAccess.file_exists(local):
			push_error("files: no %s (tools/models.mjs pull)" % local)
		return FileAccess.get_file_as_bytes(local)
	_next += 1
	var id := _next
	_callbacks[id] = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var bytes := PackedByteArray()
		if args[0] == null:
			push_error("files: %s" % args[1])
		else:
			bytes = JavaScriptBridge.js_buffer_to_packed_byte_array(args[0])
		_arrived.emit.call_deferred(id, bytes))
	JavaScriptBridge.get_interface("kalkune").load(path, how, _callbacks[id])
	while true:
		var got: Array = await _arrived
		if got[0] == id:
			_callbacks.erase(id)
			return got[1]
	return PackedByteArray()


func json(path: String) -> Variant:
	return JSON.parse_string((await fetch(path)).get_string_from_utf8())
