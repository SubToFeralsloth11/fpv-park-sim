class_name MotorAudio
extends Node
## Motor/prop sound. Each motor plays a looped 3-blade buzz (blade-pass
## harmonics) pitched to its own rpm, so the four motors beat against each other,
## plus the ESC whine and air rush that grows with speed. The waveforms are
## generated once; the engine's mixer does the per-sample work, so this costs a
## handful of property writes per frame instead of a GDScript sample loop.

const MIX_RATE := 44100
const BUZZ_PERIOD := 100  # samples per blade-pass cycle: 441 Hz at pitch 1
const WHINE_PERIOD := 40  # 1102.5 Hz at pitch 1
const IDLE_RPM := 1800.0
const MAX_RPM := 32000.0
const HEADROOM := 0.6  # six loops share the master bus without clipping

var model: FlightModel
var airspeed := 0.0
var distance_gain := 1.0  # 1 when the listener rides on the quad

var _motors: Array[AudioStreamPlayer] = []
var _whine: AudioStreamPlayer
var _air: AudioStreamPlayer


func _ready() -> void:
	var buzz := _loop(func(i: int) -> float:
		var x := TAU * float(i % BUZZ_PERIOD) / BUZZ_PERIOD
		return 0.55 * sin(x) + 0.32 * sin(2.0 * x + 0.7) + 0.2 * sin(3.0 * x + 1.3) \
			+ 0.12 * sin(4.0 * x + 2.1) + 0.08 * sin(6.0 * x + 0.4) + 0.05 * sin(9.0 * x + 2.0), BUZZ_PERIOD * 40)
	for i in 4:
		var p := _player(buzz)
		p.play(randf() * 0.09)  # different phases so the motors don't sum coherently
		_motors.append(p)
	_whine = _player(_loop(func(i: int) -> float:
		return absf(float(i % WHINE_PERIOD) / WHINE_PERIOD * 2.0 - 1.0) * 2.0 - 1.0, WHINE_PERIOD * 100))
	_whine.play()
	var rng := RandomNumberGenerator.new()
	var lp := [0.0]
	_air = _player(_loop(func(_i: int) -> float:
		lp[0] += (rng.randf() * 2.0 - 1.0 - lp[0]) * 0.18
		return lp[0] * 2.5, MIX_RATE))
	_air.play()


func _process(_delta: float) -> void:
	if model == null:
		return
	var mean_rpm := 0.0
	var thrust_sum := 0.0
	for i in 4:
		var s := model.motor_speed[i]
		var rpm := IDLE_RPM + s * (MAX_RPM - IDLE_RPM)
		mean_rpm += rpm * 0.25
		thrust_sum += absf(model.motor_thrust[i])
		var p := _motors[i]
		p.pitch_scale = clampf(rpm / 60.0 * 3.0 / (float(MIX_RATE) / BUZZ_PERIOD), 0.05, 8.0)
		p.volume_db = _db((0.02 + 0.2 * s * s) * distance_gain * (1.0 if s > 0.01 else 0.0))
	_whine.pitch_scale = clampf(mean_rpm / 60.0 * 7.0 / (float(MIX_RATE) / WHINE_PERIOD), 0.05, 8.0)
	_whine.volume_db = _db(clampf(thrust_sum / 40.0, 0.0, 1.0) * 0.035 * distance_gain)
	_air.pitch_scale = 0.7 + clampf(airspeed / 40.0, 0.0, 1.0) * 0.8
	_air.volume_db = _db((clampf(airspeed / 35.0, 0.0, 1.0) * 0.25 + clampf(thrust_sum / 60.0, 0.0, 1.0) * 0.08) * distance_gain)


func _player(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	return p


func _db(gain: float) -> float:
	return linear_to_db(gain * HEADROOM) if gain > 0.0005 else -80.0


## Builds a looping 16-bit mono stream from a sample function.
static func _loop(sample: Callable, frames: int) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(clampf(sample.call(i), -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = frames
	return wav
