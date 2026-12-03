class_name WorldTerrain
extends RefCounted
## Park terrain: heightfield (visual mesh + matching HeightMapShape3D), splat mask for paths /
## plazas / dirt, grass chunks, outer ground ring, pond water.

const HALF := 160.0
const N := 321  # samples per side, 1 m spacing
const SPLAT_RES := 640  # 2 px per metre
const WATER_LEVEL := -0.35
const POND_C := Vector2(-48.0, 20.0)
const POND_R := Vector2(17.0, 11.0)
const POND_ROT := 0.35

# Flat zones: [center, half extents (rect) or radius (x only, z=0 means circle), blend]
const FLAT_RECTS := [
	[Vector2(-30, -30), Vector2(26, 20), 16.0],  # bando lot
	[Vector2(28, -28), Vector2(22, 17), 16.0],  # pavilion
	[Vector2(0, -16), Vector2(16, 10), 12.0],  # plaza between
	[Vector2(32, 22), Vector2(13, 10), 10.0],  # skate pad
]
const FLAT_CIRCLES := [[Vector2(0, 40), 13.0, 24.0]]  # spawn lawn

var heights := PackedFloat32Array()
var splat := PackedByteArray()
var height_tex: ImageTexture
var splat_tex: ImageTexture
var noise := FastNoiseLite.new()
var paths: Array = []  # Array[PackedVector2Array] sampled path centrelines


func _init() -> void:
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.seed = 11
	noise.frequency = 0.011
	noise.fractal_octaves = 4
	_compute_heights()
	_compute_splat()


static func pond_d(x: float, z: float) -> float:
	var p := Vector2(x, z) - POND_C
	p = p.rotated(-POND_ROT)
	return Vector2(p.x / POND_R.x, p.y / POND_R.y).length()


func _flat_mask(x: float, z: float) -> float:
	var f := 0.0
	for r in FLAT_RECTS:
		var c: Vector2 = r[0]
		var h: Vector2 = r[1]
		var d := Vector2(maxf(absf(x - c.x) - h.x, 0.0), maxf(absf(z - c.y) - h.y, 0.0)).length()
		f = maxf(f, 1.0 - smoothstep(0.0, r[2], d))
	for c in FLAT_CIRCLES:
		var d := maxf(Vector2(x, z).distance_to(c[0]) - c[1], 0.0)
		f = maxf(f, 1.0 - smoothstep(0.0, c[2], d))
	var pd := pond_d(x, z)
	f = maxf(f, 1.0 - smoothstep(1.3, 2.2, pd))
	return f


func _height_fn(x: float, z: float) -> float:
	var hills := noise.get_noise_2d(x, z) * 5.0 + 0.8
	hills += noise.get_noise_2d(x * 3.1 + 100.0, z * 3.1) * 0.25
	var h := hills * (1.0 - _flat_mask(x, z))
	var edge := maxf(absf(x), absf(z))
	h *= 1.0 - smoothstep(140.0, 158.0, edge)
	var pd := pond_d(x, z) + noise.get_noise_2d(x * 4.0, z * 4.0) * 0.08
	h -= 2.3 * smoothstep(1.12, 0.4, pd)
	return h


func _compute_heights() -> void:
	heights.resize(N * N)
	for j in N:
		var z := -HALF + j
		for i in N:
			heights[j * N + i] = _height_fn(-HALF + i, z)


## Height of the rendered surface (bilinear over the 1 m grid; matches mesh to a few mm).
func height_at(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, N - 1.001)
	var fz := clampf(z + HALF, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := heights[j * N + i]
	var h10 := heights[j * N + i + 1]
	var h01 := heights[(j + 1) * N + i]
	var h11 := heights[(j + 1) * N + i + 1]
	# Same diagonal split as the mesh (i,j)-(i+1,j+1).
	if tx >= tz:
		return h00 + (h10 - h00) * tx + (h11 - h10) * tz
	return h00 + (h11 - h01) * tx + (h01 - h00) * tz


func normal_at(x: float, z: float) -> Vector3:
	return Vector3(height_at(x - 0.5, z) - height_at(x + 0.5, z), 1.0, height_at(x, z - 0.5) - height_at(x, z + 0.5)).normalized()


func splat_at(x: float, z: float) -> Color:
	var i := clampi(int((x + HALF) * 2.0), 0, SPLAT_RES - 1)
	var j := clampi(int((z + HALF) * 2.0), 0, SPLAT_RES - 1)
	var o := (j * SPLAT_RES + i) * 4
	return Color(splat[o] / 255.0, splat[o + 1] / 255.0, splat[o + 2] / 255.0)


# ---------------------------------------------------------------- splat
static func catmull(pts: Array, step := 0.5, closed := false) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := pts.size()
	var segs := n if closed else n - 1
	for s in segs:
		var p0: Vector2 = pts[(s - 1 + n) % n] if (closed or s > 0) else pts[0]
		var p1: Vector2 = pts[s]
		var p2: Vector2 = pts[(s + 1) % n]
		var p3: Vector2 = pts[(s + 2) % n] if (closed or s + 2 < n) else pts[n - 1]
		var count := maxi(2, int(p1.distance_to(p2) / step))
		for k in count:
			var t := float(k) / count
			var t2 := t * t
			var t3 := t2 * t
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	if not closed:
		out.append(pts[n - 1])
	return out


func _stamp(ch: int, p: Vector2, radius: float, soft := 0.7) -> void:
	var r := radius + soft
	var i0 := maxi(0, int((p.x - r + HALF) * 2.0))
	var i1 := mini(SPLAT_RES - 1, int((p.x + r + HALF) * 2.0) + 1)
	var j0 := maxi(0, int((p.y - r + HALF) * 2.0))
	var j1 := mini(SPLAT_RES - 1, int((p.y + r + HALF) * 2.0) + 1)
	for j in range(j0, j1 + 1):
		var wz := (j + 0.5) * 0.5 - HALF
		for i in range(i0, i1 + 1):
			var wx := (i + 0.5) * 0.5 - HALF
			var d := Vector2(wx, wz).distance_to(p)
			var v := int(255.0 * (1.0 - smoothstep(radius - soft, radius + soft, d)))
			var o := (j * SPLAT_RES + i) * 4 + ch
			if v > splat[o]:
				splat[o] = v


func _rect(ch: int, c: Vector2, h: Vector2, soft := 0.6) -> void:
	var i0 := maxi(0, int((c.x - h.x - soft + HALF) * 2.0))
	var i1 := mini(SPLAT_RES - 1, int((c.x + h.x + soft + HALF) * 2.0) + 1)
	var j0 := maxi(0, int((c.y - h.y - soft + HALF) * 2.0))
	var j1 := mini(SPLAT_RES - 1, int((c.y + h.y + soft + HALF) * 2.0) + 1)
	for j in range(j0, j1 + 1):
		var wz := (j + 0.5) * 0.5 - HALF
		for i in range(i0, i1 + 1):
			var wx := (i + 0.5) * 0.5 - HALF
			var d := Vector2(maxf(absf(wx - c.x) - h.x, 0.0), maxf(absf(wz - c.y) - h.y, 0.0)).length()
			var v := int(255.0 * (1.0 - smoothstep(0.0, soft, d)))
			var o := (j * SPLAT_RES + i) * 4 + ch
			if v > splat[o]:
				splat[o] = v


func _compute_splat() -> void:
	splat.resize(SPLAT_RES * SPLAT_RES * 4)
	splat.fill(0)
	var pond_ring := []
	for k in 15:
		var a := deg_to_rad(-120.0 + k * 15.0)
		var e := Vector2(cos(a) * POND_R.x * 1.55, sin(a) * POND_R.y * 1.7).rotated(POND_ROT)
		pond_ring.append(POND_C + e)
	var raw := [
		[[Vector2(-4, 62), Vector2(4, 48), Vector2(5, 30), Vector2(-1, 12), Vector2(0, -6)], false],
		[[Vector2(-1, 12), Vector2(25, 6), Vector2(52, -8), Vector2(62, -38), Vector2(46, -60), Vector2(12, -66), Vector2(-24, -62), Vector2(-60, -52), Vector2(-76, -18), Vector2(-80, 20), Vector2(-62, 48), Vector2(-30, 56), Vector2(-8, 50), Vector2(4, 48)], false],
		[pond_ring, false],
		[[Vector2(25, 6), Vector2(30, 14)], false],
		[[Vector2(42, 28), Vector2(58, 42), Vector2(82, 48), Vector2(110, 38), Vector2(135, 44)], false],
		[[Vector2(-76, -18), Vector2(-102, -26), Vector2(-135, -14)], false],
		[[Vector2(12, -66), Vector2(16, -95), Vector2(10, -135)], false],
	]
	for r in raw:
		var pts := catmull(r[0], 0.5, r[1])
		paths.append(pts)
		for p in pts:
			_stamp(0, p, 1.35)
	# Paved plazas and building aprons (G).
	_rect(1, Vector2(28, -28), Vector2(15.5, 9.5))  # pavilion terrace
	_rect(1, Vector2(28, -16.5), Vector2(10, 3.5))
	_rect(1, Vector2(0, -16), Vector2(13, 7))
	_rect(1, Vector2(32, 22), Vector2(10.5, 7.5), 0.3)  # skate pad base
	# Abandoned lot around the bando: dirt (B) + some gravel.
	_rect(2, Vector2(-30, -30), Vector2(19, 12.5), 2.5)
	_rect(0, Vector2(-30, -19), Vector2(12, 2.5), 1.5)
	# Mud shoreline.
	var c0 := POND_C - Vector2(22, 22)
	for j in range(int((c0.y + HALF) * 2.0), int((c0.y + 44 + HALF) * 2.0)):
		for i in range(int((c0.x + HALF) * 2.0), int((c0.x + 44 + HALF) * 2.0)):
			var wx := (i + 0.5) * 0.5 - HALF
			var wz := (j + 0.5) * 0.5 - HALF
			var pd := pond_d(wx, wz)
			var v := int(255.0 * (1.0 - smoothstep(1.02, 1.22, pd)))
			var o := (j * SPLAT_RES + i) * 4 + 2
			if v > splat[o]:
				splat[o] = v


# ---------------------------------------------------------------- build
func build(world: Node3D) -> void:
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RF, heights.to_byte_array())
	height_tex = ImageTexture.create_from_image(img)
	var simg := Image.create_from_data(SPLAT_RES, SPLAT_RES, false, Image.FORMAT_RGBA8, splat)
	splat_tex = ImageTexture.create_from_image(simg)

	var root := Node3D.new()
	root.name = "Terrain"
	world.add_child(root)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/world/terrain.gdshader")
	for n in ["grass", "dirt", "gravel", "paving"]:
		mat.set_shader_parameter(n + "_col", WorldGeo.tex(n, "color"))
		mat.set_shader_parameter(n + "_nrm", WorldGeo.tex(n, "normalgl"))
	mat.set_shader_parameter("paving_rgh", WorldGeo.tex("paving", "roughness"))
	mat.set_shader_parameter("splat", splat_tex)
	mat.set_shader_parameter("noise_tex", WorldGeo.noise_tex())
	_build_mesh(root, mat)
	_build_collision(root)
	_build_outer(root, mat)
	_build_grass(root)
	_build_water(root)


func _build_mesh(root: Node3D, mat: Material) -> void:
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	v.resize(N * N)
	nrm.resize(N * N)
	for j in N:
		for i in N:
			var k := j * N + i
			v[k] = Vector3(-HALF + i, heights[k], -HALF + j)
			var hl := heights[j * N + maxi(i - 1, 0)]
			var hr := heights[j * N + mini(i + 1, N - 1)]
			var hd := heights[maxi(j - 1, 0) * N + i]
			var hu := heights[mini(j + 1, N - 1) * N + i]
			nrm[k] = Vector3(hl - hr, 2.0, hd - hu).normalized()
	# 8x8 tiles so frustum culling works; diagonal (i,j)-(i+1,j+1) matches height_at().
	var tiles := 8
	var per := (N - 1) / tiles
	for tj in tiles:
		for ti in tiles:
			var tv := PackedVector3Array()
			var tn := PackedVector3Array()
			var tt := PackedFloat32Array()
			var ti_idx := PackedInt32Array()
			var w := per + 1
			for j in range(tj * per, tj * per + w):
				for i in range(ti * per, ti * per + w):
					var k := j * N + i
					tv.append(v[k])
					tn.append(nrm[k])
					tt.append_array([1.0, 0.0, 0.0, 1.0])
			for j in per:
				for i in per:
					var a := j * w + i
					ti_idx.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
			var ta := []
			ta.resize(Mesh.ARRAY_MAX)
			ta[Mesh.ARRAY_VERTEX] = tv
			ta[Mesh.ARRAY_NORMAL] = tn
			ta[Mesh.ARRAY_TANGENT] = tt
			ta[Mesh.ARRAY_INDEX] = ti_idx
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ta)
			m.surface_set_material(0, mat)
			var mi := MeshInstance3D.new()
			mi.name = "Tile_%d_%d" % [ti, tj]
			mi.mesh = m
			mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			# Gentle hills: self-shadowing is invisible but costs 4 shadow-split passes.
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)


func _build_collision(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainCollision"
	root.add_child(body)
	var shape := HeightMapShape3D.new()
	shape.map_width = N
	shape.map_depth = N
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	# Outer ground: thick slabs around the heightfield, top at y = 0.
	var far := 1400.0
	for r in [Rect2(-far, -far, 2 * far, far - HALF), Rect2(-far, HALF, 2 * far, far - HALF), Rect2(-far, -HALF, far - HALF, 2 * HALF), Rect2(HALF, -HALF, far - HALF, 2 * HALF)]:
		var b := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(r.size.x, 4.0, r.size.y)
		b.shape = bs
		b.position = Vector3(r.get_center().x, -2.0, r.get_center().y)
		body.add_child(b)


func _build_outer(root: Node3D, mat: Material) -> void:
	# Ring from the heightfield edge out to 1400 m; inner edge matches (heights are 0 there).
	var far := 1400.0
	var v := PackedVector3Array()
	var rings := [HALF, 220.0, 400.0, far]
	var idx := PackedInt32Array()
	for r in rings:
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(Vector3(c.x * r, 0.0, c.y * r))
	for ring in rings.size() - 1:
		var a := ring * 4
		var b := a + 4
		for s in 4:
			var s1 := (s + 1) % 4
			idx.append_array([a + s, b + s, b + s1, a + s, b + s1, a + s1])
	var nrm := PackedVector3Array()
	var tan := PackedFloat32Array()
	for k in v.size():
		nrm.append(Vector3.UP)
		tan.append_array([1.0, 0.0, 0.0, 1.0])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "OuterGround"
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


func _grass_clump() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()
	for b in 7:
		var base := Vector3(rng.randf_range(-0.16, 0.16), 0.0, rng.randf_range(-0.16, 0.16))
		var yaw := rng.randf() * TAU
		var side := Vector3(cos(yaw), 0, sin(yaw))
		var fwd := Vector3(-side.z, 0, side.x)
		var h := rng.randf_range(0.09, 0.22)
		var w := rng.randf_range(0.011, 0.018)
		var lean := rng.randf_range(0.03, 0.12)
		var start := v.size()
		var levels := 2
		for l in levels:
			var t := float(l) / levels
			var c := base + Vector3(0, h * t, 0) + fwd * lean * t * t
			var ww := w * (1.0 - t * 0.85)
			v.append(c - side * ww)
			v.append(c + side * ww)
			n.append(fwd)
			n.append(fwd)
			uv.append(Vector2(0, t))
			uv.append(Vector2(1, t))
		v.append(base + Vector3(0, h, 0) + fwd * lean)
		n.append(fwd)
		uv.append(Vector2(0.5, 1.0))
		for l in levels - 1:
			var a := start + l * 2
			idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
		var a2 := start + (levels - 1) * 2
		idx.append_array([a2, a2 + 2, a2 + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _build_grass(root: Node3D) -> void:
	var grid := 14 if Lite.on else 23  # blades per chunk side; phones get a sparser lawn
	var chunk := 8.0
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _grass_clump()
	mm.instance_count = grid * grid
	# All identity: the shader scatters instances.
	var buf := PackedFloat32Array()
	buf.resize(grid * grid * 12)
	for k in grid * grid:
		buf[k * 12] = 1.0
		buf[k * 12 + 5] = 1.0
		buf[k * 12 + 10] = 1.0
	mm.buffer = buf
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/world/grass.gdshader")
	mat.set_shader_parameter("heightmap", height_tex)
	mat.set_shader_parameter("splat", splat_tex)
	mat.set_shader_parameter("grass_col", WorldGeo.tex("grass", "color"))
	mat.set_shader_parameter("grid", grid)
	mat.set_shader_parameter("noise_tex", WorldGeo.noise_tex())
	mat.set_shader_parameter("chunk_size", chunk)
	var gnode := Node3D.new()
	gnode.name = "Grass"
	root.add_child(gnode)
	var lim := 136.0
	var z := -lim
	while z < lim:
		var x := -lim
		while x < lim:
			var c := Vector2(x + chunk * 0.5, z + chunk * 0.5)
			var s := splat_at(c.x, c.y)
			var skip := pond_d(c.x, c.y) < 0.92 or (s.g > 0.9 and splat_at(x, z).g > 0.9 and splat_at(x + chunk, z + chunk).g > 0.9)
			if not skip:
				var lo := 1e9
				var hi := -1e9
				for k in 5:
					for l in 5:
						var hh := height_at(x + k * 2.0, z + l * 2.0)
						lo = minf(lo, hh)
						hi = maxf(hi, hh)
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.material_override = mat
				mi.position = Vector3(x, 0, z)
				mi.custom_aabb = AABB(Vector3(-0.5, lo - 0.2, -0.5), Vector3(chunk + 1, hi - lo + 0.8, chunk + 1))
				mi.visibility_range_end = 20.0 if Lite.on else 29.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				gnode.add_child(mi)
			x += chunk
		z += chunk


func _build_water(root: Node3D) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/world/water.gdshader")
	mat.set_shader_parameter("heightmap", height_tex)
	mat.set_shader_parameter("water_level", WATER_LEVEL)
	# One baked, mipmapped wave normal map (sampled twice at different scales/directions).
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.03
	fn.fractal_octaves = 3
	fn.seed = 5
	var himg := fn.get_seamless_image(256, 256, false, false, 0.1)
	himg.convert(Image.FORMAT_RGBA8)
	himg.bump_map_to_normal_map(3.0)
	himg.generate_mipmaps()
	mat.set_shader_parameter("wave_a", ImageTexture.create_from_image(himg))
	# Elliptical disc slightly larger than the shoreline (edges hide under the terrain).
	var v := PackedVector3Array([Vector3.ZERO])
	var idx := PackedInt32Array()
	var rings := 10
	var segs := 48
	for r in range(1, rings + 1):
		for k in segs:
			var a := TAU * k / segs
			var e := Vector2(cos(a) * POND_R.x, sin(a) * POND_R.y).rotated(POND_ROT) * 1.2 * r / rings
			v.append(Vector3(e.x, 0.0, e.y))
	for k in segs:
		idx.append_array([0, 1 + k, 1 + (k + 1) % segs])
	for r in range(rings - 1):
		var a0 := 1 + r * segs
		var b0 := a0 + segs
		for k in segs:
			var k1 := (k + 1) % segs
			idx.append_array([a0 + k, b0 + k, b0 + k1, a0 + k, b0 + k1, a0 + k1])
	var nrm := PackedVector3Array()
	var tan := PackedFloat32Array()
	for k in v.size():
		nrm.append(Vector3.UP)
		tan.append_array([1.0, 0.0, 0.0, 1.0])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nrm
	arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_INDEX] = idx
	var pm := ArrayMesh.new()
	pm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	pm.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Pond"
	mi.mesh = pm
	mi.position = Vector3(POND_C.x, WATER_LEVEL, POND_C.y)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	# The water surface is solid for the drone (a crash, like the real thing).
	var body := StaticBody3D.new()
	body.name = "PondCollision"
	var cs := CollisionShape3D.new()
	var pts := PackedVector3Array()
	for k in 32:
		var a := TAU * k / 32.0
		var e := Vector2(cos(a) * POND_R.x, sin(a) * POND_R.y).rotated(POND_ROT) * 0.98 + POND_C
		pts.append(Vector3(e.x, WATER_LEVEL, e.y))
		pts.append(Vector3(e.x, WATER_LEVEL - 1.0, e.y))
	var cvx := ConvexPolygonShape3D.new()
	cvx.points = pts
	cs.shape = cvx
	body.add_child(cs)
	root.add_child(body)
