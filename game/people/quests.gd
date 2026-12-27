class_name Quests
extends RefCounted
## The quests of the server (quests.js): their present step, its thing, the crates, what the use key does. The server writes the texts,
## checks each step and gives the rewards.

const TALK := 3.2                ## m
const USE := 2.2
const END := 6.0                 ## s that the end of a quest stays on the screen
const STORY := 14.0              ## s that the story of a journey stays on its card

class Quest:
	var id: int
	var data := {}               ## {id, kind, title, text, by, all, mine, step, at, n, reward}
	var step: Dictionary: get = _get_step
	var left := NAN              ## s of the step
	var story := 0.0             ## s that its story still shows: the truth of a journey was found
	var over := 0.0              ## s that its end still shows; > 0 = ended
	var ok := false
	var end_text := ""
	var reward := ""
	var voted := -1

	func _get_step() -> Dictionary:
		return data.get("step", {})

	## The thing that lies in the world for this step: "", bring, tag, find, defuse.
	func thing() -> String:
		if over > 0.0:
			return ""
		var kind: String = step.get("type", "")
		if kind in ["bring", "tag"]:
			return kind if int(step.get("carrier", -1)) == 0 else ""
		return kind if kind in ["find", "defuse"] else ""

signal came(quest: Quest)                      ## a new one
signal went_on(quest: Quest)                   ## its next step
signal told(quest: Quest)                      ## its story goes on
signal changed(quest: Quest)
signal ended(quest: Quest)
signal gone(quest: Quest)
signal ticked(quest: Quest)                    ## a second of its step is over

var list: Dictionary[int, Quest] = {}
var crates: Dictionary[int, Vector3] = {}


static func point(p: Variant) -> Vector3:
	return Vector3(p[0], p[1], p[2]) if p is Array and p.size() == 3 else Vector3.INF


func clear() -> void:
	for id: int in list.keys():
		var q := list[id]
		list.erase(id)
		gone.emit(q)
	crates.clear()


func take(data: Dictionary) -> void:
	var id := int(data.id)
	var q: Quest = list.get(id)
	var fresh := q == null
	if fresh:
		q = Quest.new()
		q.id = id
		list[id] = q
	var next: bool = not fresh and q.data.get("at") != data.get("at")
	if next:
		q.voted = -1
	var truth: bool = not fresh and q.data.get("text") != data.get("text")
	if truth:
		q.story = STORY
	q.data = data
	q.left = data.step.left if data.step.get("left") != null else NAN
	if fresh:
		came.emit(q)
	elif next:
		went_on.emit(q)
	if truth:
		told.emit(q)
	changed.emit(q)


func end(ev: Dictionary) -> void:
	var q: Quest = list.get(int(ev.id))
	if q == null:
		return
	q.over = END
	q.ok = ev.ok
	q.end_text = str(ev.text)
	q.reward = str(ev.reward) if ev.get("reward") else ""
	ended.emit(q)
	changed.emit(q)


func step(delta: float) -> void:
	for id: int in list.keys():
		var q := list[id]
		if q.over > 0.0:
			q.over -= delta
			if q.over <= 0.0:
				list.erase(id)
				gone.emit(q)
			continue
		if q.story > 0.0:
			q.story -= delta
			if q.story <= 0.0:
				changed.emit(q)
		if not is_nan(q.left):
			var was := ceili(q.left)
			q.left = maxf(0.0, q.left - delta)
			if ceili(q.left) != was:
				ticked.emit(q)


## The quest whose vote is open for the own player, or null.
func voting() -> Quest:
	for id in list:
		var q := list[id]
		if q.data.get("mine", false) and q.over == 0.0 and q.step.get("type") == "choose" and q.step.get("options"):
			return q
	return null


## The world event in which the own player can take part, or null.
func open_event(mine := false) -> Quest:
	for id in list:
		var q := list[id]
		if q.data.get("all", false) and q.data.get("mine", false) == mine and q.over == 0.0:
			return q
	return null


static func _near(p: Vector3, feet: Vector3, r: float) -> bool:
	return p.is_finite() and Vector2(p.x - feet.x, p.z - feet.z).length() < r and absf(p.y - feet.y) < 1.8


## Quest `id` is at the step that takes its people along.
func leads(id: int) -> bool:
	return list.has(id) and list[id].step.get("type") in ["lead", "board"]


## The wounded of quest `id` need the bag, not only a bandage.
func needs_bag(id: int) -> bool:
	return list.has(id) and list[id].data.get("kind") == "medicine"


## The points for the maps: {kind, x, z, name}; "sos" = people wait there.
func calls() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in list:
		var q := list[id]
		if q.over == 0.0 and q.step.get("p") and (q.data.get("mine", false) or q.data.get("all", false)):
			out.append({"kind": "sos" if q.step.get("folk") else "goal", "x": q.step.p[0], "z": q.step.p[2], "name": str(q.data.title)})
	return out


## What the use key does for a quest or a crate at `feet`: {key, text (key of a text), hold (s), event (for the server)} or {}, with `knock` = the
## door on which he knocks. `me` = the own number; `player_at(id) -> Vector3` = the feet of another player.
func usable(feet: Vector3, me: int, player_at: Callable) -> Dictionary:
	for id in list:
		var q := list[id]
		if q.over > 0.0:
			continue
		var s := q.step
		var carrier := int(s.get("carrier")) if s.get("carrier") != null else -1
		var at := point(s.get("p"))
		var out := {"key": "q%d" % id, "hold": 0.0, "event": {"t": "use", "q": id}}
		match s.get("type", ""):
			"find":
				if _near(point(s.get("thing")), feet, USE):
					return out.merged({"text": "quest.find", "hold": s.get("hold", 1.0)}, true)
			"knock":
				if _near(at, feet, USE):
					var switch: bool = q.data.get("kind") == "signal"
					out.merge({"key": "q%dk" % id, "text": "quest.use" if switch else "quest.knock", "hold": s.get("hold", 3.0)}, true)
					return out if switch else out.merged({"knock": at})
			"defuse":
				if _near(at, feet, USE):
					return out.merged({"text": "quest.defuse", "hold": s.get("hold", 3.0)}, true)
			"bring", "tag":
				if carrier == 0 and _near(at, feet, USE):
					return out.merged({"key": "q%dt" % id, "text": "quest.take"}, true)
				if s.type == "bring" and carrier == me and _near(at, feet, TALK if s.get("npc") else 3.0):
					return out.merged({"key": "q%dg" % id, "text": "quest.give"}, true)
				if s.type == "tag" and carrier > 0 and carrier != me and (player_at.call(carrier) as Vector3).distance_to(feet) < 2.4:
					return out.merged({"key": "q%ds" % id, "text": "quest.take"}, true)
	for id in crates:
		if _near(crates[id], feet, USE):
			return {"key": "c%d" % id, "text": "crate.open", "hold": 0.0, "event": {"t": "crateuse", "id": id}}
	return {}


## Where the mark of a quest stands, INF = none. `person_at(id) -> Vector3` = the feet of a person of the yard, `car_at(c)` = the place
## of a car or INF.
func mark(q: Quest, me: int, player_at: Callable, person_at: Callable, car_at: Callable) -> Vector3:
	if q.over > 0.0 or not (q.data.get("mine", false) or q.data.get("all", false)):
		return Vector3.INF
	var s := q.step
	var carrier := int(s.get("carrier")) if s.get("carrier") != null else 0
	if s.get("car") != null:
		var car: Vector3 = car_at.call(int(s.car))
		if car.is_finite() and (not s.get("p") or car.distance_to(player_at.call(me)) > 6.0):
			return car + Vector3(0, 1.8, 0)
	if s.get("type") == "tag" and carrier and carrier != me:
		return player_at.call(carrier) + Vector3(0, 2, 0)
	if s.get("type") == "talk" and s.get("npc"):
		var at: Vector3 = person_at.call(int(s.npc))
		if at.is_finite():
			return at + Vector3(0, 2.1, 0)
	return point(s.get("p")) + Vector3(0, 1.4, 0)
