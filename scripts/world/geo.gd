class_name WorldGeo
extends RefCounted
## Geometry helpers: batches boxes per material into merged meshes plus one static body,
## and cuts rectangular openings out of walls and slabs.

const FACES := [
	[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
]


class Batch:
	var surfaces := {}  # Material -> {v, n, t, uv, i}
	var shapes: Array = []  # [Transform3D, Vector3 size]
	var cast_shadows := true

	func box(center: Vector3, size: Vector3, mat: Material, collide := true, basis := Basis()) -> void:
		if size.x <= 0.001 or size.y <= 0.001 or size.z <= 0.001:
			return
		if not surfaces.has(mat):
			surfaces[mat] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "t": PackedFloat32Array(), "uv": PackedVector2Array(), "i": PackedInt32Array()}
		var s: Dictionary = surfaces[mat]
		var h := size * 0.5
		for f in WorldGeo.FACES:
			var n: Vector3 = f[0]
			var u: Vector3 = f[1]
			var w: Vector3 = f[2]
			var base: int = s.v.size()
			var hn: float = absf(n.dot(h))
			var hu: float = absf(u.dot(h))
			var hw: float = absf(w.dot(h))
			var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
			for c in corners:
				var local: Vector3 = n * hn + u * (c.x * hu) + w * (c.y * hw)
				s.v.append(center + basis * local)
				s.n.append((basis * n).normalized())
				var tg: Vector3 = (basis * u).normalized()
				s.t.append_array([tg.x, tg.y, tg.z, 1.0])
				s.uv.append(Vector2(c.x * hu, -c.y * hw))
			s.i.append_array([base, base + 2, base + 1, base, base + 3, base + 2])
		if collide:
			shapes.append([Transform3D(basis, center), size])

	func build(parent: Node, name: String) -> Node3D:
		var root := Node3D.new()
		root.name = name
		parent.add_child(root)
		var mesh := ArrayMesh.new()
		for mat in surfaces:
			var s: Dictionary = surfaces[mat]
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = s.v
			arr[Mesh.ARRAY_NORMAL] = s.n
			arr[Mesh.ARRAY_TANGENT] = s.t
			arr[Mesh.ARRAY_TEX_UV] = s.uv
			arr[Mesh.ARRAY_INDEX] = s.i
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
		if mesh.get_surface_count() > 0:
			var mi := MeshInstance3D.new()
			mi.name = "Mesh"
			mi.mesh = mesh
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
			root.add_child(mi)
		if not shapes.is_empty():
			var body := StaticBody3D.new()
			body.name = "Collision"
			for sh in shapes:
				var cs := CollisionShape3D.new()
				var b := BoxShape3D.new()
				b.size = sh[1]
				cs.shape = b
				cs.transform = sh[0]
				body.add_child(cs)
			root.add_child(body)
		return root


## Splits the 1-D interval [a, b] by the given openings into solid / open spans.
## Wall along `axis` ("x" or "z") at fixed coordinate `at`, from `a` to `b`, between y0 and y1.
## openings: Array of [start, end, bottom, top] along the wall (absolute coords).
static func wall(batch: Batch, axis: String, at: float, a: float, b: float, y0: float, y1: float, thick: float, mat: Material, openings: Array = []) -> void:
	var cuts := [a, b]
	for o in openings:
		cuts.append(clampf(o[0], a, b))
		cuts.append(clampf(o[1], a, b))
	cuts.sort()
	for i in range(cuts.size() - 1):
		var s0: float = cuts[i]
		var s1: float = cuts[i + 1]
		if s1 - s0 < 0.005:
			continue
		var mid := (s0 + s1) * 0.5
		var spans := [[y0, y1]]
		for o in openings:
			if mid > o[0] and mid < o[1]:
				var next := []
				for sp in spans:
					if o[2] > sp[0]:
						next.append([sp[0], minf(o[2], sp[1])])
					if o[3] < sp[1]:
						next.append([maxf(o[3], sp[0]), sp[1]])
				spans = next
		for sp in spans:
			if sp[1] - sp[0] < 0.005:
				continue
			var cy: float = (sp[0] + sp[1]) * 0.5
			var hy: float = sp[1] - sp[0]
			if axis == "x":
				batch.box(Vector3(mid, cy, at), Vector3(s1 - s0, hy, thick), mat)
			else:
				batch.box(Vector3(at, cy, mid), Vector3(thick, hy, s1 - s0), mat)


## Horizontal slab covering rect (Rect2 in x/z) minus rectangular holes (Rect2 list).
static func slab(batch: Batch, rect: Rect2, y_top: float, thick: float, mat: Material, holes: Array = [], under_mat: Material = null) -> void:
	var xs := [rect.position.x, rect.end.x]
	for h in holes:
		xs.append(clampf(h.position.x, rect.position.x, rect.end.x))
		xs.append(clampf(h.end.x, rect.position.x, rect.end.x))
	xs.sort()
	for i in range(xs.size() - 1):
		var x0: float = xs[i]
		var x1: float = xs[i + 1]
		if x1 - x0 < 0.005:
			continue
		var mx := (x0 + x1) * 0.5
		var spans := [[rect.position.y, rect.end.y]]
		for h in holes:
			if mx > h.position.x and mx < h.end.x:
				var next := []
				for sp in spans:
					if h.position.y > sp[0]:
						next.append([sp[0], minf(h.position.y, sp[1])])
					if h.end.y < sp[1]:
						next.append([maxf(h.end.y, sp[0]), sp[1]])
				spans = next
		for sp in spans:
			if sp[1] - sp[0] < 0.005:
				continue
			var c := Vector3(mx, y_top - thick * 0.5, (sp[0] + sp[1]) * 0.5)
			var sz := Vector3(x1 - x0, thick, sp[1] - sp[0])
			if under_mat:
				batch.box(c + Vector3(0, thick * 0.25, 0), Vector3(sz.x, thick * 0.5, sz.z), mat)
				batch.box(c - Vector3(0, thick * 0.25, 0), Vector3(sz.x, thick * 0.5, sz.z), under_mat)
			else:
				batch.box(c, sz, mat)


## Straight stair flight from `start` (bottom front centre) going in direction `dir` (unit x/z).
static func stairs(batch: Batch, start: Vector3, dir: Vector3, width: float, rise: float, steps: int, mat: Material) -> void:
	var step_h := rise / steps
	var run := 0.28
	var side := Vector3(-dir.z, 0, dir.x)
	var basis := Basis(side, Vector3.UP, -dir)
	for i in steps:
		var c := start + dir * (run * (i + 0.5)) + Vector3(0, step_h * (i + 0.5), 0)
		# Each step is a solid block down to the stringer line, so the flight reads as a slab.
		var depth := step_h * (i + 1)
		var cc := Vector3(c.x, start.y + depth * 0.5, c.z)
		batch.box(cc, Vector3(width, depth, run), mat, true, basis)


static var _noise: ImageTexture


## Shared seamless noise: R = 4-octave FBM, G = single octave value noise (8 features per tile).
static func noise_tex() -> ImageTexture:
	if _noise == null:
		var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
		var fbm := FastNoiseLite.new()
		fbm.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
		fbm.frequency = 8.0 / 256.0
		fbm.fractal_octaves = 4
		var one := FastNoiseLite.new()
		one.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
		one.frequency = 8.0 / 256.0
		one.fractal_type = FastNoiseLite.FRACTAL_NONE
		one.seed = 3
		var a := fbm.get_seamless_image(256, 256, false, false, 0.1)
		var b := one.get_seamless_image(256, 256, false, false, 0.1)
		for y in 256:
			for x in 256:
				img.set_pixel(x, y, Color(a.get_pixel(x, y).r, b.get_pixel(x, y).r, 0, 1))
		img.generate_mipmaps()
		_noise = ImageTexture.create_from_image(img)
	return _noise


static func tri_mat(albedo: Texture2D, normal: Texture2D, rough: Texture2D, scale: float, tint := Color.WHITE, grime := 0.0, rough_offset := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://shaders/world/triplanar.gdshader")
	m.set_shader_parameter("albedo_tex", albedo)
	m.set_shader_parameter("normal_tex", normal)
	m.set_shader_parameter("rough_tex", rough)
	m.set_shader_parameter("scale", scale)
	m.set_shader_parameter("tint", Vector3(tint.r, tint.g, tint.b))
	m.set_shader_parameter("grime", grime)
	m.set_shader_parameter("rough_offset", rough_offset)
	m.set_shader_parameter("noise_tex", noise_tex())
	return m


static func tex(name: String, map: String) -> Texture2D:
	return load("res://assets/textures/%s/%s_%s.jpg" % [name, name, map])


static func tri(name: String, scale: float, tint := Color.WHITE, grime := 0.0, rough_offset := 0.0) -> ShaderMaterial:
	return tri_mat(tex(name, "color"), tex(name, "normalgl"), tex(name, "roughness"), scale, tint, grime, rough_offset)


static func flat(color: Color, rough := 0.5, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	return m
