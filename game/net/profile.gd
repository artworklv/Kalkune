class_name Profile
extends RefCounted
## The profile of the player: his name and a code word. The server keeps the look, the weapons and the numbers. This page
## keeps only the name and the token of the server, in the same place as the old game (the same host: he stays signed
## in); the code word goes to the server once and is not stored. The app has no page: it keeps them in a file that only
## this user of the computer can read.

signal changed(look: int)      ## after each change; the look of the profile when the server sent it, else −1

const KEY := "k16.profile"
const STATS := "k16.stats"
const FILE := "user://profile/profile.json"

## The file of the app; "" = none (the tests: `tests/run.gd`). Its directory holds only this file.
static var file := FILE

var on: bool: get = _is_on
var name := ""
var stats := {}
var title := ""
var problem := ""              ## why the server refused: pass, expired, taken, many; forgotten = deleted
var look_changed := false      ## the player chose a look on the start page: it wins against the one of the profile

var _token := ""
var _offline := {}             ## the store of a test and of a test room: nothing stays


func _init() -> void:
	if _in_file() and FileAccess.file_exists(file):
		var json := JSON.new()      # a broken file is no profile and no fault in the log
		if json.parse(FileAccess.get_file_as_string(file)) == OK and json.data is Dictionary:
			_offline = json.data
	var me: Variant = _read(KEY)
	if me is Dictionary and me.get("name") is String and me.get("token") is String:
		name = me.name
		_token = me.token
		var last: Variant = _read(STATS)
		if last is Dictionary:
			stats = last.get("stats") if last.get("stats") is Dictionary else {}
			title = str(last.title) if last.get("title") else ""


func _is_on() -> bool:
	return not _token.is_empty()


## What `join` sends beside the name: the token, or the typed code word, or nothing (a guest).
func access(code: String) -> Dictionary:
	problem = ""
	return {"token": _token} if on else {} if code.is_empty() else {"pass": code}


## `auth {ok: true}`: after a sign-in by token the server sends no new one.
func accept(player: String, token: Variant) -> void:
	problem = ""
	name = player
	if token:
		_token = token
	_write(KEY, {"name": name, "token": _token})
	changed.emit(-1)


## `profile {…}`. True = the look of the profile is to be taken; false = the player chose another one.
func take(ev: Dictionary) -> bool:
	stats = ev.stats if ev.get("stats") is Dictionary else {}
	title = str(ev.title) if ev.get("title") else ""
	_write(STATS, {"stats": stats, "title": title})
	if on and ev.get("name"):
		name = ev.name
		_write(KEY, {"name": name, "token": _token})
	var use := not look_changed
	look_changed = false
	changed.emit(int(ev.get("look", -1)) if use else -1)
	return use


## `auth {ok: false, why}`: a token that the server does not know any more is gone, the name stays in the field.
func refuse(why: String) -> void:
	problem = "expired" if why == "pass" and on else why
	if problem == "expired":
		clear()
	else:
		changed.emit(-1)


## Sign out; also after the deletion on the server (`forgotten`).
func clear(forgotten := false) -> void:
	_token = ""
	name = ""
	stats = {}
	title = ""
	if forgotten:
		problem = "forgotten"
	_write(KEY, null)
	_write(STATS, null)
	changed.emit(-1)


## The app outside of a test room: `_offline` is what the file has.
func _in_file() -> bool:
	return not (Prefs.apart or OS.has_feature("web") or file.is_empty())


## Nobody else reads the directory before the file is there, and the file before it has a text. No profile: no file.
func _store() -> void:
	if _offline.is_empty():
		DirAccess.remove_absolute(file)
		return
	var folder := file.get_base_dir()
	DirAccess.make_dir_recursive_absolute(folder)
	FileAccess.set_unix_permissions(folder, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER | FileAccess.UNIX_EXECUTE_OWNER)
	var out := FileAccess.open(file, FileAccess.WRITE)
	if out == null:
		return
	FileAccess.set_unix_permissions(file, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	out.store_string(JSON.stringify(_offline))
	out.close()


func _read(key: String) -> Variant:
	if Prefs.apart or not OS.has_feature("web"):
		return _offline.get(key)
	var text: Variant = JavaScriptBridge.eval("(()=>{try{return localStorage.getItem(%s)}catch{return null}})()" % JSON.stringify(key), true)
	return JSON.parse_string(text) if text is String and not text.is_empty() else null


func _write(key: String, value: Variant) -> void:
	if Prefs.apart or not OS.has_feature("web"):
		if value == null:
			_offline.erase(key)
		else:
			_offline[key] = value
		if _in_file():
			_store()
		return
	var k := JSON.stringify(key)
	var act := "localStorage.removeItem(%s)" % k if value == null else "localStorage.setItem(%s,%s)" % [k, JSON.stringify(JSON.stringify(value))]
	JavaScriptBridge.eval("try{%s}catch{}" % act, true)
