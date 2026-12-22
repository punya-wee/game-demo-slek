extends Node
class_name SfxSynth

## Hollywood Sci-Fi Horror Procedural Audio & Adaptive Score Engine for SLEK.
## Generates rich multi-layered 16-bit PCM SFX + cavernous steel-hall reverb +
## seamless looping adaptive tension/chase music beds in memory (zero external files!).

const SAMPLE_RATE := 22050

var _streams: Dictionary = {}
var _music_streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _next_player: int = 0
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_active_a: bool = true
var _current_bed: String = ""
var _music_tween: Tween


func _ready() -> void:
	for _i in 16:
		var p := AudioStreamPlayer.new()
		p.volume_db = -8.0
		add_child(p)
		_players.append(p)
	_music_a = AudioStreamPlayer.new()
	_music_a.volume_db = -60.0
	add_child(_music_a)
	_music_b = AudioStreamPlayer.new()
	_music_b.volume_db = -60.0
	add_child(_music_b)
	_build_all_sounds()
	_build_music_beds()


func play(sound_name: String, volume_db: float = -8.0, pitch: float = 1.0) -> void:
	if not _streams.has(sound_name):
		return
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = _streams[sound_name]
	player.volume_db = volume_db
	player.pitch_scale = pitch
	player.play()


## Smoothly crossfades looping cinematic ambience / adrenaline horror tension score beds!
## Beds: "lab_calm" | "breach_chase" | "combat_tension" | "" (silence)
func set_music_bed(bed_name: String, fade_sec: float = 0.85, target_db: float = -12.0) -> void:
	if bed_name == _current_bed:
		return
	_current_bed = bed_name
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween().set_parallel(true)

	var out_p := _music_a if _music_active_a else _music_b
	var in_p := _music_b if _music_active_a else _music_a
	_music_active_a = not _music_active_a

	if out_p.playing:
		_music_tween.tween_property(out_p, "volume_db", -55.0, maxf(0.12, fade_sec))
		_music_tween.chain().tween_callback(func():
			if out_p.volume_db <= -50.0:
				out_p.stop()
		)

	if bed_name == "" or not _music_streams.has(bed_name):
		return
	in_p.stream = _music_streams[bed_name]
	in_p.volume_db = -50.0
	in_p.pitch_scale = 1.0
	in_p.play()
	_music_tween.tween_property(in_p, "volume_db", target_db, maxf(0.12, fade_sec))


func stop_music_bed(fade_sec: float = 0.6) -> void:
	set_music_bed("", fade_sec)


func get_sound_names() -> Array:
	return _streams.keys()


func get_music_bed_names() -> Array:
	return _music_streams.keys()


func _build_all_sounds() -> void:
	# Tactile VR Hand & UI SFX
	_streams["button_click"] = _make_tone_burst(0.075, 920.0, 1480.0, 0.35, 0.08)
	_streams["button_ok"] = _make_dual_chime(587.3, 880.0, 0.22)
	_streams["lever_clunk"] = _make_metal_impact(0.24, 175.0, 62.0, 0.58, 0.30)
	_streams["dial_tick"] = _make_tone_burst(0.035, 640.0, 420.0, 0.28, 0.15)
	_streams["fuse_snap"] = _make_dual_chime(330.0, 660.0, 0.26)
	_streams["grab"] = _make_tone_burst(0.055, 280.0, 380.0, 0.25, 0.12)
	_streams["release"] = _make_tone_burst(0.05, 340.0, 210.0, 0.20, 0.10)
	_streams["gunshot"] = _make_tactical_gunshot(0.28)
	_streams["empty_click"] = _make_tone_burst(0.045, 1680.0, 880.0, 0.34, 0.22)
	_streams["mag_eject"] = _make_tone_burst(0.12, 540.0, 220.0, 0.36, 0.22)
	_streams["mag_insert"] = _make_dual_chime(410.0, 820.0, 0.17)
	_streams["holster"] = _make_tone_burst(0.09, 260.0, 150.0, 0.26, 0.25)
	_streams["target_hit"] = _make_dual_chime(740.0, 1180.0, 0.18)
	_streams["heal"] = _make_dual_chime(523.25, 1046.5, 0.32)
	_streams["snap_turn"] = _make_tone_burst(0.06, 220.0, 320.0, 0.16, 0.18)
	_streams["watch_open"] = _make_dual_chime(660.0, 1120.0, 0.18)
	_streams["console_beep"] = _make_dual_chime(1180.0, 1560.0, 0.14)

	# Blockbuster Mars Bio-Horror Monster & Combat SFX (with real hall echo & FM growl!)
	_streams["monster_roar"] = _make_bio_roar(0.92)
	_streams["brute_bellow"] = _make_brute_bellow(1.38)
	_streams["armor_ricochet"] = _make_ricochet(0.24)
	_streams["acid_explosion"] = _make_acid_explosion(0.95)
	_streams["acid_hiss"] = _make_pressurized_hiss(0.65, 0.28)
	_streams["heavy_slam"] = _make_heavy_stomp(0.58)
	_streams["flesh_hit"] = _make_tone_burst(0.14, 240.0, 78.0, 0.58, 0.58)
	_streams["core_shatter"] = _make_glass_shatter_cinema(0.62)

	# Hollywood Cinematic Cutscene & Urgent High-Security Emergency Alarm SFX
	_streams["cinematic_braam"] = _make_cinematic_braam(1.85)
	_streams["power_down"] = _make_substation_power_down(1.65)
	_streams["glass_shatter"] = _make_glass_shatter_cinema(1.22)
	_streams["klaxon_alarm"] = _make_cavern_klaxon(2.35)
	_streams["evac_siren"] = _make_evac_hilo_siren(2.40)
	_streams["pa_alert_chime"] = _make_pa_alert_chime(0.95)
	_streams["lockdown_seal"] = _make_lockdown_seal(1.15)
	_streams["door_slam"] = _make_hydraulic_door_slam(1.28)
	_streams["metal_bang"] = _make_metal_impact(0.68, 145.0, 34.0, 0.88, 0.42)
	_streams["vent_rip"] = _make_vent_metal_rip(0.92)
	_streams["footstep_sprint"] = _make_boot_footstep(0.15)
	_streams["heartbeat"] = _make_heartbeat_tense(0.86)


func _build_music_beds() -> void:
	_music_streams["lab_calm"] = _make_bed_lab_calm(3.2)
	_music_streams["breach_chase"] = _make_bed_breach_chase(2.8)
	_music_streams["combat_tension"] = _make_bed_combat_tension(3.2)


# ==============================================================================
# SEAMLESS LOOPING CINEMATIC AMBIENCE & ADRENALINE HORROR SCORE BEDS
# ==============================================================================

func _make_bed_lab_calm(duration: float) -> AudioStreamWAV:
	# Deep subterranean Mars Mega-Institute turbine hum + cold sterile airflow + eerie suspended sci-fi fifth pad!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77101
	var lp := 0.0
	var f_sub := roundf(45.0 * duration) / duration
	var f_hum := roundf(90.0 * duration) / duration
	var f_pad1 := roundf(130.8 * duration) / duration
	var f_pad2 := roundf(196.0 * duration) / duration
	var f_lfo := 1.0 / duration
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var swell := 0.72 + 0.28 * sin(TAU * f_lfo * t)
		var sub := sin(TAU * f_sub * t) * 0.28 + sin(TAU * f_hum * t) * 0.12
		var pad := (sin(TAU * f_pad1 * t) * 0.10 + sin(TAU * f_pad2 * t) * 0.07) * swell
		var raw_n := rng.randf_range(-1.0, 1.0)
		lp = lp * 0.94 + raw_n * 0.06
		buf[i] = clampf((sub + pad + lp * 0.28) * 0.62, -0.95, 0.95)
	return _wrap_float_wav(buf, true)


func _make_bed_breach_chase(duration: float) -> AudioStreamWAV:
	# BLOCKBUSTER HORROR CHASE SCORE: 130 BPM driving sub-bass pulse + detuned Hans Zimmer low brass swells + industrial ticks!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 88421
	var lp_brass := 0.0
	var lp_noise := 0.0
	var f1 := roundf(55.0 * duration) / duration # A1 ominous root
	var f2 := roundf(58.27 * duration) / duration # Bb1 dissonant minor-2nd horror tension!
	var f_sub := roundf(27.5 * duration) / duration
	var beats := 6.0 # 6 driving pulses per 2.8s (~128.5 BPM!)
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var beat_phase := fmod((t / duration) * beats, 1.0)
		var sub_phase := fmod((t / duration) * beats * 2.0, 1.0)
		# Heavy cinematic taiko/sub kick thump on every beat
		var kick_env := exp(-beat_phase * 14.0)
		var kick_f := lerpf(115.0, 38.0, minf(1.0, beat_phase * 5.0))
		var kick := sin(TAU * kick_f * beat_phase * 0.35) * kick_env * 0.55
		# Frantic 1/8th-note industrial metallic ticking percussion
		var tick_env := exp(-sub_phase * 34.0)
		var tick := rng.randf_range(-1.0, 1.0) * tick_env * 0.26
		# Detuned low horror brass saw-like wave pushed through warm low-pass
		var saw1 := fmod(t * f1, 1.0) * 2.0 - 1.0
		var saw2 := fmod(t * f2, 1.0) * 2.0 - 1.0
		var brass_swell := 0.55 + 0.45 * sin(TAU * (t / duration) * 2.0 - 0.8)
		lp_brass = lp_brass * 0.84 + (saw1 * 0.5 + saw2 * 0.5) * 0.16
		var brass := lp_brass * brass_swell * 0.56
		var sub_bed := sin(TAU * f_sub * t) * 0.22
		# Subtle distant echoing Red-Alert facility siren undertone woven into the chase bed!
		var siren_cyc := fmod((t / duration) * 2.0, 1.0)
		var siren_f := (roundf(880.0 * duration) / duration) if siren_cyc < 0.48 else (roundf(660.0 * duration) / duration)
		var siren_env := sin(clampf(siren_cyc / 0.48 if siren_cyc < 0.48 else (siren_cyc - 0.48) / 0.52, 0.0, 1.0) * PI)
		var distant_siren := tanh(sin(TAU * siren_f * t) * 1.4) * siren_env * 0.085
		lp_noise = lp_noise * 0.90 + rng.randf_range(-1.0, 1.0) * 0.10
		buf[i] = clampf((kick + tick + brass + sub_bed + distant_siren + lp_noise * 0.10) * 0.82, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.28)
	return _wrap_float_wav(buf, true)


func _make_bed_combat_tension(duration: float) -> AudioStreamWAV:
	# Dark brooding VR survival-combat pulse (keeps adrenaline high without drowning out gunshots & roars!)
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 55319
	var lp := 0.0
	var f_root := roundf(49.0 * duration) / duration
	var f_fifth := roundf(73.4 * duration) / duration
	for i in count:
		var t := float(i) / float(SAMPLE_RATE)
		var pulse_p := fmod((t / duration) * 4.0, 1.0)
		var thump := sin(TAU * 46.0 * t) * exp(-pulse_p * 9.0) * 0.34
		var drone := sin(TAU * f_root * t) * 0.20 + sin(TAU * f_fifth * t) * 0.09
		lp = lp * 0.92 + rng.randf_range(-1.0, 1.0) * 0.08
		buf[i] = clampf((thump + drone + lp * 0.16) * 0.68, -0.95, 0.95)
	return _wrap_float_wav(buf, true)


# ==============================================================================
# HOLLYWOOD LAYERED ACTION & HORROR SFX GENERATORS
# ==============================================================================

func _make_cinematic_braam(duration: float) -> AudioStreamWAV:
	# Iconic sci-fi blockbuster trailer BRAAAM brass drop for grand establishing & breach reveals!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var lp := 0.0
	var p1 := 0.0
	var p2 := 0.0
	var p3 := 0.0
	for i in count:
		var t := float(i) / float(count)
		var env := minf(1.0, t * 22.0) * pow(1.0 - t, 1.35)
		var f := lerpf(62.0, 44.0, t * 0.65)
		p1 += TAU * f / float(SAMPLE_RATE)
		p2 += TAU * (f * 1.008) / float(SAMPLE_RATE)
		p3 += TAU * (f * 2.0) / float(SAMPLE_RATE)
		var raw := (sin(p1) + 0.55 * sin(p1 * 2.0) + 0.38 * sin(p2 * 3.0) + 0.25 * sin(p3 * 5.0))
		var sat := tanh(raw * 1.45)
		lp = lp * 0.72 + sat * 0.28
		buf[i] = lp * env * 0.85
	_apply_hall_reverb(buf, 0.42)
	return _wrap_float_wav(buf, false)


func _make_substation_power_down(duration: float) -> AudioStreamWAV:
	# Massive 3-stage Mars base blackout: turbine pitch-drop + 3 staggered heavy breaker CLUNKS + electrical arc!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 30405
	var phase := 0.0
	var p2 := 0.0
	var lp := 0.0
	for i in count:
		var t := float(i) / float(count)
		var freq := lerpf(260.0, 26.0, pow(t, 0.72))
		phase += TAU * freq / float(SAMPLE_RATE)
		p2 += TAU * (freq * 1.505) / float(SAMPLE_RATE)
		var env := minf(1.0, t * 25.0) * pow(1.0 - t, 1.15)
		var turbine := (sin(phase) * 0.55 + sin(p2) * 0.25 + sin(phase * 3.0) * 0.14) * env
		# 3 heavy substation breaker relay CLUNKs at t=0.05, 0.28, 0.56
		var clunk := 0.0
		for ct: float in [0.05, 0.28, 0.56]:
			var dt: float = t - ct
			if dt >= 0.0 and dt < 0.09:
				var ce := exp(-dt * 45.0)
				clunk += (sin(dt * 520.0) * 0.55 + rng.randf_range(-1.0, 1.0) * 0.65) * ce * 0.75
		# High-voltage electric arc crackle right after first breaker trip
		var arc := 0.0
		if t > 0.24 and t < 0.62:
			arc = rng.randf_range(-1.0, 1.0) * (0.28 if sin(t * 280.0) > 0.35 else 0.06)
		lp = lp * 0.70 + (turbine + clunk) * 0.30
		buf[i] = clampf((lp * 0.85 + clunk * 0.5 + arc) * 0.82, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.36)
	return _wrap_float_wav(buf, false)


func _make_glass_shatter_cinema(duration: float) -> AudioStreamWAV:
	# Multi-tank pressurized Cryo-Glass explosion: sub pressure pop + 24 overlapping shard chimes + cascading debris + gas hiss!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90125
	var p_sub := 0.0
	# Pre-generate 16 glass shard hit timings & crisp resonant frequencies
	var s_t: PackedFloat32Array = []
	var s_f: PackedFloat32Array = []
	for si in 16:
		s_t.append(rng.randf_range(0.01, 0.62))
		s_f.append(rng.randf_range(2200.0, 6600.0))
	for i in count:
		var t := float(i) / float(count)
		# Deep pressurized cryo-chamber blowout thump at t=0
		var sub_f := lerpf(115.0, 32.0, minf(1.0, t * 4.5))
		p_sub += TAU * sub_f / float(SAMPLE_RATE)
		var sub := sin(p_sub) * exp(-t * 9.5) * 0.68
		# Initial explosive fracture transient + pressurized gas hiss
		var blast := rng.randf_range(-1.0, 1.0) * exp(-t * 6.5) * 0.55
		var gas := rng.randf_range(-1.0, 1.0) * minf(1.0, t * 14.0) * pow(1.0 - t, 1.4) * 0.22
		# Staggered cascading glass shard chimes hitting the lab floor!
		var shards := 0.0
		var sec := float(i) / float(SAMPLE_RATE)
		for si in 16:
			var dt := sec - s_t[si] * duration
			if dt >= 0.0 and dt < 0.22:
				var se := exp(-dt * 22.0)
				shards += sin(TAU * s_f[si] * dt) * se * 0.14
		buf[i] = clampf((sub + blast + gas + shards) * 0.85, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.34)
	return _wrap_float_wav(buf, false)


func _make_cavern_klaxon(duration: float) -> AudioStreamWAV:
	# URGENT 3-PULSE BIO-CONTAINMENT RED ALERT KLAXON ("WHOOOP! — WHOOOP! — WHOOOP!"):
	# Aggressive upward brass-reed sweep (330Hz -> 920Hz) + mechanical 36Hz diaphragm rattle + piezo strobe chirp + cavernous hall echo!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var p1 := 0.0
	var p2 := 0.0
	var p_piezo := 0.0
	var p_buzz := 0.0
	for i in count:
		var sec := float(i) / float(SAMPLE_RATE)
		# 3 urgent pulses spaced every 0.76s (0.58s active blast + 0.18s echo gap!)
		var pulse_idx := int(floorf(sec / 0.76))
		var local_s := sec - float(pulse_idx) * 0.76
		var sig := 0.0
		if pulse_idx < 3 and local_s < 0.58:
			var u := local_s / 0.58
			# Sharp urgent upward siren sweep -> fierce locked upper warning tone -> quick drop-off!
			var f := lerpf(330.0, 920.0, pow(minf(1.0, u / 0.42), 0.72))
			if u > 0.78:
				f = lerpf(920.0, 740.0, (u - 0.78) / 0.22)
			p1 += TAU * f / float(SAMPLE_RATE)
			p2 += TAU * (f * 1.015) / float(SAMPLE_RATE)
			p_piezo += TAU * (f * 2.0) / float(SAMPLE_RATE)
			p_buzz += TAU * 36.0 / float(SAMPLE_RATE)
			var env := minf(1.0, u * 18.0) * (1.0 if u < 0.82 else maxf(0.0, 1.0 - (u - 0.82) / 0.18))
			var reed := 0.86 + 0.14 * sin(p_buzz)
			var horn := tanh((sin(p1) + 0.62 * sin(p1 * 2.0) + 0.44 * sin(p2 * 3.0) + 0.24 * sin(p1 * 5.0)) * 1.75) * reed
			var strobe := sin(p_piezo) * (0.20 if u > 0.36 else 0.05)
			sig = (horn * 0.52 + strobe) * env
		buf[i] = clampf(sig, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.50)
	return _wrap_float_wav(buf, false)


func _make_evac_hilo_siren(duration: float) -> AudioStreamWAV:
	# HIGH-SECURITY BIO-HAZARD DUAL-TONE HI-LO EVACUATION SIREN (980Hz <-> 710Hz rapid PA megaphone alert + hall reverb!)
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var p1 := 0.0
	var p2 := 0.0
	var cur_f := 980.0
	for i in count:
		var sec := float(i) / float(SAMPLE_RATE)
		var t := float(i) / float(count)
		var step := int(floorf(sec / 0.34))
		var target_f := 980.0 if (step % 2 == 0) else 710.0
		cur_f = lerpf(cur_f, target_f, 0.0085) # Authentic motorized PA siren pitch snap!
		p1 += TAU * cur_f / float(SAMPLE_RATE)
		p2 += TAU * (cur_f * 1.009) / float(SAMPLE_RATE)
		var env := minf(1.0, t * 14.0) * (1.0 if t < 0.84 else maxf(0.0, 1.0 - (t - 0.84) / 0.16))
		var tone := tanh((sin(p1) + 0.55 * sin(p1 * 2.0) + 0.38 * sin(p2 * 3.0)) * 1.55)
		buf[i] = clampf(tone * env * 0.42, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.46)
	return _wrap_float_wav(buf, false)


func _make_pa_alert_chime(duration: float) -> AudioStreamWAV:
	# Authentic Mars Station PA Intercom Emergency Pre-Alert Chime (radio squelch + crisp E6 -> C6 -> A5 metallic chimes!)
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21405
	var p := 0.0
	for i in count:
		var sec := float(i) / float(SAMPLE_RATE)
		var sig := 0.0
		if sec < 0.045:
			sig = rng.randf_range(-1.0, 1.0) * exp(-sec * 55.0) * 0.35
		else:
			var nsec := sec - 0.045
			var note_i := int(floorf(nsec / 0.20))
			var nl := nsec - float(note_i) * 0.20
			var f := 1318.5 if note_i == 0 else (1046.5 if note_i == 1 else 880.0)
			if note_i < 3:
				p += TAU * f / float(SAMPLE_RATE)
				var ne := minf(1.0, nl * 90.0) * exp(-nl * 7.5)
				sig = (sin(p) * 0.72 + sin(p * 2.0) * 0.24 + sin(p * 3.0) * 0.12) * ne * 0.52
		buf[i] = clampf(sig, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.42)
	return _wrap_float_wav(buf, false)


func _make_lockdown_seal(duration: float) -> AudioStreamWAV:
	# 3 Rapid Armored Pneumatic Deadbolt Clanks + Pressurized Air Seal Lock!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40888
	var prev := 0.0
	for i in count:
		var sec := float(i) / float(SAMPLE_RATE)
		var sig := 0.0
		for ct: float in [0.04, 0.22, 0.40]:
			var dt: float = sec - ct
			if dt >= 0.0 and dt < 0.16:
				var e := exp(-dt * 26.0)
				sig += (sin(TAU * 185.0 * dt) * 0.55 + sin(TAU * 620.0 * dt) * 0.35 + rng.randf_range(-0.6, 0.6)) * e * 0.75
		if sec > 0.45 and sec < 1.05:
			var ht := (sec - 0.45) / 0.60
			var n := rng.randf_range(-1.0, 1.0)
			var hp := n - prev * 0.72
			prev = n
			sig += hp * sin(ht * PI) * 0.28
		buf[i] = clampf(sig, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.35)
	return _wrap_float_wav(buf, false)


func _make_bio_roar(duration: float) -> AudioStreamWAV:
	# Visceral FM-synthesized alien bio-horror screech/roar with throat growl modulation + raspy breath + reverb!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 66123
	var carrier := 0.0
	var mod := 0.0
	var bp := 0.0
	for i in count:
		var t := float(i) / float(count)
		var env := minf(1.0, t * 18.0) * pow(1.0 - t, 1.35)
		var cf := lerpf(240.0, 92.0, pow(t, 0.85)) + sin(t * 28.0) * 18.0
		var mf := lerpf(46.0, 22.0, t)
		mod += TAU * mf / float(SAMPLE_RATE)
		carrier += TAU * (cf + sin(mod) * 85.0) / float(SAMPLE_RATE)
		var vocal := tanh((sin(carrier) + 0.5 * sin(carrier * 2.15)) * 1.6)
		var rasp := rng.randf_range(-1.0, 1.0)
		bp = bp * 0.76 + rasp * 0.24
		buf[i] = clampf((vocal * 0.62 + bp * 0.48) * env * 0.78, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.38)
	return _wrap_float_wav(buf, false)


func _make_brute_bellow(duration: float) -> AudioStreamWAV:
	# Earth-shaking Colossal Brute S-03 Titan Bellow + metallic iron chain clank layer!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99303
	var c_ph := 0.0
	var m_ph := 0.0
	var lp := 0.0
	for i in count:
		var t := float(i) / float(count)
		var env := minf(1.0, t * 12.0) * pow(1.0 - t, 1.2)
		var cf := lerpf(92.0, 40.0, t) + sin(t * 16.0) * 6.0
		m_ph += TAU * 24.0 / float(SAMPLE_RATE)
		c_ph += TAU * (cf + sin(m_ph) * 42.0) / float(SAMPLE_RATE)
		var growl := tanh((sin(c_ph) * 0.75 + sin(c_ph * 0.5) * 0.55 + sin(c_ph * 2.02) * 0.35) * 1.7)
		# Heavy metallic iron chain clanks during roar
		var chain := 0.0
		for ct: float in [0.18, 0.42, 0.64]:
			var dt: float = t - ct
			if dt >= 0.0 and dt < 0.14:
				chain += (sin(dt * 1450.0) * 0.4 + sin(dt * 2380.0) * 0.3 + rng.randf_range(-0.5, 0.5)) * exp(-dt * 26.0) * 0.35
		lp = lp * 0.62 + (growl * env * 0.80) * 0.38
		buf[i] = clampf(lp + chain, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.46)
	return _wrap_float_wav(buf, false)


func _make_hydraulic_door_slam(duration: float) -> AudioStreamWAV:
	# Massive 5-ton armored hydraulic blast door crash: pressurized air hiss -> titanic sub-bass slam -> steel gong ring!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40404
	var p_sub := 0.0
	var lp := 0.0
	for i in count:
		var t := float(i) / float(count)
		# Stage 1 (0.00..0.24): Hydraulic actuator pressure release hiss + steel slide
		var hiss := 0.0
		if t < 0.28:
			var he := sin((t / 0.28) * PI)
			hiss = rng.randf_range(-1.0, 1.0) * he * 0.36
		# Stage 2 (0.22..1.00): Earth-shaking heavy blast door slam + metallic gong shudder!
		var slam := 0.0
		if t >= 0.20:
			var dt := (t - 0.20) / 0.80
			var sf := lerpf(135.0, 24.0, minf(1.0, dt * 3.8))
			p_sub += TAU * sf / float(SAMPLE_RATE)
			var boom := sin(p_sub) * exp(-dt * 4.8) * 0.92
			var gong := (sin(dt * 220.0 * TAU) * 0.24 + sin(dt * 347.0 * TAU) * 0.18 + sin(dt * 512.0 * TAU) * 0.12) * exp(-dt * 6.5)
			var crunch := rng.randf_range(-1.0, 1.0) * exp(-dt * 12.0) * 0.55
			slam = boom + gong + crunch
		lp = lp * 0.45 + (hiss + slam) * 0.55
		buf[i] = clampf(lp * 0.92, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.42)
	return _wrap_float_wav(buf, false)


func _make_metal_impact(duration: float, start_f: float, end_f: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start_f * 31.0)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count)
		var f := lerpf(start_f, end_f, minf(1.0, t * 2.5))
		phase += TAU * f / float(SAMPLE_RATE)
		var env := exp(-t * 5.2) * minf(1.0, float(i) / 16.0)
		var plate := sin(phase) * (1.0 - noise_mix) + (sin(phase * 2.74) * 0.35 + sin(phase * 4.18) * 0.22) * exp(-t * 8.0)
		var hit_n := rng.randf_range(-1.0, 1.0) * noise_mix * exp(-t * 10.0)
		buf[i] = clampf((plate + hit_n) * env * amp, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.35)
	return _wrap_float_wav(buf, false)


func _make_vent_metal_rip(duration: float) -> AudioStreamWAV:
	# Horrifying torn-aluminum duct screech + snapping metal rivets + electric spark crackle!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 50555
	var p1 := 0.0
	var p2 := 0.0
	for i in count:
		var t := float(i) / float(count)
		var env := minf(1.0, t * 20.0) * pow(1.0 - t, 1.25)
		var f1 := lerpf(1580.0, 380.0, pow(t, 0.75)) + sin(t * 48.0) * 120.0
		p1 += TAU * f1 / float(SAMPLE_RATE)
		p2 += TAU * (f1 * 1.414) / float(SAMPLE_RATE)
		var screech := tanh((sin(p1) + 0.65 * sin(p2)) * 1.5) * 0.45
		var tear := rng.randf_range(-1.0, 1.0) * (0.48 if sin(t * 75.0) > -0.2 else 0.14)
		buf[i] = clampf((screech + tear) * env * 0.78, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.32)
	return _wrap_float_wav(buf, false)


func _make_heavy_stomp(duration: float) -> AudioStreamWAV:
	# Subterranean 2.88m Brute juggernaut footfall boom + grating rattle + chamber echo!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 71122
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count)
		var f := lerpf(92.0, 24.0, minf(1.0, t * 4.0))
		phase += TAU * f / float(SAMPLE_RATE)
		var boom := sin(phase) * exp(-t * 6.5) * 0.92
		var grate := rng.randf_range(-1.0, 1.0) * exp(-t * 16.0) * 0.38
		buf[i] = clampf((boom + grate) * 0.88, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.38)
	return _wrap_float_wav(buf, false)


func _make_boot_footstep(duration: float) -> AudioStreamWAV:
	# Urgent lab-boot strike on industrial metal floor grating!
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12098
	var phase := 0.0
	var lp := 0.0
	for i in count:
		var t := float(i) / float(count)
		phase += TAU * lerpf(210.0, 72.0, minf(1.0, t * 4.5)) / float(SAMPLE_RATE)
		var thud := sin(phase) * exp(-t * 18.0) * 0.58
		var scuff := rng.randf_range(-1.0, 1.0) * exp(-t * 22.0) * 0.44
		lp = lp * 0.52 + (thud + scuff) * 0.48
		buf[i] = clampf(lp * 0.72, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.24)
	return _wrap_float_wav(buf, false)


func _make_tactical_gunshot(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42077
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count)
		var thump_f := lerpf(280.0, 42.0, minf(1.0, t * 4.5))
		phase += TAU * thump_f / float(SAMPLE_RATE)
		var punch := sin(phase) * exp(-t * 11.0) * 0.65
		var crack := rng.randf_range(-1.0, 1.0) * exp(-t * 7.5) * 0.78
		buf[i] = clampf((punch + crack) * 0.85, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.28)
	return _wrap_float_wav(buf, false)


func _make_acid_explosion(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 80888
	var phase := 0.0
	var lp := 0.0
	for i in count:
		var t := float(i) / float(count)
		phase += TAU * lerpf(165.0, 26.0, minf(1.0, t * 3.0)) / float(SAMPLE_RATE)
		var boom := sin(phase) * exp(-t * 4.5) * 0.88
		var sizzle := rng.randf_range(-1.0, 1.0) * pow(1.0 - t, 1.3) * 0.56
		lp = lp * 0.55 + (boom + sizzle) * 0.45
		buf[i] = clampf(lp * 0.92, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.36)
	return _wrap_float_wav(buf, false)


func _make_pressurized_hiss(duration: float, amp: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 61234
	var prev := 0.0
	for i in count:
		var t := float(i) / float(count)
		var env := minf(1.0, t * 14.0) * pow(1.0 - t, 1.4)
		var n := rng.randf_range(-1.0, 1.0)
		var hp := n - prev * 0.75
		prev = n
		buf[i] = clampf(hp * env * amp, -0.95, 0.95)
	return _wrap_float_wav(buf, false)


func _make_ricochet(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count)
		phase += TAU * lerpf(2900.0, 920.0, pow(t, 0.65)) / float(SAMPLE_RATE)
		var env := exp(-t * 9.0) * minf(1.0, float(i) / 10.0)
		buf[i] = clampf((sin(phase) * 0.7 + sin(phase * 2.1) * 0.3) * env * 0.52, -0.95, 0.95)
	_apply_hall_reverb(buf, 0.25)
	return _wrap_float_wav(buf, false)


func _make_heartbeat_tense(duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in count:
		var t := float(i) / float(count)
		var b1 := exp(-pow((t - 0.14) / 0.055, 2.0))
		var b2 := 0.76 * exp(-pow((t - 0.36) / 0.065, 2.0))
		phase += TAU * lerpf(64.0, 32.0, t) / float(SAMPLE_RATE)
		buf[i] = clampf(sin(phase) * (b1 + b2) * 0.85, -0.95, 0.95)
	return _wrap_float_wav(buf, false)


func _make_tone_burst(duration: float, start_freq: float, end_freq: float, amp: float, noise_mix: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(start_freq * 13.0)
	for i in count:
		var t := float(i) / float(count)
		var freq := lerpf(start_freq, end_freq, t)
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - t, 1.8) * minf(1.0, float(i) / 40.0)
		var sig := sin(phase) * (1.0 - noise_mix) + rng.randf_range(-1.0, 1.0) * noise_mix
		buf[i] = clampf(sig * env * amp, -0.95, 0.95)
	return _wrap_float_wav(buf, false)


func _make_dual_chime(freq1: float, freq2: float, duration: float) -> AudioStreamWAV:
	var count := int(SAMPLE_RATE * duration)
	var half := int(floor(float(count) * 0.5))
	var buf := PackedFloat32Array()
	buf.resize(count)
	var phase := 0.0
	for i in count:
		var is_second := i >= half
		var local_t := float(i - (half if is_second else 0)) / float(maxi(1, half))
		var freq := freq2 if is_second else freq1
		phase += TAU * freq / float(SAMPLE_RATE)
		var env := pow(1.0 - local_t, 1.4) * minf(1.0, local_t * 25.0)
		buf[i] = clampf((sin(phase) * 0.75 + sin(phase * 2.0) * 0.25) * env * 0.35, -0.95, 0.95)
	return _wrap_float_wav(buf, false)


# Multi-tap cavernous underground steel-chamber reverb (makes impacts, roars & klaxons sound HUGE!)
func _apply_hall_reverb(buf: PackedFloat32Array, wet: float) -> void:
	var n := buf.size()
	var d1 := int(SAMPLE_RATE * 0.068)
	var d2 := int(SAMPLE_RATE * 0.143)
	var d3 := int(SAMPLE_RATE * 0.237)
	for i in range(d1, n):
		var r := buf[i - d1] * 0.42
		if i >= d2:
			r += buf[i - d2] * 0.28
		if i >= d3:
			r += buf[i - d3] * 0.16
		buf[i] = clampf(buf[i] + r * wet, -0.98, 0.98)


func _wrap_float_wav(buf: PackedFloat32Array, loop_seamless: bool) -> AudioStreamWAV:
	var count := buf.size()
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var s := int(clampf(buf[i], -1.0, 1.0) * 32767.0)
		data[i * 2] = s & 0xFF
		data[i * 2 + 1] = (s >> 8) & 0xFF
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = SAMPLE_RATE
	wav.stereo = false
	wav.data = data
	if loop_seamless:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = count
	return wav
