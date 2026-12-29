class_name CommanderRadio
extends RefCounted
## The voice of the commander of the horde (#150): which line comes, and when. The lines are in menu/lang/commander_lines.json, [en, lv, ru].
## No line names a place, and a feint has the same lines as an attack. A call for help and each other line of the radio go first.

const PAUSE := 300000            ## ms between two lines
const LATE := 20000              ## ms: a line that waits longer does not come
const FIRST := 1500              ## ms that a line waits for a call for help of the same moment
const APART := 5                 ## other lines before the same one comes again

static var data: Dictionary = (load("res://menu/lang/commander_lines.json") as JSON).data

var clock: Callable = Time.get_ticks_msec

var _line: Array = []            ## what waits, in the three languages
var _from := 0
var _spoke := -PAUSE
var _last: Array[Array] = []


## `seed_of` = something that is the same on all pages: they get the same line.
func wants(who: String, moment: String, seed_of: String) -> void:
	var t: int = clock.call()
	if t - _spoke < PAUSE:
		return
	var list: Array = data[who][moment]
	var from := seed_of.hash() % list.size()
	var best: Array = []
	var oldest := APART + 1
	for i in list.size():
		var line: Array = list[(from + i) % list.size()]
		var at := _last.find(line)
		if at < 0:
			best = line
			break
		if at < oldest:      # all of them came: the one that is the longest ago
			oldest = at
			best = line
	_line = best
	_from = t


## The line that comes now in the language of the player, "" = none. `busy` = somebody else speaks, a fight runs, or nobody can read it.
func next(busy: bool) -> String:
	if _line.is_empty():
		return ""
	var t: int = clock.call()
	if t - _from > LATE:
		_line = []
	if busy or t - _from < FIRST or _line.is_empty():
		return ""
	var out: String = _line[CommanderRadio.language()]
	_last.append(_line)
	if _last.size() > APART:
		_last.pop_front()
	_spoke = t
	_line = []
	return out


func clear() -> void:
	_line = []


## The place of the language of the player in a row of three texts.
static func language() -> int:
	return maxi(0, I18n.LANGS.find_custom(func(l: Array) -> bool: return l[0] == I18n.language))
