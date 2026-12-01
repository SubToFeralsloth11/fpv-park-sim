extends SceneTree
## Windowed visual check: loads the game, flies a short scripted hop and saves
## screenshots from each camera to screenshots/flight_*.png, printing FPS.
## Run: godot --path . -s res://tests/capture_flight.gd

var main: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	await _frames(90)
	await _shot("pad_fpv")
	var drone: Drone = main.drone
	drone.stick_override = {"throttle": 0.0}
	await _frames(3)
	drone.toggle_arm()
	drone.stick_override = {"throttle": 0.42}
	await _frames(70)
	drone.stick_override = {"throttle": 0.34, "pitch": 0.25}
	await _frames(70)
	await _shot("cruise_fpv")
	main._set_camera(1)
	await _frames(20)
	await _shot("cruise_chase")
	main._set_camera(2)
	await _frames(20)
	await _shot("cruise_los")
	main._set_camera(0)
	drone.stick_override = {"throttle": 0.32}
	await _frames(30)
	await _shot("hover_fpv")
	print("drone at ", drone.global_position, " armed=", drone.armed, " crashed=", drone.is_crashed)
	await _frames(90)
	print("FPS fpv+lens=%d" % Engine.get_frames_per_second())
	main.lens.visible = false
	await _frames(90)
	print("FPS fpv-nolens=%d" % Engine.get_frames_per_second())
	main.lens.visible = true
	quit(0)


func _shot(name: String) -> void:
	await process_frame
	var img := get_root().get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://screenshots/flight_%s.png" % name)
	img.save_png(path)
	print("SHOT %s fps=%d prims=%d" % [path, Engine.get_frames_per_second(),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _frames(n: int) -> void:
	for _i in n:
		await process_frame
