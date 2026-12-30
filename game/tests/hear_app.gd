extends SceneTree
## Records what a player of the app hears at the places of tools/hear.mjs, which starts it and measures the files:
## `… --script res://tests/hear_app.gd -- <job.json>`. The job: {out, places: {name: {at, yaw}}, events: [[name, sound, [right, up,
## back] or null]], seconds, click, silent, clicks}. A click plays in place of the sounds `clicks`, silence in place of `silent`,
## and each other sound has only its first take, as in the page of hear.mjs. The output is the samples of the bus of the limiter
## (`GodotSound.tape`): <place>-<event>-app.wav, and places.json with the place of the ears.

const RATE := 44100              ## of the click, as in hear.mjs


func _initialize() -> void:
	await process_frame
	var job: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var world := World.new()
	root.add_child(world)
	var read := func(name: String) -> Dictionary: return JSON.parse_string(FileAccess.get_file_as_string(Helper.root().path_join("build/raw/%s" % name)))
	world.meta = read.call("k16_meta.json")
	world.kv = read.call("kvartal.json")
	var pack := Pack.open(FileAccess.get_file_as_bytes(Helper.root().path_join("build/site/models")))
	world.site = Site.new()
	world.add_child(world.site)
	await world.site.build(pack)
	world.floors = Floors.open(pack)
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	world.player = player
	world.add_child(player)
	camera.current = true
	player.ladders = Player.ladders_of(world.meta, world.kv)
	player.site = world.site
	for title: StringName in [&"menu", &"audio", &"hud", &"map"]:
		var node: Node = load("res://%s/%s.gd" % [title, title]).new()
		world.modules[title] = node
		world.add_child(node)
	world.module(&"menu").debug = true      # no sound of the first page
	world.module(&"menu").open(world)
	for title: StringName in [&"audio", &"hud", &"map", &"menu"]:
		await world.module(title).setup(world)
	var audio := world.module(&"audio")
	audio.load_siege()
	while audio.state().waiting > 0:
		await process_frame
	var sound: GodotSound = audio._page
	var click := _wav(0.1, 10, job.click)
	var silence := _wav(1.0, -1, 0.0)
	var silent := RegEx.create_from_string(job.silent)
	var clicks := RegEx.create_from_string(job.clicks)
	for title: String in sound._streams:
		sound._streams[title] = [silence] if silent.search(title) else [click] if clicks.search(title) else [sound._streams[title][0]]
	sound.hush()
	var answer := {}
	for where: String in job.places:
		var w: Dictionary = job.places[where]
		var feet := Vector3(w.at[0], w.at[1], w.at[2])
		player.set_physics_process(true)
		player.place(feet, w.yaw)
		await _wait(0.5)
		if player.position.y < feet.y - 1.0:      # a street of the territory: this stage has no ground there
			player.place(feet, w.yaw)
			player.set_physics_process(false)
		await _wait(3.0)
		var ears: Vector3 = audio.ears()
		answer[where] = {"place": audio.place, "ears": [ears.x, ears.y, ears.z]}
		audio.played.clear()
		var c := cos(float(w.yaw))
		var s := sin(float(w.yaw))
		for event: Array in job.events:
			var at: Variant = null
			if event[2] != null:
				var off: Array = event[2]
				at = Vector3(ears.x + c * off[0] + s * off[2], ears.y + off[1], ears.z - s * off[0] + c * off[2])
			sound.tape(true)
			await _wait(0.06)
			var loop: Voice = audio.loop(event[1], at) if event[1] == "car_idle" else null
			if loop == null:
				audio.play(event[1], at)
			await _wait(1.5 if loop else float(job.seconds))
			if loop:
				loop.stop()
				await _wait(float(job.seconds) - 1.5)
			var file := FileAccess.open(str(job.out).path_join("%s-%s-app.wav" % [where, str(event[0]).replace(" ", "-")]), FileAccess.WRITE)
			file.store_buffer(GodotSound.wav_of(sound.tape(false)))
			file.close()
		var others: Array = audio.played.keys().filter(func(title: String) -> bool: return silent.search(title) == null and not job.events.any(func(event: Array) -> bool: return event[1] == title))
		print("app %s %s %.2f %.2f %.2f; other sounds of the game: %s" % [where, audio.place, ears.x, ears.y, ears.z, others])
	var places := FileAccess.open(str(job.out).path_join("places.json"), FileAccess.WRITE)
	places.store_string(JSON.stringify(answer))
	places.close()
	quit()


func _wait(seconds: float) -> void:
	var until := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < until:
		await process_frame


## `seconds` of silence with one sample of the height `level` at the frame `at`.
func _wav(seconds: float, at: int, level: float) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(2 * int(seconds * RATE))
	data.fill(0)      # new bytes of an array are not 0
	if at >= 0:
		data.encode_s16(2 * at, roundi(32767.0 * level))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w
