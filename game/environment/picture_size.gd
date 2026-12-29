class_name PictureSize
extends RefCounted
## The part 0..1 of the canvas that the 3D picture has. It gets smaller when the frames come late and the graphics card is the cause: a smaller
## picture does not help a slow processor. The page tells what the card needs for a frame, where the browser gives it, and what the page
## itself works in one (web/src/cardTime.js).
## Chrome on a Mac does not tell the time of the card, and the work of the page has its waits for the card in it. There a trial finds the cause: when
## many frames are late the picture gets smaller for 4 s, and stays so only if clearly fewer of them are late then.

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
const LATE_FRAME := 25.0       ## ms: the display showed the picture before a second time
const WINDOW := 120            ## frames; two such windows count, for a fight changes by itself in 2 s
const CALM := 20.0             ## s of play before the first trial: the entry has long frames of its own
const MANY := 0.08             ## the part of late frames that asks for a trial
const FEW := 0.02              ## … and that lets the picture grow again
const TRIAL := 0.15            ## so much smaller
const HELPS := 0.75            ## the part of the late frames that may be left after it
const SETTLE := 0.5            ## s after a change that do not count
const REST := 60.0             ## s after a trial that did not help; twice as long after each one more
const REST_MOST := 240.0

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
var _row: Array[bool] = []     ## the frames since the last change: late or not
var _lates := 0
var _settle := 0.0
var _trial := 0.0              ## the part of late frames before the trial that runs, 0 = none runs
var _rest := 0.0
var _rests := REST
var _played := 0.0


## A frame of `delta` s. `most` = the largest size, `playing` = false: the size stays. `ask` gives [the ms of the card, the ms of the page]; the card:
## 0 = nothing new, -1 = unknown; and true while something loads.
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
		if told.size() > 2 and told[2]:      # a tile or a program loads: these frames say nothing of the size
			_stop_trial()
		if told[0] > 0.0:
			_card = told[0]
			_heard = 0.0
	if not playing or _times.size() < FRAMES:
		_slow = 0.0
		_stop_trial()
		return
	_played += delta
	_count_late(delta)
	var sorted := _times.duplicate()
	sorted.sort()
	var m: float = sorted[FRAMES / 2]
	var known := _heard < SILENT
	var larger := minf(most, scale + STEP)
	var late := _lates / (2.0 * WINDOW) if _row.size() == 2 * WINDOW else -1.0      # -1 = too few frames yet
	_cool -= delta
	_block -= delta
	_probe += delta
	_rest -= delta
	if _trial > 0.0:
		if late >= 0.0:
			_end_trial(late <= _trial * HELPS)
		return
	_slow = _slow + delta if m > LATE and (_card > maxf(CARD_OVER, _page) if known else _page < PAGE * m) else 0.0
	_free = _free + delta if known and _card * pow(larger / scale, 2.0) < CARD else 0.0      # at most as much more as there are more pixels
	if _check > 0.0:
		_check -= delta
		if _check <= 0.0 and (_slow > 0.0 or not known and _lates > MANY * _row.size()):      # the last step up does not hold
			_change(_before)
			_block = 30.0
			return
	if _cool > 0.0:
		return
	if not known and late >= MANY and _rest <= 0.0 and _played >= CALM and scale > LEAST and _both_late():
		_trial = late
		_before = scale
		_change(maxf(LEAST, scale - TRIAL))
		return
	if _slow >= 1.0 and scale > LEAST:
		_change(maxf(LEAST, scale - STEP))
	elif scale < most and _block <= 0.0 and (_free >= 2.0 or _probe >= 5.0 and m <= GOOD and (known or late >= 0.0 and late <= FEW)):
		_before = scale
		_change(larger)
		_check = 2.0


## The last frames do not count.
func forget() -> void:
	_times.clear()
	_forget_lates()


func _change(to: float) -> void:
	scale = to
	_cool = 1.0
	_slow = 0.0
	_free = 0.0
	_probe = 0.0
	_settle = SETTLE
	_forget_lates()


func _count_late(delta: float) -> void:
	_settle -= delta
	if _settle > 0.0:
		return
	var late := delta * 1000.0 > LATE_FRAME
	_row.append(late)
	_lates += int(late)
	if _row.size() > 2 * WINDOW:
		_lates -= int(_row.pop_front())


## Each of the two windows has many late frames, not only one of them.
func _both_late() -> bool:
	var new := _row.slice(WINDOW).count(true)
	return minf(new, _lates - new) >= MANY * WINDOW


func _forget_lates() -> void:
	_row.clear()
	_lates = 0


## The trial says nothing: the size before it comes back, and the next one need not wait.
func _stop_trial() -> void:
	if _trial > 0.0:
		_trial = 0.0
		_change(_before)
	_forget_lates()


func _end_trial(helped: bool) -> void:
	_trial = 0.0
	if helped:
		_rests = REST
		return
	_change(_before)
	_rest = _rests
	_rests = minf(REST_MOST, 2.0 * _rests)
