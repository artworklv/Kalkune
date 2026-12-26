extends Node3D

@onready var camera: Camera3D = $Camera


func _ready() -> void:
	var t := Time.get_ticks_msec()
	var data := await Files.fetch("models/k16.glb", Files.FLAT)
	print("k16: arrived ", Time.get_ticks_msec() - t, " ms")
	t = Time.get_ticks_msec()
	var glb := Glb.open(data)
	var world := Node3D.new()
	for i: int in glb.roots():
		_add(glb, i, world)
	add_child(world)
	print("k16: built ", Time.get_ticks_msec() - t, " ms")
	await get_tree().create_timer(2.0).timeout
	print("k16: fps ", Engine.get_frames_per_second(), " draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _add(glb: Glb, index: int, parent: Node3D) -> void:
	var d: Dictionary = glb.nodes[index]
	var title: String = d.get("name", "")
	if title.begins_with("col__"):
		return
	var node := Node3D.new()
	if d.has("mesh"):
		node = MeshInstance3D.new()
		node.mesh = glb.mesh(int(d.mesh))
	node.name = title if title else "part"
	node.transform = glb.transform(d)
	parent.add_child(node)
	for child: int in d.get("children", []):
		_add(glb, child, node)
