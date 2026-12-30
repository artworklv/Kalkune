class_name CardTime
extends RefCounted
## The time that the graphics card needs for a frame, in a run without a page: the twin of web/src/cardTime.js, with its numbers
## (game/tests/test_picture.gd compares them). The size of the picture follows it (picture_size.gd).
## The engine sets a time stamp of the card before and after the picture of the world. OpenGL of a desktop has such stamps, OpenGL ES has
## none: then the answer is 0 and the card counts as one that does not tell.

const NEW := 0.2                 ## the part of a new answer
const MOST := 100.0              ## ms: one very long frame counts as this
const SILENT := 120              ## frames without an answer: the engine does not tell the time of the card
const WRONG := 2.0               ## a card cannot work longer than a frame lasts: an answer above this part of it is wrong (Metal in a browser: 90 ms at 60 frames in a second)

var _view := RID()
var _mean := 0.0
var _fresh := false
var _silent := 0
var _own := 0.0
var _frame := 0.0
var _from := 0                   ## us: the first script of this frame began
var _drawn := 0                  ## us: the frame before went to the card


## Measures the picture of the viewport `view` from now on.
func open(tree: SceneTree, view: RID) -> void:
	_view = view
	RenderingServer.viewport_set_measure_render_time(view, true)
	tree.physics_frame.connect(_begin)
	tree.process_frame.connect(_begin)
	RenderingServer.frame_pre_draw.connect(_draw)


## The steps of the physics come first in a frame, but not in each one.
func _begin() -> void:
	if _from == 0:
		_from = Time.get_ticks_usec()


## The scripts of the frame are done. The engine has the times of the picture before this one.
func _draw() -> void:
	var now := Time.get_ticks_usec()
	if _from and _drawn:
		step(RenderingServer.viewport_get_measured_render_time_gpu(_view), (now - _from) / 1000.0 + RenderingServer.viewport_get_measured_render_time_cpu(_view), (now - _drawn) / 1000.0)
	_drawn = now
	_from = 0


## A frame of `frame` ms: the card needed `card` ms for the picture (0 = no answer) and the game itself worked `own` ms.
func step(card: float, own: float, frame: float) -> void:
	_own += NEW * (own - _own)
	_frame = _frame + NEW * (frame - _frame) if _frame > 0.0 else frame
	if card <= 0.0:
		_silent += 1
		return
	_silent = 0
	var ms := minf(MOST, card)
	_mean = _mean + NEW * (ms - _mean) if _mean > 0.0 else ms
	_fresh = true


## The smoothed time of a frame in ms; 0 = no new answer since the last call, -1 = the engine does not tell it, or tells a wrong one.
func ms() -> float:
	if _silent >= SILENT or _mean > WRONG * _frame:
		return -1.0
	var out := _mean if _fresh else 0.0
	_fresh = false
	return out


## The smoothed ms that the game itself works in a frame (`page` of cardTime.js).
func page() -> float:
	return _own
