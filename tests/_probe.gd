extends SceneTree
var main: Node
func _initialize() -> void:
	_run()
func _m(label: String) -> void:
	for _i in 100:
		await process_frame
	print("PROBE %s=%d" % [label, Engine.get_frames_per_second()])
func _run() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	get_root().add_child(main)
	await _m("pad")
	var d: Drone = main.drone
	d.toggle_arm()
	await _m("armed idle")
	d.stick_override = {"throttle": 0.0}
	await _m("override idle")
	d.stick_override = {"throttle": 0.42}
	await _m("climb")
	d.stick_override = {"throttle": 0.3}
	await _m("hover")
	main.lens.visible = false
	await _m("hover lens hidden")
	main.lens.visible = true
	d.audio.stream_paused = true
	d.audio.set_process(false)
	await _m("hover no audio")
	main._set_camera(1)
	await _m("chase")
	quit(0)
