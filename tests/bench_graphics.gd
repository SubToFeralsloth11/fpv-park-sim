extends SceneTree
## Windowed benchmark of the 60 fps floor: for each graphics preset and four FPV
## spots (pad, pond, pavilion atrium, bando), hovers and then flies a climbing
## turn with dynamic resolution on, printing average fps and the share of frames
## that missed the 60 fps slot (hover/flying), and the 3D scale it settled on.
## Run: godot --path . -s res://tests/bench_graphics.gd [-- presets=0,1]

const SPOTS := [
	["pad", Vector3(0, 2, 40), Vector3(0, 2, 0)],
	["pond", Vector3(-24, 2, 36), Vector3(-52, 0, 16)],
	["atrium", Vector3(24, 1.6, -24.5), Vector3(30, 6, -32)],
	["bando", Vector3(-19, 1.2, -23.5), Vector3(-40, 1, -34)],
]

var main: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	var presets := [0, 1, 2, 3]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("presets="):
			presets = Array(arg.trim_prefix("presets=").split(",")).map(func(x: String) -> int: return int(x))
	main = load("res://scenes/main.tscn").instantiate()
	main.pause_on_focus_loss = false
	get_root().add_child(main)
	await _frames(30)
	if main.osd.help_visible():
		main.osd.toggle_help()
	var d: Drone = main.drone
	d.model.mode = FlightModel.Mode.ANGLE
	var worst_late := 0.0
	for g: int in presets:
		main.apply_graphics(g)
		var line := "GFX %-12s" % main.GRAPHICS[g].name
		for s in SPOTS:
			var from: Vector3 = s[1]
			var to: Vector3 = s[2]
			d.set_spawn(Transform3D(Basis.looking_at(Vector3(to.x - from.x, 0, to.z - from.z).normalized(), Vector3.UP), from))
			d.reset_to_spawn()
			d.stick_override = {"throttle": 0.0}
			await _frames(3)
			d.toggle_arm()
			# Hover, then fly a slow climbing turn so the view keeps moving.
			d.stick_override = {"throttle": 0.3}
			await _frames(180)  # let dynamic resolution settle after the teleport
			var hover := await _measure(180)
			d.stick_override = {"throttle": 0.33, "pitch": 0.25, "yaw": 0.2}
			await _frames(60)
			var flying := await _measure(240)
			worst_late = maxf(worst_late, maxf(hover.y, flying.y))
			line += "  %s=%.0f/%.0ffps late=%.0f/%.0f%% res=%.2f" % [s[0], hover.x, flying.x, hover.y, flying.y, main.render_scale]
		print(line + "  (ended on %s)" % main.GRAPHICS[main.graphics].name)
	print("WORST late-frame share: %.1f%%" % worst_late)
	quit(0)


## Returns (average fps, % of frames that missed the 60 fps slot).
func _measure(frames: int) -> Vector2:
	var late := 0
	var t0 := Time.get_ticks_usec()
	var last := t0
	for _i in frames:
		await process_frame
		var now := Time.get_ticks_usec()
		if now - last > 18500:
			late += 1
		last = now
	return Vector2(frames / ((last - t0) / 1e6), 100.0 * late / frames)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame
