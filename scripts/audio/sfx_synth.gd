extends Node
class_name SfxSynth

## Procedural retro-PSX sci-fi sound synthesizer for tactile hand interaction feedback.
## Generates crisp AudioStreamWAV buffers in memory with zero external file dependencies.

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0

func _ready() -> void:
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)
	_build_all_sounds()

func play(sound_name: String, volume_db: float = -8.0, pitch: float = 1.0) -> void:
	if not _streams.has(sound_name):
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = _streams[sound_name]
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()

func _build_all_sounds() -> void:
	_streams["button_click"] = _make_tone_burst(0.075, 920.0, 1480.0, 0.35, 0.08)
	_streams["button_ok"] = _make_dual_chime(587.3, 880.0, 0.22)
	_streams["lever_clunk"] = _make_tone_burst(0.14, 180.0, 72.0, 0.55, 0.35)
	_streams["dial_tick"] = _make_tone_burst(0.035, 640.0, 420.0, 0.28, 0.15)
	_streams["fuse_snap"] = _make_dual_chime(330.0, 660.0, 0.26)
	_streams["grab"] = _make_tone_burst(0.055, 280.0, 380.0, 0.25, 0.12)
	_streams["release"] = _make_tone_burst(0.05, 340.0, 210.0, 0.20, 0.10)
	_streams["gunshot"] = _make_gunshot(0.19)
	_streams["empty_click"] = _make_tone_burst(0.04, 1600.0, 900.0, 0.30, 0.22)
	_streams["mag_eject"] = _make_tone_burst(0.11, 520.0, 240.0, 0.32, 0.20)
	_streams["mag_insert"] = _make_dual_chime(410.0, 780.0, 0.16)
	_streams["holster"] = _make_tone_burst(0.09, 260.0, 160.0, 0.25, 0.25)
	_streams["target_hit"] = _make_dual_chime(740.0, 1180.0, 0.18)
	_streams["heal"] = _make_dual_chime(523.25, 1046.5, 0.30)
	_streams["snap_turn"] = _make_tone_burst(0.06, 220.0, 320.0, 0.16, 0.18)
	_streams["watch_open"] = _make_dual_chime(660.0, 990.0, 0.14)
	# Mars Bio-Horror Monster Combat SFX
	_streams["monster_roar"] = _make_tone_burst(0.48, 175.0, 68.0, 0.62, 0.58)
	_streams["armor_ricochet"] = _make_tone_burst(0.11, 2100.0, 980.0, 0.42, 0.25)
	_streams["acid_explosion"] = _make_tone_burst(0.55, 190.0, 38.0, 0.78, 0.72)
	_streams["acid_hiss"] = _make_tone_burst(0.38, 1450.0, 620.0, 0.35, 0.85)
	_streams["heavy_slam"] = _make_tone_burst(0.36, 130.0, 32.0, 0.80, 0.45)
	_streams["flesh_hit"] = _make_tone_burst(0.12, 260.0, 95.0, 0.52, 0.55)
	_streams["core_shatter"] = _make_dual_chime(280.0, 640.0, 0.28)

func _make_tone_burst(duration: float, start_freq: float, end_freq: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start_freq * 13.0)
	for i in count:
		var t := float(i) / float(count)
		var freq := lerpf(start_freq, end_freq, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - t, 1.8) * minf(1.0, float(i) / 40.0)
		var sig := sin(phase) * (1.0 - noise_mix) + rng.randf_range(-1.0, 1.0) * noise_mix
		var sample := int(clampf(sig * env * amp, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	return _wrap_wav(data)

func _make_dual_chime(freq1: float, freq2: float, duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var half := int(floor(float(count) * 0.5))
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var is_second := i >= half
		var local_t := float(i - (half if is_second else 0)) / float(half)
		var freq := freq2 if is_second else freq1
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - local_t, 1.4) * minf(1.0, local_t * 25.0)
		var sig := (sin(phase) * 0.75 + sin(phase * 2.0) * 0.25) * env * 0.35
		var sample := int(clampf(sig, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	return _wrap_wav(data)

func _make_gunshot(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42077
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count)
		var thump_freq := lerpf(240.0, 48.0, minf(1.0, t * 3.5))
		phase += TAU * thump_freq / float(SAMPLE_RATE)
		var env := pow(1.0 - t, 2.4)
		var noise := rng.randf_range(-1.0, 1.0) * pow(1.0 - t, 1.6)
		var sig := (sin(phase) * 0.55 + noise * 0.75) * env * 0.65
		var sample := int(clampf(sig, -1.0, 1.0) * 32767.0)
		data[i * 2] = sample & 0xFF
		data[i * 2 + 1] = (sample >> 8) & 0xFF
	return _wrap_wav(data)

func _wrap_wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	return wav
