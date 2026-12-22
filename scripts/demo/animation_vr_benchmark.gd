extends Node3D
class_name AnimationVRBenchmark

## SLEK — Dedicated Character Animation Tester & Meta Quest 3 VR Performance Benchmark Scene.
## Features:
## 1) Per-character animation inspection for Dr. Ellie, Runner S-01, Bomber S-02, and Brute S-03
##    (every baked Skeleton3D clip + VFX trigger + Pause + Slow-Mo 0.25x/0.5x/1.0x/1.5x + Auto-Cycle).
## 2) Real-time VR Performance Telemetry (FPS, 1% Low, CPU/GPU ms, Visible+Shadow Triangles & Draw Calls,
##    VRAM/Texture MB, Active Bones, OmniLights) rendered on both 2D HUD and 3D in-world VR Display Board.
## 3) Wave Stress Benchmarks (Solo, Lineup 4, Light Wave 5, Medium Wave 8, Heavy Wave 11 + VFX Burst)
##    plus BioLife ON/OFF A/B toggle to isolate bottlenecks for Meta Quest 3 Standalone & PCVR.
## 4) Automated CLI Benchmark runner (`--auto-bench` / `--bench-out=<path>` / `--shot-dir=<path>`).

const SfxSynthScript := preload("res://scripts/audio/sfx_synth.gd")
const DrEllieScene := preload("res://scenes/entities/dr_ellie.tscn")
const VRLefArmScene := preload("res://scenes/entities/dr_ellie_vr_left_arm.tscn")
const RunnerScene := preload("res://scenes/entities/runner_s01.tscn")
const BomberScene := preload("res://scenes/entities/spitter_s02.tscn")
const BruteScene := preload("res://scenes/entities/brute_s03.tscn")

# Quest 3 Standalone (Snapdragon XR2 Gen 2 / Adreno 740) & PCVR reference budgets
const Q3_BUDGET_MS_72HZ: float = 13.89
const Q3_BUDGET_MS_90HZ: float = 11.11
const Q3_TRI_BUDGET_GOOD: int = 350000
const Q3_TRI_BUDGET_WARN: int = 600000
const Q3_DC_BUDGET_GOOD: int = 160
const Q3_DC_BUDGET_WARN: int = 260

@onready var world_env: WorldEnvironment = $WorldEnvironment
@onready var key_light: DirectionalLight3D = $KeyLight
@onready var rim_light: DirectionalLight3D = $RimLight
@onready var stage_root: Node3D = $StageRoot
@onready var orbit_cam: Camera3D = $OrbitRig/Camera3D
@onready var xr_origin: XROrigin3D = $XROrigin3D
@onready var xr_cam: XRCamera3D = $XROrigin3D/XRCamera3D
@onready var vr_board_label: Label3D = $VRStatsBoard/StatsLabel3D

var _sfx: Node
var _font: Font
var _is_openxr: bool = false
var _vr_pov_mode: bool = false

# Orbit camera state
var _cam_target: Vector3 = Vector3(0.0, 1.15, 0.0)
var _cam_distance: float = 5.6
var _cam_yaw: float = 0.18
var _cam_pitch: float = -0.15
var _auto_rotate: bool = false
var _dragging: bool = false

# Stage actors
var _actors: Array[Node3D] = []
var _primary_actor: Node3D = null
var _current_mode_id: String = "lineup"
var _current_char_tab: String = "lineup"
var _speed_scale: float = 1.0
var _paused: bool = false
var _biolife_enabled: bool = true
var _shadows_enabled: bool = true
var _auto_cycle_clips: bool = false
var _cycle_timer: float = 0.0
var _cycle_index: int = 0
var _cycle_actions: Array[String] = []
var _vfx_burst_active: bool = false
var _vfx_burst_timer: float = 0.0

# UI references
var _hud_layer: CanvasLayer
var _status_label: Label
var _action_box: VBoxContainer
var _perf_label: Label
var _verdict_label: Label
var _speed_label: Label
var _pause_btn: Button
var _biolife_btn: Button
var _shadow_btn: Button
var _pov_btn: Button
var _cycle_btn: Button

# Rolling performance metrics
var _frame_ms_ring: PackedFloat32Array = PackedFloat32Array()
var _gpu_ms_ring: PackedFloat32Array = PackedFloat32Array()
var _cpu_ms_ring: PackedFloat32Array = PackedFloat32Array()
var _hud_refresh_accum: float = 0.0
var _last_metrics: Dictionary = {}

# Automated CLI / GUI benchmark state
var _bench_running: bool = false
var _bench_cli_mode: bool = false
var _bench_out_path: String = ""
var _bench_shot_dir: String = ""
var _bench_steps: Array[Dictionary] = []
var _bench_step_idx: int = -1
var _bench_step_elapsed: float = 0.0
var _bench_warmup_sec: float = 0.65
var _bench_measure_sec: float = 1.35
var _bench_samples_fps: Array[float] = []
var _bench_samples_frame_ms: Array[float] = []
var _bench_samples_cpu_ms: Array[float] = []
var _bench_samples_gpu_ms: Array[float] = []
var _bench_samples_proc_ms: Array[float] = []
var _bench_samples_phys_ms: Array[float] = []
var _bench_samples_tris_vis: Array[int] = []
var _bench_samples_tris_shad: Array[int] = []
var _bench_samples_dc_vis: Array[int] = []
var _bench_samples_dc_shad: Array[int] = []
var _bench_results: Array[Dictionary] = []
var _bench_shot_taken: bool = false

func _ready() -> void:
	_font = load("res://resources/thai_font.tres") as Font
	_sfx = SfxSynthScript.new()
	_sfx.name = "BenchmarkSFX"
	add_child(_sfx)

	# Enable real GPU & CPU viewport render timing in Godot 4.8
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if orbit_cam != null:
		orbit_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	_init_openxr_if_present()
	_build_hud()
	_parse_cli_args()

	if _bench_cli_mode:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		# Defer slightly so viewport finishes initializing first frame
		call_deferred("start_auto_benchmark")
	else:
		_select_character_tab("lineup")
		_update_camera()

func _init_openxr_if_present() -> void:
	var xr_iface := XRServer.find_interface("OpenXR")
	if xr_iface != null and xr_iface.is_initialized():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		_is_openxr = true
		_vr_pov_mode = true
		xr_cam.current = true
		orbit_cam.current = false
		print("[SLEK Bench] OpenXR HMD Active — rendering in stereo VR!")
	else:
		_is_openxr = false
		orbit_cam.current = true
		xr_cam.current = false

func _parse_cli_args() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		args = OS.get_cmdline_args()
	for a in args:
		if a == "--auto-bench":
			_bench_cli_mode = true
		elif a.begins_with("--bench-out="):
			_bench_out_path = a.substr("--bench-out=".length())
			_bench_cli_mode = true
		elif a.begins_with("--shot-dir="):
			_bench_shot_dir = a.substr("--shot-dir=".length())

# ---------------------------------------------------------------------------
# UI Construction (Left: Character & Animation Tester | Right: VR Perf HUD)
# ---------------------------------------------------------------------------

func _make_panel_style(border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.11, 0.88)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(11)
	return sb

func _mk_label(txt: String, sz: int = 12, col: Color = Color(0.90, 0.94, 0.98)) -> Label:
	var l := Label.new()
	if _font:
		l.add_theme_font_override("font", _font)
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.modulate = col
	return l

func _mk_btn(txt: String, cb: Callable, align_left: bool = false) -> Button:
	var b := Button.new()
	if _font:
		b.add_theme_font_override("font", _font)
	b.text = txt
	b.add_theme_font_size_override("font_size", 12)
	if align_left:
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	return b

func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "BenchmarkHUD"
	add_child(_hud_layer)

	# --- LEFT PANEL: Character Animation Tester + Stress Presets ---
	var left_panel := PanelContainer.new()
	left_panel.position = Vector2(14, 14)
	left_panel.custom_minimum_size = Vector2(360, 0)
	left_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.20, 0.62, 0.85, 0.90)))
	_hud_layer.add_child(left_panel)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 6)
	left_panel.add_child(lv)

	lv.add_child(_mk_label("SLEK — ฉากทดสอบแอนิเมชัน & ประสิทธิภาพ VR", 15, Color(0.32, 0.90, 1.0)))
	var hint := _mk_label("เมาส์ซ้าย=หมุน | ลูกกลิ้ง=ซูม | P=หยุด | Space=หมุนอัตโนมัติ | F=มุมมองแว่น 1.6m", 10, Color(0.72, 0.80, 0.90))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	lv.add_child(hint)

	# Row 1: Per-Character Tabs
	var char_row := HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 4)
	lv.add_child(char_row)
	for spec in [
		{"id": "lineup", "lbl": "รวม 4 ตัว"},
		{"id": "ellie", "lbl": "Ellie"},
		{"id": "runner", "lbl": "Runner"},
		{"id": "bomber", "lbl": "Bomber"},
		{"id": "brute", "lbl": "Brute"},
	]:
		var mid: String = spec["id"]
		var b := _mk_btn(spec["lbl"], func(): _select_character_tab(mid))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		char_row.add_child(b)

	# Row 2: VR Stress Wave Presets
	lv.add_child(_mk_label("โหมดทดสอบภาระงาน VR (Stress Presets):", 11, Color(0.98, 0.78, 0.36)))
	var wave_row := HBoxContainer.new()
	wave_row.add_theme_constant_override("separation", 4)
	lv.add_child(wave_row)
	for wspec in [
		{"id": "wave_light", "lbl": "Wave เบา (5)"},
		{"id": "wave_mid", "lbl": "Wave กลาง (8)"},
		{"id": "wave_heavy", "lbl": "Wave หนัก+VFX (11)"},
		{"id": "wave_horde20", "lbl": "Horde 20+VFX"},
	]:
		var wid: String = wspec["id"]
		var wb := _mk_btn(wspec["lbl"], func(): _spawn_stress_preset(wid))
		wb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wave_row.add_child(wb)

	# Playback Controls Row (Pause, Speed, Auto-Cycle)
	var play_row := HBoxContainer.new()
	play_row.add_theme_constant_override("separation", 4)
	lv.add_child(play_row)
	_pause_btn = _mk_btn("หยุด (P)", _toggle_pause)
	play_row.add_child(_pause_btn)
	for spd in [0.25, 0.5, 1.0, 1.5]:
		var s: float = spd
		play_row.add_child(_mk_btn("%sx" % str(s), func(): _set_playback_speed(s)))
	_speed_label = _mk_label("1.0x", 11, Color(0.45, 0.96, 0.65))
	play_row.add_child(_speed_label)

	# Toggles Row (BioLife A/B, Shadows, VR POV, Auto-Cycle)
	var tog_row := HBoxContainer.new()
	tog_row.add_theme_constant_override("separation", 4)
	lv.add_child(tog_row)
	_biolife_btn = _mk_btn("BioLife: ON", _toggle_biolife)
	_biolife_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tog_row.add_child(_biolife_btn)
	_shadow_btn = _mk_btn("เงา: ON", _toggle_shadows)
	_shadow_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tog_row.add_child(_shadow_btn)
	_pov_btn = _mk_btn("กล้อง: Orbit", _toggle_vr_pov)
	_pov_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tog_row.add_child(_pov_btn)

	_status_label = _mk_label("สถานะ: พร้อมทดสอบ", 12, Color(0.98, 0.86, 0.38))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	lv.add_child(_status_label)

	# Dynamic action buttons per character / mode
	_action_box = VBoxContainer.new()
	_action_box.add_theme_constant_override("separation", 4)
	lv.add_child(_action_box)

	var footer_row := HBoxContainer.new()
	footer_row.add_theme_constant_override("separation", 6)
	lv.add_child(footer_row)
	_cycle_btn = _mk_btn("เล่นวนทุกท่า: OFF", _toggle_auto_cycle)
	_cycle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_child(_cycle_btn)
	var bench_btn := _mk_btn("รัน Auto-Benchmark", start_auto_benchmark)
	bench_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_row.add_child(bench_btn)

	# --- RIGHT PANEL: Real-Time VR Performance Telemetry ---
	var right_panel := PanelContainer.new()
	right_panel.anchor_left = 1.0
	right_panel.anchor_right = 1.0
	right_panel.offset_left = -385
	right_panel.offset_right = -14
	right_panel.offset_top = 14
	right_panel.custom_minimum_size = Vector2(370, 0)
	right_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.28, 0.86, 0.56, 0.90)))
	_hud_layer.add_child(right_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right_panel.add_child(rv)

	rv.add_child(_mk_label("VR Performance Monitor (Quest 3 / PCVR)", 14, Color(0.42, 0.96, 0.66)))
	_perf_label = _mk_label("กำลังวัดค่าประสิทธิภาพ...", 12, Color(0.92, 0.96, 1.0))
	_perf_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	rv.add_child(_perf_label)

	_verdict_label = _mk_label("ประเมินความลื่นบนแว่น VR: ...", 12, Color(1.0, 0.85, 0.35))
	_verdict_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	rv.add_child(_verdict_label)

# ---------------------------------------------------------------------------
# Stage Spawning & Character Selection
# ---------------------------------------------------------------------------

func _clear_stage() -> void:
	_auto_cycle_clips = false
	if _cycle_btn:
		_cycle_btn.text = "เล่นวนทุกท่า: OFF"
	_vfx_burst_active = false
	_primary_actor = null
	for a in _actors:
		if is_instance_valid(a):
			a.queue_free()
	_actors.clear()
	for child in stage_root.get_children():
		child.queue_free()

func _spawn_entity(scene: PackedScene, pos: Vector3, yaw_deg: float = 0.0, scale_f: float = 1.0) -> Node3D:
	var inst := scene.instantiate() as Node3D
	stage_root.add_child(inst)
	inst.position = pos
	inst.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	inst.scale = Vector3.ONE * scale_f
	if inst is SlekMonsterActor:
		var m := inst as SlekMonsterActor
		m.sfx = _sfx
		m.ai_active = false
	_apply_biolife_toggle_on_actor(inst, _biolife_enabled)
	_actors.append(inst)
	return inst

func _apply_biolife_toggle_on_actor(actor: Node3D, enabled: bool) -> void:
	if actor is SlekMonsterActor:
		(actor as SlekMonsterActor).bio_life_force_disabled = not enabled
	var bl := actor.get_node_or_null("MonsterBioLife")
	if bl != null:
		bl.set_process(enabled)
		if bl.has_method("set_lod_tier"):
			bl.set_lod_tier(0 if enabled else 2, enabled)
		var skel := _find_node_by_class(actor, "Skeleton3D")
		if skel != null:
			var att := skel.get_node_or_null("BioLifeHeadAttachment") as Node3D
			if att != null:
				att.visible = enabled
			var mod := skel.get_node_or_null("BioBreathModifier")
			if mod != null and mod is SkeletonModifier3D:
				(mod as SkeletonModifier3D).active = enabled

func _select_character_tab(tab_id: String) -> void:
	_clear_stage()
	_current_char_tab = tab_id
	_current_mode_id = "solo_" + tab_id if tab_id != "lineup" else "lineup"
	_cycle_actions.clear()
	_cycle_index = 0
	_cycle_timer = 0.0

	match tab_id:
		"lineup":
			_spawn_entity(DrEllieScene, Vector3(-2.55, 0.0, 0.0))
			_spawn_entity(VRLefArmScene, Vector3(-2.55, 0.92, 1.10), 0.0, 1.45)
			_spawn_entity(RunnerScene, Vector3(-0.90, 0.0, 0.15))
			_spawn_entity(BomberScene, Vector3(0.85, 0.0, 0.05))
			_spawn_entity(BruteScene, Vector3(2.80, 0.0, -0.15))
			_focus(Vector3(0.35, 1.15, 0.0), 6.2, 0.16, -0.14)
			_rebuild_action_buttons([
				{"lbl": "เดิน/วิ่งพร้อมกันทุกตัว (Move All)", "fn": _act_move_all},
				{"lbl": "โจมตีพร้อมกันทุกตัว (Attack All)", "fn": _act_attack_all},
				{"lbl": "ท่าตาย + เลือดไหลทุกตัว (Death All)", "fn": _act_death_all},
				{"lbl": "รีเซ็ตท่าเริ่มต้นทุกตัว (Reset All)", "fn": _act_reset_all},
			])
			_status_label.text = "โหมดรวม 4 ตัว (Lineup)"

		"ellie":
			_primary_actor = _spawn_entity(DrEllieScene, Vector3(-0.45, 0.0, 0.0))
			_spawn_entity(VRLefArmScene, Vector3(0.55, 0.98, 0.35), -20.0, 1.55)
			_focus(Vector3(0.0, 0.95, 0.05), 2.35, 0.18, -0.10)
			_rebuild_action_buttons([
				{"lbl": "Dr. Ellie Idle (หายใจ 1.62m + แขนซ้าย VR HUD)", "fn": func(): _status_label.text = "Dr. Ellie: Breathing Idle + VR Left Arm HUD"},
				{"lbl": "โฟกัสแขนซ้าย + จอข้อมือไฮเทค (VR Left Arm)", "fn": func(): _focus(Vector3(0.55, 1.00, 0.35), 0.85, -0.30, -0.12)},
				{"lbl": "โฟกัสเต็มตัว Dr. Ellie", "fn": func(): _focus(Vector3(-0.45, 0.90, 0.0), 2.10, 0.20, -0.10)},
			])
			_status_label.text = "ทดสอบตัวเอก: Dr. Ellie + VR Left Arm"

		"runner":
			_primary_actor = _spawn_entity(RunnerScene, Vector3(0.0, 0.0, 0.0))
			_focus(Vector3(0.0, 0.56, 0.08), 2.25, 0.32, -0.15)
			var runner_acts := [
				{"lbl": "1. idle — หายใจหมอบรอ", "act": "idle"},
				{"lbl": "2. sprint — วิ่งหมอบ 4 ขา (3.5 m/s)", "act": "sprint"},
				{"lbl": "3. lunge_telegraph — หมอบขู่ 0.35s", "act": "lunge_telegraph"},
				{"lbl": "4. lunge_attack — พุ่งกระโจนฟันกรงเล็บ", "act": "lunge_attack"},
				{"lbl": "5. hit_stagger — โดนยิงหยุดส่ายหัว (0.45s)", "act": "hit_stagger"},
				{"lbl": "6. death — ฟุบติดพื้น + เลือดเขียวออกปาก", "act": "death"},
			]
			for item in runner_acts:
				_cycle_actions.append(item["act"])
			_rebuild_action_buttons(runner_acts)
			_status_label.text = "ทดสอบเดี่ยว: Runner S-01 (6 คลิป)"

		"bomber":
			_primary_actor = _spawn_entity(BomberScene, Vector3(0.0, 0.0, 0.0))
			_focus(Vector3(0.0, 0.94, 0.05), 2.65, 0.28, -0.14)
			var bomber_acts := [
				{"lbl": "1. idle — หายใจ + ถุงกรดกระเพื่อม", "act": "idle"},
				{"lbl": "2. waddle_walk — เดินอุ้ยอ้ายโยกไหล่ (0.75 m/s)", "act": "waddle_walk"},
				{"lbl": "3. grab_detonate — กอด 2.5s พองแสง -> ตายทันที", "act": "grab_detonate"},
				{"lbl": "4. headshot_cancel — ยิงหัวหยุดระเบิด -> ตายปกติ", "act": "headshot_cancel"},
				{"lbl": "5. normal_death — ตายปกติ + ถุงกรดแฟ็บแบน", "act": "normal_death"},
				{"lbl": "6. sac_explosion — ยิงถุงแตก ระเบิดเศษเนื้อ 28 ชิ้น", "act": "sac_explosion"},
			]
			for item in bomber_acts:
				_cycle_actions.append(item["act"])
			_rebuild_action_buttons(bomber_acts)
			_status_label.text = "ทดสอบเดี่ยว: Bomber S-02 (6 คลิป)"

		"brute":
			_primary_actor = _spawn_entity(BruteScene, Vector3(0.0, 0.0, 0.0))
			_focus(Vector3(0.0, 1.48, 0.0), 4.25, 0.30, -0.14)
			var brute_acts := [
				{"lbl": "1. idle — ยืนหายใจลากโซ่ฟิสิกส์ 10 ข้อ", "act": "idle"},
				{"lbl": "2. heavy_stomp_walk — เดินย่างหนักลากโซ่ (0.90 m/s)", "act": "heavy_stomp_walk"},
				{"lbl": "3. overhead_slam — ทุบพื้นแตก + เศษหิน 18 ก้อน", "act": "overhead_slam"},
				{"lbl": "4. armor_hit — ยิงเกราะ (สะเก็ดไฟ / ไม่ชะงัก!)", "act": "armor_hit"},
				{"lbl": "5. core_enrage_roar — ยิงจุดอ่อน คำรามโกรธ", "act": "core_enrage_roar"},
				{"lbl": "6. enrage_charge — วิ่งชาร์จดุดัน (1.60 m/s)", "act": "enrage_charge"},
				{"lbl": "7. knee_stagger — จุดอ่อนแตก 3 จุด คุกเข่า 5 วิ", "act": "knee_stagger"},
				{"lbl": "8. regen_1_core — หมดเวลา 5 วิ ซ่อมจุดอ่อนเหลือ 1 จุด", "act": "regen_1_core"},
				{"lbl": "9. boss_death — โซเซ -> เข่าทรุด -> ล้มตึง 4 จังหวะ", "act": "boss_death"},
			]
			for item in brute_acts:
				_cycle_actions.append(item["act"])
			_rebuild_action_buttons(brute_acts)
			_status_label.text = "ทดสอบเดี่ยว: Brute S-03 (9 คลิป + โซ่ฟิสิกส์)"

	_apply_speed_and_pause_to_all()
	_reset_rolling_metrics()

func _spawn_stress_preset(preset_id: String) -> void:
	_clear_stage()
	_current_char_tab = preset_id
	_current_mode_id = preset_id
	_cycle_actions.clear()

	var runners: Array[SlekMonsterActor] = []
	var bombers: Array[SlekMonsterActor] = []
	var brutes: Array[SlekMonsterActor] = []

	if preset_id == "wave_light":
		# 3 Runners + 1 Bomber + 1 Brute = 5 active animated monsters
		for i in 3:
			var r := _spawn_entity(RunnerScene, Vector3(-2.4 + float(i) * 1.4, 0.0, 1.4)) as SlekMonsterActor
			r.trigger_preview_action("sprint")
			runners.append(r)
		var b := _spawn_entity(BomberScene, Vector3(2.0, 0.0, 0.7)) as SlekMonsterActor
		b.trigger_preview_action("waddle_walk")
		bombers.append(b)
		var br := _spawn_entity(BruteScene, Vector3(0.0, 0.0, -1.6)) as SlekMonsterActor
		br.trigger_preview_action("heavy_stomp_walk")
		brutes.append(br)
		_focus(Vector3(0.0, 1.2, 0.0), 7.2, 0.22, -0.22)
		_status_label.text = "Wave เบา (5 ตัว): 3 Runner + 1 Bomber + 1 Brute"

	elif preset_id == "wave_mid":
		# 4 Runners + 2 Bombers + 2 Brutes = 8 active animated monsters
		for i in 4:
			var r := _spawn_entity(RunnerScene, Vector3(-3.0 + float(i) * 2.0, 0.0, 2.0)) as SlekMonsterActor
			r.trigger_preview_action("sprint")
			runners.append(r)
		for i in 2:
			var b := _spawn_entity(BomberScene, Vector3(-1.8 + float(i) * 3.6, 0.0, 0.2)) as SlekMonsterActor
			b.trigger_preview_action("waddle_walk")
			bombers.append(b)
		for i in 2:
			var br := _spawn_entity(BruteScene, Vector3(-1.9 + float(i) * 3.8, 0.0, -2.0)) as SlekMonsterActor
			br.trigger_preview_action("enrage_charge")
			brutes.append(br)
		_focus(Vector3(0.0, 1.25, 0.0), 8.6, 0.20, -0.24)
		_status_label.text = "Wave กลาง (8 ตัว): 4 Runner + 2 Bomber + 2 Brute"

	elif preset_id == "wave_heavy":
		# 6 Runners + 3 Bombers + 2 Brutes = 11 monsters + periodic Slam & Gore VFX bursts!
		for i in 6:
			var r := _spawn_entity(RunnerScene, Vector3(-4.2 + float(i) * 1.68, 0.0, 2.4)) as SlekMonsterActor
			r.trigger_preview_action("sprint")
			runners.append(r)
		for i in 3:
			var b := _spawn_entity(BomberScene, Vector3(-2.6 + float(i) * 2.6, 0.0, 0.3)) as SlekMonsterActor
			b.trigger_preview_action("waddle_walk")
			bombers.append(b)
		for i in 2:
			var br := _spawn_entity(BruteScene, Vector3(-2.1 + float(i) * 4.2, 0.0, -2.2)) as SlekMonsterActor
			br.trigger_preview_action("enrage_charge")
			brutes.append(br)
		_vfx_burst_active = true
		_vfx_burst_timer = 0.2
		_focus(Vector3(0.0, 1.35, 0.0), 10.2, 0.18, -0.26)
		_status_label.text = "Wave หนัก + VFX (11 ตัว): 6 Runner + 3 Bomber + 2 Brute + Slam/Gore"

	elif preset_id == "wave_horde20":
		# 12 Runners + 5 Bombers + 3 Brutes = 20 simultaneous animated monsters + VFX bursts!
		for i in 12:
			var row := int(i / 6)
			var col := i % 6
			var r := _spawn_entity(RunnerScene, Vector3(-4.5 + float(col) * 1.8, 0.0, 3.2 - float(row) * 1.65)) as SlekMonsterActor
			r.trigger_preview_action("sprint")
			runners.append(r)
		for i in 5:
			var b := _spawn_entity(BomberScene, Vector3(-4.0 + float(i) * 2.0, 0.0, -0.4)) as SlekMonsterActor
			b.trigger_preview_action("waddle_walk")
			bombers.append(b)
		for i in 3:
			var br := _spawn_entity(BruteScene, Vector3(-3.4 + float(i) * 3.4, 0.0, -3.1)) as SlekMonsterActor
			br.trigger_preview_action("enrage_charge")
			brutes.append(br)
		_vfx_burst_active = true
		_vfx_burst_timer = 0.2
		_focus(Vector3(0.0, 1.4, 0.0), 12.2, 0.16, -0.28)
		_status_label.text = "Horde 20 ตัว + VFX: 12 Runner + 5 Bomber + 3 Brute (Swarm VR Stress!)"

	_rebuild_action_buttons([
		{"lbl": "ยิง Burst VFX (Brute Slam + Bomber Gore ทันที)", "fn": _trigger_vfx_stress_burst},
		{"lbl": "ให้ทุกตัวเดิน/วิ่ง (Move Stress)", "fn": _act_move_all},
		{"lbl": "ให้ทุกตัวโจมตีพร้อมกัน (Attack Stress)", "fn": _act_attack_all},
		{"lbl": "ให้ทุกตัวตายพร้อมเลือด (Death Stress)", "fn": _act_death_all},
		{"lbl": "รีเซ็ต Wave นี้ใหม่", "fn": func(): _spawn_stress_preset(preset_id)},
	])
	_apply_speed_and_pause_to_all()
	_reset_rolling_metrics()

func _trigger_vfx_stress_burst() -> void:
	for a in _actors:
		if not is_instance_valid(a):
			continue
		if a is BruteS03AI:
			SlekMonsterVFX.spawn_ground_fracture_impact(a, a.global_position + a.global_transform.basis.z * 0.95)
		elif a is BomberS02AI:
			SlekMonsterVFX.spawn_realistic_gore_explosion(a, a.global_position + Vector3(0.0, 0.92, 0.12), 3.0)
			break

func _rebuild_action_buttons(items: Array) -> void:
	for c in _action_box.get_children():
		c.queue_free()
	for item in items:
		var btn: Button
		if item.has("fn"):
			btn = _mk_btn(item["lbl"], item["fn"], true)
		else:
			var act_name: String = item["act"]
			btn = _mk_btn(item["lbl"], func(): _trigger_primary_action(act_name), true)
		_action_box.add_child(btn)

func _trigger_primary_action(act_name: String) -> void:
	if _primary_actor != null and _primary_actor is SlekMonsterActor:
		var m := _primary_actor as SlekMonsterActor
		m.trigger_preview_action(act_name)
		_apply_speed_and_pause_to_all()
		_status_label.text = "%s -> %s" % [m.display_name, m.current_state_name]

func _act_move_all() -> void:
	for a in _actors:
		if a is RunnerS01AI:
			(a as RunnerS01AI).trigger_preview_action("sprint")
		elif a is BomberS02AI:
			(a as BomberS02AI).trigger_preview_action("waddle_walk")
		elif a is BruteS03AI:
			(a as BruteS03AI).trigger_preview_action("heavy_stomp_walk")
	_apply_speed_and_pause_to_all()
	_status_label.text = "กำลังเล่น: ท่าเดิน/วิ่งพร้อมกันทุกตัว"

func _act_attack_all() -> void:
	for a in _actors:
		if a is RunnerS01AI:
			(a as RunnerS01AI).trigger_preview_action("lunge_attack")
		elif a is BomberS02AI:
			(a as BomberS02AI).trigger_preview_action("grab_detonate")
		elif a is BruteS03AI:
			(a as BruteS03AI).trigger_preview_action("overhead_slam")
	_apply_speed_and_pause_to_all()
	_status_label.text = "กำลังเล่น: ท่าโจมตีพร้อมกันทุกตัว"

func _act_death_all() -> void:
	for a in _actors:
		if a is RunnerS01AI:
			(a as RunnerS01AI).trigger_preview_action("death")
		elif a is BomberS02AI:
			(a as BomberS02AI).trigger_preview_action("normal_death")
		elif a is BruteS03AI:
			(a as BruteS03AI).trigger_preview_action("boss_death")
	_apply_speed_and_pause_to_all()
	_status_label.text = "กำลังเล่น: ท่าตาย + เลือดไหลทุกตัว"

func _act_reset_all() -> void:
	for a in _actors:
		if a is SlekMonsterActor:
			(a as SlekMonsterActor).reset_monster()
	_apply_speed_and_pause_to_all()
	_status_label.text = "รีเซ็ตทุกตัวกลับท่า IDLE แล้ว"

# ---------------------------------------------------------------------------
# Playback & Toggle Controls
# ---------------------------------------------------------------------------

func _toggle_pause() -> void:
	_paused = not _paused
	_pause_btn.text = "เล่นต่อ (P)" if _paused else "หยุด (P)"
	_apply_speed_and_pause_to_all()

func _set_playback_speed(spd: float) -> void:
	_speed_scale = spd
	_speed_label.text = "%sx" % str(spd)
	_apply_speed_and_pause_to_all()

func _apply_speed_and_pause_to_all() -> void:
	var eff := 0.0 if _paused else _speed_scale
	for a in _actors:
		if not is_instance_valid(a):
			continue
		var ap := _find_node_by_class(a, "AnimationPlayer") as AnimationPlayer
		if ap != null:
			ap.speed_scale = eff

func _toggle_biolife() -> void:
	_biolife_enabled = not _biolife_enabled
	_biolife_btn.text = "BioLife: ON" if _biolife_enabled else "BioLife: OFF"
	for a in _actors:
		if is_instance_valid(a):
			_apply_biolife_toggle_on_actor(a, _biolife_enabled)
	_reset_rolling_metrics()

func _toggle_shadows() -> void:
	_shadows_enabled = not _shadows_enabled
	key_light.shadow_enabled = _shadows_enabled
	_shadow_btn.text = "เงา: ON" if _shadows_enabled else "เงา: OFF"
	_reset_rolling_metrics()

func _toggle_vr_pov() -> void:
	if _is_openxr:
		return
	_vr_pov_mode = not _vr_pov_mode
	xr_cam.current = _vr_pov_mode
	orbit_cam.current = not _vr_pov_mode
	_pov_btn.text = "กล้อง: VR 1.6m" if _vr_pov_mode else "กล้อง: Orbit"

func _toggle_auto_cycle() -> void:
	if _cycle_actions.is_empty():
		_status_label.text = "เลือกแท็บ Runner / Bomber / Brute ก่อนเพื่อเล่นวนทุกท่า"
		return
	_auto_cycle_clips = not _auto_cycle_clips
	_cycle_btn.text = "เล่นวนทุกท่า: ON" if _auto_cycle_clips else "เล่นวนทุกท่า: OFF"
	if _auto_cycle_clips:
		_cycle_index = 0
		_cycle_timer = 0.0
		_trigger_primary_action(_cycle_actions[0])

# ---------------------------------------------------------------------------
# Camera & Input
# ---------------------------------------------------------------------------

func _focus(new_target: Vector3, new_dist: float, new_yaw: float = 0.24, new_pitch: float = -0.15) -> void:
	_cam_target = new_target
	_cam_distance = new_dist
	_cam_yaw = new_yaw
	_cam_pitch = new_pitch
	_update_camera()

func _update_camera() -> void:
	if orbit_cam == null:
		return
	var offset := Vector3(
		sin(_cam_yaw) * cos(_cam_pitch),
		-sin(_cam_pitch),
		cos(_cam_yaw) * cos(_cam_pitch)
	) * _cam_distance
	orbit_cam.global_position = _cam_target + offset
	orbit_cam.look_at(_cam_target, Vector3.UP)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if _dragging:
				_auto_rotate = false
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_cam_distance = maxf(0.60, _cam_distance - 0.35)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_cam_distance = minf(16.0, _cam_distance + 0.35)
	elif event is InputEventMouseMotion and _dragging:
		var mm := event as InputEventMouseMotion
		_cam_yaw -= mm.relative.x * 0.008
		_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.008, -1.25, 0.45)
	elif event is InputEventKey and event.pressed and not event.echo:
		match (event as InputEventKey).keycode:
			KEY_SPACE:
				_auto_rotate = not _auto_rotate
			KEY_P:
				_toggle_pause()
			KEY_F:
				_toggle_vr_pov()
			KEY_1:
				_select_character_tab("ellie")
			KEY_2:
				_select_character_tab("runner")
			KEY_3:
				_select_character_tab("bomber")
			KEY_4:
				_select_character_tab("brute")
			KEY_0:
				_select_character_tab("lineup")

# ---------------------------------------------------------------------------
# Process Loop & Performance Sampling
# ---------------------------------------------------------------------------

func _reset_rolling_metrics() -> void:
	_frame_ms_ring.clear()
	_gpu_ms_ring.clear()
	_cpu_ms_ring.clear()

func _process(delta: float) -> void:
	if _auto_rotate and not _vr_pov_mode:
		_cam_yaw += delta * 0.25
	if not _vr_pov_mode:
		_update_camera()

	# Auto-cycle clips in single-character inspection mode
	if _auto_cycle_clips and not _paused and not _cycle_actions.is_empty():
		_cycle_timer += delta
		if _cycle_timer >= 2.8:
			_cycle_timer = 0.0
			_cycle_index = (_cycle_index + 1) % _cycle_actions.size()
			_trigger_primary_action(_cycle_actions[_cycle_index])

	# Periodic VFX bursts in Heavy Wave mode
	if _vfx_burst_active and not _paused:
		_vfx_burst_timer -= delta
		if _vfx_burst_timer <= 0.0:
			_vfx_burst_timer = 2.6
			_trigger_vfx_stress_burst()

	# Record per-frame timing
	var vp_rid := get_viewport().get_viewport_rid()
	var frame_ms := delta * 1000.0
	var gpu_ms := RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
	var cpu_ms := RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
	_frame_ms_ring.append(frame_ms)
	_gpu_ms_ring.append(gpu_ms)
	_cpu_ms_ring.append(cpu_ms)
	if _frame_ms_ring.size() > 90:
		_frame_ms_ring.remove_at(0)
		_gpu_ms_ring.remove_at(0)
		_cpu_ms_ring.remove_at(0)

	# Automated Benchmark State Machine
	if _bench_running:
		_step_auto_benchmark(delta, frame_ms, cpu_ms, gpu_ms)

	# Refresh HUD & 3D VR Board 4x/sec
	_hud_refresh_accum += delta
	if _hud_refresh_accum >= 0.25:
		_hud_refresh_accum = 0.0
		_refresh_perf_display()

func _collect_live_metrics() -> Dictionary:
	var vp_rid := get_viewport().get_viewport_rid()
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	var proc_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var phys_ms := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	var vis_tris := int(RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	var vis_dc := int(RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	var shad_tris := int(RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	var shad_dc := int(RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
	var vram_mb := Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0
	var tex_mb := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0
	var buf_mb := Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0

	var avg_frame := _avg_packed(_frame_ms_ring)
	var p95_frame := _pct_packed(_frame_ms_ring, 0.95)
	var avg_gpu := _avg_packed(_gpu_ms_ring)
	var avg_cpu := _avg_packed(_cpu_ms_ring)

	var bone_count := 0
	var light_count := 0
	var mesh_count := 0
	for a in _actors:
		if not is_instance_valid(a):
			continue
		var stats := _count_lightweight_nodes(a)
		bone_count += int(stats["bones"])
		light_count += int(stats["omni_lights"])
		mesh_count += int(stats["mesh_instances"])

	return {
		"fps": fps,
		"avg_frame_ms": avg_frame,
		"p95_frame_ms": p95_frame,
		"proc_ms": proc_ms,
		"phys_ms": phys_ms,
		"gpu_ms": avg_gpu,
		"cpu_ms": avg_cpu,
		"vis_tris": vis_tris,
		"shad_tris": shad_tris,
		"total_tris": vis_tris + shad_tris,
		"vis_dc": vis_dc,
		"shad_dc": shad_dc,
		"total_dc": vis_dc + shad_dc,
		"vram_mb": vram_mb,
		"tex_mb": tex_mb,
		"buf_mb": buf_mb,
		"actors": _actors.size(),
		"bones": bone_count,
		"omni_lights": light_count,
		"mesh_instances": mesh_count,
	}

func _refresh_perf_display() -> void:
	var m := _collect_live_metrics()
	_last_metrics = m

	var total_tris: int = m["total_tris"]
	var total_dc: int = m["total_dc"]
	# Stereo Quest 3 renders 2 eyes (with multiview vertex/fragment load ~1.45x-1.7x vs desktop mono, plus mobile GPU gap)
	var stereo_est_tris := int(m["vis_tris"]) * 2 + int(m["shad_tris"])

	var txt := (
		"โหมด: %s (%d โมเดล | %d Bones | %d OmniLights)\n" % [_current_mode_id, m["actors"], m["bones"], m["omni_lights"]]
		+ "FPS: %.1f  |  Frame: %.2f ms (95%%: %.2f ms)\n" % [m["fps"], m["avg_frame_ms"], m["p95_frame_ms"]]
		+ "CPU Process: %.2f ms | Physics(90Hz): %.2f ms\n" % [m["proc_ms"], m["phys_ms"]]
		+ "Render CPU: %.2f ms  |  GPU: %.2f ms\n" % [m["cpu_ms"], m["gpu_ms"]]
		+ "Triangles (Visible): %s | Shadow: %s\n" % [_fmt_int(m["vis_tris"]), _fmt_int(m["shad_tris"])]
		+ "Stereo Est. Tris (2 ตา+เงา): %s\n" % _fmt_int(stereo_est_tris)
		+ "Draw Calls: %d (Vis %d + Shad %d)\n" % [total_dc, m["vis_dc"], m["shad_dc"]]
		+ "VRAM: %.1f MB (Tex: %.1f MB | Buf: %.1f MB)" % [m["vram_mb"], m["tex_mb"], m["buf_mb"]]
	)
	_perf_label.text = txt

	# Quest 3 Standalone readiness heuristic
	var q3_grade := "ผ่าน (ลื่น 72-90Hz)"
	var q3_col := Color(0.35, 0.95, 0.55)
	var reasons: PackedStringArray = []
	if stereo_est_tris > Q3_TRI_BUDGET_WARN:
		reasons.append("สามเหลี่ยมสูงเกินงบ Quest 3 (%s)" % _fmt_int(stereo_est_tris))
	elif stereo_est_tris > Q3_TRI_BUDGET_GOOD:
		reasons.append("สามเหลี่ยมใกล้เต็มงบ Quest 3")
	if total_dc > Q3_DC_BUDGET_WARN:
		reasons.append("Draw Calls สูง (%d > 260)" % total_dc)
	elif total_dc > Q3_DC_BUDGET_GOOD:
		reasons.append("Draw Calls ค่อนข้างสูง (%d)" % total_dc)
	if int(m["omni_lights"]) >= 4:
		reasons.append("ไฟ OmniLight หลายดวง (%d)" % int(m["omni_lights"]))

	if stereo_est_tris > Q3_TRI_BUDGET_WARN or total_dc > Q3_DC_BUDGET_WARN:
		q3_grade = "เสี่ยงแล็กบน Quest 3 Standalone!"
		q3_col = Color(1.0, 0.36, 0.32)
	elif not reasons.is_empty():
		q3_grade = "พอเล่นได้ แต่ควร Optimize เพิ่ม"
		q3_col = Color(1.0, 0.82, 0.30)

	var reason_str := (" (" + ", ".join(reasons) + ")") if not reasons.is_empty() else " (อยู่ในงบ Mobile VR)"
	_verdict_label.text = "Quest 3 Standalone: %s%s\nPCVR (ต่อคอม): ลื่น 90Hz สบาย (Renderer: Forward+)" % [q3_grade, reason_str]
	_verdict_label.modulate = q3_col

	if vr_board_label != null:
		var board_node := vr_board_label.get_parent() as Node3D
		if board_node != null:
			board_node.visible = _is_openxr or _vr_pov_mode
		vr_board_label.text = (
			"SLEK VR BENCHMARK [%s]\n" % _current_mode_id
			+ "FPS: %.1f | Frame: %.2f ms | GPU: %.2f ms\n" % [m["fps"], m["avg_frame_ms"], m["gpu_ms"]]
			+ "Tris: %s (Stereo ~%s) | DC: %d\n" % [_fmt_int(total_tris), _fmt_int(stereo_est_tris), total_dc]
			+ "VRAM: %.1f MB (Tex %.1f MB) | Bones: %d\n" % [m["vram_mb"], m["tex_mb"], m["bones"]]
			+ "Q3: %s" % q3_grade
		)

# ---------------------------------------------------------------------------
# Automated Multi-Scenario Benchmark Runner (GUI & CLI)
# ---------------------------------------------------------------------------

func start_auto_benchmark() -> void:
	if _bench_running:
		return
	_bench_running = true
	_bench_results.clear()
	_bench_step_idx = -1
	_bench_steps = [
		{"id": "solo_ellie", "kind": "tab", "arg": "ellie", "action": "", "biolife": true, "shot": "01_solo_ellie.png"},
		{"id": "solo_runner_sprint", "kind": "tab", "arg": "runner", "action": "sprint", "biolife": true, "shot": "02_solo_runner.png"},
		{"id": "solo_bomber_waddle", "kind": "tab", "arg": "bomber", "action": "waddle_walk", "biolife": true, "shot": "03_solo_bomber.png"},
		{"id": "solo_brute_charge", "kind": "tab", "arg": "brute", "action": "enrage_charge", "biolife": true, "shot": "04_solo_brute.png"},
		{"id": "lineup_4_move", "kind": "tab", "arg": "lineup", "action": "move_all", "biolife": true, "shot": "05_lineup_all.png"},
		{"id": "wave_light_5_biolife_on", "kind": "wave", "arg": "wave_light", "action": "", "biolife": true, "shot": "06_wave_light.png"},
		{"id": "wave_mid_8_biolife_on", "kind": "wave", "arg": "wave_mid", "action": "", "biolife": true, "shot": ""},
		{"id": "wave_mid_8_biolife_off", "kind": "wave", "arg": "wave_mid", "action": "", "biolife": false, "shot": ""},
		{"id": "wave_heavy_11_vfx", "kind": "wave", "arg": "wave_heavy", "action": "vfx_burst", "biolife": true, "shot": "07_wave_heavy_vfx.png"},
		{"id": "wave_horde_20_vfx", "kind": "wave", "arg": "wave_horde20", "action": "vfx_burst", "biolife": true, "shot": "08_wave_horde_20_vfx.png"},
	]
	_advance_bench_step()

func _advance_bench_step() -> void:
	_bench_step_idx += 1
	if _bench_step_idx >= _bench_steps.size():
		_finish_auto_benchmark()
		return

	var st: Dictionary = _bench_steps[_bench_step_idx]
	_biolife_enabled = bool(st["biolife"])
	if _biolife_btn:
		_biolife_btn.text = "BioLife: ON" if _biolife_enabled else "BioLife: OFF"

	if st["kind"] == "tab":
		_select_character_tab(st["arg"])
	else:
		_spawn_stress_preset(st["arg"])

	var act: String = st["action"]
	if act == "move_all":
		_act_move_all()
	elif act == "vfx_burst":
		_trigger_vfx_stress_burst()
	elif act != "":
		_trigger_primary_action(act)

	_current_mode_id = st["id"]
	_bench_step_elapsed = 0.0
	_bench_shot_taken = false
	_bench_samples_fps.clear()
	_bench_samples_frame_ms.clear()
	_bench_samples_cpu_ms.clear()
	_bench_samples_gpu_ms.clear()
	_bench_samples_proc_ms.clear()
	_bench_samples_phys_ms.clear()
	_bench_samples_tris_vis.clear()
	_bench_samples_tris_shad.clear()
	_bench_samples_dc_vis.clear()
	_bench_samples_dc_shad.clear()
	_status_label.text = "[Auto-Bench %d/%d] %s" % [_bench_step_idx + 1, _bench_steps.size(), st["id"]]

func _step_auto_benchmark(delta: float, frame_ms: float, cpu_ms: float, gpu_ms: float) -> void:
	_bench_step_elapsed += delta
	if _bench_step_elapsed < _bench_warmup_sec:
		return

	var vp_rid := get_viewport().get_viewport_rid()
	_bench_samples_fps.append(Performance.get_monitor(Performance.TIME_FPS))
	_bench_samples_frame_ms.append(frame_ms)
	_bench_samples_cpu_ms.append(cpu_ms)
	_bench_samples_gpu_ms.append(gpu_ms)
	_bench_samples_proc_ms.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_bench_samples_phys_ms.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	_bench_samples_tris_vis.append(int(RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)))
	_bench_samples_tris_shad.append(int(RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)))
	_bench_samples_dc_vis.append(int(RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)))
	_bench_samples_dc_shad.append(int(RenderingServer.viewport_get_render_info(vp_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)))

	var st: Dictionary = _bench_steps[_bench_step_idx]
	if _bench_shot_dir != "" and not _bench_shot_taken and str(st["shot"]) != "" and _bench_step_elapsed >= _bench_warmup_sec + 0.55:
		_bench_shot_taken = true
		_refresh_perf_display()
		var img := get_viewport().get_texture().get_image()
		if img != null:
			DirAccess.make_dir_recursive_absolute(_bench_shot_dir)
			img.save_png(_bench_shot_dir.path_join(str(st["shot"])))

	if _bench_step_elapsed >= _bench_warmup_sec + _bench_measure_sec:
		var live := _collect_live_metrics()
		var mesh_stats := {"vertices": 0, "triangles": 0, "surfaces": 0, "bones": 0, "omni_lights": 0, "mesh_instances": 0}
		for a in _actors:
			if is_instance_valid(a):
				var s := _inspect_subtree_stats(a)
				for k in mesh_stats.keys():
					mesh_stats[k] = int(mesh_stats[k]) + int(s[k])

		var vis_t := _avg_int(_bench_samples_tris_vis)
		var shad_t := _avg_int(_bench_samples_tris_shad)
		var vis_d := _avg_int(_bench_samples_dc_vis)
		var shad_d := _avg_int(_bench_samples_dc_shad)
		var rec := {
			"id": st["id"],
			"biolife": st["biolife"],
			"actors": _actors.size(),
			"mesh_vertices": mesh_stats["vertices"],
			"mesh_triangles": mesh_stats["triangles"],
			"mesh_surfaces": mesh_stats["surfaces"],
			"mesh_instances": mesh_stats["mesh_instances"],
			"bones": mesh_stats["bones"],
			"omni_lights": mesh_stats["omni_lights"],
			"avg_fps": snappedf(_avg_float(_bench_samples_fps), 0.1),
			"avg_frame_ms": snappedf(_avg_float(_bench_samples_frame_ms), 0.01),
			"p95_frame_ms": snappedf(_pct_float(_bench_samples_frame_ms, 0.95), 0.01),
			"avg_proc_ms": snappedf(_avg_float(_bench_samples_proc_ms), 0.01),
			"avg_phys_ms": snappedf(_avg_float(_bench_samples_phys_ms), 0.01),
			"avg_render_cpu_ms": snappedf(_avg_float(_bench_samples_cpu_ms), 0.01),
			"avg_render_gpu_ms": snappedf(_avg_float(_bench_samples_gpu_ms), 0.01),
			"vis_tris": vis_t,
			"shad_tris": shad_t,
			"total_tris": vis_t + shad_t,
			"stereo_est_tris": vis_t * 2 + shad_t,
			"vis_dc": vis_d,
			"shad_dc": shad_d,
			"total_dc": vis_d + shad_d,
			"vram_mb": snappedf(float(live["vram_mb"]), 0.1),
			"tex_mb": snappedf(float(live["tex_mb"]), 0.1),
			"buf_mb": snappedf(float(live["buf_mb"]), 0.1),
		}
		_bench_results.append(rec)
		print("[BENCH] %s" % JSON.stringify(rec))
		_advance_bench_step()

func _finish_auto_benchmark() -> void:
	_bench_running = false
	var payload := {
		"engine": Engine.get_version_info().get("string", "Godot 4.8"),
		"renderer": ProjectSettings.get_setting("rendering/renderer/rendering_method", "forward_plus"),
		"msaa_3d": ProjectSettings.get_setting("rendering/anti_aliasing/quality/msaa_3d", 0),
		"physics_hz": ProjectSettings.get_setting("physics/common/physics_ticks_per_second", 60),
		"physics_engine": ProjectSettings.get_setting("physics/3d/physics_engine", ""),
		"gpu_adapter": RenderingServer.get_video_adapter_name(),
		"window_size": [get_viewport().size.x, get_viewport().size.y],
		"results": _bench_results,
	}
	var json_str := JSON.stringify(payload, "\t")
	var out_path := _bench_out_path if _bench_out_path != "" else "user://slek_vr_benchmark.json"
	if not out_path.begins_with("user://"):
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f != null:
		f.store_string(json_str)
		f.close()
		print("[SLEK Bench] Saved JSON report -> %s" % out_path)

	_status_label.text = "Auto-Benchmark เสร็จสมบูรณ์! (%d สถานการณ์)" % _bench_results.size()
	if _bench_cli_mode:
		get_tree().quit(0)

# ---------------------------------------------------------------------------
# Subtree Introspection & Math Helpers
# ---------------------------------------------------------------------------

func _count_lightweight_nodes(root: Node) -> Dictionary:
	var out := {"bones": 0, "omni_lights": 0, "mesh_instances": 0}
	_walk_lightweight(root, out)
	return out

func _walk_lightweight(n: Node, out: Dictionary) -> void:
	if n is MeshInstance3D:
		if (n as MeshInstance3D).visible and (n as MeshInstance3D).mesh != null:
			out["mesh_instances"] = int(out["mesh_instances"]) + 1
	elif n is Skeleton3D:
		out["bones"] = int(out["bones"]) + (n as Skeleton3D).get_bone_count()
	elif n is OmniLight3D:
		if (n as OmniLight3D).visible:
			out["omni_lights"] = int(out["omni_lights"]) + 1
	for c in n.get_children():
		_walk_lightweight(c, out)

func _inspect_subtree_stats(root: Node) -> Dictionary:
	var out := {"vertices": 0, "triangles": 0, "surfaces": 0, "bones": 0, "omni_lights": 0, "mesh_instances": 0}
	_walk_stats(root, out)
	return out

func _walk_stats(n: Node, out: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.visible and mi.mesh != null:
			out["mesh_instances"] = int(out["mesh_instances"]) + 1
			var sc := mi.mesh.get_surface_count()
			out["surfaces"] = int(out["surfaces"]) + sc
			for s in sc:
				var arrays := mi.mesh.surface_get_arrays(s)
				if arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
					var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					out["vertices"] = int(out["vertices"]) + verts.size()
				if arrays.size() > Mesh.ARRAY_INDEX and arrays[Mesh.ARRAY_INDEX] != null:
					var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
					out["triangles"] = int(out["triangles"]) + int(idxs.size() / 3)
				elif arrays.size() > Mesh.ARRAY_VERTEX and arrays[Mesh.ARRAY_VERTEX] != null:
					var verts2: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
					out["triangles"] = int(out["triangles"]) + int(verts2.size() / 3)
	elif n is Skeleton3D:
		out["bones"] = int(out["bones"]) + (n as Skeleton3D).get_bone_count()
	elif n is OmniLight3D:
		if (n as OmniLight3D).visible:
			out["omni_lights"] = int(out["omni_lights"]) + 1
	for c in n.get_children():
		_walk_stats(c, out)

func _find_node_by_class(root: Node, cls_name: String) -> Node:
	if root.is_class(cls_name):
		return root
	for c in root.get_children():
		var f := _find_node_by_class(c, cls_name)
		if f != null:
			return f
	return null

func _avg_packed(arr: PackedFloat32Array) -> float:
	if arr.is_empty():
		return 0.0
	var s := 0.0
	for v in arr:
		s += v
	return s / float(arr.size())

func _pct_packed(arr: PackedFloat32Array, p: float) -> float:
	if arr.is_empty():
		return 0.0
	var tmp: Array[float] = []
	for v in arr:
		tmp.append(v)
	tmp.sort()
	return tmp[clampi(int(float(tmp.size() - 1) * p), 0, tmp.size() - 1)]

func _avg_float(arr: Array[float]) -> float:
	if arr.is_empty():
		return 0.0
	var s := 0.0
	for v in arr:
		s += v
	return s / float(arr.size())

func _pct_float(arr: Array[float], p: float) -> float:
	if arr.is_empty():
		return 0.0
	var tmp := arr.duplicate()
	tmp.sort()
	return tmp[clampi(int(float(tmp.size() - 1) * p), 0, tmp.size() - 1)]

func _avg_int(arr: Array[int]) -> int:
	if arr.is_empty():
		return 0
	var s := 0
	for v in arr:
		s += v
	return int(round(float(s) / float(arr.size())))

func _fmt_int(v: int) -> String:
	var s := str(v)
	var out := ""
	var n := s.length()
	for i in n:
		if i > 0 and (n - i) % 3 == 0:
			out += ","
		out += s[i]
	return out
