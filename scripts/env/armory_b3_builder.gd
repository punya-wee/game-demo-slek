extends Node3D
class_name ArmoryB3Builder

## Procedurally builds Stage 1: Ares Station B3 Security Armory — Option D ("Modular Hex-Arch Mars Underground Vault").
## Faithfully matches the selected Option D concept art & SLEK Proposal Fig. 4 / Section 6.1.7:
## - Chamfered octagonal vault ribs + procedural hexagonal white wall panels + clean tiled lab floor
## - Overhead dark-titanium conduit pipes + dual continuous recessed white-cyan ceiling neon coves
## - Signature glowing cyan circular stationary VR standing pad
## - Massive octagonal "B3-LAB" armored blast door (4.4m x 3.45m — easily fits Brute S-03 Boss!) leading to red-lit corridor
## - Left 2-tier white-composite weapon rack (exact non-overlapping mounts for AR-47, SG-12, M9-ARES & Spare Mag)
## - Right modular supply cube (Medkit + 3D SKIP console) & torn hexagonal-louver Air Vent with 4 amber warning diodes
## - Stark horror contrast: crimson blood drag trails & metallic claw gouges across pristine white hex panels
## - Dynamic lighting states ("normal" / "blackout" / "emergency" / "combat") & spark VFX hooks for Story Cutscene!

var front_door_left: StaticBody3D
var front_door_right: StaticBody3D
var front_beacon_mat: StandardMaterial3D
var vent_beacon_mat: StandardMaterial3D
var alarm_beacon_mat: StandardMaterial3D
var holo_board_root: Node3D
var holo_board_title: Label3D
var holo_board_body: Label3D
var holo_board_skip: Label3D
var _holo_bg_mesh: BoxMesh
var _holo_border_top: MeshInstance3D
var _holo_border_bot: MeshInstance3D
var _holo_border_left: MeshInstance3D
var _holo_border_right: MeshInstance3D
var _holo_board_w: float = 3.04
var _holo_board_h: float = 0.94
var _holo_refine_frames: int = 0

# Exact mount sockets on Left Weapon Station & Right Supply Station (ZERO prop overlap or sinking!)
var pistol_mount: Marker3D
var shotgun_mount: Marker3D
var rifle_mount: Marker3D
var mag_mount: Marker3D
var medkit_mount: Marker3D
var skip_btn_mount: Marker3D

# Dynamic lighting refs for Opening Story Cutscene (Normal -> Blackout -> Red Emergency -> Backup Combat Lights!)
var _main_light: DirectionalLight3D
var _fill_light: OmniLight3D
var _armory_spot: SpotLight3D
var _corridor_spot_1: SpotLight3D
var _corridor_spot_2: SpotLight3D
var _corridor_red_light: OmniLight3D
var _world_env: WorldEnvironment
var _neon_mat: StandardMaterial3D
var _door_lock_mat: StandardMaterial3D
var _vent_fan_rotor: Node3D

var _alarm_mode: bool = false
var _front_warn: bool = false
var _vent_warn: bool = false
var _lighting_mode: String = "combat"
var _time: float = 0.0
var _door_open_amount: float = 0.0
var _door_target_open: float = 0.0
var _door_slam_speed: float = 4.2


func _ready() -> void:
	_build_lighting()
	_build_hex_vault_room()
	_build_outbreak_details()
	_build_side_armory_stations()
	_build_diegetic_holo_board()


func set_front_door_open(open_now: bool) -> void:
	_door_target_open = 1.0 if open_now else 0.0


func set_door_open_amount(amount: float) -> void:
	_door_target_open = clampf(amount, 0.0, 1.0)


func set_door_open_instant(amount: float) -> void:
	_door_target_open = clampf(amount, 0.0, 1.0)
	_door_open_amount = _door_target_open
	if front_door_left != null:
		front_door_left.position.x = -1.10 - _door_open_amount * 1.98
	if front_door_right != null:
		front_door_right.position.x = 1.10 + _door_open_amount * 1.98


func set_door_slam_speed(spd: float) -> void:
	_door_slam_speed = maxf(1.5, spd)


func set_holo_board_visible(vis: bool) -> void:
	if holo_board_root != null:
		holo_board_root.visible = vis


func set_emergency_alarm(active: bool) -> void:
	_alarm_mode = active


func set_direction_warnings(front_active: bool, vent_active: bool) -> void:
	_front_warn = front_active
	_vent_warn = vent_active


func set_lighting_state(mode: String) -> void:
	_lighting_mode = mode
	if _main_light == null or _fill_light == null or _world_env == null or _neon_mat == null:
		return
	var env := _world_env.environment
	match mode:
		"normal":
			# Calm clinical white-cyan laboratory operations before the blackout
			_main_light.light_color = Color(0.92, 0.96, 1.0)
			_main_light.light_energy = 1.15
			_fill_light.light_color = Color(0.84, 0.94, 1.0)
			_fill_light.light_energy = 0.58
			if _armory_spot != null:
				_armory_spot.visible = true
				_armory_spot.light_energy = 2.6
				_armory_spot.shadow_enabled = true
			if _corridor_red_light != null:
				_corridor_red_light.visible = true
				_corridor_red_light.light_energy = 0.45
			if _corridor_spot_1 != null:
				_corridor_spot_1.visible = true
				_corridor_spot_1.light_energy = 1.2
			if _corridor_spot_2 != null:
				_corridor_spot_2.visible = true
				_corridor_spot_2.light_energy = 1.2
				_corridor_spot_2.shadow_enabled = false
			env.ambient_light_color = Color(0.55, 0.64, 0.74)
			env.ambient_light_energy = 0.42
			_neon_mat.albedo_color = Color(0.90, 0.98, 1.0)
			_neon_mat.emission = Color(0.82, 0.96, 1.0)
			_neon_mat.emission_energy_multiplier = 2.3
			if _door_lock_mat != null:
				_door_lock_mat.albedo_color = Color(0.18, 0.90, 1.0)
				_door_lock_mat.emission = Color(0.18, 0.90, 1.0)
		"blackout":
			# Sudden eerie total facility power failure (lets Bio-Lab local SpotLight3D shadows dominate cleanly!)
			_main_light.light_color = Color(0.32, 0.38, 0.48)
			_main_light.light_energy = 0.06
			_fill_light.light_color = Color(0.60, 0.14, 0.12)
			_fill_light.light_energy = 0.12
			if _armory_spot != null:
				_armory_spot.visible = false
				_armory_spot.light_energy = 0.0
				_armory_spot.shadow_enabled = false
			if _corridor_red_light != null:
				_corridor_red_light.visible = false
				_corridor_red_light.light_energy = 0.0
			if _corridor_spot_1 != null:
				_corridor_spot_1.visible = false
				_corridor_spot_1.light_energy = 0.0
			if _corridor_spot_2 != null:
				_corridor_spot_2.visible = false
				_corridor_spot_2.light_energy = 0.0
				_corridor_spot_2.shadow_enabled = false
			env.ambient_light_color = Color(0.12, 0.14, 0.18)
			env.ambient_light_energy = 0.18
			_neon_mat.albedo_color = Color(0.20, 0.24, 0.28)
			_neon_mat.emission = Color(0.10, 0.14, 0.18)
			_neon_mat.emission_energy_multiplier = 0.12
			if _door_lock_mat != null:
				_door_lock_mat.albedo_color = Color(1.0, 0.20, 0.14)
				_door_lock_mat.emission = Color(1.0, 0.20, 0.14)
		"emergency":
			# Dramatic high-contrast crimson lockdown during corridor chase!
			_main_light.light_color = Color(0.92, 0.56, 0.50)
			_main_light.light_energy = 0.42
			_fill_light.light_color = Color(1.0, 0.28, 0.20)
			_fill_light.light_energy = 0.52
			if _armory_spot != null:
				_armory_spot.visible = true
				_armory_spot.light_energy = 1.6
				_armory_spot.shadow_enabled = false
			if _corridor_red_light != null:
				_corridor_red_light.visible = true
				_corridor_red_light.light_energy = 1.8
			if _corridor_spot_1 != null:
				_corridor_spot_1.visible = true
				_corridor_spot_1.light_energy = 6.2
			if _corridor_spot_2 != null:
				_corridor_spot_2.visible = true
				_corridor_spot_2.light_energy = 6.8
				_corridor_spot_2.shadow_enabled = true
			env.ambient_light_color = Color(0.38, 0.22, 0.24)
			env.ambient_light_energy = 0.30
			_neon_mat.albedo_color = Color(1.0, 0.52, 0.42)
			_neon_mat.emission = Color(1.0, 0.24, 0.16)
			_neon_mat.emission_energy_multiplier = 1.75
			if _door_lock_mat != null:
				_door_lock_mat.albedo_color = Color(1.0, 0.22, 0.14)
				_door_lock_mat.emission = Color(1.0, 0.22, 0.14)
		_:
			# "combat": Moody AAA Sci-Fi Horror contrast (rich shadows + crisp specular highlights, ZERO blown-out white glare!)
			_main_light.light_color = Color(0.90, 0.95, 1.0)
			_main_light.light_energy = 1.08
			_fill_light.light_color = Color(0.76, 0.88, 1.0)
			_fill_light.light_energy = 0.48
			if _armory_spot != null:
				_armory_spot.visible = true
				_armory_spot.light_energy = 3.2
				_armory_spot.shadow_enabled = true
			if _corridor_red_light != null:
				_corridor_red_light.visible = true
				_corridor_red_light.light_energy = 1.5
			if _corridor_spot_1 != null:
				_corridor_spot_1.visible = true
				_corridor_spot_1.light_energy = 4.4
			if _corridor_spot_2 != null:
				_corridor_spot_2.visible = true
				_corridor_spot_2.light_energy = 5.0
				_corridor_spot_2.shadow_enabled = false
			env.ambient_light_color = Color(0.46, 0.54, 0.64)
			env.ambient_light_energy = 0.34
			_neon_mat.albedo_color = Color(0.88, 0.96, 1.0)
			_neon_mat.emission = Color(0.74, 0.94, 1.0)
			_neon_mat.emission_energy_multiplier = 2.05
			if _door_lock_mat != null:
				_door_lock_mat.albedo_color = Color(0.18, 0.90, 1.0)
				_door_lock_mat.emission = Color(0.18, 0.90, 1.0)


func play_door_spark_burst() -> void:
	SlekMonsterVFX.spawn_armor_sparks(self, Vector3(0.0, 2.25, -10.25), Vector3(0.0, -0.3, 1.0))
	SlekMonsterVFX.spawn_armor_sparks(self, Vector3(0.55, 1.45, -10.25), Vector3(-0.2, 0.1, 1.0))


func play_vent_spark_burst() -> void:
	SlekMonsterVFX.spawn_armor_sparks(self, Vector3(4.92, 1.35, -7.2), Vector3(-1.0, 0.1, 0.0))


func update_holo_board(title_th: String, body_th: String, skip_hint: String) -> void:
	if holo_board_title != null:
		holo_board_title.text = title_th
	if holo_board_body != null:
		holo_board_body.text = body_th
	if holo_board_skip != null:
		holo_board_skip.text = skip_hint
	_holo_refine_frames = 2
	_layout_holo_board(false)


static func _measure_label3d_sync(lbl: Label3D, use_aabb: bool = false) -> Vector2:
	if lbl == null or lbl.text.strip_edges().is_empty():
		return Vector2.ZERO
	if use_aabb:
		var a := lbl.get_aabb()
		if a.size.x > 0.002 and a.size.y > 0.002:
			return Vector2(a.size.x, a.size.y)
	var f: Font = lbl.font
	if f == null:
		var a2 := lbl.get_aabb()
		return Vector2(a2.size.x, a2.size.y)
	var max_px_w: float = lbl.width if lbl.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND
	var sz_px: Vector2 = f.get_multiline_string_size(lbl.text, lbl.horizontal_alignment, max_px_w, lbl.font_size, -1, flags)
	# Include slight outline + Thai upper-vowel/tone-mark breathing margin (1.12x height)
	return Vector2(sz_px.x * lbl.pixel_size * 1.03, sz_px.y * lbl.pixel_size * 1.14)


static func fit_label3d_to_box(lbl: Label3D, max_w: float, max_h: float, base_px: float = -1.0) -> void:
	if lbl == null:
		return
	if base_px > 0.0:
		lbl.pixel_size = base_px
	if lbl.text.strip_edges().is_empty():
		return
	var sz := _measure_label3d_sync(lbl, false)
	if sz.x <= 0.0001 and sz.y <= 0.0001:
		return
	var sx := (max_w / sz.x) if (max_w > 0.0 and sz.x > max_w) else 1.0
	var sy := (max_h / sz.y) if (max_h > 0.0 and sz.y > max_h) else 1.0
	var s := minf(sx, sy)
	if s < 0.999:
		lbl.pixel_size *= s


func _layout_holo_board(use_aabb: bool = false) -> void:
	## Synchronous Font-measured + AABB-refined vertical & horizontal auto-layout for the 3D Holo-Board:
	## 100% ZERO frame-0 lag, 0% text overlap between Title/Body/Footer, 0% frame overflow, BIG crisp VR sizing!
	if holo_board_title == null or holo_board_body == null or holo_board_skip == null or _holo_bg_mesh == null:
		return
	var board_w := _holo_board_w
	var inner_w := board_w - 0.24 # 12cm clean left & right margins inside cyan frame
	var base_title_px := 0.00148
	var base_body_px := 0.00126
	var base_skip_px := 0.00106
	var pad_top := 0.075
	var pad_bot := 0.075
	var gap_tb := 0.055
	var gap_bf := 0.055
	var min_h := 0.78
	var max_h := 1.32

	var scale_k := 1.0
	var ts := Vector2.ZERO
	var bs := Vector2.ZERO
	var ss := Vector2.ZERO
	var need_h := min_h

	for _pass in range(4):
		holo_board_title.pixel_size = base_title_px * scale_k
		holo_board_title.width = inner_w / holo_board_title.pixel_size
		holo_board_body.pixel_size = base_body_px * scale_k
		holo_board_body.width = inner_w / holo_board_body.pixel_size
		holo_board_skip.pixel_size = base_skip_px * scale_k
		holo_board_skip.width = inner_w / holo_board_skip.pixel_size

		ts = _measure_label3d_sync(holo_board_title, use_aabb and _pass == 0)
		bs = _measure_label3d_sync(holo_board_body, use_aabb and _pass == 0)
		ss = _measure_label3d_sync(holo_board_skip, use_aabb and _pass == 0)
		if ts.x > inner_w and ts.x > 0.001:
			holo_board_title.pixel_size *= (inner_w / ts.x)
			holo_board_title.width = inner_w / holo_board_title.pixel_size
			ts = _measure_label3d_sync(holo_board_title, false)
		if bs.x > inner_w and bs.x > 0.001:
			holo_board_body.pixel_size *= (inner_w / bs.x)
			holo_board_body.width = inner_w / holo_board_body.pixel_size
			bs = _measure_label3d_sync(holo_board_body, false)
		if ss.x > inner_w and ss.x > 0.001:
			holo_board_skip.pixel_size *= (inner_w / ss.x)
			holo_board_skip.width = inner_w / holo_board_skip.pixel_size
			ss = _measure_label3d_sync(holo_board_skip, false)

		need_h = pad_top + ts.y + gap_tb + bs.y + gap_bf + ss.y + pad_bot
		if need_h <= max_h:
			break
		var avail := max_h - (pad_top + pad_bot + gap_tb + gap_bf)
		var content_h := maxf(0.05, ts.y + bs.y + ss.y)
		scale_k *= clampf((avail / content_h) * 0.94, 0.55, 0.94)

	var board_h := clampf(need_h, min_h, max_h)
	_holo_board_h = board_h
	_holo_bg_mesh.size = Vector3(board_w, board_h, 0.03)
	if _holo_border_top != null:
		_holo_border_top.position = Vector3(0.0, board_h * 0.5, 0.0)
	if _holo_border_bot != null:
		_holo_border_bot.position = Vector3(0.0, -board_h * 0.5, 0.0)
	if _holo_border_left != null:
		(_holo_border_left.mesh as BoxMesh).size = Vector3(0.028, board_h + 0.028, 0.04)
		_holo_border_left.position = Vector3(-board_w * 0.5, 0.0, 0.0)
	if _holo_border_right != null:
		(_holo_border_right.mesh as BoxMesh).size = Vector3(0.028, board_h + 0.028, 0.04)
		_holo_border_right.position = Vector3(board_w * 0.5, 0.0, 0.0)

	# Stack Title -> Body -> Skip strictly top-to-bottom with exact AABB vertical-center compensation once available!
	var extra_y := maxf(0.0, (board_h - need_h) * 0.5)
	var cursor_top := board_h * 0.5 - pad_top - extra_y

	var ta_mid_y := 0.0
	var ba_mid_y := 0.0
	var sa_mid_y := 0.0
	if use_aabb:
		var ta := holo_board_title.get_aabb()
		var ba := holo_board_body.get_aabb()
		var sa := holo_board_skip.get_aabb()
		if ta.size.y > 0.002:
			ta_mid_y = ta.position.y + ta.size.y * 0.5
		if ba.size.y > 0.002:
			ba_mid_y = ba.position.y + ba.size.y * 0.5
		if sa.size.y > 0.002:
			sa_mid_y = sa.position.y + sa.size.y * 0.5

	holo_board_title.position = Vector3(0.0, (cursor_top - ts.y * 0.5) - ta_mid_y, 0.032)
	cursor_top -= ts.y + gap_tb

	holo_board_body.position = Vector3(0.0, (cursor_top - bs.y * 0.5) - ba_mid_y, 0.032)
	cursor_top -= bs.y + gap_bf

	holo_board_skip.position = Vector3(0.0, (cursor_top - ss.y * 0.5) - sa_mid_y, 0.032)


func audit_holo_board_and_signs(tag: String) -> int:
	var issues := 0
	if holo_board_title == null or holo_board_body == null or holo_board_skip == null or _holo_bg_mesh == null:
		return 0
	var bw := _holo_bg_mesh.size.x
	var bh := _holo_bg_mesh.size.y
	var half_w := bw * 0.5
	var half_h := bh * 0.5
	var ta := holo_board_title.get_aabb()
	var ba := holo_board_body.get_aabb()
	var sa := holo_board_skip.get_aabb()
	var t_bot := holo_board_title.position.y + ta.position.y
	var t_top := t_bot + ta.size.y
	var b_bot := holo_board_body.position.y + ba.position.y
	var b_top := b_bot + ba.size.y
	var s_bot := holo_board_skip.position.y + sa.position.y
	var s_top := s_bot + sa.size.y

	if t_bot <= b_top + 0.01:
		issues += 1
		print("[TEXT_WARN] %s HOLO_OVERLAP title_bot=%.3f <= body_top=%.3f" % [tag, t_bot, b_top])
	if b_bot <= s_top + 0.01:
		issues += 1
		print("[TEXT_WARN] %s HOLO_OVERLAP body_bot=%.3f <= skip_top=%.3f" % [tag, b_bot, s_top])
	if t_top > half_h - 0.015 or s_bot < -half_h + 0.015:
		issues += 1
		print("[TEXT_WARN] %s HOLO_V_OVERFLOW t_top=%.3f s_bot=%.3f half_h=%.3f" % [tag, t_top, s_bot, half_h])
	for pair in [["title", ta], ["body", ba], ["skip", sa]]:
		var a: AABB = pair[1]
		if a.size.x > bw - 0.08:
			issues += 1
			print("[TEXT_WARN] %s HOLO_W_OVERFLOW %s w=%.3f > board_w=%.3f" % [tag, pair[0], a.size.x, bw])
	if issues == 0:
		print("[TEXT_OK] %s holo=%.2fx%.2fm gaps=(%.3f,%.3f) margins=(%.3f,%.3f) max_w=%.2fm" % [
			tag, bw, bh, t_bot - b_top, b_bot - s_top, half_h - t_top, s_bot + half_h,
			maxf(ta.size.x, maxf(ba.size.x, sa.size.x))
		])
	return issues


func _process(delta: float) -> void:
	_time += delta
	if _holo_refine_frames > 0:
		_holo_refine_frames -= 1
		_layout_holo_board(true)
	_door_open_amount = lerpf(_door_open_amount, _door_target_open, minf(1.0, delta * _door_slam_speed))
	if front_door_left != null:
		front_door_left.position.x = -1.10 - _door_open_amount * 1.98
	if front_door_right != null:
		front_door_right.position.x = 1.10 + _door_open_amount * 1.98
	if _vent_fan_rotor != null:
		_vent_fan_rotor.rotation.x += delta * 1.45

	var pulse := 0.5 + 0.5 * sin(_time * 7.5)
	if _lighting_mode == "emergency" and _fill_light != null:
		_fill_light.light_energy = 0.65 + pulse * 0.45
	if alarm_beacon_mat != null:
		alarm_beacon_mat.emission_energy_multiplier = (0.7 + pulse * 2.8) if _alarm_mode else 0.25
	if front_beacon_mat != null:
		front_beacon_mat.emission_energy_multiplier = (0.9 + pulse * 3.0) if _front_warn else 0.30
		front_beacon_mat.albedo_color = Color(1.0, 0.22, 0.14) if _front_warn else Color(0.18, 0.82, 0.96)
		front_beacon_mat.emission = front_beacon_mat.albedo_color
	if vent_beacon_mat != null:
		vent_beacon_mat.emission_energy_multiplier = (1.0 + pulse * 3.0) if _vent_warn else 0.55
		vent_beacon_mat.albedo_color = Color(1.0, 0.52, 0.12) if _vent_warn else Color(0.95, 0.54, 0.18)
		vent_beacon_mat.emission = vent_beacon_mat.albedo_color


func _build_lighting() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.035, 0.045, 0.065)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.46, 0.54, 0.64)
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.04
	env.glow_enabled = true
	env.glow_intensity = 0.52
	env.glow_bloom = 0.16
	env.glow_hdr_threshold = 0.90
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.08, 0.12)
	env.fog_density = 0.0065
	env.fog_sky_affect = 0.0

	_world_env = WorldEnvironment.new()
	_world_env.environment = env
	add_child(_world_env)

	_main_light = DirectionalLight3D.new()
	_main_light.rotation_degrees = Vector3(-52.0, 26.0, 0.0)
	_main_light.light_color = Color(0.90, 0.95, 1.0)
	_main_light.light_energy = 1.08
	_main_light.shadow_enabled = true
	_main_light.shadow_bias = 0.03
	_main_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_main_light.directional_shadow_max_distance = 26.0
	add_child(_main_light)

	_fill_light = OmniLight3D.new()
	_fill_light.position = Vector3(0.0, 3.35, -3.2)
	_fill_light.light_color = Color(0.76, 0.88, 1.0)
	_fill_light.light_energy = 0.48
	_fill_light.omni_range = 12.0
	_fill_light.shadow_enabled = false
	add_child(_fill_light)

	# Focused cinematic overhead Armory SpotLight illuminating Dr. Ellie's cyan pad & Left Weapon Rack!
	_armory_spot = SpotLight3D.new()
	_armory_spot.position = Vector3(-0.35, 3.85, -0.35)
	_armory_spot.rotation_degrees = Vector3(-84.0, 15.0, 0.0)
	_armory_spot.light_color = Color(0.84, 0.96, 1.0)
	_armory_spot.light_energy = 3.2
	_armory_spot.spot_range = 7.5
	_armory_spot.spot_angle = 48.0
	_armory_spot.spot_attenuation = 1.4
	_armory_spot.shadow_enabled = true
	add_child(_armory_spot)

	# Multi-Bay Overhead Red-Amber Emergency Corridor SpotLights spanning the MASSIVE 34m B3 Access Tunnel!
	_corridor_spot_1 = SpotLight3D.new()
	_corridor_spot_1.position = Vector3(0.0, 4.65, -15.2)
	_corridor_spot_1.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_corridor_spot_1.light_color = Color(1.0, 0.34, 0.18)
	_corridor_spot_1.light_energy = 6.2
	_corridor_spot_1.spot_range = 12.5
	_corridor_spot_1.spot_angle = 62.0
	_corridor_spot_1.spot_attenuation = 1.1
	_corridor_spot_1.shadow_enabled = false
	add_child(_corridor_spot_1)

	_corridor_spot_2 = SpotLight3D.new()
	_corridor_spot_2.position = Vector3(0.0, 4.65, -23.8)
	_corridor_spot_2.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_corridor_spot_2.light_color = Color(1.0, 0.36, 0.18)
	_corridor_spot_2.light_energy = 6.8
	_corridor_spot_2.spot_range = 13.5
	_corridor_spot_2.spot_angle = 64.0
	_corridor_spot_2.spot_attenuation = 1.05
	_corridor_spot_2.shadow_enabled = true
	add_child(_corridor_spot_2)

	for deep_z in [-32.5, -40.5]:
		var deep_sp := SpotLight3D.new()
		deep_sp.position = Vector3(0.0, 4.65, deep_z)
		deep_sp.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		deep_sp.light_color = Color(1.0, 0.36, 0.16)
		deep_sp.light_energy = 6.2
		deep_sp.spot_range = 14.0
		deep_sp.spot_angle = 64.0
		deep_sp.spot_attenuation = 1.05
		deep_sp.shadow_enabled = false
		add_child(deep_sp)

	# Mid-tunnel warm red-orange bounce so flanking Runners & Ellie pop sharply against steel floor grating!
	var mid_corr_fill := OmniLight3D.new()
	mid_corr_fill.position = Vector3(0.0, 2.75, -26.8)
	mid_corr_fill.light_color = Color(1.0, 0.38, 0.22)
	mid_corr_fill.light_energy = 1.75
	mid_corr_fill.omni_range = 16.0
	mid_corr_fill.shadow_enabled = false
	add_child(mid_corr_fill)

	# Soft crimson bounce inside doorway threshold
	_corridor_red_light = OmniLight3D.new()
	_corridor_red_light.position = Vector3(0.0, 3.35, -16.2)
	_corridor_red_light.light_color = Color(1.0, 0.22, 0.14)
	_corridor_red_light.light_energy = 1.6
	_corridor_red_light.omni_range = 14.0
	_corridor_red_light.shadow_enabled = false
	add_child(_corridor_red_light)


func _create_hex_wall_texture() -> ImageTexture:
	# Rich brushed industrial titanium-ceramic hex panel texture (balanced mid-light luminance -> ZERO glare washout!)
	var w := 256
	var h := 256
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var base_c := Color(0.65, 0.69, 0.74)
	var seam_c := Color(0.34, 0.38, 0.44)
	var hi_c := Color(0.75, 0.79, 0.84)
	var s := 32.0
	var row_h := s * 0.8660254
	for y in h:
		for x in w:
			var fy := float(y) / row_h
			var row := int(floorf(fy))
			var fx := (float(x) - (0.5 * s if (row % 2) != 0 else 0.0)) / s
			var lx: float = (fx - floorf(fx)) - 0.5
			var ly: float = (fy - floorf(fy)) - 0.5
			var ax := absf(lx)
			var ay := absf(ly) * 0.8660254
			var hex_d := maxf(ax, ax * 0.5 + ay * 0.8660254)
			var grain := (sin(float(x) * 0.35 + float(row) * 1.7) * 0.014) + (sin(float(y) * 0.9) * 0.008)
			var col := base_c
			if hex_d > 0.452:
				col = seam_c
			elif hex_d > 0.422:
				col = hi_c
			else:
				col = Color(base_c.r + grain, base_c.g + grain, base_c.b + grain)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _create_hex_normal_texture() -> ImageTexture:
	# Matching procedural tangent-space normal map so directional & emergency lights catch chamfered hex panel edges!
	var w := 128
	var h := 128
	var hmap := PackedFloat32Array()
	hmap.resize(w * h)
	var s := 16.0
	var row_h := s * 0.8660254
	for y in h:
		for x in w:
			var fy := float(y) / row_h
			var row := int(floorf(fy))
			var fx := (float(x) - (0.5 * s if (row % 2) != 0 else 0.0)) / s
			var lx: float = (fx - floorf(fx)) - 0.5
			var ly: float = (fy - floorf(fy)) - 0.5
			var ax := absf(lx)
			var ay := absf(ly) * 0.8660254
			var hex_d := maxf(ax, ax * 0.5 + ay * 0.8660254)
			var hv := 1.0 if hex_d < 0.425 else (0.15 if hex_d > 0.455 else lerpf(1.0, 0.15, (hex_d - 0.425) / 0.030))
			hmap[y * w + x] = hv
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var hl := hmap[y * w + ((x - 1 + w) % w)]
			var hr := hmap[y * w + ((x + 1) % w)]
			var hu := hmap[((y - 1 + h) % h) * w + x]
			var hd := hmap[((y + 1) % h) * w + x]
			var n := Vector3((hl - hr) * 1.4, (hu - hd) * 1.4, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return ImageTexture.create_from_image(img)


func _create_tile_floor_texture() -> ImageTexture:
	# Sleek architectural cool slate-ceramic lab floor with metallic corner bolts & subtle panel tonal variation!
	var sz := 256
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var base_c := Color(0.50, 0.54, 0.59)
	var alt_c := Color(0.46, 0.50, 0.55)
	var line_c := Color(0.24, 0.28, 0.34)
	var rivet_c := Color(0.32, 0.37, 0.43)
	for y in sz:
		for x in sz:
			var tx := x / 64
			var ty := y / 64
			var gx := x % 64
			var gy := y % 64
			var col := base_c if ((tx + ty) % 2 == 0) else alt_c
			var n := sin(float(x) * 0.47 + float(y) * 0.31) * 0.012
			col = Color(col.r + n, col.g + n, col.b + n)
			if gx < 2 or gy < 2:
				col = line_c
			elif (gx >= 5 and gx <= 7 or gx >= 57 and gx <= 59) and (gy >= 5 and gy <= 7 or gy >= 57 and gy <= 59):
				col = rivet_c
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _create_tile_roughness_texture() -> ImageTexture:
	# PBR roughness contrast: sleek satin ceramic tiles (0.30) vs matte dark grout lines (0.86)!
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var gx := x % 32
			var gy := y % 32
			var scuff := 0.06 * (0.5 + 0.5 * sin(float(x) * 0.33) * cos(float(y) * 0.29))
			var r := 0.86 if (gx < 2 or gy < 2) else (0.30 + scuff)
			img.set_pixel(x, y, Color(r, r, r, 1.0))
	return ImageTexture.create_from_image(img)


func _create_corridor_grate_texture() -> ImageTexture:
	# Industrial Mars steel diamond-plate / perforated floor grate for B3-LAB corridor (eliminates glossy blob glare!)
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var gx := x % 16
			var gy := y % 16
			var diag := absf(float(gx - gy)) < 2.2 or absf(float(gx + gy - 15)) < 2.2
			var slot := (gx >= 5 and gx <= 10 and gy >= 5 and gy <= 10)
			var col := Color(0.14, 0.16, 0.20)
			if slot:
				col = Color(0.05, 0.06, 0.08)
			elif diag:
				col = Color(0.24, 0.27, 0.32)
			elif x % 64 < 3 or y % 64 < 3:
				col = Color(0.08, 0.09, 0.12)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _build_hex_vault_room() -> void:
	var font := load("res://resources/thai_font.tres") as Font
	var hex_tex := _create_hex_wall_texture()
	var hex_norm := _create_hex_normal_texture()
	var tile_tex := _create_tile_floor_texture()
	var tile_rough := _create_tile_roughness_texture()
	var grate_tex := _create_corridor_grate_texture()

	var hex_wall_mat := StandardMaterial3D.new()
	hex_wall_mat.albedo_texture = hex_tex
	hex_wall_mat.normal_enabled = true
	hex_wall_mat.normal_texture = hex_norm
	hex_wall_mat.normal_scale = 0.65
	hex_wall_mat.uv1_triplanar = true
	hex_wall_mat.uv1_scale = Vector3(0.55, 0.55, 0.55)
	hex_wall_mat.roughness = 0.56
	hex_wall_mat.metallic = 0.16

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = tile_tex
	floor_mat.roughness_texture = tile_rough
	floor_mat.uv1_triplanar = true
	floor_mat.uv1_scale = Vector3(0.48, 0.48, 0.48)
	floor_mat.roughness = 1.0
	floor_mat.metallic = 0.22

	var vault_rib_mat := _mat(Color(0.58, 0.63, 0.69), 0.46, 0.28)
	var dark_steel_mat := _mat(Color(0.16, 0.19, 0.24), 0.42, 0.58)
	var pipe_mat := _mat(Color(0.24, 0.28, 0.34), 0.36, 0.68)
	var door_white_mat := _mat(Color(0.58, 0.63, 0.69), 0.42, 0.40)
	var door_frame_mat := _mat(Color(0.24, 0.28, 0.34), 0.40, 0.58)
	var hazard_mat := _mat(Color(0.92, 0.42, 0.12), 0.48, 0.22)
	_neon_mat = _emissive_mat(Color(0.90, 0.98, 1.0), 2.15)
	_door_lock_mat = _emissive_mat(Color(0.18, 0.90, 1.0), 1.8)

	# Spacious Solid Tiled Floor (x: -5.2..5.2, z: -11.0..3.0)
	_add_solid_box(Vector3(0.0, -0.05, -4.0), Vector3(10.6, 0.1, 14.2), floor_mat)
	# High Industrial Ceiling Spine (SOLID collider, y = 4.22m so Brute S-03 Boss clears doorway effortlessly!)
	_add_solid_box(Vector3(0.0, 4.22, -4.0), Vector3(10.6, 0.12, 14.2), dark_steel_mat)

	# Rear, Left & Right Hex-Panel Walls (Right wall leaves a REAL hollow 3D tunnel aperture at z=-7.2, y=0.62..2.14 for the torn Air Vent!)
	_add_solid_box(Vector3(0.0, 2.10, 3.0), Vector3(10.6, 4.25, 0.18), hex_wall_mat)
	_add_solid_box(Vector3(-5.2, 2.10, -4.0), Vector3(0.18, 4.25, 14.2), hex_wall_mat)
	_add_solid_box(Vector3( 5.2, 2.10, -1.65), Vector3(0.18, 4.25, 9.40), hex_wall_mat) # Right wall z: -6.35 .. +3.05
	_add_solid_box(Vector3( 5.2, 2.10, -9.55), Vector3(0.18, 4.25, 3.00), hex_wall_mat) # Right wall z: -11.05 .. -8.05
	_add_solid_box(Vector3( 5.2, 0.31, -7.20), Vector3(0.18, 0.62, 1.72), hex_wall_mat) # Below vent
	_add_solid_box(Vector3( 5.2, 3.19, -7.20), Vector3(0.18, 2.10, 1.72), hex_wall_mat) # Above vent

	# Option D Signature: 45-degree Chamfered Upper Vault Coves + Lower Chamfered Dado Skirting!
	for side_s in [-1.0, 1.0]:
		var upper_bevel := _make_box_mi(Vector3(1.55, 0.16, 14.0), vault_rib_mat)
		upper_bevel.position = Vector3(side_s * 4.55, 3.68, -4.0)
		upper_bevel.rotation_degrees = Vector3(0.0, 0.0, side_s * -42.0)
		upper_bevel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(upper_bevel)

		var lower_skirting := _make_box_mi(Vector3(0.38, 0.42, 13.8), vault_rib_mat)
		lower_skirting.position = Vector3(side_s * 4.98, 0.18, -4.0)
		lower_skirting.rotation_degrees = Vector3(0.0, 0.0, side_s * 35.0)
		lower_skirting.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lower_skirting)

		# Dual overhead dark-titanium conduit pipes running down the ceiling cove
		for pipe_off in [0.0, 0.24]:
			var pipe := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.055
			pm.bottom_radius = 0.055
			pm.height = 13.6
			pm.radial_segments = 8
			pipe.mesh = pm
			pipe.position = Vector3(side_s * (1.25 + pipe_off), 4.06, -4.0)
			pipe.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			pipe.material_override = pipe_mat
			pipe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(pipe)

		# Continuous Recessed White-Cyan Ceiling Light Strips along the chamfered upper ceiling!
		var strip := _make_box_mi(Vector3(0.28, 0.06, 12.2), _neon_mat)
		strip.position = Vector3(side_s * 2.95, 3.92, -4.2)
		strip.rotation_degrees = Vector3(0.0, 0.0, side_s * -18.0)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(strip)

	# 4 Bold Modular Octagonal Structural Vault Ribs framing the Armory Bay (spaced cleanly around Right Air Vent at z=-7.2!)
	for z_rib in [-9.8, -5.4, -2.2, 0.9]:
		_add_solid_box(Vector3(-4.96, 1.70, z_rib), Vector3(0.34, 3.40, 0.34), vault_rib_mat)
		_add_solid_box(Vector3( 4.96, 1.70, z_rib), Vector3(0.34, 3.40, 0.34), vault_rib_mat)
		# Dark inner accent edge on each pillar
		_add_box(Vector3(-4.78, 1.70, z_rib), Vector3(0.05, 3.35, 0.22), dark_steel_mat, false)
		_add_box(Vector3( 4.78, 1.70, z_rib), Vector3(0.05, 3.35, 0.22), dark_steel_mat, false)
		# Overhead arch cross-beam & chamfered corner struts
		_add_box(Vector3(0.0, 4.02, z_rib), Vector3(7.4, 0.24, 0.34), vault_rib_mat, false)
		for side_s in [-1.0, 1.0]:
			var strut := _make_box_mi(Vector3(1.85, 0.26, 0.36), vault_rib_mat)
			strut.position = Vector3(side_s * 4.25, 3.55, z_rib)
			strut.rotation_degrees = Vector3(0.0, 0.0, side_s * -42.0)
			strut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(strut)

	# Front wall with massive 4.4m wide x 3.45m tall Octagonal B3-LAB Blast Door aperture at z = -10.5 (fits Brute S-03!)
	_add_solid_box(Vector3(-3.75, 2.10, -10.5), Vector3(2.9, 4.25, 0.26), hex_wall_mat)
	_add_solid_box(Vector3( 3.75, 2.10, -10.5), Vector3(2.9, 4.25, 0.26), hex_wall_mat)
	_add_solid_box(Vector3( 0.00, 3.86, -10.5), Vector3(4.6, 0.78, 0.26), hex_wall_mat)

	# Sculpted Octagonal Heavy Door Frame Surround + Permanent Overhead Sector Badge + Cyan Lock Strips
	_add_box(Vector3(-2.34, 1.72, -10.30), Vector3(0.28, 3.52, 0.28), door_frame_mat, false)
	_add_box(Vector3( 2.34, 1.72, -10.30), Vector3(0.28, 3.52, 0.28), door_frame_mat, false)
	_add_box(Vector3( 0.00, 3.56, -10.30), Vector3(4.96, 0.28, 0.28), door_frame_mat, false)
	# Deep interior door jamb surround concealing the recessed mechanical pocket
	_add_box(Vector3(-2.22, 1.72, -10.56), Vector3(0.08, 3.48, 0.36), dark_steel_mat, false)
	_add_box(Vector3( 2.22, 1.72, -10.56), Vector3(0.08, 3.48, 0.36), dark_steel_mat, false)
	# Crisp permanent overhead sector header sign centered cleanly on the top steel lintel beam (MSDF Bold!)
	var frame_hdr_bg := _make_box_mi(Vector3(3.15, 0.30, 0.045), dark_steel_mat)
	frame_hdr_bg.position = Vector3(0.0, 3.55, -10.15)
	frame_hdr_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(frame_hdr_bg)
	var frame_hdr_lbl := _make_label3d(font, "SECTOR B3-LAB  |  BIO-CONTAINMENT", 40, Color(0.88, 0.99, 1.0))
	frame_hdr_lbl.pixel_size = 0.00145
	frame_hdr_lbl.outline_size = 10
	frame_hdr_lbl.position = Vector3(0.0, 3.545, -10.105)
	fit_label3d_to_box(frame_hdr_lbl, 2.86, 0.23)
	add_child(frame_hdr_lbl)
	# Octagonal top-left & top-right corner gussets on the door frame
	for side_s in [-1.0, 1.0]:
		var gusset := _make_box_mi(Vector3(0.75, 0.24, 0.26), door_frame_mat)
		gusset.position = Vector3(side_s * 2.02, 3.24, -10.28)
		gusset.rotation_degrees = Vector3(0.0, 0.0, side_s * -45.0)
		gusset.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(gusset)
		_add_box(Vector3(side_s * 2.34, 1.75, -10.15), Vector3(0.05, 0.72, 0.04), _door_lock_mat, false)

	# MASSIVE 34-METER BLOCKBUSTER SUBTERRANEAN ACCESS CORRIDOR (x: -3.35..3.35, z: -10.55..-44.55, height 5.05m — ALL SOLID Layer 1!)
	var corr_floor_mat := _mat(Color(0.14, 0.15, 0.18), 0.78, 0.24)
	var corr_grate_mat := StandardMaterial3D.new()
	corr_grate_mat.albedo_texture = grate_tex
	corr_grate_mat.uv1_triplanar = true
	corr_grate_mat.uv1_scale = Vector3(1.1, 1.1, 1.1)
	corr_grate_mat.roughness = 0.72
	corr_grate_mat.metallic = 0.55
	var corr_wall_mat := StandardMaterial3D.new()
	corr_wall_mat.albedo_texture = hex_tex
	corr_wall_mat.normal_enabled = true
	corr_wall_mat.normal_texture = hex_norm
	corr_wall_mat.normal_scale = 0.55
	corr_wall_mat.albedo_color = Color(0.32, 0.33, 0.38)
	corr_wall_mat.uv1_triplanar = true
	corr_wall_mat.uv1_scale = Vector3(0.55, 0.55, 0.55)
	corr_wall_mat.roughness = 0.66
	corr_wall_mat.metallic = 0.32
	_add_solid_box(Vector3(0.0, -0.05, -27.55), Vector3(7.10, 0.10, 34.20), corr_floor_mat)
	_add_box(Vector3(0.0, 0.008, -27.55), Vector3(2.90, 0.014, 33.40), corr_grate_mat, false)
	# Recessed center floor expansion seams guiding eye 34 meters deep into Mars tunnel perspective!
	for gi in range(13):
		var gz: float = -12.0 - float(gi) * 2.55
		_add_box(Vector3(0.0, 0.016, gz), Vector3(2.75, 0.004, 0.07), _mat(Color(0.28, 0.30, 0.35), 0.65, 0.40), false)
	# Solid Ceiling (y = 5.12m), Far Back Wall (inner face z = -44.43), and Side Walls (start cleanly behind door pocket z = -10.88)
	_add_solid_box(Vector3(0.0, 5.12, -27.55), Vector3(7.10, 0.14, 34.20), dark_steel_mat)
	_add_solid_box(Vector3(0.0, 2.55, -44.55), Vector3(7.10, 5.20, 0.24), _mat(Color(0.04, 0.03, 0.04), 0.92, 0.10))
	_add_solid_box(Vector3(-3.45, 2.55, -27.72), Vector3(0.20, 5.20, 33.70), corr_wall_mat)
	_add_solid_box(Vector3( 3.45, 2.55, -27.72), Vector3(0.20, 5.20, 33.70), corr_wall_mat)
	# TORN-OPEN Heavy Steel Containment Bulkhead at the far 34m end (z = -44.2) — shows where the horde smashed out!
	_add_solid_box(Vector3(-2.35, 2.10, -44.22), Vector3(1.90, 4.20, 0.24), dark_steel_mat)
	_add_solid_box(Vector3( 2.35, 2.10, -44.22), Vector3(1.90, 4.20, 0.24), dark_steel_mat)
	_add_solid_box(Vector3( 0.00, 4.42, -44.22), Vector3(6.80, 0.85, 0.26), dark_steel_mat)
	var bent_l := _make_box_mi(Vector3(1.35, 3.85, 0.16), door_frame_mat)
	bent_l.position = Vector3(-1.48, 1.92, -43.82)
	bent_l.rotation_degrees = Vector3(4.0, 28.0, -5.0)
	add_child(bent_l)
	var bent_r := _make_box_mi(Vector3(1.35, 3.85, 0.16), door_frame_mat)
	bent_r.position = Vector3( 1.52, 1.92, -43.72)
	bent_r.rotation_degrees = Vector3(-3.0, -34.0, 6.0)
	add_child(bent_r)
	# Fiery amber-crimson breach reactor glow + dark structural grill bars deep at the 34m horizon!
	_add_box(Vector3(0.0, 2.02, -44.36), Vector3(3.10, 3.95, 0.05), _emissive_mat(Color(0.98, 0.22, 0.06), 1.35), false)
	for by in [0.65, 1.45, 2.25, 3.05]:
		_add_box(Vector3(0.0, by, -44.28), Vector3(3.10, 0.10, 0.06), dark_steel_mat, false)
	for bx in [-0.85, 0.0, 0.85]:
		_add_box(Vector3(bx, 2.02, -44.28), Vector3(0.10, 3.95, 0.06), dark_steel_mat, false)
	_add_box(Vector3(0.0, 3.98, -44.02), Vector3(3.10, 0.10, 0.06), _emissive_mat(Color(1.0, 0.36, 0.10), 2.8), false)
	var breach_glow := OmniLight3D.new()
	breach_glow.position = Vector3(0.0, 2.55, -42.8)
	breach_glow.light_color = Color(1.0, 0.38, 0.12)
	breach_glow.light_energy = 3.8
	breach_glow.omni_range = 12.5
	breach_glow.shadow_enabled = false
	add_child(breach_glow)

	# 10 Towering Industrial Portal Frames marching 34m into red Martian subterranean fog!
	var corr_red_mat := _emissive_mat(Color(1.0, 0.20, 0.12), 2.4)
	for ri in range(10):
		var cz: float = -12.4 - float(ri) * 3.20
		_add_solid_box(Vector3(-3.18, 2.48, cz), Vector3(0.28, 4.96, 0.28), dark_steel_mat)
		_add_solid_box(Vector3( 3.18, 2.48, cz), Vector3(0.28, 4.96, 0.28), dark_steel_mat)
		_add_solid_box(Vector3(0.0, 4.90, cz), Vector3(6.65, 0.26, 0.28), dark_steel_mat)
		# Chamfered upper industrial portal gussets for blockbuster tunnel silhouette
		for side_s in [-1.0, 1.0]:
			var c_strut := _make_box_mi(Vector3(1.15, 0.22, 0.26), dark_steel_mat)
			c_strut.position = Vector3(side_s * 2.72, 4.46, cz)
			c_strut.rotation_degrees = Vector3(0.0, 0.0, side_s * -42.0)
			c_strut.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(c_strut)
		# Glowing red vertical warning beacons on corridor ribs
		_add_box(Vector3(-3.02, 2.15, cz), Vector3(0.04, 1.55, 0.08), corr_red_mat, false)
		_add_box(Vector3( 3.02, 2.15, cz), Vector3(0.04, 1.55, 0.08), corr_red_mat, false)

	# Illuminated Overhead Sector Distance Signs hanging cleanly below portal beams along the 34m corridor (MSDF Bold!)
	var sign_trim_mat := _emissive_mat(Color(1.0, 0.44, 0.16), 2.1)
	for s_cfg in [
		[-18.8, "SECTOR B3-01  |  ARMORY  10M"],
		[-28.4, "SECTOR B3-02  |  TUNNEL  20M"],
		[-38.0, "SECTOR B3-03  |  BIO-LAB  30M"],
	]:
		var sz_pos: float = s_cfg[0]
		_add_box(Vector3(-1.18, 4.60, sz_pos), Vector3(0.05, 0.72, 0.05), pipe_mat, false)
		_add_box(Vector3( 1.18, 4.60, sz_pos), Vector3(0.05, 0.72, 0.05), pipe_mat, false)
		_add_box(Vector3(0.0, 4.08, sz_pos), Vector3(3.35, 0.40, 0.06), dark_steel_mat, false)
		_add_box(Vector3(0.0, 3.88, sz_pos + 0.02), Vector3(3.35, 0.032, 0.04), sign_trim_mat, false)
		var slbl := _make_label3d(font, s_cfg[1], 44, Color(1.0, 0.88, 0.66))
		slbl.pixel_size = 0.00175
		slbl.outline_size = 10
		slbl.position = Vector3(0.0, 4.09, sz_pos + 0.048)
		fit_label3d_to_box(slbl, 3.05, 0.31)
		add_child(slbl)

	# Overhead heavy corridor conduit pipes + warning hazard dado rail spanning full 34m!
	for side_s in [-1.0, 1.0]:
		_add_box(Vector3(side_s * 3.24, 0.48, -27.65), Vector3(0.10, 0.15, 33.4), hazard_mat, false)
		_add_box(Vector3(side_s * 3.22, 3.45, -27.65), Vector3(0.16, 0.16, 33.4), pipe_mat, false)
		_add_box(Vector3(side_s * 1.35, 4.98, -27.65), Vector3(0.12, 0.12, 33.4), pipe_mat, false)
	for li in range(8):
		var lz: float = -13.6 - float(li) * 3.85
		_add_box(Vector3(0.0, 4.98, lz), Vector3(0.32, 0.06, 2.0), corr_red_mat, false)

	# Wall-mounted Blast Door Lockdown Override Panel (left of B3-LAB frame — slammed by Dr. Ellie in Cutscene!)
	_add_box(Vector3(-2.68, 1.32, -10.32), Vector3(0.32, 0.46, 0.09), dark_steel_mat, false)
	_add_box(Vector3(-2.68, 1.38, -10.27), Vector3(0.22, 0.16, 0.03), _door_lock_mat, false)
	_add_box(Vector3(-2.68, 1.18, -10.27), Vector3(0.14, 0.12, 0.04), hazard_mat, false)

	# Sliding Armored Blast Doors RECESSED cleanly at z = -10.74 (STRICTLY BEHIND front hex wall z=-10.63..10.37!)
	# => When doors slide open into wall pockets, 100% of door leaves AND "B3-LAB" lettering vanish cleanly behind wall (ZERO bleed-through!)
	front_door_left = StaticBody3D.new()
	front_door_left.name = "BlastDoorLeft"
	front_door_left.collision_layer = 1
	front_door_left.collision_mask = 0
	front_door_left.position = Vector3(-1.10, 1.72, -10.74)
	add_child(front_door_left)
	front_door_left.add_child(_make_box_mi(Vector3(2.18, 3.44, 0.16), door_white_mat))
	var dl_cs := CollisionShape3D.new()
	var dl_bs := BoxShape3D.new()
	dl_bs.size = Vector3(2.22, 3.44, 0.20)
	dl_cs.shape = dl_bs
	front_door_left.add_child(dl_cs)
	var dl_trim := _make_box_mi(Vector3(2.08, 0.14, 0.175), dark_steel_mat)
	dl_trim.position = Vector3(0.0, -0.82, 0.0)
	front_door_left.add_child(dl_trim)
	var dl_seam := _make_box_mi(Vector3(0.08, 3.42, 0.178), dark_steel_mat)
	dl_seam.position = Vector3(1.06, 0.0, 0.0)
	front_door_left.add_child(dl_seam)
	var dl_lbl := _make_label3d(font, "B3-LAB", 84, Color(0.10, 0.14, 0.20))
	dl_lbl.pixel_size = 0.0021
	dl_lbl.outline_size = 4
	dl_lbl.outline_modulate = Color(0.86, 0.90, 0.94)
	dl_lbl.position = Vector3(0.38, 0.42, 0.088)
	front_door_left.add_child(dl_lbl)

	front_door_right = StaticBody3D.new()
	front_door_right.name = "BlastDoorRight"
	front_door_right.collision_layer = 1
	front_door_right.collision_mask = 0
	front_door_right.position = Vector3(1.10, 1.72, -10.74)
	add_child(front_door_right)
	front_door_right.add_child(_make_box_mi(Vector3(2.18, 3.44, 0.16), door_white_mat))
	var dr_cs := CollisionShape3D.new()
	var dr_bs := BoxShape3D.new()
	dr_bs.size = Vector3(2.22, 3.44, 0.20)
	dr_cs.shape = dr_bs
	front_door_right.add_child(dr_cs)
	var dr_trim := _make_box_mi(Vector3(2.08, 0.14, 0.175), dark_steel_mat)
	dr_trim.position = Vector3(0.0, -0.82, 0.0)
	front_door_right.add_child(dr_trim)
	var dr_seam := _make_box_mi(Vector3(0.08, 3.42, 0.178), dark_steel_mat)
	dr_seam.position = Vector3(-1.06, 0.0, 0.0)
	front_door_right.add_child(dr_seam)
	var dr_stripe := _make_box_mi(Vector3(1.96, 0.10, 0.175), hazard_mat)
	dr_stripe.position = Vector3(0.0, -1.02, 0.0)
	front_door_right.add_child(dr_stripe)
	var dr_badge := _make_box_mi(Vector3(0.92, 0.22, 0.015), _mat(Color(0.24, 0.05, 0.05), 0.50, 0.35))
	dr_badge.position = Vector3(-0.36, 0.42, 0.084)
	front_door_right.add_child(dr_badge)
	var dr_lbl := _make_label3d(font, "LOCKDOWN", 44, Color(1.0, 0.42, 0.26))
	dr_lbl.pixel_size = 0.0016
	dr_lbl.outline_size = 8
	dr_lbl.outline_modulate = Color(0.10, 0.02, 0.02)
	dr_lbl.position = Vector3(-0.36, 0.42, 0.098)
	fit_label3d_to_box(dr_lbl, 0.82, 0.17)
	front_door_right.add_child(dr_lbl)

	# Front Door Directional Warning Beacon cleanly above sector header sign
	front_beacon_mat = _emissive_mat(Color(0.18, 0.82, 0.96), 0.40)
	_add_box(Vector3(0.0, 3.84, -10.26), Vector3(2.4, 0.08, 0.08), front_beacon_mat, false)

	# Right Wall Option D Signature: Torn Hexagonal-Louver Air Vent Breach (z = -7.2m) + 4 Amber Corner Warning Diodes!
	var vent_root := Node3D.new()
	vent_root.name = "RightHexAirVent"
	vent_root.position = Vector3(5.05, 1.38, -7.2)
	add_child(vent_root)

	# REAL Hollow 2.65m Deep Dark Air Vent Tunnel Shaft with SOLID Layer 1 Colliders (inner back face x = 7.63, floor top y = 0.67!)
	var shaft_mat := _mat(Color(0.06, 0.07, 0.09), 0.90, 0.25)
	_add_solid_box_to(vent_root, Vector3(2.65, 0.0, 0.0), Vector3(0.14, 1.72, 1.88), _mat(Color(0.03, 0.035, 0.045), 0.95, 0.1))
	for shaft_wall in [
		[Vector3(1.36,  0.79,  0.00), Vector3(2.72, 0.10, 1.84)], # Ceiling (inner y = 2.12)
		[Vector3(1.36, -0.76,  0.00), Vector3(2.72, 0.10, 1.84)], # Floor (top surface y = 0.67)
		[Vector3(1.36,  0.01, -0.86), Vector3(2.72, 1.64, 0.10)], # North wall (inner z = -8.01)
		[Vector3(1.36,  0.01,  0.86), Vector3(2.72, 1.64, 0.10)], # South wall (inner z = -6.39)
	]:
		_add_solid_box_to(vent_root, shaft_wall[0], shaft_wall[1], shaft_mat)
	# Interior industrial duct structural ribs + silhouetted broken exhaust fan deep inside the 2.65m tunnel!
	for rx_local in [0.65, 1.38, 2.08]:
		var rib_t := _make_box_mi(Vector3(0.08, 0.06, 1.62), dark_steel_mat)
		rib_t.position = Vector3(rx_local, 0.71, 0.0)
		vent_root.add_child(rib_t)
		var rib_l := _make_box_mi(Vector3(0.08, 1.46, 0.06), dark_steel_mat)
		rib_l.position = Vector3(rx_local, 0.0, -0.78)
		vent_root.add_child(rib_l)
		var rib_r := _make_box_mi(Vector3(0.08, 1.46, 0.06), dark_steel_mat)
		rib_r.position = Vector3(rx_local, 0.0, 0.78)
		vent_root.add_child(rib_r)
	# Backlit industrial 6-blade radial exhaust fan + circular shroud ring at far end of shaft (x_local = 2.46)
	var fan_glow := _make_box_mi(Vector3(0.04, 1.38, 1.44), _emissive_mat(Color(1.0, 0.24, 0.07), 1.25))
	fan_glow.position = Vector3(2.55, 0.0, 0.0)
	vent_root.add_child(fan_glow)
	var fan_shroud := MeshInstance3D.new()
	var fsm := TorusMesh.new()
	fsm.inner_radius = 0.56
	fsm.outer_radius = 0.76
	fsm.rings = 24
	fsm.ring_segments = 8
	fan_shroud.mesh = fsm
	fan_shroud.position = Vector3(2.44, 0.0, 0.0)
	fan_shroud.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	fan_shroud.material_override = dark_steel_mat
	vent_root.add_child(fan_shroud)
	_vent_fan_rotor = Node3D.new()
	_vent_fan_rotor.name = "VentExhaustFanRotor"
	_vent_fan_rotor.position = Vector3(2.44, 0.0, 0.0)
	vent_root.add_child(_vent_fan_rotor)
	var fan_hub := MeshInstance3D.new()
	var fhm := CylinderMesh.new()
	fhm.top_radius = 0.17
	fhm.bottom_radius = 0.17
	fhm.height = 0.12
	fan_hub.mesh = fhm
	fan_hub.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	fan_hub.material_override = dark_steel_mat
	_vent_fan_rotor.add_child(fan_hub)
	for fi in range(6):
		var blade_piv := Node3D.new()
		blade_piv.rotation_degrees = Vector3(float(fi) * 60.0 + 18.0, 0.0, 0.0)
		_vent_fan_rotor.add_child(blade_piv)
		var blade := _make_box_mi(Vector3(0.04, 0.48, 0.14), dark_steel_mat)
		blade.position = Vector3(0.0, 0.34, 0.0)
		blade.rotation_degrees = Vector3(0.0, 22.0, 0.0)
		blade_piv.add_child(blade)

	# Heavy octagonal surround frame (SOLID edges around breach mouth)
	for f_cfg in [
		[Vector3(-0.08, 0.78, 0.0), Vector3(0.14, 0.14, 1.82)],
		[Vector3(-0.08, -0.76, 0.0), Vector3(0.14, 0.14, 1.82)],
		[Vector3(-0.08, 0.01, -0.86), Vector3(0.14, 1.66, 0.14)],
		[Vector3(-0.08, 0.01,  0.86), Vector3(0.14, 1.66, 0.14)],
	]:
		_add_solid_box_to(vent_root, f_cfg[0], f_cfg[1], door_frame_mat)

	# Physically anchored sheared/peeled louvers STRICTLY INSIDE the octagonal frame (ZERO bars poking outside frame!)
	var top_bar := _make_box_mi(Vector3(0.06, 0.06, 1.56), dark_steel_mat)
	top_bar.position = Vector3(-0.10, 0.60, 0.0)
	vent_root.add_child(top_bar)
	var bot_bar := _make_box_mi(Vector3(0.06, 0.06, 1.56), dark_steel_mat)
	bot_bar.position = Vector3(-0.10, -0.58, 0.0)
	vent_root.add_child(bot_bar)
	# Snapped stub bars torn outward from the frame edges leaving a wide jagged claw breach in the center!
	for stub_cfg in [
		[Vector3(-0.13,  0.34, -0.58), Vector3(0.05, 0.055, 0.42), Vector3(14.0,  22.0, 0.0)],
		[Vector3(-0.13,  0.32,  0.60), Vector3(0.05, 0.055, 0.36), Vector3(-18.0, -24.0, 0.0)],
		[Vector3(-0.13, -0.32, -0.60), Vector3(0.05, 0.055, 0.38), Vector3(-16.0,  26.0, 0.0)],
		[Vector3(-0.13, -0.34,  0.58), Vector3(0.05, 0.055, 0.42), Vector3(15.0, -20.0, 0.0)],
	]:
		var st := _make_box_mi(stub_cfg[1], dark_steel_mat)
		st.position = stub_cfg[0]
		st.rotation_degrees = stub_cfg[2]
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vent_root.add_child(st)

	# 4 Glowing Amber Corner Warning Diodes (Option D signature detail!)
	vent_beacon_mat = _emissive_mat(Color(1.0, 0.54, 0.14), 0.9)
	for cy in [-0.62, 0.62]:
		for cz in [-0.70, 0.70]:
			var diode := _make_box_mi(Vector3(0.08, 0.10, 0.10), vent_beacon_mat)
			diode.position = Vector3(-0.14, cy, cz)
			diode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			vent_root.add_child(diode)

	# Sleek mounted industrial metal stencil plaque above the torn air vent!
	var vent_plate := _make_box_mi(Vector3(0.04, 0.26, 1.32), dark_steel_mat)
	vent_plate.position = Vector3(-0.08, 0.99, 0.0)
	vent_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vent_root.add_child(vent_plate)
	var vent_sign := _make_label3d(font, "VENT-B3  |  ช่องระบายอากาศ", 32, Color(1.0, 0.84, 0.38))
	vent_sign.pixel_size = 0.00145
	vent_sign.outline_size = 8
	vent_sign.position = Vector3(-0.108, 0.99, 0.0)
	vent_sign.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	fit_label3d_to_box(vent_sign, 1.20, 0.20)
	vent_root.add_child(vent_sign)

	# Emergency Alarm Beacons overhead
	alarm_beacon_mat = _emissive_mat(Color(1.0, 0.18, 0.12), 0.30)
	_add_box(Vector3(-3.0, 3.86, -8.8), Vector3(0.48, 0.12, 0.18), alarm_beacon_mat, false)
	_add_box(Vector3( 3.0, 3.86, -8.8), Vector3(0.48, 0.12, 0.18), alarm_beacon_mat, false)

	# Option D Signature: Sleek Circular Stationary VR Standing Pad with Glowing Cyan Ring at (0, 0, 0)!
	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.68
	pm.bottom_radius = 0.74
	pm.height = 0.018
	pm.radial_segments = 28
	pad.mesh = pm
	pad.position = Vector3(0.0, 0.009, 0.0)
	pad.material_override = _mat(Color(0.24, 0.28, 0.34), 0.55, 0.35)
	pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pad)

	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 0.62
	rm.outer_radius = 0.69
	rm.rings = 28
	rm.ring_segments = 8
	ring.mesh = rm
	ring.position = Vector3(0.0, 0.020, 0.0)
	ring.material_override = _emissive_mat(Color(0.20, 0.90, 1.0), 1.65)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)

	# Clean floor safety perimeter strip (matches 2.15m monster standoff ring WITHOUT blocking vision!)
	_add_box(Vector3(0.0, 0.006, -1.85), Vector3(3.8, 0.008, 0.055), _emissive_mat(Color(0.95, 0.52, 0.16), 0.72), false)


func _create_blood_splatter_texture(seed_val: int) -> ImageTexture:
	# High-res procedural glossy organic blood splatter & drag-streak decal (replaces flat low-poly puddles!)
	var sz := 128
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val
	var blobs: Array[Vector4] = []
	blobs.append(Vector4(0.0, 0.0, 0.42, 0.36))
	for _i in range(11):
		var ang := rng.randf_range(0.0, TAU)
		var dist := rng.randf_range(0.10, 0.62)
		var r := rng.randf_range(0.05, 0.24)
		blobs.append(Vector4(cos(ang) * dist, sin(ang) * dist, r, r * rng.randf_range(0.7, 1.4)))
	for y in sz:
		for x in sz:
			var nx := (float(x) - 63.5) / 63.5
			var ny := (float(y) - 63.5) / 63.5
			var field := 0.0
			for b in blobs:
				var dx := (nx - b.x) / b.z
				var dy := (ny - b.y) / b.w
				field += exp(-(dx * dx + dy * dy) * 2.2)
			var a := clampf((field - 0.56) * 2.4, 0.0, 0.92)
			if a <= 0.01:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				var core := clampf((field - 0.85) * 0.8, 0.0, 1.0)
				var col := Color(lerpf(0.36, 0.14, core), lerpf(0.03, 0.008, core), lerpf(0.03, 0.010, core), a)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _create_claw_gouge_texture() -> ImageTexture:
	# Flush metallic triple-claw gouge texture with scratched silver edges & dried dark crimson!
	var w := 128
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var ty := float(y) / float(h - 1)
		var taper := sin(ty * PI)
		for x in w:
			var tx := float(x) / float(w - 1)
			var col := Color(0, 0, 0, 0)
			for ci in range(3):
				var cx: float = 0.24 + float(ci) * 0.26 + sin(ty * PI) * 0.05
				var half_w: float = (0.045 - absf(float(ci - 1)) * 0.008) * taper
				var d := absf(tx - cx)
				if d < half_w * 1.45 and taper > 0.05:
					if d < half_w * 0.55:
						col = Color(0.14, 0.02, 0.025, 0.90 * taper)
					elif d < half_w:
						col = Color(0.28, 0.05, 0.05, 0.72 * taper)
					else:
						col = Color(0.52, 0.56, 0.62, 0.45 * taper)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _add_blood_decal(pos: Vector3, sz: Vector2, yaw_deg: float, seed_val: int) -> void:
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = sz
	mi.mesh = qm
	mi.position = pos
	mi.rotation_degrees = Vector3(-90.0, yaw_deg, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = _create_blood_splatter_texture(seed_val)
	mat.roughness = 0.14
	mat.metallic = 0.06
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mi.material_override = mat
	add_child(mi)


func _build_outbreak_details() -> void:
	# Glossy wet organic crimson blood trails leading out from B3-LAB blast door & Right Air Vent!
	_add_blood_decal(Vector3(-0.32, 0.008, -9.25), Vector2(1.45, 1.95), 14.0, 101)
	_add_blood_decal(Vector3( 0.42, 0.008, -7.75), Vector2(1.15, 1.35), -24.0, 202)
	_add_blood_decal(Vector3( 0.12, 0.008, -5.05), Vector2(0.95, 1.10), 42.0, 303)
	_add_blood_decal(Vector3( 3.65, 0.008, -6.95), Vector2(1.35, 1.55), -68.0, 404)
	_add_blood_decal(Vector3(-2.30, 0.008, -3.45), Vector2(0.92, 1.02), 18.0, 505)

	# Flush metallic claw slash gouge decals across white hex walls (ZERO floating wall boxes!)
	var claw_tex := _create_claw_gouge_texture()
	var claw_mat := StandardMaterial3D.new()
	claw_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	claw_mat.albedo_texture = claw_tex
	claw_mat.roughness = 0.35
	claw_mat.metallic = 0.30
	claw_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	for wall_slash in [
		[Vector3(-5.095, 1.48, -5.8), Vector3(0.0, 90.0, 26.0), Vector2(0.46, 0.72)],
		[Vector3( 5.095, 1.54, -5.3), Vector3(0.0, -90.0, -28.0), Vector2(0.48, 0.74)],
		[Vector3( 5.095, 1.36, -8.35), Vector3(0.0, -90.0, 22.0), Vector2(0.42, 0.64)],
	]:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = wall_slash[2]
		mi.mesh = qm
		mi.position = wall_slash[0]
		mi.rotation_degrees = wall_slash[1]
		mi.material_override = claw_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)

	# Sleek Sealed Armory Bio-Coolant Reserve Cylinder (shifted cleanly clear of vault rib pillar!)
	var pod_body := StaticBody3D.new()
	pod_body.name = "ContainmentPodBody"
	pod_body.position = Vector3(-3.95, 0.0, -8.65)
	pod_body.collision_layer = 1
	pod_body.collision_mask = 0
	add_child(pod_body)

	var pod_col := CollisionShape3D.new()
	var pod_cyl_col := CylinderShape3D.new()
	pod_cyl_col.radius = 0.56
	pod_cyl_col.height = 2.25
	pod_col.shape = pod_cyl_col
	pod_col.position = Vector3(0.0, 1.12, 0.0)
	pod_body.add_child(pod_col)

	var pod_steel := _mat(Color(0.20, 0.24, 0.30), 0.44, 0.54)
	var pbm := CylinderMesh.new()
	pbm.top_radius = 0.50
	pbm.bottom_radius = 0.56
	pbm.height = 0.30
	pbm.radial_segments = 18
	var pod_base := MeshInstance3D.new()
	pod_base.mesh = pbm
	pod_base.position = Vector3(0.0, 0.15, 0.0)
	pod_base.material_override = pod_steel
	pod_body.add_child(pod_base)

	var pod_cap := MeshInstance3D.new()
	pod_cap.mesh = pbm
	pod_cap.position = Vector3(0.0, 2.08, 0.0)
	pod_cap.material_override = pod_steel
	pod_body.add_child(pod_cap)

	var ring_m := TorusMesh.new()
	ring_m.inner_radius = 0.46
	ring_m.outer_radius = 0.52
	ring_m.rings = 18
	ring_m.ring_segments = 8
	var pod_ring := MeshInstance3D.new()
	pod_ring.mesh = ring_m
	pod_ring.position = Vector3(0.0, 0.31, 0.0)
	pod_ring.material_override = _emissive_mat(Color(0.18, 0.92, 0.72), 1.45)
	pod_body.add_child(pod_ring)

	var pod_glass := MeshInstance3D.new()
	var pgm := CylinderMesh.new()
	pgm.top_radius = 0.44
	pgm.bottom_radius = 0.44
	pgm.height = 1.66
	pgm.radial_segments = 18
	pod_glass.mesh = pgm
	pod_glass.position = Vector3(0.0, 1.14, 0.0)
	var gmat := StandardMaterial3D.new()
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_color = Color(0.24, 0.88, 0.68, 0.26)
	gmat.roughness = 0.12
	pod_glass.material_override = gmat
	pod_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pod_body.add_child(pod_glass)


func _build_side_armory_stations() -> void:
	## Option D Styled Modular White-Composite & Titanium Side Stations (ZERO front desk obstruction!)
	var font := load("res://resources/thai_font.tres") as Font
	var white_comp_mat := _mat(Color(0.84, 0.87, 0.91), 0.52, 0.16)
	var slate_mat := _mat(Color(0.24, 0.28, 0.34), 0.52, 0.42)
	var top_mat := _mat(Color(0.32, 0.36, 0.43), 0.45, 0.45)
	var cyan_trim := _emissive_mat(Color(0.20, 0.90, 1.0), 1.35)

	# 1) LEFT ANGLED 2-TIER WHITE-COMPOSITE WEAPON RACK (matches Option D futuristic Armory rack!)
	var rack := Node3D.new()
	rack.name = "LeftWeaponStation"
	rack.position = Vector3(-1.12, 0.0, -0.40)
	rack.rotation_degrees = Vector3(0.0, 56.0, 0.0)
	add_child(rack)

	# Full-height SOLID backing board (white composite framed in dark titanium)
	var rack_back_body := StaticBody3D.new()
	rack_back_body.position = Vector3(0.0, 0.93, -0.22)
	rack_back_body.collision_layer = 1
	rack_back_body.collision_mask = 0
	var rack_back := _make_box_mi(Vector3(1.62, 1.86, 0.10), white_comp_mat)
	rack_back_body.add_child(rack_back)
	var rb_cs := CollisionShape3D.new()
	var rb_bs := BoxShape3D.new()
	rb_bs.size = Vector3(1.62, 1.86, 0.10)
	rb_cs.shape = rb_bs
	rack_back_body.add_child(rb_cs)
	rack.add_child(rack_back_body)

	# Dark titanium inset weapon backdrop panel for crisp weapon silhouette contrast
	var inset_panel := _make_box_mi(Vector3(1.48, 0.72, 0.025), slate_mat)
	inset_panel.position = Vector3(0.0, 1.32, -0.162)
	inset_panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rack.add_child(inset_panel)

	# Solid lower cabinet support under tabletop so nothing passes beneath the left shelf
	var rack_base_body := StaticBody3D.new()
	rack_base_body.position = Vector3(0.0, 0.435, 0.02)
	rack_base_body.collision_layer = 1
	rack_base_body.collision_mask = 0
	var rack_base_mi := _make_box_mi(Vector3(1.56, 0.87, 0.40), white_comp_mat)
	rack_base_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rack_base_body.add_child(rack_base_mi)
	var rbase_cs := CollisionShape3D.new()
	var rbase_bs := BoxShape3D.new()
	rbase_bs.size = Vector3(1.56, 0.87, 0.40)
	rbase_cs.shape = rbase_bs
	rack_base_body.add_child(rbase_cs)
	rack.add_child(rack_base_body)

	# Solid tabletop shelf at y = 0.90 (top surface strictly at y = 0.930m!)
	var shelf_body := StaticBody3D.new()
	shelf_body.position = Vector3(0.0, 0.90, 0.02)
	shelf_body.collision_layer = 1
	shelf_body.collision_mask = 0
	var shelf_mi := _make_box_mi(Vector3(1.62, 0.06, 0.44), top_mat)
	shelf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shelf_body.add_child(shelf_mi)
	var shelf_cs := CollisionShape3D.new()
	var shelf_bs := BoxShape3D.new()
	shelf_bs.size = Vector3(1.62, 0.06, 0.44)
	shelf_cs.shape = shelf_bs
	shelf_body.add_child(shelf_cs)
	rack.add_child(shelf_body)

	var rack_trim := _make_box_mi(Vector3(1.62, 0.018, 0.022), cyan_trim)
	rack_trim.position = Vector3(0.0, 0.935, 0.24)
	rack_trim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rack.add_child(rack_trim)

	# Steel mounting pegs for AR-47 Rifle (top tier) & SG-12 Shotgun (mid tier)
	var peg_mat := _mat(Color(0.14, 0.17, 0.22), 0.45, 0.65)
	for tier_y in [1.42, 1.13]:
		for peg_x in [-0.26, 0.22]:
			var peg := _make_box_mi(Vector3(0.032, 0.024, 0.15), peg_mat)
			peg.position = Vector3(peg_x, tier_y, -0.10)
			peg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rack.add_child(peg)
			var lip := _make_box_mi(Vector3(0.032, 0.042, 0.02), peg_mat)
			lip.position = Vector3(peg_x, tier_y + 0.020, -0.028)
			lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			rack.add_child(lip)

	# Rubber weapon mats on tabletop for Pistol & Spare Mag (top surface y = 0.938m)
	var pad_mat := _mat(Color(0.12, 0.14, 0.18), 0.85, 0.05)
	var pistol_pad := _make_box_mi(Vector3(0.42, 0.008, 0.24), pad_mat)
	pistol_pad.position = Vector3(-0.40, 0.934, 0.07)
	pistol_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rack.add_child(pistol_pad)

	var mag_pad := _make_box_mi(Vector3(0.24, 0.008, 0.22), pad_mat)
	mag_pad.position = Vector3(0.40, 0.934, 0.07)
	mag_pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rack.add_child(mag_pad)

	# Exact mount markers in rack-local space (ZERO overlap / ZERO clipping!)
	rifle_mount = Marker3D.new()
	rifle_mount.name = "RifleMount"
	rifle_mount.position = Vector3(-0.18, 1.49, -0.08)
	rifle_mount.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	rack.add_child(rifle_mount)

	shotgun_mount = Marker3D.new()
	shotgun_mount.name = "ShotgunMount"
	shotgun_mount.position = Vector3(-0.16, 1.19, -0.08)
	shotgun_mount.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	rack.add_child(shotgun_mount)

	pistol_mount = Marker3D.new()
	pistol_mount.name = "PistolMount"
	pistol_mount.position = Vector3(-0.40, 0.960, 0.07)
	pistol_mount.rotation_degrees = Vector3(0.0, -18.0, 90.0)
	rack.add_child(pistol_mount)

	mag_mount = Marker3D.new()
	mag_mount.name = "MagMount"
	mag_mount.position = Vector3(0.40, 0.994, 0.07)
	mag_mount.rotation_degrees = Vector3(0.0, 15.0, 0.0)
	rack.add_child(mag_mount)

	# Sleek recessed dark-titanium header plaque on Left Weapon Rack (compact & never cuts off in 1st-person!)
	var rack_hdr := _make_box_mi(Vector3(1.52, 0.14, 0.025), slate_mat)
	rack_hdr.position = Vector3(0.0, 1.755, -0.162)
	rack_hdr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rack.add_child(rack_hdr)
	var rack_sign := _make_label3d(font, "ARES ARMORY  |  [1] M9  [2] SG-12  [3] AR-47", 26, Color(0.56, 0.96, 1.0))
	rack_sign.pixel_size = 0.00125
	rack_sign.outline_size = 6
	rack_sign.position = Vector3(0.0, 1.755, -0.144)
	fit_label3d_to_box(rack_sign, 1.40, 0.11)
	rack.add_child(rack_sign)

	# 2) RIGHT ANGLED MODULAR WHITE-COMPOSITE SUPPLY CUBE (Option D futuristic crate!)
	var crate := Node3D.new()
	crate.name = "RightSupplyStation"
	crate.position = Vector3(1.12, 0.0, -0.40)
	crate.rotation_degrees = Vector3(0.0, -56.0, 0.0)
	add_child(crate)

	var crate_body := StaticBody3D.new()
	crate_body.position = Vector3(0.0, 0.45, 0.0)
	crate_body.collision_layer = 1
	crate_body.collision_mask = 0
	var crate_mi := _make_box_mi(Vector3(1.04, 0.90, 0.48), white_comp_mat)
	crate_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crate_body.add_child(crate_mi)
	var crate_cs := CollisionShape3D.new()
	var crate_bs := BoxShape3D.new()
	crate_bs.size = Vector3(1.04, 0.90, 0.48)
	crate_cs.shape = crate_bs
	crate_body.add_child(crate_cs)
	crate.add_child(crate_body)

	# Dark titanium corner bumpers + cyan status LED strip on supply cube
	var crate_band := _make_box_mi(Vector3(1.06, 0.14, 0.50), slate_mat)
	crate_band.position = Vector3(0.0, 0.78, 0.0)
	crate_band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crate.add_child(crate_band)

	var crate_led := _make_box_mi(Vector3(0.32, 0.025, 0.02), cyan_trim)
	crate_led.position = Vector3(0.0, 0.78, 0.255)
	crate_led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crate.add_child(crate_led)

	# Dedicated SOLID raised console housing for 3D SKIP button
	var btn_stand_body := StaticBody3D.new()
	btn_stand_body.position = Vector3(0.26, 0.935, 0.02)
	btn_stand_body.collision_layer = 1
	btn_stand_body.collision_mask = 0
	var btn_stand := _make_box_mi(Vector3(0.16, 0.07, 0.14), top_mat)
	btn_stand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	btn_stand_body.add_child(btn_stand)
	var bs_cs := CollisionShape3D.new()
	var bs_box := BoxShape3D.new()
	bs_box.size = Vector3(0.16, 0.07, 0.14)
	bs_cs.shape = bs_box
	btn_stand_body.add_child(bs_cs)
	crate.add_child(btn_stand_body)

	medkit_mount = Marker3D.new()
	medkit_mount.name = "MedkitMount"
	medkit_mount.position = Vector3(-0.24, 0.938, 0.02)
	medkit_mount.rotation_degrees = Vector3(0.0, 12.0, 0.0)
	crate.add_child(medkit_mount)

	skip_btn_mount = Marker3D.new()
	skip_btn_mount.name = "SkipBtnMount"
	skip_btn_mount.position = Vector3(0.26, 0.985, 0.04)
	skip_btn_mount.rotation_degrees = Vector3(-58.0, 0.0, 0.0)
	crate.add_child(skip_btn_mount)

	# Sleek recessed front titanium faceplate on Right Supply Station (replaces floating edge-on text!)
	var crate_plate := _make_box_mi(Vector3(0.76, 0.20, 0.02), slate_mat)
	crate_plate.position = Vector3(0.0, 0.54, 0.248)
	crate_plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crate.add_child(crate_plate)
	var crate_sign := _make_label3d(font, "MEDKIT  &  SKIP\n[R] รีโหลด | [Enter] ข้าม", 22, Color(1.0, 0.88, 0.44))
	crate_sign.pixel_size = 0.00125
	crate_sign.outline_size = 6
	crate_sign.position = Vector3(0.0, 0.54, 0.264)
	fit_label3d_to_box(crate_sign, 0.68, 0.16)
	crate.add_child(crate_sign)


func _build_diegetic_holo_board() -> void:
	var font := load("res://resources/thai_font.tres") as Font
	var board := Node3D.new()
	board.name = "TutorialHoloBoard"
	board.position = Vector3(0.0, 3.06, -3.55)
	board.rotation_degrees = Vector3(10.0, 0.0, 0.0)
	add_child(board)
	holo_board_root = board

	var bg := MeshInstance3D.new()
	bg.name = "HoloBoardBackdrop"
	_holo_bg_mesh = BoxMesh.new()
	_holo_bg_mesh.size = Vector3(_holo_board_w, _holo_board_h, 0.03)
	bg.mesh = _holo_bg_mesh
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.albedo_color = Color(0.035, 0.075, 0.13)
	bg.material_override = bg_mat
	board.add_child(bg)

	var border_mat := _emissive_mat(Color(0.20, 0.90, 1.0), 1.55)
	_holo_border_top = _make_box_mi(Vector3(_holo_board_w + 0.04, 0.028, 0.04), border_mat)
	_holo_border_top.position = Vector3(0.0, _holo_board_h * 0.5, 0.0)
	_holo_border_top.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.add_child(_holo_border_top)

	_holo_border_bot = _make_box_mi(Vector3(_holo_board_w + 0.04, 0.028, 0.04), border_mat)
	_holo_border_bot.position = Vector3(0.0, -_holo_board_h * 0.5, 0.0)
	_holo_border_bot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.add_child(_holo_border_bot)

	_holo_border_left = _make_box_mi(Vector3(0.028, _holo_board_h + 0.028, 0.04), border_mat)
	_holo_border_left.position = Vector3(-_holo_board_w * 0.5, 0.0, 0.0)
	_holo_border_left.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.add_child(_holo_border_left)

	_holo_border_right = _make_box_mi(Vector3(0.028, _holo_board_h + 0.028, 0.04), border_mat)
	_holo_border_right.position = Vector3(_holo_board_w * 0.5, 0.0, 0.0)
	_holo_border_right.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	board.add_child(_holo_border_right)

	holo_board_title = _make_label3d(font, "ด่านที่ 1 — ห้องเก็บอาวุธชั้น B3 (ARES STATION)", 36, Color(1.0, 0.92, 0.42))
	holo_board_title.name = "HoloBoardTitle"
	holo_board_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holo_board_title.outline_size = 8
	board.add_child(holo_board_title)

	holo_board_body = _make_label3d(font, "กำลังเตรียมระบบ...", 28, Color(0.96, 0.98, 1.0))
	holo_board_body.name = "HoloBoardBody"
	holo_board_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holo_board_body.outline_size = 7
	board.add_child(holo_board_body)

	holo_board_skip = _make_label3d(font, "[ข้ามขั้น: Enter / N]   [ข้ามบทสอน: Backspace]", 22, Color(1.0, 0.84, 0.38))
	holo_board_skip.name = "HoloBoardSkip"
	holo_board_skip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	holo_board_skip.outline_size = 7
	board.add_child(holo_board_skip)

	_layout_holo_board()


func _make_label3d(font: Font, txt: String, sz: int, col: Color) -> Label3D:
	# AAA Razor-Sharp 3D MSDF Bold Typography + Anisotropic Mipmap Filtering (zero blur/shimmer at 1m..35m & steep angles!)
	var msdf_font := load("res://resources/thai_font_3d_msdf.tres") as Font
	var l := Label3D.new()
	if msdf_font != null:
		l.font = msdf_font
	elif font != null:
		l.font = font
	l.shaded = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.text = txt
	l.font_size = sz * 2
	l.pixel_size = 0.0016
	l.modulate = col
	l.outline_size = 10
	l.outline_modulate = Color(0.02, 0.04, 0.07)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l


func _mat(col: Color, rough: float, met: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = met
	return m


func _emissive_mat(col: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	return m


func _make_box_mi(sz: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	return mi


func _add_box(pos: Vector3, sz: Vector3, mat: Material, cast_shad: bool = true) -> MeshInstance3D:
	var mi := _make_box_mi(sz, mat)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shad else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _add_solid_box(pos: Vector3, sz: Vector3, mat: Material) -> StaticBody3D:
	return _add_solid_box_to(self, pos, sz, mat)


func _add_solid_box_to(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.collision_layer = 1
	sb.collision_mask = 0
	var mi := _make_box_mi(sz, mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	return sb
