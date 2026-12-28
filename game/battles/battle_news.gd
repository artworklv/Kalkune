class_name BattleNews
extends RefCounted
## The server tells the new state of a sector when the last step of its fight starts, up to 20 s before the picture of the fight ends.
## This keeps the row until then. `Sectors` asks it.

var _ends: Dictionary[String, float] = {}      ## sector -> the end of its last step on the clock of the server
var _rows: Dictionary[String, Dictionary] = {}


func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			_ends.clear()
			_rows.clear()
			if ev.get("war") is Dictionary:
				for b: Dictionary in ev.war.get("battles", []):
					_note(b)
		"battle":
			_note(ev)
		"battleoff":
			if _ends.has(ev.sec):          # nothing of it shows any more
				_ends[ev.sec] = -INF
		"war":
			if ev.get("rows"):             # a new war
				_ends.clear()
				_rows.clear()


func _note(b: Dictionary) -> void:
	if b.get("end"):
		_ends[b.sec] = float(b.at) + float(b.s)
	else:                              # a new fight: what the old one left is no news now
		_ends.erase(b.sec)
		_rows.erase(b.sec)


## The event `sector` waits: the page still shows the fight. `time` = the clock of the server, INF = not known yet.
func keeps(ev: Dictionary, time: float) -> bool:
	var id: String = ev.row[0]
	if not _ends.has(id) or is_finite(time) and time >= _ends[id]:
		return false
	_rows[id] = ev
	return true


## The rows whose fight is over now.
func due(time: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if is_finite(time):
		for id: String in _ends.keys():
			if time >= _ends[id]:
				_ends.erase(id)
				if _rows.has(id):
					out.append(_rows[id])
					_rows.erase(id)
	return out
