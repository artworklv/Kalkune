extends RefCounted
## One run of the bot: the street, the houses to play, the houses with a way only, the hole (plan of tools/walk.mjs).

const Bot := preload("res://tests/walk/world.gd")
const Play := preload("res://tests/walk/house.gd")
const Legs := preload("res://tests/walk/legs.gd")
const Plant := preload("res://tests/walk/plant.gd")
const SAME := 6.0        ## m: holes of the ground nearer than this are one

var _bot := Bot.new()
var _faults: Array[Dictionary] = []
var _done: Array[String] = []


## {faults, done, track}
func run(tree: SceneTree, job: Dictionary) -> Dictionary:
	var plan: Dictionary = job.plan
	await _bot.open(tree, job.dir, job.tiles)
	await Plant.put(_bot, plan.get("plant", []))
	_time("start")
	var roads: Dictionary = plan.get("roads", {})
	var ids: Array = plan.get("ids", [])
	var others: Array = plan.get("open", []).filter(func(id: float) -> bool: return id not in ids)
	await _street(plan.get("road", []))
	_time("street")
	var play := Play.new(_bot, _fault, _done.append)
	for id: float in ids:
		var c: Array = job.houses[str(int(id))]
		await play.play(int(id), roads.get(str(int(id))), Vector3(c[0], 0, c[1]), c[2])
		_time("house %d" % id)
	var free := 0
	var shut := 0
	for id: float in others:
		var got := await play.reach(int(id), roads[str(int(id))])
		free += int(got == 1)
		shut += int(got == -1)
		_time("way %d" % id)
	if others:
		_done.append("проход от дороги есть ещё к %d домам из %d" % [free, others.size() - shut])
	if play.ways:
		_done.append("от дороги до двери пешком: %d из %d" % [play.walked, play.ways])
	if ids:
		var c: Array = job.houses[str(int(ids[0]))]
		await play.hole(int(ids[0]), Vector3(c[0], 0, c[1]), c[2])
	_bot.close()
	return {"faults": _faults, "done": _done, "track": _bot.legs.track}


func _time(what: String) -> void:
	print("walk: %.1f s %s" % [Time.get_ticks_msec() / 1000.0, what])


## `house` = null: a fault of the street. `at` = null: where he stands.
func _fault(kind: String, text: String, house: Variant, at: Variant) -> void:
	var p: Vector3 = at if at is Vector3 else _bot.player.position
	for f in _faults:
		if f.kind == kind and f.item == house and f.text == text:
			return
		if kind == "ground" and f.kind == kind and Vector2(f.at[0] - p.x, f.at[2] - p.z).length() < SAME:
			return
	_faults.append({"kind": kind, "text": text, "item": house, "at": [snappedf(p.x, 0.1), snappedf(p.y, 0.1), snappedf(p.z, 0.1)]})


## Runs along the road from point to point and stays on the ground.
func _street(road: Array) -> void:
	if road.size() < 2:
		return
	var legs := _bot.legs
	var from: Array = road[0]
	if not await _bot.settle(from[0], from[1]):
		_fault("street", "плитка дороги не загрузилась", null, Vector3(from[0], 0, from[1]))
		return
	var stands := await _bot.stand(from[0], from[1])
	var came := 0
	for p: Array in road.slice(1):
		_bot.trunks()
		var to := Vector3(p[0], 0, p[1])
		var last := _bot.player.position
		if stands and await legs.walk(to, 1.5, 14.0, true):
			came += 1
		if legs.fell or not stands:
			if legs.fell:
				_fault("ground", "провалился под землю на улице между [%.1f, %.1f] и [%.1f, %.1f]" % [last.x, last.z, to.x, to.z], null, null)
			await _bot.settle(to.x, to.z)
			stands = await _bot.stand(to.x, to.z)
	if came < (road.size() - 1) * 0.6:
		_fault("street", "по улице пройдено %d из %d отрезков: что-то мешает" % [came, road.size() - 1], null, null)
	_done.append("улица: %d из %d отрезков" % [came, road.size() - 1])
