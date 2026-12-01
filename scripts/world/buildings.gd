class_name WorldBuildings
extends RefCounted
## Building A: abandoned 3-storey concrete "bando". Building B: glass park pavilion / cafe.

const FH := 3.6  # bando storey height

var rng := RandomNumberGenerator.new()


func build(world: Node3D) -> void:
	rng.seed = 7
	_bando(world)
	_pavilion(world)


# ================================================================= BANDO
# Footprint x [-45, -15], z [-39, -21]; front (z = -21) faces the spawn lawn.
func _bando(world: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Bando"
	world.add_child(root)
	var b := WorldGeo.Batch.new()
	var wall := WorldGeo.tri("concrete_raw", 0.28, Color(0.95, 0.93, 0.9), 0.75)
	var slabm := WorldGeo.tri("concrete_raw", 0.22, Color(0.3, 0.29, 0.27), 0.85)
	slabm.set_shader_parameter("puddles", 1.0)
	slabm.set_shader_parameter("specular", 0.12)
	var block := WorldGeo.tri("concrete_smooth", 0.4, Color(0.78, 0.76, 0.72), 0.35)
	var x0 := -45.0
	var x1 := -15.0
	var z0 := -39.0
	var z1 := -21.0
	var t := 0.3
	var top := FH * 3 + 1.0  # parapet
	# Ground slab.
	b.box(Vector3(-30, -0.12, -30), Vector3(30.6, 0.3, 18.6), slabm)
	# --- Facade openings, per storey.
	var front := []
	var back := []
	var east := []
	var west := []
	for f in 3:
		var y := f * FH
		for bay in 6:
			var cx := x0 + 2.5 + bay * 5.0
			if f == 0 and bay == 1:
				front.append([cx - 1.6, cx + 1.6, y + 0.0, y + 3.1])  # roller shutter door
			elif f == 0 and bay == 4:
				front.append([cx - 2.3, cx + 2.3, y + 0.0, y + 3.3])  # loading door, fully open
			else:
				front.append([cx - 1.4, cx + 1.4, y + 0.95, y + 2.95])
			if f == 0 and bay == 2:
				back.append([cx - 2.2, cx + 1.9, y + 0.0, y + 2.9])  # broken-through wall
			else:
				back.append([cx - 1.4, cx + 1.4, y + 0.95, y + 2.95])
		for bay in 3:
			var cz := z0 + 3.0 + bay * 6.0
			if f == 1 and bay == 1:
				east.append([cz - 2.4, cz + 2.1, y + 0.4, y + 3.2])  # broken section
			else:
				east.append([cz - 1.3, cz + 1.3, y + 0.95, y + 2.95])
			west.append([cz - 1.3, cz + 1.3, y + 0.95, y + 2.95])
	WorldGeo.wall(b, "x", z1 - t * 0.5, x0, x1, 0.0, top, t, wall, front)
	WorldGeo.wall(b, "x", z0 + t * 0.5, x0, x1, 0.0, top, t, wall, back)
	WorldGeo.wall(b, "z", x1 - t * 0.5, z0 + t, z1 - t, 0.0, top, t, wall, east)
	WorldGeo.wall(b, "z", x0 + t * 0.5, z0 + t, z1 - t, 0.0, top, t, wall, west)
	# --- Slabs with stair holes and collapses.
	var inner := Rect2(x0 + t, z0 + t, (x1 - x0) - 2 * t, (z1 - z0) - 2 * t)
	var stair_a := Rect2(-43.9, -38.7, 5.4, 1.8)  # over flights 0 and 2
	var stair_b := Rect2(-44.7, -36.9, 6.2, 1.8)  # over flight 1
	var holes := {
		1: [stair_a, Rect2(-30.5, -31.0, 4.0, 3.6)],
		2: [stair_b, Rect2(-22.5, -34.0, 3.2, 3.8)],
		3: [stair_a, Rect2(-34.0, -26.5, 3.0, 2.6)],
	}
	for f in [1, 2, 3]:
		WorldGeo.slab(b, inner, f * FH, 0.3, slabm, holes[f])
	# Broken slab pieces hanging into the collapse holes + rubble below.
	_slab_debris(b, holes[1][1], FH, slabm, block)
	_slab_debris(b, holes[2][1], FH * 2, slabm, block)
	_slab_debris(b, holes[3][1], FH * 3, slabm, block)
	_rubble(b, Vector3(-37.5, 0, -41.2), 1.3, block)  # outside the back wall, clear of the breach
	_rubble(b, Vector3(-32.6, 0, -38.2), 1.6, block)
	# --- Columns.
	for f in 3:
		for i in range(1, 6):
			for j in range(1, 3):
				var cx := x0 + i * 5.0
				var cz := z0 + j * 6.0
				b.box(Vector3(cx, f * FH + FH * 0.5 - 0.15, cz), Vector3(0.45, FH - 0.3, 0.45), wall)
	# --- Open stair flights (switchback stacked).
	WorldGeo.stairs(b, Vector3(-38.6, 0, -37.8), Vector3(-1, 0, 0), 1.6, FH, 20, block)
	WorldGeo.stairs(b, Vector3(-44.6, FH, -36.0), Vector3(1, 0, 0), 1.6, FH, 20, block)
	WorldGeo.stairs(b, Vector3(-38.6, FH * 2, -37.8), Vector3(-1, 0, 0), 1.6, FH, 20, block)
	# Landings at the top of each flight's far end are the slab itself; low stub walls by stairs.
	b.box(Vector3(-41.6, FH + 0.5, -36.95), Vector3(5.5, 1.0, 0.15), block)
	# --- Interior partitions (block walls with doorways) on floor 1.
	WorldGeo.wall(b, "z", -25.0, z0 + t, z1 - t, FH, FH * 2 - 0.3, 0.2, block, [[-33.5, -31.0, FH, FH + 2.2], [-27.5, -24.5, FH, FH + 2.4]])
	WorldGeo.wall(b, "x", -27.0, -34.8, -25.1, 0.0, FH - 0.3, 0.2, block, [[-31.0, -28.6, 0.0, 2.3]])
	# Roller shutter (partly open: bottom 1.5 m free) inside the front opening of bay 1.
	var shutter := WorldGeo.flat(Color(0.42, 0.44, 0.45), 0.55, 0.7)
	var rust := WorldGeo.flat(Color(0.35, 0.2, 0.12), 0.85, 0.3)
	var sx := x0 + 7.5
	for k in 16:
		var y := 1.55 + k * 0.1
		b.box(Vector3(sx, y, z1 - 0.38), Vector3(3.2, 0.09, 0.05 if k % 2 == 0 else 0.07), shutter if k > 2 else rust, false)
	b.box(Vector3(sx, 2.35, z1 - 0.38), Vector3(3.2, 1.6, 0.12), shutter, true)  # solid collider
	b.box(Vector3(sx, 3.25, z1 - 0.45), Vector3(3.4, 0.35, 0.35), shutter)  # roll housing
	# Pallets.
	var wood := WorldGeo.tri("woodfloor", 0.9, Color(0.72, 0.6, 0.45), 0.5, 0.15)
	for p in [Vector3(-40, 0, -24.5), Vector3(-40.3, 0.15, -24.3), Vector3(-19, 0, -27), Vector3(-26, FH, -36), Vector3(-36, FH * 2, -28)]:
		_pallet(b, p, rng.randf_range(-0.4, 0.4), wood)
	b.build(root, "Shell")

	# --- Props / debris.
	var debris := [
		["Barrel_01", Vector3(-43, 0, -23), "convex"], ["Barrel_01", Vector3(-42.2, 0, -23.4), "convex"],
		["Barrel_01", Vector3(-17.5, 0, -33), "convex"], ["Barrel_01", Vector3(-23, FH, -24), "convex"],
		["Barrel_01", Vector3(-40, FH * 2, -34), "convex"], ["Barrel_01", Vector3(-17.5, FH * 2, -24), "convex"],
		["wooden_crate_01", Vector3(-37.0, 0, -30.6), "box"], ["wooden_crate_01", Vector3(-36.6, 0, -29.5), "box"],
		["wooden_crate_01", Vector3(-21, FH, -37), "box"], ["wooden_crate_01", Vector3(-30, FH * 2, -37.5), "box"],
		["plastic_crate_01", Vector3(-19, 0, -23), "box"], ["plastic_crate_01", Vector3(-27, FH, -22.5), "box"],
		["plastic_crate_01", Vector3(-44, FH * 2, -23), "box"], ["WetFloorSign_01", Vector3(-33, 0, -23), "box"],
	]
	for d in debris:
		WorldProps.place(root, d[0], WorldProps.xf(d[1] + Vector3(0, 0.03, 0), rng.randf() * TAU), d[2])
	for k in 14:
		var f := k % 3
		var p := Vector3(rng.randf_range(-44, -16), f * FH + 0.03, rng.randf_range(-38, -22))
		if Rect2(-44.8, -38.8, 6.5, 3.8).has_point(Vector2(p.x, p.z)) or _near_structure(p, f):
			continue
		WorldProps.place(root, "trashbag", WorldProps.xf(p, rng.randf() * TAU, rng.randf_range(0.8, 1.1)), "box")
	# Concrete barriers + fence outside, a classic gap to thread.
	for k in 5:
		WorldProps.barrier(root, WorldProps.xf(Vector3(-41 + k * 2.6 + (3.0 if k > 2 else 0.0), 0.0, -14.5), PI * 0.5))
	_chainlink(root, Vector3(-46.5, 0, -12.0), Vector3(-46.5, 0, -40.5))
	_chainlink(root, Vector3(-13.0, 0, -42.0), Vector3(-46.5, 0, -42.0))
	# --- Lights: dim hanging industrial lamps, one per bay group per floor.
	for f in 3:
		for lx in [-37.5, -32.5, -23.5]:
			var lz := -29.5
			var ceiling := (f + 1) * FH - 0.3
			WorldProps.hang(root, "hanging_industrial_lamp", Vector3(lx, ceiling, lz), 0.9)
			var l := OmniLight3D.new()
			l.position = Vector3(lx, ceiling - 1.05, lz)
			l.light_color = Color(1.0, 0.78, 0.5)
			l.light_energy = 0.9
			l.omni_range = 7.5
			l.omni_attenuation = 1.2
			l.light_bake_mode = Light3D.BAKE_DYNAMIC
			root.add_child(l)
	for f in 3:
		var probe := ReflectionProbe.new()
		probe.position = Vector3(-30, f * FH + 1.6, -30)
		probe.size = Vector3(29.4, FH, 17.4)
		probe.box_projection = true
		probe.interior = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = Color(0.55, 0.52, 0.48)
		probe.ambient_color_energy = 0.5
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		root.add_child(probe)


## True if a floor-level point is within 0.7 m of a column, partition wall or slab hole.
func _near_structure(p: Vector3, f: int) -> bool:
	var cx := fposmod(p.x + 45.0, 5.0)
	var cz := fposmod(p.z + 39.0, 6.0)
	if (cx < 0.7 or cx > 4.3) and (cz < 0.7 or cz > 5.3):
		return true
	if f == 0 and absf(p.z + 27.0) < 0.7 and p.x > -35.5 and p.x < -24.5:
		return true
	if f == 1 and absf(p.x + 25.0) < 0.7:
		return true
	for h in [Rect2(-31.5, -32.0, 6.0, 5.6), Rect2(-23.5, -35.0, 5.2, 5.8), Rect2(-35.0, -27.5, 5.0, 4.6)]:
		if h.has_point(Vector2(p.x, p.z)):
			return true
	return false


func _slab_debris(b: WorldGeo.Batch, hole: Rect2, y_top: float, slabm: Material, block: Material) -> void:
	# Collapsed slab: one piece hinged down from the +x edge, jagged chunks along the other
	# edges, rebar poking out of the broken concrete, rubble heaped on the floor below.
	var t := 0.3
	var ang := deg_to_rad(rng.randf_range(32, 42))
	var len := hole.size.x * 0.75
	var hinge := Vector3(hole.end.x, y_top - t * 0.5, hole.get_center().y)
	var basis := Basis(Vector3(0, 0, 1), ang)
	b.box(hinge + basis * Vector3(-len * 0.5, 0, 0), Vector3(len, t, hole.size.y * 0.8), slabm, true, basis)
	var steel := WorldGeo.flat(Color(0.28, 0.17, 0.11), 0.75, 0.5)
	var edges := [
		[Vector3(hole.position.x, 0, hole.position.y), Vector3(1, 0, 0), hole.size.x, Vector3(0, 0, 1)],
		[Vector3(hole.position.x, 0, hole.end.y), Vector3(1, 0, 0), hole.size.x, Vector3(0, 0, -1)],
		[Vector3(hole.position.x, 0, hole.position.y), Vector3(0, 0, 1), hole.size.y, Vector3(1, 0, 0)],
	]
	for e in edges:
		var o: Vector3 = e[0]
		var along: Vector3 = e[1]
		var inward: Vector3 = e[3]
		var d := 0.0
		while d < e[2] - 0.2:
			var w := rng.randf_range(0.25, 0.7)
			var stick := rng.randf_range(0.05, 0.4)
			var c: Vector3 = o + along * (d + w * 0.5) + inward * (stick * 0.5 - 0.05)
			var drop := rng.randf_range(0.0, 0.08)
			var bb := Basis(Vector3.UP, rng.randf_range(-0.25, 0.25))
			b.box(Vector3(c.x, y_top - t * 0.5 - drop, c.z), Vector3(w, t - drop * 0.5, stick + 0.1) if along.x != 0.0 else Vector3(stick + 0.1, t - drop * 0.5, w), slabm, false, bb)
			d += w * rng.randf_range(0.7, 1.0)
		var r := 0.15
		while r < e[2]:
			var len_r := rng.randf_range(0.25, 0.8)
			var tilt := Basis(along, deg_to_rad(rng.randf_range(5, 35)) * (1.0 if inward.x + inward.z > 0 else -1.0))
			var dir_r: Vector3 = (tilt * inward).normalized()
			var p0: Vector3 = o + along * r + Vector3(0, y_top - 0.08, 0)
			var bb := Basis(dir_r.cross(Vector3.UP).normalized(), Vector3.UP, dir_r) if absf(dir_r.y) < 0.99 else Basis()
			b.box(p0 + dir_r * len_r * 0.5, Vector3(0.022, 0.022, len_r), steel, false, Basis.looking_at(-dir_r))
			r += rng.randf_range(0.2, 0.35)
	_rubble(b, Vector3(hole.get_center().x, y_top - FH, hole.get_center().y), minf(hole.size.x, hole.size.y) * 0.45, slabm)


func _rubble(b: WorldGeo.Batch, at: Vector3, radius: float, mat: Material) -> void:
	for k in 26:
		var o := Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		var fall := 1.0 - o.length() * 0.6
		var sz := rng.randf_range(0.12, 0.5) * radius * fall
		var basis := Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(), rng.randf_range(0.0, 0.35))
		var h := sz * rng.randf_range(0.3, 0.6)
		b.box(at + Vector3(o.x, 0, o.y) * radius + Vector3(0, h * 0.4 + 0.02, 0), Vector3(sz, h, sz * rng.randf_range(0.6, 1.2)), mat, sz > 0.35, basis)


func _pallet(b: WorldGeo.Batch, p: Vector3, yaw: float, mat: Material) -> void:
	# EUR pallet 1.2 x 0.8 x 0.144: bottom boards, 9 blocks, stringer boards, 5 top deck boards.
	var basis := Basis(Vector3.UP, yaw)
	for x in [-0.5, 0.0, 0.5]:
		b.box(p + basis * Vector3(x, 0.011, 0), Vector3(0.1, 0.022, 1.2), mat, false, basis)
		for z in [-0.53, 0.0, 0.53]:
			b.box(p + basis * Vector3(x, 0.022 + 0.039, z), Vector3(0.1, 0.078, 0.14), mat, false, basis)
	for z in [-0.53, 0.0, 0.53]:
		b.box(p + basis * Vector3(0, 0.1 + 0.011, z), Vector3(0.8, 0.022, 0.14), mat, false, basis)
	for k in 5:
		var w := 0.145 if k % 2 == 0 else 0.1
		b.box(p + basis * Vector3(-0.35 + k * 0.175, 0.122 + 0.011, 0), Vector3(w, 0.022, 1.2), mat, false, basis)
	b.shapes.append([Transform3D(basis, p + Vector3(0, 0.072, 0)), Vector3(0.8, 0.144, 1.2)])


func _chainlink(root: Node3D, a: Vector3, c: Vector3) -> void:
	var b := WorldGeo.Batch.new()
	var steel := WorldGeo.flat(Color(0.55, 0.56, 0.56), 0.45, 0.85)
	var len := a.distance_to(c)
	var dir := (c - a) / len
	var n := int(ceil(len / 3.0))
	for k in n + 1:
		var p := a + dir * (len * k / n)
		b.box(p + Vector3(0, 1.1, 0), Vector3(0.06, 2.2, 0.06), steel)
	var mid := (a + c) * 0.5
	var basis := Basis(Vector3.UP, atan2(-dir.z, dir.x))
	b.box(mid + Vector3(0, 2.15, 0), Vector3(len, 0.04, 0.04), steel, false, basis)
	# Collider for the mesh (thick, so the drone can't tunnel through).
	b.shapes.append([Transform3D(basis, mid + Vector3(0, 1.05, 0)), Vector3(len, 2.1, 0.25)])
	var built := b.build(root, "Fence")
	var mesh_mat := ShaderMaterial.new()
	mesh_mat.shader = preload("res://shaders/world/chainlink.gdshader")
	var qm := QuadMesh.new()
	qm.size = Vector2(len, 2.05)
	qm.material = mesh_mat
	var mi := MeshInstance3D.new()
	mi.mesh = qm
	mi.transform = Transform3D(basis, mid + Vector3(0, 1.08, 0))
	built.add_child(mi)


# ================================================================= PAVILION
# Footprint x [16, 40], z [-35, -21]. Ground 0..4.5, upper 4.5..8.7, roof slab top 8.7.
func _pavilion(world: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Pavilion"
	world.add_child(root)
	var b := WorldGeo.Batch.new()
	var glass_b := WorldGeo.Batch.new()
	glass_b.cast_shadows = false
	var plaster := WorldGeo.tri("plaster", 0.35, Color(0.64, 0.62, 0.59), 0.0)
	var conc := WorldGeo.tri("concrete_smooth", 0.25, Color(0.9, 0.89, 0.87), 0.12)
	var tiles := WorldGeo.tri("woodfloor", 0.45, Color(0.62, 0.52, 0.42), 0.0, 0.1)
	tiles.set_shader_parameter("specular", 0.2)
	var woodf := WorldGeo.tri("woodfloor", 0.4, Color(1, 1, 1), 0.0, -0.05)
	var alu := WorldGeo.flat(Color(0.12, 0.13, 0.14), 0.35, 0.8)
	var steel := WorldGeo.flat(Color(0.8, 0.8, 0.8), 0.25, 0.9)
	var oak := WorldGeo.tri("woodfloor", 0.6, Color(0.85, 0.75, 0.6), 0.0)
	var stone := WorldGeo.flat(Color(0.88, 0.87, 0.84), 0.15)
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.55, 0.68, 0.7, 0.16)
	glass.roughness = 0.04
	glass.metallic = 0.1
	glass.metallic_specular = 0.9
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var x0 := 16.0
	var x1 := 40.0
	var z0 := -35.0
	var z1 := -21.0
	var fy := 4.5
	var ry := 8.7
	# Floors.
	b.box(Vector3(28, -0.1, -28), Vector3(24.4, 0.3, 14.4), conc)
	b.box(Vector3(28, 0.06, -28), Vector3(23.6, 0.04, 13.6), tiles)
	var atrium := Rect2(19.0, -31.0, 10.0, 7.5)
	var stairh := Rect2(30.0, -34.7, 7.4, 1.6)
	WorldGeo.slab(b, Rect2(x0 + 0.2, z0 + 0.2, 23.6, 13.6), fy, 0.35, woodf, [atrium, stairh], plaster)
	# Roof with parapet.
	WorldGeo.slab(b, Rect2(x0, z0, 24.0, 14.0), ry, 0.4, conc, [], plaster)
	for e in [[Vector3(28, ry + 0.4, z1 - 0.1), Vector3(24, 0.8, 0.2)], [Vector3(28, ry + 0.4, z0 + 0.1), Vector3(24, 0.8, 0.2)], [Vector3(x0 + 0.1, ry + 0.4, -28), Vector3(0.2, 0.8, 14)], [Vector3(x1 - 0.1, ry + 0.4, -28), Vector3(0.2, 0.8, 14)]]:
		b.box(e[0], e[1], conc)
	# North wall: solid plaster with a strip of high windows, kitchen door.
	WorldGeo.wall(b, "x", z0 + 0.15, x0, x1, 0.0, ry, 0.3, plaster, [[20, 26, 5.6, 7.6], [30, 36, 5.6, 7.6], [17.5, 19.5, 0, 2.3]])
	for wx in [23.0, 33.0]:
		_glass_pane(b, glass_b, glass, alu, Vector3(wx, 6.6, z0 + 0.15), Vector3(6.0, 2.0, 0.02), true)
	# Glass facades: south (z1), east (x1), west (x0). Columns at corners.
	for cpos in [Vector3(x0 + 0.15, 0, z1 - 0.15), Vector3(x1 - 0.15, 0, z1 - 0.15), Vector3(x0 + 0.15, 0, z0 + 0.15), Vector3(x1 - 0.15, 0, z0 + 0.15)]:
		b.box(cpos + Vector3(0, ry * 0.5, 0), Vector3(0.3, ry, 0.3), conc)
	for wx in [22.0, 30.0, 34.0]:
		b.box(Vector3(wx, ry * 0.5, z1 - 0.15), Vector3(0.25, ry, 0.25), conc)
	# Slab edge band.
	b.box(Vector3(28, fy - 0.2, z1 - 0.15), Vector3(24, 0.5, 0.3), conc)
	b.box(Vector3(x1 - 0.15, fy - 0.2, -28), Vector3(0.3, 0.5, 14), conc)
	b.box(Vector3(x0 + 0.15, fy - 0.2, -28), Vector3(0.3, 0.5, 14), conc)
	# South facade: ground door x [24.5, 28.5]; upper balcony door x [30.5, 33.8].
	_facade(b, glass_b, glass, alu, "x", z1 - 0.15, x0 + 0.3, x1 - 0.3, 0.05, fy - 0.45, [[24.5, 28.5]])
	_facade(b, glass_b, glass, alu, "x", z1 - 0.15, x0 + 0.3, x1 - 0.3, fy + 0.05, ry - 0.4, [[30.3, 33.8]])
	# East facade: ground door z [-29.5, -26.0].
	_facade(b, glass_b, glass, alu, "z", x1 - 0.15, z0 + 0.3, z1 - 0.3, 0.05, fy - 0.45, [[-29.5, -26.0]])
	_facade(b, glass_b, glass, alu, "z", x1 - 0.15, z0 + 0.3, z1 - 0.3, fy + 0.05, ry - 0.4, [])
	_facade(b, glass_b, glass, alu, "z", x0 + 0.15, z0 + 0.3, z1 - 0.3, 0.05, fy - 0.45, [])
	_facade(b, glass_b, glass, alu, "z", x0 + 0.15, z0 + 0.3, z1 - 0.3, fy + 0.05, ry - 0.4, [])
	# Slid-open door leaves parked beside the openings (inside the facade line).
	_glass_pane(b, glass_b, glass, alu, Vector3(22.6, 1.6, z1 - 0.4), Vector3(2.0, 3.1, 0.03), true)
	_glass_pane(b, glass_b, glass, alu, Vector3(x1 - 0.4, 1.6, -31.3), Vector3(0.03, 3.1, 1.8), true)
	# Balcony.
	b.box(Vector3(32.0, fy - 0.15, z1 + 1.4), Vector3(6.0, 0.3, 2.8), conc)
	for r in [[Vector3(32.0, fy + 0.55, z1 + 2.75), Vector3(6.0, 1.1, 0.03)], [Vector3(29.05, fy + 0.55, z1 + 1.4), Vector3(0.03, 1.1, 2.8)], [Vector3(34.95, fy + 0.55, z1 + 1.4), Vector3(0.03, 1.1, 2.8)]]:
		_glass_pane(b, glass_b, glass, alu, r[0], r[1], true)
	b.box(Vector3(32.0, fy + 1.12, z1 + 2.75), Vector3(6.0, 0.05, 0.08), steel)
	# Atrium columns + gallery railing (glass balustrade with steel handrail).
	for c in [Vector2(19, -31), Vector2(29, -31), Vector2(19, -23.5), Vector2(29, -23.5)]:
		b.box(Vector3(c.x, fy * 0.5, c.y), Vector3(0.3, fy, 0.3), plaster)
	var rails := [
		[Vector3(24, fy + 0.5, -31.0), Vector3(10, 1.0, 0.03)],
		[Vector3(24, fy + 0.5, -23.5), Vector3(10, 1.0, 0.03)],
		[Vector3(19.0, fy + 0.5, -27.25), Vector3(0.03, 1.0, 7.5)],
		[Vector3(29.0, fy + 0.5, -25.4), Vector3(0.03, 1.0, 3.8)],  # leaves a gap toward the lounge
		[Vector3(33.7, fy + 0.5, -33.1), Vector3(7.4, 1.0, 0.03)],  # stair well
	]
	for r in rails:
		_glass_pane(b, glass_b, glass, alu, r[0], r[1], true)
		var hr: Vector3 = r[1]
		b.box(r[0] + Vector3(0, 0.52, 0), Vector3(maxf(hr.x, 0.06), 0.05, maxf(hr.z, 0.06)), steel)
	# Stairs up to the gallery along the north wall.
	WorldGeo.stairs(b, Vector3(37.3, 0.05, -33.9), Vector3(-1, 0, 0), 1.5, fy - 0.05, 25, oak)
	b.box(Vector3(33.7, 0.55, -33.1), Vector3(7.4, 0.04, 0.04), steel, false)
	# Café counter (north-east) with stone top and back bar.
	b.box(Vector3(35.0, 0.55, -30.6), Vector3(6.0, 1.05, 0.7), oak)
	b.box(Vector3(35.0, 1.1, -30.6), Vector3(6.2, 0.06, 0.85), stone)
	# Interior partition upstairs (behind the lounge) in plaster.
	WorldGeo.wall(b, "z", 37.0, z0 + 0.3, -30.0, fy, ry - 0.4, 0.15, plaster, [[-33.0, -31.5, fy, fy + 2.3]])
	b.build(root, "Structure")
	glass_b.build(root, "Glass")

	# --- Furniture: café tables with chairs, counter stools, plants; lounge upstairs.
	for p in [Vector3(20.5, 0.08, -29.5), Vector3(20.5, 0.08, -25.5), Vector3(31.5, 0.08, -24.0), Vector3(35.8, 0.08, -24.0), Vector3(24.0, 0.08, -33.2)]:
		WorldProps.place(root, "round_wooden_table_02", WorldProps.xf(p, rng.randf() * TAU), "box", 60.0)
		for k in 3:
			var a := TAU * k / 3.0 + rng.randf_range(-0.3, 0.3)
			var o := Vector3(sin(a), 0, cos(a)) * 0.85
			WorldProps.place(root, "painted_wooden_chair_01", WorldProps.xf(p + o, a + PI + rng.randf_range(-0.25, 0.25)), "box", 60.0)
	for k in 4:
		WorldProps.place(root, "metal_stool_02", WorldProps.xf(Vector3(32.8 + k * 1.4, 0.08, -29.8), rng.randf() * TAU), "box", 60.0)
	WorldProps.place(root, "Shelf_01", WorldProps.xf(Vector3(21.5, 0.08, -34.55), 0.0), "box", 60.0)
	for p in [Vector3(17, 0.08, -22), Vector3(29.6, 0.08, -22), Vector3(39, 0.08, -22), Vector3(17, 0.08, -34), Vector3(38.9, 0.08, -32)]:
		WorldProps.place(root, "potted_plant_04", WorldProps.xf(p, rng.randf() * TAU, 1.3), "box", 60.0)
	var u := fy + 0.02
	WorldProps.place(root, "Sofa_01", WorldProps.xf(Vector3(35.5, u, -29.0), PI * 0.5), "box", 60.0)
	WorldProps.place(root, "modern_arm_chair_01", WorldProps.xf(Vector3(32.4, u, -27.6), -PI * 0.6), "box", 60.0)
	WorldProps.place(root, "mid_century_lounge_chair", WorldProps.xf(Vector3(32.4, u, -30.1), -PI * 0.4), "box", 60.0)
	WorldProps.place(root, "modern_coffee_table_01", WorldProps.xf(Vector3(34.0, u, -28.8), 0.0), "box", 60.0)
	WorldProps.place(root, "Sofa_01", WorldProps.xf(Vector3(23.5, u, -33.8), 0.0), "box", 60.0)
	WorldProps.place(root, "modern_coffee_table_01", WorldProps.xf(Vector3(23.5, u, -32.4), 0.0), "box", 60.0)
	WorldProps.place(root, "Shelf_01", WorldProps.xf(Vector3(17.0, u, -30.0), PI * 0.5), "box", 60.0)
	for p in [Vector3(17.2, u, -22.2), Vector3(29.6, u, -22.0), Vector3(38.8, u, -33.6), Vector3(17.2, u, -34.0), Vector3(38.8, u, -22.4)]:
		WorldProps.place(root, "potted_plant_04", WorldProps.xf(p, rng.randf() * TAU, 1.3), "box", 60.0)
	# --- Lights.
	for lp in [Vector3(21.5, ry - 0.45, -27.2), Vector3(26.5, ry - 0.45, -27.2), Vector3(33, fy - 0.4, -26), Vector3(37, fy - 0.4, -26), Vector3(33, ry - 0.45, -27.5), Vector3(24, ry - 0.45, -33)]:
		WorldProps.hang(root, "modern_ceiling_lamp_01", Vector3(lp.x, ry - 0.4 if lp.y > 6.0 else fy - 0.35, lp.z), 0.0)
		var l := OmniLight3D.new()
		l.position = lp - Vector3(0, 0.5, 0)
		l.light_color = Color(1.0, 0.84, 0.66)
		l.light_energy = 1.2
		l.omni_range = 8.0
		l.omni_attenuation = 1.3
		l.light_bake_mode = Light3D.BAKE_DYNAMIC
		root.add_child(l)
	for pr in [[Vector3(28, fy * 0.5, -28), Vector3(23.6, fy, 13.6)], [Vector3(28, fy + 2.1, -28), Vector3(23.6, 4.2, 13.6)]]:
		var probe := ReflectionProbe.new()
		probe.position = pr[0]
		probe.size = pr[1]
		probe.box_projection = true
		probe.interior = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = Color(0.75, 0.78, 0.82)
		probe.ambient_color_energy = 0.45
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		root.add_child(probe)


## Glass pane: visual thin pane (no shadow) + thick invisible collider + aluminium frame.
func _glass_pane(b: WorldGeo.Batch, gb: WorldGeo.Batch, glass: Material, frame: Material, c: Vector3, size: Vector3, framed := false) -> void:
	gb.box(c, size, glass, false)
	var col := Vector3(maxf(size.x, 0.25), size.y, maxf(size.z, 0.25))
	b.shapes.append([Transform3D(Basis(), c), col])
	if framed:
		var horiz := size.x > size.z
		var w := size.x if horiz else size.z
		var fs := Vector3(w, 0.05, 0.06) if horiz else Vector3(0.06, 0.05, w)
		b.box(c + Vector3(0, size.y * 0.5, 0), fs, frame, false)
		b.box(c - Vector3(0, size.y * 0.5, 0), fs, frame, false)


## Curtain wall along axis between a..b, from y0 to y1, with door openings [[s, e]].
func _facade(b: WorldGeo.Batch, gb: WorldGeo.Batch, glass: Material, alu: Material, axis: String, at: float, a: float, e: float, y0: float, y1: float, doors: Array) -> void:
	var spacing := 1.6
	var cuts := [a, e]
	for d in doors:
		cuts.append(d[0])
		cuts.append(d[1])
	cuts.sort()
	for i in cuts.size() - 1:
		var s0: float = cuts[i]
		var s1: float = cuts[i + 1]
		var mid := (s0 + s1) * 0.5
		var is_door := false
		for d in doors:
			if mid > d[0] and mid < d[1]:
				is_door = true
		if is_door:
			# Door: frame posts + header with glass transom above.
			var top := y0 + 3.2
			_mullion(b, alu, axis, at, s0, y0, y1)
			_mullion(b, alu, axis, at, s1, y0, y1)
			_transom(b, alu, axis, at, s0, s1, top)
			if y1 - top > 0.3:
				_pane(b, gb, glass, axis, at, s0, s1, top, y1)
			continue
		var n := maxi(1, int(round((s1 - s0) / spacing)))
		for k in n:
			var p0 := s0 + (s1 - s0) * k / n
			var p1 := s0 + (s1 - s0) * (k + 1) / n
			_mullion(b, alu, axis, at, p0, y0, y1)
			_pane(b, gb, glass, axis, at, p0, p1, y0, y1)
		_mullion(b, alu, axis, at, s1, y0, y1)
		_transom(b, alu, axis, at, s0, s1, y0 + 0.03)
		_transom(b, alu, axis, at, s0, s1, y1 - 0.03)
		_transom(b, alu, axis, at, s0, s1, y0 + 2.6)


func _mullion(b: WorldGeo.Batch, m: Material, axis: String, at: float, s: float, y0: float, y1: float) -> void:
	var c := Vector3(s, (y0 + y1) * 0.5, at) if axis == "x" else Vector3(at, (y0 + y1) * 0.5, s)
	b.box(c, Vector3(0.06, y1 - y0, 0.14) if axis == "x" else Vector3(0.14, y1 - y0, 0.06), m)


func _transom(b: WorldGeo.Batch, m: Material, axis: String, at: float, s0: float, s1: float, y: float) -> void:
	var c := Vector3((s0 + s1) * 0.5, y, at) if axis == "x" else Vector3(at, y, (s0 + s1) * 0.5)
	b.box(c, Vector3(s1 - s0, 0.06, 0.12) if axis == "x" else Vector3(0.12, 0.06, s1 - s0), m)


func _pane(b: WorldGeo.Batch, gb: WorldGeo.Batch, glass: Material, axis: String, at: float, s0: float, s1: float, y0: float, y1: float) -> void:
	var c := Vector3((s0 + s1) * 0.5, (y0 + y1) * 0.5, at) if axis == "x" else Vector3(at, (y0 + y1) * 0.5, (s0 + s1) * 0.5)
	var size := Vector3(s1 - s0, y1 - y0, 0.02) if axis == "x" else Vector3(0.02, y1 - y0, s1 - s0)
	gb.box(c, size, glass, false)
	var col := Vector3(size.x, size.y, 0.3) if axis == "x" else Vector3(0.3, size.y, size.z)
	b.shapes.append([Transform3D(Basis(), c), col])
