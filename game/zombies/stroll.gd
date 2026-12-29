class_name ZombieStroll
extends RefCounted
## The slow way of a zombie that nobody disturbed: to and fro between two points, by the clock of the server. No poses come for
## it: `at(t)` is `Walk::at` of the server (src/game/roam.rs), and `tests/data/walk.json` keeps the two equal. The numbers are no
## vectors: those have 32 bits.

const TURN := 2.5                ## s for the turn at an end

## The result of `at`.
var x := 0.0
var y := 0.0
var z := 0.0
var yaw := 0.0
var walks := false               ## it stands at an end now, or it goes
var speed := 0.0                 ## m/s, while it goes

var _ax: float
var _ay: float
var _az: float
var _dx: float
var _dy: float
var _dz: float
var _go: float
var _there: float
var _all: float
var _ahead: float
var _side: float
var _turn: float


## `way` = the field `walk` of a zombie: [x, y, z, x, y, z, seed, start].
func _init(way: Array) -> void:
	_ax = way[0]
	_ay = way[1]
	_az = way[2]
	_dx = way[3] - _ax
	_dy = way[4] - _ay
	_dz = way[5] - _az
	var seed_ := int(way[6])
	var length := sqrt(_dx * _dx + _dz * _dz)
	speed = 0.45 + 0.4 * FarBattle.part(seed_, 0, 0)
	_go = length / speed
	_there = 3.0 + 8.0 * FarBattle.part(seed_, 0, 1)
	_all = 2.0 * _go + _there + 3.0 + 8.0 * FarBattle.part(seed_, 0, 2)
	_ahead = _all * FarBattle.part(seed_, 0, 3) - float(way[7])
	_side = (FarBattle.part(seed_, 0, 4) - 0.5) / length
	_turn = atan2(-_dx, -_dz)


func at(t: float) -> void:
	var s := fposmod(t + _ahead, _all)
	var u := 0.0
	var k := 0.0
	walks = false
	if s < _go:
		u = s / _go
		walks = true
	elif s < _go + _there:
		u = 1.0
		k = minf((s - _go) / TURN, 1.0)
	elif s < 2.0 * _go + _there:
		u = 1.0 - (s - _go - _there) / _go
		k = 1.0
		walks = true
	else:
		k = 1.0 + minf((s - 2.0 * _go - _there) / TURN, 1.0)
	var off := _side * sin(PI * u)
	x = _ax + u * _dx - off * _dz
	y = _ay + u * _dy
	z = _az + u * _dz + off * _dx
	yaw = _turn + PI * k
