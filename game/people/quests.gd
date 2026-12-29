class_name Quests
extends RefCounted
## The missions of the server (quests.js): their present step, its thing, the crates, what the use key does, which of them the screen
## shows. The server writes the texts, checks each step, gives the rewards and says who takes part: who is near the goal.

const CARDS := 2                 ## missions with a card at the left
const MARKS := 3                 ## marks in the view, with those of the wounded survivors
const USE := 2.2                 ## m
const GIVE := 3.0
const AT_CAR := 6.0              ## m: nearer than this to the car of a step its goal counts
const END := 6.0                 ## s that the end of a mission stays on the screen
const STORY := 14.0              ## s that the story stays on the own card

class Quest:
	var id: int
	var data := {}               ## {id, kind, title, text, by, all, mine, step, at, n, reward}
	var step: Dictionary: get = _get_step
	var mine: bool: get = _get_mine
	var left := NAN              ## s of the step
	var story := 0.0             ## s that its story still shows: he began to take part, or it went on
	var over := 0.0              ## s that its end still shows; > 0 = ended
	var ok := false
	var end_text := ""
	var reward := ""

	func _get_step() -> Dictionary:
		return data.get("step", {})

	func _get_mine() -> bool:
		return data.get("mine", false)

	## The thing that lies in the world for this step: "", bring, find.
	func thing() -> String:
		var kind: String = step.get("type", "")
		if over > 0.0 or kind == "bring" and int(step.get("carrier", -1)) != 0:
			return ""
		return kind if kind in ["bring", "find"] else ""

signal came(quest: Quest)                      ## a new one
signal went_on(quest: Quest)                   ## its next step
signal told(quest: Quest)                      ## its story goes on
signal changed(quest: Quest)
signal ended(quest: Quest)
signal gone(quest: Quest)
signal ticked(quest: Quest)                    ## a second of its step is over

var list: Dictionary[int, Quest] = {}
var crates: Dictionary[int, Vector3] = {}
var car_at := func(_c: int) -> Vector3: return Vector3.INF      ## the place of a car, INF = there is none
var first := 0                   ## the first call for help of a new player (first_steps.gd): it always has a card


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
	var truth: bool = not fresh and q.data.get("text") != data.get("text")
	if truth or data.get("mine", false) and not q.mine:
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


# ---------------------------------------------------------------- what the screen shows

## All missions, first who has the first right to the screen of a player at `feet`: the nearest own one, the nearest other one, then
## the rest by distance. The first CARDS have a card, and `first` is one of them.
func shown(feet: Vector3) -> Array[Quest]:
	var far: Dictionary[int, float] = {}
	var out: Array[Quest] = []
	for id in list:
		var q := list[id]
		far[id] = -1.0 if q.mine and q.over > 0.0 else away(q, feet)      # he reads how his own mission ended
		out.append(q)
	out.sort_custom(func(a: Quest, b: Quest) -> bool: return far[a.id] < far[b.id] if far[a.id] != far[b.id] else a.id < b.id)
	for mine: bool in [false, true]:
		var i := out.find_custom(func(q: Quest) -> bool: return q.mine == mine)
		if i > 0:
			out.push_front(out.pop_at(i))
	var call := out.find_custom(func(q: Quest) -> bool: return q.id == first)
	if call >= CARDS:
		out.insert(CARDS - 1, out.pop_at(call))
	return out


## The car to which a step sends a player at `feet`, INF = none or he is at it.
func _car(q: Quest, feet: Vector3) -> Vector3:
	if q.step.get("car") == null:
		return Vector3.INF
	var car: Vector3 = car_at.call(int(q.step.car))
	return car if car.is_finite() and (not q.step.get("p") or car.distance_to(feet) > AT_CAR) else Vector3.INF


## How far the goal of a mission is from `feet` (m), INF = it has no place.
func away(q: Quest, feet: Vector3) -> float:
	var car := _car(q, feet)
	var at := car if car.is_finite() else point(q.step.get("p"))
	return at.distance_to(feet) if at.is_finite() else INF


## Where the mark of a mission stands for a player at `feet`, INF = none.
func mark(q: Quest, feet: Vector3) -> Vector3:
	if q.over > 0.0:
		return Vector3.INF
	var car := _car(q, feet)
	return car + Vector3(0, 1.8, 0) if car.is_finite() else point(q.step.get("p")) + Vector3(0, 1.4, 0)


## The points for the maps: {kind, x, z, name}; "sos" = people wait there.
func calls() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in list:
		var q := list[id]
		if q.over == 0.0 and q.step.get("p"):
			out.append({"kind": "sos" if q.step.get("folk") else "goal", "x": q.step.p[0], "z": q.step.p[2], "name": str(q.data.title)})
	return out


# ---------------------------------------------------------------- the use key

static func _near(p: Vector3, feet: Vector3, r: float) -> bool:
	return p.is_finite() and Vector2(p.x - feet.x, p.z - feet.z).length() < r and absf(p.y - feet.y) < 1.8


## Quest `id` is at the step that takes its people along.
func leads(id: int) -> bool:
	return list.has(id) and list[id].step.get("type") in ["lead", "board"]


## The wounded of quest `id` need the bag, not only a bandage.
func needs_bag(id: int) -> bool:
	return list.has(id) and list[id].data.get("kind") == "medicine"


## What the use key does for a mission or a crate at `feet`: {key, text (key of a text), hold (s), event (for the server)} or {}.
## `me` = the own number.
func usable(feet: Vector3, me: int) -> Dictionary:
	for id in list:
		var q := list[id]
		if q.over > 0.0:
			continue
		var s := q.step
		var at := point(s.get("p"))
		var out := {"key": "q%d" % id, "hold": 0.0, "event": {"t": "use", "q": id}}
		match s.get("type", ""):
			"find":
				if _near(point(s.get("thing")), feet, USE):
					return out.merged({"text": "quest.find", "hold": s.get("hold", 1.0)}, true)
			"knock":             # the switch of a radio point
				if _near(at, feet, USE):
					return out.merged({"key": "q%dk" % id, "text": "quest.use", "hold": s.get("hold", 3.0)}, true)
			"bring":
				var carrier := int(s.get("carrier")) if s.get("carrier") != null else -1
				if carrier == 0 and _near(at, feet, USE):
					return out.merged({"key": "q%dt" % id, "text": "quest.take"}, true)
				if carrier == me and _near(at, feet, GIVE):
					return out.merged({"key": "q%dg" % id, "text": "quest.give"}, true)
	for id in crates:
		if _near(crates[id], feet, USE):
			return {"key": "c%d" % id, "text": "crate.open", "hold": 0.0, "event": {"t": "crateuse", "id": id}}
	return {}
