class_name KeyboardSticks
extends RefCounted
## Turns digital keys into smooth analog stick positions.
## Yaw/pitch/roll spring back to centre; the longer a key is held the further the
## stick travels, so taps make fine corrections and holds give full rates for flips.
## Throttle is non-centring like a real radio: it stays where you leave it.

var ramp_time := 0.28  # s of holding until full deflection
var ramp_curve := 1.7  # > 1: short taps stay small
var return_time := 0.045  # centring time constant after release
var follow_time := 0.018  # smoothing toward the ramp target
var throttle_slow_rate := 0.22  # throttle per second when tapping
var throttle_fast_rate := 0.95  # throttle per second after holding throttle_accel_time
var throttle_accel_time := 0.5
var throttle_follow_time := 0.03
var punch_time := 0.05  # time constant of punch (full) / cut (zero) throttle
## Pitch/roll travel when the full-throw key isn't held. 1 = keys alone reach full
## stick; HORIZON lowers it so cruising stays level and SHIFT throws for flips.
var cruise_limit := 1.0

var throttle := 0.0  # remembered throttle position
var throttle_out := 0.0  # what the radio sends: throttle with punch/cut applied
var yaw := 0.0
var pitch := 0.0
var roll := 0.0

var _hold_time := [0.0, 0.0, 0.0]
var _hold_dir := [0, 0, 0]
var _throttle_hold := 0.0


func reset() -> void:
	throttle = 0.0
	throttle_out = 0.0
	yaw = 0.0
	pitch = 0.0
	roll = 0.0
	_hold_time = [0.0, 0.0, 0.0]
	_hold_dir = [0, 0, 0]
	_throttle_hold = 0.0


func update(dt: float, throttle_up: bool, throttle_down: bool, yaw_left: bool, yaw_right: bool,
		pitch_forward: bool, pitch_back: bool, roll_left: bool, roll_right: bool,
		punch: bool, cut: bool, full_throw := false) -> void:
	var reach := 1.0 if full_throw else cruise_limit
	yaw = _axis(0, dt, int(yaw_right) - int(yaw_left), yaw)
	pitch = _axis(1, dt, int(pitch_forward) - int(pitch_back), pitch, reach)
	roll = _axis(2, dt, int(roll_right) - int(roll_left), roll, reach)

	var dir := int(throttle_up) - int(throttle_down)
	if dir != 0:
		_throttle_hold += dt
		var rate := lerpf(throttle_slow_rate, throttle_fast_rate, clampf(_throttle_hold / throttle_accel_time, 0.0, 1.0))
		throttle = clampf(throttle + dir * rate * dt, 0.0, 1.0)
	else:
		_throttle_hold = 0.0

	var target := throttle
	var tau := throttle_follow_time
	if punch:
		target = 1.0
		tau = punch_time
	elif cut:
		target = 0.0
		tau = punch_time
	throttle_out += (target - throttle_out) * (1.0 - exp(-dt / tau))
	if absf(throttle_out - target) < 0.0005:
		throttle_out = target


func _axis(i: int, dt: float, dir: int, value: float, reach := 1.0) -> float:
	if dir == 0:
		_hold_time[i] = 0.0
		_hold_dir[i] = 0
		value *= exp(-dt / return_time)
		return 0.0 if absf(value) < 0.001 else value
	if dir != _hold_dir[i]:
		_hold_dir[i] = dir
		_hold_time[i] = 0.0
	_hold_time[i] += dt
	var target := dir * pow(minf(_hold_time[i] / ramp_time, 1.0), ramp_curve) * reach
	return value + (target - value) * (1.0 - exp(-dt / follow_time))
