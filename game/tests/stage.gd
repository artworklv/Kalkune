extends RefCounted
## The site with the modules environment, lamps and plants for the tests, once for all suites. `net` stands for the server.

class Net:
	extends Node
	signal event(ev: Dictionary)
	signal opened
	signal welcomed
	var mode := "play"
	var welcome := {}
	var sent: Array[Dictionary] = []

	func send(ev: Dictionary) -> void:
		sent.append(ev)

static var world: World
static var net: Net


static func open(tree: SceneTree) -> World:
	if world:
		return world
	world = World.new()
	world.meta = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/k16_meta.json"))
	world.kv = JSON.parse_string(FileAccess.get_file_as_string("res://../build/raw/kvartal.json"))
	tree.root.add_child(world)
	world.site = Site.new()
	world.add_child(world.site)
	await world.site.build(Pack.open(FileAccess.get_file_as_bytes("res://../build/site/models")))
	var player := Player.new()
	var camera := Camera3D.new()
	camera.name = "Camera"
	player.add_child(camera)
	world.add_child(player)
	world.player = player
	player.ladders = Player.ladders_of(world.meta, world.kv)
	player.site = world.site
	camera.make_current()
	net = Net.new()
	world.modules[&"net"] = net
	world.add_child(net)
	for title: String in ["environment", "lamps", "plants"]:
		var node: Node = load("res://%s/%s.gd" % [title, title]).new()
		world.modules[StringName(title)] = node
		world.add_child(node)
		await node.setup(world)
	return world


static func close() -> void:
	world.free()
	Lit._shaders.clear()
	load("res://plants/water.gd")._made.clear()
	world = null


static func old() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://tests/data/night.json"))
