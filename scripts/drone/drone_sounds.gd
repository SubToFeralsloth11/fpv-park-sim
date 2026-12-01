class_name DroneSounds
extends Node
## Flight-controller buzzer and frame sounds: arming/disarming beeps, the
## low-battery and lost-quad beepers, and impact thuds/prop ticks scaled by how
## hard the quad hit. All waveforms are generated once at start-up.

const MIX_RATE := 22050

var volume := 1.0
var _beep: AudioStreamPlayer
var _thud: AudioStreamPlayer
var _tick: AudioStreamPlayer
var _pattern: Array[float] = []  # remaining beep start times (s from now)
var _pattern_clock := 0.0
var _lost := false
var _low_battery := false
var _repeat_timer := 0.0
var _impact_cooldown := 0.0


func _ready() -> void:
	# Piezo buzzer: ~3.6 kHz square-ish tone, 90 ms.
	_beep = _player(_wav(int(MIX_RATE * 0.09), func(i: int) -> float:
		var t := float(i) / MIX_RATE
		var env := minf(1.0, minf(t / 0.004, (0.09 - t) / 0.01))
		return signf(sin(TAU * 3600.0 * t)) * 0.35 * env))
	var rng := RandomNumberGenerator.new()
	var lp := [0.0, 0.0]
	# Thud: low-passed noise with a fast decay and a body resonance.
	_thud = _player(_wav(int(MIX_RATE * 0.35), func(i: int) -> float:
		var t := float(i) / MIX_RATE
		lp[0] += (rng.randf_range(-1, 1) - lp[0]) * 0.08
		return (lp[0] * 3.0 + sin(TAU * 95.0 * t) * 0.6) * exp(-t * 14.0)))
	# Prop tick: bright noise burst, a few ms.
	_tick = _player(_wav(int(MIX_RATE * 0.06), func(i: int) -> float:
		var t := float(i) / MIX_RATE
		lp[1] += (rng.randf_range(-1, 1) - lp[1]) * 0.7
		return lp[1] * exp(-t * 70.0)))


func arm() -> void:
	_queue([0.0, 0.12, 0.24])


func disarm() -> void:
	_queue([0.0, 0.3])


func impact(speed: float) -> void:
	if _impact_cooldown > 0.0 or speed < 1.5:
		return
	_impact_cooldown = 0.08
	var hard := clampf((speed - 1.5) / 12.0, 0.0, 1.0)
	_thud.pitch_scale = randf_range(0.85, 1.15)
	_thud.volume_db = linear_to_db(maxf((0.25 + 0.75 * hard) * volume, 0.001))
	_thud.play()
	if speed > 3.0:
		_tick.pitch_scale = randf_range(0.9, 1.3)
		_tick.volume_db = linear_to_db(maxf(0.6 * hard * volume, 0.001))
		_tick.play()


## Betaflight beeps continuously after a crash so you can find the quad.
func set_lost(on: bool) -> void:
	_lost = on


func set_low_battery(on: bool) -> void:
	_low_battery = on


func _process(delta: float) -> void:
	_impact_cooldown -= delta
	_pattern_clock += delta
	while not _pattern.is_empty() and _pattern[0] <= _pattern_clock:
		_pattern.pop_front()
		_beep_now()
	_repeat_timer -= delta
	if _repeat_timer <= 0.0:
		if _lost:
			_repeat_timer = 1.2
			_queue([0.0, 0.15, 0.3])
		elif _low_battery:
			_repeat_timer = 2.0
			_queue([0.0, 0.15])
		else:
			_repeat_timer = 0.2


func _beep_now() -> void:
	_beep.volume_db = linear_to_db(maxf(0.5 * volume, 0.001))
	_beep.play()


func _queue(offsets: Array[float]) -> void:
	_pattern_clock = 0.0
	_pattern = offsets.duplicate()


func _player(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	add_child(p)
	return p


func _wav(frames: int, sample: Callable) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(clampf(sample.call(i), -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	return wav
