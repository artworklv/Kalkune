class_name PictureSize
extends RefCounted
## The part 0..1 of the canvas that the 3D picture has. It gets smaller when the frames come late and the graphics card is the cause: a smaller
## picture does not help a slow processor. The page tells what the card needs for a frame, where the browser gives it, and what the page
## itself works in one (web/src/cardTime.js).

const LEAST := 0.6
const STEP := 0.05
const LATE := 18.5             ## ms between two frames, the median of the last ones
const GOOD := 17.2
const CARD := 14.0             ## ms of the card that leave some time in a frame of 1/60 s
const CARD_OVER := 15.4
const PAGE := 0.7              ## the part of a late frame in which the page works: above it the page is the cause
const SILENT := 3.0            ## s without an answer of the card: then its time is unknown
const ASK := 0.1               ## s between two questions: each one is a call to the page
const FRAMES := 30

var scale := 1.0
var _times: Array[float] = []
var _slow := 0.0
var _free := 0.0
var _probe := 0.0
var _check := -1.0
var _block := 0.0
var _cool := 0.0
var _before := 1.0
var _next := 0.0
var _heard := INF              ## s since the last answer of the card
var _card := 0.0
var _page := 0.0


## A frame of `delta` s. `most` = the largest size, `playing` = false: the size stays. `ask` gives [the ms of the card, the ms of the page]; the card:
## 0 = nothing new, -1 = unknown.
func step(delta: float, most: float, playing: bool, ask: Callable) -> void:
	_times.append(delta * 1000.0)
	if _times.size() > FRAMES:
		_times.pop_front()
	scale = clampf(scale, minf(LEAST, most), most)
	_next -= delta
	_heard += delta
	if _next <= 0.0:
		_next = ASK
		var told: Array = ask.call()
		_page = told[1]
		if told[0] > 0.0:
			_card = told[0]
			_heard = 0.0
	if not playing or _times.size() < FRAMES:
		_slow = 0.0
		return
	var sorted := _times.duplicate()
	sorted.sort()
	var m: float = sorted[FRAMES / 2]
	var known := _heard < SILENT
	var larger := minf(most, scale + STEP)
	_cool -= delta
	_block -= delta
	_probe += delta
	_slow = _slow + delta if m > LATE and (_card > maxf(CARD_OVER, _page) if known else _page < PAGE * m) else 0.0
	_free = _free + delta if known and _card * pow(larger / scale, 2.0) < CARD else 0.0      # at most as much more as there are more pixels
	if _check > 0.0:
		_check -= delta
		if _check <= 0.0 and _slow > 0.0:      # the last step up does not hold
			_change(_before)
			_block = 30.0
			return
	if _cool > 0.0:
		return
	if _slow >= 1.0 and scale > LEAST:
		_change(maxf(LEAST, scale - STEP))
	elif scale < most and _block <= 0.0 and (_free >= 2.0 or _probe >= 5.0 and m <= GOOD):
		_before = scale
		_change(larger)
		_check = 2.0


## The last frames do not count.
func forget() -> void:
	_times.clear()


func _change(to: float) -> void:
	scale = to
	_cool = 1.0
	_slow = 0.0
	_free = 0.0
	_probe = 0.0
