class_name Faults
extends RefCounted
## What a game without a page (the app) tells the server about its faults and its speed (the message `clog`): the twin of
## web/src/faults.js, which does it for the page. The limits and the cleaning are the same, and a rule that changes there changes here:
## web/test/faults.cases.json has the cases that both must pass (web/test/faults.test.mjs, game/tests/test_faults.gd).
##
## It cannot flood: one message in PAUSE ms, MOST in a visit, equal texts as one with their number. A text that went out waits AGAIN ms
## before it goes again, then twice as long, so a fault of each frame leaves room for others.

const PAUSE := 5000.0            ## ms
const MOST := 40
const KEPT := 24
const AGAIN := 60000.0           ## ms
const LONG := 300                ## UTF-16 units, as `slice` of JavaScript counts
const SPARE := 15                ## the last messages are not for the speed
const ORDER: Array[String] = ["load", "error", "warn", "perf"]
## What `\s` of JavaScript is, as the inside of a class: the engine of Godot knows only the ASCII ones by that name.
const SPACE := "\\s\\x{a0}\\x{1680}\\x{2000}-\\x{200a}\\x{2028}\\x{2029}\\x{202f}\\x{205f}\\x{3000}\\x{feff}"

## The rules of `clean` of faults.js in their order: [pattern, what stands there after it].
static var _rules: Array[Array] = [
	[RegEx.create_from_string("\\b(?:https?|wss?|blob:https?)://[^%s/\"')]+" % SPACE), ""],
	[RegEx.create_from_string("\\?[^%s:\"')]*=[^%s:\"')]*" % [SPACE, SPACE]), ""],
	[RegEx.create_from_string("\\b\\d{1,3}(?:\\.\\d{1,3}){3}\\b"), "·"],
	[RegEx.create_from_string("\\b[\\w-]{32,}\\b"), "·"],
	[RegEx.create_from_string("[%s]+" % SPACE), " "],
]
static var _digits := RegEx.create_from_string("\\d+")

var send := Callable()           ## (text: String) -> bool; false = the link is not open
var clock := func() -> float: return Time.get_ticks_msec()      ## ms; a test sets it

var _kept := {}                  ## kind + text without its numbers -> {k, m, n, from}, in the order in which they came
var _seen := {}                  ## the same key -> {times, from}
var _open := false
var _sent := 0
var _last := -INF
var _due := INF                  ## ms: the next look


## A text without what is nobody's business: the query of an address (names, places of tests), hosts and long secrets.
static func clean(text: String) -> String:
	for rule in _rules:
		text = (rule[0] as RegEx).sub(text, rule[1], true)
	text = text.strip_edges()
	# a letter outside of the first plane counts as 2, as in JavaScript; one that would be cut in two is left out
	var units := 0
	for i in text.length():
		units += 2 if text.unicode_at(i) > 0xffff else 1
		if units > LONG:
			return text.left(i)
	return text


## `k` = error, warn, perf, load.
func note(k: String, text: String, n := 1) -> void:
	var m := clean(text)
	var key := k if k == "perf" else "%s %s" % [k, _digits.sub(m, "#", true)]
	if m.is_empty() or k not in ORDER or _sent >= MOST:
		return
	if _kept.has(key):
		if k == "perf":
			_kept[key].m = m         # of the speed only the newest counts
		else:
			_kept[key].n += n
		return
	if _kept.size() >= KEPT and k != "load":
		return
	_kept[key] = {"k": k, "m": m, "n": n, "from": 0.0 if k == "perf" or not _seen.has(key) else _seen[key].from}
	_plan()


## The server of this link takes the reports, or there is no such link.
func open(yes: bool) -> void:
	_open = yes
	if yes:
		_due = INF
		_plan()


## In each frame: the page has a timer for this.
func step() -> void:
	if clock.call() >= _due:
		_due = INF
		_go()


func _plan() -> void:
	if not _open or _sent >= MOST:
		return
	var at := INF
	for e: Dictionary in _kept.values():
		if e.k != "perf" or _sent < MOST - SPARE:
			at = minf(at, e.from)
	at = maxf(at, maxf(_last + PAUSE, clock.call()))
	if at < _due:
		_due = at


func _go() -> void:
	var now: float = clock.call()
	if not _open or _sent >= MOST or now < _last + PAUSE:
		_plan()
		return
	var key := ""
	var best := {}
	for k: String in _kept:
		var e: Dictionary = _kept[k]
		if e.from > now or (e.k == "perf" and _sent >= MOST - SPARE):
			continue
		if best.is_empty() or ORDER.find(e.k) < ORDER.find(best.k):
			key = k
			best = e
	if not best.is_empty():
		if not send.call(JSON.stringify({"t": "clog", "k": best.k, "m": best.m, "n": best.n}, "", false)):
			_open = false            # `open` comes again with the next link
			return
		_sent += 1
		_last = now
		_kept.erase(key)
		var times: int = _seen[key].times if _seen.has(key) else 0
		_seen[key] = {"times": times + 1, "from": now + AGAIN * pow(2.0, times)}
	_plan()
