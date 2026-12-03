class_name Drone
extends RigidBody3D
## The player quad: keyboard sticks -> FlightModel -> forces on this rigid body.
## Handles arming, crash detection from impact velocity, prop damage from
## lighter hits, ground effect height, wind, per-flight stats and resets.

signal crashed(impact_speed: float)
signal was_reset
## Any knock harder than a touch: speed is the velocity change in m/s.
signal impacted(speed: float)
signal arm_changed(is_armed: bool)
## Emitted on disarm after a flight with the Betaflight-style summary.
signal flight_ended(stats: Dictionary)

const UPTILTS := [0.0, 10.0, 20.0, 25.0, 30.0, 35.0, 40.0, 45.0]
const SPAWN_LIFT := 0.08
## Wind presets: calm, breeze, gusty (mean m/s, gust m/s).
const WIND_LEVELS := [
	{"name": "CALM", "mean": Vector3(0.3, 0, 0.2), "gust": 0.4},
	{"name": "BREEZE", "mean": Vector3(1.8, 0, 1.1), "gust": 2.2},
	{"name": "GUSTY", "mean": Vector3(3.6, 0, 2.4), "gust": 4.5},
]
## Hits below this just bounce; between this and crash_impact_speed chip a prop.
const PROP_STRIKE_SPEED := 3.5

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
## Phone controls: (climb, yaw, pitch, roll), each -1..1, read while
## `touch_active`. Keys still work alongside.
var touch_active := false
var touch_axes := Vector4.ZERO
var _touch_climb_prev := false
## Auto-hover throttle for beginners: W climbs, S sinks, letting go holds the
## height, and tilting adds thrust so flying forward doesn't lose height. Off =
## a real radio's throttle that stays where you leave it.
var auto_hover := true
var climb_speed := 5.0  # m/s while W is held
var sink_speed := 4.0  # m/s while S is held
var fast_factor := 3.0  # SHIFT + W / S: 15 m/s up, 12 m/s down
var spawn_transform := Transform3D.IDENTITY
## Chipped props from harder knocks (can be turned off in the menu).
var prop_damage_enabled := true
var wind_level := 1
# Per-flight stats, reset on arming.
var max_altitude := 0.0
var max_distance := 0.0
var min_voltage := 99.0
var flight_start_mah := 0.0
var uptilt_index := 3
var fpv_camera: Camera3D
var visual: DroneVisual
var audio: MotorAudio
var sounds: DroneSounds
var fx: DroneFX
## Mean breeze; gusts are layered on top, and it dies down under a roof.
@export var wind_mean := Vector3(1.8, 0.0, 1.1)
@export var wind_gust := 2.2

var _expected_velocity := Vector3.ZERO
var _reset_pending := false
var _pending_transform := Transform3D.IDENTITY
var _ground_tick := 0
var _reset_interp := false
var _throttle := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _roll := 0.0
var _wind_noise := FastNoiseLite.new()
var _wind_time := 0.0
var _shelter := 0.0  # 1 when something overhead blocks the breeze (indoors)
var _shelter_tick := 0
var _hover_i := 0.0  # auto-hover integral (m/s), soaks up model error and wind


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
	sounds = DroneSounds.new()
	add_child(sounds)
	fx = DroneFX.new()
	fx.drone = self
	add_child(fx)
	impacted.connect(sounds.impact)
	arm_changed.connect(func(on: bool) -> void:
		if on:
			sounds.arm()
		else:
			sounds.disarm())
	crashed.connect(func(_s: float) -> void: sounds.set_lost(true))
	was_reset.connect(func() -> void: sounds.set_lost(false))


func set_spawn(t: Transform3D) -> void:
	spawn_transform = t.orthonormalized()
	spawn_transform.origin += spawn_transform.basis.y * SPAWN_LIFT
	global_transform = spawn_transform
	reset_physics_interpolation()


func reset_to_spawn() -> void:
	_teleport(spawn_transform)
	_set_armed(false)
	is_crashed = false
	flight_time = 0.0
	top_speed = 0.0
	last_impact = 0.0
	sticks.reset()
	model.reset()
	was_reset.emit()


## Practice helper: put the quad back upright where it is, disarmed, same pack.
func recover_here() -> void:
	var fwd := -global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	_teleport(Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), global_position + Vector3.UP * 0.3))
	_set_armed(false)
	is_crashed = false
	sounds.set_lost(false)
	sticks.reset()
	model.reset_controller()


func set_wind_level(level: int) -> void:
	wind_level = posmod(level, WIND_LEVELS.size())
	wind_mean = WIND_LEVELS[wind_level].mean
	wind_gust = WIND_LEVELS[wind_level].gust


func set_fov(deg: float) -> void:
	fpv_camera.fov = deg


func _teleport(t: Transform3D) -> void:
	_pending_transform = t
	_reset_pending = true


func _set_armed(value: bool) -> void:
	if armed == value:
		return
	armed = value
	if armed:
		max_altitude = 0.0
		max_distance = 0.0
		min_voltage = model.voltage
		flight_start_mah = model.mah_used
		flight_time = 0.0
	elif flight_time > 1.0:
		flight_ended.emit({
			"time": flight_time, "top_speed": top_speed * 3.6, "max_altitude": max_altitude,
			"max_distance": max_distance, "mah": model.mah_used - flight_start_mah, "min_voltage": min_voltage,
			"crashed": is_crashed})
	arm_changed.emit(armed)


func toggle_arm() -> void:
	if armed:
		_set_armed(false)
		model.turtle = false
		return
	if is_crashed:
		_block("CRASHED - PRESS R")
	elif _throttle > 0.05:
		_block("THROTTLE NOT LOW")
	elif model.voltage < model.cells * 3.3:
		_block("BATTERY LOW")
	else:
		_set_armed(true)
		top_speed = 0.0
		# Lying on its back: arm into turtle mode to flip it over with the sticks.
		model.turtle = global_basis.y.y < -0.3 and linear_velocity.length() < 1.0
		model.reset_controller()


func cycle_uptilt() -> void:
	set_uptilt_index(uptilt_index + 1)


func set_uptilt_index(index: int) -> void:
	uptilt_index = posmod(index, UPTILTS.size())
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
		var climb := touch_axes.x if touch_active else 0.0
		var up := Input.is_action_pressed("throttle_up") or climb > 0.3
		var down := Input.is_action_pressed("throttle_down") or climb < -0.3
		var fast := Input.is_action_pressed("full_throw") or absf(climb) > 0.9
		var climb_started := climb > 0.3 and not _touch_climb_prev
		_touch_climb_prev = climb > 0.3
		# W takes off: arms first. A thumb pushed up arms in either throttle mode
		# (phones have no arm key; MANUAL still needs the throttle low to arm).
		if not armed and ((auto_hover and Input.is_action_just_pressed("throttle_up")) or climb_started):
			toggle_arm()
		sticks.cruise_limit = FlightModel.HORIZON_LEVEL_STICK if model.mode == FlightModel.Mode.HORIZON else 1.0
		sticks.update(delta, up, down,
			Input.is_action_pressed("yaw_left"), Input.is_action_pressed("yaw_right"),
			Input.is_action_pressed("pitch_forward"), Input.is_action_pressed("pitch_back"),
			Input.is_action_pressed("roll_left"), Input.is_action_pressed("roll_right"),
			Input.is_action_pressed("punch"), Input.is_action_pressed("cut"),
			Input.is_action_pressed("full_throw"))
		_throttle = sticks.throttle_out
		if auto_hover and not (Input.is_action_pressed("punch") or Input.is_action_pressed("cut")):
			_throttle = _assisted_throttle(delta, up, down, fast)
			# Keep the radio in step so punch/chop and MANUAL carry on from here.
			sticks.throttle = _throttle
			sticks.throttle_out = _throttle
		_yaw = sticks.yaw
		_pitch = sticks.pitch
		_roll = sticks.roll
		if touch_active:
			if touch_axes.y != 0.0:
				_yaw = _expo(touch_axes.y)
			if touch_axes.z != 0.0:
				_pitch = _touch_stick(touch_axes.z)
			if touch_axes.w != 0.0:
				_roll = _touch_stick(touch_axes.w)
	if armed:
		flight_time += delta
		var from_pad := global_position - spawn_transform.origin
		max_altitude = maxf(max_altitude, from_pad.y)
		max_distance = maxf(max_distance, Vector2(from_pad.x, from_pad.z).length())
		min_voltage = minf(min_voltage, model.voltage)
		top_speed = maxf(top_speed, linear_velocity.length())
		if model.turtle and global_basis.y.y > 0.0:
			# Past vertical: gravity finishes the flip, the props stop.
			model.turtle = false
			model.motor_speed.fill(0.0)
			_set_armed(false)
	arm_block_timer = maxf(0.0, arm_block_timer - delta)
	var cell := model.voltage / model.cells
	sounds.set_low_battery(armed and cell < 3.45)
	if is_crashed:
		visual.led_state = DroneVisual.Led.CRASHED
	elif not armed:
		visual.led_state = DroneVisual.Led.DISARMED
	elif model.turtle:
		visual.led_state = DroneVisual.Led.TURTLE
	elif cell < 3.5:
		visual.led_state = DroneVisual.Led.LOW_BATTERY
	else:
		visual.led_state = DroneVisual.Led.ARMED
	_update_wind(delta)
	_update_ground_distance()
	if audio:
		audio.airspeed = linear_velocity.length()
	# Lost in the void or far away: put it back.
	if global_position.y < -60.0 or global_position.length() > 1500.0:
		reset_to_spawn()


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if _reset_pending:
		_reset_pending = false
		_reset_interp = true
		state.transform = _pending_transform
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
		impacted.emit(impact)
		if armed and impact > crash_impact_speed:
			is_crashed = true
			crashed.emit(impact)
			_set_armed(false)
		elif impact > PROP_STRIKE_SPEED and prop_damage_enabled and model.motor_speed[0] + model.motor_speed[2] > 0.1:
			_strike_prop(state, impact)
	model.step(dt, state.transform.basis, v, state.angular_velocity, _throttle, _yaw, _pitch, _roll, armed)
	state.apply_central_force(model.force)
	state.apply_torque(model.torque)
	_expected_velocity = v + (model.force / mass + state.total_gravity) * dt


## The prop nearest the contact takes the hit; harder knocks chip more off.
func _strike_prop(state: PhysicsDirectBodyState3D, impact: float) -> void:
	var local := state.transform.affine_inverse() * state.get_contact_local_position(0)
	var nearest := 0
	var best := INF
	for i in 4:
		var p: Vector2 = FlightModel.MOTOR_POS[i] * model.arm
		var d := Vector2(local.x, local.z).distance_squared_to(p)
		if d < best:
			best = d
			nearest = i
	var damage := (impact - PROP_STRIKE_SPEED) / (crash_impact_speed - PROP_STRIKE_SPEED) * 0.6
	model.prop_health[nearest] = maxf(model.prop_health[nearest] - damage, 0.15)


func indoors() -> bool:
	return _shelter > 0.5


func worst_prop() -> float:
	var h := model.prop_health
	return minf(minf(h.x, h.y), minf(h.z, h.w))


func current_sticks() -> Vector4:
	return Vector4(_throttle, _yaw, _pitch, _roll)


## Softer around centre for fine thumb corrections, full rate at the rim.
static func _expo(v: float) -> float:
	return v * (0.35 + 0.65 * v * v)


## Thumb/tilt pitch and roll. HORIZON: most of the throw is the self-levelled
## tilt range and only the outer rim reaches full stick, where it flips.
func _touch_stick(v: float) -> float:
	if model.mode != FlightModel.Mode.HORIZON:
		return _expo(v)
	var a := absf(v)
	var level := FlightModel.HORIZON_LEVEL_STICK
	var out := a / 0.85 * level if a <= 0.85 else lerpf(level, 1.0, clampf((a - 0.85) / 0.1, 0.0, 1.0))
	return signf(v) * out


## Auto-hover: a vertical-speed controller that works out the thrust for the
## wanted climb rate and divides by the tilt. On its side or upside down it
## idles the motors, the way a pilot chops throttle through a flip, then catches
## the drop as the quad comes back upright.
func _assisted_throttle(delta: float, up: bool, down: bool, fast := false) -> float:
	if not armed or model.turtle:
		_hover_i = 0.0
		return 0.0
	var tilt := global_basis.y.y
	var spin := global_basis.transposed() * angular_velocity
	if tilt < 0.3 or Vector2(spin.x, spin.z).length() > 4.0:
		if model.attitude_hold and model.mode == FlightModel.Mode.HORIZON:
			# Sideways or upside down on purpose: W/S scale thrust around a
			# hover-ish push, so you can carve knife-edge or punch inverted.
			var k := 1.7 if up else (0.1 if down else 0.55)
			return model.throttle_for_thrust(model.mass * 9.8 * k)
		return 0.0  # flipping or rolling: chop, then catch it once it stops
	var target := (climb_speed * float(up) - sink_speed * float(down)) * (fast_factor if fast else 1.0)
	# Brake before the ground (6 m/s^2) so a fast drop still touches down gently.
	target = maxf(target, -maxf(1.2, sqrt(12.0 * maxf(model.ground_distance - 0.3, 0.0))))
	var err := target - linear_velocity.y
	_hover_i = clampf(_hover_i + err * delta, -2.0, 2.0)
	var accel := clampf(3.0 * err + 1.5 * _hover_i, -9.0, 25.0)
	return model.throttle_for_thrust(model.mass * (9.8 + accel) / tilt)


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


func _update_ground_distance() -> void:
	_ground_tick -= 1
	if _ground_tick > 0:
		return
	_ground_tick = 3
	var from := global_position
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 25.0)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	model.ground_distance = from.distance_to(hit.position) if not hit.is_empty() else INF
