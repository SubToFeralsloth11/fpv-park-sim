class_name DroneFX
extends Node3D
## Prop wash on the world: a ring of dust and grass bits blown out from under
## the quad when it is low over a surface, and the `drone_wash` shader global
## (xyz = surface point under the quad, w = wash strength) that the grass and
## water shaders use to flatten blades and ripple the pond.

const WASH_HEIGHT := 1.8  # m: above this the wash doesn't reach the ground

var drone: Drone
var wash := 0.0
var _dust: GPUParticles3D
var _dust_mat: StandardMaterial3D


func _ready() -> void:
	top_level = true
	_dust = GPUParticles3D.new()
	_dust.amount = 56
	_dust.lifetime = 1.2
	_dust.local_coords = false
	_dust.emitting = false
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dust.visibility_aabb = AABB(Vector3(-5, -1, -5), Vector3(10, 4, 10))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.35
	pm.emission_ring_inner_radius = 0.1
	pm.emission_ring_height = 0.02
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 15.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.8
	pm.radial_velocity_min = 2.0
	pm.radial_velocity_max = 4.5
	pm.gravity = Vector3(0, -0.6, 0)
	pm.damping_min = 2.0
	pm.damping_max = 3.5
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.3))
	grow.add_point(Vector2(1, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.15, Color(1, 1, 1, 0.55))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	_dust.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.45, 0.45)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.vertex_color_use_as_albedo = true
	_dust_mat.albedo_color = Color(0.62, 0.57, 0.46)
	_dust_mat.roughness = 1.0
	_dust_mat.proximity_fade_enabled = true
	_dust_mat.proximity_fade_distance = 0.25
	var soft := Gradient.new()
	soft.set_color(0, Color(1, 1, 1, 1))
	soft.set_color(1, Color(1, 1, 1, 0))
	var soft_tex := GradientTexture2D.new()
	soft_tex.gradient = soft
	soft_tex.fill = GradientTexture2D.FILL_RADIAL
	soft_tex.fill_from = Vector2(0.5, 0.5)
	soft_tex.fill_to = Vector2(1.0, 0.5)
	_dust_mat.albedo_texture = soft_tex
	quad.material = _dust_mat
	_dust.draw_pass_1 = quad
	add_child(_dust)


func _process(_delta: float) -> void:
	if drone == null:
		return
	var m := drone.model
	var g := m.ground_distance
	var thrust_ratio := absf(m.total_thrust) / (m.mass * 9.8)
	wash = 0.0
	if g < WASH_HEIGHT and drone.global_basis.y.y > 0.3:
		wash = clampf(1.0 - g / WASH_HEIGHT, 0.0, 1.0) * clampf(thrust_ratio / 1.4, 0.0, 1.0)
	var t := drone.get_global_transform_interpolated()
	var surface := t.origin - Vector3(0, minf(g, WASH_HEIGHT), 0)
	_dust.emitting = wash > 0.12
	_dust.amount_ratio = clampf(wash * 1.3, 0.0, 1.0)
	_dust.global_position = surface + Vector3.UP * 0.04
	# Indoors it's concrete dust, outdoors dry earth.
	_dust_mat.albedo_color = Color(0.55, 0.55, 0.53) if drone.indoors() else Color(0.62, 0.57, 0.46)
	RenderingServer.global_shader_parameter_set("drone_wash", Vector4(surface.x, surface.y, surface.z, wash))
