extends Node
## The files that are not in the build: models and data from the page (web) or from `build/` of the checkout (editor, tests).

const FLAT := "flat"      ## for Glb: static models
const SCENE := "scene"    ## for GLTFDocument: skeletons and clips
const SITE := "site"      ## the site as a Pack; the path is the directory of the models
const NOISE := "noise"    ## the noise of the weather as RGB bytes
const LAMPS := "lamps"    ## the lamps of the site as a Pack
const CURTAINS := "curtains"
const PLANTS := "plants"
const BODY := "body"      ## a character: skeleton and meshes for GLTFDocument, clips as key arrays (web/src/body.js)
const RIG := "rig"        ## a skeleton of the zombies: skins, clips as a texture of bone matrices (web/src/zombieRig.js)
const RAW := "raw"

static var started := false     ## the game runs: a file that does not come stops it no more

var sign: AppSign               ## without a page: the stop screen and the lines about a part that stopped; null = nothing to tell

var _callbacks: Dictionary[int, JavaScriptObject] = {}
var _next := 0

var _early := {}
signal _came(key: String)
signal _arrived(id: int, bytes: PackedByteArray)


## The page begins with a file that `fetch` takes later: the workers and the network work while the game builds.
func begin(path: String, how := RAW) -> void:
	if not OS.has_feature("web"):
		return
	var key := path + "|" + how
	_early[key] = null
	_early[key] = await _load(path, how)
	_came.emit(key)


## The bytes of `path` ("models/k16.glb"), empty after a fault.
func fetch(path: String, how := RAW) -> PackedByteArray:
	var key := path + "|" + how
	if not _early.has(key):
		return await _load(path, how)
	while _early[key] == null:
		await _came
	var bytes: PackedByteArray = _early[key]
	_early.erase(key)
	return bytes


func _load(path: String, how := RAW) -> PackedByteArray:
	if not OS.has_feature("web"):
		var local := Helper.root().path_join("build/%s" % how).path_join(path.trim_prefix("models/"))
		var has := FileAccess.file_exists(local)
		var read := FileAccess.get_file_as_bytes(local) if has else PackedByteArray()
		if read.is_empty():
			push_error("files: %s %s (tools/models.mjs pull)" % ["nothing in" if has else "no", local])
			if not started and how != SITE:      # as in the page below
				stop(path.get_file())
		return read
	var bytes := await _wait_for(func(done: JavaScriptObject) -> void: JavaScriptBridge.get_interface("kalkune").load(path, how, done))
	if bytes.is_empty() and not started and how != SITE:      # the first page tells of the site by itself and asks again
		stop(path.get_file())
	return bytes


## The start is not possible without `file`: the page says so, with a button that loads it again. Without a page nothing can be
## loaded again: the button ends the app.
func stop(file: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").stop(I18n.text("load.failedReload", {"why": file}))
	else:
		_sign().stop(I18n.text("load.failed", {"why": file}))


## A part of the game stopped for good (Helper): a line with the text `key` stays on the screen. Only without a page.
func warn(key: String) -> void:
	_sign().warn(key)


func _sign() -> AppSign:
	if sign == null:
		sign = AppSign.new()
		sign.ended.connect(get_tree().quit)
		add_child(sign)
	return sign


## The files of the start as "how path" or "tile name", in the order in which the modules take them with `fetch`: they come and are
## unpacked while the site is built. 130 MB one after the other were 25 s of the first visit.
func prepare(list: Array[String]) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").begin(JSON.stringify(list))


## The first picture is there.
func start() -> void:
	started = true
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("kalkune").started()


func _wait_for(start: Callable) -> PackedByteArray:
	_next += 1
	var id := _next
	_callbacks[id] = JavaScriptBridge.create_callback(func(args: Array) -> void:
		var bytes := PackedByteArray()
		if args[0] == null:
			push_error("files: %s" % args[1])
		else:
			bytes = JavaScriptBridge.js_buffer_to_packed_byte_array(args[0])
		_arrived.emit.call_deferred(id, bytes))
	start.call(_callbacks[id])
	while true:
		var got: Array = await _arrived
		if got[0] == id:
			_callbacks.erase(id)
			return got[1]
	return PackedByteArray()


## The answer of a worker file with its own state (loader.js `call`); empty after a fault and outside of a page.
func ask(worker: String, message: Dictionary) -> PackedByteArray:
	if not OS.has_feature("web"):
		return PackedByteArray()
	return await _wait_for(func(done: JavaScriptObject) -> void:
		JavaScriptBridge.get_interface("kalkune").task(worker, JSON.stringify(message), done))


func json(path: String) -> Variant:
	return JSON.parse_string((await fetch(path)).get_string_from_utf8())
