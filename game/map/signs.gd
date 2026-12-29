class_name RoadSigns
extends Node3D
## The signs at the roads that leave the site for the territory made by rule: beside the road, the text to the player who
## leaves. A place where the land behind the sign is modelled too has none.

## [x, z, turn, height of the ground where it is no part of the site].
const PLACES: Array[Array] = [
	[-128.9, -238.1, 0.024], [-237.8, 56.7, 1.622], [101.5, 235.6, -2.301], [302.1, 146.4, -0.944],
	[175.5, 238.2, 2.198], [-206.5, -237.4, -0.134], [299.7, 26.6, -0.857], [292.9, 107.0, -2.457],
	[-236.4, -169.1, 2.772], [-169.0, -237.9, -0.017], [169.5, -279.9, -0.72, -6.20], [-15.6, -283.2, 0.68, -6.39], [22.9, -424.9, 0.258, -15.21],
]
const BOARD := Vector3(3.0, 1.5, 0.04)
const BOTTOM := 1.2
const POST := 0.08
const POST_X := 1.2
const POST_FOOT := -0.4


## `detailed` = the tiles "i,j" of detail.json, `tiles` = their grid.
func setup(world: World, detailed: Dictionary, tiles: Dictionary) -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = load("res://map/sign.webp")
	paint.roughness = 0.6
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color("8b8f92")
	steel.metallic = 0.6
	steel.roughness = 0.5
	var metal := Lit.from(steel, "town_cabinet")
	var face := QuadMesh.new()
	face.size = Vector2(BOARD.x, BOARD.y)
	face.material = Lit.from(paint, "town_sign")
	var board := Lit.painted(face)
	var height := BOTTOM + BOARD.y - POST_FOOT
	for p in PLACES:
		var x: float = p[0] - 12.0 * sin(p[2])
		var z: float = p[1] - 12.0 * cos(p[2])
		if detailed.has("%d,%d" % [floori((x - tiles.x0) / tiles.size), floori((z - tiles.z0) / tiles.size)]):
			continue
		var y := NAN
		if p.size() > 3:
			y = p[3]
		else:
			var hit := world.ray(Vector3(p[0], 100, p[1]), Vector3(p[0], -60, p[1]), Site.LAYER_WORLD)
			if hit:
				y = hit.position.y
		if is_nan(y):
			push_warning("signs: no ground at %s, %s" % [p[0], p[1]])
			continue
		var body := StaticBody3D.new()
		body.collision_layer = Site.LAYER_WORLD
		body.collision_mask = 0
		body.set_meta("surface", "metal")
		body.position = Vector3(p[0], y, p[1])
		body.rotation.y = p[2]
		_box(body, metal, BOARD, Vector3(0, BOTTOM + BOARD.y / 2.0, 0))
		for side: float in [-POST_X, POST_X]:
			_box(body, metal, Vector3(POST, height, POST), Vector3(side, POST_FOOT + height / 2.0, -(BOARD.z + POST) / 2.0))
		var front := MeshInstance3D.new()
		front.mesh = board
		front.position = Vector3(0, BOTTOM + BOARD.y / 2.0, BOARD.z / 2.0 + 0.002)
		body.add_child(front)
		add_child(body)


static func _box(body: StaticBody3D, material: Material, side: Vector3, at: Vector3) -> void:
	var mesh := BoxMesh.new()
	mesh.size = side
	mesh.material = material
	var n := MeshInstance3D.new()
	n.mesh = Lit.painted(mesh)
	n.position = at
	body.add_child(n)
	var shape := BoxShape3D.new()
	shape.size = side
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = at
	body.add_child(c)
