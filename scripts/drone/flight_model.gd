class_name FlightModel
extends RefCounted
## Physics and flight controller of a 5-inch freestyle quad (6S, 650 g all-up).
##
## Body frame matches Godot: +X right, +Y up (thrust axis), -Z forward (nose).
## Pipeline per physics tick: sticks -> rate setpoint (Betaflight "Actual" rates or
## self-level) -> rate PID -> airmode mixer (thrust-linearised) -> motor lag ->
## thrust with inflow loss and battery sag -> drag, rotor H-force, prop wash.
## Gravity is not included in `force`; the physics engine applies it.

## ACRO: sticks command rotation rates, nothing self-levels (real freestyle).
## ANGLE: sticks command a tilt, the quad levels itself, no flips.
## HORIZON: levels itself like ANGLE, but a full stick throw rotates like ACRO,
## so flips and rolls work and letting go brings it back level.
enum Mode { ACRO, ANGLE, HORIZON }
const MODE_NAMES := ["ACRO", "ANGLE", "HORIZON"]
## In HORIZON this much stick already gives the full self-level tilt; beyond it
## the stick fades into acro rates.
const HORIZON_LEVEL_STICK := 0.6

const AIR_DENSITY := 1.225
const GROUND_EFFECT_RADIUS := 0.15  # m, effective radius of the 4-rotor group
const CELL_FULL := 4.2
## Motor layout: front-right, rear-right, rear-left, front-left (x = right, y = back).
const MOTOR_POS: Array[Vector2] = [Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1)]
## Reaction yaw torque on the body per motor (diagonal pairs spin the same way).
const MOTOR_YAW: Array[float] = [-1.0, 1.0, -1.0, 1.0]
## Betaflight "Actual" rate presets: centre deg/s, max deg/s, expo (pitch, yaw, roll).
const RATE_PRESETS := [
	{"name": "SMOOTH", "center": Vector3(150, 140, 150), "max": Vector3(560, 420, 560), "expo": Vector3(0.40, 0.25, 0.40)},
	{"name": "FREESTYLE", "center": Vector3(200, 180, 200), "max": Vector3(720, 520, 720), "expo": Vector3(0.45, 0.30, 0.45)},
	{"name": "SNAPPY", "center": Vector3(250, 220, 250), "max": Vector3(900, 650, 900), "expo": Vector3(0.50, 0.35, 0.50)},
]

# --- Airframe ---
var mass := 0.65
var inertia := Vector3(0.0021, 0.0034, 0.0019)  # pitch (x), yaw (y), roll (z), kg m^2
var arm := 0.080  # motor offset from the centre along X and Z (225 mm wheelbase)
var motor_thrust_max := 14.7  # N per motor at full charge (1.5 kgf)
var yaw_torque_coeff := 0.016  # reaction torque per newton of thrust (m)
var prop_pitch_speed := 58.0  # m/s; axial inflow at this speed cancels thrust at full rpm
var motor_tau_up := 0.020  # s, spool-up time constant
var motor_tau_down := 0.045  # s, spool-down (no active braking)
var motor_idle := 0.055  # idle command while armed
var drag_area := Vector3(0.020, 0.016, 0.012)  # Cd*A per body axis: side, top, front (m^2)
var rotor_drag := 0.008  # in-plane H-force per newton of thrust per m/s

# --- Battery: 6S 1100 mAh LiPo ---
var cells := 6
var capacity_mah := 1100.0
var pack_resistance := 0.028  # ohm, cells + wiring
var full_throttle_current := 150.0  # A for all four motors at full rpm and full voltage
var electronics_current := 0.7  # A: FC, VTX, camera

# --- Rates ---
var rate_preset := 1
var center_rate := Vector3(200, 180, 200)
var max_rate := Vector3(720, 520, 720)
var rate_expo := Vector3(0.45, 0.30, 0.45)

# --- Rate PID, working in angular acceleration ---
var kp := Vector3(42.0, 26.0, 42.0)  # (rad/s^2) per (rad/s) of error
var ki := Vector3(160.0, 120.0, 160.0)
var kd := Vector3(0.30, 0.10, 0.30)  # on measured angular acceleration
var kff := Vector3(1.0, 1.0, 1.0)  # setpoint-derivative feed-forward
var iterm_limit := 0.5  # rad of integrated error
var angle_max_deg := 55.0
var angle_gain := 9.0  # 1/s, self-level strength
var angle_rate_limit := 400.0  # deg/s

# --- State (read by OSD, audio and visuals) ---
var mode := Mode.ACRO
## HORIZON trick mode (X): self-levelling off, the quad holds whatever attitude
## you leave it at, so it can fly knife-edge or upside down. X again levels it.
var attitude_hold := false
var motor_speed := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  # normalised rpm 0..1
var motor_thrust := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])  # N
var total_thrust := 0.0
var mah_used := 0.0
var current := 0.0
var voltage := 25.2
var force := Vector3.ZERO  # world space, excluding gravity
var torque := Vector3.ZERO  # world space
var rate_setpoint := Vector3.ZERO  # body rad/s
var prop_wash := 0.0  # 0..1, how hard the quad is descending through its own wash
var wind := Vector3.ZERO  # world air velocity (m/s), set by the owner each tick
## Betaflight "flip over after crash": props spin backwards, only the motors that
## lever the quad toward the stick direction run, the controller is bypassed.
var turtle := false
## Betaflight airmode: keep full attitude authority at zero throttle by raising
## the collective. Off = motors clip at idle and the quad goes limp on a chop.
var airmode := true
## Height of the frame above whatever is below it (m), set by the owner.
var ground_distance := INF
## Per-motor prop condition 1 = new, 0 = shredded. Chipped props lose thrust and
## shake the frame; a new pack (reset) means fresh props too.
var prop_health := Vector4.ONE
## 0..1 frame vibration (props, damage, wash) for camera shake and the OSD.
var vibration := 0.0
## RC smoothing (s): Betaflight filters the radio's stick steps before the rate
## controller so feed-forward doesn't kick on every input change.
var rc_smoothing := 0.018
var _rc := Vector4.ZERO  # smoothed throttle, yaw, pitch, roll

var _iterm := Vector3.ZERO
var _prev_rate := Vector3.ZERO
var _prev_setpoint := Vector3.ZERO
var _d_filtered := Vector3.ZERO
var _ff_filtered := Vector3.ZERO
var _wash_noise := Vector3.ZERO
var _wash_thrust := 0.0
var _rng := RandomNumberGenerator.new()
var _vib_noise := Vector3.ZERO


func _init() -> void:
	apply_rate_preset(rate_preset)
	voltage = cells * CELL_FULL


func apply_rate_preset(index: int) -> void:
	rate_preset = posmod(index, RATE_PRESETS.size())
	var p: Dictionary = RATE_PRESETS[rate_preset]
	center_rate = p.center
	max_rate = p.max
	rate_expo = p.expo


func rate_preset_name() -> String:
	return RATE_PRESETS[rate_preset].name


## Fresh battery, motors stopped, controller reset.
func reset() -> void:
	turtle = false
	prop_health = Vector4.ONE
	_rc = Vector4.ZERO
	mah_used = 0.0
	current = 0.0
	voltage = cells * CELL_FULL
	for i in 4:
		motor_speed[i] = 0.0
		motor_thrust[i] = 0.0
	total_thrust = 0.0
	force = Vector3.ZERO
	torque = Vector3.ZERO
	reset_controller()


func reset_controller() -> void:
	_iterm = Vector3.ZERO
	_prev_rate = Vector3.ZERO
	_prev_setpoint = Vector3.ZERO
	_d_filtered = Vector3.ZERO
	_ff_filtered = Vector3.ZERO
	rate_setpoint = Vector3.ZERO


## Betaflight "Actual" rates: stick (-1..1) -> rad/s for axis 0 pitch, 1 yaw, 2 roll.
func actual_rate(stick: float, axis: int) -> float:
	var x := clampf(stick, -1.0, 1.0)
	var expo := rate_expo[axis]
	var expof := absf(x) * (pow(x, 5) * expo + x * (1.0 - expo))
	var stick_movement := maxf(0.0, max_rate[axis] - center_rate[axis])
	return deg_to_rad(x * center_rate[axis] + stick_movement * expof)


## Advances the model one tick. Sticks: throttle 0..1; yaw/pitch/roll -1..1 with
## +pitch = stick forward (nose down), +roll = right, +yaw = right.
func step(dt: float, basis: Basis, velocity: Vector3, angular_velocity: Vector3,
		throttle: float, yaw: float, pitch: float, roll: float, armed: bool) -> void:
	_rc = _rc.lerp(Vector4(throttle, yaw, pitch, roll), 1.0 - exp(-dt / rc_smoothing))
	throttle = _rc.x
	yaw = _rc.y
	pitch = _rc.z
	roll = _rc.w
	var inv := basis.transposed()
	var w := inv * angular_velocity
	var v := inv * (velocity - wind)
	var vf := voltage / (cells * CELL_FULL)

	# Four motors in a Vector4: a value type, so the 240 Hz loop allocates nothing.
	var targets := Vector4.ZERO
	if armed and turtle:
		reset_controller()
		# Reverse thrust of motor i (pushing along body -Y) twists the body about
		# (p.y, 0, -p.x); run the motors whose twist matches the stick.
		var want := Vector3(-pitch, 0.0, -roll)
		var amount := minf(want.length(), 1.0)
		if amount > 0.05:
			want = want.normalized()
			for i in 4:
				var p := MOTOR_POS[i]
				var lever := Vector3(p.y, 0.0, -p.x).normalized().dot(want)
				targets[i] = clampf(lever, 0.0, 1.0) * amount
	elif armed:
		rate_setpoint = _setpoint(basis, yaw, pitch, roll)
		var u := _pid(dt, w, vf)
		var cmd := motor_idle + (1.0 - motor_idle) * clampf(throttle, 0.0, 1.0)
		targets = _mix(cmd * cmd, u)
		for i in 4:
			targets[i] = sqrt(targets[i])
	else:
		reset_controller()

	# Motors: first-order spool with slower spin-down.
	for i in 4:
		var s := motor_speed[i]
		var tau := motor_tau_up if targets[i] > s else motor_tau_down
		motor_speed[i] = s + (targets[i] - s) * (1.0 - exp(-dt / tau))

	# Thrust: rpm follows battery voltage; axial inflow (climbing or flying fast
	# nose-down) eats thrust, descending into the wash adds a little but turbulently.
	var tau_body := Vector3.ZERO
	total_thrust = 0.0
	# Ground effect: the cushion of air under the props near a surface
	# (Cheeseman-Bennett with the rotor group's effective radius).
	var ground_gain := 1.0
	if ground_distance < 1.0 and basis.y.y > 0.5:
		var r := GROUND_EFFECT_RADIUS / (4.0 * maxf(ground_distance, GROUND_EFFECT_RADIUS * 0.5))
		ground_gain = minf(1.0 / (1.0 - r * r), 1.25)
	for i in 4:
		var s := motor_speed[i]
		var pitch_speed := prop_pitch_speed * maxf(s * vf, 0.05)
		var inflow := clampf(1.0 - v.y / pitch_speed, 0.0, 1.25)
		var t := motor_thrust_max * vf * vf * s * s * inflow * ground_gain * (0.55 + 0.45 * prop_health[i])
		if turtle:
			t *= -0.35  # props are far less efficient spinning backwards
		motor_thrust[i] = t
		total_thrust += t
		var p := MOTOR_POS[i] * arm
		tau_body += Vector3(-p.y * t, MOTOR_YAW[i] * yaw_torque_coeff * t, p.x * t)

	# Prop wash: shaking when sinking through your own disturbed air.
	var hover_ratio := absf(total_thrust) / (mass * 9.8)
	prop_wash = clampf((-v.y - 1.5) / 6.0, 0.0, 1.0) * clampf(hover_ratio, 0.0, 2.5) / 2.5
	var target_noise := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
	_wash_noise = _wash_noise.lerp(target_noise, 1.0 - exp(-dt / 0.02))
	_wash_thrust = lerpf(_wash_thrust, _rng.randf_range(-1, 1), 1.0 - exp(-dt / 0.02))
	tau_body += _wash_noise * Vector3(0.045, 0.015, 0.045) * prop_wash
	# A chipped prop is out of balance: it shakes the frame at rpm.
	var worst_prop := minf(minf(prop_health.x, prop_health.y), minf(prop_health.z, prop_health.w))
	var mean_speed := (motor_speed[0] + motor_speed[1] + motor_speed[2] + motor_speed[3]) * 0.25
	_vib_noise = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
	tau_body += _vib_noise * 0.04 * (1.0 - worst_prop) * mean_speed
	vibration = clampf(mean_speed * 0.25 + (1.0 - worst_prop) * mean_speed * 2.0 + prop_wash * 0.6, 0.0, 1.0)
	var thrust := total_thrust * (1.0 + 0.12 * prop_wash * _wash_thrust)

	# Aerodynamic drag on the airframe plus rotor H-force in the propeller plane.
	var drag := -0.5 * AIR_DENSITY * Vector3(
		drag_area.x * absf(v.x) * v.x,
		drag_area.y * absf(v.y) * v.y,
		drag_area.z * absf(v.z) * v.z)
	var h_force := -rotor_drag * total_thrust * Vector3(v.x, 0.0, v.z)
	# Spinning props resist rotation a little.
	var rot_damp := -w * 0.0006 * (0.3 + hover_ratio)

	force = basis * (Vector3(0.0, thrust, 0.0) + drag + h_force)
	torque = basis * (tau_body + rot_damp)
	_update_battery(dt)


func _setpoint(basis: Basis, yaw: float, pitch: float, roll: float) -> Vector3:
	var yaw_rate := actual_rate(yaw, 1)
	var acro := Vector3(-actual_rate(pitch, 0), -yaw_rate, -actual_rate(roll, 2))
	if mode == Mode.ACRO or (mode == Mode.HORIZON and attitude_hold):
		return acro
	# Horizon: self-level up to HORIZON_LEVEL_STICK, then fade into acro rates
	# so a full stick throw rolls or flips the quad all the way round.
	var stick_scale := 1.0
	var acro_mix := 0.0
	if mode == Mode.HORIZON:
		stick_scale = 1.0 / HORIZON_LEVEL_STICK
		acro_mix = smoothstep(HORIZON_LEVEL_STICK + 0.1, 0.95, maxf(absf(pitch), absf(roll)))
		if acro_mix >= 1.0:
			return acro
	# Self-level: stick commands an attitude; yaw turns about world up.
	var fwd := -basis.z
	var right := basis.x
	var up := basis.y
	var limit := deg_to_rad(angle_rate_limit)
	var yaw_world := basis.transposed() * Vector3(0.0, -yaw_rate, 0.0)
	var level: Vector3
	if mode == Mode.HORIZON and up.y < 0.0:
		# Upside down with the stick let go: rotate the short way back upright
		# (per-axis angles are ambiguous past 90 degrees).
		var axis := basis.transposed() * up.cross(Vector3.UP)
		if axis.length_squared() < 1e-6:
			axis = Vector3(0.0, 0.0, 1.0)
		level = axis.normalized() * minf(angle_gain * acos(clampf(up.y, -1.0, 1.0)), limit) + yaw_world
	else:
		var cur_pitch := atan2(fwd.y, up.y)
		var cur_roll := atan2(-right.y, up.y)
		var max_angle := deg_to_rad(angle_max_deg)
		var want_pitch := clampf(pitch * stick_scale, -1.0, 1.0) * max_angle
		var want_roll := clampf(roll * stick_scale, -1.0, 1.0) * max_angle
		var pitch_rate := clampf(angle_gain * (-want_pitch - cur_pitch), -limit, limit)
		var roll_rate := clampf(angle_gain * (want_roll - cur_roll), -limit, limit)
		level = Vector3(pitch_rate, 0.0, -roll_rate) + yaw_world
	return level.lerp(acro, acro_mix)


## Throttle (0..1) whose collective makes this much total thrust at the present
## battery voltage, ignoring inflow, ground effect and prop damage.
func throttle_for_thrust(newtons: float) -> float:
	var vf := voltage / (cells * CELL_FULL)
	var cmd := sqrt(maxf(newtons, 0.0) / (4.0 * motor_thrust_max * vf * vf))
	return clampf((cmd - motor_idle) / (1.0 - motor_idle), 0.0, 1.0)


func mode_name() -> String:
	if mode == Mode.HORIZON and attitude_hold:
		return "HORIZON FREE"
	return MODE_NAMES[mode]


## Returns normalised torque commands in thrust-fraction units per axis.
func _pid(dt: float, w: Vector3, vf: float) -> Vector3:
	var err := rate_setpoint - w
	var sp_accel := (rate_setpoint - _prev_setpoint) / dt
	_prev_setpoint = rate_setpoint
	_ff_filtered = _ff_filtered.lerp(sp_accel, 1.0 - exp(-dt / 0.010))
	var meas_accel := (w - _prev_rate) / dt
	_prev_rate = w
	_d_filtered = _d_filtered.lerp(meas_accel, 1.0 - exp(-dt / 0.005))
	for a in 3:
		# I-term relax: don't wind up while the pilot is moving the stick fast.
		var relax := clampf(1.0 - absf(sp_accel[a]) / 40.0, 0.0, 1.0)
		_iterm[a] = clampf(_iterm[a] + err[a] * dt * relax, -iterm_limit, iterm_limit)
	var alpha := kp * err + ki * _iterm + kff * _ff_filtered - kd * _d_filtered
	var t := motor_thrust_max * vf * vf
	var unit := Vector3(4.0 * arm * t, 4.0 * yaw_torque_coeff * t, 4.0 * arm * t)
	return alpha * inertia / unit


## Airmode mixer: keeps full attitude authority at zero and full throttle by
## shifting the collective, roll/pitch take priority over yaw.
func _mix(collective: float, u: Vector3) -> Vector4:
	var idle_f := motor_idle * motor_idle
	var avail := 1.0 - idle_f
	var rp := Vector4.ZERO
	var yw := Vector4.ZERO
	for i in 4:
		rp[i] = -MOTOR_POS[i].y * u.x + MOTOR_POS[i].x * u.z
		yw[i] = MOTOR_YAW[i] * u.y
	var span_rp := _span(rp)
	if span_rp > avail:
		rp *= avail / span_rp
		span_rp = avail
	var out := rp + yw
	var span := _span(out)
	if span > avail:
		out = rp + yw * clampf((avail - span_rp) / (span - span_rp), 0.0, 1.0)
	if not airmode:
		# Without airmode the corrections can't exceed what the throttle gives
		# them: chop the throttle and the quad goes limp.
		var reach := maxf(maxf(absf(out.x), absf(out.y)), maxf(absf(out.z), absf(out.w)))
		if reach > collective:
			out *= collective / reach
	out += Vector4.ONE * collective
	var lo := minf(minf(out.x, out.y), minf(out.z, out.w))
	var hi := maxf(maxf(out.x, out.y), maxf(out.z, out.w))
	var shift := 0.0
	if lo < idle_f and airmode:
		shift = idle_f - lo
	elif hi > 1.0:
		shift = 1.0 - hi
	return (out + Vector4.ONE * shift).clamp(Vector4.ONE * idle_f, Vector4.ONE)


static func _span(v: Vector4) -> float:
	return maxf(maxf(v.x, v.y), maxf(v.z, v.w)) - minf(minf(v.x, v.y), minf(v.z, v.w))


func _update_battery(dt: float) -> void:
	var motor_load := 0.0
	for s in motor_speed:
		motor_load += pow(s, 2.5)
	var vf := voltage / (cells * CELL_FULL)
	current = full_throttle_current * motor_load * 0.25 * vf + electronics_current
	mah_used += current * dt / 3.6
	var soc := clampf(1.0 - mah_used / capacity_mah, 0.0, 1.0)
	voltage = maxf(cells * 3.0, cells * _cell_rest_voltage(soc) - current * pack_resistance)


## LiPo open-circuit voltage per cell against state of charge.
static func _cell_rest_voltage(soc: float) -> float:
	const CURVE := [[0.0, 3.30], [0.05, 3.55], [0.15, 3.68], [0.3, 3.76], [0.5, 3.85], [0.7, 3.95], [0.9, 4.08], [1.0, 4.20]]
	for i in range(1, CURVE.size()):
		if soc <= CURVE[i][0]:
			var a: Array = CURVE[i - 1]
			var b: Array = CURVE[i]
			return lerpf(a[1], b[1], (soc - a[0]) / (b[0] - a[0]))
	return CELL_FULL
