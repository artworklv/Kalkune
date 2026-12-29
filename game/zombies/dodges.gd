class_name ZombieDodges
extends RefCounted
## Zombies dodge the fire of a player (#191). The server decides who and when. This file has the three parts of a page:
## - the page of the shooter tells on whom he holds the sights (`zaim`), and keeps the pose that he shot at: a dodge that begins while
##   his bullet flies takes no hit from him (`seen`, `kept`);
## - the page that moves the zombie looks for room and moves it along the way of the clip (`offered`, `step`);
## - all pages show the clip by the clock of the server (`show`).

const CLIPS: Array[String] = ["DodgeLeft", "DodgeRight", "DodgeDuck", "DodgeLow", "DodgeFail"]
const LEFT := 0
const RIGHT := 1
const LOW := 3
const FAIL := 4
const FPS := 30.0
const TELL := 0.3                 ## s: the body leaves the line after it
const FADE_IN := 0.10
const FADE_OUT := 0.17
const ENTRY := 2.2                ## m/s: so fast a runner comes into a clip
const LEAD := 0.15                ## s from the answer to the start, as on the server
const WAITS := 0.8                ## s: the server took another one
const AIM_EACH := 0.1
const AIMED := 0.8                ## the sights are at the eye
const STEP_H := 0.18              ## m: more is a curb, a hole, a stair
const WADE := 0.2
const ASIDE := 0.5                ## m to the middle of another zombie at the end of a way
const BLOCKED := 0.3              ## m behind its way: something stands there
const RECOVER_AT := 0.62          ## s of the stumble: where one goes on whom a wall stopped
const GIVES_WAY := 2.0            ## m
const LINE := 1.7                 ## m from the line of a shot: a body there is kept
const LANDS: Array[float] = [0.5, 0.5, 0.0, 0.57, 0.47]      ## s: the first foot (or the knee) comes down

class Dodge:
	extends RefCounted
	var n := 0
	var clip := 0
	var at := INF                 ## the time of the server when it starts, INF = no answer yet
	var from := Vector3.ZERO
	var yaw := 0.0
	var since := 0.0              ## s of the wait for the answer
	var length := 1.0
	var off := Vector3.ZERO       ## how far the body was from `from` at the start
	var begun := false
	var said := 0                 ## which of its sounds played

	func waits() -> bool:
		return at == INF

static var rules: Dictionary = _read("res://zombies/dodge.json")
static var ways: Dictionary = _read("res://zombies/dodge_clips.json")

var _world: World
var _net: Node
var _effects: ZombieEffects
var _all: Dictionary[int, Zombie]
var _aim_in := 0.0
var _aims := 0                    ## the zombie that the server knows
var _missed := 0


static func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _init(world: World, effects: ZombieEffects, all: Dictionary[int, Zombie]) -> void:
	_world = world
	_net = world.module(&"net")
	_effects = effects
	_all = all


func clear() -> void:
	_aims = 0


## The dodges that run, for the checks in a browser.
func now() -> Array:
	return _all.values().filter(func(z: Zombie) -> bool: return z.dodge != null and not z.dodge.waits()).map(func(z: Zombie) -> Dictionary: return {"z": z.id, "n": z.dodge.n, "c": z.dodge.clip, "at": z.dodge.at, "p": ZombieBrain.rounded(z.dodge.from)})


## The kind `k` can dodge.
static func rule(k: int) -> Dictionary:
	for r: Dictionary in rules.kinds:
		if int(r.k) == k:
			return r
	return {}


## The way of the root after `t` s, in the world: `yaw` = where the body looks.
static func way(clip: int, t: float, yaw: float) -> Vector3:
	var list: Array = ways[CLIPS[clip]].way
	var f := clampf(t * FPS, 0.0, list.size() - 1.0)
	var a: Array = list[int(f)]
	var b: Array = list[mini(int(f) + 1, list.size() - 1)]
	var part := f - int(f)
	return Vector3(-lerpf(a[0], b[0], part), 0, -lerpf(a[1], b[1], part)).rotated(Vector3.UP, yaw) / 100.0


func _is_mine(z: Zombie) -> bool:
	return _net == null or z.own == _net.my_id


## The clock by which the zombie `z` shows: that of the server for the page that moves it, else the past of the picture.
func _now(z: Zombie) -> float:
	return INF if _net == null else _net.server_time() if _is_mine(z) else _net.time


# ---------------------------------------------------------------- the page of the shooter

## On whom the own player holds the sights: 10 times in a second to the server.
func look(delta: float) -> void:
	_aim_in -= delta
	if _aim_in > 0.0 or _net == null or not _net.connected:
		return
	_aim_in = maxf(_aim_in + AIM_EACH, 0.0)
	var hit := _aimed_at()
	if hit:
		_missed = 0
		_aims = hit.id
		_net.send({"t": "zaim", "z": hit.id, "h": hit.part == "head", "on": true})
	elif _aims:
		_missed += 1
		if _missed > 1:
			_net.send({"t": "zaim", "z": _aims, "on": false})
			_aims = 0


func _aimed_at() -> Dictionary:
	var weapons: Node = _world.module(&"weapons")
	if weapons == null or _all.is_empty() or not weapons.alive or weapons.aimed < AIMED or not Arsenal.is_bullet(weapons.current) or not weapons.seat().is_empty():
		return {}
	var from: Vector3 = weapons.view.origin
	var to: Vector3 = from + weapons.aim_way(weapons.current, true) * float(rules.far.to)
	var hit: Dictionary = _world.module(&"zombies").hit(from, to)
	if hit.is_empty() or not hit.part in ["head", "chest", "pelvis"] or rule(_all[hit.id].k).is_empty() or _world.ray(from, hit.position, Site.LAYER_WORLD | Site.LAYER_DOORS):
		return {}
	return hit


## The bodies near the line of an own shot, as the shooter sees them now: [{z, body, to, mix, lost}].
func seen(from: Vector3, along: Vector3) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _all:
		var z := _all[id]
		if z.body == null or rule(z.k).is_empty():
			continue
		var middle := z.body.position + Vector3(0, 0.9, 0)
		var far := (middle - from).dot(along)
		if far > 0.0 and far < float(rules.far.to) + 5.0 and from.distance_squared_to(middle) - far * far < LINE * LINE:
			out.append({"z": id, "body": z.body, "to": z.body.transform(), "mix": z.body.mix(), "lost": z.body.lost})
	return out


## The nearest part that the bullet meets between `from` and `to` in the poses `list` of `seen`, of those who dodge since: as
## `ZombieBody.raycast`, with `id`, and `mark` = this place on the body as it is now.
func kept(list: Array[Dictionary], from: Vector3, to: Vector3) -> Dictionary:
	var best := {}
	var along := from.direction_to(to)
	var far := from.distance_to(to)
	for s in list:
		var z: Zombie = _all.get(s.z)
		if z == null or z.dodge == null or z.body != s.body:
			continue
		var hit := z.body.raycast(from, along, best.get("dist", far), s)
		if hit:
			best = hit
			best.id = z.id
			best.mark = z.body.transform() * (s.to.affine_inverse() * hit.position)
	return best


# ---------------------------------------------------------------- the page that moves the zombie

## The server offers a dodge: the first clip with room for it. No answer in time = no dodge.
func offered(z: Zombie, ev: Dictionary, brain: ZombieBrain) -> void:
	if not _is_mine(z) or z.dodge:
		return
	var free := z.landed and z.fall == 0.0 and z.attack.is_empty() and z.hop.is_empty() and z.mode in [ZombieKinds.Mode.WALK, ZombieKinds.Mode.RUN] and not z.crawls()
	var yaw := z.yaw
	var by := _place_of(int(ev.by))
	if by != Vector3.INF:
		var turn := wrapf(atan2(-(by.x - z.position.x), -(by.z - z.position.z)) - z.yaw, -PI, PI)
		yaw = wrapf(z.yaw + clampf(turn, -0.6, 0.6), -PI, PI)
	# it brakes on the way to the start
	var speed := Vector2(z.velocity.x, z.velocity.z).length()
	var wait: float = LEAD + maxf(_net.ping, 0.0) / 1000.0
	var start := z.position + Vector3(z.velocity.x, 0, z.velocity.z).normalized() * (speed + minf(speed, ENTRY)) / 2.0 * wait
	var list: Array = ev.c.map(func(c: float) -> int: return int(c))
	if ev.free and list[0] in [LEFT, RIGHT]:
		var room := [_room(brain, z, yaw, 1.0), _room(brain, z, yaw, -1.0)]
		if absf(room[0] - room[1]) > 0.3:
			list[0] = LEFT if room[0] > room[1] else RIGHT
			list[1] = RIGHT if list[0] == LEFT else LEFT
	var picked := -1
	if free:
		for c: int in list:
			if z.body == null or z.body.has(CLIPS[c]):
				if _has_room(brain, z, c, start, yaw):
					picked = c
					break
	var answer := {"t": "zready", "z": z.id, "n": int(ev.n), "p": ZombieBrain.rounded(start), "yaw": snappedf(yaw, 0.001)}
	if picked >= 0:
		answer.c = picked
		z.dodge = Dodge.new()
		z.dodge.n = int(ev.n)
		z.dodge.clip = picked
		z.dodge.from = start
		z.dodge.yaw = yaw
	_net.send(answer)


func _place_of(id: int) -> Vector3:
	if id == _net.my_id:
		return _world.player.position
	var players := _world.module(&"players")
	var p: Node3D = players.get_player(id) if players else null
	return p.position if p else Vector3.INF


## m to the first wall on one side (1 = left).
func _room(brain: ZombieBrain, z: Zombie, yaw: float, side: float) -> float:
	return brain.reach(z.position + Vector3(0, 0.9, 0), Vector3(-side, 0, 0).rotated(Vector3.UP, yaw), 3.0)


## Nothing stands on the way of the clip, and the ground goes on.
func _has_room(brain: ZombieBrain, z: Zombie, clip: int, start: Vector3, yaw: float) -> bool:
	var length: float = ways[CLIPS[clip]].s
	var last := z.position
	var floor_was := brain.floor_at(z.position)
	for i in 5:
		var at := start + way(clip, length * i / 4.0, yaw)
		var along := at - last
		if along.length() > 0.01 and brain.reach(last + Vector3(0, 0.9, 0), along.normalized(), along.length() + 0.3) < along.length() + 0.3:
			return false
		var f := brain.floor_at(at)
		if is_nan(f) or absf(f - floor_was) > STEP_H or not brain.free_at(z, at) or _effects.water_over(at) > WADE:
			return false
		floor_was = f
		last = at
	for id in _all:
		var o := _all[id]
		if o != z and absf(o.position.y - last.y) < 1.5 and Vector2(o.position.x - last.x, o.position.z - last.z).length() < ASIDE:
			return false
	return Vector2(_world.player.position.x - last.x, _world.player.position.z - last.z).length() > 0.9


## One step of a zombie that dodges, or waits for its start: true = nothing else moves it.
func step(z: Zombie, h: float, brain: ZombieBrain) -> bool:
	var d := z.dodge
	var now := _now(z)
	if d.waits():
		d.since += h
		if d.since > WAITS:
			z.dodge = null
			return false
	var t := -1.0 if d.waits() else now - d.at
	if t >= d.length:
		end(z)
		return false
	if t < 0.0:
		# shorter and shorter steps to the start
		var to := d.from - z.position
		to.y = 0.0
		var left := maxf(-t, h) if not d.waits() else maxf(LEAD + maxf(_net.ping, 0.0) / 1000.0 - d.since, 0.12)
		z.velocity = z.velocity.lerp((to / left).limit_length(float(z.kind.speed) * 1.1), 1.0 - exp(-14.0 * h))
		brain._turn(z, d.yaw, h, 5.0)
		brain._move(z, h)
		return true
	if not d.begun:
		d.begun = true
		d.off = z.position - d.from
		d.off.y = 0.0
	z.yaw = lerp_angle(z.yaw, d.yaw, 1.0 - exp(-25.0 * h))
	var goal := d.from + way(d.clip, t + h, d.yaw) + d.off * (1.0 - smoothstep(0.0, 0.35, t))
	var go := (goal - z.position) / h
	go.y = 0.0
	z.velocity = go.limit_length(9.0)
	brain._move(z, h)
	if t > TELL and Vector2(goal.x - z.position.x, goal.z - z.position.z).length() > BLOCKED:
		_net.send({"t": "zhalt", "z": z.id, "n": d.n})
		_stumble(z)
	return true


## The clip is over: it runs on as fast as the last step of the clip.
func end(z: Zombie) -> void:
	var d := z.dodge
	z.dodge = null
	z.cooldown = maxf(z.cooldown, float(rules.lock_s))
	z.special = maxf(z.special, float(rules.lock_s))
	z.stuck.t = 0.0
	if _is_mine(z) and d.begun:
		z.velocity = (way(d.clip, d.length, d.yaw) - way(d.clip, d.length - 0.1, d.yaw)) / 0.1


# ---------------------------------------------------------------- all pages

## Dodge `ev` starts (`zdodge`, or `dg` of a zombie that this page did not know).
func start(z: Zombie, ev: Dictionary) -> void:
	var d := z.dodge if z.dodge and z.dodge.n == int(ev.n) else Dodge.new()
	d.n = int(ev.n)
	d.clip = clampi(int(ev.c), 0, CLIPS.size() - 1)
	d.at = ev.at
	d.from = Vector3(ev.p[0], ev.p[1], ev.p[2])
	d.yaw = ev.yaw
	d.length = ways[CLIPS[d.clip]].s
	z.dodge = d
	_give_way(z)


## `zstop`: a hit, a wall, or another page moves it now.
func stop(z: Zombie, ev: Dictionary) -> void:
	if z.dodge == null or z.dodge.n != int(ev.n):
		return
	if ev.why == "wall":
		_stumble(z)
	else:
		end(z)
		_leave(z)


## A wall stopped it: it goes on in the middle of the stumble.
func _stumble(z: Zombie) -> void:
	end(z)
	z.velocity = Vector3.ZERO
	if z.body and z.body.has(CLIPS[FAIL]):
		z.body.play(CLIPS[FAIL], 1.0, 0.12)
		z.body.shot.time = RECOVER_AT
		_effects.sound("body_fall", z.draw, 0.4)


func _leave(z: Zombie) -> void:
	if z.body and z.body.shot and z.body.shot.clip in CLIPS:
		z.body.stop(FADE_OUT)


## The two nearest ones go slower for a moment.
func _give_way(z: Zombie) -> void:
	var near: Array[Zombie] = []
	for id in _all:
		var o := _all[id]
		if o != z and _is_mine(o) and o.position.distance_squared_to(z.position) < GIVES_WAY * GIVES_WAY:
			near.append(o)
	near.sort_custom(func(a: Zombie, b: Zombie) -> bool: return a.position.distance_squared_to(z.position) < b.position.distance_squared_to(z.position))
	for i in mini(near.size(), 2):
		near[i].slow_for = 0.25 + 0.1 * i


## The clip of this frame. False = it does not dodge.
func show(z: Zombie) -> bool:
	var d := z.dodge
	if d == null or z.body == null:
		return false
	var t := _now(z) - d.at
	if t < 0.0 or is_nan(t):
		return false
	if t >= d.length - FADE_OUT:
		_leave(z)
		if t >= d.length and not _is_mine(z):
			end(z)
		return true
	z.body.pose(CLIPS[d.clip], t, FADE_IN)
	_hear(z, d, t)
	return true


## A short breath in the tell, the shoe that scrapes, the foot that lands.
func _hear(z: Zombie, d: Dodge, t: float) -> void:
	if d.said == 0 and t >= 0.1:
		d.said = 1
		if t < 0.25:
			_effects.sound("z_lurk", z.body.joint("head"), 1.0, 0.0, 1.35)
	if d.said == 1 and t >= TELL:
		d.said = 2
		if t < TELL + 0.15 and d.clip != 2:
			_effects.sound("step_grass", z.draw, 1.0, 0.0, 0.75)
	if d.said == 2 and t >= LANDS[d.clip] and LANDS[d.clip] > 0.0:
		d.said = 3
		if t > LANDS[d.clip] + 0.15:
			return
		var heavy := d.clip == FAIL
		_effects.sound("z_step", z.draw)
		if heavy:
			_effects.sound("body_fall", z.draw, 0.5)
		_dust(z.draw + way(d.clip, d.length, d.yaw).normalized() * 0.15, 5 if heavy else 3)


func _dust(at: Vector3, n: int) -> void:
	if at.distance_squared_to(_effects.ears()) > 900.0 or _effects.water_over(at) > 0.0:
		return
	_effects.particles({"n": n, "p": at + Vector3(0, 0.05, 0), "jitter": 0.12, "dir": Vector3.UP, "cone": 1.1, "speed": [0.5, 1.4], "tile": ZombieEffects.Tile.DUST, "color": 0x6d5f4c, "alpha": 0.4, "size": [0.08, 0.45], "life": 0.7, "drag": 3.0})
