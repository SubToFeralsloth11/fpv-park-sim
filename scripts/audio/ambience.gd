class_name Ambience
extends Node
## Park soundscape, all synthesised at start-up: a breeze bed whose gusts swell
## and fade, a faint city rumble behind the trees, and birdsong (a few chirp
## phrases played at random pitch, pan and timing). Indoors the outside world
## is muffled down.

const MIX_RATE := 22050

var volume := 0.6
## 0 outdoors .. 1 inside a building.
var indoors := 0.0
var _wind: AudioStreamPlayer
var _city: AudioStreamPlayer
var _birds: Array[AudioStreamWAV] = []
var _bird_players: Array[AudioStreamPlayer] = []
var _next_bird := 1.5
var _indoor_smooth := 0.0


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var lp := [0.0, 0.0, 0.0]
	# 6 s breeze loop: filtered noise with a gust swell that loops seamlessly.
	_wind = _loop_player(_wav(MIX_RATE * 6, func(i: int) -> float:
		var t := float(i) / (MIX_RATE * 6)
		lp[0] += (rng.randf_range(-1, 1) - lp[0]) * 0.035
		lp[1] += (lp[0] - lp[1]) * 0.25
		return lp[1] * 5.0 * (0.65 + 0.35 * sin(TAU * t) * sin(TAU * t * 2.0 + 1.0)), true))
	# City rumble: very low, slow.
	_city = _loop_player(_wav(MIX_RATE * 4, func(i: int) -> float:
		var t := float(i) / MIX_RATE
		lp[2] += (rng.randf_range(-1, 1) - lp[2]) * 0.01
		return lp[2] * 9.0 + sin(TAU * 55.0 * t) * 0.03, true))
	for v in 5:
		_birds.append(_bird_phrase(rng, v))
	for k in 3:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_bird_players.append(p)


func _process(delta: float) -> void:
	_indoor_smooth = lerpf(_indoor_smooth, indoors, 1.0 - exp(-delta * 2.0))
	var outside := 1.0 - 0.8 * _indoor_smooth
	_wind.volume_db = _db(volume * 0.22 * outside)
	_city.volume_db = _db(volume * 0.08)
	_next_bird -= delta
	if _next_bird <= 0.0:
		_next_bird = randf_range(0.6, 4.0)
		for p in _bird_players:
			if not p.playing:
				p.stream = _birds.pick_random()
				p.pitch_scale = randf_range(0.85, 1.2)
				p.volume_db = _db(volume * randf_range(0.08, 0.3) * outside)
				p.play()
				break


## A short song: 2-6 notes, each a quick frequency sweep with a little warble.
func _bird_phrase(rng: RandomNumberGenerator, variant: int) -> AudioStreamWAV:
	var notes := rng.randi_range(2, 6)
	var note_len := rng.randf_range(0.05, 0.12)
	var gap := rng.randf_range(0.03, 0.09)
	var f0 := rng.randf_range(2600.0, 4200.0)
	var sweep := rng.randf_range(-1800.0, 1500.0) * (1 if variant % 2 == 0 else -1)
	var total := int((note_len + gap) * notes * MIX_RATE)
	var phase := [0.0]
	return _wav(total, func(i: int) -> float:
		var t := float(i) / MIX_RATE
		var slot := note_len + gap
		var k := int(t / slot)
		var local := t - k * slot
		if local > note_len:
			return 0.0
		var u := local / note_len
		var f := f0 + sweep * u + 120.0 * sin(TAU * 38.0 * t) - k * 90.0
		phase[0] += f / MIX_RATE
		var env := sin(PI * u)
		return sin(TAU * phase[0]) * env * env * 0.5, false)


func _loop_player(stream: AudioStreamWAV) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -80.0
	add_child(p)
	p.play()
	return p


func _db(gain: float) -> float:
	return linear_to_db(gain) if gain > 0.0005 else -80.0


func _wav(frames: int, sample: Callable, loop := false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(frames * 2)
	for i in frames:
		data.encode_s16(i * 2, int(clampf(sample.call(i), -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = frames
	return wav
