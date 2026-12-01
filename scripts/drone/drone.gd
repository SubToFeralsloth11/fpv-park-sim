class_name Drone
extends RigidBody3D
## The player quad: keyboard sticks -> FlightModel -> forces on this rigid body.
## Handles arming, crash detection from impact velocity, and reset to the pad.

signal crashed(impact_speed: float)
signal was_reset

const UPTILTS := [0.0, 10.0, 20.0, 25.0, 30.0, 35.0, 40.0, 45.0]
const SPAWN_LIFT := 0.08

## A single hit that changes velocity by more than this breaks props: crash.
@export var crash_impact_speed := 11.0

var model := FlightModel.new()
var sticks := KeyboardSticks.new()
var armed := false
var is_crashed := false
var flight_time := 0.0
var top_speed := 0.0
var last_impact := 0.0
var arm_block_reason := ""
var arm_block_timer := 0.0
## Optional {throttle, yaw, pitch, roll} used instead of the keyboard (tests, demos).
var stick_override: Variant = null
var spawn_transform := Transform3D.IDENTITY
var uptilt_index := 3
var fpv_camera: Camera3D
var visual: DroneVisual
var audio: MotorAudio
## Mean breeze; gusts are layered on top, and it dies down under a roof.
@export var wind_mean := Vector3(1.8, 0.0, 1.1)
@export var wind_gust := 2.2

var _expected_velocity := Vector3.ZERO
var _reset_pending := false
var _reset_interp := false
var _throttle := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _wind_noise := FastNoiseLite.new()
var _wind_time := 0.0
var _shelter := 0.0  # 1 when something overhead blocks the breeze (indoors)
var _shelter_tick := 0


func _ready() -> void:
	mass = model.mass
	inertia = model.inertia
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3.ZERO
	continuous_cd = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 4
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.12
	physics_material_override = pm

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.25, 0.07, 0.25)
	shape.shape = box
	shape.position.y = 0.03
	add_child(shape)

	visual = DroneVisual.new()
	visual.model = model
	add_child(visual)

	fpv_camera = Camera3D.new()
	fpv_camera.position = Vector3(0, 0.016, -0.075)
	fpv_camera.fov = 100.0
	fpv_camera.near = 0.03
	fpv_camera.far = 3000.0
	fpv_camera.cull_mask = 0xFFFFF & ~(1 << (DroneVisual.LAYER - 1))
	add_child(fpv_camera)
	_apply_uptilt()

	audio = MotorAudio.new()
	audio.model = model
	add_child(audio)


func set_spawn(t: Transform3D) -> void:
	spawn_transform = t.orthonormalized()
	spawn_transform.origin += spawn_transform.basis.y * SPAWN_LIFT
	global_transform = spawn_transform
	reset_physics_interpolation()


func reset_to_spawn() -> void:
	_reset_pending = true
	armed = false
	is_crashed = false
	flight_time = 0.0
	top_speed = 0.0
	last_impact = 0.0
	sticks.reset()
	model.reset()
	was_reset.emit()


func toggle_arm() -> void:
	if armed:
		armed = false
		model.turtle = false
		return
	if is_crashed:
		_block("CRASHED - PRESS R")
	elif _throttle > 0.05:
		_block("THROTTLE NOT LOW")
	elif model.voltage < model.cells * 3.3:
		_block("BATTERY LOW")
	else:
		armed = true
		# Lying on its back: arm into turtle mode to flip it over with the sticks.
		model.turtle = global_basis.y.y < -0.3 and linear_velocity.length() < 1.0
		model.reset_controller()


func cycle_uptilt() -> void:
	uptilt_index = (uptilt_index + 1) % UPTILTS.size()
	_apply_uptilt()


func uptilt_deg() -> float:
	return UPTILTS[uptilt_index]


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func _block(reason: String) -> void:
	arm_block_reason = reason
	arm_block_timer = 2.0


func _apply_uptilt() -> void:
	fpv_camera.rotation = Vector3(deg_to_rad(uptilt_deg()), 0, 0)


func _physics_process(delta: float) -> void:
	if _reset_interp:
		_reset_interp = false
		reset_physics_interpolation()
	if stick_override is Dictionary:
		_throttle = stick_override.get("throttle", 0.0)
		_yaw = stick_override.get("yaw", 0.0)
		_pitch = stick_override.get("pitch", 0.0)
		_roll = stick_override.get("roll", 0.0)
	else:
		sticks.update(delta,
			Input.is_action_pressed("throttle_up"), Input.is_action_pressed("throttle_down"),
			Input.is_action_pressed("yaw_left"), Input.is_action_pressed("yaw_right"),
			Input.is_action_pressed("pitch_forward"), Input.is_action_pressed("pitch_back"),
			Input.is_action_pressed("roll_left"), Input.is_action_pressed("roll_right"),
			Input.is_action_pressed("punch"), Input.is_action_pressed("cut"))
		_throttle = sticks.throttle_out
		_yaw = sticks.yaw
		_pitch = sticks.pitch
		_roll = sticks.roll
	if armed:
		flight_time += delta
		if model.turtle and global_basis.y.y > 0.0:
			# Past vertical: gravity finishes the flip, the props stop.
			armed = false
			model.turtle = false
			model.motor_speed.fill(0.0)
	arm_block_timer = maxf(0.0, arm_block_timer - delta)
	top_speed = maxf(top_speed, linear_velocity.length())
	_update_wind(delta)
	if audio:
		audio.airspeed = linear_velocity.length()
	# Lost in the void or far away: put it back.
	if global_position.y < -60.0 or global_position.length() > 1500.0:
		reset_to_spawn()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _reset_pending:
		_reset_pending = false
		_reset_interp = true
		state.transform = spawn_transform
		state.linear_velocity = Vector3.ZERO
		state.angular_velocity = Vector3.ZERO
		_expected_velocity = Vector3.ZERO
		return
	var dt := state.step
	var v := state.linear_velocity
	# Velocity change the motors and gravity can't explain came from a collision.
	var impact := (v - _expected_velocity).length()
	if state.get_contact_count() > 0 and impact > 1.0:
		last_impact = impact
		if armed and impact > crash_impact_speed:
			is_crashed = true
			armed = false
			crashed.emit(impact)
	model.step(dt, state.transform.basis, v, state.angular_velocity, _throttle, _yaw, _pitch, _roll, armed)
	state.apply_central_force(model.force)
	state.apply_torque(model.torque)
	_expected_velocity = v + (model.force / mass + state.total_gravity) * dt


func current_sticks() -> Vector4:
	return Vector4(_throttle, _yaw, _pitch, _roll)


func _update_wind(delta: float) -> void:
	_wind_time += delta
	_shelter_tick -= 1
	if _shelter_tick <= 0:
		_shelter_tick = 12
		var from := global_position + Vector3.UP * 0.2
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 30.0)
		query.exclude = [get_rid()]
		var covered := not get_world_3d().direct_space_state.intersect_ray(query).is_empty()
		_shelter = 1.0 if covered else 0.0
	var n := _wind_noise
	var gust := Vector3(n.get_noise_2d(_wind_time * 9.0, 0.0), n.get_noise_2d(_wind_time * 9.0, 40.0) * 0.35,
		n.get_noise_2d(_wind_time * 9.0, 80.0)) * wind_gust * 2.0
	var target := (wind_mean + gust) * (1.0 - 0.9 * _shelter)
	model.wind = model.wind.lerp(target, 1.0 - exp(-delta * 1.5))
