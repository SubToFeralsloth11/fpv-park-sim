extends SceneTree
## Clipping audit: loads the world and reports placed models that intersect each other,
## intersect building geometry, or float above / sink into the terrain.
## Run: godot --headless --path . -s res://tools/audit_clipping.gd

const SHRINK := 0.06  # tolerance (m) so resting contact isn't reported


func _init() -> void:
	var world: Node3D = load("res://scenes/world.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var props := []  # [name, AABB]
	for n in world.find_children("*", "Node3D", true, false):
		if n.scene_file_path.begins_with("res://assets/models/"):
			var ab := _aabb(n)
			if ab.size != Vector3.ZERO:
				props.append([n.scene_file_path.get_file().get_basename(), ab, n])
	var solids := []  # building / course boxes
	for body in world.find_children("Collision", "StaticBody3D", true, false):
		var owner_name: String = body.get_parent().name
		if owner_name in ["Shell", "Structure", "SkatePad", "Scaffold", "WaterTower", "Fence"]:
			for cs in body.get_children():
				if cs is CollisionShape3D and cs.shape is BoxShape3D:
					var b: Vector3 = cs.shape.size
					solids.append([owner_name, cs.global_transform * AABB(-b * 0.5, b)])
	var issues := 0
	for i in props.size():
		var a: AABB = props[i][1].grow(-SHRINK)
		for j in range(i + 1, props.size()):
			var b: AABB = props[j][1].grow(-SHRINK)
			if a.intersects(b):
				var v := a.intersection(b).get_volume()
				if v > 0.15 * minf(a.get_volume(), b.get_volume()):
					print("PROP-PROP  %s @%s  x  %s @%s" % [props[i][0], _p(props[i][1]), props[j][0], _p(props[j][1])])
					issues += 1
		for s in solids:
			var sb: AABB = s[1]
			if a.intersects(sb) and a.intersection(sb).get_volume() > 0.002:
				print("PROP-SOLID %s @%s  x  %s box %s" % [props[i][0], _p(props[i][1]), s[0], _p(sb)])
				issues += 1
				break
		# Terrain contact for outdoor props.
		var w: Node3D = props[i][2]
		var t: WorldTerrain = world.terrain
		var ab0: AABB = props[i][1]
		var c := ab0.get_center()
		if not _indoors(c):
			var g := t.height_at(c.x, c.z)
			if ab0.position.y > g + 0.12:
				print("FLOATING   %s @%s  bottom %.2f ground %.2f" % [props[i][0], _p(ab0), ab0.position.y, g])
				issues += 1
	print("AUDIT done: %d props, %d solid boxes, %d issues" % [props.size(), solids.size(), issues])
	quit()


func _indoors(p: Vector3) -> bool:
	return Rect2(-45, -39, 30, 18).has_point(Vector2(p.x, p.z)) or Rect2(16, -35, 24, 17).has_point(Vector2(p.x, p.z))


func _aabb(n: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.mesh is QuadMesh:
			continue
		var b: AABB = mi.global_transform * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


func _p(a: AABB) -> String:
	var c := a.get_center()
	return "(%.1f, %.1f, %.1f)" % [c.x, c.y, c.z]
