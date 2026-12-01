class_name MotorAudio
extends AudioStreamPlayer
## Synthesised motor/prop sound: each motor plays a 3-blade buzz (blade-pass
## harmonics) at its own rpm so the four motors beat against each other, plus the
## ESC whine and air rush that grows with speed.

const MIX_RATE := 22050.0
const TABLE_SIZE := 2048
const IDLE_RPM := 1800.0
const MAX_RPM := 32000.0

var model: FlightModel
var airspeed := 0.0
var distance_gain := 1.0  # 1 when the listener rides on the quad

var _playback: AudioStreamGeneratorPlayback
var _table := PackedFloat32Array()
var _phase := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _whine_phase := 0.0
var _noise := 0.0
var _gain := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.08
	stream = gen
	volume_db = -6.0
	_table.resize(TABLE_SIZE)
	for i in TABLE_SIZE:
		var x := TAU * i / TABLE_SIZE
		_table[i] = 0.55 * sin(x) + 0.32 * sin(2.0 * x + 0.7) + 0.2 * sin(3.0 * x + 1.3) \
			+ 0.12 * sin(4.0 * x + 2.1) + 0.08 * sin(6.0 * x + 0.4) + 0.05 * sin(9.0 * x + 2.0)
	play()
	_playback = get_stream_playback()


func _process(_delta: float) -> void:
	if model == null or _playback == null:
		return
	var frames := _playback.get_frames_available()
	if frames <= 0:
		return
	var inc := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var target_gain := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var mean_rpm := 0.0
	var thrust_sum := 0.0
	for i in 4:
		var s := model.motor_speed[i]
		var rpm := 0.0 if s < 0.01 else IDLE_RPM + s * (MAX_RPM - IDLE_RPM)
		mean_rpm += rpm * 0.25
		inc[i] = rpm / 60.0 * 3.0 / MIX_RATE * TABLE_SIZE
		target_gain[i] = (0.02 + 0.2 * s * s) * distance_gain
		thrust_sum += model.motor_thrust[i]
	var whine_inc := mean_rpm / 60.0 * 7.0 / MIX_RATE
	var whine_gain := clampf(thrust_sum / 40.0, 0.0, 1.0) * 0.035 * distance_gain
	var noise_gain := (clampf(airspeed / 35.0, 0.0, 1.0) * 0.25 + clampf(thrust_sum / 60.0, 0.0, 1.0) * 0.08) * distance_gain
	var buf := PackedVector2Array()
	buf.resize(frames)
	var g := _gain
	var p0 := _phase[0]
	var p1 := _phase[1]
	var p2 := _phase[2]
	var p3 := _phase[3]
	var size := float(TABLE_SIZE)
	for f in frames:
		# Gains glide per sample to avoid zipper noise.
		g[0] += (target_gain[0] - g[0]) * 0.002
		g[1] += (target_gain[1] - g[1]) * 0.002
		g[2] += (target_gain[2] - g[2]) * 0.002
		g[3] += (target_gain[3] - g[3]) * 0.002
		p0 = fmod(p0 + inc[0], size)
		p1 = fmod(p1 + inc[1], size)
		p2 = fmod(p2 + inc[2], size)
		p3 = fmod(p3 + inc[3], size)
		var s := _table[int(p0)] * g[0] + _table[int(p1)] * g[1] + _table[int(p2)] * g[2] + _table[int(p3)] * g[3]
		_whine_phase = fmod(_whine_phase + whine_inc, 1.0)
		s += (absf(_whine_phase * 2.0 - 1.0) * 2.0 - 1.0) * whine_gain
		_noise += (_rng.randf() * 2.0 - 1.0 - _noise) * 0.25
		s += _noise * noise_gain
		s = s * 0.9 / (1.0 + absf(s) * 0.5)  # soft clip: four motors at full chat can sum past 1
		buf[f] = Vector2(s, s)
	_phase[0] = p0
	_phase[1] = p1
	_phase[2] = p2
	_phase[3] = p3
	_gain = g
	_playback.push_buffer(buf)
