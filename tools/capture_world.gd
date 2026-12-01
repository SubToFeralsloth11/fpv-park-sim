extends Node
## Visual check: loads the world, visits viewpoints, saves screenshots/<name>.png and prints fps.
## Run windowed: godot --path . res://tools/capture_world.tscn [-- only=name1,name2]

const VIEWS := [
	["overview", Vector3(25, 28, 70), Vector3(-5, 0, -22)],
	["lawn_low", Vector3(0, 1.5, 40), Vector3(0, 2.5, -20)],
	["pond", Vector3(-24, 2.0, 36), Vector3(-52, 0, 16)],
	["bando_front", Vector3(-26, 2.5, -4), Vector3(-30, 4.5, -30)],
	["bando_f0", Vector3(-19, 1.4, -23.5), Vector3(-40, 1.0, -34)],
	["bando_f1", Vector3(-17.5, 5.0, -37), Vector3(-42, 4.6, -24)],
	["bando_f2", Vector3(-43, 8.6, -22.5), Vector3(-18, 8.2, -37)],
	["bando_roof", Vector3(-16.5, 12.8, -21.5), Vector3(-40, 10.5, -37)],
	["pav_front", Vector3(30, 2.5, -2), Vector3(28, 3.5, -28)],
	["pav_ground", Vector3(26.5, 1.6, -22.2), Vector3(36, 1.6, -32)],
	["pav_atrium", Vector3(24, 1.8, -24.5), Vector3(24.5, 8.0, -30.5)],
	["pav_upper", Vector3(20, 6.1, -33.8), Vector3(36, 5.5, -22.5)],
	["pav_window", Vector3(9, 2.2, -26), Vector3(30, 1.8, -29)],
	["treeline", Vector3(95, 3.5, 20), Vector3(140, 6, -5)],
	["tower", Vector3(16, 18, -38), Vector3(0, 14, -55)],
	["scaffold", Vector3(7, 3, -19), Vector3(-1, 3, -27)],
	["culvert", Vector3(-2, 1.3, 50), Vector3(-9, 1.0, 47)],
]
const SETTLE := 45

var cam: Camera3D
var only: PackedStringArray


func _ready() -> void:
	var hide: PackedStringArray
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("only="):
			only = a.substr(5).split(",")
		if a.begins_with("hide="):
			hide = a.substr(5).split(",")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_tree().create_timer(170.0).timeout.connect(func(): get_tree().quit(2))
	var world: Node3D = load("res://scenes/world.tscn").instantiate()
	add_child(world)
	for h in hide:
		var n := world.find_child(h, true, false)
		if n:
			n.visible = false
	var env: Environment = world.get_node("WorldEnvironment").environment
	if args.has("nossao"): env.ssao_enabled = false
	if args.has("noglow"): env.glow_enabled = false
	if args.has("noshadow"): world.get_node("Sun").shadow_enabled = false
	if args.has("nofog"): env.fog_enabled = false
	var vp := get_viewport()
	for a in args:
		if a.begins_with("mode="): vp.scaling_3d_mode = int(a.substr(5)) as Viewport.Scaling3DMode
		if a.begins_with("scale="): vp.scaling_3d_scale = float(a.substr(6))
	if args.has("notaa"): vp.use_taa = false
	if args.has("ssao"): env.ssao_enabled = true
	print("scaling mode=%d scale=%.2f taa=%s" % [vp.scaling_3d_mode, vp.scaling_3d_scale, vp.use_taa])
	cam = Camera3D.new()
	cam.fov = 100.0
	cam.near = 0.05
	cam.far = 2500.0
	add_child(cam)
	cam.make_current()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	_run.call_deferred()


func _run() -> void:
	for v in VIEWS:
		if not only.is_empty() and not only.has(v[0]):
			continue
		cam.global_position = v[1]
		cam.look_at(v[2])
		for i in SETTLE:
			await get_tree().process_frame
		# Average frame time over 30 frames.
		var t0 := Time.get_ticks_usec()
		for i in 30:
			await get_tree().process_frame
		var fps := 30.0 / ((Time.get_ticks_usec() - t0) / 1e6)
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("res://screenshots/%s.png" % v[0])
		print("VIEW %-12s fps=%.1f prims=%d draws=%d" % [v[0], fps,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit(0)
