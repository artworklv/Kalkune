class_name WorksWheel
extends SeatWheel
## The wheel of the walls: the four pieces with their price, the money of the player in the middle.

var money := 0
var _sacks: Array[int] = []


func open_with(walls: Dictionary, purse: int, first: int) -> void:
	money = purse
	var names: Array[String] = []
	var prices: Array[String] = []
	_sacks.clear()
	for k: Dictionary in walls.kinds:
		_sacks.append(int(k.sacks) * int(walls.sack.price))
		names.append(I18n.text("works." + k.id))
		prices.append(Shops.price(_sacks[-1]))
	show_for(names, prices, 0, first)


func step(by: int) -> void:
	hover = posmod(hover + by, _names.size())
	queue_redraw()


func pick(i: int) -> void:
	hover = i


func _draw() -> void:
	super()
	_write(I18n.text("works.purse", {"money": Shops.price(money)}), size / 2.0 + Vector2(0, 42), 17, Color(1, 1, 1, 0.8) if money >= _sacks[hover] else PeopleUi.RED, 2.0 * (R_IN - 24.0))


func _key(i: int) -> String:
	return Binds.label("Digit%d" % (i + 1))


## The piece from the front, sack by sack: the layout of the game itself.
func _icon(at: Vector2, i: int, _scale: float, alpha: float) -> void:
	var kind: Dictionary = WorksLayout.WALLS.kinds[i]
	var ends: Array[WorksLayout.End] = [WorksLayout.End.new(), WorksLayout.End.new()]
	var color := Color(0.93, 0.86, 0.7, alpha * (1.0 if money >= _sacks[i] else 0.4))
	var k := 38.0
	for p: Array in WorksLayout.places(i, kind, WorksLayout.rows_of(kind), ends):
		var long := 0.30 if p[2] else 0.48
		var x: float = p[1]
		var y: float = p[0] * WorksLayout.ROW
		if i == WorksLayout.CORNER:      # its legs go to the back: a little perspective
			y += absf(x) * 0.22
			x *= 0.9
		draw_rect(Rect2(at + Vector2((x - long / 2.0) * k, 30.0 - (y + 0.155) * k), Vector2(long, 0.155) * k), color)
