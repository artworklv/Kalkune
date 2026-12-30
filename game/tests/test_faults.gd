extends RefCounted
## The reports of the app: the same limits and the same cleaning as the page has (web/src/faults.js). Both pass the cases of
## web/test/faults.cases.json; web/test/faults.test.mjs is the other half.

var t: Object


func _cases() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(Helper.root().path_join("web/test/faults.cases.json")))


func test_the_cleaning_is_that_of_the_page() -> bool:
	var cases: Array = _cases().clean
	t.check(cases.size() >= 19, "the cases are there: %d" % cases.size())
	for case: Array in cases:
		t.equal(Faults.clean(case[0]), case[1], "clean(%s)" % JSON.stringify(str(case[0]).left(60)))
	# what must never go out, said once more in the words of the requirement
	var said := Faults.clean("no wss://k16.example.org/ws?token=abc at 10.1.2.3 with 0123456789abcdef0123456789abcdef and models/a.glb?name=Edgar")
	for secret: String in ["k16.example.org", "token", "abc", "10.1.2.3", "0123456789abcdef", "Edgar"]:
		t.check(not said.contains(secret), "no %s in: %s" % [secret, said])
	return true


## One play of the cases: the clock goes in steps of 100 ms, as in the test of the page.
func _play(play: Dictionary) -> Array:
	var now := [0.0]
	var up := [true]
	var sent := []
	var faults := Faults.new()
	faults.clock = func() -> float: return now[0]
	faults.send = func(text: String) -> bool:
		if up[0]:
			var ev: Dictionary = JSON.parse_string(text)
			sent.append([now[0], ev.k, ev.m, ev.n])
		return up[0]
	var steps: Array = play.steps
	while now[0] < play.until:
		for step: Dictionary in steps:
			var j := -1
			if step.has("at"):
				j = 0 if step.at == now[0] else -1
			elif now[0] >= step.from and now[0] < step.to and fmod(now[0] - step.from, step.each) == 0.0:
				j = int((now[0] - step.from) / step.each)
			if j < 0:
				continue
			match step.do:
				"open":
					faults.open(step.yes)
				"link":
					up[0] = step.up
				"note":
					faults.note(step.k, str(step.m).replace("{i}", str(j + 1)).replace("{w}", char(97 + j % 26) + char(97 + floori(j / 26.0) % 26)), int(step.get("n", 1)))
		faults.step()
		now[0] += 100.0
	return sent


func test_the_limits_are_those_of_the_page() -> bool:
	var began := Time.get_ticks_msec()
	for play: Dictionary in _cases().plays:
		var sent := _play(play)
		t.equal(sent, play.sent, play.title)
		# the limits in the words of the requirement: one in 5 s, 40 in a visit
		var apart := true
		for i in range(1, sent.size()):
			apart = apart and sent[i][0] - sent[i - 1][0] >= Faults.PAUSE
		t.check(apart and sent.size() <= Faults.MOST, "%s: %d messages, each 5 s after the one before" % [play.title, sent.size()])
	print("faults: the plays of the page in %d ms" % (Time.get_ticks_msec() - began))
	return true


func test_the_app_says_what_it_is() -> bool:
	t.equal(Report.app_of({"run": 52617138586.0, "ref": "main", "repo": "edgarMeinart/Kalkune", "sha": "947aedd77b4fcb6d0a4c2cd1832bf7b4e4d282f9"}, "macOS 15.2", "Apple M2, 4.1 Metal - 89.3"),
		" version=947aedd77b4f on app run 52617138586 / macOS 15.2 / Apple M2, 4.1 Metal - 89.3", "a build of GitHub: its commit, its run, the system, the card")
	t.equal(Report.app_of({}, "Linux 6.6", ""), " version=dev on app / Linux 6.6 / no card", "a build of a developer without a window")
	var line := Report.load_of(1000, 58000, {&"file": 3000, &"site": 6100, &"modules": 16000, &"shaders": 57000, &"calm": 57400}, {&"players": 2040, &"plants": 1700, &"territory": 1400}) \
		+ Report.app_of({"run": 52617138586.0, "sha": "947aedd77b4fcb6d0a4c2cd1832bf7b4e4d282f9"}, "macOS 15.2", "Apple M2, 4.1 Metal - 89.3")
	t.equal(Faults.clean(line), line, "the cleaning leaves the whole line of the load: %d letters" % line.length())
	t.check(Report.app_words().begins_with(" version=dev on app / %s " % OS.get_name()), "this run: %s" % Report.app_words())
	return true
