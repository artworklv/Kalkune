extends RefCounted
## The profile in the app: a file that only this user reads, and none in a test or in a test room.

const FILE := "user://test_profile/profile.json"
const CODE := "a long code word"
const OWNER_FILE := FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER      ## mode 0600
const OWNER_DIR := OWNER_FILE | FileAccess.UNIX_EXECUTE_OWNER                     ## mode 0700
const ALL := 511                                                                  ## mode 0777: the bits of all users

var t: Object


## A player with a code word signs in: the server answers with a token and with his numbers.
func _sign_in() -> Profile:
	var me := Profile.new()
	t.equal(me.access(CODE), {"pass": CODE}, "the code word goes to the server")
	me.accept("Anna", "token-1")
	me.take({"stats": {"kills": 3.0}, "title": "Guard", "look": 2})
	return me


func _mode(path: String) -> int:
	return FileAccess.get_unix_permissions(path) & ALL


func _clean() -> void:
	DirAccess.remove_absolute(FILE)
	DirAccess.remove_absolute(FILE.get_base_dir())
	Profile.file = ""


func test_a_test_keeps_no_file() -> bool:
	t.equal(Profile.file, "", "the run of the tests has no file")
	var me := _sign_in()
	t.check(me.on and not FileAccess.file_exists(Profile.FILE) and not DirAccess.dir_exists_absolute(Profile.FILE.get_base_dir()), "nothing is written")
	t.check(not Profile.new().on, "the next start knows nobody")
	return true


func test_the_app_keeps_the_profile_for_this_user_only() -> bool:
	_clean()
	Profile.file = FILE
	_sign_in()
	var again := Profile.new()
	t.equal([again.on, again.name, again.access(""), again.stats, again.title], [true, "Anna", {"token": "token-1"}, {"kills": 3.0}, "Guard"], "a second start reads it")
	if OS.get_name() != "Windows":
		t.equal([_mode(FILE), _mode(FILE.get_base_dir())], [OWNER_FILE, OWNER_DIR], "the file and its directory are for the user only")
	var text := FileAccess.get_file_as_string(FILE)
	t.check(text.contains("token-1") and not text.contains(CODE) and not text.contains("pass"), "the code word is not in it: %s" % text)
	again.accept("Anna", "token-2")
	if OS.get_name() != "Windows":
		t.equal(_mode(FILE), OWNER_FILE, "a new token: the same mode")
	t.equal(Profile.new().access(""), {"token": "token-2"}, "a new token: the same file")
	FileAccess.open(FILE, FileAccess.WRITE).store_string("{\"k16.profile\": [")
	t.check(not Profile.new().on, "a broken file is no profile")
	_clean()
	return true


func test_sign_out_and_forget_delete_the_file() -> bool:
	_clean()
	Profile.file = FILE
	for way: String in ["out", "forgotten", "expired"]:
		var me := _sign_in()
		t.check(FileAccess.file_exists(FILE), "%s: there is a file" % way)
		match way:
			"out": me.clear()
			"forgotten": me.clear(true)
			"expired": me.refuse("pass")
		t.check(not FileAccess.file_exists(FILE) and not Profile.new().on, "%s: the file is gone" % way)
	_clean()
	return true


func test_a_test_room_does_not_touch_the_file() -> bool:
	_clean()
	Profile.file = FILE
	_sign_in()
	var before := FileAccess.get_file_as_string(FILE)
	Prefs.apart = true
	var guest := Profile.new()
	t.check(not guest.on, "the room does not know the player")
	guest.accept("Boris", "token-9")
	guest.take({"stats": {"kills": 1.0}})
	t.equal(FileAccess.get_file_as_string(FILE), before, "what the room does is not written")
	guest.clear()
	t.equal(FileAccess.get_file_as_string(FILE), before, "and its sign-out deletes nothing")
	Prefs.apart = false
	t.equal(Profile.new().name, "Anna", "after the room the player is there")
	_clean()
	return true
