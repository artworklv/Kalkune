class_name FolkWarnings
extends RefCounted
## A survivor near the player warns him of a zombie in his back (#256). The page decides it, and it says only what is true: the zombie is awake, near,
## behind the player, nothing stands between them, and the survivor sees it. A warning goes before all other lines and has a pause of its own.

const Mode := ZombieKinds.Mode
const NEAR := 6.0                  ## m from the player
const BEHIND := deg_to_rad(100.0)  ## from the middle of his view
const HIGH := 2.5                  ## m: a zombie on another floor is no danger now
const SPEAKS := 14.0               ## m from the player to the survivor
const PAUSE := 3.0                 ## s between two warnings
const AGAIN := 12.0                ## s: the same zombie
const LOOK := 0.15
const TEXTS := 3

var _folk: Node3D
var _world: World
var _pause := 0.0
var _look_in := 0.0
var _told: Dictionary[int, float] = {}      ## zombie -> s until somebody warns of it again
var _text := -1


func _init(folk: Node3D, world: World) -> void:
	_folk = folk
	_world = world


func step(delta: float) -> void:
	_pause = maxf(0.0, _pause - delta)
	for id: int in _told.keys():
		_told[id] -= delta
		if _told[id] <= 0.0:
			_told.erase(id)
	_look_in -= delta
	if _look_in > 0.0 or _pause > 0.0 or _folk.all.is_empty():
		return
	_look_in = LOOK
	var player := _world.player
	var net := _world.module(&"net")
	var zombies := _world.module(&"zombies")
	var camera := _world.get_viewport().get_camera_3d()
	if zombies == null or camera == null or net == null or net.mode != "play" or not net.alive or net.seated:
		return
	var z := threat(zombies.all, player.position, -camera.global_basis.z)
	if z == null:
		return
	var n := speaker(z, player.position)
	if n and _is_free(player.position + Vector3(0, 1.4, 0), z):
		_warn(n, z)


## The nearest one in the back of a player at `feet` who looks along `view`; null = there is none.
func threat(all: Dictionary[int, Zombie], feet: Vector3, view: Vector3) -> Zombie:
	var best: Zombie = null
	var least := NEAR
	for id in all:
		var z := all[id]
		if z.mode in [Mode.HIDDEN, Mode.DEAD, Mode.RISE, Mode.EAT] or not z.act in [ZombieKinds.Act.NONE, ZombieKinds.Act.HUNT] or _told.has(id):      # a resident that has not seen him is no danger
			continue
		var to := z.draw - feet
		if absf(to.y) > HIGH:
			continue
		var far := Vector2(to.x, to.z).length()
		if far < least and is_behind(view, to):
			least = far
			best = z
	return best


static func is_behind(view: Vector3, to: Vector3) -> bool:
	return absf(Vector2(view.x, view.z).angle_to(Vector2(to.x, to.z))) > BEHIND


## The nearest survivor who can speak and sees it.
func speaker(z: Zombie, feet: Vector3) -> Survivor:
	var best: Survivor = null
	var least := SPEAKS
	for id: int in _folk.all:
		var n: Survivor = _folk.all[id]
		if n.state in ["down", "dead", ""]:
			continue
		var far := n.position.distance_to(feet)
		if far < least and _is_free(n.position + Vector3(0, 1.5, 0), z):
			least = far
			best = n
	return best


func _is_free(eye: Vector3, z: Zombie) -> bool:
	return _world.ray(eye, z.draw + Vector3(0, 0.4 if z.crawls() else 1.2, 0)).is_empty()


func _warn(n: Survivor, z: Zombie) -> void:
	_pause = PAUSE
	_told[z.id] = AGAIN
	_text = (_text + 1 + randi() % (TEXTS - 1)) % TEXTS      # never the same words twice
	_folk.squads.speak(n, I18n.text("warn.behind.%d" % _text))
	_folk.voice(n, "call_shout", 1.6, 0.9)


func clear() -> void:
	_told.clear()
	_pause = 0.0
