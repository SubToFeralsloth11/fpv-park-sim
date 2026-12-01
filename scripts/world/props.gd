class_name WorldProps
extends RefCounted
## Poly Haven model placement (with cached convex colliders), park furniture, rocks,
## skate pad, fences, distant city.

static var _scenes := {}
static var _shapes := {}


static func model(id: String) -> PackedScene:
	if not _scenes.has(id):
		_scenes[id] = load("res://assets/models/%s/%s.gltf" % [id, id])
	return _scenes[id]


## Instances a model at `xf`. collide: "convex" (per mesh hull), "box" (AABB) or "" (none).
static func place(parent: Node, id: String, xf: Transform3D, collide := "convex") -> Node3D:
	var inst: Node3D = model(id).instantiate()
	inst.transform = xf
	parent.add_child(inst)
	if collide == "":
		return inst
	var body := StaticBody3D.new()
	body.name = "Collision"
	inst.add_child(body)
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = mi.mesh
		var rel: Transform3D = inst.global_transform.affine_inverse() * mi.global_transform if inst.is_inside_tree() else _rel(inst, mi)
		var cs := CollisionShape3D.new()
		if collide == "box":
			var bs := BoxShape3D.new()
			var ab := m.get_aabb()
			bs.size = ab.size.max(Vector3(0.05, 0.05, 0.05))
			cs.shape = bs
			cs.transform = rel * Transform3D(Basis(), ab.get_center())
		else:
			if not _shapes.has(m):
				_shapes[m] = m.create_convex_shape(true, true)
			cs.shape = _shapes[m]
			cs.transform = rel
		body.add_child(cs)
	return inst


static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = n
	while cur != root and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func xf(pos: Vector3, yaw := 0.0, s := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos)


# ---------------------------------------------------------------- park
var terrain: WorldTerrain
var rng := RandomNumberGenerator.new()


func build(world: Node3D, t: WorldTerrain) -> void:
	terrain = t
	rng.seed = 42
	var root := Node3D.new()
	root.name = "Props"
	world.add_child(root)
	_path_furniture(root)
	_pond_rocks(root)
	_scatter(root)
	_skate_pad(root)
	_city(world)


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, terrain.height_at(x, z), z)


func _path_furniture(root: Node3D) -> void:
	# Walk the main paths; drop benches, lamps and bins at intervals on alternating sides.
	var lamp_every := 26.0
	var bench_every := 34.0
	for pi in terrain.paths.size():
		var pts: PackedVector2Array = terrain.paths[pi]
		var dist := 0.0
		var next_lamp := 8.0
		var next_bench := 16.0
		var side := 1.0
		for k in range(1, pts.size() - 1):
			dist += pts[k].distance_to(pts[k - 1])
			var dir := (pts[k + 1] - pts[k - 1]).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			if absf(pts[k].x) > 128 or absf(pts[k].y) > 128:
				continue
			if dist > next_lamp:
				next_lamp += lamp_every
				var p := pts[k] + nrm * 2.2 * side
				if _free(p, 1.5):
					place(root, "street_lamp_01", xf(_ground(p.x, p.y) - Vector3(0, 0.05, 0), atan2(nrm.x, nrm.y) * side))
			if dist > next_bench:
				next_bench += bench_every + rng.randf_range(-6, 6)
				var p := pts[k] - nrm * 2.1 * side
				if _free(p, 2.0):
					var yaw := atan2(-nrm.x * side, -nrm.y * side)
					place(root, "painted_wooden_bench", xf(_ground(p.x, p.y), yaw))
					var bp := p + dir * 1.6
					place(root, "metal_trash_can", xf(_ground(bp.x, bp.y), rng.randf() * TAU))
				side = -side


func _free(p: Vector2, r: float) -> bool:
	# Not on a path / plaza and not in the pond or inside buildings.
	var s := terrain.splat_at(p.x, p.y)
	if s.r > 0.3 or s.g > 0.3:
		return false
	if WorldTerrain.pond_d(p.x, p.y) < 1.25:
		return false
	if Rect2(-47, -41, 34, 22).grow(r).has_point(p) or Rect2(14, -37, 28, 18).grow(r).has_point(p):
		return false
	return true


func _pond_rocks(root: Node3D) -> void:
	for k in 22:
		var a := TAU * k / 22.0 + rng.randf_range(-0.1, 0.1)
		var e := Vector2(cos(a) * WorldTerrain.POND_R.x, sin(a) * WorldTerrain.POND_R.y).rotated(WorldTerrain.POND_ROT) * rng.randf_range(0.98, 1.08) + WorldTerrain.POND_C
		var s := rng.randf_range(0.35, 1.1)
		var b := Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.5, 0.8), s))
		place(root, "boulder_01", Transform3D(b, _ground(e.x, e.y) - Vector3(0, 0.15 * s, 0)))
	for k in 10:
		var a := rng.randf() * TAU
		var e := Vector2(cos(a) * WorldTerrain.POND_R.x, sin(a) * WorldTerrain.POND_R.y).rotated(WorldTerrain.POND_ROT) * rng.randf_range(1.08, 1.2) + WorldTerrain.POND_C
		place(root, "fern_02", xf(_ground(e.x, e.y), rng.randf() * TAU, rng.randf_range(0.9, 1.4)), "")


func _scatter(root: Node3D) -> void:
	# Shrub groups, stumps, boulders across the lawns.
	var placed := 0
	var tries := 0
	while placed < 46 and tries < 600:
		tries += 1
		var p := Vector2(rng.randf_range(-115, 115), rng.randf_range(-115, 115))
		if not _free(p, 3.0) or p.distance_to(Vector2(0, 40)) < 18 or Rect2(18, 10, 28, 24).has_point(p):
			continue
		var r := rng.randf()
		var g := _ground(p.x, p.y)
		if r < 0.55:
			var n := rng.randi_range(2, 4)
			for k in n:
				var o := Vector2(rng.randf_range(-1.8, 1.8), rng.randf_range(-1.8, 1.8))
				place(root, "shrub_03", xf(_ground(p.x + o.x, p.y + o.y), rng.randf() * TAU, rng.randf_range(0.8, 1.3)), "box")
		elif r < 0.75:
			place(root, "tree_stump_01", xf(g - Vector3(0, 0.05, 0), rng.randf() * TAU, rng.randf_range(0.9, 1.3)))
		elif r < 0.9:
			var s := rng.randf_range(0.6, 1.6)
			place(root, "boulder_01", Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.7, s)), g - Vector3(0, 0.2 * s, 0)))
		else:
			place(root, "outdoor_table_chair_set_01", xf(g, rng.randf() * TAU))
		placed += 1
	# Picnic area east of the spawn lawn.
	for k in 4:
		var p := Vector2(18 + k * 6.0, 46 + (k % 2) * 4.0)
		place(root, "outdoor_table_chair_set_01", xf(_ground(p.x, p.y), rng.randf_range(-0.3, 0.3)))
	# Planters + hydrant around the plaza.
	for k in 4:
		var p := Vector2(-11 + k * 7.3, -9.5)
		place(root, "planter_box_01", xf(_ground(p.x, p.y), 0.0))
	place(root, "fire_hydrant", xf(_ground(9, -6), 0.4))


func _skate_pad(root: Node3D) -> void:
	# Concrete skate / bando-practice pad: kicker ramps, a manual box and a gap of barriers.
	var b := WorldGeo.Batch.new()
	var conc := WorldGeo.tri("concrete_smooth", 0.3, Color(0.92, 0.92, 0.9), 0.15)
	var c := Vector3(32, 0, 22)
	b.box(c + Vector3(0, -0.15, 0), Vector3(20, 0.4, 14), conc)
	# Quarter ramps (rotated slabs, solid wedges).
	for s in [-1.0, 1.0]:
		var basis := Basis(Vector3.RIGHT, deg_to_rad(28.0) * s)
		b.box(c + Vector3(0, 0.55, s * 5.2), Vector3(7.0, 0.35, 2.8), conc, true, basis)
		b.box(c + Vector3(0, 0.55, s * 6.35), Vector3(7.0, 1.3, 0.6), conc)
	b.box(c + Vector3(-6.5, 0.25, 0), Vector3(1.0, 0.5, 6.0), conc)
	b.box(c + Vector3(6.5, 0.6, 0), Vector3(1.5, 1.2, 1.5), conc)
	b.build(root, "SkatePad")
	for k in 4:
		place(root, "concrete_road_barrier", xf(c + Vector3(-2.5 + (k % 2) * 5.0, 0.05, -1.5 + (k / 2) * 3.0), PI * 0.5))


func _city(world: Node3D) -> void:
	var root := Node3D.new()
	root.name = "City"
	world.add_child(root)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/world/city.gdshader")
	var r := RandomNumberGenerator.new()
	r.seed = 99
	for k in 90:
		var a := TAU * k / 90.0 + r.randf_range(-0.02, 0.02)
		var dist := r.randf_range(250, 420)
		var w := r.randf_range(18, 40)
		var d := r.randf_range(16, 30)
		var h := r.randf_range(14, 48) if r.randf() < 0.85 else r.randf_range(55, 95)
		var bm := BoxMesh.new()
		bm.size = Vector3(w, h, d)
		bm.material = mat
		var mi := MeshInstance3D.new()
		mi.mesh = bm
		mi.position = Vector3(cos(a) * dist, h * 0.5, sin(a) * dist)
		mi.rotation.y = -a + (PI * 0.5 if r.randf() < 0.5 else 0.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		root.add_child(mi)
