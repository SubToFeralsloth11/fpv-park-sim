extends SceneTree
## Windowed visual check: loads the game, flies a short scripted hop and saves
## screenshots from each camera to screenshots/flight_*.png.
## Run: godot --path . -s res://tests/capture_flight.gd

var main: Node


func _initialize() -> void:
	_run()


func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	main.pause_on_focus_loss = false
	get_root().add_child(main)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	await _frames(90)
	var drone: Drone = main.drone
	if main.osd.help_visible():
		main.osd.toggle_help()
	drone.model.mode = FlightModel.Mode.ANGLE
	await _shot("pad_fpv")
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
	# Hover inside each building.
	for spot in [["bando_f0", Vector3(-19, 1.2, -23.5), Vector3(-40, 1.0, -34)],
			["bando_f1", Vector3(-17.5, 4.8, -37), Vector3(-42, 4.6, -24)],
			["pav_ground", Vector3(26.5, 1.2, -22.2), Vector3(36, 1.6, -32)],
			["pav_atrium", Vector3(24, 1.6, -24.5), Vector3(30, 6.0, -32)]]:
		var from: Vector3 = spot[1]
		var to: Vector3 = spot[2]
		var flat := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
		drone.set_spawn(Transform3D(Basis.looking_at(flat, Vector3.UP), from))
		drone.reset_to_spawn()
		drone.stick_override = {"throttle": 0.0}
		await _frames(4)
		drone.toggle_arm()
		drone.stick_override = {"throttle": 0.33}
		await _frames(100)
		await _shot(spot[0])
	# Prop wash: hover low over the lawn by the pad.
	await _hover_at("dust", Vector3(0, 0.15, 36), Vector3(0, 0, 0), 0.27, 150)
	main._set_camera(1)
	await _frames(40)
	await _shot("dust_chase")
	main._set_camera(0)
	await _shot("dust_fpv")
	# Disarming after a flight shows the stats screen.
	drone.toggle_arm()
	await _frames(10)
	await _shot("stats")
	# Analog video behind the concrete building, far from the pilot.
	main.settings.set_value("video", 1)
	(main.lens.material as ShaderMaterial).set_shader_parameter("analog", 1.0)
	await _hover_at("analog", Vector3(-30, 3, -48), Vector3(-30, 3, -80), 0.33, 120)
	await _shot("analog_behind_bando")
	main.settings.set_value("video", 0)
	(main.lens.material as ShaderMaterial).set_shader_parameter("analog", 0.0)
	# Race course from the chase camera.
	main._toggle_race()
	await _hover_at("race", Vector3(0, 2, 40), Vector3(0, 2, 0), 0.31, 60)
	main._set_camera(1)
	await _frames(40)
	await _shot("race_chase")
	main._set_camera(0)
	await _shot("race_fpv")
	main._open_menu()
	await _frames(5)
	await _shot("menu")
	main.menu.close()
	quit(0)


func _hover_at(_label: String, from: Vector3, to: Vector3, throttle: float, frames: int) -> void:
	var drone: Drone = main.drone
	var flat := Vector3(to.x - from.x, 0, to.z - from.z).normalized()
	drone.set_spawn(Transform3D(Basis.looking_at(flat, Vector3.UP), from))
	drone.reset_to_spawn()
	drone.stick_override = {"throttle": 0.0}
	await _frames(4)
	drone.toggle_arm()
	drone.stick_override = {"throttle": throttle}
	await _frames(frames)


func _shot(name: String) -> void:
	await process_frame
	var img := get_root().get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://screenshots/flight_%s.png" % name)
	img.save_png(path)
	# No fps here: encoding the PNG stalls the frame. Use bench_graphics.gd for fps.
	print("SHOT %s prims=%d" % [path, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])


func _frames(n: int) -> void:
	for _i in n:
		await process_frame
