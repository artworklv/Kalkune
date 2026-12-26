extends Node
## The garages north of house 14 (garages.js; `gar` of k16_meta.json): 117 boxes, each with 2 leaves or one that swings up, a lamp,
## a switch and mostly a place for a car.
##
## - The leaves of a gate move together (`Site.gates`); each leaf is a door of its own for the server.
## - The server opens and closes the boxes that nobody sees and moves their cars (`gates`: module `net`, `cspawn`: `vehicles`).
## - The light of the day in a box follows its gate, and its holes.
## - A car in a closed box is not drawn for an eye outside the box.
## - A gate that a hole reaches flies off: module `destruction` (gates.gd). The server does not know it.

const SKY_CLOSED := 0.05         ## the part of the light of the sky in a box
const SKY_OPEN := 0.5
const NEAR_CAR := 1.6            ## m: a car this near to the place of a box stands in it
const THICK := 0.2               ## m: a slow car stops in front of the thin leaf
const HOUSE := 6                 ## of the garages
const TICK := 0.1                ## s

class Box:
	var id: int
	var number: String
	var lamp: int
	var corner: Vector2          ## the front left corner, and the two sides from it (x, z)
	var along: Vector2
	var into: Vector2
	var heights: Vector3         ## the floor, the ceiling at the gate and at the back wall
	var leaves: Array[int] = []
	var opens: Array[float] = []
	var car := Vector3.INF       ## the place of its car
	var sky := -1.0
	var holed := false

var world: World
var boxes: Array[Box] = []
var _wait := 0.0


func setup(game: World) -> void:
	world = game
	for g: Dictionary in world.meta.gar.gates:
		var b := Box.new()
		b.id = boxes.size()
		b.number = str(g.num) if g.num != null else ""
		b.lamp = int(g.lamp)
		b.corner = Vector2(g.q[0][0], g.q[0][1])
		b.along = Vector2(g.q[1][0], g.q[1][1]) - b.corner
		b.into = Vector2(g.q[3][0], g.q[3][1]) - b.corner
		b.heights = Vector3(g.y[0], g.y[1], g.y[2])
		if g.get("car") != null:
			b.car = Vector3(g.car[0], g.car[1], g.car[2])
		var gate := []
		for k: int in g.d.size():
			b.leaves.append(int(g.d[k]))
			b.opens.append(float(g.a[k]))
			gate.append([int(g.d[k]), float(g.a[k])])
			_thicken(world.site.doors[int(g.d[k])])
		for i in b.leaves:
			world.site.gates[i] = gate
		boxes.append(b)
	var destruction := world.module(&"destruction")
	if destruction and destruction.has_signal("hole_made"):
		destruction.hole_made.connect(_on_hole)
		destruction.restored.connect(func(house: int) -> void:
			if house == HOUSE or house < 0:
				for b in boxes:
					b.holed = false)


func _thicken(door: Site.Door) -> void:
	for node in door.body.get_children():
		if node is CollisionShape3D and node.shape is BoxShape3D:
			node.shape.size.z = maxf(THICK, node.shape.size.z)


## The box at a point of the game below its ceiling, or null.
func box_at(p: Vector3) -> Box:
	for b in boxes:
		if _holds(b, p):
			return b
	return null


func _holds(b: Box, p: Vector3) -> bool:
	var d := Vector2(p.x, p.z) - b.corner
	var u := d.dot(b.along) / b.along.length_squared()
	var w := d.dot(b.into) / b.into.length_squared()
	return u >= 0.0 and u <= 1.0 and w >= 0.0 and w <= 1.0 and p.y > b.heights.x - 1.0 and p.y < lerpf(b.heights.y, b.heights.z, w)


## Under the roof of a box (the sound of a room, dry steps).
func inside(p: Vector3) -> bool:
	return box_at(p) != null


## How far the gate is open, 0..1; a leaf that is gone counts as open.
func openness(b: Box) -> float:
	var open := 0.0
	for k in b.leaves.size():
		var door := world.site.doors[b.leaves[k]]
		open += (1.0 if door.gone else minf(1.0, absf(door.angle / b.opens[k]))) / b.leaves.size()
	return open


## The box in whose place a car at `at` stands, or null.
func place_of(at: Vector3) -> Box:
	for b in boxes:
		if absf(b.car.x - at.x) <= NEAR_CAR and absf(b.car.z - at.z) <= NEAR_CAR and absf(b.car.y - at.y) <= 1.0:
			return b
	return null


## Box `b` is shut and the eye is not in it.
func covers(b: Box, eye: Vector3) -> bool:
	return b != null and not b.holed and openness(b) == 0.0 and not _holds(b, eye)


## The car at `at` stands in a closed box, and the eye is not in this box.
func hides(at: Vector3, eye: Vector3) -> bool:
	return covers(place_of(at), eye)


func _on_hole(house: int, at: Vector3, radius: float) -> void:
	if house != HOUSE:
		return
	for b in boxes:
		var d := Vector2(at.x, at.z) - b.corner
		var lu := b.along.length()
		var lw := b.into.length()
		var u := d.dot(b.along) / lu
		var w := d.dot(b.into) / lw
		var off := Vector3(maxf(maxf(-u, 0.0), u - lu), maxf(maxf(b.heights.x - at.y, 0.0), at.y - maxf(b.heights.y, b.heights.z)), maxf(maxf(-w, 0.0), w - lw))
		b.holed = b.holed or off.length() < radius - 0.15


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = TICK
	var lamps := world.module(&"lamps")
	if lamps == null or not lamps.has_method("set_sky"):
		return
	for b in boxes:
		var sky := lerpf(SKY_CLOSED, SKY_OPEN, 1.0 if b.holed else openness(b))
		if absf(sky - b.sky) > 0.005:
			b.sky = sky
			lamps.set_sky(b.lamp, sky)
