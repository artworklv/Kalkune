class_name Survivor
extends RefCounted
## One survivor: what the server tells of him, his body while a player is near.

const SHOW := 160.0                ## m: from here on he has a body, from DROP on none
const DROP := 190.0
const AIM := 1.45                  ## m: his gun over his feet, while he has no body
const SIGHT := 32.0                ## m: the server lets him shoot so far …
const SIGHT_Y := 9.0               ## … and so high
const TURN := 24.0                 ## 1/s: a turn takes 0.2 s; the server waits 0.25 s before the first round

var id: int
var name := ""
var look := 0
var weapon := 0
var state := ""                    ## stand, shoot, down, follow, ride, wait, dead
var hp := 0.0
var quest := 0                     ## his call for help, 0 = he helps at the house
var car: Array = []                ## [car, seat] while he rides
var position: Vector3
var goal: Vector3                  ## where the server has him
var goal_yaw := 0.0
var actor: Actor
var aim: Zombie
var aim_at: Vector3                ## the end of his shot against `aim.draw`
var aim_for := 0.0                 ## s
var gone_in := 0.0                 ## s that his dead body still lies
var voice_in := randf_range(4.0, 10.0)
var prey := ZombieBrain.Prey.new()

var _yaw := 0.0
var _speed := Vector2.ZERO         ## rad/s of the yaw and the pitch
var _find_in := 0.0
var _st := Actor.State.new()
var _grounded := false
var _rode := false


func _init(e: Dictionary) -> void:
	id = int(e.id)
	position = Vector3(e.p[0], e.p[1], e.p[2])
	_yaw = e.get("yaw", 0.0)
	goal_yaw = _yaw
	prey.id = id
	prey.alive = true
	prey.folk = true


## The event `folk`. `first`: he stands there already.
func take(e: Dictionary, first: bool) -> void:
	name = str(e.name)
	look = int(e.look)
	weapon = int(e.w)
	state = str(e.st)
	hp = e.hp
	quest = int(e.quest) if e.get("quest") != null else 0
	car = e.car if e.get("car") is Array else []
	goal = Vector3(e.p[0], e.p[1], e.p[2])
	turn_to(e.get("yaw", goal_yaw))
	if first or goal.distance_to(position) > 8.0:
		position = goal
		_grounded = false
	_tell_prey()


## The server turns him to the next target 0.25 s before the first round: the old target is over.
func turn_to(yaw: float) -> void:
	if absf(wrapf(yaw - goal_yaw, -PI, PI)) > 0.01:
		aim = null
		_find_in = 0.0
	goal_yaw = yaw


## He points his gun at `z` for `seconds`: between the chest and the head, for the page does not know before a round which of them it meets.
func aim_to(z: Zombie, seconds: float) -> void:
	aim = z
	aim_at = (chest(z) + head(z)) / 2.0
	aim_for = seconds


static func chest(z: Zombie) -> Vector3:
	return Vector3(0, z.height() * (0.3 if z.kind.has("low") else 0.62), 0)


static func head(z: Zombie) -> Vector3:
	return Vector3(0, z.height() * 0.93, 0)


## Before the first round the page does not know the target: it is the nearest one that he looks at; for one
## who walks, or whose target just fell, the nearest of all, as the server takes it.
func _find(zombies: Dictionary) -> void:
	var best: Zombie = null
	var ahead := state == "shoot" and (aim == null or aim.mode != ZombieKinds.Mode.DEAD)
	var least := SIGHT
	for id: int in zombies:
		var z: Zombie = zombies[id]
		var way := z.draw - position
		if z.mode in [ZombieKinds.Mode.HIDDEN, ZombieKinds.Mode.RISE, ZombieKinds.Mode.DEAD] or way.length() > least or absf(way.y) > SIGHT_Y:
			continue
		if ahead and absf(wrapf(atan2(-way.x, -way.z) - goal_yaw, -PI, PI)) > 0.15:
			continue
		best = z
		least = way.length()
	if best:
		aim_to(best, 0.4)


func _tell_prey() -> void:
	prey.feet = position
	prey.eye = 0.3 if state == "down" else 1.3


func leave() -> void:
	if actor:
		actor.queue_free()
		actor = null


## One frame. True = he stands or walks here with a body.
func step(delta: float, world: World, view: Actor.View, parent: Node3D) -> bool:
	var d := position.distance_to(view.eye)
	if d > (DROP if actor else SHOW):
		leave()
	if actor == null and d > SHOW:
		position = goal
		_grounded = false
		_tell_prey()
		return false
	if state == "dead":
		if actor:
			actor.update(delta, null, view)
		return false
	if actor == null:
		var players := world.module(&"players")
		if players == null:
			return false
		actor = players.body(look)
		parent.add_child(actor)
	if _ride(delta, world, view):
		return false
	_walk(delta, world)
	if Guns.held(weapon) and not actor.has_model():
		actor.set_weapon(weapon, Guns.default_mods(weapon))
	actor.update(delta, _st, view)
	return true


## In a car the seat has him.
func _ride(delta: float, world: World, view: Actor.View) -> bool:
	var vehicles := world.module(&"vehicles")
	if state == "ride" and car and vehicles and vehicles.has_vehicle(int(car[0])):
		var c := int(car[0])
		var s := int(car[1])
		RemotePlayer.seat_state(vehicles, _st, c, s, false, vehicles.pose(c).basis.get_euler().y + vehicles.facing(c, s), false)
		position = _st.position
		if not _rode:
			actor.set_weapon(255)
		_rode = true
		actor.update(delta, _st, view)
		return true
	if _rode:
		_rode = false
		_st = Actor.State.new()
		position = goal
		_grounded = false
	return false


## His feet are on the ground of this page, once it is loaded; he looks where he goes or shoots.
func _walk(delta: float, world: World) -> void:
	var was := position
	var k := 1.0 - exp(-9.0 * delta)
	position.x += (goal.x - position.x) * k
	position.z += (goal.z - position.z) * k
	var moved := Vector2(position.x - was.x, position.z - was.z)
	if not _grounded or moved.length() > 1e-3:
		var from := Vector3(position.x, goal.y + 1.2, position.z)
		var hit := world.ray(from, from + Vector3.DOWN * 4.0, Site.LAYER_WORLD)
		_grounded = not hit.is_empty()
		position.y = hit.position.y if _grounded else goal.y
	_tell_prey()
	_st.position = position
	_st.velocity = Vector3(moved.x, 0, moved.y) / maxf(delta, 1e-3)
	_st.on_floor = true
	_st.prone = state == "down"
	_st.crouched = state == "shoot" and id % 2 == 1
	aim_for -= delta
	_find_in -= delta
	if aim_for <= 0.0:
		aim = null
	if (aim == null or aim_for <= 0.2 or aim.mode == ZombieKinds.Mode.DEAD) and _find_in <= 0.0 and Guns.held(weapon) and (state == "shoot" or state == "follow"):
		_find_in = 0.05 if aim == null else 0.2
		var zombies := world.module(&"zombies")
		if zombies:
			_find(zombies.all)
	var turn := goal_yaw
	var pitch := 0.0
	if aim:
		var to := aim.draw + aim_at - (actor.butt() if actor else position + Vector3(0, AIM, 0))
		turn = atan2(-to.x, -to.z)
		pitch = atan2(to.y, Vector2(to.x, to.z).length())
	elif moved.length() > 0.01:
		turn = atan2(-moved.x, -moved.y)
	_yaw = wrapf(_turned(0, wrapf(_yaw - turn, -PI, PI), delta) + turn, -PI, PI)
	_st.yaw = _yaw
	_st.pitch = _turned(1, _st.pitch - pitch, delta) + pitch


## What is left of the way `off` to the target after `delta`: it begins and ends slowly, and never goes past it.
func _turned(axis: int, off: float, delta: float) -> float:
	var k := exp(-TURN * delta)
	var push := (_speed[axis] + TURN * off) * delta
	_speed[axis] = (_speed[axis] - TURN * push) * k
	return (off + push) * k
