class_name Person
extends RefCounted
## One of the people of the yard: his place, his body while a player is near.

const SHOW := 80.0           ## m
const SEES := 6.0            ## m: he turns to a player

var id: int
var name: String
var role: String
var position: Vector3
var look: int
var home: float              ## his yaw while nobody is there
var yaw: float
var actor: Actor
var _state := Actor.State.new()
var _grounded := false


func _init(e: Dictionary) -> void:
	id = int(e.id)
	look = int(e.look)
	position = Vector3(e.p[0], e.p[1], e.p[2])
	home = e.yaw
	yaw = home
	rename(e)


func rename(e: Dictionary) -> void:
	name = str(e.name)
	role = str(e.role)


## `players` = the module with the bodies; `away`: the people hide in a wave of the siege.
func step(delta: float, world: World, players: Node, view: Actor.View, feet: Vector3, away: bool) -> void:
	if away or position.distance_to(view.eye) > SHOW:
		leave()
		return
	if actor == null:
		if players == null:
			return
		actor = players.body(look)
		world.add_child(actor)
	if not _grounded:
		# the ground under him can come later than he
		var hit := world.ray(position + Vector3.UP, position + Vector3(0, -2, 0), Site.LAYER_WORLD)
		if hit:
			position.y = hit.position.y
			_grounded = true
	var want := atan2(-(feet.x - position.x), -(feet.z - position.z)) if feet.distance_to(position) < SEES else home
	yaw += wrapf(want - yaw, -PI, PI) * (1.0 - exp(-3.0 * delta))
	_state.position = position
	_state.yaw = yaw
	_state.on_floor = true
	actor.update(delta, _state, view)


func leave() -> void:
	if actor:
		actor.queue_free()
		actor = null
