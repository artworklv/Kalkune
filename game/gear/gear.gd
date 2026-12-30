extends Node3D
## What a player carries besides his guns (docs/modules.md, "The field kit"): the Claymores, the fast travel and the artillery strike. The numbers come
## from `welcome.field`, the counts from `purse.bag` (`Combat.bag`). Without them the module is off.

var claymores: Claymores
var strikes: Strikes
var land: GearLand
var field := {}

var _world: World
var _combat: Combat
var _net: Node


func setup(world: World) -> void:
	_world = world
	_combat = world.module(&"weapons")
	_net = world.module(&"net")
	var territory := world.module(&"territory")
	land = GearLand.new(world, territory.meta if territory and territory.get("meta") is Dictionary else {})
	claymores = Claymores.new(world, _combat)
	strikes = Strikes.new(world, _combat, land)
	add_child(claymores)
	add_child(strikes)
	if _combat and _combat.binoculars:
		_combat.binoculars.called.connect(_point)
	if _net:
		_net.event.connect(take)


func take(ev: Dictionary) -> void:
	match ev.t:
		"welcome":
			claymores.clear()
			strikes.clear()
			field = ev.get("field", {})
			claymores.open(field)
			strikes.open(field)
			for m: Dictionary in ev.get("mines", []):
				claymores.add(m, true)
			for s: Dictionary in ev.get("strikes", []):
				strikes.add(s)
		"mine":
			claymores.add(ev)
		"minegone":
			claymores.remove(int(ev.id))
		"mineblast":
			claymores.blast(ev)
		"nomine":
			_combat.note([{"icon": "claymore", "cls": "ban"}], _combat.text("mine.many", {"n": field.claymore.most}))
		"strike":
			strikes.add(ev)
		"shell":
			strikes.lands(ev)
		"nostrike":
			strikes.refuse(ev)
		"notravel":
			_combat.note([{"icon": "travel", "cls": "ban"}], _combat.text("travel." + ev.why))


## The strike goes where the binoculars look.
func _point(at: Vector3) -> void:
	if field.is_empty() or _combat.bag.get("strike", 0) <= 0:
		return
	var why := strikes.call_at(Vector2(at.x, at.z))
	if why:
		_combat.note([{"icon": "strike", "cls": "ban"}], strikes.words(why))


# ---------------------------------------------------------------- the fast travel

## Why the journey to `p` cannot begin, "" = it can. The server has the same rules, and it knows more of the dead.
func travel_stop(p: Vector2) -> String:
	if field.is_empty() or _combat.bag.get("travel", 0) <= 0:
		return "none"
	if not _combat.seat().is_empty():
		return "seat"
	if not land.inside(p):
		return "fence"
	var sectors := _world.module(&"sectors") as Sectors
	if sectors:
		for row: Sectors.Sector in sectors.rows.values():
			if not row.ours() and row.at().distance_to(p) < float(field.travel.held):
				return "held"
	return ""


func travel(to: Dictionary) -> void:
	_combat.tell({"t": "travel", "p": Combat.point(to.position), "yaw": snappedf(to.yaw, 0.001)})


# ---------------------------------------------------------------- the frame, the keys, the maps

func _process(delta: float) -> void:
	if _combat == null or _combat.trace == null:
		return
	claymores.step(delta)
	strikes.step(delta)


func _unhandled_input(event: InputEvent) -> void:
	if _combat == null or not event.is_action(&"claymore") or event.is_echo():
		return
	claymores.key(event.is_pressed())
	get_viewport().set_input_as_handled()


func usable(from: Vector3, to: Vector3) -> Dictionary:
	return claymores.usable(from, to)


func map_marks() -> Array:
	return claymores.map_marks() + strikes.map_marks()
