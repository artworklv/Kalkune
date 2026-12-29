class_name Shops
extends Node3D
## The arms dealers (shops.js): a tent with a counter, a rack with real guns, the dealer behind it. The places are in shops.json,
## which the server has too. The customer stands on the −z side of the tent.

const REACH := 2.6               ## m from the counter
const SHOW := 70.0               ## m: the dealer moves
const LAMP := 45.0               ## m: his lamp shines at night
const ON_SHOW := ["pkp", "rpk74m", "m249", "svd", "val", "m16", "deagle", "ak74m"]
const LOOKS := [2, 0, 4]
const NADES := ["f1", "rgd5", "rdg2"]

class Shop:
	var index: int
	var id: String
	var name: String
	var at: Transform3D          ## the middle of the tent; y after `built`
	var yaw: float
	var built := false
	var counter: Vector3
	var feet: Vector3            ## of the dealer
	var turn: float
	var dealer: Actor
	var state := Actor.State.new()
	var lamp_at: Vector3
	var lamp: Object
	var racks: Array[Node3D] = []

static var turrets: Array = []       ## [{id, price, k, max}] of this server; `turrets.gd` sets it
static var turrets_own := 0          ## in the stock and in the world

var list: Array[Shop] = []

var _world: World
var _model: Glb
var _boxes: Array = []
var _check_in := 0.0


func setup(world: World) -> void:
	_world = world
	name = "Shops"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var places: Array = (load("res://people/shops.json") as JSON).data
	for i in places.size():
		var p: Dictionary = places[i]
		var s := Shop.new()
		s.index = i
		s.id = p.id
		s.name = p.name
		s.yaw = p.yaw
		s.turn = p.yaw
		s.at = Transform3D(Basis(Vector3.UP, p.yaw), Vector3(p.x, 0, p.z))
		list.append(s)


## The models load once the game runs.
func load_models() -> void:
	_boxes = (await Files.json("models/gear_meta.json")).boxes
	_model = Glb.open(await Files.fetch("models/gear.glb", Files.FLAT))


func _ground(x: float, z: float) -> float:
	var territory := _world.module(&"territory")
	if territory and not territory.ready_at(x, z):
		return NAN
	var hit := _world.ray(Vector3(x, 250, z), Vector3(x, -150, z), Site.LAYER_WORLD)
	return hit.position.y if hit else NAN


func _index(title: String) -> int:
	for i: int in _model.nodes.size():
		if _model.nodes[i].get("name", "") == title:
			return i
	return -1


func _build(s: Shop) -> void:
	var y := _ground(s.at.origin.x, s.at.origin.z)
	if is_nan(y):
		return
	s.built = true
	s.at.origin.y = y
	var tent := Node3D.new()
	tent.name = "shop_" + s.id
	tent.transform = s.at
	add_child(tent)
	for c: float in _model.nodes[_index("shop")].children:
		var n: Dictionary = _model.nodes[int(c)]
		var place := _model.transform(n)
		if n.has("mesh"):
			var m := MeshInstance3D.new()
			m.mesh = QuestThings.lit(_model.mesh(int(n.mesh)))
			m.transform = place
			tent.add_child(m)
		elif n.name == "shop_dealer":
			s.feet = s.at * place.origin
		elif n.name == "shop_lamp":
			s.lamp_at = s.at * place.origin
		else:
			var rack := Node3D.new()
			rack.name = n.name
			rack.transform = place
			tent.add_child(rack)
			s.racks.append(rack)
	s.counter = s.at * Vector3(0, 0, -1.1)
	_solid(tent)
	_hang_guns(s)


## The boxes of the tent: the player and the bullets stop there.
func _solid(tent: Node3D) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Site.LAYER_WORLD
	body.collision_mask = 0
	body.set_meta("surface", "wood")
	for b: Array in _boxes:
		var shape := BoxShape3D.new()
		shape.size = Vector3(b[3] - b[0], b[4] - b[1], b[5] - b[2])
		var node := CollisionShape3D.new()
		node.shape = shape
		node.position = Vector3(b[0] + b[3], b[1] + b[4], b[2] + b[5]) / 2.0
		body.add_child(node)
	tent.add_child(body)


## The guns come from the module `weapons`; its models can load later than the tent.
func _hang_guns(s: Shop) -> void:
	var weapons := _world.module(&"weapons")
	if weapons == null or not weapons.has_method("fitted"):
		return
	for i in s.racks.size():
		var w := Guns.number(ON_SHOW[int(str(s.racks[i].name).get_slice("shop_gun_", 1))])
		if s.racks[i].get_child_count() > 0:
			continue
		var gun: Dictionary = weapons.fitted(w, Guns.default_mods(w))
		if gun:
			s.racks[i].add_child(gun.node)


func step(delta: float, view: Actor.View, players: Node) -> void:
	if _model == null:
		return
	_check_in -= delta
	if _check_in <= 0.0:
		_check_in = 1.0
		for s in list:
			if not s.built:
				_build(s)
			elif s.racks and s.racks[0].get_child_count() == 0:
				_hang_guns(s)
	for s in list:
		if s.built:
			_near(s, delta, view, players)


func _near(s: Shop, delta: float, view: Actor.View, players: Node) -> void:
	var d := Vector2(view.eye.x - s.at.origin.x, view.eye.z - s.at.origin.z).length()
	if d < SHOW and players:
		_move_dealer(s, delta, view, players, d)
	elif s.dealer:
		s.dealer.visible = false
	var environment := _world.module(&"environment")
	var on: bool = d < LAMP and environment != null and environment.night > 0.4
	if on and s.lamp == null:
		var lamps := _world.module(&"lamps")
		s.lamp = lamps.flash(s.lamp_at, "shoplamp") if lamps and lamps.has_method("flash") else null
	elif not on and s.lamp:
		s.lamp.end()
		s.lamp = null


func _move_dealer(s: Shop, delta: float, view: Actor.View, players: Node, d: float) -> void:
	var gun := Guns.number("aks74u")
	if s.dealer == null:
		s.dealer = players.body(LOOKS[s.index % LOOKS.size()])
		add_child(s.dealer)
	if not s.dealer.has_model():
		s.dealer.set_weapon(gun, Guns.default_mods(gun))      # the model of the gun can come later
	# he looks at a customer in front of him
	var want := s.yaw
	if d < 9.0:
		var off := wrapf(atan2(s.feet.x - view.eye.x, s.feet.z - view.eye.z) - s.yaw, -PI, PI)
		if absf(off) < 1.3:
			want = s.yaw + off
	s.turn += (want - s.turn) * (1.0 - exp(-5.0 * delta))
	s.state.position = s.feet
	s.state.yaw = s.turn
	s.state.pitch = -0.35              # the gun hangs low
	s.state.on_floor = true
	s.dealer.update(delta, s.state, view)


## The shop whose counter the player at `feet` can reach, or null.
func at(feet: Vector3) -> Shop:
	for s in list:
		if s.built and absf(feet.y - s.at.origin.y) < 2.0 and Vector2(feet.x - s.counter.x, feet.z - s.counter.z).length() < REACH:
			return s
	return null


## The counter is not behind the player.
static func faces(s: Shop, eye: Vector3, yaw: float) -> bool:
	return (s.counter.x - eye.x) * -sin(yaw) + (s.counter.z - eye.z) * -cos(yaw) > -0.4


# ---------------------------------------------------------------- the goods

## The numbers of the guns and of the gear with a price: {id, name, price, w (gun, −1 = gear), max}.
static func item(id: String) -> Dictionary:
	var w := Guns.number(id)
	if w >= 0:
		return {"id": id, "name": Guns.list[w].name, "price": int(Guns.list[w].get("price", 0)), "w": w, "max": 1}
	for g: Dictionary in Guns.data.gear:
		if g.id == id:
			return {"id": id, "name": g.name, "price": int(g.price), "w": -1, "max": int(g.max)}
	for t: Dictionary in turrets:
		if t.id == id:
			return {"id": id, "name": Turret.kind_name(t.k), "price": t.price, "w": -1, "max": t.max}
	return {}


## The turrets of this server, `own` = how many the player has; [] = it sells none.
static func set_turrets(rows: Array, own: int) -> void:
	turrets = rows
	turrets_own = own


static func turret_goods() -> Array[String]:
	var out: Array[String] = []
	for t: Dictionary in turrets:
		out.append(t.id)
	return out


## The guns of a class (pistol, rifle, heavy) that have a price.
static func goods(cls: String) -> Array[String]:
	var out: Array[String] = []
	for g: Dictionary in Guns.list:
		if g.get("price", 0) and g.cls == cls:
			out.append(g.id)
	return out


## `purse` without a number of hand flares: this server does not sell them.
static func gear(purse := {}) -> Array[String]:
	var out: Array[String] = []
	for g: Dictionary in Guns.data.gear:
		if g.id != "flare" or int(purse.get("flares", -1)) >= 0:
			out.append(g.id)
	return out


## How many grenades or flares of the kind `id` are in the purse, -1 = it is not counted.
static func count(id: String, purse: Dictionary) -> int:
	if turrets.any(func(t: Dictionary) -> bool: return t.id == id):
		return turrets_own
	var n := NADES.find(id)
	return int(purse.gren[n]) if n >= 0 else int(purse.get("flares", 0)) if id == "flare" else -1


## What stops a player with this purse from buying `id`: "", "full" or "money". `purse` = {money, own, gren}, `armor` 0..100.
static func stop(id: String, purse: Dictionary, armor: float) -> String:
	var it := item(id)
	var n := count(id, purse)
	var full: bool = int(purse.own) >> it.w & 1 == 1 if it.w >= 0 else n >= it.max if n >= 0 else armor >= 100.0
	return "full" if full else "money" if int(purse.money) < it.price else ""


## The gun that a purchase added to the purse, −1 = none.
static func bought(before: int, after: int) -> int:
	var fresh := after & ~before
	for w in range(Guns.list.size() - 1, -1, -1):
		if fresh >> w & 1:
			return w
	return -1


## A price in the lats of 2011.
static func price(n: int) -> String:
	return "%s Ls" % I18n.number(n)
