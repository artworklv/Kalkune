extends RefCounted
## Which build the app offers in place of itself.

var t: Object


func _build(run: int, changes := {}, of_run := {}) -> Dictionary:
	var a := {"id": float(run + 1000), "name": "Kalkune-mac", "expired": false,
		"workflow_run": {"id": float(run), "head_branch": "main", "repository_id": 7.0, "head_repository_id": 7.0}}
	a.merge(changes, true)
	a.workflow_run.merge(of_run, true)
	return a


func test_only_a_newer_build_of_main_is_offered() -> bool:
	var ask := func(list: Array) -> String: return AppUpdate.newer({"artifacts": list}, 52617138586)
	t.equal(ask.call([]), "", "no builds")
	t.equal(ask.call([_build(52617138586), _build(52617138000)]), "", "this build and an older one")
	t.equal(ask.call([_build(52617138590), _build(52617138599), _build(52617138595)]), AppUpdate.PAGE % [52617138599, 52617139599], "the newest one, in any order")
	t.equal(ask.call([_build(52617138590, {"expired": true})]), "", "GitHub has deleted it")
	t.equal(ask.call([_build(52617138590, {"name": "check"})]), "", "another artifact")
	t.equal(ask.call([_build(52617138590, {}, {"head_branch": "build/x"})]), "", "a build of a branch")
	t.equal(ask.call([_build(52617138590, {}, {"head_repository_id": 8.0})]), "", "the main branch of a fork")
	t.equal(AppUpdate.newer({"message": "API rate limit exceeded"}, 1), "", "no list")
	t.equal(AppUpdate.newer(null, 1), "", "no JSON")
	return true
