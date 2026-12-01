extends SceneTree
## Regenerates res://scenes/world.tscn (environment, sun, markers; geometry is built by world.gd).
## Run: godot --headless --path . -s res://tools/make_world_scene.gd

# Direction TO the sun, measured from the HDRI's brightest texel (tools: see report).
const SUN_DIR := Vector3(-0.3767, 0.7420, 0.5546)


func _init() -> void:
	var world := Node3D.new()
	world.name = "World"
	world.set_script(load("res://scripts/world/world.gd"))

	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load("res://assets/hdri/kloofendal_48d_partly_cloudy_puresky_4k.hdr")
	sky_mat.energy_multiplier = 1.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.ssr_enabled = false
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.3
	env.ssao_enabled = false
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.6
	env.ssao_power = 1.4
	env.ssao_detail = 0.5
	env.ssil_enabled = false
	env.ssil_radius = 4.0
	env.ssil_intensity = 0.8
	env.sdfgi_enabled = false
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.25
	env.sdfgi_energy = 1.0
	env.sdfgi_bounce_feedback = 0.5
	env.glow_enabled = false
	env.glow_intensity = 0.25
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.3
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.76, 0.86)
	env.fog_density = 0.0012
	env.fog_aerial_perspective = 0.75
	env.fog_sky_affect = 0.15
	env.volumetric_fog_enabled = false
	env.volumetric_fog_density = 0.0025
	env.volumetric_fog_albedo = Color(0.9, 0.92, 0.95)
	env.volumetric_fog_length = 64.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_gi_inject = 0.6
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.05
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	var cam_attr := CameraAttributesPractical.new()
	cam_attr.exposure_multiplier = 1.0
	we.camera_attributes = cam_attr
	_add(world, we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.transform = Transform3D(Basis.looking_at(-SUN_DIR, Vector3.UP), Vector3(0, 50, 0))
	sun.light_color = Color(1.0, 0.95, 0.88)
	sun.light_energy = 2.0
	sun.light_angular_distance = 0.5
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 90.0
	sun.directional_shadow_split_1 = 0.05
	sun.directional_shadow_split_2 = 0.16
	sun.directional_shadow_split_3 = 0.42
	sun.directional_shadow_blend_splits = true
	sun.light_volumetric_fog_energy = 1.0
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	_add(world, sun)

	var spawn := Marker3D.new()
	spawn.name = "DroneSpawn"
	spawn.position = Vector3(0, 0, 40)
	spawn.add_to_group("drone_spawn", true)
	_add(world, spawn)
	var pilot := Marker3D.new()
	pilot.name = "PilotPosition"
	pilot.position = Vector3(0, 1.7, 44)
	pilot.add_to_group("pilot_position", true)
	_add(world, pilot)

	var ps := PackedScene.new()
	var err := ps.pack(world)
	if err == OK:
		err = ResourceSaver.save(ps, "res://scenes/world.tscn")
	print("make_world_scene: ", error_string(err))
	world.free()
	quit(0 if err == OK else 1)


func _add(parent: Node, n: Node) -> void:
	parent.add_child(n)
	n.owner = parent
