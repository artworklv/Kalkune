extends RefCounted
## The door of the tests into a run without a page (#277, part 8): only a debug build opens it, only this computer reaches it, and it
## gives the answers that the page gives.

var t: Object


func test_only_a_debug_build_without_a_page_opens_a_port() -> bool:
	t.equal(Probe.port_of(true, false, "0"), 0, "a debug build: a free port")
	t.equal(Probe.port_of(true, false, "5173"), 5173, "a debug build: the port that was asked")
	t.equal(Probe.port_of(false, false, "0"), -1, "a release build has no port")
	t.equal(Probe.port_of(false, false, "5173"), -1, "a release build has no port, whatever is asked")
	t.equal(Probe.port_of(true, true, "0"), -1, "a page has its own way")
	for asked: String in ["", "yes", "-1", "65536", "80 "]:
		t.equal(Probe.port_of(true, false, asked), -1, "not a port: '%s'" % asked)
	# this run of the tests is a debug build, but nobody asked: no door
	var world := World.new()
	t.root.add_child(world)
	t.equal(OS.get_environment(Probe.PORT), "", "the tests run without %s" % Probe.PORT)
	t.check(not Probe.wanted() and Probe.door(world) == null, "nobody asked: no door")
	t.check(world.get_node_or_null(^"ProbeDoor") == null, "and no node that could listen")
	world.free()
	return true


## A link from the address `host` of this computer, null = no link in `ms`.
func _link(host: String, port: int, ms := 1500) -> StreamPeerTCP:
	var link := StreamPeerTCP.new()
	if link.connect_to_host(host, port) != OK:
		return null
	var end := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < end:
		link.poll()
		if link.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			return link
		if link.get_status() == StreamPeerTCP.STATUS_ERROR:
			return null
		await t.process_frame
	return null


## The line that answers `text`, "" = the door closed the link or says nothing in `ms`.
func _ask(link: StreamPeerTCP, text: String, ms := 3000) -> String:
	link.put_data((text + "\n").to_utf8_buffer())
	var got := PackedByteArray()
	var end := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < end and got.find(10) < 0:
		await t.process_frame
		link.poll()
		if link.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return ""
		if link.get_available_bytes() > 0:
			got.append_array(link.get_data(link.get_available_bytes())[1])
	return got.get_string_from_utf8().strip_edges()


func _command(title: String, words: String) -> String:
	return JSON.stringify({"do": title, "text": words})


func test_the_door_answers_as_the_page_and_only_to_this_computer() -> bool:
	var world := World.new()
	t.root.add_child(world)
	var door := ProbeDoor.new()
	world.add_child(door)
	t.check(door.open(0) and door.port > 0, "it listens at a free port: %d" % door.port)
	t.equal(ProbeDoor.HOST, "127.0.0.1", "at the address of this computer only")
	door.commands["k16"] = func(code: String) -> String: return Probe.run(world, code)
	door.commands["debug"] = func(text: String) -> String: return JSON.stringify({"got": JSON.parse_string(text)}, "", false)
	var link: StreamPeerTCP = await _link("127.0.0.1", door.port)
	t.check(link != null, "a tool of this computer gets a link")
	if link == null:
		world.free()
		return true
	t.equal(JSON.parse_string(await _ask(link, _command("k16", "1 + 1"))), {"answer": "2"}, "the value of an expression as text")
	t.equal(JSON.parse_string(await _ask(link, _command("k16", "name"))), {"answer": str(world.name)}, "its base is the world")
	t.equal(JSON.parse_string(await _ask(link, _command("k16", "Engine.get_physics_ticks_per_second()"))), {"answer": str(Engine.physics_ticks_per_second)}, "it knows the names of the page")
	var wrong: Dictionary = JSON.parse_string(await _ask(link, _command("k16", "1 +")))
	t.check(wrong.get("answer", "") != "" and not wrong.has("fault"), "a wrong expression: the text of its fault is the answer, as in the page: %s" % wrong)
	t.equal(JSON.parse_string(await _ask(link, _command("debug", "{\"place\": [1, 2, 3, 0]}"))), {"answer": "{\"got\":{\"place\":[1.0,2.0,3.0,0.0]}}"}, "a command of JSON gets its JSON as text")
	t.equal(JSON.parse_string(await _ask(link, _command("town", "{}"))), {"fault": "no command town (yet)"}, "a module that is not there yet")
	# two lines in one packet, and a line in two packets
	link.put_data((_command("k16", "2 * 3") + "\n" + _command("k16", "7").left(9)).to_utf8_buffer())
	await t.process_frame
	await t.process_frame
	var rest: String = await _ask(link, _command("k16", "7").substr(9))
	t.equal(rest.split("\n"), PackedStringArray(["{\"answer\":\"6\"}", "{\"answer\":\"7\"}"]), "lines are whole commands, in their order")
	# a page of a browser can send only HTTP to a port: its first line is not a command, and the link ends before its body
	var page: StreamPeerTCP = await _link("127.0.0.1", door.port)
	t.equal(await _ask(page, "POST / HTTP/1.1\r\nHost: 127.0.0.1\r\n\r\n" + _command("k16", "1 + 1")), "", "a request of a browser gets no answer")
	page.poll()
	t.check(page.get_status() != StreamPeerTCP.STATUS_CONNECTED, "and its link is closed")
	t.equal(JSON.parse_string(await _ask(link, _command("k16", "3"))), {"answer": "3"}, "the tool goes on")
	# the other addresses of this computer are those that a network reaches: nothing listens there
	var outside := 0
	for address in IP.get_local_addresses():
		if address.contains(":") or address.begins_with("127."):
			continue
		outside += 1
		t.check(await _link(address, door.port, 700) == null, "no link at the address %s of a network" % address)
	print("probe: %d addresses of a network tried" % outside)
	link.disconnect_from_host()
	world.free()
	return true


## A real run of the game without a page and without a window, as a tool starts it; it ends by a command.
func test_a_debug_run_of_the_game_answers_k16_over_its_port() -> bool:
	var free := TCPServer.new()
	free.listen(0, ProbeDoor.HOST)
	var port := free.get_local_port()
	free.stop()
	# the run takes them from this process; the address of the server is of this computer and nothing listens there
	OS.set_environment(Probe.PORT, str(port))
	OS.set_environment("KALKUNE_SERVER", "ws://127.0.0.1:9")
	var pid := OS.create_process(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://")])
	OS.unset_environment(Probe.PORT)
	OS.unset_environment("KALKUNE_SERVER")
	t.check(pid > 0, "the run starts")
	var began := Time.get_ticks_msec()
	var link: StreamPeerTCP = null
	var answer := ""
	while Time.get_ticks_msec() - began < 180000 and OS.is_process_running(pid):
		if link == null:
			link = await _link(ProbeDoor.HOST, port, 300)
		else:
			answer = await _ask(link, _command("k16", "1 + 1"))
			if answer == "":
				link = null
			elif not JSON.parse_string(answer).has("fault"):      # the world is ready
				break
		await t.create_timer(0.2).timeout
	t.equal(JSON.parse_string(answer) if answer else null, {"answer": "2"}, "k16('1 + 1') after %d ms" % (Time.get_ticks_msec() - began))
	if link:
		t.equal(JSON.parse_string(await _ask(link, _command("k16", "module(\"net\")._url"))), {"answer": "ws://127.0.0.1:9"}, "the world of the game answers")
		t.equal(JSON.parse_string(await _ask(link, _command("k16", "player != null and module(\"net\").is_local(module(\"net\")._url)"))), {"answer": "true"}, "with its player and its modules")
		var state: Variant = JSON.parse_string(str(JSON.parse_string(await _ask(link, _command("debug", "{}"))).get("answer", "")))
		t.check(state is Dictionary and state.get("at") is Array and state.has("stats"), "kalkune.debug gives the state of the game")
		var town: Variant = JSON.parse_string(str(JSON.parse_string(await _ask(link, _command("town", "{\"do\": \"state\"}"))).get("answer", "")))
		t.check(town is Dictionary and town.has("ground") and town.has("ready"), "kalkune.town gives the state of the territory")
		await _ask(link, _command("k16", "get_tree().quit()"), 500)
	var end := Time.get_ticks_msec() + 20000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < end:
		await t.create_timer(0.2).timeout
	t.check(not OS.is_process_running(pid), "the run ends by a command")
	if OS.is_process_running(pid):
		OS.kill(pid)
	return true
