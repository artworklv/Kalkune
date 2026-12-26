class_name Prefs
extends RefCounted
## The choices of the player on this device: localStorage of the page with the keys of the old game, a file in the editor.

const FILE := "user://prefs.json"

static var _data: Dictionary = {}
static var _loaded := false


## The text under `key`, "" = none.
static func text(key: String) -> String:
	if OS.has_feature("web"):
		var found: Variant = JavaScriptBridge.eval("(() => { try { return localStorage.getItem(%s) } catch { return null } })()" % JSON.stringify(key), true)
		return found if found is String else ""
	_load()
	return _data.get(key, "")


## "" takes the key away.
static func put(key: String, value: String) -> void:
	if OS.has_feature("web"):
		var call := "removeItem(%s)" % JSON.stringify(key) if value == "" else "setItem(%s, %s)" % [JSON.stringify(key), JSON.stringify(value)]
		JavaScriptBridge.eval("try { localStorage.%s } catch {}" % call, true)      # no storage: for this page only
		return
	_load()
	if value == "":
		_data.erase(key)
	else:
		_data[key] = value
	FileAccess.open(FILE, FileAccess.WRITE).store_string(JSON.stringify(_data))


## The saved Dictionary under `key`; a broken value is an empty one.
static func table(key: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text(key)) != OK:
		return {}
	return json.data if json.data is Dictionary else {}


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var json := JSON.new()
	if FileAccess.file_exists(FILE) and json.parse(FileAccess.get_file_as_string(FILE)) == OK and json.data is Dictionary:
		_data = json.data
