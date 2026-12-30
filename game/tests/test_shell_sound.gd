extends RefCounted
## The sounds of an artillery strike (#286): each shell is heard, and its sound ends with the sound of its blast.

const NAMES := {"arty_far": 4, "arty_in_far": 3, "arty_in_mid": 3, "arty_in_near": 3, "arty_blast_near": 3, "arty_blast_far": 3,
	"claymore_set": 1, "claymore_arm": 1, "claymore_blast": 2}
const EARS := Vector3(12, 1.7, -30)
const AT := 100.0

var t: SceneTree


func _impact(d: float) -> Vector3:
	return EARS + Vector3(d, 0, 0).rotated(Vector3.UP, 0.7)


## The time when the last sample of a plan is at the ears.
func _end(p: Dictionary) -> float:
	return p.start + ShellSound.LENGTH[ShellSound.TAKES.find(p.title)] + p.place.distance_to(EARS) / 343.0


func test_the_take_of_each_distance() -> bool:
	for row: Array in [[20.0, "arty_in_near", 0.7], [79.0, "arty_in_near", 0.7], [81.0, "arty_in_mid", 1.8], [249.0, "arty_in_mid", 1.8],
			[251.0, "arty_in_far", 3.0], [400.0, "arty_in_far", 3.0], [900.0, "arty_in_far", 3.0]]:
		var p := ShellSound.plan(EARS, _impact(row[0]), AT, AT - 14.0)
		t.equal(p.title, row[1], "the take at %d m" % row[0])
		t.check(absf(AT - p.start - row[2]) < 1e-3, "its start at %d m: %s" % [row[0], p.start])
		t.check(absf(_end(p) - AT - row[0] / 343.0) < 0.002, "at %d m it ends when the blast is heard: %s" % [row[0], _end(p)])
		t.check(p.place.y > EARS.y + 0.5 * row[0] and (p.place - EARS).dot(_impact(row[0]) - EARS) > 0.0, "at %d m it comes from the sky above the impact" % row[0])
	return true


func test_no_distance_is_silent() -> bool:
	var before := INF
	for d in range(0, 1200):
		var p := ShellSound.plan(EARS, _impact(d), AT, AT - 14.0)
		if p.title == "" or p.heard <= 0.0 or p.heard > 2.0 * before:      # the longer takes are quieter files
			t.check(false, "%d m: %s" % [d, p])
			return true
		before = p.heard
	t.check(true, "a shell at 0 to 1199 m is heard")
	t.equal(ShellSound.plan(EARS, _impact(1700), AT, AT - 14.0).title, "", "nothing at 1700 m")
	return true


## The ears go from the distance `from` to `to` in the last 3.1 s, `frame` s for each frame. Gives [title, s after its start] of what was played.
func _listen(from: float, to: float, frame: float) -> Array:
	var heard := []
	var now := AT - 3.1
	while now < AT and heard.is_empty():
		var p := ShellSound.plan(EARS, _impact(lerpf(from, to, (now - AT + 3.1) / 3.1)), AT, now)
		if p.title and now >= p.start:
			heard = [p.title, now - p.start]
		now += frame
	return heard


func test_ears_that_move_hear_each_shell_once() -> bool:
	for frame: float in [1.0 / 144.0, 1.0 / 60.0, 1.0 / 15.0]:
		for way: Array in [[270, 230, "arty_in_far"], [230, 270, "arty_in_mid"], [251, 246, "arty_in_far"], [100, 60, "arty_in_mid"], [60, 100, "arty_in_near"]]:
			var heard := _listen(way[0], way[1], frame)
			t.check(heard.size() == 2 and heard[1] <= ShellSound.LATE, "from %d to %d m at %d fps: %s" % [way[0], way[1], roundi(1.0 / frame), heard])
	# out of the middle zone after the start of the far take: still the middle one, in time
	t.equal(ShellSound.plan(EARS, _impact(255), AT, AT - 2.0).title, "arty_in_mid", "too late for the long take")
	return true


func test_too_close_in_time() -> bool:
	for row: Array in [[20.0, 0.5, ""], [20.0, 0.65, "arty_in_near"], [150.0, 1.0, "arty_in_near"], [150.0, 0.3, ""], [400.0, 2.0, "arty_in_mid"], [400.0, 1.0, ""],
			[900.0, -1.0, ""]]:
		var p := ShellSound.plan(EARS, _impact(row[0]), AT, AT - row[1])
		t.equal(p.title, row[2], "%d m, %.2f s before the impact" % [row[0], row[1]])
		t.check(p.title != "" or p.heard == 0.0, "a silent plan has no volume")
	return true


func test_battery() -> bool:
	for s: float in [0.8, 3.0, 14.6]:
		var r := ShellSound.battery(EARS, Vector3(0, 0, -7), s)
		t.check(absf(r.place.distance_to(EARS) / 343.0 - s) < 0.001 and r.place.z < EARS.z, "a report heard after %.1f s: %s" % [s, r])
		t.check(r.heard > 0.0, "it is heard")
	return true


## The files are those that the rules expect, and the module `audio` plays each name.
func test_the_module_audio_plays_them() -> bool:
	var audio: Node = load("res://audio/audio.gd").new()
	t.root.add_child(audio)
	audio.open()
	for title: String in NAMES:
		audio._load(title)
	while audio.state().waiting > 0:      # the player reads the files on other threads
		await t.process_frame
	for title: String in NAMES:
		t.equal(audio._takes.get(title, 0), NAMES[title], "the takes of %s" % title)
		if title == ShellSound.REPORT or title in ShellSound.TAKES:
			audio.far(title, Vector3(0, 0, -30), 0.5)
		else:
			audio.play(title, Vector3(0, 0, -5))
		t.equal(audio.played.get(title, 0), 1, "%s plays" % title)
	audio.queue_free()
	await t.process_frame
	for k in ShellSound.TAKES.size():
		for i in 3:
			var file := Helper.root().path_join("build/raw/sfx/%s_%d.ogg" % [ShellSound.TAKES[k], i + 1])
			t.check(absf(AudioStreamOggVorbis.load_from_file(file).get_length() - ShellSound.LENGTH[k]) < 0.001, "the length of %s" % file.get_file())
	return true
