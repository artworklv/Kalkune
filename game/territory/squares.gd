class_name TownSquares
extends RefCounted
## The collision that is not built yet, in squares of 32 m. The search goes in rings round the eye, so that a tile with
## hundreds of bodies costs nothing while they wait.

const SIZE := 32.0
const RINGS := 40              ## 1280 m: farther than any loaded tile

var _of: Dictionary[Vector2i, Array] = {}
var _at := Vector2i(1 << 20, 0)
var _ring := 0


static func square(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / SIZE), floori(z / SIZE))


func add(x: float, z: float, job: Array) -> void:
	var at := square(x, z)
	_of.get_or_add(at, []).append(job)
	_ring = mini(_ring, maxi(absi(at.x - _at.x), absi(at.y - _at.y)))


func is_empty() -> bool:
	return _of.is_empty()


## The nearest job, taken out; [] = nothing waits. `ring` tells how far the square of it is.
func next(eye: Vector3) -> Array:
	if _of.is_empty():
		return []
	var here := square(eye.x, eye.z)
	if here != _at:
		_at = here
		_ring = 0
	while _ring < RINGS:
		for i in range(-_ring, _ring + 1):
			for k: int in range(-_ring, _ring + 1) if absi(i) == _ring else [-_ring, _ring]:
				var at := here + Vector2i(i, k)
				if _of.has(at):
					var job: Array = _of[at].pop_back()
					if _of[at].is_empty():
						_of.erase(at)
					return job
		_ring += 1
	_of.clear()      # of tiles that are gone
	return []


## The distance (m) of the ring where `next` looks.
func reach() -> float:
	return maxf(0.0, _ring - 1) * SIZE
