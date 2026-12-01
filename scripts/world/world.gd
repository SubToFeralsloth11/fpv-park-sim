extends Node3D
## Builds the park at load: terrain, grass, trees, buildings, props, city backdrop.
## Static nodes (environment, sun, spawn/pilot markers) live in world.tscn.

var terrain: WorldTerrain
var course: WorldCourse
var keepout: Array = []


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	terrain = WorldTerrain.new()
	course = WorldCourse.new(terrain)
	keepout = course.keepouts()
	terrain.build(self)
	var trees := WorldTrees.new()
	var tree_spots := _tree_spots()
	trees.place(self, tree_spots, "Trees")
	WorldBuildings.new().build(self)
	var props := WorldProps.new()
	props.keepout = keepout.duplicate()
	for t in tree_spots:
		var tp: Vector3 = t[0]
		if maxf(absf(tp.x), absf(tp.z)) < 130.0:
			props.keepout.append(Vector3(tp.x, tp.z, 2.0))
	props.build(self, terrain)
	course.build(self)
	WorldDecor.new().build(self, terrain, tree_spots)
	print("World built in %d ms" % (Time.get_ticks_msec() - t0))


func _tree_spots() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var out: Array = []
	var taken: Array[Vector2] = []
	# Park trees: scattered singles and groves, away from paths, plazas, buildings, pond, spawn.
	var tries := 0
	while out.size() < 150 and tries < 5000:
		tries += 1
		var p := Vector2(rng.randf_range(-124, 124), rng.randf_range(-124, 124))
		if not _tree_ok(p, taken, 6.5):
			continue
		taken.append(p)
		out.append([Vector3(p.x, terrain.height_at(p.x, p.y) - 0.1, p.y), rng.randf() * TAU, rng.randf_range(0.85, 1.2), rng.randi() % WorldTrees.VARIANTS, true])
	# Twin oaks: a deliberate gap to thread.
	for k in WorldCourse.TWIN_OAKS.size():
		var p: Vector2 = WorldCourse.TWIN_OAKS[k]
		taken.append(p)
		out.insert(0, [Vector3(p.x, terrain.height_at(p.x, p.y) - 0.1, p.y), PI * k + 0.6, 1.15, 2 + k, true])
	# Dense tree belt round the park edge so there is no visible boundary.
	var y := 128.0
	var step := 10.0
	var gz := -175.0
	while gz < 175.0:
		var gx := -175.0
		while gx < 175.0:
			var p := Vector2(gx + rng.randf_range(-2.8, 2.8), gz + rng.randf_range(-2.8, 2.8))
			var edge := maxf(absf(p.x), absf(p.y))
			if edge > y and not (absf(p.x) < 4.0 and edge < 150):  # keep a road gap visible
				var h := terrain.height_at(p.x, p.y) if edge < WorldTerrain.HALF else 0.0
				out.append([Vector3(p.x, h - 0.1, p.y), rng.randf() * TAU, rng.randf_range(0.9, 1.35), rng.randi() % WorldTrees.VARIANTS, false])
			gx += step
		gz += step
	# Second, staggered belt row (offset half a cell) to close sight gaps between trunks.
	gz = -170.0 + step * 0.5
	while gz < 170.0:
		var gx := -170.0 + step * 0.5
		while gx < 170.0:
			var p := Vector2(gx + rng.randf_range(-2.5, 2.5), gz + rng.randf_range(-2.5, 2.5))
			var edge := maxf(absf(p.x), absf(p.y))
			if edge > 140.0 and edge < 158.0 and not (absf(p.x) < 4.0 and edge < 150):
				var h2 := terrain.height_at(p.x, p.y) if edge < WorldTerrain.HALF else 0.0
				out.append([Vector3(p.x, h2 - 0.1, p.y), rng.randf() * TAU, rng.randf_range(1.0, 1.4), rng.randi() % WorldTrees.VARIANTS, false])
			gx += step
		gz += step
	return out


func _tree_ok(p: Vector2, taken: Array[Vector2], spacing: float) -> bool:
	var s := terrain.splat_at(p.x, p.y)
	if s.r > 0.05 or s.g > 0.05:
		return false
	if WorldTerrain.pond_d(p.x, p.y) < 1.35:
		return false
	if p.distance_to(Vector2(0, 40)) < 20.0 or p.distance_to(Vector2(0, 52)) < 10.0:
		return false
	for r in [Rect2(-50, -46, 40, 34), Rect2(10, -40, 36, 26), Rect2(18, 10, 30, 26), Rect2(-16, -26, 32, 20), Rect2(14, 40, 28, 14)]:
		if r.has_point(p):
			return false
	# Keep the paths' immediate edges clear (canopies overhang anyway).
	for q in [Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5)]:
		var s2 := terrain.splat_at(p.x + q.x, p.y + q.y)
		if s2.r > 0.2 or s2.g > 0.2:
			return false
	for q in taken:
		if q.distance_to(p) < spacing:
			return false
	return not WorldCourse.blocked(keepout, p, 2.0)
