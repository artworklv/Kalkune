class_name Turret
extends RefCounted
## What this page knows of one turret of the server (`welcome.turrets`, `turret`, `turs`; README of kalkune-16-server, "The turrets").

const WORKS: Array[StringName] = [&"scan", &"hot"]      ## states with a gun that can fire now or soon

var id: int
var k: int                        ## 0 broom, 1 mg, 2 marksman
var kind: Dictionary              ## its row of `welcome.turretkinds`
var own := ""                     ## the name of the owner, "" = a squad
var me := false                   ## … it is this player
var title := ""                   ## the name that the owner gave
var place: Vector3                ## of the server
var ground := NAN                 ## the height on the ground of this page, NAN = not loaded
var yaw := 0.0                    ## the middle of its arc
var hp := 0.0
var n := 0
var box := 0
var heat := 0.0
var mode := "zombies"
var st := &"scan"
var kills := 0
var aim := 0.0                    ## where the head looked when the row came
var target := 0                   ## the zombie, 0 = it looks round
var aims: Dictionary[int, float] = {}      ## players that it warned (#143) -> s of the clock of `TurretWarn` when it may fire
var keeper := 0                   ## the player whose page sees for it
var hands: Dictionary[int, bool] = {}      ## who works at it
var body: TurretBody
var hurt_at := -INF               ## s of the page: the last blow


## True = it is another place, direction or state.
func take(e: Dictionary, kinds: Array) -> bool:
	var was := [place, yaw, st]
	id = int(e.id)
	k = clampi(int(e.k), 0, kinds.size() - 1)
	kind = kinds[k]
	own = str(e.get("own", ""))
	me = e.get("me", false)
	title = str(e.get("name", "")) if e.get("name") != null else ""
	place = Vector3(e.p[0], e.p[1], e.p[2])
	yaw = float(e.yaw)
	aim = float(e.get("aim", yaw))
	mode = str(e.get("mode", "zombies"))
	numbers([id, e.hp, e.n, e.get("box", 0), e.get("heat", 0), e.get("kills", 0), e.st])
	return was != [place, yaw, st]


## A row of `turs`: [id, health, rounds, boxes, heat, kills, state]. True = another state.
func numbers(row: Array) -> bool:
	var was := st
	hp = float(row[1])
	n = int(row[2])
	box = int(row[3])
	heat = float(row[4])
	kills = int(row[5])
	st = StringName(str(row[6]))
	if st != &"scan":
		target = 0
	return st != was


func at() -> Vector3:
	return Vector3(place.x, ground if not is_nan(ground) else place.y, place.z)


func wreck() -> bool:
	return st == &"wreck"


## It looks for zombies: awake, with rounds, not hot.
func watches() -> bool:
	return st == &"scan" and n > 0 and mode in ["zombies", "both"]


## 0..1
func rounds() -> float:
	return float(n) / float(kind.box)


func health() -> float:
	return hp / float(kind.health)


## The name for the screen: that of the owner, else its kind and its number.
func called() -> String:
	return title if title else "%s %d" % [kind_name(k), id % 1000 + 1]


## "Turret of Anna" for a stranger.
func whose() -> String:
	return I18n.text("turret.of", {"name": own}) if own else kind_name(k)


static func kind_name(i: int) -> String:
	return I18n.text("turret." + ["broom", "mg", "marksman"][clampi(i, 0, 2)])


## Ls for what is missing now: {fill, spare, fix, wreck}. `cost` = `welcome.prices.turrets`; the price of a round can have a fraction.
func bill(cost: Dictionary) -> Dictionary:
	var row: Dictionary = cost.kinds[k]
	return {"fill": ceili((int(kind.box) - n) * float(row.round)), "spare": ceili(int(kind.box) * float(row.round)),
		"fix": ceili((float(kind.health) - hp) * float(cost.repair)), "wreck": ceili(float(row.price) * float(cost.wreck))}
