class_name Survivor
extends RefCounted
## One survivor: what the server tells of him, his body while a player is near.

const SHOW := 160.0                ## m: from here on he has a body, from DROP on none
const DROP := 190.0
const AIM := 1.45                  ## m: his gun over his feet
enum Pose { STANDS, HIDDEN, RESTS, CARRIES, BUILDS, LIFTS }      ## of `fpose`
const INNER := 4                   ## posts from here on are behind the second row

var id: int
var name := ""
var look := 0
var weapon := 0
var state := ""                    ## stand, shoot, down, follow, ride, wait, walk, dead
var hp := 0.0
var quest := 0                     ## his call for help, 0 = he helps at the house
var sec := ""                      ## the sector of his squad, "" = he is in none
var role := 1                      ## 0 gunner, 1 rifleman, 2 medic
var battles := 0                   ## his record
var saves := 0
var pose := Pose.STANDS
var post := 0                      ## 0..3 the front, 4..7 the second row
var dies_at := 0                   ## ms: he bleeds until then, 0 = he does not
var car: Array = []                ## [car, seat] while he rides
var position: Vector3
var goal: Vector3                  ## where the server has him
var goal_yaw := 0.0
var actor: Actor
var aim: Zombie
var aim_for := 0.0                 ## s
var gone_in := 0.0                 ## s that his dead body still lies
var voice_in := randf_range(4.0, 10.0)
var prey := ZombieBrain.Prey.new()

var _yaw := 0.0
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
	sec = str(e.sec) if e.get("sec") != null else ""
	role = int(e.get("role", 1))
	battles = int(e.get("battles", 0))
	saves = int(e.get("saves", 0))
	dies_at = Time.get_ticks_msec() + int(float(e.left) * 1000.0) if state == "down" and e.get("left") != null else 0
	if e.get("pose") is Array:
		pose_to(int(e.pose[0]), int(e.pose[1]))
	car = e.car if e.get("car") is Array else []
	goal = Vector3(e.p[0], e.p[1], e.p[2])
	goal_yaw = e.get("yaw", goal_yaw)
	if first or goal.distance_to(position) > 8.0:
		position = goal
		_grounded = false
	_tell_prey()


## The event `fpose`. A number of a newer server is a person who stands.
func pose_to(to: int, at: int) -> void:
	pose = to as Pose if to >= 0 and to <= Pose.LIFTS else Pose.STANDS
	post = at


## s until he bleeds to death.
func left() -> float:
	return maxf(0.0, (dies_at - Time.get_ticks_msec()) / 1000.0) if dies_at else 0.0


func _tell_prey() -> void:
	prey.feet = position
	prey.eye = 0.3 if state == "down" else 0.6 if pose == Pose.HIDDEN else 1.3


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
	_st.crouched = pose == Pose.HIDDEN if sec else state == "shoot" and id % 2 == 1
	aim_for -= delta
	var turn := goal_yaw
	var pitch := 0.0
	if aim and aim_for > 0.0:
		var to := aim.draw - position
		turn = atan2(-to.x, -to.z)
		pitch = atan2(to.y + 1.1 - AIM, Vector2(to.x, to.z).length())
	elif moved.length() > 0.01:
		turn = atan2(-moved.x, -moved.y)
	var soft := 1.0 - exp(-8.0 * delta)
	_yaw = wrapf(_yaw + wrapf(turn - _yaw, -PI, PI) * soft, -PI, PI)
	_st.yaw = _yaw
	_st.pitch += (pitch - _st.pitch) * soft
