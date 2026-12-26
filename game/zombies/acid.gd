class_name ZombieAcid
extends RefCounted
## The acid of a glutton: it flies, it lies on the ground for some seconds, it burns who stands in it.

const GRAVITY := 9.81
const POOL_S := 6.0
const POOL_R := 2.3
const BURN := 0.5            ## s between two hurts

signal burns(at: Vector3)    ## the own player stands in it

var drops: Array[Dictionary] = []      ## in the air: {p, v, t}
var pools: Array[Dictionary] = []      ## on the ground: {p, t, at}

var _world: World
var _effects: ZombieEffects
var _next := 0.0
var _clock := 0.0


func _init(world: World, effects: ZombieEffects) -> void:
	_world = world
	_effects = effects


func spit(from: Vector3, velocity: Vector3) -> void:
	drops.append({"p": from, "v": velocity, "t": 0.0})


func clear() -> void:
	drops.clear()
	pools.clear()


## `feet` = the own player on foot, INF = he is not there.
func step(delta: float, feet: Vector3) -> void:
	_clock += delta
	for i in range(drops.size() - 1, -1, -1):
		var a := drops[i]
		a.t += delta
		var from: Vector3 = a.p
		var to: Vector3 = from + a.v * delta
		var hit := _world.ray(from, to, Site.LAYER_WORLD)
		a.p = hit.position if hit else to
		a.v.y -= GRAVITY * delta
		_effects.particles({"n": 3, "p": a.p, "jitter": 0.12, "spread": 0.5, "tile": ZombieEffects.Tile.DROP, "color": 0x9db82a, "size": 0.05, "life": 0.5, "gravity": 0.6, "drag": 0.4, "stretch": 0.03, "hold": true})
		_effects.particles({"n": 1, "p": a.p, "spread": 0.2, "tile": ZombieEffects.Tile.SMOKE, "color": 0x7d8f2c, "alpha": 0.5, "size": [0.15, 0.5], "life": 0.5, "drag": 2.0})
		if hit.is_empty() and a.t < 5.0:
			continue
		drops.remove_at(i)
		_land(a.p - (to - from).normalized() * 0.1)
	for i in range(pools.size() - 1, -1, -1):
		var q := pools[i]
		q.t -= delta
		if q.t <= 0.0:
			pools.remove_at(i)
			continue
		q.at -= delta
		if q.at <= 0.0:
			q.at = 0.12
			_effects.particles({"n": 2, "p": _in_pool(q.p, POOL_R) + Vector3(0, 0.05, 0), "dir": Vector3.UP, "cone": 0.3, "speed": [0.3, 0.9], "tile": ZombieEffects.Tile.SMOKE, "color": 0x8fa531, "alpha": 0.35,
				"size": [0.2, 0.9], "life": 1.3, "drag": 1.0})
		if feet.is_finite() and _clock >= _next and absf(feet.y - q.p.y) < 1.0 and Vector2(feet.x - q.p.x, feet.z - q.p.z).length() < POOL_R:
			_next = _clock + BURN
			burns.emit(feet)


static func _in_pool(at: Vector3, r: float) -> Vector3:
	var w := randf() * TAU
	return at + Vector3(cos(w), 0, sin(w)) * r * sqrt(randf())


func _land(at: Vector3) -> void:
	var f := _effects.floor_under(at)
	var p := Vector3(at.x, f if f > -INF else at.y, at.z)
	pools.append({"p": p, "t": POOL_S, "at": 0.0})
	_effects.sound("z_acid", p)
	for k in 5:
		_effects.stain(_in_pool(p, POOL_R * 0.6), ZombieEffects.Mark.SCORCH, randf_range(0.9, 1.7))
	_effects.particles({"n": 36, "p": p, "dir": Vector3.UP, "cone": 1.2, "speed": [1.5, 5.0], "tile": ZombieEffects.Tile.DROP, "color": 0xa4c22c, "size": 0.03, "life": 1.1, "gravity": 1.0, "drag": 0.4, "stretch": 0.03,
		"hold": true, "floor": p.y})
