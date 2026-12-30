class_name AppUpdate
extends RefCounted
## The app looks for a newer build of itself before it starts (owner, 2026-12-29). Each build is an artifact of a run of mac-app.yml;
## tools/app.sh writes the number of its run, its branch and its repository into the app (`version.json`). Without an answer of GitHub
## the game starts as it is. A server with another protocol refuses the app: then `get_newest` opens the page of the build.

const REPOSITORY := "edgarMeinart/Kalkune"
const LIST := "https://api.github.com/repos/edgarMeinart/Kalkune/actions/artifacts?name=Kalkune-mac&per_page=20"
const PAGE := "https://github.com/edgarMeinart/Kalkune/actions/runs/%d/artifacts/%d"
const BUILDS := "https://github.com/edgarMeinart/Kalkune/actions/workflows/mac-app.yml?query=branch%3Amain"      ## when GitHub names no newer build
const WAIT := 6.0                ## s for the answer


## `version.json` of this app: {run, ref, repo, sha}; {} = a build of a developer, it has none.
static func build() -> Dictionary:
	var path := Helper.root().path_join("version.json")
	if not OS.has_feature("template") or not FileAccess.file_exists(path):
		return {}
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return read if read is Dictionary else {}


## A build of mac-app.yml from `main` of this repository: only such an app may join the players (`is_alone` in game/net/net.gd).
## A build of a branch, of a fork and each build outside of GitHub is none.
static func is_official(mark: Dictionary) -> bool:
	return int(mark.get("run", 0)) > 0 and mark.get("ref") == "main" and mark.get("repo") == REPOSITORY


## The page of the newest build of `main` after the run `own`, "" = GitHub names none or does not answer.
static func _ask(on: Node, own: int) -> String:
	var http := HTTPRequest.new()
	http.timeout = WAIT
	on.add_child(http)
	var url := ""
	if http.request(LIST, ["Accept: application/vnd.github+json"]) == OK:
		var got: Array = await http.request_completed
		if got[0] != HTTPRequest.RESULT_SUCCESS or got[1] != 200:
			print("update: no answer (%d, %d)" % [got[0], got[1]])
		else:
			url = newer(JSON.parse_string((got[3] as PackedByteArray).get_string_from_utf8()), own)
			print("update: run %d, %s" % [own, url if url else "the newest"])
	http.queue_free()
	return url


## The server refused this app as too old: the browser opens the page of the newest build, or the list of the builds.
static func get_newest(on: Node) -> void:
	var url := await _ask(on, int(build().get("run", 0)))
	OS.shell_open(url if url else BUILDS)


## Ends when the game may start; false = the player takes the new build, and this one ends.
static func check(on: Node) -> bool:
	var mark := build()
	if not mark.has("run"):
		return true
	var url := await _ask(on, int(mark.run))
	if url == "" or not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG):
		return true
	var answer: Array[int] = [-1]
	DisplayServer.dialog_show(I18n.text("update.title"), I18n.text("update.text"), [I18n.text("update.get"), I18n.text("update.play")],
		func(button: int) -> void: answer[0] = button)
	while answer[0] < 0:
		await on.get_tree().process_frame
	if answer[0] != 0:
		return true
	OS.shell_open(url)
	return false


## The address of the newest build of `main` after the run `own`, "" = none. A fork can call its branch `main` too: its builds do not count.
static func newer(list: Variant, own: int) -> String:
	var url := ""
	if list is Dictionary and list.get("artifacts") is Array:
		for a: Dictionary in list.artifacts:
			var run: Dictionary = a.workflow_run
			if a.name == "Kalkune-mac" and not a.expired and run.head_branch == "main" and run.head_repository_id == run.repository_id and int(run.id) > own:
				own = int(run.id)
				url = PAGE % [own, int(a.id)]
	return url
