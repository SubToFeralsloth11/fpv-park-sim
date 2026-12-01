class_name WorldProps
extends RefCounted
## Poly Haven model placement (with cached convex colliders), park furniture, rocks,
## skate pad, fences, distant city.

static var _scenes := {}
static var _shapes := {}
static var _blob_mesh: QuadMesh
static var _bag_mat: StandardMaterial3D
const SHAPE_CACHE := "user://shape_cache_v1/"
const NO_BLOB := ["street_lamp_01", "fern_02", "flower_empodium", "shrub_03", "hanging_industrial_lamp", "modern_ceiling_lamp_01", "potted_plant_04"]


static func model(id: String) -> PackedScene:
	if not _scenes.has(id):
		_scenes[id] = load("res://assets/models/%s/%s.gltf" % [id, id])
	return _scenes[id]


## Instances a model at `xf`. collide: "convex" (per mesh hull), "box" (AABB) or "" (none).
static func place(parent: Node, id: String, xf: Transform3D, collide := "convex", vis := 90.0) -> Node3D:
	var inst: Node3D = model(id).instantiate()
	inst.transform = xf
	parent.add_child(inst)
	for gi in inst.find_children("*", "GeometryInstance3D", true, false):
		gi.visibility_range_end = vis
		gi.visibility_range_end_margin = 3.0
		if vis <= 60.0:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if id == "trashbag":
		# Glossy black bin-bag plastic (the scanned texture read as rock).
		if _bag_mat == null:
			_bag_mat = StandardMaterial3D.new()
			_bag_mat.albedo_color = Color(0.025, 0.026, 0.03)
			_bag_mat.roughness = 0.22
			_bag_mat.metallic_specular = 0.7
			_bag_mat.clearcoat_enabled = true
			_bag_mat.clearcoat_roughness = 0.15
		for gi in inst.find_children("*", "GeometryInstance3D", true, false):
			gi.material_override = _bag_mat
	var meshes := inst.find_children("*", "MeshInstance3D", true, false)
	if not NO_BLOB.has(id):
		_blob(inst, meshes, vis)
	if collide == "":
		return inst
	var body := StaticBody3D.new()
	body.name = "Collision"
	var k := 0
	for mi in meshes:
		var m: Mesh = mi.mesh
		var rel: Transform3D = _rel(inst, mi)
		var cs := CollisionShape3D.new()
		if collide == "box":
			var bs := BoxShape3D.new()
			var ab := m.get_aabb()
			bs.size = ab.size.max(Vector3(0.05, 0.05, 0.05))
			cs.shape = bs
			cs.transform = rel * Transform3D(Basis(), ab.get_center())
		else:
			if not _shapes.has(m):
				_shapes[m] = _cached_hull(id, k, m)
			cs.shape = _shapes[m]
			cs.transform = rel
		body.add_child(cs)
		k += 1
	inst.add_child(body)
	return inst


## Convex hulls are slow to compute; keep them on disk between runs.
static func _cached_hull(id: String, k: int, m: Mesh) -> Shape3D:
	var path := SHAPE_CACHE + "%s_%d.res" % [id, k]
	if ResourceLoader.exists(path):
		var s = load(path)
		if s is Shape3D:
			return s
	var shape := m.create_convex_shape(true, true)
	DirAccess.make_dir_recursive_absolute(SHAPE_CACHE)
	ResourceSaver.save(shape, path)
	return shape


## Soft contact shadow under furniture (SSAO is off at the performance preset).
static func _blob(inst: Node3D, meshes: Array, vis: float) -> void:
	var ab := AABB()
	var first := true
	for mi in meshes:
		var b: AABB = _rel(inst, mi) * (mi as MeshInstance3D).mesh.get_aabb()
		ab = b if first else ab.merge(b)
		first = false
	if first or ab.size.y > 2.6 or ab.position.y > 0.3:
		return
	if _blob_mesh == null:
		_blob_mesh = QuadMesh.new()
		_blob_mesh.orientation = PlaneMesh.FACE_Y
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/world/blob.gdshader")
		_blob_mesh.material = mat
	var q := MeshInstance3D.new()
	q.mesh = _blob_mesh
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.visibility_range_end = minf(vis, 45.0)
	var c := ab.get_center()
	q.transform = Transform3D(Basis().scaled(Vector3(ab.size.x * 1.35 + 0.2, 1.0, ab.size.z * 1.35 + 0.2)), Vector3(c.x, ab.position.y + 0.015, c.z))
	inst.add_child(q)


## Hangs a ceiling fixture so the top of its bounds touches `ceiling_point` (minus `drop`).
static func hang(parent: Node, id: String, ceiling_point: Vector3, drop: float) -> Node3D:
	var inst := place(parent, id, xf(ceiling_point), "box", 60.0)
	var top := -1e9
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is QuadMesh:
			continue
		var b: AABB = _rel(inst, mi) * mi.mesh.get_aabb()
		top = maxf(top, b.end.y)
	if top > -1e8:
		inst.position.y -= top + 0.01 + drop
	return inst


static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = n
	while cur != root and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static var _rocks: Array = []
static var _rock_shapes: Array = []
static var _rock_mat: Material
static var _barrier: ArrayMesh


## Low-poly displaced boulder (4 shared variants) with rock PBR + convex collider.
static func rock(parent: Node, t: Transform3D, variant: int) -> void:
	if _rocks.is_empty():
		_rock_mat = WorldGeo.tri("rock", 0.6, Color(0.78, 0.76, 0.72), 0.25)
		var n := FastNoiseLite.new()
		n.frequency = 1.3
		for k in 4:
			n.seed = 31 + k
			var sm := SphereMesh.new()
			sm.radius = 0.5
			sm.height = 1.0
			sm.radial_segments = 12
			sm.rings = 7
			var arr := sm.get_mesh_arrays()
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in v.size():
				var p := v[i]
				var d := 1.0 + n.get_noise_3dv(p * 2.0) * 0.35 + n.get_noise_3dv(p * 6.0) * 0.08
				p *= d
				p.y = maxf(p.y * 0.7, -0.12)
				v[i] = p
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for i in idx:
				st.add_vertex(v[i])
			st.index()
			st.generate_normals()
			st.set_material(_rock_mat)
			var m := st.commit()
			_rocks.append(m)
			_rock_shapes.append(m.create_convex_shape(true, false))
	var mi := MeshInstance3D.new()
	mi.mesh = _rocks[variant % 4]
	mi.transform = t
	mi.visibility_range_end = 120.0
	parent.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = _rock_shapes[variant % 4]
	body.add_child(cs)
	mi.add_child(body)


## Procedural concrete jersey barrier (2 m long) with a box collider.
static func barrier(parent: Node, t: Transform3D) -> void:
	if _barrier == null:
		var prof := [Vector2(-0.3, 0), Vector2(0.3, 0), Vector2(0.3, 0.08), Vector2(0.2, 0.3), Vector2(0.08, 0.81), Vector2(-0.08, 0.81), Vector2(-0.2, 0.3), Vector2(-0.3, 0.08)]
		var L := 1.0
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in prof.size():
			var a: Vector2 = prof[i]
			var b: Vector2 = prof[(i + 1) % prof.size()]
			var a0 := Vector3(a.x, a.y, -L)
			var b0 := Vector3(b.x, b.y, -L)
			var a1 := Vector3(a.x, a.y, L)
			var b1 := Vector3(b.x, b.y, L)
			for q in [a0, b1, b0, a0, a1, b1]:
				st.add_vertex(q)
		for i in range(1, prof.size() - 1):
			for q in [Vector3(prof[0].x, prof[0].y, L), Vector3(prof[i + 1].x, prof[i + 1].y, L), Vector3(prof[i].x, prof[i].y, L)]:
				st.add_vertex(q)
			for q in [Vector3(prof[0].x, prof[0].y, -L), Vector3(prof[i].x, prof[i].y, -L), Vector3(prof[i + 1].x, prof[i + 1].y, -L)]:
				st.add_vertex(q)
		st.generate_normals()
		st.set_material(WorldGeo.tri("concrete_smooth", 0.5, Color(0.85, 0.84, 0.8), 0.5))
		_barrier = st.commit()
	var mi := MeshInstance3D.new()
	mi.mesh = _barrier
	mi.transform = t
	mi.visibility_range_end = 150.0
	parent.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.5, 0.81, 2.0)
	cs.shape = bs
	cs.position = Vector3(0, 0.405, 0)
	body.add_child(cs)
	mi.add_child(body)


static func xf(pos: Vector3, yaw := 0.0, s := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), pos)


# ---------------------------------------------------------------- park
var terrain: WorldTerrain
var keepout: Array = []
var taken: Array = []  # Vector3(x, z, radius) of placed props, so nothing overlaps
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
				if _free(p, 1.5) and _claim(p, 0.8):
					place(root, "street_lamp_01", xf(_ground(p.x, p.y) - Vector3(0, 0.05, 0), atan2(nrm.x, nrm.y) * side), "convex", 80.0)
			if dist > next_bench:
				next_bench += bench_every + rng.randf_range(-6, 6)
				var p := pts[k] - nrm * 2.1 * side
				if _free(p, 2.0) and _claim(p, 1.2):
					var yaw := atan2(-nrm.x * side, -nrm.y * side)
					place(root, "painted_wooden_bench", xf(_ground(p.x, p.y), yaw))
					var bp := p + dir * 1.7
					if _claim(bp, 0.45):
						place(root, "metal_trash_can", xf(_ground(bp.x, bp.y), rng.randf() * TAU), "convex", 60.0)
				side = -side


## Reserves a circle for a prop; false if it would overlap one already placed.
func _claim(p: Vector2, r: float) -> bool:
	for t in taken:
		if Vector2(t.x, t.y).distance_to(p) < t.z + r:
			return false
	taken.append(Vector3(p.x, p.y, r))
	return true


func _free(p: Vector2, r: float) -> bool:
	# Not on a path / plaza and not in the pond or inside buildings.
	var s := terrain.splat_at(p.x, p.y)
	if s.r > 0.3 or s.g > 0.3:
		return false
	if WorldTerrain.pond_d(p.x, p.y) < 1.25:
		return false
	if Rect2(-47, -41, 34, 22).grow(r).has_point(p) or Rect2(14, -37, 28, 18).grow(r).has_point(p):
		return false
	return not WorldCourse.blocked(keepout, p, r)


func _pond_rocks(root: Node3D) -> void:
	for k in 22:
		var a := TAU * k / 22.0 + rng.randf_range(-0.1, 0.1)
		var e := Vector2(cos(a) * WorldTerrain.POND_R.x, sin(a) * WorldTerrain.POND_R.y).rotated(WorldTerrain.POND_ROT) * rng.randf_range(0.98, 1.08) + WorldTerrain.POND_C
		var s := rng.randf_range(0.35, 1.1)
		var b := Basis(Vector3(rng.randf(), rng.randf(), rng.randf()).normalized(), rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.5, 0.8), s))
		rock(root, Transform3D(b, _ground(e.x, e.y) - Vector3(0, 0.1 * s, 0)), k)
	for k in 10:
		var a := rng.randf() * TAU
		var e := Vector2(cos(a) * WorldTerrain.POND_R.x, sin(a) * WorldTerrain.POND_R.y).rotated(WorldTerrain.POND_ROT) * rng.randf_range(1.08, 1.2) + WorldTerrain.POND_C
		if not _claim(e, 0.8):
			continue
		place(root, "fern_02", xf(_ground(e.x, e.y), rng.randf() * TAU, rng.randf_range(0.9, 1.4)), "", 50.0)


func _scatter(root: Node3D) -> void:
	# Shrub groups, stumps, boulders across the lawns.
	var placed := 0
	var tries := 0
	while placed < 34 and tries < 600:
		tries += 1
		var p := Vector2(rng.randf_range(-115, 115), rng.randf_range(-115, 115))
		if not _free(p, 3.0) or p.distance_to(Vector2(0, 40)) < 18 or Rect2(18, 10, 28, 24).has_point(p):
			continue
		var r := rng.randf()
		var g := _ground(p.x, p.y)
		if not _claim(p, 1.6):
			continue
		if r < 0.45:
			var n := rng.randi_range(1, 3)
			for k in n:
				var o := Vector2(rng.randf_range(-1.8, 1.8), rng.randf_range(-1.8, 1.8))
				if not _claim(p + o, 0.9):
					continue
				place(root, "shrub_03", xf(_ground(p.x + o.x, p.y + o.y), rng.randf() * TAU, rng.randf_range(0.8, 1.3)), "box", 60.0)
		elif r < 0.75:
			place(root, "tree_stump_01", xf(g - Vector3(0, 0.05, 0), rng.randf() * TAU, rng.randf_range(0.9, 1.3)), "convex", 50.0)
		elif r < 0.9:
			var s := rng.randf_range(0.6, 1.6)
			rock(root, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * 0.8, s) * 1.4), g - Vector3(0, 0.1 * s, 0)), placed)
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
	place(root, "fire_hydrant", xf(_ground(9, -6), 0.4), "box", 40.0)
	# Flower beds and shrub borders near the plaza, pavilion and pond.
	for bed in [Vector2(-8, -2), Vector2(9, -2), Vector2(12, -38), Vector2(44, -24), Vector2(-24, 8), Vector2(6, 26)]:
		for k in 9:
			var o := Vector2((k % 3 - 1) * 1.6 + rng.randf_range(-0.2, 0.2), (k / 3 - 1) * 1.05 + rng.randf_range(-0.1, 0.1))
			var q: Vector2 = bed + o
			if not _claim(q, 0.3):
				continue
			place(root, "flower_empodium", xf(_ground(q.x, q.y), rng.randf() * TAU, rng.randf_range(0.8, 1.1)), "", 45.0)
		for k in 3:
			var q: Vector2 = bed + Vector2(-3.0 + k * 3.0 + rng.randf_range(-0.4, 0.4), (-2.7 if k % 2 == 0 else 2.7))
			if not _claim(q, 0.9):
				continue
			place(root, "shrub_03", xf(_ground(q.x, q.y), rng.randf() * TAU, rng.randf_range(0.8, 1.1)), "box", 60.0)
	for sb in [Vector2(14, -37.5), Vector2(20, -38), Vector2(36, -38), Vector2(42, -33), Vector2(42, -22), Vector2(-49, -18), Vector2(-12, -26)]:
		if not _claim(sb, 0.9):
			continue
		place(root, "shrub_03", xf(_ground(sb.x, sb.y), rng.randf() * TAU, rng.randf_range(0.9, 1.25)), "box", 60.0)
	# Benches looking over the pond.
	for k in 3:
		var a := deg_to_rad(-40.0 + k * 35.0)
		var e := Vector2(cos(a) * WorldTerrain.POND_R.x, sin(a) * WorldTerrain.POND_R.y).rotated(WorldTerrain.POND_ROT) * 1.33 + WorldTerrain.POND_C
		var to := (WorldTerrain.POND_C - e).normalized()
		if not _claim(e, 1.2):
			continue
		place(root, "painted_wooden_bench", xf(_ground(e.x, e.y), atan2(to.x, to.y)), "convex", 90.0)
		var bn := e + Vector2(-to.y, to.x) * 1.7
		if not _claim(bn, 0.45):
			continue
		place(root, "metal_trash_can", xf(_ground(bn.x, bn.y), rng.randf() * TAU), "convex", 60.0)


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
		barrier(root, xf(c + Vector3(-2.5 + (k % 2) * 5.0, 0.05, -1.5 + (k / 2) * 3.0), PI * 0.5))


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
