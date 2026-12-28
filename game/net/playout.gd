class_name Playout
extends RefCounted
## The clock of the time line: server time − page time, from the snapshots that had the shortest way. The time line
## follows it slowly, so that one early or late snapshot does not move the players.

const BUFFER := 0.1         ## s: the delay of the other players behind the newest snapshot
const DRIFT := 0.0005       ## s for each snapshot: how fast the offset forgets its best link delay

var _best := NAN
var _offset := NAN


## A snapshot of the server time `t` came at the page time `now`.
func arrive(t: float, now: float) -> void:
	var d := t - now
	_best = d if is_nan(_best) else maxf(_best - DRIFT, d)
	if is_nan(_offset) or absf(_best - _offset) > 0.5:
		_offset = _best


## The server time to show at `now`, once in a frame; INF = no snapshot yet (each track shows its last pose).
func time(now: float, delta: float) -> float:
	if is_nan(_offset):
		return INF
	_offset += (_best - _offset) * minf(1.0, 4.0 * delta)
	return now + _offset - BUFFER


## The time of the server at `now` without the way of the snapshot; INF = no snapshot yet.
func server(now: float) -> float:
	return INF if is_nan(_offset) else now + _offset


func reset() -> void:
	_best = NAN
	_offset = NAN
