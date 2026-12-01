class_name WorldTrees
extends RefCounted
## Procedural broadleaf trees: recursive curved branch tubes with bark PBR and leaf-cluster cards.
## A few variants are generated once (near + far detail), then instanced via MultiMesh per cell.

const VARIANTS := 5
const CELL := 50.0
const NEAR_END := 45.0

var bark_mat: StandardMaterial3D
var leaf_mat: ShaderMaterial
var variants: Array = []  # [{near: ArrayMesh, far: ArrayMesh, caps: Array}]


func _init() -> void:
	bark_mat = StandardMaterial3D.new()
	bark_mat.albedo_texture = WorldGeo.tex("bark", "color")
	bark_mat.normal_enabled = true
	bark_mat.normal_texture = WorldGeo.tex("bark", "normalgl")
	bark_mat.roughness_texture = WorldGeo.tex("bark", "roughness")
	bark_mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	bark_mat.albedo_color = Color(0.82, 0.8, 0.76)
	bark_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	leaf_mat = ShaderMaterial.new()
	leaf_mat.shader = preload("res://shaders/world/leaves.gdshader")
	leaf_mat.set_shader_parameter("leaf_tex", load("res://assets/textures/leaf/leaf_cluster.png"))
	for s in VARIANTS:
		var near := _generate(1000 + s * 17, false)
		var far := _generate(1000 + s * 17, true)
		variants.append({"near": near[0], "far": far[0], "caps": near[1]})


# ---------------------------------------------------------------- generation
class Gen:
	var rng := RandomNumberGenerator.new()
	var lrng := RandomNumberGenerator.new()
	var far := false
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var tt := PackedFloat32Array()
	var tuv := PackedVector2Array()
	var ti := PackedInt32Array()
	var leaf_pts: Array = []  # [pos, branch dir]
	var caps: Array = []  # [a, b, radius]
	var height := 1.0


func _generate(seed: int, far: bool) -> Array:
	var g := Gen.new()
	g.rng.seed = seed
	g.lrng.seed = seed * 7 + 1
	g.far = far
	var trunk_len := g.rng.randf_range(6.5, 8.5)
	var r0 := g.rng.randf_range(0.24, 0.32)
	var lean := Vector3(g.rng.randf_range(-0.12, 0.12), 1.0, g.rng.randf_range(-0.12, 0.12)).normalized()
	_branch(g, Vector3.ZERO, lean, trunk_len, r0, 0)
	g.height = 1.0
	var crown := Vector3.ZERO
	for lp in g.leaf_pts:
		crown += lp[0]
		g.height = maxf(g.height, lp[0].y)
	crown /= maxf(1.0, g.leaf_pts.size())
	var crown_r := 0.0
	for lp in g.leaf_pts:
		crown_r = maxf(crown_r, (lp[0] - crown).length())
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = g.tv
	arr[Mesh.ARRAY_NORMAL] = g.tn
	arr[Mesh.ARRAY_TANGENT] = g.tt
	arr[Mesh.ARRAY_TEX_UV] = g.tuv
	arr[Mesh.ARRAY_INDEX] = g.ti
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, bark_mat)
	# Leaf cards.
	var lv := PackedVector3Array()
	var ln := PackedVector3Array()
	var luv := PackedVector2Array()
	var lc := PackedColorArray()
	var li := PackedInt32Array()
	var rng := g.lrng
	var size := 2.6 if far else 1.45
	var stride := 4 if far else 1
	for k in range(0, g.leaf_pts.size(), stride):
		var p: Vector3 = g.leaf_pts[k][0]
		var bd: Vector3 = g.leaf_pts[k][1]
		var out := (p - crown)
		out.y *= 0.6
		out = out.normalized()
		var rnd := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 1), rng.randf_range(-1, 1))
		var up := (bd * 0.6 + out * 0.7 + rnd * 0.6).normalized()
		var side := up.cross(Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))).normalized()
		if side.length() < 0.1:
			side = Vector3.RIGHT
		var cn := side.cross(up).normalized()
		var s := size * rng.randf_range(0.75, 1.2)
		var base := p - up * s * 0.12
		var u0 := 0.0 if rng.randf() < 0.5 else 0.5
		var start := lv.size()
		var corners := [base - side * s * 0.5, base + side * s * 0.5, base + side * s * 0.5 + up * s, base - side * s * 0.5 + up * s]
		var uvs := [Vector2(u0, 1), Vector2(u0 + 0.5, 1), Vector2(u0 + 0.5, 0), Vector2(u0, 0)]
		var cr := rng.randf()
		for c in 4:
			var q: Vector3 = corners[c]
			lv.append(q)
			var sph := (q - crown)
			sph.y *= 0.8
			ln.append((sph.normalized() * 0.75 + cn * 0.25 + Vector3.UP * 0.25).normalized())
			luv.append(uvs[c])
			var depth := clampf((q - crown).length() / maxf(crown_r, 0.1), 0.0, 1.0)
			lc.append(Color(clampf(q.y / g.height, 0.0, 1.0), cr, depth))
		li.append_array([start, start + 1, start + 2, start, start + 2, start + 3])
	var la := []
	la.resize(Mesh.ARRAY_MAX)
	la[Mesh.ARRAY_VERTEX] = lv
	la[Mesh.ARRAY_NORMAL] = ln
	la[Mesh.ARRAY_TEX_UV] = luv
	la[Mesh.ARRAY_COLOR] = lc
	la[Mesh.ARRAY_INDEX] = li
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, la)
	mesh.surface_set_material(1, leaf_mat)
	return [mesh, g.caps]


func _branch(g: Gen, p0: Vector3, dir: Vector3, length: float, r0: float, level: int) -> void:
	var rng := g.rng
	var segs: int = [7, 5, 3][level]
	var sides: int = ([5, 3, 3] if g.far else [8, 5, 3])[level]
	if g.far and level == 2:
		sides = 0  # twigs vanish in the far version
	var tip_r := r0 * (0.35 if level == 2 else 0.5)
	var pts: Array = []
	var dirs: Array = []
	var p := p0
	var d := dir
	var up_bias: float = [0.06, 0.12, 0.05][level]
	var bend: float = [0.1, 0.25, 0.35][level]
	for i in segs + 1:
		pts.append(p)
		dirs.append(d)
		var r := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		d = (d + r * bend + Vector3.UP * up_bias).normalized()
		p += d * (length / segs)
	# Tube.
	if sides > 0:
		var start := g.tv.size()
		var nrm: Vector3 = dirs[0].cross(Vector3(0.3, 0.1, 1.0)).normalized()
		var vcoord := 0.0
		for i in segs + 1:
			var t := float(i) / segs
			var r := lerpf(r0, tip_r, t)
			if level == 0:
				r *= 1.0 + 0.9 * pow(maxf(0.0, 1.0 - t / 0.09), 2.0)
			var dd: Vector3 = dirs[i]
			nrm = (nrm - dd * nrm.dot(dd)).normalized()
			var bin := dd.cross(nrm)
			if i > 0:
				vcoord += pts[i].distance_to(pts[i - 1]) / (TAU * r0) * 2.0
			for s in sides + 1:
				var a := TAU * s / sides
				var n: Vector3 = nrm * cos(a) + bin * sin(a)
				var rr := r
				if level == 0 and t < 0.1:
					rr *= 1.0 + 0.25 * sin(a * 3.0 + 1.0) * (1.0 - t / 0.1)
				g.tv.append(pts[i] + n * rr - (Vector3(0, 0.15, 0) if (level == 0 and i == 0) else Vector3.ZERO))
				g.tn.append(n)
				var tg: Vector3 = (-nrm * sin(a) + bin * cos(a)).normalized()
				g.tt.append_array([tg.x, tg.y, tg.z, 1.0])
				g.tuv.append(Vector2(float(s) / sides * 2.0, vcoord))
		for i in segs:
			for s in sides:
				var a := start + i * (sides + 1) + s
				var b := a + sides + 1
				g.ti.append_array([a, b + 1, a + 1, a, b, b + 1])
	# Colliders: trunk and the base of main limbs.
	if level == 0:
		for i in segs:
			g.caps.append([pts[i], pts[i + 1], lerpf(r0, tip_r, float(i) / segs) * (1.3 if i == 0 else 1.0)])
	elif level == 1:
		for i in 2:
			g.caps.append([pts[i], pts[i + 1], r0])
	# Children.
	if level < 2:
		var count: int = [7, 5][level]
		var t0: float = [0.45, 0.25][level]
		for k in count:
			var t := lerpf(t0, 0.97, (k + rng.randf_range(0.0, 0.8)) / count)
			var fi := t * segs
			var i := mini(int(fi), segs - 1)
			var cp: Vector3 = pts[i].lerp(pts[i + 1], fi - i)
			var cd: Vector3 = dirs[i]
			var az := TAU * (k * 0.382 + rng.randf() * 0.2)
			var perp := cd.cross(Vector3.UP if absf(cd.y) < 0.95 else Vector3.RIGHT).normalized()
			perp = perp.rotated(cd, az)
			var ang := deg_to_rad(rng.randf_range(35, 62) if level == 0 else rng.randf_range(30, 55))
			var nd := (cd * cos(ang) + perp * sin(ang)).normalized()
			var pr := lerpf(r0, tip_r, t)
			var clen: float = length * ([0.62, 0.55][level]) * rng.randf_range(0.75, 1.1) * (1.15 - t * 0.35)
			_branch(g, cp, nd, clen, pr * rng.randf_range(0.5, 0.7), level + 1)
	# Leaves along outer branches.
	if level >= 1:
		var lstart := 0.35 if level == 2 else 0.6
		var n: int = 10 if level == 2 else 4
		for k in n:
			var t := lerpf(lstart, 1.0, (k + 0.5) / n)
			var fi := t * segs
			var i := mini(int(fi), segs - 1)
			g.leaf_pts.append([pts[i].lerp(pts[i + 1], fi - i), dirs[i]])


# ---------------------------------------------------------------- placement
## positions: Array of [Vector3 pos, float yaw, float scale, int variant, bool full_collision]
func place(world: Node3D, positions: Array, name: String) -> void:
	var root := Node3D.new()
	root.name = name
	world.add_child(root)
	var cells := {}
	for t in positions:
		var key := Vector3i(int(floor(t[0].x / CELL)), int(floor(t[0].z / CELL)), t[3])
		if not cells.has(key):
			cells[key] = []
		cells[key].append(t)
	for key in cells:
		var list: Array = cells[key]
		var v: Dictionary = variants[key.z]
		for lod in ["near", "far"]:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = v[lod]
			mm.instance_count = list.size()
			for k in list.size():
				var t: Array = list[k]
				mm.set_instance_transform(k, Transform3D(Basis(Vector3.UP, t[1]).scaled(Vector3.ONE * t[2]), t[0]))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			if lod == "near":
				mi.visibility_range_end = NEAR_END
				mi.visibility_range_end_margin = 4.0
			else:
				mi.visibility_range_begin = NEAR_END
				mi.visibility_range_end = 420.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_begin_margin = 4.0
			root.add_child(mi)
	# Collision (one body, capsules per tree).
	# Shapes are added before the body enters the tree (avoids rebuilding the compound per shape).
	var body := StaticBody3D.new()
	body.name = "TreeCollision"
	for t in positions:
		var xf := Transform3D(Basis(Vector3.UP, t[1]).scaled(Vector3.ONE * t[2]), t[0])
		var caps: Array = variants[t[3]].caps
		var use: int = caps.size() if t[4] else 3
		for c in mini(use, caps.size()):
			var a: Vector3 = xf * caps[c][0]
			var b: Vector3 = xf * caps[c][1]
			var r: float = caps[c][2] * t[2]
			var seg := b - a
			if seg.length() < 0.05:
				continue
			var cap := CapsuleShape3D.new()
			cap.radius = r
			cap.height = seg.length() + 2.0 * r
			var cs := CollisionShape3D.new()
			cs.shape = cap
			var y := seg.normalized()
			var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
			cs.transform = Transform3D(Basis(x, y, x.cross(y)), (a + b) * 0.5)
			body.add_child(cs)
	root.add_child(body)
