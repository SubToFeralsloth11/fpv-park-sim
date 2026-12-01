extends SceneTree
## Windowed benchmark of the 60 fps lock: for each graphics preset and four FPV
## spots (pad, pond, pavilion atrium, bando), hovers for a few seconds with the
## frame cap and dynamic resolution on, then prints the average fps, the share of
## frames that missed the 60 fps deadline and the 3D scale dynamic resolution
## settled on.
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
			d.stick_override = {"throttle": 0.3}
			await _frames(240)  # let dynamic resolution settle
			var late := 0
			var frames := 180
			var t0 := Time.get_ticks_usec()
			var last := t0
			for _i in frames:
				await process_frame
				var now := Time.get_ticks_usec()
				if now - last > 18500:
					late += 1
				last = now
			var fps := frames / ((last - t0) / 1e6)
			var late_pct := 100.0 * late / frames
			worst_late = maxf(worst_late, late_pct)
			line += "  %s=%.0ffps late=%.0f%% res=%.2f cpu=%.1f/%.1fms draws=%d" % [s[0], fps, late_pct, main.render_scale,
				Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]
		print(line)
	print("WORST late-frame share: %.1f%%" % worst_late)
	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame
