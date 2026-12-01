class_name WorldDecor
extends RefCounted
## Cheap detail: pond reflection probe, shoreline reeds, graffiti decals on the bando,
## window sills and parapet coping. (GPU particles caused late frames on this GPU: left out.)

var terrain: WorldTerrain
var rng := RandomNumberGenerator.new()


func build(world: Node3D, t: WorldTerrain, tree_spots: Array) -> void:
	terrain = t
	rng.seed = 77
	var root := Node3D.new()
	root.name = "Decor"
	world.add_child(root)
	_pond_probe(root)
	_reeds(root)
	_graffiti(root)
	_bando_trims(root)


func _pond_probe(root: Node3D) -> void:
	# Static capture over the pond so the water reflects the trees/buildings at every preset.
	var p := ReflectionProbe.new()
	p.name = "PondProbe"
	p.position = Vector3(WorldTerrain.POND_C.x, 2.5, WorldTerrain.POND_C.y)
	p.size = Vector3(44, 14, 34)
	p.origin_offset = Vector3(0, -1.5, 0)
	p.box_projection = false
	p.update_mode = ReflectionProbe.UPDATE_ONCE
	p.max_distance = 140.0
	p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	root.add_child(p)


func _reeds(root: Node3D) -> void:
	# Clumps of reeds/rushes in the shallow margin, one MultiMesh.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 9
	for k in 9:
		var yaw := r.randf() * TAU
		var side := Vector3(cos(yaw), 0, sin(yaw)) * r.randf_range(0.012, 0.02)
		var base := Vector3(r.randf_range(-0.25, 0.25), 0, r.randf_range(-0.25, 0.25))
		var h := r.randf_range(0.9, 1.6)
		var lean := Vector3(r.randf_range(-0.2, 0.2), 0, r.randf_range(-0.2, 0.2))
		var tip := base + Vector3(0, h, 0) + lean
		var mid := base + Vector3(0, h * 0.55, 0) + lean * 0.3
		var c0 := Color(0.16, 0.2, 0.08)
		var c1 := Color(0.36, 0.36, 0.18)
		for tri in [[base - side, base + side, mid + side * 0.7], [base - side, mid + side * 0.7, mid - side * 0.7], [mid - side * 0.7, mid + side * 0.7, tip]]:
			for v in tri:
				st.set_color(c0.lerp(c1, clampf(v.y / h, 0.0, 1.0)))
				st.set_normal(Vector3(side.z, 0.4, -side.x).normalized())
				st.add_vertex(v)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.8
	st.set_material(mat)
	var mesh := st.commit()
	var xfs := []
	for k in 140:
		var a := r.randf() * TAU
		var e := Vector2(cos(a) * WorldTerrain.POND_R.x, sin(a) * WorldTerrain.POND_R.y).rotated(WorldTerrain.POND_ROT) * r.randf_range(0.9, 1.02) + WorldTerrain.POND_C
		var g := terrain.height_at(e.x, e.y)
		if g > WorldTerrain.WATER_LEVEL + 0.25 or g < WorldTerrain.WATER_LEVEL - 0.6:
			continue
		xfs.append(Transform3D(Basis(Vector3.UP, r.randf() * TAU).scaled(Vector3.ONE * r.randf_range(0.7, 1.2)), Vector3(e.x, g, e.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Reeds"
	mi.multimesh = mm
	mi.visibility_range_end = 70.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


func _tag_texture(seed: int) -> ImageTexture:
	# Procedural spray-paint tag: a few thick looping strokes with an outline and drips.
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var r := RandomNumberGenerator.new()
	r.seed = seed
	var palette := [Color(0.85, 0.15, 0.2), Color(0.1, 0.55, 0.85), Color(0.95, 0.75, 0.1), Color(0.2, 0.75, 0.35), Color(0.9, 0.9, 0.9), Color(0.6, 0.2, 0.7)]
	var fill: Color = palette[r.randi() % palette.size()]
	var outline := Color(0.05, 0.05, 0.05) if fill.v > 0.5 else Color(0.95, 0.95, 0.95)
	var strokes := []
	var x := 24.0
	while x < w - 30:
		var pts := []
		var cx := x
		var cy := r.randf_range(40, 80)
		for k in 14:
			var t := k / 13.0
			pts.append(Vector2(cx + sin(t * TAU * r.randf_range(0.8, 1.6)) * r.randf_range(8, 18) + t * 22.0, cy + cos(t * TAU * r.randf_range(0.6, 1.2)) * r.randf_range(14, 30)))
		strokes.append(pts)
		x += r.randf_range(30, 46)
	for pass_i in 2:
		var rad := 9.0 if pass_i == 0 else 6.0
		var col: Color = outline if pass_i == 0 else fill
		for pts in strokes:
			for k in pts.size() - 1:
				var a: Vector2 = pts[k]
				var b: Vector2 = pts[k + 1]
				var n := int(a.distance_to(b) / 2.0) + 1
				for s in n:
					var p := a.lerp(b, float(s) / n)
					# Rounded nib from two overlapping rects (fill_rect is far cheaper than per-pixel).
					var ri := int(rad)
					var c := Color(col.r, col.g, col.b, 0.92)
					img.fill_rect(Rect2i(int(p.x) - ri, int(p.y) - ri / 2, ri * 2, ri), c)
					img.fill_rect(Rect2i(int(p.x) - ri / 2, int(p.y) - ri, ri, ri * 2), c)
	# Drips.
	for k in 6:
		var px := r.randi_range(30, w - 30)
		var py := r.randi_range(60, 90)
		for d in r.randi_range(8, 30):
			if py + d < h:
				img.set_pixel(px, py + d, Color(fill.r, fill.g, fill.b, 0.8))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _graffiti(root: Node3D) -> void:
	# Decals projected onto bando walls (outer faces at z=-21, z=-39, x=-15, x=-45).
	var tags := [_tag_texture(1), _tag_texture(2), _tag_texture(3)]
	var spots := [
		[Vector3(-41.0, 1.6, -20.85), Vector3.BACK], [Vector3(-30.0, 1.4, -20.85), Vector3.BACK],
		[Vector3(-17.5, 5.0, -20.85), Vector3.BACK], [Vector3(-14.85, 1.5, -25.0), Vector3.RIGHT],
		[Vector3(-14.85, 1.6, -36.0), Vector3.RIGHT], [Vector3(-27.0, 1.5, -39.15), Vector3.FORWARD],
		[Vector3(-45.15, 1.5, -30.0), Vector3.LEFT], [Vector3(-28.0, 5.0, -36.0), Vector3.FORWARD],
		[Vector3(-35.0, 1.4, -33.3), Vector3.BACK],
	]
	for i in spots.size():
		var d := Decal.new()
		var n: Vector3 = spots[i][1]
		d.texture_albedo = tags[i % tags.size()]
		d.size = Vector3(rng.randf_range(2.8, 4.2), 0.6, rng.randf_range(1.3, 1.9))
		# Decal projects along its local -Y: point -Y into the wall.
		var y := -n
		var x := Vector3.UP.cross(y).normalized() if absf(y.y) < 0.9 else Vector3.RIGHT
		var z := x.cross(y)
		d.transform = Transform3D(Basis(x, y, z), spots[i][0])
		d.cull_mask = 1
		d.upper_fade = 0.1
		d.lower_fade = 0.1
		d.albedo_mix = 0.9
		d.distance_fade_enabled = true
		d.distance_fade_begin = 50.0
		d.distance_fade_length = 15.0
		root.add_child(d)


func _bando_trims(root: Node3D) -> void:
	# Projecting window sills and a parapet coping so the shell doesn't read as plain boxes.
	var b := WorldGeo.Batch.new()
	var conc := WorldGeo.tri("concrete_smooth", 0.35, Color(0.66, 0.64, 0.6), 0.5)
	var fh := 3.6
	for f in 3:
		var y := f * fh + 0.95
		for bay in 6:
			var cx := -45.0 + 2.5 + bay * 5.0
			var skip_front := f == 0 and (bay == 1 or bay == 4)
			if not skip_front:
				b.box(Vector3(cx, y - 0.05, -20.8), Vector3(3.0, 0.1, 0.25), conc, false)
			if not (f == 0 and bay == 2):
				b.box(Vector3(cx, y - 0.05, -39.2), Vector3(3.0, 0.1, 0.25), conc, false)
		for bay in 3:
			var cz := -39.0 + 3.0 + bay * 6.0
			if not (f == 1 and bay == 1):
				b.box(Vector3(-14.8, y - 0.05, cz), Vector3(0.25, 0.1, 2.8), conc, false)
			b.box(Vector3(-45.2, y - 0.05, cz), Vector3(0.25, 0.1, 2.8), conc, false)
	# Parapet coping and floor-line bands.
	var top := 3 * fh + 1.0
	b.box(Vector3(-30, top + 0.04, -21.0), Vector3(30.3, 0.08, 0.42), conc, false)
	b.box(Vector3(-30, top + 0.04, -39.0), Vector3(30.3, 0.08, 0.42), conc, false)
	b.box(Vector3(-15.0, top + 0.04, -30), Vector3(0.42, 0.08, 18.3), conc, false)
	b.box(Vector3(-45.0, top + 0.04, -30), Vector3(0.42, 0.08, 18.3), conc, false)
	b.cast_shadows = false
	b.build(root, "BandoTrims")
