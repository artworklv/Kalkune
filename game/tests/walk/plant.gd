extends RefCounted
## Faults that the plan puts into the world (`plant`), to see that the bot finds them:
##   {"kind": "box", "at": [x, y, z], "size": [x, y, z], "turn": rad}   a thing that shuts a way
##   {"kind": "gap", "at": [x, z], "r": m}                              the ground is gone there
##   {"kind": "breach", "at": [x, y, z], "r": m}                        a hole in the wall of a house
##   {"kind": "stuck", "door": key}                                     a street door that hears no key

const Bot := preload("res://tests/walk/world.gd")


static func put(bot: Bot, list: Array) -> void:
	for f: Dictionary in list:
		match f.kind:
			"box":
				var node := CollisionShape3D.new()
				node.shape = BoxShape3D.new()
				node.shape.size = Vector3(f.size[0], f.size[1], f.size[2])
				var body := StaticBody3D.new()
				body.add_child(node)
				body.transform = Transform3D(Basis(Vector3.UP, f.get("turn", 0.0)), Vector3(f.at[0], f.at[1], f.at[2]))
				bot.world.add_child(body)
			"gap":
				await bot.settle(f.at[0], f.at[1])
				for tile: TownTile in bot.land.tiles.values():
					for body in tile.bodies:
						if body.has_meta("ground"):
							_cut(body, Vector2(f.at[0], f.at[1]), f.r)
			"breach":
				bot.land.add_hole(Vector3(f.at[0], f.at[1], f.at[2]), f.r)
			"stuck":
				var house: Dictionary = bot.land._house_of[int(f.door) / 1024]
				await bot.settle(house.c[0], house.c[1])
				bot.houses.doors[int(f.door)].body.remove_meta("town_door")


static func _cut(body: StaticBody3D, at: Vector2, r: float) -> void:
	var shape: ConcavePolygonShape3D = (body.get_child(0) as CollisionShape3D).shape
	var out := PackedVector3Array()
	var faces := shape.get_faces()
	for t in range(0, faces.size(), 3):
		var flat := PackedVector2Array()
		for k in 3:
			flat.append(Vector2(faces[t + k].x, faces[t + k].z))
		var near := Geometry2D.is_point_in_polygon(at, flat)
		for k in 3:
			near = near or Geometry2D.get_closest_point_to_segment(at, flat[k], flat[(k + 1) % 3]).distance_to(at) < r
		if not near:
			out.append_array(faces.slice(t, t + 3))
	if out.size() < faces.size():
		if out.is_empty():
			(body.get_child(0) as CollisionShape3D).disabled = true
		else:
			shape.set_faces(out)
