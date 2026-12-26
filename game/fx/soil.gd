class_name Soil
## What a blast throws out of the ground and out of a wall (THROWN and CHIPPED of ground.js): the look of its cloud, its
## sparks and the pieces that lie round the crater. The flying pieces are the business of the module `destruction`.

## `dust`: the 2 colours of the cloud, `cloud` its amount, `up` its lift, `lie`: [shape, number, sizes (m)].
const GROUND: Array[Dictionary] = [
	{"dust": [0x3e3126, 0x8a7c68], "cloud": 1.0, "up": 1.0, "sparks": 0, "lie": [["soil", 14, 0.04, 0.1]]},
	{"dust": [0x2f2e2c, 0x85807a], "cloud": 0.9, "up": 0.8, "sparks": 10, "lie": [["asphalt", 20, 0.09, 0.34], ["gravel", 14, 0.03, 0.07]]},
	{"dust": [0x6f675b, 0xb3a994], "cloud": 0.85, "up": 0.85, "sparks": 34, "lie": [["sett", 26, 0.07, 0.1], ["gravel", 8, 0.03, 0.06]]},
	{"dust": [0x8d8576, 0xc4bcae], "cloud": 0.95, "up": 0.85, "sparks": 8, "lie": [["paver", 20, 0.07, 0.17], ["gravel", 8, 0.03, 0.06]]},
	{"dust": [0x99948a, 0xd2cdc4], "cloud": 1.15, "up": 0.75, "sparks": 14, "lie": [["concrete", 20, 0.06, 0.24], ["gravel", 10, 0.03, 0.06]]},
	{"dust": [0x6e685e, 0xb1aa9d], "cloud": 1.0, "up": 0.9, "sparks": 14, "lie": [["gravel", 30, 0.03, 0.08]]},
	{"dust": [0x9a835d, 0xd0bf9b], "cloud": 1.5, "up": 1.15, "sparks": 0, "lie": []},
	{"dust": [0x4a3b2c, 0x958570], "cloud": 1.1, "up": 1.1, "sparks": 4, "lie": []}]
## The covers that break with an edge.
const HARD: Array[int] = [1, 2, 3, 4]
const WALL: Dictionary[String, Dictionary] = {
	"plaster": {"dust": [0xa49a8a, 0xd6d0c5], "cloud": 0.6, "up": 0.4, "sparks": 6},
	"brick": {"dust": [0x8c4f3a, 0xc39783], "cloud": 0.7, "up": 0.4, "sparks": 4},
	"tile": {"dust": [0xb0aca4, 0xdedad2], "cloud": 0.5, "up": 0.4, "sparks": 6},
	"wood": {"dust": [0x6c5237, 0xab9274], "cloud": 0.4, "up": 0.5, "sparks": 0},
	"metal": {"dust": [0x4a4846, 0x8d8b88], "cloud": 0.25, "up": 0.5, "sparks": 90},
	"soft": {"dust": [0x574a3d, 0x8f8272], "cloud": 0.4, "up": 0.5, "sparks": 0},
	"asphalt": {"dust": [0x2f2e2c, 0x85807a], "cloud": 0.6, "up": 0.6, "sparks": 10},
	"grass": {"dust": [0x3e3126, 0x8a7c68], "cloud": 0.6, "up": 0.8, "sparks": 0}}


static func wall(surface: String) -> Dictionary:
	return WALL.get(surface, WALL.plaster)


## A colour number of the old game as a linear colour.
static func linear(number: int, k := 1.0) -> Color:
	var c := Color.hex(number << 8 | 0xff).srgb_to_linear() * k
	c.a = 1.0
	return c
