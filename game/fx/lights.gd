class_name FxLights
extends Node3D
## The short lights of shots and blasts while the module `lamps` is not in the project: some OmniLight3D with the numbers
## of FLASHES (lights.js). A held light stays until `end()`.

const POOL := 6
## Colour, power (cd), reach (m), life (s, 0 = held), and the tail of a blast: colour, power, life.
const KINDS: Dictionary[String, Array] = {
	"rocket": [0xffa050, 60.0, 14.0, 0.0], "heat": [0xfff2dc, 320.0, 24.0, 0.09, 0xff8a3a, 45.0, 0.5], "c4": [0xffe2b0, 900.0, 40.0, 0.14, 0xff7a2a, 160.0, 0.9],
	"arc": [0xc4d6ff, 8.0, 4.0, 0.07], "rico": [0xffd08a, 1.5, 2.5, 0.04], "glance": [0xffc070, 30.0, 8.0, 0.12], "torch": [0xfff1d6, 26.0, 14.0, 0.0],
	"inspect": [0xffffff, 16.0, 4.0, 0.0], "frag": [0xffe6b8, 260.0, 20.0, 0.07, 0xff8a3a, 30.0, 0.25]}

class Short:
	extends OmniLight3D
	var kind: Array = []
	var gain := 1.0
	var t := 0.0
	func end() -> void:
		kind = []
		visible = false


func _init() -> void:
	for i in POOL:
		var light := Short.new()
		light.visible = false
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(light)


func flash(at: Vector3, title: String, strength: float) -> Short:
	var kind: Array = KINDS.get(title, [])
	if kind.is_empty():
		var w := Arsenal.number(title)
		if w < 0 or not Arsenal.guns[w].has("light"):
			return null
		var l: Dictionary = Arsenal.guns[w].light
		kind = [int(l.color), l.power, l.range, l.life]
	var best: Short = null
	for light: Short in get_children():
		if light.kind.is_empty():
			best = light
			break
		if light.kind[3] > 0.0 and (best == null or light.t > best.t):
			best = light
	if best == null:
		return null
	best.kind = kind
	best.gain = strength
	best.t = 0.0
	best.position = at
	best.omni_range = kind[2]
	best.visible = true
	_shine(best)
	return best


func _process(delta: float) -> void:
	for light: Short in get_children():
		if light.kind.is_empty():
			continue
		light.t += delta
		var life: float = maxf(light.kind[3], light.kind[6] if light.kind.size() > 4 else 0.0)
		if life > 0.0 and light.t >= life:
			light.end()
		else:
			_shine(light)


func _shine(light: Short) -> void:
	var k := light.kind
	var power: float = k[1] * (maxf(0.0, 1.0 - light.t / k[3]) ** 2 if k[3] > 0.0 else 1.0)
	light.light_color = Color.hex(int(k[0]) << 8 | 0xff)
	if k.size() > 4:
		var tail: float = k[5] * maxf(0.0, 1.0 - light.t / k[6]) ** 2
		if tail > power:
			light.light_color = Color.hex(int(k[4]) << 8 | 0xff)
		power += tail
	light.light_energy = power * light.gain * 0.35      # by day a flash shows less
