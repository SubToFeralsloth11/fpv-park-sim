extends Node
## Builds the session: world, quad on its pad, cameras, lens post-process, OSD,
## pause menu with saved settings, gameplay (tricks, gaps, race), ambience,
## video-link simulation, dynamic resolution and keyboard bindings.

const WORLD_SCENE := "res://scenes/world.tscn"
const DRONE_SCENE := preload("res://scenes/drone.tscn")
const LENS_SHADER := preload("res://shaders/fpv/fpv_lens.gdshader")
const CAMERA_NAMES := ["FPV", "CHASE", "LOS"]
const CHASE_MAX_LAG := deg_to_rad(25.0)
const CHASE_YAW_RATE := 10.0  # 1/s: how quickly the orbit swings in behind
const CHASE_OFFSET := Vector2(1.8, 0.5)  # m behind, m above the quad
## Shader warm-up viewpoints (from, look at): park, pond, both buildings inside.
const WARMUP_VIEWS := [
	[Vector3(25, 28, 70), Vector3(-5, 0, -22)], [Vector3(0, 1.5, 40), Vector3(0, 2.5, -20)],
	[Vector3(-24, 2, 36), Vector3(-52, 0, 16)], [Vector3(-26, 2.5, -4), Vector3(-30, 4.5, -30)],
	[Vector3(-19, 1.4, -23.5), Vector3(-40, 1, -34)], [Vector3(-17.5, 5, -37), Vector3(-42, 4.6, -24)],
	[Vector3(-43, 8.6, -22.5), Vector3(-18, 8.2, -37)], [Vector3(30, 2.5, -2), Vector3(28, 3.5, -28)],
	[Vector3(24, 1.8, -24.5), Vector3(24.5, 8, -30.5)], [Vector3(20, 6.1, -33.8), Vector3(36, 5.5, -22.5)],
	[Vector3(95, 3.5, 20), Vector3(140, 6, -5)],
]
const TIPS := [
	"Hold SHIFT with an arrow key to flip or roll. Let go and it levels itself.",
	"Chop the throttle (Q) before a flip, catch it with throttle on the way out.",
	"Lost? The arrow at the top of the OSD points home.",
	"Upside down in the grass? E arms turtle mode, then push a stick.",
	"Flying behind the concrete building weakens the video link.",
	"N turns on the race course. Beat your best lap.",
	"F switches HORIZON (easy) / ACRO (real freestyle) / ANGLE (no flips).",
	"ESC opens the menu: rates, camera tilt, FOV, wind, video mode and more.",
]

const BINDINGS := {
	"throttle_up": [KEY_W], "throttle_down": [KEY_S],
	"yaw_left": [KEY_A], "yaw_right": [KEY_D],
	"pitch_forward": [KEY_UP, KEY_I], "pitch_back": [KEY_DOWN, KEY_K],
	"roll_left": [KEY_LEFT, KEY_J], "roll_right": [KEY_RIGHT],
	"punch": [KEY_Z], "cut": [KEY_Q], "replay": [KEY_L], "slowmo": [KEY_SPACE],
	"arm": [KEY_E], "reset": [KEY_R], "flight_mode": [KEY_F], "camera": [KEY_C],
	"uptilt": [KEY_T], "help": [KEY_H, KEY_F1], "rates": [KEY_G],
	"stick_slower": [KEY_BRACKETLEFT], "stick_faster": [KEY_BRACKETRIGHT],
	"pause": [KEY_ESCAPE], "graphics": [KEY_V],
	"spawn": [KEY_P], "recover": [KEY_B], "race": [KEY_N],
	"fullscreen": [KEY_F11], "screenshot": [KEY_F12],
	"full_throw": [KEY_SHIFT], "throttle_mode": [KEY_M], "trick_hold": [KEY_X],
}
## Render presets, cycled with V: screen-space effects of the world's
## Environment, sun shadow cost, mesh LOD aggressiveness, and the highest 3D
## resolution scale dynamic resolution may use. No SDFGI: switching it on at
## runtime compiles its shaders on the spot and took the game down on Metal,
## and it costs hundreds of MB of RAM on an 8 GB machine.
const GRAPHICS := [
	{"name": "PERFORMANCE", "scale": 0.8, "ssao": false, "ssil": false, "glow": false, "ssr": false, "vfog": false,
		"splits": 2, "shadow_dist": 60.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, "pcss": 0.0, "lod": 2.0},
	{"name": "BALANCED", "scale": 0.9, "ssao": true, "ssil": false, "glow": true, "ssr": false, "vfog": false,
		"splits": 4, "shadow_dist": 80.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_LOW, "pcss": 0.0, "lod": 1.5},
	{"name": "HIGH", "scale": 1.0, "ssao": true, "ssil": true, "glow": true, "ssr": true, "vfog": true,
		"splits": 4, "shadow_dist": 110.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, "pcss": 0.5, "lod": 1.0},
	{"name": "ULTRA", "scale": 1.0, "ssao": true, "ssil": true, "glow": true, "ssr": true, "vfog": true,
		"splits": 4, "shadow_dist": 140.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_HIGH, "pcss": 0.5, "lod": 1.0},
]
## Phone / browser presets (Compatibility renderer, so no SSAO/SSIL/SSR/fog):
## MOBILE drops sun shadows, the biggest per-frame cost there; MOBILE HD keeps a
## short shadow range at full resolution.
const LITE_GRAPHICS := [
	{"name": "MOBILE", "scale": 0.75, "ssao": false, "ssil": false, "glow": false, "ssr": false, "vfog": false,
		"splits": 2, "shadow_dist": 0.0, "soft": RenderingServer.SHADOW_QUALITY_HARD, "pcss": 0.0, "lod": 3.0},
	{"name": "MOBILE HD", "scale": 1.0, "ssao": false, "ssil": false, "glow": true, "ssr": false, "vfog": false,
		"splits": 2, "shadow_dist": 35.0, "soft": RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, "pcss": 0.0, "lod": 2.0},
]
## Frame-rate floor. Vsync paces frames; dynamic resolution lowers the 3D render
## scale (FSR upscaled) instead of letting a frame miss its 60 fps slot. No
## max_fps cap: its sleep-based limiter misses vsync slots on 120 Hz panels.
const TARGET_FPS := 60
const MIN_RENDER_SCALE := 0.5
const LATE_FRAME := 1.15 / TARGET_FPS  # s; a frame this long missed its slot
const HITCH := 0.1  # s
## Video link: clean to this range, gone by RANGE_LOST; each solid obstacle
## between pilot and quad multiplies quality by OBSTACLE_LOSS.
const LINK_RANGE := Vector2(250.0, 750.0)
const OBSTACLE_LOSS := 0.55
const FOVS := [90.0, 100.0, 110.0, 120.0]
## Replay: last REPLAY_SECONDS of flight, sampled at REPLAY_HZ.
const REPLAY_SECONDS := 30.0
const REPLAY_HZ := 60.0
const REPLAY_FRAMES := int(REPLAY_SECONDS * REPLAY_HZ)
const SLOWMO_SCALE := 0.3
## Near miss: passing within NEAR_DIST of something at NEAR_SPEED+ without
## touching it. Rays go out horizontally and up (skimming the grass doesn't count).
const NEAR_DIST := 0.6
const NEAR_SPEED := 7.0  # m/s
const NEAR_DIRS := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1),
	Vector3(0.7071, 0, 0.7071), Vector3(-0.7071, 0, 0.7071), Vector3(0.7071, 0, -0.7071),
	Vector3(-0.7071, 0, -0.7071), Vector3(0, 1, 0)]

var graphics := 0
var presets: Array = LITE_GRAPHICS if Lite.on else GRAPHICS
var touch: TouchControls
var dynamic_resolution := true
## Opens the menu when the window loses focus (keys released elsewhere never
## arrive). Scripted captures turn it off.
var pause_on_focus_loss := true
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

var settings := GameSettings.new()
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
var overlay: OSDOverlay
var menu: PauseMenu
var tricks := TrickDetector.new()
var gaps: GapTracker
var race: RaceCourse
var ambience: Ambience
var camera_mode := 0
var pilot_position := Vector3(0, 1.7, 4)
var spawn_points: Array[Dictionary] = []  # {name, transform}
var spawn_index := 0
var link_quality := 1.0
var _link_target := 1.0
var _link_tick := 0.0
var _flash := 0.0
var _flip_hint_shown := false
var _chase_yaw := 0.0         # yaw the chase camera orbits at (smoothed)
var _chase_target_yaw := 0.0  # quad heading the orbit chases
var _chase_dist := 0.0        # current camera distance (shortened by walls)
var _impact_shake := 0.0  # decaying camera jolt after a knock
var _rec: Array[Transform3D] = []
var _rec_next := 0
var _rec_count := 0
var _rec_tick := 0
var replaying := false
var _replay_pos := 0.0
var _replay_frames: Array[Transform3D] = []
var _replay_cam := Vector3.ZERO
var _near_active := false
var _near_min := INF
var _near_hit := false
var _near_cooldown := 0.0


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
	if Lite.on:
		Engine.physics_ticks_per_second = Lite.PHYSICS_HZ
		Engine.max_physics_steps_per_frame = 3
		# Lay the UI out for 1600x900 and scale it to the screen: a phone's
		# native pixels would make the OSD and buttons tiny. The 3D view follows
		# the same logical size, so it also renders fewer pixels.
		var root := get_tree().root
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
		root.content_scale_size = Vector2i(1600, 900)
	get_tree().auto_accept_quit = false
	settings.load_file()
	var loading := _loading_screen()
	await get_tree().process_frame
	await get_tree().process_frame

	var started := Time.get_ticks_msec()
	world = _load_world()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	print("World built in %d ms" % (Time.get_ticks_msec() - started))

	_collect_spawn_points()
	var pilot_node := get_tree().get_first_node_in_group("pilot_position") as Node3D
	pilot_position = pilot_node.global_position if pilot_node else spawn_points[0].transform * Vector3(0, 1.7, 4)

	drone = DRONE_SCENE.instantiate()
	drone.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(drone)
	drone.set_spawn(spawn_points[0].transform)
	drone.flight_ended.connect(func(stats: Dictionary) -> void: osd.show_stats(stats, tricks.counts.duplicate()))
	drone.arm_changed.connect(func(on: bool) -> void:
		if on:
			tricks.reset()
			if osd.help_visible():
				osd.toggle_help())
	drone.crashed.connect(func(_s: float) -> void: _flash = 1.0)
	drone.impacted.connect(func(speed: float) -> void:
		_near_hit = true
		_impact_shake = maxf(_impact_shake, clampf(speed / 8.0, 0.0, 1.0)))
	_rec.resize(REPLAY_FRAMES)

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

	_make_view()

	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 5
	add_child(ui_layer)
	overlay = OSDOverlay.new()
	overlay.drone = drone
	ui_layer.add_child(overlay)
	osd = OSD.new()
	osd.drone = drone
	ui_layer.add_child(osd)
	if Lite.touch:
		touch = TouchControls.new()
		touch.drone = drone
		ui_layer.add_child(touch)
		touch.set_tilt(settings.get_value("tilt"))
	var menu_layer := CanvasLayer.new()
	menu_layer.layer = 8
	add_child(menu_layer)
	menu = PauseMenu.new()
	menu_layer.add_child(menu)
	menu.closed.connect(_close_menu)
	_build_menu()

	gaps = GapTracker.new()
	add_child(gaps)
	gaps.setup(drone, settings.gaps_found)
	gaps.gap_flown.connect(_on_gap)
	race = RaceCourse.new()
	add_child(race)
	race.setup(drone, settings.best_lap)
	race.lap_finished.connect(_on_lap)
	tricks.trick.connect(func(trick_name: String) -> void: osd.callout(trick_name))
	ambience = Ambience.new()
	add_child(ambience)

	_apply_settings()
	_set_camera(0)
	_place_chase_camera(1.0)
	# Render every area once behind the loading screen so shaders and pipelines
	# compile now instead of stuttering the first time you fly somewhere. Each
	# view is drawn with the top preset too, so switching graphics later doesn't
	# stall compiling fog/reflection/GI-pass shaders mid-flight.
	var chosen := graphics
	for v: Array in WARMUP_VIEWS:
		view_camera.global_transform = Transform3D(Basis.IDENTITY, v[0]).looking_at(v[1], Vector3.UP)
		apply_graphics(presets.size() - 1)
		await get_tree().process_frame
		apply_graphics(chosen)
		await get_tree().process_frame
	_warming = false
	loading.queue_free()


func _loading_screen() -> CanvasLayer:
	var loading := CanvasLayer.new()
	loading.layer = 10
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.07)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 18)
	loading.add_child(box)
	var title := Label.new()
	title.text = "Building the park..."
	title.add_theme_font_size_override("font_size", 30)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var tip := Label.new()
	tip.text = "TIP: " + TIPS.pick_random()
	tip.add_theme_font_size_override("font_size", 17)
	tip.modulate = Color(1, 1, 1, 0.65)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(tip)
	add_child(loading)
	return loading


func _make_view() -> void:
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
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if Lite.on else root.scaling_3d_mode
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
	lens.material = mat
	lens_layer.add_child(lens)


func _collect_spawn_points() -> void:
	var pad := Transform3D(Basis.IDENTITY, Vector3(0, 0.05, 0))
	var spawn_node := get_tree().get_first_node_in_group("drone_spawn") as Node3D
	if spawn_node:
		pad = spawn_node.global_transform
	spawn_points = [{"name": "Launch pad", "transform": pad}]
	for m: Node3D in get_tree().get_nodes_in_group("spawn_point"):
		var spawn_name := str(m.get_meta("spawn_name", m.name))
		if spawn_name == "Launch pad" or m == spawn_node:
			continue
		spawn_points.append({"name": spawn_name, "transform": m.global_transform})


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
	return root


# --- Settings -----------------------------------------------------------------

func _apply_settings() -> void:
	var s := settings
	drone.model.mode = s.get_value("flight_mode")
	drone.auto_hover = s.get_value("auto_hover")
	drone.model.apply_rate_preset(s.get_value("rate_preset"))
	drone.model.airmode = s.get_value("airmode")
	drone.sticks.ramp_time = s.get_value("stick_ramp")
	drone.set_uptilt_index(s.get_value("uptilt"))
	drone.set_fov(s.get_value("fov"))
	drone.set_wind_level(s.get_value("wind"))
	drone.prop_damage_enabled = s.get_value("prop_damage")
	overlay.show_sticks = s.get_value("stick_overlay")
	ambience.volume = s.get_value("ambience")
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(s.get_value("volume"), 0.001)))
	var mat := lens.material as ShaderMaterial
	mat.set_shader_parameter("src_vfov_deg", drone.fpv_camera.fov)
	mat.set_shader_parameter("analog", float(s.get_value("video")))
	apply_graphics(clampi(s.get_value("graphics"), 0, presets.size() - 1))
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if s.get_value("fullscreen") else DisplayServer.WINDOW_MODE_WINDOWED)
	if camera_mode == 0:
		_set_camera(0)


## Copies the live state (changed by hotkeys or the menu) back and saves it.
func _save_settings() -> void:
	var s := settings
	s.set_value("flight_mode", int(drone.model.mode))
	s.set_value("auto_hover", drone.auto_hover)
	s.set_value("rate_preset", drone.model.rate_preset)
	s.set_value("airmode", drone.model.airmode)
	s.set_value("stick_ramp", drone.sticks.ramp_time)
	s.set_value("uptilt", drone.uptilt_index)
	s.set_value("fov", drone.fpv_camera.fov)
	s.set_value("wind", drone.wind_level)
	s.set_value("prop_damage", drone.prop_damage_enabled)
	s.set_value("stick_overlay", overlay.show_sticks)
	s.set_value("graphics", graphics)
	s.best_lap = race.best_lap
	s.gaps_found = gaps.found_names()
	s.save_file()


func _build_menu() -> void:
	var s := settings
	menu.add_action("Resume", func() -> void: menu.close())
	if touch:
		menu.add_option("Controls", func() -> String: return "TILT + FLICK FLIPS" if touch.tilt_enabled else "THUMB STICKS",
			func(_d: int) -> void:
				touch.set_tilt(not touch.tilt_enabled)
				s.set_value("tilt", touch.tilt_enabled))
	menu.add_option("Flight mode", func() -> String: return drone.model.mode_name(),
		func(d: int) -> void: _cycle_flight_mode(d))
	menu.add_option("Throttle", func() -> String: return _throttle_mode_name(),
		func(_d: int) -> void: _toggle_auto_hover())
	menu.add_option("Airmode", func() -> String: return _on_off(drone.model.airmode),
		func(_d: int) -> void: drone.model.airmode = not drone.model.airmode)
	menu.add_option("Rates", func() -> String: return drone.model.rate_preset_name(),
		func(d: int) -> void: drone.model.apply_rate_preset(drone.model.rate_preset + d))
	menu.add_option("Stick speed", func() -> String: return "%.2f s to full" % drone.sticks.ramp_time,
		func(d: int) -> void: drone.sticks.ramp_time = clampf(drone.sticks.ramp_time + d * 0.04, 0.08, 0.6))
	menu.add_option("Camera uptilt", func() -> String: return "%d°" % int(drone.uptilt_deg()),
		func(d: int) -> void: drone.set_uptilt_index(drone.uptilt_index + d))
	menu.add_option("Camera FOV", func() -> String: return "%d°" % int(drone.fpv_camera.fov),
		func(d: int) -> void:
			var i := FOVS.find(drone.fpv_camera.fov)
			drone.set_fov(FOVS[posmod((i if i >= 0 else 1) + d, FOVS.size())])
			(lens.material as ShaderMaterial).set_shader_parameter("src_vfov_deg", drone.fpv_camera.fov))
	menu.add_option("Video link", func() -> String: return "ANALOG" if s.get_value("video") == 1 else "HD DIGITAL",
		func(_d: int) -> void:
			s.set_value("video", 1 - int(s.get_value("video")))
			(lens.material as ShaderMaterial).set_shader_parameter("analog", float(s.get_value("video"))))
	menu.add_option("Fisheye", func() -> String: return "%d%%" % int(round(s.get_value("lens") * 100.0)),
		func(d: int) -> void:
			s.set_value("lens", clampf(snappedf(s.get_value("lens") + d * 0.1, 0.1), 0.0, 1.0))
			_set_camera(camera_mode))
	menu.add_option("Wind", func() -> String: return Drone.WIND_LEVELS[drone.wind_level].name,
		func(d: int) -> void: drone.set_wind_level(drone.wind_level + d))
	menu.add_option("Prop damage", func() -> String: return _on_off(drone.prop_damage_enabled),
		func(_d: int) -> void: drone.prop_damage_enabled = not drone.prop_damage_enabled)
	menu.add_option("Stick overlay", func() -> String: return _on_off(overlay.show_sticks),
		func(_d: int) -> void: overlay.show_sticks = not overlay.show_sticks)
	menu.add_option("Graphics", func() -> String: return presets[graphics].name,
		func(d: int) -> void: apply_graphics(posmod(graphics + d, presets.size())))
	menu.add_option("Volume", func() -> String: return "%d%%" % int(round(s.get_value("volume") * 100.0)),
		func(d: int) -> void:
			s.set_value("volume", clampf(snappedf(s.get_value("volume") + d * 0.1, 0.1), 0.0, 1.0))
			AudioServer.set_bus_volume_db(0, linear_to_db(maxf(s.get_value("volume"), 0.001))))
	menu.add_option("Ambience", func() -> String: return "%d%%" % int(round(s.get_value("ambience") * 100.0)),
		func(d: int) -> void:
			s.set_value("ambience", clampf(snappedf(s.get_value("ambience") + d * 0.1, 0.1), 0.0, 1.0))
			ambience.volume = s.get_value("ambience"))
	menu.add_option("Fullscreen", func() -> String: return _on_off(s.get_value("fullscreen")),
		func(_d: int) -> void: _toggle_fullscreen())
	menu.add_option("Race mode", func() -> String: return _on_off(race.active),
		func(_d: int) -> void: _toggle_race())
	menu.add_option("Spawn point", func() -> String: return spawn_points[spawn_index].name,
		func(d: int) -> void: _next_spawn(d))
	menu.add_action("Reset quad", func() -> void:
		drone.reset_to_spawn()
		menu.close())
	if not OS.has_feature("web"):  # a browser tab can't be quit
		menu.add_action("Quit", func() -> void: _quit())


func _on_off(v: bool) -> String:
	return "ON" if v else "OFF"


func _open_menu() -> void:
	if menu.visible or _warming:
		return
	get_tree().paused = true
	for action: String in BINDINGS:
		Input.action_release(action)
	if touch:
		touch.release_all()
		touch.visible = false
	menu.open()


func _close_menu() -> void:
	get_tree().paused = false
	if touch:
		touch.visible = true
	_save_settings()


func _quit() -> void:
	_save_settings()
	get_tree().quit()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			_quit()
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			# Keys released while the window wasn't focused never arrive. Not when
			# running inside the editor's Game tab: there the game process is never
			# the focused app, so this fires constantly and traps you in the menu.
			if pause_on_focus_loss and not Engine.is_embedded_in_editor() and drone != null and not get_tree().paused:
				_open_menu()


# --- Input ----------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or _warming or menu.visible:
		return
	if replaying:
		if event.is_action_pressed("replay") or event.is_action_pressed("pause"):
			_stop_replay()
		return
	if event.is_action_pressed("replay"):
		_start_replay()
		return
	if osd.help_visible() and event is InputEventKey and event.pressed \
			and (event as InputEventKey).physical_keycode in [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER]:
		osd.toggle_help()
	elif event.is_action_pressed("pause"):
		_open_menu()
	elif event.is_action_pressed("arm"):
		drone.toggle_arm()
	elif event.is_action_pressed("reset"):
		drone.reset_to_spawn()
		race.restart()
	elif event.is_action_pressed("recover"):
		drone.recover_here()
	elif event.is_action_pressed("spawn"):
		_next_spawn(1)
	elif event.is_action_pressed("race"):
		_toggle_race()
	elif event.is_action_pressed("flight_mode"):
		_cycle_flight_mode(1)
		osd.notify(drone.model.mode_name() + " MODE")
	elif event.is_action_pressed("trick_hold"):
		if drone.model.mode != FlightModel.Mode.HORIZON:
			osd.notify("TRICK HOLD: HORIZON MODE ONLY (F)")
		else:
			drone.model.attitude_hold = not drone.model.attitude_hold
			osd.notify("FREE: HOLDS SIDEWAYS / UPSIDE DOWN" if drone.model.attitude_hold else "SELF-LEVEL ON")
	elif event.is_action_pressed("throttle_mode"):
		_toggle_auto_hover()
		osd.notify("THROTTLE " + _throttle_mode_name())
	elif event.is_action_pressed("camera"):
		_set_camera((camera_mode + 1) % CAMERA_NAMES.size())
	elif event.is_action_pressed("uptilt"):
		drone.cycle_uptilt()
	elif event.is_action_pressed("help"):
		osd.toggle_help()
	elif event.is_action_pressed("rates"):
		drone.model.apply_rate_preset(drone.model.rate_preset + 1)
		osd.notify("RATES " + drone.model.rate_preset_name())
	elif event.is_action_pressed("stick_slower"):
		drone.sticks.ramp_time = minf(drone.sticks.ramp_time + 0.04, 0.6)
	elif event.is_action_pressed("stick_faster"):
		drone.sticks.ramp_time = maxf(drone.sticks.ramp_time - 0.04, 0.08)
	elif event.is_action_pressed("graphics"):
		apply_graphics((graphics + 1) % GRAPHICS.size())
		osd.notify("GRAPHICS " + GRAPHICS[graphics].name)
	elif event.is_action_pressed("fullscreen"):
		_toggle_fullscreen()
	elif event.is_action_pressed("screenshot"):
		_screenshot()


## HORIZON (self-levels, full stick flips) -> ACRO -> ANGLE.
func _cycle_flight_mode(d: int) -> void:
	var m := drone.model
	m.mode = posmod(m.mode + d, FlightModel.Mode.size()) as FlightModel.Mode
	m.reset_controller()


func _toggle_auto_hover() -> void:
	drone.auto_hover = not drone.auto_hover


func _throttle_mode_name() -> String:
	return "AUTO-HOVER" if drone.auto_hover else "MANUAL"


func _toggle_race() -> void:
	if race.gate_count() == 0:
		osd.notify("NO RACE COURSE IN THIS WORLD")
		return
	race.set_active(not race.active)
	osd.notify("RACE MODE: fly through gate 1 to start" if race.active else "RACE MODE OFF")


func _toggle_fullscreen() -> void:
	var full := not bool(settings.get_value("fullscreen"))
	settings.set_value("fullscreen", full)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


func _next_spawn(step: int) -> void:
	spawn_index = posmod(spawn_index + step, spawn_points.size())
	drone.set_spawn(spawn_points[spawn_index].transform)
	drone.reset_to_spawn()
	race.restart()
	osd.notify("SPAWN: " + spawn_points[spawn_index].name)


func _screenshot() -> void:
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "user://screenshots/fpv_%s.png" % stamp
	get_viewport().get_texture().get_image().save_png(path)
	osd.notify("SCREENSHOT SAVED: " + ProjectSettings.globalize_path(path).get_file())


func _on_gap(gap_name: String, first: bool) -> void:
	osd.callout(("NEW GAP!  " if first else "GAP  ") + gap_name)
	if first:
		settings.gaps_found = gaps.found_names()
		settings.save_file()


func _on_lap(time: float, best: bool) -> void:
	osd.callout(("NEW BEST LAP  " if best else "LAP  ") + _lap_string(time))
	if best:
		settings.best_lap = time
		settings.save_file()


func _start_replay() -> void:
	if _rec_count < int(REPLAY_HZ):
		osd.notify("NOTHING TO REPLAY YET")
		return
	_replay_frames.clear()
	for k in _rec_count:
		_replay_frames.append(_rec[posmod(_rec_next - _rec_count + k, REPLAY_FRAMES)])
	replaying = true
	_replay_pos = 0.0
	_replay_cam = _replay_frames[0].origin + Vector3(0, 0.5, 1.8)
	get_tree().paused = true
	osd.notify("REPLAY  (L to exit, hold SPACE for slow-mo)", REPLAY_SECONDS + 5.0)


func _stop_replay() -> void:
	replaying = false
	_replay_frames.clear()
	drone.visual.transform = Transform3D.IDENTITY
	drone.visual.reset_physics_interpolation()
	get_tree().paused = false
	osd.notify("LIVE", 1.0)


## Moves the quad's model (not its physics body, which stays frozen) along the
## recording and follows it with a smoothed chase view.
func _update_replay(delta: float) -> void:
	_replay_pos += delta * REPLAY_HZ
	var last := _replay_frames.size() - 1
	if _replay_pos >= last:
		_stop_replay()
		return
	var i := int(_replay_pos)
	var f := _replay_pos - i
	var a := _replay_frames[i]
	var b := _replay_frames[i + 1]
	var t := Transform3D(a.basis.slerp(b.basis, f), a.origin.lerp(b.origin, f))
	drone.visual.global_transform = t
	drone.visual.reset_physics_interpolation()
	var fwd := -t.basis.z
	fwd.y = 0.0
	var back := -fwd.normalized() if fwd.length_squared() > 0.01 else (_replay_cam - t.origin).normalized()
	var want := t.origin + back * 2.2 + Vector3.UP * 0.7
	_replay_cam = _replay_cam.lerp(want, 1.0 - exp(-delta * 5.0))
	chase_camera.global_position = _replay_cam
	if _replay_cam.distance_squared_to(t.origin) > 0.01:
		chase_camera.look_at(t.origin, Vector3.UP)


## "CLOSE ONE!" when the quad threads past something fast without touching it.
func _update_near_miss(delta: float) -> void:
	_near_cooldown = maxf(0.0, _near_cooldown - delta)
	var speed := drone.linear_velocity.length()
	var closest := INF
	if speed > NEAR_SPEED:
		var space := drone.get_world_3d().direct_space_state
		var from := drone.global_position
		var ex := [drone.get_rid()]
		for d: Vector3 in NEAR_DIRS:
			var q := PhysicsRayQueryParameters3D.create(from, from + d * NEAR_DIST * 1.5)
			q.exclude = ex
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				closest = minf(closest, from.distance_to(hit.position))
	if closest < NEAR_DIST:
		if not _near_active:
			_near_active = true
			_near_hit = false
			_near_min = closest
		_near_min = minf(_near_min, closest)
	elif _near_active:
		_near_active = false
		if not _near_hit and drone.armed and _near_cooldown <= 0.0:
			_near_cooldown = 2.0
			var cm := int(_near_min * 100.0)
			osd.callout(("INSANE CLOSE ONE!  %d cm" if cm < 25 else "CLOSE ONE!  %d cm") % cm)


static func _lap_string(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


# --- Graphics -------------------------------------------------------------------

## Switches preset. `keep_scale` keeps the current dynamic resolution (used when
## stepping down automatically) instead of starting at the preset's maximum.
func apply_graphics(index: int, keep_scale := false) -> void:
	graphics = index
	var g: Dictionary = presets[index]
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
	for node in world.find_children("*", "DirectionalLight3D", true, false):
		var sun := node as DirectionalLight3D
		sun.shadow_enabled = g.shadow_dist > 0.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if g.splits == 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		sun.directional_shadow_max_distance = maxf(g.shadow_dist, 1.0)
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
	var max_scale: float = presets[graphics].scale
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
				osd.notify("GFX %s TO HOLD 60 FPS" % presets[graphics].name)
	elif late_share == 0.0:
		_stable_time += 0.5
		var limit := max_scale if _ceiling_timer <= 0.0 else minf(max_scale, _ceiling - 0.05)
		if _stable_time >= 2.5 and render_scale < limit - 0.001:
			_stable_time = 0.0
			_set_render_scale(minf(render_scale + 0.05, limit))
	else:
		_stable_time = 0.0


func _set_render_scale(scale: float) -> void:
	render_scale = clampf(snappedf(scale, 0.05), MIN_RENDER_SCALE, presets[graphics].scale)
	view.scaling_3d_scale = render_scale
	osd.render_scale = render_scale
	_scale_cooldown = 0.6


# --- Cameras, link, per-frame ----------------------------------------------------------

func _set_camera(mode: int) -> void:
	camera_mode = mode
	if CAMERA_NAMES[mode] == "CHASE":
		_place_chase_camera(1.0)
	# Only the onboard camera has the fisheye lens look.
	var fpv := mode == 0
	var mat := lens.material as ShaderMaterial
	mat.set_shader_parameter("strength", float(settings.get_value("lens")) if fpv else 0.0)
	mat.set_shader_parameter("aberration", 0.004 if fpv else 0.0)
	mat.set_shader_parameter("vignette", 0.45 if fpv else 0.15)
	mat.set_shader_parameter("grain", 0.018 if fpv else 0.0)
	osd.camera_mode_name = CAMERA_NAMES[mode]


func _physics_process(delta: float) -> void:
	if _warming or get_tree().paused:
		return
	_rec_tick += 1
	var per_frame := maxi(1, Engine.physics_ticks_per_second / int(REPLAY_HZ))
	if _rec_tick % per_frame == 0:  # physics rate -> 60 Hz recording
		_rec[_rec_next] = drone.global_transform
		_rec_next = (_rec_next + 1) % REPLAY_FRAMES
		_rec_count = mini(_rec_count + 1, REPLAY_FRAMES)
		if drone.armed:
			_update_near_miss(delta * per_frame)
	if not drone.armed:
		return
	tricks.update(delta, drone.global_basis.transposed() * drone.angular_velocity, drone.global_basis,
		drone.global_position, drone.linear_velocity, drone.model.ground_distance)
	# First flight high enough to flip and nothing tried yet: say how.
	if not _flip_hint_shown and drone.model.mode == FlightModel.Mode.HORIZON and drone.flight_time > 4.0 \
			and drone.global_position.y - drone.spawn_transform.origin.y > 6.0 and tricks.total() == 0:
		_flip_hint_shown = true
		var how := "hold SHIFT + DOWN arrow, let go when it comes round"
		if touch:
			how = "flick the phone's top toward you" if touch.tilt_enabled else "push the right stick down to the rim, let go when it comes round"
		osd.notify("TRY A FLIP: " + how, 6.0)


func _process(delta: float) -> void:
	if _warming:
		return  # still loading
	if touch:
		drone.touch_active = touch.visible
		drone.touch_axes = touch.axes()
	# Hold SPACE: bullet time (pitch drops with it). Eased in real time.
	var slow := Input.is_action_pressed("slowmo") and not menu.visible
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	Engine.time_scale = move_toward(Engine.time_scale, SLOWMO_SCALE if slow else 1.0, real_dt * 4.0)
	AudioServer.playback_speed_scale = Engine.time_scale
	if replaying:
		_update_replay(delta)
		view_camera.global_transform = chase_camera.global_transform
		view_camera.fov = chase_camera.fov
		view_camera.near = chase_camera.near
		view_camera.far = chase_camera.far
		view_camera.cull_mask = chase_camera.cull_mask
		return
	var t := drone.get_global_transform_interpolated()
	match camera_mode:
		1:
			_place_chase_camera(delta)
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
	if camera_mode == 0 and not get_tree().paused:
		# Frame vibration reaching the camera through its TPU mount (tiny and
		# fast), plus a jolt when the quad hits something.
		_impact_shake = maxf(0.0, _impact_shake - delta * 4.0)
		var amp := 0.0035 * drone.model.vibration + 0.03 * _impact_shake * _impact_shake
		view_camera.rotate_object_local(Vector3.RIGHT, randf_range(-amp, amp))
		view_camera.rotate_object_local(Vector3.FORWARD, randf_range(-amp, amp))
	view_camera.fov = src.fov
	view_camera.near = src.near
	view_camera.far = src.far
	view_camera.cull_mask = src.cull_mask
	_update_dynamic_resolution(delta)
	_update_link(delta, t.origin)
	# Onboard you hear the quad full blast; from the ground it fades with distance.
	var dist_to_quad := view_camera.global_position.distance_to(t.origin)
	drone.audio.distance_gain = 0.8 if camera_mode == 0 else clampf(3.0 / maxf(dist_to_quad, 3.0), 0.05, 1.0)
	drone.sounds.volume = 1.0 if camera_mode == 0 else clampf(4.0 / maxf(dist_to_quad, 4.0), 0.1, 1.0)
	ambience.indoors = 1.0 if camera_mode != 2 and drone.indoors() else 0.0
	osd.link_quality = link_quality
	overlay.link_quality = link_quality
	overlay.show_horizon = drone.model.mode != FlightModel.Mode.ACRO and camera_mode == 0 and not osd.panel_open() and not menu.visible
	osd.gaps_text = "GAPS %d/%d" % [gaps.found_count(), gaps.total()] if gaps.total() > 0 else ""
	if race.active:
		var best := "  BEST " + _lap_string(race.best_lap) if race.best_lap > 0.0 else ""
		var lap := _lap_string(race.lap_time) if race.running else "--:--"
		osd.race_text = "LAP %s   GATE %d/%d%s" % [lap, race.next_gate + 1, race.gate_count(), best]
	else:
		osd.race_text = ""


## Simulated video link: range from the pilot plus solid obstacles in between
## (concrete eats 5.8 GHz). Drives the OSD link quality and the lens breakup.
func _update_link(delta: float, quad: Vector3) -> void:
	_link_tick -= delta
	if _link_tick <= 0.0:
		_link_tick = 0.1
		var d := pilot_position.distance_to(quad)
		var q := clampf(1.0 - (d - LINK_RANGE.x) / (LINK_RANGE.y - LINK_RANGE.x), 0.0, 1.0)
		var space := drone.get_world_3d().direct_space_state
		var from := pilot_position
		for _i in 2:
			var query := PhysicsRayQueryParameters3D.create(from, quad)
			query.exclude = [drone.get_rid()]
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				break
			q *= OBSTACLE_LOSS
			from = hit.position + (quad - from).normalized() * 0.4
		_link_target = q
	link_quality = lerpf(link_quality, _link_target, 1.0 - exp(-delta * 4.0))
	_flash = maxf(0.0, _flash - delta * 3.0)
	var mat := lens.material as ShaderMaterial
	var fpv := camera_mode == 0
	mat.set_shader_parameter("breakup", clampf((0.45 - link_quality) / 0.45, 0.0, 1.0) if fpv else 0.0)
	mat.set_shader_parameter("flash", _flash if fpv else 0.0)


## Chase camera: orbits the quad at a fixed distance and height, swinging round
## it as the quad turns (the lag is in the orbit angle, so it pivots around the
## quad instead of cutting across), and never ends up inside a wall.
func _place_chase_camera(delta: float) -> void:
	var t := drone.get_global_transform_interpolated()
	# Heading from the nose; it is meaningless while nose-up/down or inverted
	# mid-flip, so then follow the quad's yaw rate about world up instead (a pure
	# flip has none, so the camera holds steady through it).
	var fwd := -t.basis.z
	var heading_ok := t.basis.y.y > 0.2 and Vector2(fwd.x, fwd.z).length_squared() > 0.09
	var heading := atan2(-fwd.x, -fwd.z)
	if delta >= 1.0:
		_chase_target_yaw = heading
		_chase_yaw = heading
	else:
		if heading_ok:
			_chase_target_yaw = heading
		else:
			_chase_target_yaw = wrapf(_chase_target_yaw + drone.angular_velocity.y * delta, -PI, PI)
		_chase_yaw += angle_difference(_chase_yaw, _chase_target_yaw) * (1.0 - exp(-delta * CHASE_YAW_RATE))
		# Fast yaw spins: keep the camera swinging with the quad, never more than
		# CHASE_MAX_LAG off its tail, so it always stays behind.
		var lag := clampf(angle_difference(_chase_target_yaw, _chase_yaw), -CHASE_MAX_LAG, CHASE_MAX_LAG)
		_chase_yaw = wrapf(_chase_target_yaw + lag, -PI, PI)
	var pivot := t.origin + Vector3.UP * 0.12
	var dir := (Vector3(sin(_chase_yaw), 0.0, cos(_chase_yaw)) * CHASE_OFFSET.x + Vector3.UP * CHASE_OFFSET.y).normalized()
	var full := CHASE_OFFSET.length()
	var query := PhysicsRayQueryParameters3D.create(pivot, pivot + dir * (full + 0.2))
	query.exclude = [drone.get_rid()]
	var hit := drone.get_world_3d().direct_space_state.intersect_ray(query)
	var free_dist := full if hit.is_empty() else clampf(pivot.distance_to(hit.position) - 0.2, 0.3, full)
	# Snap in at once so the lens never ends up inside a wall; ease back out so
	# brushing past a post or branch doesn't make the view pop.
	if delta >= 1.0 or free_dist < _chase_dist:
		_chase_dist = free_dist
	else:
		_chase_dist = lerpf(_chase_dist, free_dist, 1.0 - exp(-delta * 4.0))
	chase_camera.global_position = pivot + dir * _chase_dist
	chase_camera.look_at(pivot, Vector3.UP)
