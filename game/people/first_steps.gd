class_name FirstSteps
extends Node
## All that teaches the player, one thing at a time: the first evening of who never played (`Evening`, #262), then three short lines in a fight
## and the cards of the guide (`Guide`, #225). The browser keeps what this player saw and what he did himself: a thing that he did never comes
## again, a card comes at most two times. The server tells who is new (`welcome.beginner`); with an old one the kills and the purse of the first
## moment tell it. Who is not new gets only the cards of things that he never did here. It looks 4 times in a second.

const STORE := "k16.hints"       ## {id: true}
const LOOK := 0.25               ## s between two looks
const SHOW := 5.0                ## s of a line
const READ := 2.0                ## s: he read it, and it does not come again
const PAUSE := 2.0               ## s between two lines
const FAR := 60.0                ## m: the first zombies dig out up to here; in the rain nobody sees them there without a mark
const NEAR := 40.0               ## m: "Shoot them", and no other advice while one is this near
const FIGHT := 150.0             ## m: the second group is here
const STILL := 6.0               ## s without a shot
const HITS := 10                 ## without a head
const EMPTY := 3.0               ## s
const PRICE := 800               ## the cheapest gun of the dealers
const KILLS := 5                 ## of a profile, as the server counts who is new
const START := 1000              ## Ls of a new purse
const OFF := 1500                ## ms: a raid that ends so much before its time was called off
const CARD_S := 9.0              ## s of a card
const CARD_GAP := 25.0           ## s between two cards, also after the start
const BEGIN := 8.0               ## s of the game without a card
const TIMES := 2                 ## a card comes so often …
const AGAIN := 180.0             ## … so many s apart
const FRESH := 8.0               ## s of a fight without a card, but for those that save the life
const GOES: Array[String] = ["port", "c4", "squad"]      ## only while they are useful
const CHECK := 0.7               ## s of the hook between two steps of the first evening
const SEEN := "seen"             ## in `known`: {card: how often}
const DEALER := 60.0             ## s: his mark
const AT_DEALER := 8.0           ## m

## The lines of a fight, first who has the first right to the screen: what stands before the text `hint.<id>`.
const LINES: Dictionary[String, Variant] = {"shoot": &"click", "reload": {"key": &"reload"}, "head": &"aim"}

var known: Dictionary = Prefs.table(STORE)      ## `old` = he is not new
var line := ""                   ## the line or the card that shows
var watch: GuideWatch
var evening: Evening

var _world: World
var _quests: Quests
var _shops: Shops
var _judged := false             ## his first purse came: it tells if he is new
var _beginner: Variant = null    ## … or the server told it, null = an old one
var _name := ""                  ## of the player: each one has his own first evening
var _since := 0.0                ## the last look
var _left := 0.0                 ## of the line
var _counted := false            ## … he saw this card
var _pause := 0.0                ## after it
var _still := 0.0
var _hits := 0
var _empty := 0.0
var _useful: Dictionary[String, float] = {}      ## card -> s that it is useful without a break
var _next: Dictionary[String, float] = {}        ## card -> s of `_clock`: not before
var _clock := 0.0
var _quiet := BEGIN              ## s until the next card
var _fight := 0.0                ## s that zombies are near
var _raids: Dictionary[int, int] = {}      ## the announced raids: when they come (ms)
var _raided := false             ## a raid came …
var _met := false                ## … its zombies are here …
var _dealer := 0.0               ## s that his mark still shows
var _nearest: Zombie
var _target: Zombie              ## the nearest one without a wall before it


func setup(world: World, quests: Quests, shops: Shops) -> void:
	_world = world
	_quests = quests
	_shops = shops
	watch = GuideWatch.new(world)
	evening = Evening.new(world, quests, shops)
	quests.came.connect(_on_came)
	quests.ended.connect(_on_ended)
	quests.gone.connect(_on_gone)


## His first call for help always has a card, also with two nearer missions.
func _on_came(q: Quests.Quest) -> void:
	if q.data.get("kind") != "rescue":
		return
	if is_nan(watch.called):
		watch.called = 0.0
	if not known.has("call") and not known.has("old") and _quests.first == 0:
		_quests.first = q.id


func _on_ended(q: Quests.Quest) -> void:
	if q.id == _quests.first:
		did("call")


func _on_gone(q: Quests.Quest) -> void:
	if q.id == _quests.first:
		_quests.first = 0


## He did it himself: its line goes at once.
func did(id: String) -> void:
	if line == id:
		_hide(true)
	_store(id)


## It does not come any more.
func _store(id: String) -> void:
	if not known.has(id):
		known[id] = true
		Prefs.put(STORE, JSON.stringify(known))


## How often card `id` came.
func seen(id: String) -> int:
	return int(known.get(SEEN, {}).get(id, 0))


func _count(id: String) -> void:
	var all: Dictionary = known.get_or_add(SEEN, {})
	all[id] = seen(id) + 1
	Prefs.put(STORE, JSON.stringify(known))
	_next[id] = _clock + AGAIN


func _hide(learned := false) -> void:
	var was := line
	line = ""
	_pause = 0.0 if evening.on else PAUSE
	var hud := _world.module(&"hud")
	if hud == null:
		return
	if not LINES.has(was):
		_quiet = 0.0 if learned and Guide.row(was).get("life", false) else CARD_GAP
		hud.guide("", learned)
	else:
		hud.tip([])


func take(ev: Dictionary) -> void:
	var own := _world.module(&"net")
	var done := watch.of_event(ev, own.my_id if own else 0)
	if done:
		did(done)
	if own:
		var ended := evening.take(ev, own.my_id)
		if ended:
			_succeed(ended)
	match ev.t:
		"welcome":
			_beginner = ev.get("beginner")
			_judged = false
			for r: Dictionary in ev.get("raids", []):
				_on_raid(r)
		"raid":
			_on_raid(ev)
		"zhurt", "zdie":
			var net := _world.module(&"net")
			if net and int(ev.by) == net.my_id:
				if int(ev.part) == ZombieKinds.HEAD:
					did("head")
				elif ev.t == "zhurt":
					_hits += 1
		"purse":
			watch.money = int(ev.money)
			var bought := false
			for w in Guns.list.size():
				bought = bought or Guns.list[w].has("price") and int(ev.own) >> w & 1
			if not _judged:
				_judge(_beginner if _beginner is bool else not bought and watch.money == START and _kills() < KILLS)
			if bought:
				did("buy")


## His first purse of this link: is there a first evening for this name?
func _judge(fresh: bool) -> void:
	_judged = true
	if line:
		_hide()
	if known.is_empty() and not fresh:
		did("old")
		_quests.first = 0
	var net := _world.module(&"net")
	_name = str(net.get("player_name")) if net and net.get("player_name") else ""
	var all: Dictionary = known.get(Evening.RECORD, {})
	if all.has(_name):
		evening.open(all[_name])
	elif fresh and not known.has("old") and not known.has("goal"):      # `goal` = he had the lesson before this one
		_begin_evening()
	else:
		evening.on = false


func _begin_evening() -> void:
	var all: Dictionary = known.get_or_add(Evening.RECORD, {})
	all[_name] = {}
	evening.open(all[_name])
	_quiet = 0.0
	_pause = 0.0
	_since = LOOK                  # the first words come with the first look


## From the page Guide. The first evening goes away for this name, or begins again: nothing of the server changes.
func skip_evening() -> void:
	evening.close("skip")
	_keep()
	if line:
		_hide()


func repeat_evening() -> void:
	if not Options.opts.hints:
		Options.opts.hints = true
		Options.store_opts()
	if line:
		_hide()
	_begin_evening()
	_keep()


## A player of the game has a first evening, a spectator and a page without a server have none.
func can_repeat() -> bool:
	return _judged


func _keep() -> void:
	Prefs.put(STORE, JSON.stringify(known))


## Step `id` of the first evening is done: a hook, a click, and the next one without a pause. The last one gives him the goal of the war.
func _succeed(id: String) -> void:
	var last := id == Evening.STEPS[-1]
	if last:
		evening.close("done")
	_keep()
	if not Options.opts.hints:
		return
	if line and not Guide.CARDS.has(line):
		_hide(true)
	_pause = CHECK
	var audio := _world.module(&"audio")
	if audio:
		audio.play("light_click", null, 0.35)
	var hud := _world.module(&"hud")
	if last:
		_quiet = CARD_GAP
		if hud:
			hud.title(I18n.text("hint.goal"), "", I18n.text("hint.goalSub"))


## Of his profile, 0 = a guest.
func _kills() -> int:
	var net := _world.module(&"net")
	return int(net.profile.stats.get("kills", 0)) if net and net.get("signed") else 0


## `left` = 0: its zombies come now, or it was called off before its time.
func _on_raid(ev: Dictionary) -> void:
	var id := int(ev.id)
	var now := Time.get_ticks_msec()
	if float(ev.left) > 0.0:
		_raids[id] = now + int(float(ev.left) * 1000.0)
		return
	if _raids.get(id, now) - now < OFF and Quests.point(ev.p).distance_to(_world.player.position) < 2.0 * FIGHT:
		_raided = true
		_met = false
	_raids.erase(id)


## The link is gone, or he died: nothing of this moment counts any more.
func rest() -> void:
	if line:
		_hide()
	evening.rest()
	_still = 0.0
	_empty = 0.0
	_useful.clear()
	watch.rest()
	_nearest = null
	_target = null


## Another link: what he lived through (the second group, his hits, the first call) stays.
func clear() -> void:
	rest()
	_raids.clear()
	_dealer = 0.0


## Each frame while he lives and the game shows. A hidden page has no frames, and the engine makes `delta` short after it.
func step(delta: float) -> void:
	_clock += delta
	_quiet -= delta
	_left -= delta
	_pause -= delta
	_dealer -= delta
	if line and LINES.has(line) and _left <= SHOW - READ:
		_store(line)
	if line and not LINES.has(line) and not _counted and _left <= CARD_S - READ:
		_counted = true
		_count(line)
	if line and _left <= 0.0:
		if Guide.CARDS.get(line, {}).get("told", false):      # a rule: he read all of it
			_store(line)
		_hide()
	_since += delta
	if _since >= LOOK:
		_look(_since)
		_since = 0.0


func _look(dt: float) -> void:
	if not _judged:
		return
	_watch(dt)
	if not Options.opts.hints:
		if line:
			_hide()
		return
	Guide.load_pictures()
	var is_new := not known.has("old")
	var far := _far()
	if evening.on:
		_teach(dt, far)
		return
	if line and not LINES.has(line) and _breaks(line, far):
		_hide()
		_pause = 0.0
	if _is_away():
		return
	if line in ["build", "turret"] and watch.builds():
		_left = maxf(_left, READ)      # its words are of use until the thing stands
	var card := _card(dt, far)
	if card and Guide.CARDS[card].get("life", false) and card != line:      # at once
		if line:
			_hide()
		_show(card)
	if line or _pause > 0.0:
		return
	for id in LINES:
		if is_new and not known.has(id) and _needs(id):
			line = id
			_left = SHOW
			var hud := _world.module(&"hud")
			if hud:
				var text := I18n.text("hint." + id)
				hud.tip([LINES[id], text], text)
			return
	if card and _quiet <= 0.0:
		_show(card)


## One look at the first evening. A door that the dead break and a zombie that pulls him out of a car come before it.
func _teach(dt: float, far: float) -> void:
	var ended := evening.look(dt, far, watch.moved)
	if ended:
		_succeed(ended)
	if Guide.CARDS.has(line) and _breaks(line, far):
		_hide()
	var card := _card(dt, far)
	if card and card != line:
		if line:
			_hide()
		_show(card)
	if Guide.CARDS.has(line) or _pause > 0.0 or not evening.on:
		return
	var hud := _world.module(&"hud")
	if hud == null:
		return
	if evening.step != line:
		if line:
			_hide()
		if evening.step and hud.guide(evening.step):
			line = evening.step
			_left = INF
	if line:
		hud.guide_note(evening.number, evening.note(), evening.stuck >= Evening.STILL)


## A map, the inventory or the menu of a turret lies over the game: nobody reads a card there.
func _is_away() -> bool:
	var map := _world.module(&"map")
	var weapons := _world.module(&"weapons")
	var turrets := _world.module(&"turrets")
	return map != null and map.open or weapons != null and weapons.get("page_open") == true or turrets != null and turrets.page.visible


# ---------------------------------------------------------------- the keys

## All keys do their work too: the event goes on to the game.
func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo() or not (event is InputEventKey or event is InputEventMouseButton):
		return
	var hud := _world.module(&"hud") if _world else null
	if hud == null or not _judged or not _world.player.active:
		return
	if line and not LINES.has(line) and event.is_action_pressed(&"hints_off"):
		turn_off()
		get_viewport().set_input_as_handled()
		return
	var id := watch.of_key(event)
	if id and not known.has(id):
		did(id)


## "Do not show again": the option of the settings, and a word how it comes back.
func turn_off() -> void:
	Options.opts.hints = false
	Options.store_opts()
	_hide()
	var hud := _world.module(&"hud")
	if hud:
		hud.note([&"check", I18n.text("guide.off")])


# ---------------------------------------------------------------- the cards

## Card `id` must go before its time.
func _breaks(id: String, far: float) -> bool:
	var c: Dictionary = Guide.CARDS[id]
	if c.get("calm", false) and far < NEAR:
		return true
	return (c.get("life", false) or id in GOES) and not watch.wants(id, far)


## The card with the first right to the screen that he needs now, "" = none.
func _card(dt: float, far: float) -> String:
	var zombies := _world.module(&"zombies")
	_fight = _fight + dt if far < NEAR else 0.0
	var wave: bool = zombies != null and zombies.fight().st == "wave"
	var out := ""
	for id in Guide.ORDER:
		var c: Dictionary = Guide.CARDS[id]
		if known.has(id) or c.get("basic", false) and known.has("old") or seen(id) >= TIMES or _clock < _next.get(id, 0.0) and id != line:
			continue
		var life: bool = c.get("life", false)
		if evening.on and not life:
			continue
		var fits: bool = life or (far >= NEAR and not wave if c.get("calm", false) else _fight == 0.0 or _fight > FRESH)
		# the ground and the crowd are read only when a card can come
		if not fits or not life and (line or _quiet > c.wait + LOOK) or not watch.wants(id, far):
			_useful.erase(id)
			continue
		_useful[id] = _useful.get(id, 0.0) + dt
		if out == "" and _useful[id] >= c.wait:
			out = id
	return out


func _show(id: String) -> void:
	var hud := _world.module(&"hud")
	if hud == null or not Guide.ready() or not hud.guide(id):
		return
	line = id
	_left = CARD_S
	_counted = false
	if id == "buy":
		_dealer = DEALER
	var audio := _world.module(&"audio")
	if audio:
		audio.play("cloth", null, 0.35)


## m to the nearest zombie, INF = there is none.
func _far() -> float:
	return _nearest.draw.distance_to(_world.player.position) if _nearest else INF


## What he does, and what he does not do.
func _watch(dt: float) -> void:
	var net := _world.module(&"net")
	var weapons := _world.module(&"weapons")
	var gun: Dictionary = weapons.gun_state() if weapons else {}
	if weapons and is_finite(weapons.since_shot):
		did("shoot")
	if gun.get("reload") != null and int(gun.n) > 0:      # an empty gun loads by itself
		did("reload")
	watch.goal = _goal()
	watch.step(dt)
	for id: String in Guide.CARDS:
		if not known.has(id) and watch.done(id):
			did(id)
	_nearest = _find()
	var far := _far()
	_target = _find(FAR, true) if far < FAR and (line == "shoot" or not known.has("shoot")) else null
	if far >= FAR or gun.is_empty() or net.seated:
		_still = 0.0
	elif _target:
		_still += dt
	_empty = _empty + dt if gun and int(gun.n) == 0 and gun.get("reload") == null and not gun.get("c4", false) else 0.0
	if _raided and far < FIGHT:
		_met = true
	elif _raided and _met:
		_raided = false
		watch.beaten = true


func _needs(id: String) -> bool:
	match id:
		"shoot":
			return _still >= STILL and _target != null and _target.draw.distance_to(_world.player.position) < NEAR
		"head":
			return _hits >= HITS
		"reload":
			return _empty >= EMPTY
	return false


## The nearest zombie within `reach` that he may know of: not one that hides or sleeps. `clear` = no wall is before it.
func _find(reach := INF, clear := false) -> Zombie:
	var zombies := _world.module(&"zombies")
	var best: Zombie = null
	var feet := _world.player.position
	var eye := _world.player.camera.global_position
	for z: Zombie in (zombies.all.values() if zombies else []):
		var far := z.draw.distance_to(feet)
		if far < reach and z.mode != ZombieKinds.Mode.HIDDEN and z.mode != ZombieKinds.Mode.DEAD \
				and (not clear or _world.ray(eye, z.draw + Vector3(0, 0.8 * z.height(), 0), Site.LAYER_WORLD).is_empty()):
			best = z
			reach = far
	return best


## m to the goal of the mission that has the first card, 0 = none.
func _goal() -> float:
	var feet := _world.player.position
	for q in _quests.shown(feet):
		if q.over == 0.0:
			var far := _quests.away(q, feet)
			return far if is_finite(far) else 0.0
	return 0.0


## The marks in the view for the lines, as `QuestPage.show_marks` takes them.
func marks() -> Array[Array]:
	var out: Array[Array] = []
	if not Options.opts.hints:
		return out
	if evening.on:
		return evening.marks()
	if known.has("old"):
		return out
	if _target and (line == "shoot" or _still >= STILL and not known.has("shoot")):
		out.append([_target.draw + Vector3(0, _target.height() + 0.1, 0), PeopleUi.RED, true])
	if _dealer > 0.0:
		var feet := _world.player.position
		var best := Vector3.INF
		for s in _shops.list:
			if not s.open:
				continue
			var at := s.counter if s.built else Vector3(s.at.origin.x, feet.y, s.at.origin.z)
			if at.distance_squared_to(feet) < best.distance_squared_to(feet):
				best = at
		if best.distance_to(feet) < AT_DEALER:
			_dealer = 0.0
		elif best.is_finite():
			out.append([best + Vector3(0, 1.6, 0), PeopleUi.GREEN])
	return out
