class_name WorldCourse
extends RefCounted
## FPV playground: race gates, named freestyle gaps, spawn points (all Marker3D, local -Z =
## direction of travel) plus the features they use: water tower dive, scaffold, culverts,
## twin oaks. Keep-out circles stop trees and props from landing in the flight lines.

const DOWN := Vector3(0, -1, 0)
const UP := Vector3(0, 1, 0)
const TOWER := Vector2(0, -55)
const SCAFFOLD := Vector3(-5.0, 0.0, -28.5)  # min corner (x, -, z); 8 x 3 m, 4 lifts of 2 m
const PIPES := [[Vector2(-9, 47), 0.0], [Vector2(-7, 29), PI * 0.5]]  # centre, yaw (axis along X when 0)
const TWIN_OAKS := [Vector2(13.6, 14.0), Vector2(17.4, 14.0)]

var terrain: WorldTerrain


func _init(t: WorldTerrain) -> void:
	terrain = t


func _g(x: float, z: float, y: float) -> Vector3:
	return Vector3(x, terrain.height_at(x, z) + y, z)


## [name, position, direction]
func gates() -> Array:
	var tb := terrain.height_at(TOWER.x, TOWER.y)
	return [
		["Gate01", _g(-14, 40, 1.8), Vector3.LEFT],
		["Gate02", _g(-46, 41, 1.8), Vector3.LEFT],
		["Gate03", _g(-75, 17, 1.8), Vector3.FORWARD],
		["Gate04", _g(-44, 0, 1.8), Vector3.RIGHT],
		["Gate05", Vector3(-22.5, 1.55, -21.0), Vector3.FORWARD],  # bando loading door
		["Gate06", Vector3(-32.65, 1.45, -39.0), Vector3.FORWARD],  # out the back-wall breach
		["Gate07", Vector3(TOWER.x, tb + 13.0, TOWER.y), DOWN],  # dive between the tower legs
		["Gate08", Vector3(40.0, 1.6, -27.75), Vector3.LEFT],  # pavilion east door
		["Gate09", Vector3(26.5, 1.6, -21.0), Vector3.BACK],  # pavilion south door
		["Gate10", Vector3(32.0, 2.2, 22.0), Vector3.BACK],  # over the skate pad
		["Gate11", _g(12, 40, 1.8), Vector3.LEFT],
	]


## [name, position, direction, size(w, h, thickness)]
func gaps() -> Array:
	var tb := terrain.height_at(TOWER.x, TOWER.y)
	var oak := (TWIN_OAKS[0] + TWIN_OAKS[1]) * 0.5
	var out := [
		["Bando loading door", Vector3(-22.5, 1.65, -21.0), Vector3.FORWARD, Vector3(4.6, 3.3, 0.4)],
		["Bando back-wall breach", Vector3(-32.65, 1.45, -39.0), Vector3.FORWARD, Vector3(4.1, 2.9, 0.4)],
		["Roller shutter slot", Vector3(-37.5, 0.75, -21.0), Vector3.FORWARD, Vector3(3.2, 1.5, 0.4)],
		["Slab hole dive", Vector3(-28.9, 3.45, -29.2), DOWN, Vector3(3.0, 2.6, 0.4)],
		["Second floor collapse", Vector3(-20.9, 7.05, -32.1), DOWN, Vector3(2.4, 2.8, 0.4)],
		["Roof hole", Vector3(-32.5, 10.65, -25.2), DOWN, Vector3(2.2, 1.8, 0.4)],
		["Stairwell drop", Vector3(-41.2, 10.65, -37.8), DOWN, Vector3(4.6, 1.4, 0.4)],
		["Bando east breach", Vector3(-15.0, 5.4, -30.15), Vector3.LEFT, Vector3(4.5, 2.8, 0.4)],
		["Bando top-floor window", Vector3(-27.5, 9.15, -21.0), Vector3.FORWARD, Vector3(2.8, 2.0, 0.4)],
		["Pavilion south door", Vector3(26.5, 1.65, -21.0), Vector3.FORWARD, Vector3(4.0, 3.2, 0.4)],
		["Pavilion balcony door", Vector3(32.05, 6.15, -21.0), Vector3.BACK, Vector3(3.5, 3.2, 0.4)],
		["Atrium climb", Vector3(24.0, 4.3, -27.25), UP, Vector3(9.0, 6.5, 0.4)],
		["Water tower legs", Vector3(TOWER.x, tb + 13.0, TOWER.y), DOWN, Vector3(5.0, 5.0, 0.5)],
		["Scaffold tunnel", _g(SCAFFOLD.x, SCAFFOLD.z + 1.5, 1.0), Vector3.RIGHT, Vector3(2.6, 1.8, 0.4)],
		["Between the twin oaks", Vector3(oak.x, terrain.height_at(oak.x, oak.y) + 1.8, oak.y), Vector3.FORWARD, Vector3(3.0, 2.6, 0.4)],
	]
	var names := ["Culvert by the launch lawn", "Concrete pipe"]
	for k in PIPES.size():
		var c: Vector2 = PIPES[k][0]
		var d := Vector3.RIGHT.rotated(Vector3.UP, PIPES[k][1])
		out.append([names[k], _g(c.x, c.y, 1.13), d, Vector3(1.8, 1.8, 4.0)])
	return out


## [name, position, yaw]  (yaw 0 = -Z faces north toward the buildings)
func spawns() -> Array:
	return [
		["Launch pad", Vector3(0, 0, 40), 0.0],
		["Bando roof", Vector3(-17.5, 10.8, -24.0), PI * 0.5 + 0.4],  # looking west along the roof
		["Pavilion balcony", Vector3(32.0, 4.5, -19.6), PI],  # out over the park
		["Pond shore", _g(-28, 31, 0.0), 1.07],  # looking across the water
		["Skate pad", Vector3(25.0, 0.05, 22.0), -PI * 0.5],
	]


## Circles (x, z, radius) where trees / scattered props must not go.
func keepouts() -> Array:
	var out := []
	for g in gates():
		var p: Vector3 = g[1]
		var d: Vector3 = g[2]
		for s in [-3.5, 0.0, 3.5]:
			out.append(Vector3(p.x + d.x * s, p.z + d.z * s, 4.5))
	out.append(Vector3(TOWER.x, TOWER.y, 9.0))
	out.append(Vector3(SCAFFOLD.x + 4.0, SCAFFOLD.z + 1.5, 7.0))
	for p in PIPES:
		out.append(Vector3(p[0].x, p[0].y, 6.0))
	return out


static func blocked(keep: Array, p: Vector2, extra := 0.0) -> bool:
	for k in keep:
		if Vector2(k.x, k.y).distance_to(p) < k.z + extra:
			return true
	return false


# ---------------------------------------------------------------- build
func build(world: Node3D) -> void:
	var root := Node3D.new()
	root.name = "Course"
	world.add_child(root)
	_tower(root)
	_scaffold(root)
	_pipes(root)
	var gate_root := Node3D.new()
	gate_root.name = "RaceGates"
	root.add_child(gate_root)
	for g in gates():
		var m := _marker(gate_root, g[0], g[1], g[2])
		m.add_to_group("race_gate", true)
	var gap_root := Node3D.new()
	gap_root.name = "Gaps"
	root.add_child(gap_root)
	var i := 1
	for g in gaps():
		var m := _marker(gap_root, "Gap%02d" % i, g[1], g[2])
		m.set_meta("gap_name", g[0])
		m.set_meta("gap_size", g[3])
		m.add_to_group("gap", true)
		i += 1
	var sp_root := Node3D.new()
	sp_root.name = "SpawnPoints"
	root.add_child(sp_root)
	for s in spawns():
		var m := Marker3D.new()
		m.name = String(s[0]).replace(" ", "")
		m.position = s[1]
		m.rotation.y = s[2]
		m.set_meta("spawn_name", s[0])
		m.add_to_group("spawn_point", true)
		sp_root.add_child(m)


func _marker(parent: Node, name: String, pos: Vector3, dir: Vector3) -> Marker3D:
	var m := Marker3D.new()
	m.name = name
	var up := Vector3.FORWARD if absf(dir.y) > 0.9 else Vector3.UP
	m.transform = Transform3D(Basis.looking_at(dir, up), pos)
	parent.add_child(m)
	return m


func _tower(root: Node3D) -> void:
	# Old steel water tower: 4 legs, two bracing rings (8 m, 19 m), tank from 25 to 31 m.
	var b := WorldGeo.Batch.new()
	var steel := WorldGeo.flat(Color(0.42, 0.44, 0.45), 0.55, 0.8)
	var rust := WorldGeo.flat(Color(0.38, 0.24, 0.16), 0.8, 0.4)
	var base := terrain.height_at(TOWER.x, TOWER.y)
	var c := Vector3(TOWER.x, base, TOWER.y)
	var h := 25.0
	for sx in [-3.0, 3.0]:
		for sz in [-3.0, 3.0]:
			b.box(c + Vector3(sx, h * 0.5 - 0.5, sz), Vector3(0.45, h + 1.0, 0.45), steel)
	for y in [8.0, 19.0]:
		for s in [-3.0, 3.0]:
			b.box(c + Vector3(0, y, s), Vector3(6.0, 0.3, 0.3), rust)
			b.box(c + Vector3(s, y, 0), Vector3(0.3, 0.3, 6.0), rust)
	# Diagonal cross braces only in the lower bay (the dive window 9-17 m stays open).
	for s in [-3.0, 3.0]:
		for d in [-1.0, 1.0]:
			var basis := Basis(Vector3(0, 0, 1), atan2(8.0, 6.0) * d)
			b.box(c + Vector3(0, 4.0, s), Vector3(10.0, 0.18, 0.18), rust, true, basis)
	b.box(c + Vector3(0, h, 0), Vector3(8.4, 0.4, 8.4), steel)  # platform
	b.build(root, "WaterTower")
	var tank := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 4.0
	cm.bottom_radius = 4.0
	cm.height = 6.0
	cm.radial_segments = 24
	cm.material = WorldGeo.tri("concrete_smooth", 0.3, Color(0.62, 0.64, 0.62), 0.6)
	tank.mesh = cm
	tank.position = c + Vector3(0, h + 3.2, 0)
	root.add_child(tank)
	var roof := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.3
	rm.bottom_radius = 4.3
	rm.height = 1.8
	rm.radial_segments = 24
	rm.material = rust
	roof.mesh = rm
	roof.position = c + Vector3(0, h + 7.1, 0)
	root.add_child(roof)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 4.0
	cyl.height = 7.8
	cs.shape = cyl
	cs.position = c + Vector3(0, h + 4.1, 0)
	body.add_child(cs)
	root.add_child(body)


func _scaffold(root: Node3D) -> void:
	# 4 bays x 1 deep x 4 lifts; planks on some lifts, open tunnel through the ground lift.
	var b := WorldGeo.Batch.new()
	var pipe := WorldGeo.flat(Color(0.62, 0.63, 0.64), 0.35, 0.9)
	var plank := WorldGeo.tri("woodfloor", 0.8, Color(0.75, 0.62, 0.45), 0.5, 0.15)
	var o := SCAFFOLD + Vector3(0, terrain.height_at(SCAFFOLD.x + 4, SCAFFOLD.z + 1.5), 0)
	var bays := 4
	var bw := 2.0
	var depth := 3.0
	var lift := 2.0
	var lifts := 4
	for i in bays + 1:
		for z in [0.0, depth]:
			b.box(o + Vector3(i * bw, (lift * lifts + 1.1) * 0.5, z), Vector3(0.05, lift * lifts + 1.1, 0.05), pipe)
	for l in range(1, lifts + 1):
		var y := l * lift
		for z in [0.0, depth]:
			b.box(o + Vector3(bays * bw * 0.5, y, z), Vector3(bays * bw, 0.05, 0.05), pipe)
			b.box(o + Vector3(bays * bw * 0.5, y + 1.0, z), Vector3(bays * bw, 0.05, 0.05), pipe, false)  # guard rail
		for i in bays + 1:
			b.box(o + Vector3(i * bw, y, depth * 0.5), Vector3(0.05, 0.05, depth), pipe)
		# Planks: skip some bays so there are holes to dive through.
		for i in bays:
			if (l + i) % 3 == 0:
				continue
			b.box(o + Vector3(i * bw + bw * 0.5, y + 0.04, depth * 0.5), Vector3(bw - 0.05, 0.05, depth - 0.3), plank)
	# Diagonal facade braces on the back face only (front and ends stay open).
	for i in bays:
		var basis := Basis(Vector3(0, 0, 1), atan2(lift, bw))
		b.box(o + Vector3(i * bw + bw * 0.5, lift * 1.5 + (i % 2) * lift * 2.0, depth), Vector3(sqrt(bw * bw + lift * lift), 0.05, 0.05), pipe, true, basis)
	var sc := b.build(root, "Scaffold")
	(sc.get_node("Mesh") as GeometryInstance3D).visibility_range_end = 140.0


func _pipes(root: Node3D) -> void:
	# Precast concrete culvert sections (inner diameter 2 m) lying on the lawn.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ri := 1.0
	var ro := 1.18
	var hl := 2.0
	var n := 28
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		var c0 := Vector2(cos(a0), sin(a0))
		var c1 := Vector2(cos(a1), sin(a1))
		var quads := [
			[Vector3(-hl, c0.y * ro, c0.x * ro), Vector3(-hl, c1.y * ro, c1.x * ro), Vector3(hl, c1.y * ro, c1.x * ro), Vector3(hl, c0.y * ro, c0.x * ro)],  # outer
			[Vector3(hl, c0.y * ri, c0.x * ri), Vector3(hl, c1.y * ri, c1.x * ri), Vector3(-hl, c1.y * ri, c1.x * ri), Vector3(-hl, c0.y * ri, c0.x * ri)],  # inner
			[Vector3(hl, c0.y * ro, c0.x * ro), Vector3(hl, c1.y * ro, c1.x * ro), Vector3(hl, c1.y * ri, c1.x * ri), Vector3(hl, c0.y * ri, c0.x * ri)],  # rim +x
			[Vector3(-hl, c0.y * ri, c0.x * ri), Vector3(-hl, c1.y * ri, c1.x * ri), Vector3(-hl, c1.y * ro, c1.x * ro), Vector3(-hl, c0.y * ro, c0.x * ro)],  # rim -x
		]
		for q in quads:
			for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
				st.add_vertex(v)
	st.generate_normals()
	st.set_material(WorldGeo.tri("concrete_smooth", 0.35, Color(0.7, 0.69, 0.66), 0.5))
	var mesh := st.commit()
	for p in PIPES:
		var c: Vector2 = p[0]
		var xf := Transform3D(Basis(Vector3.UP, p[1]), Vector3(c.x, terrain.height_at(c.x, c.y) + ro - 0.05, c.y))
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.transform = xf
		mi.visibility_range_end = 160.0
		root.add_child(mi)
		var body := StaticBody3D.new()
		for k in 16:
			var a := TAU * (k + 0.5) / 16
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(hl * 2.0, ro - ri, 2.0 * PI * ro / 16 + 0.05)
			cs.shape = bs
			cs.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - a), Vector3(0, sin(a) * (ri + ro) * 0.5, cos(a) * (ri + ro) * 0.5))
			body.add_child(cs)
		mi.add_child(body)
