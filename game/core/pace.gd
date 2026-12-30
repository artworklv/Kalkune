class_name Pace
## The loading in short steps: a long loop calls `await Pace.rest(get_tree())` after each thing that it made. The page gets a
## frame when the last one was STEP ms ago, so a fast computer loses nothing and a slow one still answers.
## Not inside the setup of a module: its `_process`, its `_draw` and the signals to it would find it half made.

const STEP := 120      ## ms

static var _last := 0
static var _taken := -1


static func rest(tree: SceneTree) -> void:
	if Time.get_ticks_msec() - _last < STEP:
		return
	await tree.process_frame
	_last = Time.get_ticks_msec()


## Works that come again and again (a look at the lamps, the sounds round him, the plan of the rooms) ask this first: only one of all of them runs
## in a frame. Two in one frame are a long one. false = ask again in the next frame.
static func turn() -> bool:
	var now := Engine.get_process_frames()
	if _taken == now:
		return false
	_taken = now
	return true
