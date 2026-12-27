class_name RealClock
## Seconds by the clock of the computer. `delta` of `_process` is too short after a long frame: the engine cuts it to 8 steps of the
## physics, and a hidden page has no frames at all. What follows the clock of the server counts with this.

var _was := Time.get_ticks_usec()


## Seconds since the last call.
func step() -> float:
	var now := Time.get_ticks_usec()
	var out := (now - _was) / 1e6
	_was = now
	return out
