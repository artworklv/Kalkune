extends SceneTree
## Records what a player of the app hears at the places of tools/hear.mjs, which starts it and measures the files:
## `… --script res://tests/hear_app.gd -- <job.json>`. The job: {out, places: {name: {at, yaw}}, events: [[name, sound, [right, up,
## back] or null]], seconds, click, silent, clicks}. A click plays in place of the sounds `clicks`, silence in place of `silent`,
## and each other sound has only its first take, as in the page of hear.mjs. The output is the samples of the bus of the limiter
## (`GodotSound.tape`): <place>-<event>-app.wav, and places.json with the place of the ears.


func _initialize() -> void:
	await process_frame      # `Files` is there only now, so the stage cannot be a constant
	await load("res://tests/hear_stage.gd").new().run(self, JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])))
	quit()
