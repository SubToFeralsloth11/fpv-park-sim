extends Node
## Builds the session: world, quad on its pad, cameras, lens post-process, OSD,
## and keyboard bindings.

const WORLD_SCENE := "res://scenes/world.tscn"
const DRONE_SCENE := preload("res://scenes/drone.tscn")
const LENS_SHADER := preload("res://shaders/fpv/fpv_lens.gdshader")
const CAMERA_NAMES := ["FPV", "CHASE", "LOS"]
## Shader warm-up viewpoints (from, look at): park, pond, both buildings inside.
const WARMUP_VIEWS := [
	[Vector3(25, 28, 70), Vector3(-5, 0, -22)], [Vector3(0, 1.5, 40), Vector3(0, 2.5, -20)],
	[Vector3(-24, 2, 36), Vector3(-52, 0, 16)], [Vector3(-26, 2.5, -4), Vector3(-30, 4.5, -30)],
	[Vector3(-19, 1.4, -23.5), Vector3(-40, 1, -34)], [Vector3(-17.5, 5, -37), Vector3(-42, 4.6, -24)],
	[Vector3(-43, 8.6, -22.5), Vector3(-18, 8.2, -37)], [Vector3(30, 2.5, -2), Vector3(28, 3.5, -28)],
	[Vector3(24, 1.8, -24.5), Vector3(24.5, 8, -30.5)], [Vector3(20, 6.1, -33.8), Vector3(36, 5.5, -22.5)],
	[Vector3(95, 3.5, 20), Vector3(140, 6, -5)],
]

const BINDINGS := {
	"throttle_up": [KEY_W], "throttle_down": [KEY_S],
	"yaw_left": [KEY_A], "yaw_right": [KEY_D],
	"pitch_forward": [KEY_UP, KEY_I], "pitch_back": [KEY_DOWN, KEY_K],
	"roll_left": [KEY_LEFT, KEY_J], "roll_right": [KEY_RIGHT, KEY_L],
	"punch": [KEY_SPACE], "cut": [KEY_Q],
	"arm": [KEY_E], "reset": [KEY_R], "flight_mode": [KEY_F], "camera": [KEY_C],
	"uptilt": [KEY_T], "help": [KEY_H, KEY_F1], "rates": [KEY_G],
	"stick_slower": [KEY_BRACKETLEFT], "stick_faster": [KEY_BRACKETRIGHT],
	"pause": [KEY_ESCAPE], "graphics": [KEY_V],
}
## Render presets, cycled with V: screen-space/GI effects of the world's
## Environment, sun shadow cost, mesh LOD aggressiveness, and the highest 3D
## resolution scale dynamic resolution may use.
const GRAPHICS := [
	{"name": "PERFORMANCE", "scale": 0.8, "ssao": false, "ssil": false, "glow": false, "ssr": false, "vfog": false, "sdfgi": false,
		"splits": 2, "shadow_dist": 60.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, "pcss": 0.0, "lod": 2.0},
	{"name": "BALANCED", "scale": 0.9, "ssao": true, "ssil": false, "glow": true, "ssr": false, "vfog": false, "sdfgi": false,
		"splits": 4, "shadow_dist": 80.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "pcss": 0.0, "lod": 1.5},
	{"name": "HIGH", "scale": 1.0, "ssao": true, "ssil": true, "glow": true, "ssr": true, "vfog": true, "sdfgi": false,
		"splits": 4, "shadow_dist": 110.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "pcss": 0.5, "lod": 1.0},
	{"name": "ULTRA", "scale": 1.0, "ssao": true, "ssil": true, "glow": true, "ssr": true, "vfog": true, "sdfgi": true,
		"splits": 4, "shadow_dist": 140.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "pcss": 0.5, "lod": 1.0},
]
## Frame-rate floor. Vsync paces frames; dynamic resolution lowers the 3D render
## scale (FSR upscaled) instead of letting a frame miss its 60 fps slot. No
## max_fps cap: its sleep-based limiter misses vsync slots on 120 Hz panels.
const TARGET_FPS := 60
const MIN_RENDER_SCALE := 0.5
const LATE_FRAME := 1.15 / TARGET_FPS  # s; a frame this long missed its slot
const HITCH := 0.1  # s

var graphics := 0
var dynamic_resolution := true
var render_scale := 1.0
var _scale_cooldown := 0.0
var _window_time := 0.0
var _window_frames := 0
var _late_frames := 0
var _stable_time := 0.0
var _ceiling := 1.0  # a scale that recently ran late
var _ceiling_timer := 0.0
var _last_frame_usec := 0
var _warming := true
var _floor_late := 0.0  # seconds late while already at MIN_RENDER_SCALE

var world: Node3D
var drone: Drone
var chase_camera: Camera3D
var los_camera: Camera3D
## All 3D is drawn once, into `view`, by `view_camera`, which copies the active
## camera each frame; `lens` shows it through the FPV lens shader. Reading the
## screen texture instead would copy the frame and halve the frame rate.
var view: SubViewport
var view_camera: Camera3D
var lens: TextureRect
var osd: OSD
var camera_mode := 0
var pilot_position := Vector3(0, 1.7, 4)


static func register_bindings() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key in BINDINGS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)


func _ready() -> void:
	register_bindings()
	process_mode = Node.PROCESS_MODE_ALWAYS
	# The park is generated on load; show something while it builds.
	var loading := CanvasLayer.new()
	loading.layer = 10
	var label := Label.new()
	label.text = "Building the park..."
	label.add_theme_font_size_override("font_size", 28)
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BOTH
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.07)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.add_child(bg)
	loading.add_child(label)
	add_child(loading)
	await get_tree().process_frame
	await get_tree().process_frame

	var started := Time.get_ticks_msec()
	world = _load_world()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	print("World built in %d ms" % (Time.get_ticks_msec() - started))

	var spawn := Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0))
	var spawn_node := get_tree().get_first_node_in_group("drone_spawn") as Node3D
	if spawn_node:
		spawn = spawn_node.global_transform
	var pilot_node := get_tree().get_first_node_in_group("pilot_position") as Node3D
	pilot_position = pilot_node.global_position if pilot_node else spawn * Vector3(0, 1.7, 4)

	drone = DRONE_SCENE.instantiate()
	drone.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(drone)
	drone.set_spawn(spawn)

	chase_camera = Camera3D.new()
	chase_camera.fov = 75.0
	chase_camera.near = 0.05
	chase_camera.far = 3000.0
	chase_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(chase_camera)
	los_camera = Camera3D.new()
	los_camera.near = 0.1
	los_camera.far = 3000.0
	los_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(los_camera)
	los_camera.global_position = pilot_position

	var root := get_viewport()
	view = SubViewport.new()
	view.size = Vector2i(root.get_visible_rect().size)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.msaa_3d = root.msaa_3d
	view.screen_space_aa = root.screen_space_aa
	view.use_taa = root.use_taa
	view.use_debanding = root.use_debanding
	view.use_occlusion_culling = root.use_occlusion_culling
	view.mesh_lod_threshold = root.mesh_lod_threshold
	view.scaling_3d_mode = root.scaling_3d_mode
	view.scaling_3d_scale = root.scaling_3d_scale
	view.fsr_sharpness = root.fsr_sharpness
	view.anisotropic_filtering_level = root.anisotropic_filtering_level
	view.positional_shadow_atlas_size = root.positional_shadow_atlas_size
	view.audio_listener_enable_3d = true
	add_child(view)
	view_camera = Camera3D.new()
	view_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.add_child(view_camera)
	view_camera.current = true
	root.disable_3d = true
	root.size_changed.connect(func() -> void: view.size = Vector2i(root.get_visible_rect().size))

	var lens_layer := CanvasLayer.new()
	lens_layer.layer = 0
	add_child(lens_layer)
	lens = TextureRect.new()
	lens.texture = view.get_texture()
	lens.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lens.stretch_mode = TextureRect.STRETCH_SCALE
	lens.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lens.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = LENS_SHADER
	mat.set_shader_parameter("src_vfov_deg", drone.fpv_camera.fov)
	lens.material = mat
	lens_layer.add_child(lens)

	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	osd = OSD.new()
	osd.drone = drone
	ui_layer.add_child(osd)

	_set_camera(0)
	_place_chase_camera(1.0)
	apply_graphics(graphics)
	# Render every area once behind the loading screen so shaders and pipelines
	# compile now instead of stuttering the first time you fly somewhere.
	for v: Array in WARMUP_VIEWS:
		view_camera.global_transform = Transform3D(Basis.IDENTITY, v[0]).looking_at(v[1], Vector3.UP)
		await get_tree().process_frame
		await get_tree().process_frame
	_warming = false
	loading.queue_free()


func _load_world() -> Node3D:
	if ResourceLoader.exists(WORLD_SCENE):
		return (load(WORLD_SCENE) as PackedScene).instantiate()
	return _fallback_world()


## Plain test field so the quad can fly before/without the park.
func _fallback_world() -> Node3D:
	var root := Node3D.new()
	root.name = "FallbackWorld"
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	shape.shape = box
	shape.position.y = -0.5
	ground.add_child(shape)
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	mesh.mesh = plane
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.4, 0.18)
	mesh.material_override = gm
	ground.add_child(mesh)
	root.add_child(ground)
	for i in 12:
		var wall := StaticBody3D.new()
		var ws := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(2, 6, 2)
		ws.shape = wb
		wall.add_child(ws)
		var wm := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = wb.size
		wm.mesh = bm
		wall.add_child(wm)
		wall.position = Vector3(sin(i * 0.52) * 30.0, 3, -cos(i * 0.52) * 30.0 - 10.0)
		root.add_child(wall)
	return root


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or _warming:
		return
	if event.is_action_pressed("pause"):
		get_tree().paused = not get_tree().paused
		if get_tree().paused and not osd.help_visible():
			osd.toggle_help()
		return
	if get_tree().paused:
		if event.is_action_pressed("help"):
			osd.toggle_help()
		return
	if event.is_action_pressed("arm"):
		drone.toggle_arm()
		if drone.armed and osd.help_visible():
			osd.toggle_help()
	elif event.is_action_pressed("reset"):
		drone.reset_to_spawn()
	elif event.is_action_pressed("flight_mode"):
		var m := drone.model
		m.mode = FlightModel.Mode.ANGLE if m.mode == FlightModel.Mode.ACRO else FlightModel.Mode.ACRO
		m.reset_controller()
	elif event.is_action_pressed("camera"):
		_set_camera((camera_mode + 1) % CAMERA_NAMES.size())
	elif event.is_action_pressed("uptilt"):
		drone.cycle_uptilt()
	elif event.is_action_pressed("help"):
		osd.toggle_help()
	elif event.is_action_pressed("rates"):
		drone.model.apply_rate_preset(drone.model.rate_preset + 1)
	elif event.is_action_pressed("stick_slower"):
		drone.sticks.ramp_time = minf(drone.sticks.ramp_time + 0.04, 0.6)
	elif event.is_action_pressed("stick_faster"):
		drone.sticks.ramp_time = maxf(drone.sticks.ramp_time - 0.04, 0.08)
	elif event.is_action_pressed("graphics"):
		apply_graphics((graphics + 1) % GRAPHICS.size())


## Switches preset. `keep_scale` keeps the current dynamic resolution (used when
## stepping down automatically) instead of starting at the preset's maximum.
func apply_graphics(index: int, keep_scale := false) -> void:
	graphics = index
	var g: Dictionary = GRAPHICS[index]
	_ceiling_timer = 0.0
	_set_render_scale(minf(render_scale, g.scale) if keep_scale else g.scale)
	view.mesh_lod_threshold = g.lod
	var envs := world.find_children("*", "WorldEnvironment", true, false)
	if not envs.is_empty():
		var env: Environment = (envs[0] as WorldEnvironment).environment
		env.ssao_enabled = g.ssao
		env.ssil_enabled = g.ssil
		env.glow_enabled = g.glow
		env.ssr_enabled = g.ssr
		env.volumetric_fog_enabled = g.vfog
		env.sdfgi_enabled = g.sdfgi
	for node in world.find_children("*", "DirectionalLight3D", true, false):
		var sun := node as DirectionalLight3D
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if g.splits == 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = g.shadow_dist
		sun.light_angular_distance = g.pcss
	RenderingServer.directional_soft_shadow_filter_set_quality(g.soft)
	RenderingServer.positional_soft_shadow_filter_set_quality(g.soft)
	osd.graphics_name = g.name


## Keeps the locked 60 fps by steering the 3D render scale from frame timing
## (Metal gives no GPU timestamps here): drop resolution as soon as frames run
## late, creep back up after 2.5 clean seconds, and remember a scale that was
## too expensive for a while so it doesn't oscillate. Changes are coarse and
## rate-limited because each one reallocates the render buffers.
func _update_dynamic_resolution(delta: float) -> void:
	if not dynamic_resolution:
		return
	# Real wall-clock frame time: `delta` is smoothed and can hide missed frames.
	var now := Time.get_ticks_usec()
	var frame_time := (now - _last_frame_usec) / 1e6 if _last_frame_usec > 0 else delta
	_last_frame_usec = now
	# A single very long frame is a one-off hitch (loading, reset, window drag),
	# not GPU load; resolution wouldn't fix it, so it doesn't count.
	if frame_time > HITCH:
		return
	_window_frames += 1
	if frame_time > LATE_FRAME:
		_late_frames += 1
	_window_time += delta
	_scale_cooldown -= delta
	_ceiling_timer -= delta
	if _window_time < 0.5:
		return
	var late_share := float(_late_frames) / _window_frames
	_window_time = 0.0
	_late_frames = 0
	_window_frames = 0
	if _scale_cooldown > 0.0:
		return  # the window still contains the hitch of the last change
	var max_scale: float = GRAPHICS[graphics].scale
	if late_share > 0.05:  # two or more missed frames in half a second
		_stable_time = 0.0
		if render_scale > MIN_RENDER_SCALE:
			_floor_late = 0.0
			_ceiling = render_scale
			_ceiling_timer = 10.0
			# The more frames missed, the bigger the step: converge within a couple of seconds.
			_set_render_scale(render_scale - clampf(late_share * 0.3, 0.05, 0.2))
		elif graphics > 0:
			# Resolution is already at the floor: the cost isn't pixels (SDFGI,
			# fog volumes, shadows), so step down to the next preset.
			_floor_late += 0.5
			if _floor_late >= 1.0:
				_floor_late = 0.0
				apply_graphics(graphics - 1, true)
				osd.notify("GFX %s TO HOLD 60 FPS" % GRAPHICS[graphics].name)
	elif late_share == 0.0:
		_stable_time += 0.5
		var limit := max_scale if _ceiling_timer <= 0.0 else minf(max_scale, _ceiling - 0.05)
		if _stable_time >= 2.5 and render_scale < limit - 0.001:
			_stable_time = 0.0
			_set_render_scale(minf(render_scale + 0.05, limit))
	else:
		_stable_time = 0.0


func _set_render_scale(scale: float) -> void:
	render_scale = clampf(snappedf(scale, 0.05), MIN_RENDER_SCALE, GRAPHICS[graphics].scale)
	view.scaling_3d_scale = render_scale
	osd.render_scale = render_scale
	_scale_cooldown = 0.6


func _set_camera(mode: int) -> void:
	camera_mode = mode
	if CAMERA_NAMES[mode] == "CHASE":
		_place_chase_camera(1.0)
	# Only the onboard camera has the fisheye lens look.
	var fpv := mode == 0
	var mat := lens.material as ShaderMaterial
	mat.set_shader_parameter("strength", 0.5 if fpv else 0.0)
	mat.set_shader_parameter("aberration", 0.004 if fpv else 0.0)
	mat.set_shader_parameter("vignette", 0.45 if fpv else 0.15)
	mat.set_shader_parameter("grain", 0.018 if fpv else 0.0)
	osd.camera_mode_name = CAMERA_NAMES[mode]


func _process(delta: float) -> void:
	if _warming:
		return  # still loading
	var t := drone.get_global_transform_interpolated()
	match camera_mode:
		1:
			_place_chase_camera(1.0 - exp(-delta * 6.0))
		2:
			var dist := los_camera.global_position.distance_to(t.origin)
			if dist > 0.5:
				var overhead := absf((t.origin - los_camera.global_position).normalized().y) > 0.99
				los_camera.look_at(t.origin, Vector3.FORWARD if overhead else Vector3.UP)
			var want := clampf(rad_to_deg(2.0 * atan(4.0 / maxf(dist, 0.1))), 8.0, 70.0)
			los_camera.fov = lerpf(los_camera.fov, want, 1.0 - exp(-delta * 2.0))
	var src: Camera3D = drone.fpv_camera
	if camera_mode == 1:
		src = chase_camera
	elif camera_mode == 2:
		src = los_camera
	view_camera.global_transform = src.get_global_transform_interpolated()
	view_camera.fov = src.fov
	view_camera.near = src.near
	view_camera.far = src.far
	view_camera.cull_mask = src.cull_mask
	_update_dynamic_resolution(delta)
	# Onboard you hear the quad full blast; from the ground it fades with distance.
	var dist_to_quad := view_camera.global_position.distance_to(t.origin)
	drone.audio.distance_gain = 0.8 if camera_mode == 0 else clampf(3.0 / maxf(dist_to_quad, 3.0), 0.05, 1.0)


func _place_chase_camera(weight: float) -> void:
	var t := drone.get_global_transform_interpolated()
	var fwd := -t.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = -chase_camera.global_basis.z
		fwd.y = 0.0
	fwd = fwd.normalized()
	var want := t.origin - fwd * 1.8 + Vector3.UP * 0.55
	chase_camera.global_position = chase_camera.global_position.lerp(want, weight)
	if chase_camera.global_position.distance_to(t.origin) > 0.1:
		chase_camera.look_at(t.origin + fwd * 1.5, Vector3.UP)
