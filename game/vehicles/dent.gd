class_name Dent
extends RefCounted
## The deformation of a car body by a crash (dent.js): each page bends the same car in the same way. dent.gdshaderinc has
## the same function for the picture; here it bends the hulls of the physics and the shell for the bullets.
##
## A dent is 8 numbers, `Dent` of the server: the contact point (car frame, m), the unit direction of the push on the car, the
## half width of the contact (m), the impact speed (m/s). The body moves along the push, by the depth at the contact and less
## over the crumple zone behind it: no point overtakes the point before it.

const FREE_SPEED := 4.0            ## m/s: no dent up to this speed
const DEPTH := 0.032               ## m for each m/s above it
const MIN_DEPTH := 0.05
const FRONT_DEPTH := 0.70
const SIDE_DEPTH := 0.32
const ZONE := 2.2                  ## the length of the crumple zone / the depth
const MIN_ZONE := 0.7
const FRONT_ZONE := 1.4
const SIDE_ZONE := 0.8
const EDGE := 0.45                 ## m: the dent fades beside the contact
const FLAT_Y := 0.35               ## m above and below the contact that go in as deep as the contact
const FOLD := 0.1                  ## the height of the sheet metal folds: a part of the depth, at most MAX_FOLD
const MAX_FOLD := 0.02

var at: Vector3
var way: Vector3
var wide: float
var speed: float

var _depth := 0.0                  ## 0 = no dent: the push is vertical
var _zone := 0.0
var _u := Vector3.ZERO             ## the push without its vertical part


func _init(p: Vector3, d: Vector3, w: float, v: float) -> void:
	at = p
	way = d
	wide = w
	speed = v
	var flat := Vector3(d.x, 0, d.z)
	if flat.length() < 1e-3:
		return
	var side := absf(d.x) > absf(d.z)
	_u = flat.normalized()
	_depth = clampf(DEPTH * (v - FREE_SPEED), MIN_DEPTH, SIDE_DEPTH if side else FRONT_DEPTH)
	_zone = clampf(ZONE * _depth, MIN_ZONE, SIDE_ZONE if side else FRONT_ZONE)


## From the list of the server.
static func of(n: Array) -> Dent:
	return Dent.new(Vector3(n[0], n[1], n[2]), Vector3(n[3], n[4], n[5]), n[6], n[7])


## Where the point `p` of the car frame is after this dent.
func bend(p: Vector3) -> Vector3:
	if _depth == 0.0:
		return p
	var e := p - at
	var s := e.x * _u.x + e.z * _u.z                 # along the push: 0 at the contact, + = behind it
	if s >= _zone:
		return p
	var across := maxf(0.0, absf(e.z * _u.x - e.x * _u.z) - wide)
	var rho := Vector2(across, 0.6 * maxf(0.0, absf(e.y) - FLAT_Y)).length()
	if rho >= EDGE:
		return p
	var m := _depth * (1.0 - smoothstep(0.0, EDGE, rho)) * (1.0 if s <= 0.0 else 1.0 - smoothstep(0.0, _zone, s))
	var a := minf(MAX_FOLD, FOLD * m)
	var fold := a * sin(19.0 * p.y + 0.6) * sin(23.0 * p.x + 21.0 * p.z)
	return Vector3(p.x + _u.x * m + _u.z * fold, p.y + a * sin(23.0 * p.x + 1.7) * sin(21.0 * p.z + 2.9), p.z + _u.z * m - _u.x * fold)


## The points `list` after all `dents`, in their order.
static func bend_all(dents: Array[Dent], list: PackedVector3Array) -> PackedVector3Array:
	var out := list.duplicate()
	for d in dents:
		for i in out.size():
			out[i] = d.bend(out[i])
	return out
