extends SceneTree
## The bot plays a block of houses or a junction without a window (tools/walk.mjs starts it, docs/tiles.md).
## `… --fixed-fps 60 --script res://tests/walk.gd -- <job.json> <answer.json>`: each frame is one step of the physics of 1/60 s, so
## it is the same walk as in the game and goes as fast as the computer can.


func _initialize() -> void:
	await process_frame      # `Files` is there only now, so the bot cannot be a constant
	var args := OS.get_cmdline_user_args()
	var answer: Dictionary = await load("res://tests/walk/block.gd").new().run(self, JSON.parse_string(FileAccess.get_file_as_string(args[0])))
	var out := FileAccess.open(args[1], FileAccess.WRITE)
	out.store_string(JSON.stringify(answer))
	out.close()
	print("walk: %d frames, %.0f MB" % [Engine.get_physics_frames(), Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1e6])
	quit()
