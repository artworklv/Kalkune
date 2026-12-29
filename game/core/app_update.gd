class_name AppUpdate
extends RefCounted
## The app looks for a newer build of itself before it starts (owner, 2026-12-29). Each build is an artifact of a run of mac-app.yml;
## tools/app.sh writes the number of its run into the app. Without an answer of GitHub the game starts as it is.

const LIST := "https://api.github.com/repos/edgarMeinart/Kalkune/actions/artifacts?name=Kalkune-mac&per_page=20"
const PAGE := "https://github.com/edgarMeinart/Kalkune/actions/runs/%d/artifacts/%d"
const WAIT := 6.0                ## s for the answer


## Ends when the game may start; false = the player takes the new build, and this one ends.
static func check(on: Node) -> bool:
	var path := Helper.root().path_join("version.json")
	if not OS.has_feature("template") or not FileAccess.file_exists(path):      # a build of a developer has no number
		return true
	var own := int((JSON.parse_string(FileAccess.get_file_as_string(path)) as Dictionary).run)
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
