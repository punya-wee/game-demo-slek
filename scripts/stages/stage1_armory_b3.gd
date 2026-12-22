extends Node3D
class_name Stage1ArmoryB3

## STAGE 1: ARES STATION — B3 SECURITY ARMORY (Dedicated Story & Combat Stage).
## Features:
## 1. Professional 6-Shot VR-Comfort-Safe Cinematic Opening Cutscene:
##      - SHOT 1 (CAM-01A): Bio-Containment Lab B3 Wide — Calm Day 142, Dr. Ellie typing at dual-monitor console
##      - SHOT 2 (CAM-01B): Bio-Lab Breach — Sudden blackout, spinning red strobe, BOTH cryo-pods SHATTER in glass
##                          shards + green cryo-mist + sparks! Runner S-01 leaps down, Bomber S-02 lumbers forward!
##      - SHOT 3 (CAM-02):  Red Corridor Chase — Dr. Ellie actively sprinting (animated limbs & head glances!) with
##                          Runner S-01 & towering Brute S-03 charging out of the red-lit steel corridor!
##      - SHOT 4 (CAM-03A): Armory B3 Blast Door Slam — Dr. Ellie bursts in, slams the wall lockdown panel, heavy
##                          B3-LAB blast doors slam shut in front of a lunging Runner S-01 as sparks fly!
##      - SHOT 5 (CAM-03B): Right Air Vent Breach Tease — Glowing eyes, metallic screech & green vapor inside vent!
##      - SHOT 6 (CAM-03C): Armory B3 Overhead Hero Cam — Dr. Ellie panting on cyan pad, checking Holographic
##                          Wristwatch & turning toward M9-ARES pistol -> seamless fade into 1st-person VR!
##    * Desktop: crisp static CCTV cameras with REC viewfinder HUD (zero camera shake/fly = zero motion sickness).
##    * Meta Quest 3 OpenXR: projects live CCTV SubViewport onto a framed 2.4m x 1.35m Holo-Theater Screen!
##    * 100% skippable at any instant via [Enter] / [N] / VR [B] / HUD button; diorama freed on gameplay start!
## 2. Bulletproof Stage 1 3-Wave Defense Gameplay (Option D Hex-Arch Mars Vault):
##      - Self-healing Wave 1 -> Wave 2 -> Wave 3 -> Stage 1 Clear Victory progression
##      - All 3 Ares weapons mounted cleanly on Left 2-Tier Rack + Medkit on Right Supply Cube
##      - Soft eye-comfortable VR-safe Death Screen + Retry Wave / Replay Cutscene / Return to Tutorial

const SfxSynthScript := preload("res://scripts/audio/sfx_synth.gd")
const ArmoryBuilderScript := preload("res://scripts/env/armory_b3_builder.gd")
const XRPlayerRigScript := preload("res://scripts/xr/xr_player_rig.gd")
const SlekWeaponScript := preload("res://scripts/interactables/slek_weapon_3d.gd")
const AmmoMagScript := preload("res://scripts/interactables/ammo_mag.gd")
const MedkitScript := preload("res://scripts/interactables/medkit_and_core.gd")
const EllieCutsceneRigScript := preload("res://scripts/cutscene/dr_ellie_cutscene_rig.gd")

const RUNNER_SCENE := preload("res://scenes/entities/runner_s01.tscn")
const BOMBER_SCENE := preload("res://scenes/entities/spitter_s02.tscn")
const BRUTE_SCENE := preload("res://scenes/entities/brute_s03.tscn")
const TUTORIAL_SCENE_PATH := "res://scenes/armory_b3_tutorial.tscn"

enum StageState {
	OPENING_CUTSCENE,
	PREPARE_ARMUP,
	COMBAT_WAVES,
	DEATH_CUTSCENE,
	GAME_OVER,
	VICTORY,
}

var sfx: SfxSynth
var armory: ArmoryB3Builder
var player_rig: XRPlayerRig
var pistol: SlekWeapon3D
var shotgun: SlekWeapon3D
var rifle: SlekWeapon3D
var weapons: Array[SlekWeapon3D] = []
var spare_mag: AmmoMag3D
var medkit: Node3D
var monsters_root: Node3D
var popups_root: Node3D

# 7-Shot Blockbuster Opening Cutscene Diorama, Actors & Static VR-Safe Cameras (100% freed when gameplay starts!)
var _cutscene_root: Node3D
var _cam_00_institute_overview: Camera3D
var _cam_01a_lab_wide: Camera3D
var _cam_01b_lab_breach: Camera3D
var _cam_02_corridor: Camera3D
var _cam_03a_door_slam: Camera3D
var _cam_03b_vent_tease: Camera3D
var _cam_03c_armory_hero: Camera3D
var _vr_theater_screen: MeshInstance3D
var _vr_theater_vp: SubViewport

var _cutscene_ellie: Node3D
var _cutscene_pod_glasses: Array[MeshInstance3D] = []
var _cutscene_pod_bubbles: Array[CPUParticles3D] = []
var _cutscene_titan_glass: MeshInstance3D
var _cutscene_titan_bubbles: CPUParticles3D
var _cutscene_pod_ring_mat: StandardMaterial3D
var _cutscene_titan_ring_mat: StandardMaterial3D
var _cutscene_mon_l_mat: StandardMaterial3D
var _cutscene_mon_r_mat: StandardMaterial3D
var _cutscene_mon_bar_mat: StandardMaterial3D
var _cutscene_mon_lbl: Label3D
var _cutscene_side_mon_lbl: Label3D
var _cutscene_lab_light: OmniLight3D
var _cutscene_lab_fill: OmniLight3D
var _cutscene_lab_red: OmniLight3D
var _cutscene_lab_red_2: OmniLight3D
var _cutscene_lab_spot_desk: SpotLight3D
var _cutscene_lab_spot_pods: SpotLight3D
var _cutscene_lab_spot_titan: SpotLight3D
var _cutscene_lab_exit_light: OmniLight3D
var _cutscene_lab_exit_l: StaticBody3D
var _cutscene_lab_exit_r: StaticBody3D
var _cutscene_lab_exit_strip_mat: StandardMaterial3D
var _cutscene_vest_red_mat: StandardMaterial3D
var _cutscene_lab_neon_mat: StandardMaterial3D
var _cutscene_crane_trolley: Node3D
var _cutscene_vent_eyes: Node3D
var _cutscene_monsters: Array[SlekMonsterActor] = []
var _cutscene_tweens: Array[Tween] = []

var state: StageState = StageState.OPENING_CUTSCENE
var _state_timer: float = 0.0
var _cutscene_shot: int = 0
var _cutscene_clock_sec: float = 0.0
var _cutscene_red_pulse_active: bool = false
var _audit_mode: bool = false
var _audit_bone_anomalies: int = 0
var _audit_max_head_yaw: float = 0.0
var _audit_max_head_pitch: float = 0.0
var _audit_max_head_roll: float = 0.0
var _audit_max_head_dps: float = 0.0
var _audit_max_body_dps: float = 0.0
var _audit_prev_head_euler: Vector3 = Vector3.ZERO
var _audit_prev_body_yaw: float = 0.0
var _audit_prev_shot: int = -1
var _audit_has_prev_bone: bool = false
var _audit_skip_vel_frames: int = 0
var _audit_prev_delta: float = 0.016
var _current_wave: int = 0
var _wave_enemies_left: int = 0
var _wave_intermission: float = 0.0
var _wave_spawn_grace: float = 0.0
var _total_kills: int = 0
var _death_stage: int = 0
var _xr_b_was_down: bool = false
var _xr_a_was_down: bool = false

# Cinematic CCTV Overlay + Clean Player HUD
var _font: Font
var _font_3d_msdf: Font
var _hud_layer: CanvasLayer
var _fade_rect: ColorRect
var _cctv_overlay: Control
var _cctv_rec_dot: Label
var _cctv_cam_lbl: Label
var _cctv_time_lbl: Label
var _cctv_speaker_lbl: Label
var _cctv_sub_lbl: Label
var _cctv_progress_bar: ColorRect
var _cctv_skip_btn: Button

var _player_hud_card: PanelContainer
var _badge_lbl: Label
var _progress_lbl: Label
var _title_lbl: Label
var _body_lbl: Label
var _watch_btn: Button
var _crouch_btn: Button

var _death_overlay: Control
var _death_bg: ColorRect
var _death_sub_lbl: Label
var _death_card: PanelContainer
var _death_stats_lbl: Label

var _victory_card: PanelContainer
var _victory_stats_lbl: Label


func _ready() -> void:
	_font = load("res://resources/thai_font.tres") as Font
	_font_3d_msdf = load("res://resources/thai_font_3d_msdf.tres") as Font

	sfx = SfxSynthScript.new()
	sfx.name = "Stage1SFX"
	add_child(sfx)

	armory = ArmoryBuilderScript.new()
	armory.name = "ArmoryB3Vault"
	add_child(armory)

	player_rig = XRPlayerRigScript.new()
	player_rig.name = "XRPlayerRig"
	player_rig.sfx = sfx
	add_child(player_rig)
	player_rig._head_pitch = -0.05
	player_rig.player_died.connect(_on_player_died)
	player_rig.crouch_state_changed.connect(_on_crouch_state_changed)
	if player_rig.left_hand != null and player_rig.left_hand.trail != null:
		player_rig.left_hand.trail.set_trails_enabled(false)
	if player_rig.right_hand != null and player_rig.right_hand.trail != null:
		player_rig.right_hand.trail.set_trails_enabled(false)

	monsters_root = Node3D.new()
	monsters_root.name = "ActiveMonsters"
	add_child(monsters_root)

	popups_root = Node3D.new()
	popups_root.name = "DamagePopups"
	add_child(popups_root)

	_build_arsenal_and_props()
	_build_hud_and_overlays()
	_start_opening_cutscene()
	_check_cli_audit()


func _build_arsenal_and_props() -> void:
	var props := Node3D.new()
	props.name = "Stage1Props"
	add_child(props)

	pistol = SlekWeaponScript.new()
	pistol.name = "Pistol_M9_ARES"
	pistol.weapon_type = SlekWeaponScript.WeaponType.PISTOL
	pistol.sfx = sfx
	pistol.holster_node = player_rig.right_holster
	pistol.ammo_pouch_node = player_rig.left_ammo_pouch
	props.add_child(pistol)
	pistol.set_home_transform(armory.pistol_mount.global_transform)

	shotgun = SlekWeaponScript.new()
	shotgun.name = "Shotgun_SG12"
	shotgun.weapon_type = SlekWeaponScript.WeaponType.SHOTGUN
	shotgun.sfx = sfx
	shotgun.holster_node = player_rig.right_holster
	shotgun.ammo_pouch_node = player_rig.left_ammo_pouch
	props.add_child(shotgun)
	shotgun.set_home_transform(armory.shotgun_mount.global_transform)

	rifle = SlekWeaponScript.new()
	rifle.name = "Rifle_AR47"
	rifle.weapon_type = SlekWeaponScript.WeaponType.ASSAULT_RIFLE
	rifle.sfx = sfx
	rifle.holster_node = player_rig.right_holster
	rifle.ammo_pouch_node = player_rig.left_ammo_pouch
	props.add_child(rifle)
	rifle.set_home_transform(armory.rifle_mount.global_transform)

	weapons = [pistol, shotgun, rifle]
	for w in weapons:
		w.weapon_grabbed.connect(_on_weapon_grabbed)
		w.shot_impacted.connect(_on_weapon_shot_impacted)

	spare_mag = AmmoMagScript.new()
	spare_mag.name = "SpareMagazine"
	spare_mag.start_docked = true
	spare_mag.pistol_ref = pistol
	spare_mag.weapon_refs = [pistol, shotgun, rifle]
	props.add_child(spare_mag)
	spare_mag.set_home_transform(armory.mag_mount.global_transform)

	medkit = MedkitScript.new()
	medkit.name = "ArmoryMedkit"
	medkit.is_medkit = true
	medkit.start_docked = true
	medkit.sfx = sfx
	medkit.player_rig = player_rig
	props.add_child(medkit)
	medkit.set_home_transform(armory.medkit_mount.global_transform)


func _build_hud_and_overlays() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "Stage1HUD"
	_hud_layer.layer = 20
	add_child(_hud_layer)

	# 1) Professional Cinematic CCTV Cutscene Overlay (Letterbox + Viewfinder Brackets + Live REC + Subtitles!)
	_cctv_overlay = Control.new()
	_cctv_overlay.name = "CCTVCutsceneOverlay"
	_cctv_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cctv_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_cctv_overlay)

	# Subtle Corner Viewfinder Brackets (4 crisp sci-fi security camera corner L-ticks)
	var b_col := Color(0.32, 0.90, 1.0, 0.34)
	_add_rect(_cctv_overlay, 0.0, 0.0, 0.0, 0.0, 26, 68, 56, 70, b_col)
	_add_rect(_cctv_overlay, 0.0, 0.0, 0.0, 0.0, 26, 68, 28, 98, b_col)
	_add_rect(_cctv_overlay, 1.0, 1.0, 0.0, 0.0, -56, 68, -26, 70, b_col)
	_add_rect(_cctv_overlay, 1.0, 1.0, 0.0, 0.0, -28, 68, -26, 98, b_col)
	_add_rect(_cctv_overlay, 0.0, 0.0, 1.0, 1.0, 26, -124, 56, -122, b_col)
	_add_rect(_cctv_overlay, 0.0, 0.0, 1.0, 1.0, 26, -152, 28, -122, b_col)
	_add_rect(_cctv_overlay, 1.0, 1.0, 1.0, 1.0, -56, -124, -26, -122, b_col)
	_add_rect(_cctv_overlay, 1.0, 1.0, 1.0, 1.0, -28, -152, -26, -122, b_col)

	# Top Letterbox Bar
	var top_bar := ColorRect.new()
	top_bar.anchor_left = 0.0
	top_bar.anchor_right = 1.0
	top_bar.anchor_top = 0.0
	top_bar.anchor_bottom = 0.0
	top_bar.offset_bottom = 54
	top_bar.color = Color(0.015, 0.022, 0.036, 0.90)
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cctv_overlay.add_child(top_bar)
	_add_rect(top_bar, 0.0, 1.0, 1.0, 1.0, 0, -1, 0, 0, Color(0.24, 0.82, 1.0, 0.45))

	var top_hbox := HBoxContainer.new()
	top_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	top_hbox.offset_left = 20
	top_hbox.offset_right = -20
	top_hbox.add_theme_constant_override("separation", 10)
	top_bar.add_child(top_hbox)

	_cctv_rec_dot = _mk_lbl("● REC", 15, Color(1.0, 0.30, 0.24))
	_cctv_rec_dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_hbox.add_child(_cctv_rec_dot)

	_cctv_cam_lbl = _mk_lbl("CAM-01A : ห้องทดลองชีวภาพชั้น B3", 15, Color(0.92, 0.96, 1.0))
	_cctv_cam_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cctv_cam_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_hbox.add_child(_cctv_cam_lbl)

	_cctv_time_lbl = _mk_lbl("ARES STATION — DAY 142 | 02:14:05", 13, Color(0.54, 0.88, 1.0))
	_cctv_time_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_hbox.add_child(_cctv_time_lbl)

	_cctv_skip_btn = _mk_btn("ข้ามคัทซีน [Enter / N]", finish_opening_cutscene)
	_cctv_skip_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_hbox.add_child(_cctv_skip_btn)

	# Bottom Letterbox Bar with Speaker Tag + Crisp Subtitles + Sleek Cutscene Progress Bar
	var bot_bar := ColorRect.new()
	bot_bar.anchor_left = 0.0
	bot_bar.anchor_right = 1.0
	bot_bar.anchor_top = 1.0
	bot_bar.anchor_bottom = 1.0
	bot_bar.offset_top = -104
	bot_bar.color = Color(0.015, 0.022, 0.036, 0.92)
	bot_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cctv_overlay.add_child(bot_bar)
	_add_rect(bot_bar, 0.0, 1.0, 0.0, 0.0, 0, 0, 0, 1, Color(0.24, 0.82, 1.0, 0.38))

	var sub_vb := VBoxContainer.new()
	sub_vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	sub_vb.offset_left = 64
	sub_vb.offset_right = -64
	sub_vb.offset_top = 12
	sub_vb.offset_bottom = -12
	sub_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	sub_vb.add_theme_constant_override("separation", 4)
	bot_bar.add_child(sub_vb)

	_cctv_speaker_lbl = _mk_lbl("ดร.เอลลี่ (DR. ELLIE — CHIEF BIO-RESEARCHER)", 13, Color(0.36, 0.94, 1.0))
	_cctv_speaker_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_vb.add_child(_cctv_speaker_lbl)

	_cctv_sub_lbl = _mk_lbl("", 18, Color(0.97, 0.99, 1.0))
	_cctv_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cctv_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	sub_vb.add_child(_cctv_sub_lbl)

	_cctv_progress_bar = ColorRect.new()
	_cctv_progress_bar.anchor_left = 0.0
	_cctv_progress_bar.anchor_right = 0.0
	_cctv_progress_bar.anchor_top = 1.0
	_cctv_progress_bar.anchor_bottom = 1.0
	_cctv_progress_bar.offset_top = -3
	_cctv_progress_bar.color = Color(0.26, 0.92, 1.0, 0.85)
	_cctv_progress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_bar.add_child(_cctv_progress_bar)

	# 2) Clean Player Combat HUD (hidden during Opening Cutscene, auto-grows cleanly with ZERO clipping!)
	_player_hud_card = PanelContainer.new()
	_player_hud_card.name = "Stage1BottomHUDCard"
	_player_hud_card.anchor_left = 0.5
	_player_hud_card.anchor_right = 0.5
	_player_hud_card.anchor_top = 1.0
	_player_hud_card.anchor_bottom = 1.0
	_player_hud_card.offset_left = -500
	_player_hud_card.offset_right = 500
	_player_hud_card.offset_top = -12
	_player_hud_card.offset_bottom = -12
	_player_hud_card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.065, 0.11, 0.86)
	sb.border_color = Color(0.20, 0.80, 0.98, 0.88)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(11)
	_player_hud_card.add_theme_stylebox_override("panel", sb)
	_player_hud_card.mouse_entered.connect(func(): player_rig.ui_hover_blocked = true)
	_player_hud_card.mouse_exited.connect(func(): player_rig.ui_hover_blocked = false)
	_player_hud_card.visible = false
	_hud_layer.add_child(_player_hud_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_player_hud_card.add_child(vb)

	var top_r := HBoxContainer.new()
	top_r.add_theme_constant_override("separation", 10)
	vb.add_child(top_r)
	_badge_lbl = _mk_lbl("ด่านที่ 1 : ห้องเก็บอาวุธชั้น B3 (ดร.เอลลี่)", 13, Color(0.32, 0.94, 1.0))
	_badge_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_r.add_child(_badge_lbl)
	_progress_lbl = _mk_lbl("HP: 100 | คลื่น 1/3", 13, Color(0.45, 0.98, 0.65))
	top_r.add_child(_progress_lbl)

	_title_lbl = _mk_lbl("เตรียมอาวุธให้พร้อม!", 16, Color(1.0, 0.88, 0.42))
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_title_lbl)

	_body_lbl = _mk_lbl("", 13, Color(0.94, 0.97, 1.0))
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_body_lbl)

	var hint := _mk_lbl("[คลิกขวาค้าง] หัน 360° | [คลิกซ้าย] ยิง | [F] หยิบ | [1/2/3] อาวุธ | [R] รีโหลด | [Space/Ctrl] ย่อตัว | [V] นาฬิกา", 11, Color(0.74, 0.84, 0.92))
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(hint)

	var ctrl_r := HBoxContainer.new()
	ctrl_r.add_theme_constant_override("separation", 6)
	ctrl_r.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(ctrl_r)
	_watch_btn = _mk_btn("ดูนาฬิกา [V]", func(): player_rig.toggle_watch_check())
	ctrl_r.add_child(_watch_btn)
	_crouch_btn = _mk_btn("ก้มย่อตัว [Space]", func(): player_rig.toggle_crouch())
	ctrl_r.add_child(_crouch_btn)
	ctrl_r.add_child(_mk_btn("ดูคัทซีนใหม่", replay_stage_from_cutscene))

	# 3) Soft Eye-Comfortable VR-Safe Death Overlay
	_death_overlay = Control.new()
	_death_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_overlay.visible = false
	_hud_layer.add_child(_death_overlay)

	_death_bg = ColorRect.new()
	_death_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_bg.color = Color(0.04, 0.012, 0.016, 0.0)
	_death_overlay.add_child(_death_bg)

	_death_sub_lbl = _mk_lbl("", 19, Color(0.96, 0.86, 0.84))
	_death_sub_lbl.anchor_left = 0.1
	_death_sub_lbl.anchor_right = 0.9
	_death_sub_lbl.anchor_top = 0.74
	_death_sub_lbl.anchor_bottom = 0.86
	_death_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_overlay.add_child(_death_sub_lbl)

	_death_card = PanelContainer.new()
	_death_card.anchor_left = 0.5
	_death_card.anchor_right = 0.5
	_death_card.anchor_top = 0.5
	_death_card.anchor_bottom = 0.5
	_death_card.offset_left = -310
	_death_card.offset_right = 310
	_death_card.offset_top = 0
	_death_card.offset_bottom = 0
	_death_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_death_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.05, 0.035, 0.04, 0.94)
	dsb.border_color = Color(0.62, 0.20, 0.18, 0.90)
	dsb.set_border_width_all(2)
	dsb.set_corner_radius_all(14)
	dsb.set_content_margin_all(20)
	_death_card.add_theme_stylebox_override("panel", dsb)
	_death_card.mouse_entered.connect(func(): player_rig.ui_hover_blocked = true)
	_death_card.mouse_exited.connect(func(): player_rig.ui_hover_blocked = false)
	_death_card.visible = false
	_death_overlay.add_child(_death_card)

	var dvb := VBoxContainer.new()
	dvb.add_theme_constant_override("separation", 11)
	dvb.alignment = BoxContainer.ALIGNMENT_CENTER
	_death_card.add_child(dvb)
	var d_tag := _mk_lbl("[ CRITICAL FLATLINE — ARES STATION B3 ]", 13, Color(0.94, 0.48, 0.42))
	d_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dvb.add_child(d_tag)
	var d_title := _mk_lbl("สัญญาณชีพขาดหาย — ดร.เอลลี่ พลาดท่า", 22, Color(0.96, 0.44, 0.38))
	d_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dvb.add_child(d_title)
	_death_stats_lbl = _mk_lbl("ความคืบหน้า: คลื่น 1 / 3 | กำจัด: 0 ตัว", 14, Color(1.0, 0.86, 0.45))
	_death_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dvb.add_child(_death_stats_lbl)
	var d_btns := HBoxContainer.new()
	d_btns.add_theme_constant_override("separation", 10)
	d_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	dvb.add_child(d_btns)
	var b_retry := _mk_btn("สู้คลื่นที่ 1 ใหม่ [Enter]", retry_stage_combat)
	b_retry.modulate = Color(0.45, 1.0, 0.72)
	d_btns.add_child(b_retry)
	d_btns.add_child(_mk_btn("ดูคัทซีนเปิดเรื่องใหม่", replay_stage_from_cutscene))
	d_btns.add_child(_mk_btn("กลับไปหน้า Tutorial", _return_to_tutorial))

	# 4) Stage 1 Clear Victory Card
	_victory_card = PanelContainer.new()
	_victory_card.anchor_left = 0.5
	_victory_card.anchor_right = 0.5
	_victory_card.anchor_top = 0.5
	_victory_card.anchor_bottom = 0.5
	_victory_card.offset_left = -325
	_victory_card.offset_right = 325
	_victory_card.offset_top = 0
	_victory_card.offset_bottom = 0
	_victory_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_victory_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var vsb := StyleBoxFlat.new()
	vsb.bg_color = Color(0.03, 0.075, 0.11, 0.94)
	vsb.border_color = Color(0.24, 0.92, 0.68, 0.94)
	vsb.set_border_width_all(2)
	vsb.set_corner_radius_all(14)
	vsb.set_content_margin_all(20)
	_victory_card.add_theme_stylebox_override("panel", vsb)
	_victory_card.mouse_entered.connect(func(): player_rig.ui_hover_blocked = true)
	_victory_card.mouse_exited.connect(func(): player_rig.ui_hover_blocked = false)
	_victory_card.visible = false
	_hud_layer.add_child(_victory_card)

	var vvb := VBoxContainer.new()
	vvb.add_theme_constant_override("separation", 10)
	vvb.alignment = BoxContainer.ALIGNMENT_CENTER
	_victory_card.add_child(vvb)
	var v_t := _mk_lbl("ผ่านด่านที่ 1 สำเร็จ! — ห้องเก็บอาวุธ B3 ปลอดภัย", 21, Color(0.35, 1.0, 0.72))
	v_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vvb.add_child(v_t)
	var v_radio := _mk_lbl("วิทยุจากผู้รอดชีวิตชั้นบน:\n\"ดร.เอลลี่! พวกเราอยู่ที่ชั้นบน รีบออกไปที่โถงลิฟต์ชั้น B3 แล้วกดเรียกลิฟต์ขึ้นมาสมทบเร็ว!\"", 14, Color(0.95, 0.98, 1.0))
	v_radio.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v_radio.autowrap_mode = TextServer.AUTOWRAP_WORD
	vvb.add_child(v_radio)
	_victory_stats_lbl = _mk_lbl("", 14, Color(1.0, 0.88, 0.42))
	_victory_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vvb.add_child(_victory_stats_lbl)
	var v_btns := HBoxContainer.new()
	v_btns.add_theme_constant_override("separation", 10)
	v_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	vvb.add_child(v_btns)
	var v_play := _mk_btn("เล่นด่านที่ 1 อีกครั้ง [Enter]", retry_stage_combat)
	v_play.modulate = Color(0.45, 1.0, 0.72)
	v_btns.add_child(v_play)
	v_btns.add_child(_mk_btn("ดูคัทซีนเปิดเรื่องใหม่", replay_stage_from_cutscene))
	v_btns.add_child(_mk_btn("กลับไปหน้า Tutorial", _return_to_tutorial))

	# Fullscreen smooth Fade-to-Black Transition Rect (on top of everything!)
	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.0, 0.0, 0.0, 1.0)
	_hud_layer.add_child(_fade_rect)


func _add_rect(parent: Control, al: float, ar: float, at: float, ab: float, ol: float, ot: float, or_: float, ob: float, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.anchor_left = al
	r.anchor_right = ar
	r.anchor_top = at
	r.anchor_bottom = ab
	r.offset_left = ol
	r.offset_top = ot
	r.offset_right = or_
	r.offset_bottom = ob
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


func _mk_lbl(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_outline_color", Color(0.01, 0.02, 0.04, 0.90))
	l.add_theme_constant_override("outline_size", 2)
	l.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.72))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.modulate = col
	return l


func _mk_crisp_label3d(txt: String, sz: int, px_sz: float, col: Color, outline_px: int = 12) -> Label3D:
	# Razor-Sharp Bold MSDF 3D Signage with Anisotropic Mipmap Filtering (zero blur/shimmer at 1m..35m & steep angles!)
	var l := Label3D.new()
	l.font = _font_3d_msdf if _font_3d_msdf != null else _font
	l.text = txt
	l.font_size = sz
	l.pixel_size = px_sz
	l.outline_size = outline_px
	l.outline_modulate = Color(0.015, 0.03, 0.055)
	l.shaded = false
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.modulate = col
	return l


func _mk_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	if _font != null:
		b.add_theme_font_override("font", _font)
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	var nsb := StyleBoxFlat.new()
	nsb.bg_color = Color(0.11, 0.18, 0.28, 0.96)
	nsb.border_color = Color(0.28, 0.62, 0.86, 0.92)
	nsb.set_border_width_all(1)
	nsb.set_corner_radius_all(6)
	nsb.set_content_margin_all(6)
	var hsb := nsb.duplicate() as StyleBoxFlat
	hsb.bg_color = Color(0.18, 0.30, 0.46, 1.0)
	b.add_theme_stylebox_override("normal", nsb)
	b.add_theme_stylebox_override("hover", hsb)
	b.pressed.connect(cb)
	return b


# ==============================================================================
# 7-SHOT BLOCKBUSTER VR-COMFORT-SAFE OPENING STORY CUTSCENE (MARS MEGA-INSTITUTE)
# ==============================================================================

func _create_mars_sky_tex() -> ImageTexture:
	# Dramatic Martian red-dust twilight sky + jagged canyon mountain silhouettes for Mega-Hall Dome Windows!
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var ty := float(y) / float(h - 1)
		# Deep Mars indigo-rust zenith -> glowing dusty amber-crimson Martian horizon
		var sky := Color(
			lerpf(0.08, 0.78, pow(ty, 0.72)),
			lerpf(0.04, 0.32, pow(ty, 0.88)),
			lerpf(0.08, 0.16, ty)
		)
		for x in w:
			var tx := float(x) / float(w - 1)
			# Two-layer Martian red canyon mesa silhouette + distant Olympus rim + twilight glow + Phobos moon!
			var far_ridge := 0.56 + 0.06 * sin(tx * 8.0 + 0.6) + 0.035 * cos(tx * 19.0)
			var near_ridge := 0.70 + 0.07 * sin(tx * 13.5) + 0.045 * cos(tx * 29.0) + 0.025 * sin(tx * 55.0)
			var sun_d := Vector2((tx - 0.68) * 2.0, ty - 0.44).length()
			var moon_d := Vector2((tx - 0.24) * 2.0, ty - 0.22).length()
			var col := sky
			if ty < 0.30 and ((x * 73 + y * 139) % 211 == 0):
				col = col.lerp(Color(1.0, 0.94, 0.86), 0.72)
			if moon_d < 0.045:
				col = col.lerp(Color(0.95, 0.84, 0.74), clampf(1.0 - moon_d / 0.045, 0.0, 1.0) * 0.85)
			if sun_d < 0.28:
				var sg := clampf(1.0 - sun_d / 0.28, 0.0, 1.0)
				col = col.lerp(Color(1.0, 0.80, 0.54), sg * sg * 0.72)
			if ty > near_ridge:
				col = Color(0.10, 0.035, 0.035)
			elif ty > far_ridge:
				col = Color(0.24, 0.085, 0.065)
			elif ty > far_ridge - 0.03:
				col = col.lerp(Color(0.54, 0.22, 0.12), 0.42)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _build_cutscene_diorama_and_cameras() -> void:
	_cleanup_cutscene_resources()
	_cutscene_root = Node3D.new()
	_cutscene_root.name = "OpeningCutsceneDiorama"
	add_child(_cutscene_root)

	# --- 1) COLOSSAL MULTI-TIER MARS RESEARCH INSTITUTE MEGA-HALL (26m x 26m x 11.2m, isolated at z = -95.0!) ---
	const LAB_Z := -95.0
	var lab := Node3D.new()
	lab.name = "BioContainmentMegaLab"
	lab.position = Vector3(0.0, 0.0, LAB_Z)
	_cutscene_root.add_child(lab)

	var hex_tex: ImageTexture = armory._create_hex_wall_texture()
	var hex_norm: ImageTexture = armory._create_hex_normal_texture()
	var tile_tex: ImageTexture = armory._create_tile_floor_texture()
	var tile_rough: ImageTexture = armory._create_tile_roughness_texture()

	var w_mat := StandardMaterial3D.new()
	w_mat.albedo_texture = hex_tex
	w_mat.normal_enabled = true
	w_mat.normal_texture = hex_norm
	w_mat.normal_scale = 0.65
	w_mat.albedo_color = Color(0.40, 0.48, 0.57)
	w_mat.uv1_triplanar = true
	w_mat.uv1_scale = Vector3(0.42, 0.42, 0.42)
	w_mat.roughness = 0.56
	w_mat.metallic = 0.28

	var f_mat := StandardMaterial3D.new()
	f_mat.albedo_texture = tile_tex
	f_mat.roughness_texture = tile_rough
	f_mat.albedo_color = Color(0.30, 0.36, 0.45)
	f_mat.uv1_triplanar = true
	f_mat.uv1_scale = Vector3(0.38, 0.38, 0.38)
	f_mat.roughness = 1.0
	f_mat.metallic = 0.32

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.10, 0.13, 0.18)
	dark_mat.roughness = 0.40
	dark_mat.metallic = 0.65

	var pipe_mat := StandardMaterial3D.new()
	pipe_mat.albedo_color = Color(0.24, 0.29, 0.36)
	pipe_mat.roughness = 0.34
	pipe_mat.metallic = 0.72

	var crane_yellow_mat := StandardMaterial3D.new()
	crane_yellow_mat.albedo_color = Color(0.86, 0.62, 0.14)
	crane_yellow_mat.roughness = 0.44
	crane_yellow_mat.metallic = 0.42

	var hazard_mat := StandardMaterial3D.new()
	hazard_mat.albedo_color = Color(0.92, 0.38, 0.12)
	hazard_mat.emission_enabled = true
	hazard_mat.emission = Color(0.84, 0.26, 0.08)
	hazard_mat.emission_energy_multiplier = 0.58

	var catwalk_cyan_mat := StandardMaterial3D.new()
	catwalk_cyan_mat.albedo_color = Color(0.24, 0.90, 1.0)
	catwalk_cyan_mat.emission_enabled = true
	catwalk_cyan_mat.emission = Color(0.20, 0.88, 1.0)
	catwalk_cyan_mat.emission_energy_multiplier = 1.65

	_cutscene_lab_neon_mat = StandardMaterial3D.new()
	_cutscene_lab_neon_mat.albedo_color = Color(0.84, 0.96, 1.0)
	_cutscene_lab_neon_mat.emission_enabled = true
	_cutscene_lab_neon_mat.emission = Color(0.68, 0.94, 1.0)
	_cutscene_lab_neon_mat.emission_energy_multiplier = 2.6

	# Colossal Hall Shell (x_local: -14.0..+12.0 = 26m wide, z_local: -16.0..+10.0 = 26m deep, y: 0..11.2m tall — ALL SOLID Layer 1!)
	_add_solid_box_to(lab, Vector3(-1.0, -0.05, -3.0), Vector3(26.6, 0.10, 26.6), f_mat)
	_add_solid_box_to(lab, Vector3(-1.0, 11.20, -3.0), Vector3(26.6, 0.20, 26.6), dark_mat)
	_add_solid_box_to(lab, Vector3(-1.0,  5.60, -16.0), Vector3(26.6, 11.2, 0.28), w_mat)
	_add_solid_box_to(lab, Vector3(-14.0, 5.60, -3.0), Vector3(0.28, 11.2, 26.6), w_mat)
	# Right wall (x_local = +12.0) splits cleanly around MASSIVE 3.2m x 3.4m Evacuation Blast Door at z_local = +2.8 (z_l +1.2..+4.4)!
	_add_solid_box_to(lab, Vector3(12.0, 5.60, -7.40), Vector3(0.28, 11.2, 17.20), w_mat) # z_l -16.0..+1.2
	_add_solid_box_to(lab, Vector3(12.0, 5.60,  7.20), Vector3(0.28, 11.2,  5.60), w_mat) # z_l +4.4..+10.0
	_add_solid_box_to(lab, Vector3(12.0, 7.30,  2.80), Vector3(0.28,  7.8,  3.24), w_mat) # Wall above 3.4m exit door

	# MASSIVE SLANTED MARS DOME OBSERVATION WINDOWS high on back wall (y=6.8..10.4m) showing Mars red canyon twilight outside!
	var mars_win_mat := StandardMaterial3D.new()
	mars_win_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mars_win_mat.albedo_texture = _create_mars_sky_tex()
	for wx in [-8.2, -1.0, 6.2]:
		var win_mi := MeshInstance3D.new()
		var wm := QuadMesh.new()
		wm.size = Vector2(6.2, 3.3)
		win_mi.mesh = wm
		win_mi.position = Vector3(wx, 8.65, -15.72)
		win_mi.material_override = mars_win_mat
		win_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lab.add_child(win_mi)
		# Heavy reinforced steel dome mullions across each Mars window
		_add_simple_box(lab, Vector3(wx, 10.32, -15.64), Vector3(6.45, 0.24, 0.22), dark_mat)
		_add_simple_box(lab, Vector3(wx,  6.98, -15.64), Vector3(6.45, 0.24, 0.22), dark_mat)
		for mx in [-3.1, -1.05, 1.05, 3.1]:
			_add_simple_box(lab, Vector3(wx + mx, 8.65, -15.64), Vector3(0.22, 3.45, 0.22), dark_mat)

	# UPPER OBSERVATION CATWALK BALCONY (y = 4.90m) wrapping 3 sides of the colossal hall!
	_add_simple_box(lab, Vector3(-1.0, 4.90, -14.0), Vector3(26.0, 0.26, 3.80), dark_mat) # Rear balcony deck
	_add_simple_box(lab, Vector3(-12.2, 4.90, -2.5), Vector3(3.40, 0.26, 21.0), dark_mat) # Left balcony deck
	_add_simple_box(lab, Vector3( 10.4, 4.90, -2.5), Vector3(3.00, 0.26, 21.0), dark_mat) # Right balcony deck
	# Glowing cyan balcony fascia strips + safety guardrails
	_add_simple_box(lab, Vector3(-1.0, 4.92, -12.06), Vector3(20.0, 0.08, 0.08), catwalk_cyan_mat)
	_add_simple_box(lab, Vector3(-10.48, 4.92, -2.5), Vector3(0.08, 0.08, 19.2), catwalk_cyan_mat)
	_add_simple_box(lab, Vector3(  8.88, 4.92, -2.5), Vector3(0.08, 0.08, 19.2), catwalk_cyan_mat)
	_add_simple_box(lab, Vector3(-1.0, 5.92, -12.12), Vector3(19.6, 0.07, 0.07), pipe_mat)
	_add_simple_box(lab, Vector3(-10.52, 5.92, -2.5), Vector3(0.07, 0.07, 19.2), pipe_mat)
	_add_simple_box(lab, Vector3(  8.92, 5.92, -2.5), Vector3(0.07, 0.07, 19.2), pipe_mat)
	for rpost_x in [-9.6, -6.2, -2.8, 0.6, 4.0, 7.4]:
		_add_simple_box(lab, Vector3(rpost_x, 5.42, -12.12), Vector3(0.08, 1.0, 0.08), pipe_mat)
	# Glassed Upper Observation Control Booth on back-left balcony!
	var obs_glass_mat := StandardMaterial3D.new()
	obs_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	obs_glass_mat.albedo_color = Color(0.24, 0.86, 0.98, 0.22)
	_add_simple_box(lab, Vector3(-7.6, 6.25, -13.6), Vector3(5.6, 2.4, 2.2), obs_glass_mat)
	_add_simple_box(lab, Vector3(-7.6, 7.50, -13.6), Vector3(5.8, 0.22, 2.4), dark_mat)
	_add_simple_box(lab, Vector3(-7.6, 5.85, -14.2), Vector3(4.2, 0.72, 0.06), catwalk_cyan_mat)

	# COLOSSAL OVERHEAD INDUSTRIAL GANTRY CRANE BRIDGE spanning all 26m at y = 8.95m (trolley glides alive in Shot 0!)
	_add_simple_box(lab, Vector3(-1.0, 8.95, -5.2), Vector3(25.4, 0.52, 0.72), crane_yellow_mat)
	_add_simple_box(lab, Vector3(-1.0, 8.95, -6.4), Vector3(25.4, 0.52, 0.72), crane_yellow_mat)
	_cutscene_crane_trolley = Node3D.new()
	_cutscene_crane_trolley.name = "OverheadCraneTrolley"
	_cutscene_crane_trolley.position = Vector3(-1.8, 8.45, -5.8)
	lab.add_child(_cutscene_crane_trolley)
	_add_simple_box(_cutscene_crane_trolley, Vector3.ZERO, Vector3(2.40, 0.65, 1.85), dark_mat)
	_add_simple_box(_cutscene_crane_trolley, Vector3(0.0, -0.35, 0.0), Vector3(2.20, 0.12, 0.16), hazard_mat)

	# Monumental Structural Wall Columns & Ceiling Trusses + Banks of Overhead Fluorescent Floodlights!
	for rx in [-12.2, -7.2, -2.0, 3.2, 8.4]:
		_add_solid_box_to(lab, Vector3(rx, 5.5, -15.72), Vector3(0.50, 11.0, 0.45), dark_mat)
	for rz in [-12.0, -6.0, 0.0, 6.0]:
		_add_solid_box_to(lab, Vector3(-13.72, 5.5, rz), Vector3(0.45, 11.0, 0.50), dark_mat)
		_add_simple_box(lab, Vector3(-1.0, 10.85, rz), Vector3(25.6, 0.38, 0.45), dark_mat)
	# Overhead fluorescent floodlight banks (flicker & cut out dramatically during blackout!)
	for lx in [-7.6, -1.0, 5.6]:
		_add_simple_box(lab, Vector3(lx, 10.65, -5.5), Vector3(0.55, 0.10, 16.0), _cutscene_lab_neon_mat)
	# Floor caution promenade lines leading eyes to Titan Vault & Right Evacuation Airlock!
	_add_simple_box(lab, Vector3(-1.0, 0.44, -15.78), Vector3(25.2, 0.14, 0.06), hazard_mat)
	_add_simple_box(lab, Vector3(-13.78, 0.44, -3.0), Vector3(0.06, 0.14, 24.5), hazard_mat)
	_add_simple_box(lab, Vector3( 11.78, 0.44, -7.4), Vector3(0.06, 0.14, 16.5), hazard_mat)
	_add_simple_box(lab, Vector3( 0.20, 0.008, -7.2), Vector3(2.65, 0.006, 8.8), _mat_simple(Color(0.16, 0.20, 0.26), 0.58, 0.44))
	# Warm Martian sunset bounce light spilling inward from the upper Mars canyon windows onto catwalks & crane!
	var mars_rim := OmniLight3D.new()
	mars_rim.position = Vector3(-1.0, 8.2, -13.6)
	mars_rim.light_color = Color(1.0, 0.44, 0.22)
	mars_rim.light_energy = 2.6
	mars_rim.omni_range = 18.0
	mars_rim.shadow_enabled = false
	lab.add_child(mars_rim)

	# MONUMENTAL ILLUMINATED FACILITY HEADER mounted high on upper catwalk beam (y=6.24 -> ZERO overlap with UNIT-00 from any camera!)
	_add_simple_box(lab, Vector3(-1.0, 6.24, -11.98), Vector3(13.2, 0.84, 0.16), dark_mat)
	var sign_lbl := _mk_crisp_label3d("ARES MARS RESEARCH INSTITUTE  |  MEGA-CONTAINMENT HALL B3", 96, 0.0029, Color(0.58, 0.97, 1.0), 14)
	sign_lbl.position = Vector3(-1.0, 6.25, -11.84)
	ArmoryB3Builder.fit_label3d_to_box(sign_lbl, 12.4, 0.66)
	lab.add_child(sign_lbl)

	# REAL OPENING EVACUATION AIRLOCK + 7.5m DEEP RED EMERGENCY CORRIDOR VESTIBULE on Right Wall (x_local=+12.0, z_local=+2.8)!
	var vest_mat := StandardMaterial3D.new()
	vest_mat.albedo_color = Color(0.14, 0.12, 0.15)
	vest_mat.roughness = 0.72
	vest_mat.metallic = 0.35
	_add_solid_box_to(lab, Vector3(15.80, -0.05, 2.80), Vector3(7.60, 0.10, 4.20), vest_mat)
	_add_solid_box_to(lab, Vector3(15.80,  3.85, 2.80), Vector3(7.60, 0.14, 4.20), dark_mat)
	_add_solid_box_to(lab, Vector3(15.80,  1.90, 0.78), Vector3(7.60, 3.85, 0.18), vest_mat)
	_add_solid_box_to(lab, Vector3(15.80,  1.90, 4.82), Vector3(7.60, 3.85, 0.18), vest_mat)
	_add_solid_box_to(lab, Vector3(19.55,  1.90, 2.80), Vector3(0.24, 3.85, 4.20), dark_mat)
	_cutscene_vest_red_mat = StandardMaterial3D.new()
	_cutscene_vest_red_mat.albedo_color = Color(0.18, 0.22, 0.26)
	_cutscene_vest_red_mat.emission_enabled = true
	_cutscene_vest_red_mat.emission = Color(1.0, 0.20, 0.10)
	_cutscene_vest_red_mat.emission_energy_multiplier = 0.0
	_add_simple_box(lab, Vector3(15.50, 3.72, 2.80), Vector3(6.20, 0.08, 0.24), _cutscene_vest_red_mat)
	for vx in [13.6, 15.8, 18.0]:
		_add_simple_box(lab, Vector3(vx, 1.85, 0.94), Vector3(0.22, 3.70, 0.16), dark_mat)
		_add_simple_box(lab, Vector3(vx, 1.85, 4.66), Vector3(0.22, 3.70, 0.16), dark_mat)
		_add_simple_box(lab, Vector3(vx, 1.85, 1.04), Vector3(0.06, 1.45, 0.05), _cutscene_vest_red_mat)
	_cutscene_lab_exit_light = OmniLight3D.new()
	_cutscene_lab_exit_light.position = Vector3(13.80, 2.80, 2.80)
	_cutscene_lab_exit_light.light_color = Color(1.0, 0.22, 0.12)
	_cutscene_lab_exit_light.light_energy = 0.0
	_cutscene_lab_exit_light.omni_range = 12.5
	_cutscene_lab_exit_light.shadow_enabled = false
	lab.add_child(_cutscene_lab_exit_light)

	# Heavy 3.2m x 3.4m Evacuation Bulkhead Frame + Sliding Solid Leaves (recessed at x_local = 12.16)
	_add_solid_box_to(lab, Vector3(11.82, 1.72, 1.12), Vector3(0.24, 3.52, 0.24), dark_mat)
	_add_solid_box_to(lab, Vector3(11.82, 1.72, 4.48), Vector3(0.24, 3.52, 0.24), dark_mat)
	_add_solid_box_to(lab, Vector3(11.82, 3.50, 2.80), Vector3(0.24, 0.28, 3.64), dark_mat)
	_cutscene_lab_exit_strip_mat = StandardMaterial3D.new()
	_cutscene_lab_exit_strip_mat.albedo_color = Color(0.24, 0.94, 1.0)
	_cutscene_lab_exit_strip_mat.emission_enabled = true
	_cutscene_lab_exit_strip_mat.emission = Color(0.20, 0.92, 1.0)
	_cutscene_lab_exit_strip_mat.emission_energy_multiplier = 2.4
	_add_simple_box(lab, Vector3(11.68, 3.50, 2.80), Vector3(0.05, 0.10, 3.26), _cutscene_lab_exit_strip_mat)
	_add_simple_box(lab, Vector3(11.68, 1.72, 1.12), Vector3(0.05, 2.20, 0.06), _cutscene_lab_exit_strip_mat)
	_add_simple_box(lab, Vector3(11.68, 1.72, 4.48), Vector3(0.05, 2.20, 0.06), _cutscene_lab_exit_strip_mat)
	# Glowing floor evacuation guide strips leading from Command Desk straight across concourse to Sector B3 Airlock!
	for ex_i in range(5):
		var ex_x := 3.6 + float(ex_i) * 1.65
		_add_simple_box(lab, Vector3(ex_x, 0.012, 2.80), Vector3(0.95, 0.006, 0.10), _cutscene_lab_exit_strip_mat)
	# Crisp dark header backing plate + MSDF Bold Evacuation Airlock sign (zero oblique blur or broken arrow glyph!)
	_add_simple_box(lab, Vector3(11.72, 3.88, 2.80), Vector3(0.08, 0.44, 3.68), dark_mat)
	var exit_lbl := _mk_crisp_label3d("EVACUATION AIRLOCK  |  SECTOR B3 TUNNEL  >>", 72, 0.0020, Color(0.68, 0.98, 1.0), 12)
	exit_lbl.position = Vector3(11.65, 3.88, 2.80)
	exit_lbl.rotation_degrees = Vector3(0.0, -90.0, 0.0)
	ArmoryB3Builder.fit_label3d_to_box(exit_lbl, 3.42, 0.34)
	lab.add_child(exit_lbl)

	_cutscene_lab_exit_l = _add_solid_box_to(lab, Vector3(12.16, 1.70, 2.00), Vector3(0.14, 3.40, 1.62), pipe_mat)
	_cutscene_lab_exit_l.name = "BioLabExitDoorLeft"
	_cutscene_lab_exit_r = _add_solid_box_to(lab, Vector3(12.16, 1.70, 3.60), Vector3(0.14, 3.40, 1.62), pipe_mat)
	_cutscene_lab_exit_r.name = "BioLabExitDoorRight"

	# Chief Researcher Command Island (centered cleanly in front-center concourse at x_local=+0.2..+2.2, z_local=+1.8..+2.6 -> world z=-93.2..-92.4)
	_add_solid_box_to(lab, Vector3(1.15, 0.47, 2.20), Vector3(2.05, 0.94, 0.80), dark_mat, true)
	_add_solid_box_to(lab, Vector3(0.32, 0.47, 1.62), Vector3(0.68, 0.94, 0.94), dark_mat, true)
	_add_simple_box(lab, Vector3(1.15, 0.945, 2.59), Vector3(2.05, 0.025, 0.03), _cutscene_lab_exit_strip_mat)
	_add_solid_box_to(lab, Vector3(1.25, 0.955, 2.38), Vector3(0.58, 0.03, 0.22), pipe_mat)
	var kb_mat := StandardMaterial3D.new()
	kb_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	kb_mat.albedo_color = Color(0.20, 0.85, 1.0)
	_add_simple_box(lab, Vector3(1.25, 0.972, 2.38), Vector3(0.48, 0.01, 0.14), kb_mat)

	# Dual Sci-Fi Telemetry Monitors with Live Procedural ECG Waveforms!
	_add_solid_box_to(lab, Vector3(1.28, 1.26, 1.90), Vector3(1.12, 0.54, 0.06), dark_mat, true)
	_cutscene_mon_l_mat = StandardMaterial3D.new()
	_cutscene_mon_l_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cutscene_mon_l_mat.albedo_texture = _create_lab_monitor_tex(false)
	_add_simple_box(lab, Vector3(1.28, 1.26, 1.94), Vector3(1.02, 0.44, 0.02), _cutscene_mon_l_mat)

	_cutscene_mon_bar_mat = StandardMaterial3D.new()
	_cutscene_mon_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cutscene_mon_bar_mat.albedo_color = Color(0.22, 0.96, 0.74)

	_cutscene_mon_lbl = _mk_crisp_label3d("ALL 9 UNITS : STABLE", 52, 0.00105, Color(0.48, 1.0, 0.86), 8)
	_cutscene_mon_lbl.position = Vector3(1.28, 1.40, 1.96)
	ArmoryB3Builder.fit_label3d_to_box(_cutscene_mon_lbl, 0.94, 0.14, 0.00105)
	lab.add_child(_cutscene_mon_lbl)

	var side_mon := Node3D.new()
	side_mon.position = Vector3(0.45, 1.24, 1.84)
	side_mon.rotation_degrees = Vector3(0.0, 32.0, 0.0)
	lab.add_child(side_mon)
	_add_solid_box_to(side_mon, Vector3.ZERO, Vector3(0.64, 0.44, 0.05), dark_mat, true)
	_cutscene_mon_r_mat = StandardMaterial3D.new()
	_cutscene_mon_r_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cutscene_mon_r_mat.albedo_color = Color(0.04, 0.20, 0.30)
	_add_simple_box(side_mon, Vector3(0.0, 0.0, 0.03), Vector3(0.56, 0.36, 0.02), _cutscene_mon_r_mat)
	_cutscene_side_mon_lbl = _mk_crisp_label3d("ARES REACTOR\n100% NOMINAL", 52, 0.00102, Color(0.44, 0.98, 1.0), 8)
	_cutscene_side_mon_lbl.position = Vector3(0.0, 0.02, 0.048)
	ArmoryB3Builder.fit_label3d_to_box(_cutscene_side_mon_lbl, 0.50, 0.28, 0.00102)
	side_mon.add_child(_cutscene_side_mon_lbl)

	# Secondary Research Equipment Bays on Far Left Wing (populates Shot 0 blockbuster vista!)
	for bay_z in [-0.5, 3.5]:
		_add_solid_box_to(lab, Vector3(-9.8, 0.50, bay_z), Vector3(2.4, 1.0, 1.1), dark_mat, false)
		_add_simple_box(lab, Vector3(-9.8, 1.32, bay_z - 0.35), Vector3(1.6, 0.56, 0.06), _cutscene_mon_l_mat)
		_add_simple_box(lab, Vector3(-9.8, 1.02, bay_z + 0.55), Vector3(2.4, 0.04, 0.04), catwalk_cyan_mat)

	# --- COLOSSAL 9-UNIT CONTAINMENT ARRAY (8 Standard Cryo-Pods + 1 Giant Central TITAN VAULT for Brute S-03!) ---
	var pgm := CylinderMesh.new()
	pgm.top_radius = 0.90
	pgm.bottom_radius = 0.90
	pgm.height = 2.68
	var ring_m := TorusMesh.new()
	ring_m.inner_radius = 0.94
	ring_m.outer_radius = 1.03
	ring_m.rings = 22
	ring_m.ring_segments = 8

	_cutscene_pod_ring_mat = StandardMaterial3D.new()
	_cutscene_pod_ring_mat.albedo_color = Color(0.20, 0.96, 0.68)
	_cutscene_pod_ring_mat.emission_enabled = true
	_cutscene_pod_ring_mat.emission = Color(0.18, 0.94, 0.64)
	_cutscene_pod_ring_mat.emission_energy_multiplier = 2.0

	_cutscene_titan_ring_mat = StandardMaterial3D.new()
	_cutscene_titan_ring_mat.albedo_color = Color(1.0, 0.72, 0.18)
	_cutscene_titan_ring_mat.emission_enabled = true
	_cutscene_titan_ring_mat.emission = Color(1.0, 0.58, 0.12)
	_cutscene_titan_ring_mat.emission_energy_multiplier = 2.2

	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color = Color(0.22, 0.95, 0.62, 0.26)
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(0.16, 0.88, 0.48)
	glass_mat.emission_energy_multiplier = 0.85

	var titan_glass_mat := StandardMaterial3D.new()
	titan_glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	titan_glass_mat.albedo_color = Color(0.95, 0.66, 0.18, 0.24)
	titan_glass_mat.emission_enabled = true
	titan_glass_mat.emission = Color(0.90, 0.52, 0.12)
	titan_glass_mat.emission_energy_multiplier = 0.75

	_cutscene_pod_glasses.clear()
	_cutscene_pod_bubbles.clear()

	# 8 Standard Cryo-Pods flanking a wide 3.04m Grand Central Promenade (x = -1.32..+1.72) straight to UNIT-00 Titan Vault!
	var pod_specs: Array = [
		[-9.2, -4.6, "POD-01 : S-01"], # 0: Outer Left
		[-5.8, -4.6, "POD-02 : S-02"], # 1: Mid Left
		[-2.4, -4.6, "POD-03 : S-01"], # 2: HERO Runner #1
		[ 2.8, -4.6, "POD-04 : S-01"], # 3: HERO Runner #2
		[ 6.2, -4.6, "POD-05 : S-02"], # 4: HERO Bomber #1
		[-9.0, -9.8, "POD-06 : S-01"], # 5: Rear Left
		[-5.2, -9.8, "POD-07 : S-02"], # 6: Rear Mid-Left
		[ 6.0, -9.8, "POD-08 : S-01"], # 7: Rear Right
	]
	for pi in range(pod_specs.size()):
		var px: float = pod_specs[pi][0]
		var pz: float = pod_specs[pi][1]
		var p_txt: String = pod_specs[pi][2]
		var is_hero := (pi == 2 or pi == 3 or pi == 4)
		var pod_base_sb := _add_solid_cylinder_to(lab, Vector3(px, 0.17, pz), 0.98, 1.08, 0.34, dark_mat, 20, is_hero)
		pod_base_sb.name = "CryoPodBase_%d" % (pi + 1)

		var pod_ring := MeshInstance3D.new()
		pod_ring.mesh = ring_m
		pod_ring.position = Vector3(px, 0.34, pz)
		pod_ring.material_override = _cutscene_pod_ring_mat
		lab.add_child(pod_ring)

		var pod_cap_sb := _add_solid_cylinder_to(lab, Vector3(px, 3.18, pz), 0.98, 1.08, 0.34, dark_mat, 20, false)
		pod_cap_sb.name = "CryoPodCap_%d" % (pi + 1)

		# Sleek compact coolant manifold dome atop pod cap (NO giant foreground vertical pipes blocking Mars windows or Institute banner!)
		_add_solid_cylinder_to(lab, Vector3(px, 3.50, pz), 0.32, 0.46, 0.34, pipe_mat, 12, false)
		_add_simple_box(lab, Vector3(px, 3.68, pz - 0.18), Vector3(0.40, 0.08, 0.40), _cutscene_pod_ring_mat)

		var pg := MeshInstance3D.new()
		pg.mesh = pgm
		pg.position = Vector3(px, 1.68, pz)
		pg.material_override = glass_mat
		lab.add_child(pg)
		_cutscene_pod_glasses.append(pg)

		var bub := _make_cryo_bubbles(Vector3(px, 0.42, pz), 10 if is_hero else 5)
		lab.add_child(bub)
		_cutscene_pod_bubbles.append(bub)

		_add_simple_box(lab, Vector3(px, 3.22, pz + 1.07), Vector3(1.48, 0.28, 0.06), dark_mat)
		var pod_tag := _mk_crisp_label3d(p_txt, 68, 0.0021, Color(0.68, 1.0, 0.86), 10)
		pod_tag.position = Vector3(px, 3.22, pz + 1.12)
		ArmoryB3Builder.fit_label3d_to_box(pod_tag, 1.36, 0.22)
		lab.add_child(pod_tag)

	# 9th Unit: TOWERING CENTRAL TITAN CONTAINMENT VAULT (UNIT-00 : SPECIMEN S-03 BRUTE at x=+0.2, z_l=-10.0, r=2.05m, h=4.9m!)
	var tx := 0.20
	var tz := -10.0
	var titan_base := _add_solid_cylinder_to(lab, Vector3(tx, 0.21, tz), 1.92, 2.05, 0.42, dark_mat, 24, true)
	titan_base.name = "TitanVaultBase"
	var titan_cap := _add_solid_cylinder_to(lab, Vector3(tx, 4.65, tz), 1.92, 2.05, 0.44, dark_mat, 24, true)
	titan_cap.name = "TitanVaultCap"
	# Heavy armored reactor dome atop Titan Vault + rear horizontal conduit tying cleanly into balcony deck (100% unobstructed banner!)
	_add_solid_cylinder_to(lab, Vector3(tx, 5.04, tz), 0.72, 1.08, 0.36, pipe_mat, 18, false)
	_add_simple_box(lab, Vector3(tx, 4.86, tz - 1.50), Vector3(0.55, 0.26, 2.10), pipe_mat)
	var trm := TorusMesh.new()
	trm.inner_radius = 1.92
	trm.outer_radius = 2.06
	trm.rings = 26
	trm.ring_segments = 10
	for ty_ring in [0.42, 4.44]:
		var tr_mi := MeshInstance3D.new()
		tr_mi.mesh = trm
		tr_mi.position = Vector3(tx, ty_ring, tz)
		tr_mi.material_override = _cutscene_titan_ring_mat
		lab.add_child(tr_mi)
	# 3 Rear/Side heavy vertical titanium reinforcement ribs around Titan Vault (leaving front completely open when glass shatters!)
	for rib_ang in [120.0, 180.0, 240.0]:
		var rad := deg_to_rad(rib_ang)
		_add_solid_box_to(lab, Vector3(tx + sin(rad) * 1.95, 2.42, tz + cos(rad) * 1.95), Vector3(0.24, 4.10, 0.24), dark_mat, false)
	_cutscene_titan_glass = MeshInstance3D.new()
	var tgm := CylinderMesh.new()
	tgm.top_radius = 1.84
	tgm.bottom_radius = 1.84
	tgm.height = 4.02
	tgm.radial_segments = 24
	_cutscene_titan_glass.mesh = tgm
	_cutscene_titan_glass.position = Vector3(tx, 2.43, tz)
	_cutscene_titan_glass.material_override = titan_glass_mat
	lab.add_child(_cutscene_titan_glass)
	_cutscene_titan_bubbles = _make_cryo_bubbles(Vector3(tx, 0.55, tz), 14)
	lab.add_child(_cutscene_titan_bubbles)
	_add_simple_box(lab, Vector3(tx, 4.74, tz + 2.06), Vector3(4.55, 0.44, 0.08), dark_mat)
	var titan_lbl := _mk_crisp_label3d("UNIT-00 [APEX]  :  SPECIMEN S-03 BRUTE", 82, 0.0023, Color(1.0, 0.86, 0.36), 12)
	titan_lbl.position = Vector3(tx, 4.74, tz + 2.13)
	ArmoryB3Builder.fit_label3d_to_box(titan_lbl, 4.28, 0.34)
	lab.add_child(titan_lbl)

	# REAL Shadow-Casting Mega-Hall SpotLights + Dual Crimson Strobe Beacons!
	_cutscene_lab_spot_desk = SpotLight3D.new()
	_cutscene_lab_spot_desk.look_at_from_position(Vector3(1.5, 5.2, 4.6), Vector3(1.2, 0.5, 2.2), Vector3.UP)
	_cutscene_lab_spot_desk.light_color = Color(0.86, 0.96, 1.0)
	_cutscene_lab_spot_desk.light_energy = 5.4
	_cutscene_lab_spot_desk.spot_range = 14.0
	_cutscene_lab_spot_desk.spot_angle = 54.0
	_cutscene_lab_spot_desk.shadow_enabled = true
	lab.add_child(_cutscene_lab_spot_desk)

	_cutscene_lab_spot_pods = SpotLight3D.new()
	_cutscene_lab_spot_pods.look_at_from_position(Vector3(1.2, 8.2, 0.8), Vector3(0.4, 1.0, -5.2), Vector3.UP)
	_cutscene_lab_spot_pods.light_color = Color(0.45, 0.98, 0.80)
	_cutscene_lab_spot_pods.light_energy = 6.2
	_cutscene_lab_spot_pods.spot_range = 24.0
	_cutscene_lab_spot_pods.spot_angle = 68.0
	_cutscene_lab_spot_pods.shadow_enabled = true
	lab.add_child(_cutscene_lab_spot_pods)

	_cutscene_lab_spot_titan = SpotLight3D.new()
	_cutscene_lab_spot_titan.look_at_from_position(Vector3(0.2, 9.4, -6.0), Vector3(0.2, 1.8, -10.0), Vector3.UP)
	_cutscene_lab_spot_titan.light_color = Color(1.0, 0.76, 0.34)
	_cutscene_lab_spot_titan.light_energy = 6.8
	_cutscene_lab_spot_titan.spot_range = 18.0
	_cutscene_lab_spot_titan.spot_angle = 46.0
	_cutscene_lab_spot_titan.shadow_enabled = false
	lab.add_child(_cutscene_lab_spot_titan)

	_cutscene_lab_light = OmniLight3D.new()
	_cutscene_lab_light.position = Vector3(0.5, 8.8, 0.5)
	_cutscene_lab_light.light_color = Color(0.82, 0.94, 1.0)
	_cutscene_lab_light.light_energy = 2.35
	_cutscene_lab_light.omni_range = 30.0
	lab.add_child(_cutscene_lab_light)

	_cutscene_lab_fill = OmniLight3D.new()
	_cutscene_lab_fill.position = Vector3(-6.5, 4.6, -4.5)
	_cutscene_lab_fill.light_color = Color(0.32, 0.94, 0.72)
	_cutscene_lab_fill.light_energy = 1.65
	_cutscene_lab_fill.omni_range = 18.0
	lab.add_child(_cutscene_lab_fill)

	_cutscene_lab_red = OmniLight3D.new()
	_cutscene_lab_red.position = Vector3(4.5, 5.2, 1.2)
	_cutscene_lab_red.light_color = Color(1.0, 0.22, 0.12)
	_cutscene_lab_red.light_energy = 0.0
	_cutscene_lab_red.omni_range = 28.0
	lab.add_child(_cutscene_lab_red)

	_cutscene_lab_red_2 = OmniLight3D.new()
	_cutscene_lab_red_2.position = Vector3(-4.8, 5.8, -5.8)
	_cutscene_lab_red_2.light_color = Color(1.0, 0.20, 0.12)
	_cutscene_lab_red_2.light_energy = 0.0
	_cutscene_lab_red_2.omni_range = 26.0
	lab.add_child(_cutscene_lab_red_2)

	# --- 2) Live Animated Cutscene Actors (Dr. Ellie + 9 Mega-Lab Specimens + 4 Corridor Pursuers + Door/Vent!) ---
	_cutscene_ellie = EllieCutsceneRigScript.new()
	_cutscene_ellie.name = "CutsceneDrEllieAnimated"
	_cutscene_root.add_child(_cutscene_ellie)

	# Indices 0..3: HERO Mega-Lab Breakout Monsters (Runner#1 POD-03, Runner#2 POD-04, Bomber#1 POD-05, Brute UNIT-00)
	var m_lab_r1 := _spawn_cutscene_actor(RUNNER_SCENE, Vector3(-2.40, 0.34, LAB_Z - 4.60), 34.0, "idle")
	var m_lab_r2 := _spawn_cutscene_actor(RUNNER_SCENE, Vector3( 2.80, 0.34, LAB_Z - 4.60), 42.0, "idle")
	var m_lab_b1 := _spawn_cutscene_actor(BOMBER_SCENE, Vector3( 6.20, 0.34, LAB_Z - 4.60), 14.0, "idle")
	var m_lab_brute := _spawn_cutscene_actor(BRUTE_SCENE, Vector3( 0.20, 0.42, LAB_Z - 10.00), 4.0, "idle")
	# Indices 4..8: Background Mega-Lab Specimens filling the colossal 9-pod hall (shadow-off for Quest 3 VR fluidity!)
	var m_bg_1 := _spawn_cutscene_actor(RUNNER_SCENE, Vector3(-9.20, 0.34, LAB_Z - 4.60), 22.0, "idle")
	var m_bg_2 := _spawn_cutscene_actor(BOMBER_SCENE, Vector3(-5.80, 0.34, LAB_Z - 4.60), 18.0, "idle")
	var m_bg_3 := _spawn_cutscene_actor(RUNNER_SCENE, Vector3(-9.00, 0.34, LAB_Z - 9.80), 16.0, "idle")
	var m_bg_4 := _spawn_cutscene_actor(BOMBER_SCENE, Vector3(-5.20, 0.34, LAB_Z - 9.80), 10.0, "idle")
	var m_bg_5 := _spawn_cutscene_actor(RUNNER_SCENE, Vector3( 6.00, 0.34, LAB_Z - 9.80), -18.0, "idle")
	for bg_m in [m_bg_1, m_bg_2, m_bg_3, m_bg_4, m_bg_5]:
		for mi in bg_m.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Indices 9..12: 34-Meter Corridor Chase Pack (Brute, Runner#1, Runner#2, Bomber)
	var m_corr_brute := _spawn_cutscene_actor(BRUTE_SCENE, Vector3( 0.95, 0.0, -35.80), -2.0, "enrage_charge")
	m_corr_brute.visible = false
	var m_corr_r1 := _spawn_cutscene_actor(RUNNER_SCENE, Vector3(-1.95, 0.0, -28.20), 2.0, "sprint")
	m_corr_r1.visible = false
	var m_corr_r2 := _spawn_cutscene_actor(RUNNER_SCENE, Vector3( 2.10, 0.0, -31.80), -3.0, "sprint")
	m_corr_r2.visible = false
	var m_corr_bomber := _spawn_cutscene_actor(BOMBER_SCENE, Vector3(-1.65, 0.0, -37.20), 3.0, "waddle_walk")
	m_corr_bomber.visible = false
	# Indices 13..14: Shot 4 Door Slam Runner & Shot 5 Air Vent Stalker Runner
	var m_door_runner := _spawn_cutscene_actor(RUNNER_SCENE, Vector3(0.05, 0.0, -16.20), 0.0, "sprint")
	m_door_runner.visible = false
	var m_vent_runner := _spawn_cutscene_actor(RUNNER_SCENE, Vector3(6.08, 0.675, -7.20), -90.0, "lunge_telegraph")
	m_vent_runner.visible = false
	_cutscene_monsters = [
		m_lab_r1, m_lab_r2, m_lab_b1, m_lab_brute,
		m_bg_1, m_bg_2, m_bg_3, m_bg_4, m_bg_5,
		m_corr_brute, m_corr_r1, m_corr_r2, m_corr_bomber,
		m_door_runner, m_vent_runner,
	]

	# Ominous Orange-Crimson Rim Backlight inside the hollow Right Air Vent Tunnel!
	_cutscene_vent_eyes = _build_vent_stalker_backlight()
	_cutscene_vent_eyes.position = Vector3(6.15, 1.48, -7.20)
	_cutscene_vent_eyes.visible = false
	_cutscene_root.add_child(_cutscene_vent_eyes)

	# --- 3) Seven 100% STATIC VR-Comfort-Safe Blockbuster Cameras (ZERO pan/shake/fly!) ---
	# CAM-00: Grand Establishing Overview from upper left catwalk revealing the colossal 26m x 26m x 11m Mars Mega-Institute!
	_cam_00_institute_overview = _mk_cam("CAM_00_InstituteOverview", 65.0, Vector3(-10.2, 7.15, LAB_Z + 8.2), Vector3(0.8, 2.25, LAB_Z - 6.5))
	_cam_01a_lab_wide = _mk_cam("CAM_01A_LabWide", 59.0, Vector3(-2.65, 2.52, LAB_Z + 6.40), Vector3(1.15, 1.88, LAB_Z - 5.20))
	_cam_01b_lab_breach = _mk_cam("CAM_01B_LabBreach", 64.0, Vector3(-3.45, 3.12, LAB_Z + 7.75), Vector3(4.35, 1.75, LAB_Z - 3.40))
	_cam_02_corridor = _mk_cam("CAM_02_CorridorChase", 59.0, Vector3(0.28, 2.02, -11.35), Vector3(-0.10, 1.48, -28.00))
	_cam_03a_door_slam = _mk_cam("CAM_03A_DoorSlam", 59.0, Vector3(2.42, 1.88, -5.05), Vector3(-0.48, 1.62, -10.35))
	_cam_03b_vent_tease = _mk_cam("CAM_03B_VentTease", 46.0, Vector3(1.88, 1.50, -6.22), Vector3(5.10, 1.44, -7.20))
	_cam_03c_armory_hero = _mk_cam("CAM_03C_ArmoryHero", 59.0, Vector3(3.40, 2.80, 1.52), Vector3(-0.55, 1.12, -3.70))

	# On Meta Quest 3 OpenXR: display live CCTV feed on a framed Holo-Theater Screen in front of stationary HMD!
	if player_rig.is_openxr_active:
		_vr_theater_vp = SubViewport.new()
		_vr_theater_vp.size = Vector2i(1280, 720)
		_vr_theater_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_vr_theater_vp.world_3d = get_viewport().world_3d
		_cutscene_root.add_child(_vr_theater_vp)

		var frame_root := Node3D.new()
		frame_root.position = Vector3(0.0, 1.60, -2.15)
		_cutscene_root.add_child(frame_root)
		_add_simple_box(frame_root, Vector3(0.0, 0.0, -0.04), Vector3(2.54, 1.49, 0.05), dark_mat)
		_add_simple_box(frame_root, Vector3(0.0, 0.74, -0.01), Vector3(2.56, 0.025, 0.04), kb_mat)
		_add_simple_box(frame_root, Vector3(0.0, -0.74, -0.01), Vector3(2.56, 0.025, 0.04), kb_mat)

		_vr_theater_screen = MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2.40, 1.35)
		_vr_theater_screen.mesh = qm
		var smat := StandardMaterial3D.new()
		smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		smat.albedo_texture = _vr_theater_vp.get_texture()
		_vr_theater_screen.material_override = smat
		frame_root.add_child(_vr_theater_screen)


func _mk_cam(cam_name: String, fov_deg: float, pos: Vector3, look_target: Vector3) -> Camera3D:
	var c := Camera3D.new()
	c.name = cam_name
	c.fov = fov_deg
	c.position = pos
	_cutscene_root.add_child(c)
	c.look_at(look_target, Vector3.UP)
	return c


func _make_cryo_bubbles(pos: Vector3, amount_n: int = 12) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = amount_n
	p.lifetime = 2.2
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	p.emission_ring_radius = 0.62
	p.emission_ring_inner_radius = 0.15
	p.emission_ring_height = 0.10
	p.direction = Vector3.UP
	p.spread = 8.0
	p.gravity = Vector3(0.0, 0.18, 0.0)
	p.initial_velocity_min = 0.45
	p.initial_velocity_max = 0.92
	var sm := SphereMesh.new()
	sm.radius = 0.028
	sm.height = 0.056
	sm.radial_segments = 6
	sm.rings = 4
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(0.45, 1.0, 0.78, 0.72)
	sm.material = bmat
	p.mesh = sm
	return p


func _build_vent_stalker_backlight() -> Node3D:
	var root := Node3D.new()
	# Deep crimson-amber rim backlight inside the hollow air duct illuminating the crouched Runner S-01!
	var rim := OmniLight3D.new()
	rim.position = Vector3(0.35, 0.28, 0.0)
	rim.light_color = Color(1.0, 0.34, 0.10)
	rim.light_energy = 2.8
	rim.omni_range = 3.4
	root.add_child(rim)
	var front_fill := OmniLight3D.new()
	front_fill.position = Vector3(-0.62, -0.05, 0.12)
	front_fill.light_color = Color(0.82, 0.96, 0.55)
	front_fill.light_energy = 0.65
	front_fill.omni_range = 2.0
	root.add_child(front_fill)
	return root


func _create_soft_smoke_tex() -> ImageTexture:
	var sz := 64
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in sz:
		for x in sz:
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var r2 := dx * dx + dy * dy
			var a := clampf(exp(-r2 * 3.8) - 0.02, 0.0, 1.0)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)


func _create_lab_monitor_tex(is_breach: bool) -> ImageTexture:
	# High-res procedural Bio-Lab telemetry screen with live ECG heartbeat waveforms & grid!
	var w := 256
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color(0.18, 0.02, 0.025) if is_breach else Color(0.02, 0.09, 0.14)
	var grid := Color(0.34, 0.07, 0.07) if is_breach else Color(0.05, 0.22, 0.30)
	var trace := Color(1.0, 0.28, 0.18) if is_breach else Color(0.24, 1.0, 0.78)
	var trace2 := Color(1.0, 0.56, 0.16) if is_breach else Color(0.24, 0.88, 1.0)
	for y in h:
		for x in w:
			var col := bg
			if (x % 16 == 0) or (y % 16 == 0):
				col = grid
			# Upper ECG trace (S-01 vitals: calm steady pulse vs erratic violent spike!)
			var fx := float(x) / float(w)
			var y1 := 48.0
			if is_breach:
				y1 += sin(fx * 62.0) * 18.0 + sin(fx * 19.0) * 8.0
			else:
				var cyc := fmod(fx * 4.0, 1.0)
				if cyc > 0.42 and cyc < 0.48:
					y1 -= 22.0
				elif cyc >= 0.48 and cyc < 0.53:
					y1 += 10.0
			if absf(float(y) - y1) < 2.2:
				col = trace
			# Lower ECG trace (S-02 cryo pressure)
			var y2 := 94.0
			if is_breach:
				y2 += cos(fx * 48.0) * 14.0
			else:
				y2 += sin(fx * 12.0) * 5.0
			if absf(float(y) - y2) < 2.0:
				col = trace2
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _set_lab_exit_door_open(open_t: float) -> void:
	var t := clampf(open_t, 0.0, 1.0)
	if _cutscene_lab_exit_l != null and is_instance_valid(_cutscene_lab_exit_l):
		_cutscene_lab_exit_l.position.z = lerpf(2.00, 0.25, t)
	if _cutscene_lab_exit_r != null and is_instance_valid(_cutscene_lab_exit_r):
		_cutscene_lab_exit_r.position.z = lerpf(3.60, 5.35, t)


func _spawn_soft_vapor_burst(world_pos: Vector3, tint: Color, puff_count: int = 16, puff_size: float = 0.85, heavy_floor_fog: bool = false) -> void:
	if _cutscene_root == null:
		return
	var mist := CPUParticles3D.new()
	mist.position = world_pos
	mist.one_shot = true
	mist.explosiveness = 0.72
	mist.amount = puff_count
	mist.lifetime = 2.2
	mist.direction = Vector3(0.0, -0.18 if heavy_floor_fog else 0.22, 0.65)
	mist.spread = 88.0
	mist.gravity = Vector3(0.0, -0.45 if heavy_floor_fog else 0.14, 0.0)
	mist.initial_velocity_min = 0.45
	mist.initial_velocity_max = 1.45
	var qm := QuadMesh.new()
	qm.size = Vector2(puff_size, puff_size)
	var mmat := StandardMaterial3D.new()
	mmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mmat.albedo_texture = _create_soft_smoke_tex()
	mmat.albedo_color = tint
	qm.material = mmat
	mist.mesh = qm
	_cutscene_root.add_child(mist)
	mist.emitting = true


func _spawn_pod_shatter_vfx(world_pos: Vector3) -> void:
	if _cutscene_root == null:
		return
	# 1) Thin translucent triangular crystalline glass shards bursting outward (ZERO flat white squares!)
	var shards := CPUParticles3D.new()
	shards.position = world_pos
	shards.one_shot = true
	shards.explosiveness = 0.94
	shards.amount = 32
	shards.lifetime = 1.35
	shards.direction = Vector3(0.0, 0.22, 0.75)
	shards.spread = 76.0
	shards.gravity = Vector3(0.0, -9.8, 0.0)
	shards.initial_velocity_min = 2.6
	shards.initial_velocity_max = 5.8
	shards.angular_velocity_min = -420.0
	shards.angular_velocity_max = 420.0
	var pm := PrismMesh.new()
	pm.left_to_right = 0.35
	pm.size = Vector3(0.075, 0.145, 0.008)
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.56, 0.92, 0.86, 0.50)
	smat.roughness = 0.08
	smat.metallic = 0.25
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pm.material = smat
	shards.mesh = pm
	_cutscene_root.add_child(shards)
	shards.emitting = true

	# Scattered translucent glass shards resting cleanly on the Bio-Lab floor in front of shattered pod!
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(world_pos.x * 100.0)) + 17
	for _gi in range(14):
		var gm := MeshInstance3D.new()
		var gp := PrismMesh.new()
		gp.left_to_right = rng.randf_range(0.15, 0.85)
		gp.size = Vector3(rng.randf_range(0.07, 0.17), rng.randf_range(0.09, 0.22), 0.006)
		gm.mesh = gp
		gm.material_override = smat
		gm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var ang := rng.randf_range(-0.95, 0.95)
		var dist := rng.randf_range(1.18, 2.35)
		gm.position = Vector3(world_pos.x + sin(ang) * dist, 0.005, world_pos.z + cos(ang) * dist)
		gm.rotation_degrees = Vector3(90.0, rng.randf_range(0.0, 360.0), 0.0)
		_cutscene_root.add_child(gm)

	# 2) Heavy cold cryo-vapor cloud settling LOW across the floor (never floats through the solid pod roof!)
	_spawn_soft_vapor_burst(world_pos + Vector3(0.0, -0.78, 0.20), Color(0.28, 0.88, 0.62, 0.20), 14, 0.84, true)
	SlekMonsterVFX.spawn_armor_sparks(_cutscene_root, world_pos, Vector3(-0.4, 0.3, 0.85))


func _spawn_cutscene_actor(scene: PackedScene, pos: Vector3, yaw_deg: float, clip: String) -> SlekMonsterActor:
	var m := scene.instantiate() as SlekMonsterActor
	m.ai_active = false
	m.position = pos
	m.rotation_degrees = Vector3(0.0, yaw_deg, 0.0)
	_cutscene_root.add_child(m)
	m._set_combat_colliders_enabled(false)
	for lbl in m.find_children("*", "Label3D", true, false):
		(lbl as Label3D).visible = false
	m.play_clip(clip, 0.05)
	return m


func _activate_cutscene_camera(cam: Camera3D) -> void:
	if player_rig.is_openxr_active and _vr_theater_vp != null:
		if cam.get_parent() != _vr_theater_vp:
			var gx := cam.global_transform
			cam.reparent(_vr_theater_vp)
			cam.global_transform = gx
		cam.current = true
	else:
		player_rig.xr_camera.current = false
		for c in [_cam_00_institute_overview, _cam_01a_lab_wide, _cam_01b_lab_breach, _cam_02_corridor, _cam_03a_door_slam, _cam_03b_vent_tease, _cam_03c_armory_hero]:
			if c != null:
				c.current = (c == cam)


func _set_player_rig_visuals_visible(vis: bool) -> void:
	if player_rig == null:
		return
	if player_rig.body_visual != null:
		player_rig.body_visual.visible = vis
	if player_rig.left_hand != null:
		player_rig.left_hand.visible = vis
	if player_rig.right_hand != null:
		player_rig.right_hand.visible = vis
	if player_rig.left_ammo_pouch != null:
		player_rig.left_ammo_pouch.visible = vis
	if player_rig.right_holster != null:
		player_rig.right_holster.visible = vis


func _set_cutscene_subtitle(speaker: String, speaker_col: Color, line_th: String) -> void:
	if _cctv_speaker_lbl != null:
		_cctv_speaker_lbl.text = speaker
		_cctv_speaker_lbl.modulate = speaker_col
	if _cctv_sub_lbl != null:
		_cctv_sub_lbl.text = line_th


func _start_opening_cutscene() -> void:
	state = StageState.OPENING_CUTSCENE
	_state_timer = 0.0
	_cutscene_clock_sec = 0.0
	_cutscene_shot = 0
	_cutscene_red_pulse_active = false
	_clear_monsters()
	player_rig.set_choreographer_override(true)
	_set_player_rig_visuals_visible(false)
	if _cctv_overlay != null:
		_cctv_overlay.visible = true
	if _player_hud_card != null:
		_player_hud_card.visible = false
	if _death_overlay != null:
		_death_overlay.visible = false
	if _victory_card != null:
		_victory_card.visible = false

	_build_cutscene_diorama_and_cameras()
	armory.set_holo_board_visible(false) # Keep cutscene 100% pure cinema — restore HoloBoard cleanly on gameplay start!
	_play_shot_0_institute_overview()


func _kill_shot_tweens() -> void:
	for t in _cutscene_tweens:
		if t != null and t.is_valid():
			t.kill()
	_cutscene_tweens.clear()


func _schedule_sprint_footsteps(step_count: int, interval_sec: float, shot_id: int, start_delay: float = 0.0, vol_db: float = -9.0) -> void:
	var ftw := create_tween()
	if start_delay > 0.01:
		ftw.tween_interval(start_delay)
	for si in range(step_count):
		ftw.tween_callback(func():
			if state == StageState.OPENING_CUTSCENE and _cutscene_shot == shot_id and sfx != null:
				sfx.play("footstep_sprint", vol_db, 0.94 + float(si % 2) * 0.12)
		)
		ftw.tween_interval(interval_sec)
	_cutscene_tweens.append(ftw)


# --- SHOT 0 (0.0s -> 2.7s): GRAND BLOCKBUSTER ESTABLISHING — ARES MARS RESEARCH INSTITUTE MEGA-HALL! ---
func _play_shot_0_institute_overview() -> void:
	_kill_shot_tweens()
	_cutscene_shot = 0
	if _cutscene_root != null:
		var ml := _cutscene_root.get_node_or_null("BioContainmentMegaLab")
		if ml != null:
			ml.visible = true
	_cutscene_red_pulse_active = false
	_activate_cutscene_camera(_cam_00_institute_overview)
	armory.set_lighting_state("blackout")
	_cutscene_lab_light.visible = true
	_cutscene_lab_light.light_energy = 2.35
	_cutscene_lab_fill.visible = true
	_cutscene_lab_fill.light_energy = 1.65
	_cutscene_lab_red.visible = false
	_cutscene_lab_red.light_energy = 0.0
	if _cutscene_lab_red_2 != null:
		_cutscene_lab_red_2.visible = false
		_cutscene_lab_red_2.light_energy = 0.0
	if _cutscene_lab_spot_desk != null:
		_cutscene_lab_spot_desk.visible = true
		_cutscene_lab_spot_desk.light_color = Color(0.86, 0.96, 1.0)
		_cutscene_lab_spot_desk.light_energy = 5.4
	if _cutscene_lab_spot_pods != null:
		_cutscene_lab_spot_pods.visible = true
		_cutscene_lab_spot_pods.light_color = Color(0.45, 0.98, 0.80)
		_cutscene_lab_spot_pods.light_energy = 6.2
	if _cutscene_lab_spot_titan != null:
		_cutscene_lab_spot_titan.visible = true
		_cutscene_lab_spot_titan.light_color = Color(1.0, 0.76, 0.34)
		_cutscene_lab_spot_titan.light_energy = 6.8
	if _cutscene_lab_exit_light != null:
		_cutscene_lab_exit_light.visible = false
		_cutscene_lab_exit_light.light_energy = 0.0
	if _cutscene_vest_red_mat != null:
		_cutscene_vest_red_mat.emission_energy_multiplier = 0.0
	_set_lab_exit_door_open(0.0)
	_cutscene_lab_neon_mat.emission_energy_multiplier = 2.6
	for pg in _cutscene_pod_glasses:
		if is_instance_valid(pg):
			pg.visible = true
	for pb in _cutscene_pod_bubbles:
		if is_instance_valid(pb):
			pb.emitting = true
	if _cutscene_titan_glass != null:
		_cutscene_titan_glass.visible = true
	if _cutscene_titan_bubbles != null:
		_cutscene_titan_bubbles.emitting = true
	_cutscene_vent_eyes.visible = false

	# Show all 9 Mega-Lab specimens inside their glowing Cryo-Chambers (hide corridor/door/vent actors)
	for ai in range(_cutscene_monsters.size()):
		if is_instance_valid(_cutscene_monsters[ai]):
			_cutscene_monsters[ai].visible = (ai < 9)

	# Alive industrial world: overhead yellow gantry crane trolley smoothly glides across the Mega-Hall!
	if _cutscene_crane_trolley != null and is_instance_valid(_cutscene_crane_trolley):
		_cutscene_crane_trolley.position.x = -2.4
		var ctw := create_tween()
		ctw.tween_property(_cutscene_crane_trolley, "position:x", 2.4, 3.2).set_ease(Tween.EASE_IN_OUT)
		_cutscene_tweens.append(ctw)

	_cutscene_ellie.position = Vector3(1.25, 0.0, -92.00)
	_cutscene_ellie.rotation_degrees = Vector3(0.0, 178.0, 0.0)
	_cutscene_ellie.reset_motion_tracker()
	_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.TYPING_CONSOLE)

	_cctv_cam_lbl.text = "CAM-00 : สถาบันวิจัยแอรีส ดาวอังคาร — โถงกักกันชีวภาพขนาดยักษ์ชั้น B3"
	_set_cutscene_subtitle(
		"ARES MARS RESEARCH INSTITUTE  —  SUB-LEVEL B3 [ลึกจากผิวดาวอังคาร 140 เมตร]",
		Color(0.45, 0.94, 1.0),
		"\"สถาบันวิจัยชีวภาพแอรีส... ศูนย์กักกันสิ่งมีชีวิตกลายพันธุ์ดาวอังคารทั้ง 9 ตู้ ลึกสุดในชั้นใต้ดิน B3 — ห่างจากห้องนิรภัยอาวุธกว่า 40 เมตร\""
	)
	if sfx != null:
		sfx.set_music_bed("lab_calm", 0.7, -11.0)
		sfx.play("cinematic_braam", -4.5, 0.95)

	_fade_rect.color.a = 1.0
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.55)
	_cutscene_tweens.append(tw)


# --- SHOT 1 (2.7s -> 5.9s): CALM COMMAND DECK -> SUDDEN BLACKOUT & J-CUT RED ALERT SIREN! ---
func _play_shot_1_lab_calm() -> void:
	_kill_shot_tweens()
	_cutscene_shot = 1
	_cutscene_red_pulse_active = false
	var ftw := create_tween()
	# Snappy 0.06s VR-safe blink cut (zero sluggish black pause!)
	ftw.tween_property(_fade_rect, "color:a", 0.94, 0.06)
	ftw.tween_callback(func():
		if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 1:
			return
		_activate_cutscene_camera(_cam_01a_lab_wide)
		_cutscene_ellie.position = Vector3(1.25, 0.0, -92.00)
		_cutscene_ellie.rotation_degrees = Vector3(0.0, 178.0, 0.0)
		_cutscene_ellie.reset_motion_tracker()
		_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.TYPING_CONSOLE)
		if _cutscene_side_mon_lbl != null:
			_cutscene_side_mon_lbl.text = "ARES REACTOR\n100% NOMINAL"
			_cutscene_side_mon_lbl.modulate = Color(0.44, 0.98, 1.0)
		_cctv_cam_lbl.text = "CAM-01A : แท่นบัญชาการวิจัยชั้น B3 (COMMAND DECK)"
		_set_cutscene_subtitle(
			"ดร.เอลลี่  [หัวหน้าทีมวิจัยชีวภาพ — สถานีแอรีส]",
			Color(0.36, 0.94, 1.0),
			"\"บันทึกวันที่ 142... ตู้กักกันทั้ง 9 ตู้รวมถึงร่างต้นแบบ S-03 ยังคงสงบดี อีกไม่กี่สัปดาห์ก็จะได้กลับไปหาลูกชายบนโลกแล้ว\""
		)
		if sfx != null:
			sfx.play("console_beep", -9.0, 1.0)
	)
	ftw.tween_property(_fade_rect, "color:a", 0.0, 0.08)
	ftw.tween_interval(1.30)
	# Dramatic cascading substation power blackout!
	ftw.tween_callback(func():
		if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 1:
			return
		_cutscene_lab_light.light_energy = 0.22
		if _cutscene_lab_spot_desk != null:
			_cutscene_lab_spot_desk.light_energy = 1.0
		_cutscene_lab_neon_mat.emission_energy_multiplier = 0.25
		_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.IDLE_CALM, -44.0, -8.0)
		if sfx != null:
			sfx.play("power_down", -2.0, 1.0)
			sfx.play("pa_alert_chime", -4.5, 1.0)
		_set_cutscene_subtitle(
			"ดร.เอลลี่",
			Color(1.0, 0.88, 0.45),
			"\"เดี๋ยวก่อน... ไฟโถงหลักดับลงทีละแถบ?! เตาปฏิกรณ์หลักของสถาบันขัดข้อง!\""
		)
	)
	ftw.tween_interval(0.28)
	ftw.tween_callback(func():
		if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 1:
			_cutscene_lab_light.light_energy = 1.25
			if _cutscene_lab_spot_desk != null:
				_cutscene_lab_spot_desk.light_energy = 3.8
			_cutscene_lab_neon_mat.emission_energy_multiplier = 1.6
	)
	ftw.tween_interval(0.22)
	ftw.tween_callback(func():
		if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 1:
			_cutscene_lab_light.light_energy = 0.05
			_cutscene_lab_fill.light_energy = 0.14
			if _cutscene_lab_spot_desk != null:
				_cutscene_lab_spot_desk.light_energy = 0.65
			if _cutscene_lab_spot_pods != null:
				_cutscene_lab_spot_pods.light_energy = 0.45
			_cutscene_lab_neon_mat.emission_energy_multiplier = 0.04
			_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.SHOCK_RECOIL)
	)
	ftw.tween_interval(0.55)
	# Hollywood Audio J-Cut: Urgent Red-Alert Klaxon begins screaming 0.35s BEFORE cutting into Shot 2 Breach!
	ftw.tween_callback(func():
		if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 1 and sfx != null:
			sfx.play("klaxon_alarm", -2.5, 1.0)
	)
	_cutscene_tweens.append(ftw)


# --- SHOT 2 (5.9s -> 9.8s): MASSIVE 9-UNIT CONTAINMENT BREACH! NON-STOP MOTION RIGHT THROUGH CUT! ---
func _play_shot_2_lab_breach() -> void:
	const LAB_Z := -95.0
	_kill_shot_tweens()
	_cutscene_shot = 2
	var ftw := create_tween()
	ftw.tween_property(_fade_rect, "color:a", 0.94, 0.06)
	ftw.tween_callback(func():
		if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 2:
			return
		_activate_cutscene_camera(_cam_01b_lab_breach)
		_cutscene_red_pulse_active = true
		_cutscene_lab_light.visible = false
		_cutscene_lab_light.light_energy = 0.0
		_cutscene_lab_fill.visible = false
		_cutscene_lab_fill.light_energy = 0.0
		_cutscene_lab_red.visible = true
		_cutscene_lab_red.light_energy = 4.6
		if _cutscene_lab_red_2 != null:
			_cutscene_lab_red_2.visible = true
			_cutscene_lab_red_2.light_energy = 4.2
		if _cutscene_lab_spot_desk != null:
			_cutscene_lab_spot_desk.visible = true
			_cutscene_lab_spot_desk.light_color = Color(1.0, 0.30, 0.22)
			_cutscene_lab_spot_desk.light_energy = 3.4
		if _cutscene_lab_spot_pods != null:
			_cutscene_lab_spot_pods.visible = true
			_cutscene_lab_spot_pods.light_color = Color(1.0, 0.32, 0.18)
			_cutscene_lab_spot_pods.light_energy = 5.0
		if _cutscene_lab_spot_titan != null:
			_cutscene_lab_spot_titan.visible = true
			_cutscene_lab_spot_titan.light_color = Color(1.0, 0.36, 0.12)
			_cutscene_lab_spot_titan.light_energy = 7.6
		if _cutscene_lab_exit_light != null:
			_cutscene_lab_exit_light.visible = true
			_cutscene_lab_exit_light.light_energy = 6.4
		if _cutscene_vest_red_mat != null:
			_cutscene_vest_red_mat.albedo_color = Color(1.0, 0.22, 0.12)
			_cutscene_vest_red_mat.emission_energy_multiplier = 2.8
		_cutscene_lab_neon_mat.emission_energy_multiplier = 0.08

		# Flip Telemetry Monitors, Exit Strip & ALL Pod Rings to CRITICAL RED BREACH!
		_cutscene_mon_l_mat.albedo_texture = _create_lab_monitor_tex(true)
		_cutscene_mon_r_mat.albedo_color = Color(0.38, 0.04, 0.04)
		_cutscene_mon_bar_mat.albedo_color = Color(1.0, 0.24, 0.16)
		_cutscene_mon_lbl.text = "MASS BREACH!! ALL 9 OFFLINE"
		_cutscene_mon_lbl.modulate = Color(1.0, 0.36, 0.24)
		ArmoryB3Builder.fit_label3d_to_box(_cutscene_mon_lbl, 0.94, 0.14, 0.00105)
		if _cutscene_side_mon_lbl != null:
			_cutscene_side_mon_lbl.text = "POWER: 0%\nEVAC AIRLOCK OPEN"
			_cutscene_side_mon_lbl.modulate = Color(1.0, 0.32, 0.22)
			ArmoryB3Builder.fit_label3d_to_box(_cutscene_side_mon_lbl, 0.50, 0.28, 0.00102)
		_cutscene_pod_ring_mat.albedo_color = Color(1.0, 0.20, 0.12)
		_cutscene_pod_ring_mat.emission = Color(1.0, 0.18, 0.10)
		if _cutscene_titan_ring_mat != null:
			_cutscene_titan_ring_mat.albedo_color = Color(1.0, 0.22, 0.08)
			_cutscene_titan_ring_mat.emission = Color(1.0, 0.18, 0.06)
		if _cutscene_lab_exit_strip_mat != null:
			_cutscene_lab_exit_strip_mat.albedo_color = Color(1.0, 0.30, 0.14)
			_cutscene_lab_exit_strip_mat.emission = Color(1.0, 0.26, 0.10)

		# Switch to HEART-POUNDING BLOCKBUSTER HORROR CHASE SCORE + Multi-Pulse Red Alert Klaxons & Hi-Lo Siren!
		if sfx != null:
			sfx.set_music_bed("breach_chase", 0.30, -9.0)
			sfx.play("cinematic_braam", -3.5, 0.88)
			sfx.play("glass_shatter", -1.5, 1.0)
			sfx.play("klaxon_alarm", -2.5, 1.0)
			sfx.play("pa_alert_chime", -4.0, 1.05)
			sfx.play("monster_roar", -3.0, 1.52)

		# FAIL-SAFE EVACUATION OVERRIDE: Massive Right Exit Airlock WHOOSHES WIDE OPEN!
		_set_lab_exit_door_open(0.0)
		var door_tw := create_tween()
		door_tw.tween_method(_set_lab_exit_door_open, 0.0, 1.0, 0.46).set_ease(Tween.EASE_OUT)
		_cutscene_tweens.append(door_tw)

		# Cascading MASS BREACH SHATTER across ALL 8 Cryo-Pods + Central Giant Titan Vault UNIT-00!
		for sh_i in [2, 3, 4]:
			if sh_i < _cutscene_pod_glasses.size() and is_instance_valid(_cutscene_pod_glasses[sh_i]):
				_cutscene_pod_glasses[sh_i].visible = false
			if sh_i < _cutscene_pod_bubbles.size() and is_instance_valid(_cutscene_pod_bubbles[sh_i]):
				_cutscene_pod_bubbles[sh_i].emitting = false
		_spawn_pod_shatter_vfx(Vector3(-2.40, 1.65, LAB_Z - 4.60))
		_spawn_pod_shatter_vfx(Vector3( 2.80, 1.65, LAB_Z - 4.60))
		_spawn_pod_shatter_vfx(Vector3( 6.20, 1.65, LAB_Z - 4.60))
		var cascade_tw := create_tween()
		cascade_tw.tween_interval(0.22)
		cascade_tw.tween_callback(func():
			if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 2:
				for sh_i in [0, 1, 5, 6, 7]:
					if sh_i < _cutscene_pod_glasses.size() and is_instance_valid(_cutscene_pod_glasses[sh_i]):
						_cutscene_pod_glasses[sh_i].visible = false
					if sh_i < _cutscene_pod_bubbles.size() and is_instance_valid(_cutscene_pod_bubbles[sh_i]):
						_cutscene_pod_bubbles[sh_i].emitting = false
				_spawn_pod_shatter_vfx(Vector3(-5.80, 1.65, LAB_Z - 4.60))
				_spawn_pod_shatter_vfx(Vector3( 6.00, 1.65, LAB_Z - 9.80))
				if sfx != null:
					sfx.play("glass_shatter", -2.5, 1.15)
		)
		cascade_tw.tween_interval(1.55)
		cascade_tw.tween_callback(func():
			if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 2 and sfx != null:
				sfx.play("evac_siren", -3.5, 1.0)
		)
		_cutscene_tweens.append(cascade_tw)

		# Show all 9 Mega-Lab specimens (indices 0..8), hide corridor/door/vent actors
		for ai in range(_cutscene_monsters.size()):
			if is_instance_valid(_cutscene_monsters[ai]):
				_cutscene_monsters[ai].visible = (ai < 9)

		# 6) ALL 5 WING SPECIMENS (m[4..8]: POD-01, POD-02, POD-06, POD-07, POD-08) BREAK OUT OFF THEIR PEDESTALS & SURGE WITH ZERO COLLISIONS!
		var bg1 := _cutscene_monsters[4] # POD-01 Runner (far front-left -> leaps early south-east clear of left bay & BgM2, then sprints east!)
		if is_instance_valid(bg1):
			bg1.position = Vector3(-9.20, 0.34, LAB_Z - 4.60)
			bg1.rotation_degrees = Vector3(0.0, 34.0, 0.0)
			bg1.play_clip("lunge_telegraph", 0.05, 1.0, true)
			var tw_bg1 := create_tween()
			tw_bg1.tween_interval(0.28)
			tw_bg1.tween_callback(func():
				if is_instance_valid(bg1) and _cutscene_shot == 2:
					bg1.play_clip("lunge_attack", 0.04, 1.05, true)
			)
			tw_bg1.tween_property(bg1, "position:x", -5.85, 0.58)
			tw_bg1.parallel().tween_property(bg1, "position:z", LAB_Z + 0.50, 0.58)
			tw_bg1.parallel().tween_method(func(t: float):
				if is_instance_valid(bg1):
					bg1.position.y = lerpf(0.34, 0.0, t * t) + sin(t * PI) * 0.38
			, 0.0, 1.0, 0.58)
			tw_bg1.tween_callback(func():
				if is_instance_valid(bg1) and _cutscene_shot == 2:
					bg1.position.y = 0.0
					bg1.play_clip("sprint", 0.06, 1.08)
			)
			tw_bg1.tween_property(bg1, "rotation_degrees:y", 66.0, 0.14)
			tw_bg1.parallel().tween_property(bg1, "position", Vector3(-2.10, 0.0, LAB_Z + 2.30), 3.15)
			_cutscene_tweens.append(tw_bg1)

		var bg2 := _cutscene_monsters[5] # POD-02 Bomber (front-left hero wing — steps off POD-02 cleanly right after BgM1 clears & lumbers forward-right!)
		if is_instance_valid(bg2):
			bg2.position = Vector3(-5.80, 0.34, LAB_Z - 4.60)
			bg2.rotation_degrees = Vector3(0.0, 12.0, 0.0)
			bg2.play_clip("waddle_walk", 0.06, 1.15)
			var tw_bg2 := create_tween()
			tw_bg2.tween_interval(0.70)
			tw_bg2.tween_property(bg2, "position", Vector3(-5.55, 0.34, LAB_Z - 2.60), 0.92)
			tw_bg2.tween_property(bg2, "position", Vector3(-5.48, 0.0, LAB_Z - 2.42), 0.24).set_ease(Tween.EASE_IN)
			tw_bg2.tween_property(bg2, "rotation_degrees:y", 58.0, 0.22)
			tw_bg2.parallel().tween_property(bg2, "position", Vector3(-2.55, 0.0, LAB_Z - 0.85), 2.35)
			_cutscene_tweens.append(tw_bg2)

		var bg3 := _cutscene_monsters[6] # POD-06 Runner (rear far-left -> leaps out to wide 3.58m far-left wing x=-11.65 & sprints south!)
		if is_instance_valid(bg3):
			bg3.position = Vector3(-9.00, 0.34, LAB_Z - 9.80)
			bg3.rotation_degrees = Vector3(0.0, -44.0, 0.0)
			bg3.play_clip("lunge_telegraph", 0.05, 1.0, true)
			var tw_bg3 := create_tween()
			tw_bg3.tween_interval(0.56)
			tw_bg3.tween_callback(func():
				if is_instance_valid(bg3) and _cutscene_shot == 2:
					bg3.play_clip("lunge_attack", 0.04, 1.06, true)
			)
			tw_bg3.tween_property(bg3, "position:x", -11.65, 0.56)
			tw_bg3.parallel().tween_property(bg3, "position:z", LAB_Z - 7.35, 0.56)
			tw_bg3.parallel().tween_method(func(t: float):
				if is_instance_valid(bg3):
					bg3.position.y = lerpf(0.34, 0.0, t * t) + sin(t * PI) * 0.28
			, 0.0, 1.0, 0.56)
			tw_bg3.tween_callback(func():
				if is_instance_valid(bg3) and _cutscene_shot == 2:
					bg3.position.y = 0.0
					bg3.play_clip("sprint", 0.06, 1.06)
			)
			tw_bg3.tween_property(bg3, "rotation_degrees:y", 2.0, 0.14)
			tw_bg3.parallel().tween_property(bg3, "position", Vector3(-11.75, 0.0, LAB_Z - 2.65), 2.85)
			_cutscene_tweens.append(tw_bg3)

		var bg4 := _cutscene_monsters[7] # POD-07 Bomber (rear mid-left -> steps down into center of cross-aisle z=-6.82 & lumbers east!)
		if is_instance_valid(bg4):
			bg4.position = Vector3(-5.20, 0.34, LAB_Z - 9.80)
			bg4.rotation_degrees = Vector3(0.0, 12.0, 0.0)
			bg4.play_clip("waddle_walk", 0.06, 1.12)
			var tw_bg4 := create_tween()
			tw_bg4.tween_interval(0.34)
			tw_bg4.tween_property(bg4, "position", Vector3(-4.85, 0.34, LAB_Z - 7.04), 0.92)
			tw_bg4.tween_property(bg4, "position", Vector3(-4.75, 0.0, LAB_Z - 6.82), 0.24).set_ease(Tween.EASE_IN)
			tw_bg4.tween_property(bg4, "rotation_degrees:y", 90.0, 0.22)
			tw_bg4.parallel().tween_property(bg4, "position", Vector3(-2.25, 0.0, LAB_Z - 6.82), 2.40)
			_cutscene_tweens.append(tw_bg4)

		var bg5 := _cutscene_monsters[8] # POD-08 Runner (rear right -> surges down wide outer-right highway x=+10.65 clear of LabBomber1 & LabRunner1!)
		if is_instance_valid(bg5):
			bg5.position = Vector3(6.00, 0.34, LAB_Z - 9.80)
			bg5.rotation_degrees = Vector3(0.0, 48.0, 0.0)
			bg5.play_clip("lunge_telegraph", 0.05, 1.0, true)
			var tw_bg5 := create_tween()
			tw_bg5.tween_interval(0.42)
			tw_bg5.tween_callback(func():
				if is_instance_valid(bg5) and _cutscene_shot == 2:
					bg5.play_clip("lunge_attack", 0.04, 1.12, true)
			)
			tw_bg5.tween_property(bg5, "position:x", 9.85, 0.58)
			tw_bg5.parallel().tween_property(bg5, "position:z", LAB_Z - 6.85, 0.58)
			tw_bg5.parallel().tween_method(func(t: float):
				if is_instance_valid(bg5):
					bg5.position.y = lerpf(0.34, 0.0, t * t) + sin(t * PI) * 0.28
			, 0.0, 1.0, 0.58)
			tw_bg5.tween_callback(func():
				if is_instance_valid(bg5) and _cutscene_shot == 2:
					bg5.position.y = 0.0
					bg5.play_clip("sprint", 0.06, 1.16)
			)
			tw_bg5.tween_property(bg5, "rotation_degrees:y", 7.0, 0.14)
			tw_bg5.parallel().tween_property(bg5, "position", Vector3(10.65, 0.0, LAB_Z - 0.85), 3.05)
			_cutscene_tweens.append(tw_bg5)

		_cctv_cam_lbl.text = "CAM-01B : [CRITICAL BREACH] ตู้กักกันทั้งโถงแตกออก! [EVAC AIRLOCK OPEN]"
		_set_cutscene_subtitle(
			"ระบบฉุกเฉินสถาบันแอรีส  [MASS CONTAINMENT FAILURE]",
			Color(1.0, 0.36, 0.26),
			"\"[คำเตือนระดับสูงสุด] ตู้กักกันทั้ง 9 ตู้และกรงขัง UNIT-00 พังทลาย! เปิดประตูหนีไฟสู่โถงทางเดิน B3 อัตโนมัติ!\""
		)

		# 1) BELIEVABLE NON-STOP ESCAPE (runs continuously right through the 3.90s cut -> ZERO frozen standing!):
		_cutscene_ellie.position = Vector3(1.25, 0.0, LAB_Z + 3.00)
		_cutscene_ellie.rotation_degrees = Vector3(0.0, 130.0, 0.0)
		_cutscene_ellie.reset_motion_tracker()
		_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.SHOCK_RECOIL)
		var etw := create_tween()
		etw.tween_property(_cutscene_ellie, "position", Vector3(2.05, 0.0, LAB_Z + 3.40), 0.24).set_ease(Tween.EASE_OUT)
		etw.tween_callback(func():
			if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 2:
				_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.SPRINT_FLEE)
		)
		etw.tween_property(_cutscene_ellie, "rotation_degrees:y", 93.0, 0.14)
		etw.parallel().tween_property(_cutscene_ellie, "position", Vector3(17.40, 0.0, LAB_Z + 2.80), 3.75)
		_cutscene_tweens.append(etw)
		_schedule_sprint_footsteps(12, 0.28, 2, 0.28, -9.0)

		# 2) HERO RUNNER #2 (m[1], POD-04): leaps onto concourse, aligns dead-center with airlock & sprints through cut (3.8m behind Ellie)!
		var r2 := _cutscene_monsters[1]
		if is_instance_valid(r2):
			r2.position = Vector3(2.80, 0.34, LAB_Z - 4.60)
			r2.rotation_degrees = Vector3(0.0, 42.0, 0.0)
			r2.play_clip("lunge_telegraph", 0.05, 1.0, true)
			var r2tw := create_tween()
			r2tw.tween_interval(0.52)
			r2tw.tween_callback(func():
				if is_instance_valid(r2) and _cutscene_shot == 2:
					r2.play_clip("lunge_attack", 0.04, 1.08, true)
					if sfx != null:
						sfx.play("monster_roar", -4.0, 1.62)
			)
			r2tw.tween_property(r2, "position:x", 4.35, 0.54)
			r2tw.parallel().tween_property(r2, "position:z", LAB_Z - 0.55, 0.54)
			r2tw.parallel().tween_method(func(t: float):
				if is_instance_valid(r2):
					r2.position.y = lerpf(0.34, 0.0, t * t) + sin(t * PI) * 0.28
			, 0.0, 1.0, 0.54)
			r2tw.tween_callback(func():
				if is_instance_valid(r2) and _cutscene_shot == 2:
					r2.position.y = 0.0
					r2.play_clip("sprint", 0.06, 1.12)
					if sfx != null:
						sfx.play("heavy_slam", -11.0, 1.55)
			)
			r2tw.tween_property(r2, "rotation_degrees:y", 44.0, 0.14)
			r2tw.parallel().tween_property(r2, "position", Vector3(7.45, 0.0, LAB_Z + 2.75), 0.92)
			r2tw.tween_property(r2, "rotation_degrees:y", 90.0, 0.12)
			r2tw.parallel().tween_property(r2, "position", Vector3(13.60, 0.0, LAB_Z + 2.75), 2.15)
			_cutscene_tweens.append(r2tw)

		# 3) HERO RUNNER #1 (m[0], POD-03 left): leaps SECOND cleanly behind Runner #2 & gallops non-stop right through cut!
		var r1 := _cutscene_monsters[0]
		if is_instance_valid(r1):
			r1.position = Vector3(-2.40, 0.34, LAB_Z - 4.60)
			r1.rotation_degrees = Vector3(0.0, 38.0, 0.0)
			r1.play_clip("lunge_telegraph", 0.05, 1.0, true)
			var r1tw := create_tween()
			r1tw.tween_interval(0.86)
			r1tw.tween_callback(func():
				if is_instance_valid(r1) and _cutscene_shot == 2:
					r1.play_clip("lunge_attack", 0.04, 1.05, true)
					if sfx != null:
						sfx.play("monster_roar", -4.5, 1.46)
			)
			r1tw.tween_property(r1, "position:x", -0.55, 0.56)
			r1tw.parallel().tween_property(r1, "position:z", LAB_Z - 0.65, 0.56)
			r1tw.parallel().tween_method(func(t: float):
				if is_instance_valid(r1):
					r1.position.y = lerpf(0.34, 0.0, t * t) + sin(t * PI) * 0.28
			, 0.0, 1.0, 0.56)
			r1tw.tween_callback(func():
				if is_instance_valid(r1) and _cutscene_shot == 2:
					r1.position.y = 0.0
					r1.play_clip("sprint", 0.06, 1.10)
			)
			r1tw.tween_property(r1, "rotation_degrees:y", 72.0, 0.14)
			r1tw.parallel().tween_property(r1, "position", Vector3(9.40, 0.0, LAB_Z + 2.85), 2.70)
			_cutscene_tweens.append(r1tw)

		# 4) HERO BOMBER #1 (m[2], POD-05 right): steps off cleanly AFTER Runner #2 passes -> lumbers continuously through cut!
		var b1 := _cutscene_monsters[2]
		if is_instance_valid(b1):
			b1.position = Vector3(6.20, 0.34, LAB_Z - 4.60)
			b1.rotation_degrees = Vector3(0.0, 14.0, 0.0)
			b1.play_clip("waddle_walk", 0.08)
			var btw := create_tween()
			btw.tween_interval(1.55)
			btw.tween_property(b1, "position", Vector3(6.45, 0.34, LAB_Z - 2.55), 0.90)
			btw.tween_property(b1, "position", Vector3(6.52, 0.0, LAB_Z - 2.40), 0.30).set_ease(Tween.EASE_IN)
			btw.tween_property(b1, "rotation_degrees:y", 36.0, 0.24)
			btw.parallel().tween_property(b1, "position", Vector3(7.65, 0.0, LAB_Z - 0.85), 1.65)
			_cutscene_tweens.append(btw)

		# 5) COLOSSAL HERO BRUTE S-03 (m[3], UNIT-00 TITAN VAULT): SHATTERS vault & stomps down Grand Promenade non-stop!
		var br := _cutscene_monsters[3]
		if is_instance_valid(br):
			br.position = Vector3(0.20, 0.42, LAB_Z - 10.00)
			br.rotation_degrees = Vector3(0.0, 4.0, 0.0)
			br.play_clip("core_enrage_roar", 0.06, 1.0, true)
			var brtw := create_tween()
			brtw.tween_interval(0.45)
			brtw.tween_callback(func():
				if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 2:
					if _cutscene_titan_glass != null:
						_cutscene_titan_glass.visible = false
					if _cutscene_titan_bubbles != null:
						_cutscene_titan_bubbles.emitting = false
					_spawn_pod_shatter_vfx(Vector3(0.20, 2.35, LAB_Z - 8.20))
					if sfx != null:
						sfx.play("glass_shatter", -1.0, 0.72)
						sfx.play("brute_bellow", -1.5, 1.0)
			)
			brtw.tween_interval(0.32)
			brtw.tween_callback(func():
				if is_instance_valid(br) and _cutscene_shot == 2:
					br.play_clip("enrage_charge", 0.08, 1.0)
			)
			# Clean vault rim clearance (y >= 0.43 until rear clears r=2.05m pedestal at z >= LAB_Z - 6.18!)
			brtw.tween_property(br, "position:z", LAB_Z - 6.18, 1.10)
			brtw.parallel().tween_method(func(t: float):
				if is_instance_valid(br):
					br.position.y = 0.43 + sin(t * PI) * 0.24
			, 0.0, 1.0, 1.10)
			brtw.tween_property(br, "position", Vector3(0.20, 0.0, LAB_Z - 5.82), 0.25).set_ease(Tween.EASE_IN)
			brtw.tween_callback(func():
				if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 2 and sfx != null:
					sfx.play("heavy_slam", -2.0, 0.66)
			)
			brtw.tween_property(br, "position", Vector3(0.20, 0.0, LAB_Z - 2.40), 1.95)
			_cutscene_tweens.append(brtw)
	)
	ftw.tween_property(_fade_rect, "color:a", 0.0, 0.08)
	_cutscene_tweens.append(ftw)


# --- SHOT 3 (9.8s -> 13.3s): 34-METER BLOCKBUSTER CORRIDOR MARATHON CHASE (NON-STOP ACTION CUT!) ---
func _play_shot_3_corridor_chase() -> void:
	_kill_shot_tweens()
	_cutscene_shot = 3
	var ftw := create_tween()
	ftw.tween_property(_fade_rect, "color:a", 0.94, 0.06)
	ftw.tween_callback(func():
		if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 3:
			return
		# Cull Mega-Lab light tree completely once camera leaves Mega-Lab (saves full Forward Mobile light budget in Shots 3-6!)
		if _cutscene_root != null:
			var ml := _cutscene_root.get_node_or_null("BioContainmentMegaLab")
			if ml != null:
				ml.visible = false
		_cutscene_red_pulse_active = false
		_activate_cutscene_camera(_cam_02_corridor)
		armory.set_lighting_state("emergency")
		armory.set_emergency_alarm(true)
		armory.set_door_slam_speed(4.2)
		armory.set_door_open_instant(0.95)
		armory.play_door_spark_burst()

		for ai in range(_cutscene_monsters.size()):
			if is_instance_valid(_cutscene_monsters[ai]):
				_cutscene_monsters[ai].visible = (ai >= 9 and ai <= 12)

		_cctv_cam_lbl.text = "CAM-02 : อุโมงค์เชื่อมต่อหลักชั้น B3 [ความยาว 34 เมตร — BREACH IN PROGRESS]"
		_set_cutscene_subtitle(
			"ดร.เอลลี่",
			Color(0.45, 0.96, 1.0),
			"\"ทางเดินมันยาวมาก... ข้างหลังทั้งฝูงตัววิ่งและตัวยักษ์ S-03 ตามมาติดๆ — ต้องฝ่าอุโมงค์ไปถึงห้องเก็บอาวุธ B3 ให้ได้!\""
		)

		# 34-METER MARATHON CHASE: ALL 5 actors sprint 3.85s (>3.50s shot length) -> ZERO treadmill stalling at cut!
		_spawn_soft_vapor_burst(Vector3(0.4, 0.75, -34.5), Color(0.88, 0.30, 0.14, 0.20), 14, 1.35, false)
		_cutscene_ellie.position = Vector3(-0.35, 0.0, -25.40)
		_cutscene_ellie.rotation_degrees = Vector3(0.0, 0.0, 0.0)
		_cutscene_ellie.reset_motion_tracker()
		_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.SPRINT_FLEE)
		var et := create_tween()
		et.tween_property(_cutscene_ellie, "position", Vector3(-0.35, 0.0, -12.30), 3.85)
		_cutscene_tweens.append(et)
		_schedule_sprint_footsteps(13, 0.27, 3, 0.04, -8.5)

		# Terrified over-the-shoulder glance mid-marathon!
		var glance_tw := create_tween()
		glance_tw.tween_interval(0.95)
		glance_tw.tween_callback(func():
			if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 3 and is_instance_valid(_cutscene_ellie):
				_cutscene_ellie.set_head_glance(36.0, -4.0)
		)
		glance_tw.tween_interval(0.70)
		glance_tw.tween_callback(func():
			if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 3 and is_instance_valid(_cutscene_ellie):
				_cutscene_ellie.set_head_glance(0.0, 0.0)
		)
		_cutscene_tweens.append(glance_tw)

		var brute := _cutscene_monsters[9]
		var r1 := _cutscene_monsters[10]
		var r2 := _cutscene_monsters[11]
		var bmb := _cutscene_monsters[12]
		if is_instance_valid(brute):
			brute.position = Vector3(0.95, 0.0, -35.80)
			brute.rotation_degrees = Vector3(0.0, -2.0, 0.0)
			brute.play_clip("enrage_charge", 0.06, 1.08)
			var bt := create_tween()
			bt.tween_property(brute, "position", Vector3(0.95, 0.0, -25.80), 3.85)
			_cutscene_tweens.append(bt)
			var stomp_tw := create_tween()
			for _si in range(7):
				stomp_tw.tween_interval(0.45)
				stomp_tw.tween_callback(func():
					if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 3 and sfx != null:
						sfx.play("heavy_slam", -6.5, 0.68)
				)
			_cutscene_tweens.append(stomp_tw)
		if is_instance_valid(r1):
			r1.position = Vector3(-1.95, 0.0, -28.40)
			r1.rotation_degrees = Vector3(0.0, 2.0, 0.0)
			r1.play_clip("sprint", 0.06, 1.14)
			var rt1 := create_tween()
			rt1.tween_property(r1, "position", Vector3(-1.95, 0.0, -14.80), 3.85)
			_cutscene_tweens.append(rt1)
		if is_instance_valid(r2):
			r2.position = Vector3(2.10, 0.0, -31.80)
			r2.rotation_degrees = Vector3(0.0, -2.0, 0.0)
			r2.play_clip("sprint", 0.06, 1.15)
			var rt2 := create_tween()
			rt2.tween_property(r2, "position", Vector3(2.10, 0.0, -18.20), 3.85)
			_cutscene_tweens.append(rt2)
		if is_instance_valid(bmb):
			bmb.position = Vector3(-1.65, 0.0, -37.20)
			bmb.rotation_degrees = Vector3(0.0, 3.0, 0.0)
			bmb.play_clip("waddle_walk", 0.08)
			var bmt := create_tween()
			bmt.tween_property(bmb, "position", Vector3(-1.65, 0.0, -32.20), 3.85)
			_cutscene_tweens.append(bmt)

		if sfx != null:
			sfx.play("brute_bellow", -2.0, 0.96)
			sfx.play("evac_siren", -3.0, 1.0)
	)
	ftw.tween_property(_fade_rect, "color:a", 0.0, 0.08)
	_cutscene_tweens.append(ftw)


# --- SHOT 4 (13.3s -> 16.1s): FAST HYDRAULIC BLAST DOOR SLAM + RUNNER IMPACT + J-CUT VENT SCREECH! ---
func _play_shot_4_door_slam() -> void:
	_kill_shot_tweens()
	_cutscene_shot = 4
	var ftw := create_tween()
	ftw.tween_property(_fade_rect, "color:a", 0.94, 0.06)
	ftw.tween_callback(func():
		if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 4:
			return
		_activate_cutscene_camera(_cam_03a_door_slam)
		armory.set_lighting_state("combat")
		armory.set_emergency_alarm(true)
		armory.set_direction_warnings(true, false)
		armory.set_door_slam_speed(11.5)
		armory.set_door_open_instant(0.88)

		for ai in range(_cutscene_monsters.size()):
			if is_instance_valid(_cutscene_monsters[ai]):
				_cutscene_monsters[ai].visible = (ai == 13)

		_cctv_cam_lbl.text = "CAM-03A : ประตูนิรภัยห้องเก็บอาวุธ B3  [EMERGENCY LOCKDOWN]"
		_set_cutscene_subtitle(
			"ดร.เอลลี่",
			Color(0.45, 0.96, 1.0),
			"\"รีบกดล็อกประตูนิรภัยเร็ว!! — ปิดสิ! ปิดเดี๋ยวนี้!!\""
		)

		_cutscene_ellie.position = Vector3(-0.55, 0.0, -10.85)
		_cutscene_ellie.rotation_degrees = Vector3(0.0, -24.0, 0.0)
		_cutscene_ellie.reset_motion_tracker()
		_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.SPRINT_FLEE)
		_schedule_sprint_footsteps(3, 0.24, 4, 0.04, -8.5)

		var et := create_tween()
		et.tween_property(_cutscene_ellie, "position", Vector3(-1.15, 0.0, -9.55), 0.34).set_ease(Tween.EASE_OUT)
		et.tween_property(_cutscene_ellie, "rotation_degrees:y", -98.0, 0.14).set_ease(Tween.EASE_IN_OUT)
		et.parallel().tween_property(_cutscene_ellie, "position", Vector3(-2.88, 0.0, -9.82), 0.40).set_ease(Tween.EASE_OUT)
		# Smooth shortest-angle athletic pivot (-98° -> -178°, NEVER instant snap-teleport!) as Ellie slams the lockdown button!
		et.tween_callback(func():
			if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 4:
				return
			_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.DOOR_SLAM)
			armory.set_front_door_open(false)
			armory.play_door_spark_burst()
			if sfx != null:
				sfx.play("button_ok", -4.5, 0.85)
				sfx.play("door_slam", -1.0, 1.0)
				sfx.play("lockdown_seal", -3.0, 1.0)
		)
		et.tween_property(_cutscene_ellie, "rotation_degrees:y", -178.0, 0.18).set_ease(Tween.EASE_OUT)
		et.tween_interval(0.32)
		et.tween_callback(func():
			if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 4:
				return
			armory.play_door_spark_burst()
			if sfx != null:
				sfx.play("metal_bang", -1.5, 0.90)
				sfx.play("pa_alert_chime", -4.0, 1.0)
				sfx.play("monster_roar", -3.5, 1.56)
			_set_cutscene_subtitle(
				"ระบบสถานีแอรีส",
				Color(1.0, 0.46, 0.30),
				"\"[WARNING] แรงกระแทกสูงหน้าประตูนิรภัย B3-LAB — โครงสร้างประตูจะต้านได้อีกไม่กี่วินาที!\""
			)
		)
		et.tween_interval(0.85)
		# Audio J-Cut: Torn air vent metal screech hits BEFORE cutting to Shot 5 — Ellie naturally pivots shoulders & glances right toward vent!
		et.tween_callback(func():
			if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 4:
				return
			_cutscene_ellie.set_head_glance(-44.0, -4.0)
			if sfx != null:
				sfx.play("vent_rip", -1.5, 1.0)
		)
		et.tween_property(_cutscene_ellie, "rotation_degrees:y", -222.0, 0.28).set_ease(Tween.EASE_OUT)
		_cutscene_tweens.append(et)

		var dr := _cutscene_monsters[13]
		if is_instance_valid(dr):
			dr.visible = true
			dr.position = Vector3(0.05, 0.0, -16.20)
			dr.rotation_degrees = Vector3(0.0, 0.0, 0.0)
			dr.play_clip("sprint", 0.05, 1.18)
			var dt := create_tween()
			dt.tween_property(dr, "position", Vector3(0.05, 0.0, -11.98), 1.12).set_ease(Tween.EASE_OUT)
			dt.tween_callback(func():
				if is_instance_valid(dr):
					dr.play_clip("hit_stagger", 0.04, 1.0, true)
			)
			dt.tween_property(dr, "position", Vector3(0.05, 0.0, -12.38), 0.28).set_ease(Tween.EASE_OUT)
			dt.tween_callback(func():
				if is_instance_valid(dr) and _cutscene_shot == 4:
					dr.play_clip("lunge_telegraph", 0.05, 1.05, true)
			)
			dt.tween_interval(0.45)
			# Second furious lunge ram into the locked steel door (NEVER freezes stiff!)
			dt.tween_callback(func():
				if is_instance_valid(dr) and _cutscene_shot == 4:
					dr.play_clip("sprint", 0.04, 1.25)
			)
			dt.tween_property(dr, "position", Vector3(0.05, 0.0, -11.98), 0.24).set_ease(Tween.EASE_IN)
			dt.tween_callback(func():
				if is_instance_valid(dr) and _cutscene_shot == 4:
					dr.play_clip("hit_stagger", 0.04, 1.0, true)
					armory.play_door_spark_burst()
			)
			dt.tween_property(dr, "position", Vector3(0.05, 0.0, -12.28), 0.45).set_ease(Tween.EASE_OUT)
			_cutscene_tweens.append(dt)
	)
	ftw.tween_property(_fade_rect, "color:a", 0.0, 0.08)
	_cutscene_tweens.append(ftw)


# --- SHOT 5 (16.1s -> 18.2s): PUNCHY 2.1s TORN RIGHT AIR VENT PREDATOR REVEAL! ---
func _play_shot_5_vent_tease() -> void:
	_kill_shot_tweens()
	_cutscene_shot = 5
	var ftw := create_tween()
	ftw.tween_property(_fade_rect, "color:a", 0.94, 0.06)
	ftw.tween_callback(func():
		if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 5:
			return
		_activate_cutscene_camera(_cam_03b_vent_tease)
		armory.set_door_open_instant(0.0)
		armory.set_direction_warnings(true, true)
		armory.play_vent_spark_burst()
		_cutscene_vent_eyes.visible = true
		for ai in range(_cutscene_monsters.size()):
			if is_instance_valid(_cutscene_monsters[ai]):
				_cutscene_monsters[ai].visible = (ai == 14)
		var vr := _cutscene_monsters[14]
		if is_instance_valid(vr):
			vr.visible = true
			vr.position = Vector3(6.08, 0.675, -7.20)
			vr.rotation_degrees = Vector3(0.0, -90.0, 0.0)
			vr.play_clip("sprint", 0.06, 0.55)
			var vtw := create_tween()
			vtw.tween_property(vr, "position", Vector3(5.72, 0.675, -7.20), 0.72).set_ease(Tween.EASE_OUT)
			vtw.tween_callback(func():
				if is_instance_valid(vr) and _cutscene_shot == 5:
					vr.play_clip("lunge_telegraph", 0.05, 1.05, true)
					armory.play_vent_spark_burst()
					if sfx != null:
						sfx.play("monster_roar", -3.0, 1.58)
						sfx.play("klaxon_alarm", -6.0, 1.04)
			)
			vtw.tween_interval(0.56)
			# Predatory stalk creeping closer to the torn vent opening right through the cut (NEVER freezes stiff!)
			vtw.tween_callback(func():
				if is_instance_valid(vr) and _cutscene_shot == 5:
					vr.play_clip("sprint", 0.06, 0.46)
			)
			vtw.tween_property(vr, "position", Vector3(5.44, 0.675, -7.20), 0.95).set_ease(Tween.EASE_IN_OUT)
			_cutscene_tweens.append(vtw)
		_spawn_soft_vapor_burst(Vector3(4.92, 1.24, -7.20), Color(0.18, 0.42, 0.26, 0.14), 8, 0.54)

		_cctv_cam_lbl.text = "CAM-03B : ช่องระบายอากาศฝั่งขวา  [PERIMETER BREACH]"
		_set_cutscene_subtitle(
			"ดร.เอลลี่",
			Color(1.0, 0.84, 0.38),
			"\"เสียงฉีกโลหะ... ช่องระบายอากาศด้านขวาถูกงัดออกแล้ว! พวกมันหาทางอ้อมเข้ามาในห้องนี้ได้!\""
		)
		if sfx != null:
			sfx.play("acid_hiss", -4.0, 1.12)
	)
	ftw.tween_property(_fade_rect, "color:a", 0.0, 0.08)
	_cutscene_tweens.append(ftw)


# --- SHOT 6 (18.2s -> 20.9s): TIGHT 2.7s ARMORY B3 HERO SHOT -> SEAMLESS HAND-OFF TO 1ST-PERSON VR! ---
func _play_shot_6_armory_hero() -> void:
	_kill_shot_tweens()
	_cutscene_shot = 6
	var ftw := create_tween()
	ftw.tween_property(_fade_rect, "color:a", 0.94, 0.08)
	ftw.tween_callback(func():
		if state != StageState.OPENING_CUTSCENE or _cutscene_shot != 6:
			return
		_activate_cutscene_camera(_cam_03c_armory_hero)
		_cutscene_vent_eyes.visible = true
		for ai in range(_cutscene_monsters.size()):
			if is_instance_valid(_cutscene_monsters[ai]):
				_cutscene_monsters[ai].visible = (ai == 14)
		armory.set_lighting_state("combat")
		armory.set_front_door_open(false)
		armory.set_direction_warnings(true, true)
		armory.play_door_spark_burst()
		armory.update_holo_board(
			"ประตูนิรภัยกำลังจะพัง — รีบหยิบอาวุธ!",
			"หยิบปืนจากชั้นวางด้านซ้าย (M9-ARES / SG-12 / AR-47) เพื่อเอาชีวิตรอด!",
			"STAGE 1 : ARES STATION ARMORY B3"
		)
		pistol.set_tutorial_highlight(true)

		_cctv_cam_lbl.text = "CAM-03C : ห้องเก็บอาวุธหน่วยรปภ. B3  [COMBAT IMMINENT]"
		_set_cutscene_subtitle(
			"ดร.เอลลี่",
			Color(0.42, 0.98, 0.82),
			"\"ไม่มีทางหนีแล้ว... นาฬิกาข้อมือพร้อม ปืนอยู่บนชั้นด้านซ้าย ฉันต้องรอดกลับไปหาลูกชายให้ได้!\""
		)
		if sfx != null:
			sfx.play("heartbeat", -2.5, 1.0)
			sfx.play("metal_bang", -3.0, 0.84)

		_cutscene_ellie.position = Vector3(0.08, 0.0, -3.45)
		_cutscene_ellie.rotation_degrees = Vector3(0.0, 0.0, 0.0)
		_cutscene_ellie.reset_motion_tracker()
		_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.SPRINT_FLEE)
		_schedule_sprint_footsteps(4, 0.25, 6, 0.04, -9.0)
		var et := create_tween()
		et.tween_property(_cutscene_ellie, "position", Vector3(0.0, 0.0, 0.0), 0.96).set_ease(Tween.EASE_OUT)
		et.tween_callback(func():
			if state == StageState.OPENING_CUTSCENE and _cutscene_shot == 6:
				_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.PANT_CHECK_WATCH)
				if sfx != null:
					sfx.play("watch_open", -6.0, 1.05)
					sfx.play("heartbeat", -3.0, 1.08)
		)
		et.tween_property(_cutscene_ellie, "rotation_degrees:y", -116.0, 0.65).set_ease(Tween.EASE_IN_OUT)
		_cutscene_tweens.append(et)
	)
	ftw.tween_property(_fade_rect, "color:a", 0.0, 0.10)
	_cutscene_tweens.append(ftw)


func _cleanup_cutscene_resources() -> void:
	_cutscene_red_pulse_active = false
	for t in _cutscene_tweens:
		if t != null and t.is_valid():
			t.kill()
	_cutscene_tweens.clear()
	_cutscene_monsters.clear()
	_cutscene_pod_glasses.clear()
	_cutscene_pod_bubbles.clear()
	if _cutscene_root != null and is_instance_valid(_cutscene_root):
		_cutscene_root.queue_free()
		_cutscene_root = null
	_cam_00_institute_overview = null
	_cam_01a_lab_wide = null
	_cam_01b_lab_breach = null
	_cam_02_corridor = null
	_cam_03a_door_slam = null
	_cam_03b_vent_tease = null
	_cam_03c_armory_hero = null
	_vr_theater_screen = null
	_vr_theater_vp = null


func finish_opening_cutscene() -> void:
	if state != StageState.OPENING_CUTSCENE:
		return
	if sfx != null:
		sfx.play("button_click", -8.0, 1.15)
	state = StageState.PREPARE_ARMUP
	_state_timer = 0.0

	var ftw := create_tween()
	ftw.tween_property(_fade_rect, "color:a", 0.96, 0.26)
	ftw.tween_callback(func():
		_cleanup_cutscene_resources()
		player_rig.xr_camera.current = true
		player_rig.set_choreographer_override(false)
		_set_player_rig_visuals_visible(true)
		armory.set_lighting_state("combat")
		armory.set_door_slam_speed(4.2)
		armory.set_emergency_alarm(false)
		armory.set_front_door_open(false)
		armory.set_direction_warnings(true, false)
		armory.set_holo_board_visible(true)
		if sfx != null:
			sfx.set_music_bed("combat_tension", 0.85, -13.5)
		if _cctv_overlay != null:
			_cctv_overlay.visible = false
		if _player_hud_card != null:
			_player_hud_card.visible = true
		pistol.set_tutorial_highlight(true)
		_set_stage_prompt(
			"ด่านที่ 1 : ห้องเก็บอาวุธชั้น B3 — เตรียมอาวุธ",
			"หยิบอาวุธจากชั้นวางด้านซ้าย (หรือกด 1 / 2 / 3) ก่อนประตู B3-LAB จะพัง!",
			"ประตูนิรภัยกำลังจะถูกพังเข้ามาในไม่ช้า — หยิบปืนพก M9-ARES, ลูกซอง SG-12 หรือไรเฟิล AR-47 เพื่อเริ่มป้องกัน!"
		)
	)
	ftw.tween_property(_fade_rect, "color:a", 0.0, 0.34)


# ==============================================================================
# STAGE 1 LIVE 3-WAVE DEFENSE GAMEPLAY (SELF-HEALING WAVE PROGRESSION)
# ==============================================================================

func _on_weapon_grabbed(_w: SlekWeapon3D) -> void:
	if state == StageState.PREPARE_ARMUP:
		_begin_combat_waves()


func _begin_combat_waves() -> void:
	state = StageState.COMBAT_WAVES
	_state_timer = 0.0
	_current_wave = 0
	_wave_enemies_left = 0
	_wave_intermission = 0.0
	_wave_spawn_grace = 0.0
	_total_kills = 0
	for w in weapons:
		w.set_tutorial_highlight(false)
	if _get_held_weapon() == null:
		_quick_equip_weapon(pistol)
	armory.set_emergency_alarm(true)
	armory.set_front_door_open(true)
	armory.play_door_spark_burst()
	if sfx != null:
		sfx.set_music_bed("combat_tension", 0.65, -13.0)
		sfx.play("metal_bang", -3.5, 0.82)
	_start_next_wave()


func _start_next_wave() -> void:
	_current_wave += 1
	if _current_wave > 3:
		_enter_victory()
		return

	_clear_monsters()
	_wave_enemies_left = 0
	_wave_intermission = 0.0
	_wave_spawn_grace = 0.45
	match _current_wave:
		1:
			armory.set_direction_warnings(true, false)
			_spawn_combat_monster(RUNNER_SCENE, Vector3(-1.55, 0.0, -11.8))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 1.25, 0.0, -14.9))
			_spawn_combat_monster(RUNNER_SCENE, Vector3(-0.35, 0.0, -18.0))
			if sfx != null:
				sfx.play("monster_roar", -5.0, 1.50)
			_set_stage_prompt(
				"ด่านที่ 1 : ห้องเก็บอาวุธชั้น B3 — คลื่นที่ 1 / 3",
				"ประตูห้องทดลอง B3-LAB พังแล้ว! ฝูงตัววิ่งบุกเข้ามา!",
				"กำจัด Runner S-01 ทั้ง 3 ตัวที่บุกเข้ามาทางประตูหน้า — ยิงหัวเพื่อทำดาเมจ 2 เท่า!"
			)
		2:
			armory.set_direction_warnings(true, true)
			armory.play_vent_spark_burst()
			_spawn_combat_monster(RUNNER_SCENE, Vector3(-0.9, 0.0, -12.8))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 0.9, 0.0, -14.4))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 4.15, 0.0, -7.2))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 4.15, 0.0, -8.3))
			if sfx != null:
				sfx.play("vent_rip", -3.5, 1.05)
				sfx.play("monster_roar", -4.0, 1.52)
			_set_stage_prompt(
				"ด่านที่ 1 : ห้องเก็บอาวุธชั้น B3 — คลื่นที่ 2 / 3",
				"ระวังด้านขวา! ตัววิ่งหลุดออกมาจากช่องระบายอากาศ!",
				"สลับยิงป้องกันทั้งประตูหน้า B3-LAB และช่องลมด้านขวา (คลิกขวาหัน 360° หรือกด Q / E) — เหลือ 4 ตัว!"
			)
		3:
			armory.set_direction_warnings(true, true)
			_spawn_combat_monster(BOMBER_SCENE, Vector3( 0.0, 0.0, -12.6))
			_spawn_combat_monster(RUNNER_SCENE, Vector3(-1.1, 0.0, -14.2))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 1.1, 0.0, -15.4))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 4.15, 0.0, -7.2))
			if sfx != null:
				sfx.play("acid_hiss", -4.0, 0.92)
			_set_stage_prompt(
				"ด่านที่ 1 : ห้องเก็บอาวุธชั้น B3 — คลื่นสุดท้าย 3 / 3",
				"ตัวระเบิด Bomber S-02 นำฝูงบุกเข้ามา!",
				"ยิงถุงกรดสีเขียวกลางท้อง Bomber ให้ระเบิดสตั๊นฝูงรอบข้าง หรือยิงหัวทันทีหากมันเข้ามาประชิด!"
			)


func _spawn_combat_monster(scene: PackedScene, pos: Vector3) -> SlekMonsterActor:
	var m := scene.instantiate() as SlekMonsterActor
	m.position = pos
	m.sfx = sfx
	m.ai_active = true
	if m is RunnerS01AI:
		var r := m as RunnerS01AI
		r.sprint_speed = 2.35
		r.lunge_trigger_dist = 3.10
		r.lunge_stop_dist = 2.10
		r.min_player_standoff = 2.10
	elif m is BomberS02AI:
		var b := m as BomberS02AI
		b.walk_speed = 0.68
		b.grab_trigger_dist = 2.10
		b.grab_hold_dist = 2.00
		b.min_player_standoff = 2.00
	m.set_target_player(player_rig)
	m.defeated.connect(_on_monster_defeated)
	m.player_attacked.connect(func(dmg: float, eff: String, dur: float):
		player_rig.apply_player_damage(dmg, eff, dur)
	)
	monsters_root.add_child(m)
	_wave_enemies_left += 1
	return m


func _trigger_wave_cleared_intermission() -> void:
	if _wave_intermission > 0.0:
		return
	_wave_intermission = 2.4
	_set_stage_prompt(
		"เคลียร์คลื่นที่ %d / 3 สำเร็จ!" % _current_wave,
		"รีโหลดกระสุนและตรวจพลังชีวิตก่อนคลื่นถัดไป..." if _current_wave < 3 else "กำจัดศัตรูครบทุกคลื่นแล้ว! กำลังรับสัญญาณวิทยุ...",
		"กด R รีโหลด หรือหยิบชุดปฐมพยาบาลทางขวาหากได้รับบาดเจ็บ!"
	)


func _on_monster_defeated(_spec_id: String) -> void:
	_total_kills += 1
	_wave_enemies_left = maxi(0, _wave_enemies_left - 1)
	if state == StageState.COMBAT_WAVES and _count_alive_monsters() <= 0:
		_trigger_wave_cleared_intermission()


func _on_player_died() -> void:
	if state == StageState.DEATH_CUTSCENE or state == StageState.GAME_OVER:
		return
	state = StageState.DEATH_CUTSCENE
	_state_timer = 0.0
	_death_stage = 0
	armory.set_emergency_alarm(true)
	player_rig.start_death_cutscene()
	if sfx != null:
		sfx.stop_music_bed(1.2)
		sfx.play("heartbeat", -5.0, 0.75)
	if _death_overlay != null:
		_death_overlay.visible = true
		_death_card.visible = false
		_death_bg.color = Color(0.06, 0.015, 0.02, 0.12)
		_death_sub_lbl.visible = true
		_death_sub_lbl.text = "ดร.เอลลี่: \"ไม่... มันเข้ามาใกล้เกินไป... ระบบช่วยชีวิตกำลังดับ...\""
		var tw := create_tween()
		tw.tween_property(_death_bg, "color", Color(0.04, 0.012, 0.016, 0.76), 1.65)


func _enter_victory() -> void:
	state = StageState.VICTORY
	armory.set_emergency_alarm(false)
	armory.set_direction_warnings(false, false)
	if sfx != null:
		sfx.set_music_bed("lab_calm", 1.4, -17.0)
		sfx.play("heal", -4.0, 1.12)
	if _victory_card != null:
		_victory_card.visible = true
		_victory_stats_lbl.text = "กำจัดสิ่งมีชีวิตทดลองทั้งหมด: %d ตัว  |  พลังชีวิตคงเหลือ: %d HP" % [_total_kills, player_rig.player_hp]
	_set_stage_prompt(
		"ผ่านด่านที่ 1 สำเร็จ! — ห้องเก็บอาวุธ B3 ปลอดภัย",
		"วิทยุจากผู้รอดชีวิตชั้นบน: \"ดร.เอลลี่! ขึ้นลิฟต์มาสมทบเร็ว!\"",
		"เตรียมเคลื่อนที่ต่อไปยัง ด่านที่ 2 : โถงลิฟต์ชั้น B3"
	)


func retry_stage_combat() -> void:
	if _death_overlay != null:
		_death_overlay.visible = false
	if _victory_card != null:
		_victory_card.visible = false
	_clear_monsters()
	player_rig.rotation = Vector3.ZERO
	player_rig.reset_from_death()
	for w in weapons:
		w.reset_state()
	spare_mag.reset_state()
	if medkit != null and medkit.has_method("reset_state"):
		medkit.reset_state()
	_quick_equip_weapon(pistol)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.92, 0.25)
	tw.tween_callback(_begin_combat_waves)
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.30)


func replay_stage_from_cutscene() -> void:
	if _death_overlay != null:
		_death_overlay.visible = false
	if _victory_card != null:
		_victory_card.visible = false
	_clear_monsters()
	player_rig.rotation = Vector3.ZERO
	player_rig.reset_from_death()
	for w in weapons:
		w.reset_state()
	spare_mag.reset_state()
	if medkit != null and medkit.has_method("reset_state"):
		medkit.reset_state()
	_start_opening_cutscene()


func _return_to_tutorial() -> void:
	if sfx != null:
		sfx.stop_music_bed(0.32)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.35)
	tw.tween_callback(func():
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file(TUTORIAL_SCENE_PATH)
	)


func _set_stage_prompt(badge: String, title_th: String, body_th: String) -> void:
	if _badge_lbl != null:
		_badge_lbl.text = badge
	if _title_lbl != null:
		_title_lbl.text = title_th
	if _body_lbl != null:
		_body_lbl.text = body_th
	if armory != null:
		armory.update_holo_board(title_th, body_th, "ด่านที่ 1 : ห้องเก็บอาวุธชั้น B3")


func _get_held_weapon() -> SlekWeapon3D:
	for w in weapons:
		if w.holding_hand != null:
			return w
	return null


func _quick_equip_weapon(target_w: SlekWeapon3D) -> void:
	if target_w == null or player_rig == null or player_rig.right_hand == null:
		return
	var rhand := player_rig.right_hand
	if rhand.held_object == target_w:
		return
	if rhand.held_object != null and rhand.held_object.has_method("on_grab_end"):
		var prev = rhand.held_object
		prev.on_grab_end(rhand)
		if prev.has_method("reset_state"):
			prev.reset_state()
	target_w.global_position = rhand.grab_point.global_position
	target_w.on_grab_start(rhand)
	if sfx != null:
		sfx.play("grab", -9.0)


func _clear_monsters() -> void:
	_wave_enemies_left = 0
	for c in monsters_root.get_children():
		c.queue_free()


func _count_alive_monsters() -> int:
	var n := 0
	for c in monsters_root.get_children():
		if c is SlekMonsterActor and not (c as SlekMonsterActor).is_defeated:
			n += 1
	return n


func _on_crouch_state_changed(crouching: bool) -> void:
	if _crouch_btn != null:
		_crouch_btn.text = "ลุกยืน [Space]" if crouching else "ก้มย่อตัว [Space]"


func _on_weapon_shot_impacted(hit_pos: Vector3, applied_dmg: float, is_wp: bool, _zone: String, killed: bool) -> void:
	if popups_root == null or applied_dmg <= 0.5:
		return
	var lbl := Label3D.new()
	lbl.font = _font
	lbl.shaded = false
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.pixel_size = 0.0040
	lbl.font_size = 28 if (is_wp or killed) else 20
	lbl.outline_size = 5
	lbl.text = ("-%d KILL!" % int(round(applied_dmg))) if killed else (("-%d CRIT!" % int(round(applied_dmg))) if is_wp else ("-%d" % int(round(applied_dmg))))
	lbl.modulate = Color(1.0, 0.36, 0.22) if killed else (Color(1.0, 0.84, 0.18) if is_wp else Color(0.95, 0.98, 1.0))
	lbl.position = hit_pos + Vector3(randf_range(-0.10, 0.10), 0.12, 0.0)
	popups_root.add_child(lbl)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y + 0.50, 0.60).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.60).set_delay(0.16)
	tw.chain().tween_callback(lbl.queue_free)
	if is_wp and sfx != null:
		sfx.play("target_hit", -11.0, 1.48 if killed else 1.30)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		match kc:
			KEY_ENTER, KEY_KP_ENTER, KEY_N:
				if state == StageState.OPENING_CUTSCENE:
					finish_opening_cutscene()
					get_viewport().set_input_as_handled()
				elif state == StageState.GAME_OVER or state == StageState.VICTORY:
					retry_stage_combat()
					get_viewport().set_input_as_handled()
			KEY_1:
				if state == StageState.PREPARE_ARMUP or state == StageState.COMBAT_WAVES:
					_quick_equip_weapon(pistol)
			KEY_2:
				if state == StageState.PREPARE_ARMUP or state == StageState.COMBAT_WAVES:
					_quick_equip_weapon(shotgun)
			KEY_3:
				if state == StageState.PREPARE_ARMUP or state == StageState.COMBAT_WAVES:
					_quick_equip_weapon(rifle)
			KEY_R:
				if state == StageState.PREPARE_ARMUP or state == StageState.COMBAT_WAVES:
					var hw := _get_held_weapon()
					if hw != null:
						hw.quick_reload()


func _process(delta: float) -> void:
	_state_timer += delta

	if player_rig != null and player_rig.is_openxr_active:
		var b_down := player_rig.right_controller.is_button_pressed("by_button")
		if b_down and not _xr_b_was_down and state == StageState.OPENING_CUTSCENE:
			finish_opening_cutscene()
		_xr_b_was_down = b_down
		var a_down := player_rig.right_controller.is_button_pressed("ax_button")
		if a_down and not _xr_a_was_down:
			var hw := _get_held_weapon()
			if hw != null:
				hw.quick_reload()
		_xr_a_was_down = a_down

	# Sync Dr. Ellie's Holographic Wristwatch & Clean Player HUD
	var active_w := _get_held_weapon()
	var ammo_s := ("%d/%d" % [active_w.ammo_in_mag, active_w.reserve_ammo]) if active_w != null else "-"
	var gun_txt := active_w.weapon_label_th.split(" ")[0] if active_w != null else "มือเปล่า"
	var alive_n := _count_alive_monsters()
	var stance_s := "ย่อตัว" if player_rig.is_crouching else "ยืน"
	var w_txt := "คลื่น %d/3" % _current_wave if state == StageState.COMBAT_WAVES else "ด่านที่ 1 B3"
	if player_rig != null and player_rig.left_hand != null and player_rig.left_hand.diegetic_watch != null:
		player_rig.left_hand.diegetic_watch.set_watch_status(
			player_rig.player_hp, player_rig.max_player_hp, _total_kills, w_txt, gun_txt, ammo_s, stance_s, false
		)
	if _progress_lbl != null:
		_progress_lbl.text = "HP: %d  |  ท่า: %s  |  กระสุน: %s  |  คลื่น %d/3 (เหลือ %d)" % [player_rig.player_hp, stance_s, ammo_s, maxi(1, _current_wave), alive_n]
	if _watch_btn != null:
		_watch_btn.text = "ปิดนาฬิกา [V]" if player_rig.watch_check_active else "ดูนาฬิกา [V]"

	match state:
		StageState.OPENING_CUTSCENE:
			_cutscene_clock_sec += delta
			# Blinking REC indicator (high contrast 1.0 <-> 0.78 so REC always pops cleanly!) + live timestamp + progress bar!
			if _cctv_rec_dot != null:
				_cctv_rec_dot.modulate.a = 1.0 if fmod(_cutscene_clock_sec, 0.9) < 0.55 else 0.78
			if _cctv_time_lbl != null:
				var sec_i: int = 5 + int(floorf(_cutscene_clock_sec))
				_cctv_time_lbl.text = "ARES STATION — DAY 142 | 02:14:%02d" % sec_i
			if _cctv_progress_bar != null:
				_cctv_progress_bar.anchor_right = clampf(_state_timer / 20.9, 0.0, 1.0)
			if _cutscene_red_pulse_active:
				var pulse := 0.5 + 0.5 * sin(_cutscene_clock_sec * 11.0)
				if _cutscene_lab_red != null:
					_cutscene_lab_red.light_energy = 2.6 + 2.8 * pulse
				if _cutscene_lab_red_2 != null:
					_cutscene_lab_red_2.light_energy = 2.6 + 2.8 * (1.0 - pulse)

			if _audit_mode and is_instance_valid(_cutscene_ellie) and _cutscene_ellie.has_method("get_head_local_euler_deg"):
				if _cutscene_shot != _audit_prev_shot:
					_audit_prev_shot = _cutscene_shot
					_audit_has_prev_bone = false
					_audit_skip_vel_frames = 8 # Ignore camera-cut blink-fade teleport frames!
				var he: Vector3 = _cutscene_ellie.get_head_local_euler_deg()
				var byaw: float = _cutscene_ellie.rotation_degrees.y
				_audit_max_head_pitch = maxf(_audit_max_head_pitch, absf(he.x))
				_audit_max_head_yaw = maxf(_audit_max_head_yaw, absf(he.y))
				_audit_max_head_roll = maxf(_audit_max_head_roll, absf(he.z))
				if absf(he.y) > 58.0 or absf(he.x) > 32.0 or absf(he.z) > 22.0:
					_audit_bone_anomalies += 1
					print("[BONE_ANOMALY] shot=%d HEAD_LIMIT pitch=%.1f yaw=%.1f roll=%.1f" % [_cutscene_shot, he.x, he.y, he.z])
				if _audit_skip_vel_frames > 0:
					_audit_skip_vel_frames -= 1
					_audit_prev_head_euler = he
					_audit_prev_body_yaw = byaw
					_audit_prev_delta = delta
					_audit_has_prev_bone = true
				elif _audit_has_prev_bone and delta > 0.0005:
					# Child _cutscene_ellie._process() executes AFTER parent _process(), so the head pose change
					# observed on frame K+1 occurred over frame K's elapsed time (_audit_prev_delta).
					var eff_head_dt := maxf(_audit_prev_delta, delta)
					var head_step_deg := (he - _audit_prev_head_euler).length()
					var h_dps := head_step_deg / maxf(eff_head_dt, 0.004)
					var b_dps := absf(wrapf(byaw - _audit_prev_body_yaw, -180.0, 180.0)) / maxf(eff_head_dt, 0.004)
					_audit_max_head_dps = maxf(_audit_max_head_dps, h_dps)
					_audit_max_body_dps = maxf(_audit_max_body_dps, b_dps)
					if h_dps > 460.0 or head_step_deg > 22.0:
						_audit_bone_anomalies += 1
						print("[BONE_ANOMALY] shot=%d HEAD_SPIN dps=%.1f step=%.1f prev=%s cur=%s" % [_cutscene_shot, h_dps, head_step_deg, str(_audit_prev_head_euler), str(he)])
					if b_dps > 680.0:
						_audit_bone_anomalies += 1
						print("[BONE_ANOMALY] shot=%d BODY_SNAP dps=%.1f prev=%.1f cur=%.1f" % [_cutscene_shot, b_dps, _audit_prev_body_yaw, byaw])
					_audit_prev_head_euler = he
					_audit_prev_body_yaw = byaw
					_audit_prev_delta = delta
				else:
					_audit_prev_head_euler = he
					_audit_prev_body_yaw = byaw
					_audit_prev_delta = delta
					_audit_has_prev_bone = true

			if not _audit_mode:
				if _cutscene_shot == 0 and _state_timer >= 2.7:
					_play_shot_1_lab_calm()
				elif _cutscene_shot == 1 and _state_timer >= 5.9:
					_play_shot_2_lab_breach()
				elif _cutscene_shot == 2 and _state_timer >= 9.8:
					_play_shot_3_corridor_chase()
				elif _cutscene_shot == 3 and _state_timer >= 13.3:
					_play_shot_4_door_slam()
				elif _cutscene_shot == 4 and _state_timer >= 16.1:
					_play_shot_5_vent_tease()
				elif _cutscene_shot == 5 and _state_timer >= 18.2:
					_play_shot_6_armory_hero()
				elif _cutscene_shot == 6 and _state_timer >= 20.9:
					finish_opening_cutscene()

		StageState.PREPARE_ARMUP:
			if _state_timer >= 5.5:
				_begin_combat_waves()

		StageState.COMBAT_WAVES:
			if _wave_spawn_grace > 0.0:
				_wave_spawn_grace -= delta
			if _wave_intermission > 0.0:
				_wave_intermission -= delta
				if _wave_intermission <= 0.0:
					_start_next_wave()
			elif _wave_spawn_grace <= 0.0 and _count_alive_monsters() <= 0:
				_trigger_wave_cleared_intermission()

		StageState.DEATH_CUTSCENE:
			if _death_stage == 0 and _state_timer >= 1.30:
				_death_stage = 1
				if _death_sub_lbl != null:
					_death_sub_lbl.text = "ระบบสถานีแอรีส: \"[CRITICAL ALERT] สัญญาณชีพ ดร.เอลลี่ ขาดหาย — FLATLINE\""
					_death_sub_lbl.modulate = Color(0.96, 0.44, 0.38)
				if sfx != null:
					sfx.play("empty_click", -5.0, 0.55)
			elif _state_timer >= 2.20:
				state = StageState.GAME_OVER
				if _death_sub_lbl != null:
					_death_sub_lbl.visible = false
				if _death_card != null:
					_death_card.visible = true
					_death_stats_lbl.text = "ความคืบหน้า: คลื่น %d / 3  |  กำจัดมอนสเตอร์: %d ตัว" % [maxi(1, _current_wave), _total_kills]


func _mat_simple(col: Color, rough: float, met: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = met
	return m


func _add_simple_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _add_solid_box_to(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, cast_shad: bool = false) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.collision_layer = 1
	sb.collision_mask = 0
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shad else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	cs.shape = bs
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _add_solid_cylinder_to(parent: Node3D, pos: Vector3, top_r: float, bot_r: float, h: float, mat: Material, radial_segs: int = 20, cast_shad: bool = false) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.position = pos
	sb.collision_layer = 1
	sb.collision_mask = 0
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = top_r
	cm.bottom_radius = bot_r
	cm.height = h
	cm.radial_segments = radial_segs
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shad else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = maxf(top_r, bot_r)
	sh.height = h
	cs.shape = sh
	sb.add_child(cs)
	parent.add_child(sb)
	return sb


func _world_mesh_aabb(node: Node3D) -> AABB:
	var has := false
	var acc := AABB()
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D and not (cur as Node3D).visible:
			continue
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			if mi.mesh != null and not mi.name.begins_with("FloorBlood"):
				var la := mi.get_aabb()
				var corners: Array[Vector3] = []
				for ix in 2:
					for iy in 2:
						for iz in 2:
							corners.append(mi.global_transform * Vector3(
								la.position.x + float(ix) * la.size.x,
								la.position.y + float(iy) * la.size.y,
								la.position.z + float(iz) * la.size.z
							))
				for pt in corners:
					if not has:
						acc = AABB(pt, Vector3.ZERO)
						has = true
					else:
						acc = acc.expand(pt)
		for ch in cur.get_children():
			stack.append(ch)
	return acc


func _body_collider_aabb(sb: StaticBody3D) -> AABB:
	var has := false
	var acc := AABB()
	for ch in sb.get_children():
		if ch is CollisionShape3D:
			var cs := ch as CollisionShape3D
			if cs.disabled or cs.shape == null:
				continue
			var he := Vector3.ZERO
			if cs.shape is BoxShape3D:
				he = (cs.shape as BoxShape3D).size * 0.5
			elif cs.shape is CylinderShape3D:
				var cy := cs.shape as CylinderShape3D
				he = Vector3(cy.radius, cy.height * 0.5, cy.radius)
			else:
				continue
			for ix in [-1.0, 1.0]:
				for iy in [-1.0, 1.0]:
					for iz in [-1.0, 1.0]:
						var pt := cs.global_transform * Vector3(ix * he.x, iy * he.y, iz * he.z)
						if not has:
							acc = AABB(pt, Vector3.ZERO)
							has = true
						else:
							acc = acc.expand(pt)
	return acc


func _check_cutscene_clips(tag: String, active_actors: Array, tol: float = 0.025) -> int:
	var hits := 0
	var solids: Array[Dictionary] = []
	for root_n in [armory, _cutscene_root]:
		if root_n == null or not is_instance_valid(root_n):
			continue
		for n in root_n.find_children("*", "StaticBody3D", true, false):
			var sb := n as StaticBody3D
			if sb.collision_layer == 0 or not sb.visible:
				continue
			var ba := _body_collider_aabb(sb)
			if ba.size.length_squared() <= 0.0001:
				continue
			solids.append({"name": str(sb.name), "aabb": ba})

	var actor_boxes: Array[Dictionary] = []
	for entry in active_actors:
		var a_name: String = entry["name"]
		var a_node: Node3D = entry["node"]
		if a_node == null or not is_instance_valid(a_node) or not a_node.visible:
			continue
		var aa := _world_mesh_aabb(a_node)
		if aa.size.length_squared() <= 0.0001:
			continue
		actor_boxes.append({"name": a_name, "aabb": aa})
		var shrunk := AABB(aa.position + Vector3(tol, tol, tol), Vector3(maxf(0.0, aa.size.x - tol * 2.0), maxf(0.0, aa.size.y - tol * 2.0), maxf(0.0, aa.size.z - tol * 2.0)))
		for s in solids:
			var sa: AABB = s["aabb"]
			# Skip flat ground floors at y <= 0.02 unless deeply sunk!
			var s_top: float = sa.position.y + sa.size.y
			if s_top <= 0.02 and shrunk.position.y >= -0.02:
				continue
			# Allow standing cleanly ON top of CryoPod pedestals or vent floor within 0.025m contact tolerance
			if shrunk.intersects(sa):
				var ov := shrunk.intersection(sa)
				var min_pen: float = minf(ov.size.x, minf(ov.size.y, ov.size.z))
				if min_pen > 0.03:
					hits += 1
					print("[CLIP_WARN] %s actor=%s hit=%s min_pen=%.3fm ov=%s actor=%s solid=%s" % [
						tag, a_name, s["name"], min_pen, str(ov.size), str(aa), str(sa)
					])

	# Actor vs Actor overlap check
	for i in range(actor_boxes.size()):
		for j in range(i + 1, actor_boxes.size()):
			var ab_i: AABB = actor_boxes[i]["aabb"]
			var ab_j: AABB = actor_boxes[j]["aabb"]
			if ab_i.intersects(ab_j):
				var ov := ab_i.intersection(ab_j)
				var min_pen: float = minf(ov.size.x, minf(ov.size.y, ov.size.z))
				if min_pen > 0.04:
					hits += 1
					print("[CLIP_WARN] %s actor=%s hit_actor=%s min_pen=%.3fm ov=%s" % [
						tag, actor_boxes[i]["name"], actor_boxes[j]["name"], min_pen, str(ov.size)
					])

	if hits == 0:
		print("[CLIP_OK] %s actors=%d solids=%d clips=0" % [tag, actor_boxes.size(), solids.size()])
	return hits


func _check_cli_audit() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--audit-stage1="):
			_run_stage1_audit(a.substr("--audit-stage1=".length()))
			return


func _wait_and_audit(total_sec: float, tag: String, actors: Array, stats: Dictionary, step_sec: float = 0.15) -> void:
	var elapsed := 0.0
	var idx := 0
	while elapsed < total_sec:
		var dt := minf(step_sec, total_sec - elapsed)
		await get_tree().create_timer(dt).timeout
		elapsed += dt
		idx += 1
		stats["samples"] = int(stats["samples"]) + 1
		stats["clips"] = int(stats["clips"]) + _check_cutscene_clips("%s_t%02d" % [tag, idx], actors)


func _count_active_shadow_lights() -> int:
	var n := 0
	for l in find_children("*", "Light3D", true, false):
		var lt := l as Light3D
		if lt.is_visible_in_tree() and lt.shadow_enabled and lt.light_energy > 0.01:
			n += 1
	return n


func _capture_ellie_sprint_turnaround(out_dir: String) -> void:
	# Dedicated 360-deg close-up visual cloth-clipping verification of Dr. Ellie mid-sprint (Front, Right/Holster, Back, Left)!
	if not is_instance_valid(_cutscene_ellie) or not is_instance_valid(_cutscene_root):
		return
	var saved_pos := _cutscene_ellie.position
	var saved_rot := _cutscene_ellie.rotation_degrees
	var saved_cctv_vis := _cctv_overlay.visible if _cctv_overlay != null else false
	if _cctv_overlay != null:
		_cctv_overlay.visible = false
	_kill_shot_tweens()
	for m in _cutscene_monsters:
		if is_instance_valid(m):
			m.visible = false
	_cutscene_ellie.position = Vector3(0.0, 0.0, -3.5)
	_cutscene_ellie.rotation_degrees = Vector3.ZERO
	_cutscene_ellie.reset_motion_tracker()
	_cutscene_ellie.set_anim_mode(EllieCutsceneRigScript.AnimMode.SPRINT_FLEE)

	var studio_light := OmniLight3D.new()
	studio_light.position = Vector3(1.2, 2.2, -1.5)
	studio_light.light_color = Color(1.0, 0.98, 0.95)
	studio_light.light_energy = 4.2
	studio_light.omni_range = 8.0
	studio_light.shadow_enabled = false
	_cutscene_root.add_child(studio_light)

	var fill_light := OmniLight3D.new()
	fill_light.position = Vector3(-1.4, 1.4, -5.2)
	fill_light.light_color = Color(0.86, 0.94, 1.0)
	fill_light.light_energy = 2.8
	fill_light.omni_range = 8.0
	fill_light.shadow_enabled = false
	_cutscene_root.add_child(fill_light)

	var close_cam := Camera3D.new()
	close_cam.fov = 38.0
	_cutscene_root.add_child(close_cam)
	close_cam.current = true

	# Let sprint cycle reach peak leg-drive stride (~0.18s) then pause AnimationPlayer to inspect EVERY 90-deg angle cleanly!
	await get_tree().create_timer(0.18).timeout
	var ap: AnimationPlayer = _cutscene_ellie._anim_player if _cutscene_ellie.get("_anim_player") != null else null
	if ap != null:
		ap.pause()

	var center := Vector3(0.0, 0.90, -3.5)
	var views := [
		{"name": "closeup_sprint_front.png", "off": Vector3( 0.00, 0.14,  1.85)},
		{"name": "closeup_sprint_right.png", "off": Vector3(-1.85, 0.12,  0.15)},
		{"name": "closeup_sprint_back.png",  "off": Vector3( 0.00, 0.16, -1.85)},
		{"name": "closeup_sprint_left.png",  "off": Vector3( 1.85, 0.12,  0.15)},
	]
	for v in views:
		close_cam.look_at_from_position(center + (v["off"] as Vector3), center, Vector3.UP)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out_dir.path_join(v["name"] as String))

	if ap != null:
		ap.play()
	close_cam.queue_free()
	studio_light.queue_free()
	fill_light.queue_free()
	_cutscene_ellie.position = saved_pos
	_cutscene_ellie.rotation_degrees = saved_rot
	_cutscene_ellie.reset_motion_tracker()
	_audit_skip_vel_frames = 10
	if _cctv_overlay != null:
		_cctv_overlay.visible = saved_cctv_vis


func _save_audit_png(path_str: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path_str)
	# PNG disk flush blocks the main thread for ~100-180ms; skip velocity derivative on the 2 recovery frames only
	# (Hard bone angle limits STILL run on every single frame without exception!)
	_audit_skip_vel_frames = maxi(_audit_skip_vel_frames, 2)


func _audit_stage1_2d_bounds(tag: String) -> int:
	var issues := 0
	var vp_sz := get_viewport().get_visible_rect().size
	if _hud_layer == null:
		return 0
	for p in _hud_layer.find_children("*", "PanelContainer", true, false):
		var pc := p as PanelContainer
		if not pc.is_visible_in_tree():
			continue
		var r := pc.get_global_rect()
		if r.position.x < -2.0 or r.position.y < -2.0 or r.end.x > vp_sz.x + 2.0 or r.end.y > vp_sz.y + 2.0:
			issues += 1
			print("[TEXT_WARN] %s PANEL_OFFSCREEN name=%s rect=%s vp=%s" % [tag, pc.name, str(r), str(vp_sz)])
		for ch in pc.find_children("*", "Label", true, false):
			var lb := ch as Label
			if not lb.is_visible_in_tree():
				continue
			var lr := lb.get_global_rect()
			if lr.end.x > r.end.x + 4.0 or lr.end.y > r.end.y + 4.0:
				issues += 1
				print("[TEXT_WARN] %s LABEL_CLIP name=%s txt=%s lr=%s pr=%s" % [tag, lb.name, lb.text.left(24), str(lr), str(r)])
	return issues


func _run_stage1_audit(out_dir: String) -> void:
	_audit_mode = true
	_audit_bone_anomalies = 0
	_audit_max_head_yaw = 0.0
	_audit_max_head_pitch = 0.0
	_audit_max_head_roll = 0.0
	_audit_max_head_dps = 0.0
	_audit_max_body_dps = 0.0
	_audit_prev_shot = -1
	_audit_has_prev_bone = false
	var text_issues := 0
	var frozen_monsters := 0
	var min_lab9_move := 999.0
	DirAccess.make_dir_recursive_absolute(out_dir)
	var stats := {"clips": 0, "samples": 0}
	var fps_samples: Array[float] = []
	var actors_s012 := [
		{"name": "Ellie", "node": _cutscene_ellie},
		{"name": "LabRunner1", "node": _cutscene_monsters[0]},
		{"name": "LabRunner2", "node": _cutscene_monsters[1]},
		{"name": "LabBomber1", "node": _cutscene_monsters[2]},
		{"name": "LabBrute", "node": _cutscene_monsters[3]},
		{"name": "BgM1", "node": _cutscene_monsters[4]},
		{"name": "BgM2", "node": _cutscene_monsters[5]},
		{"name": "BgM3", "node": _cutscene_monsters[6]},
		{"name": "BgM4", "node": _cutscene_monsters[7]},
		{"name": "BgM5", "node": _cutscene_monsters[8]},
	]
	var actors_s3 := [
		{"name": "Ellie", "node": _cutscene_ellie},
		{"name": "CorrBrute", "node": _cutscene_monsters[9]},
		{"name": "CorrRunner1", "node": _cutscene_monsters[10]},
		{"name": "CorrRunner2", "node": _cutscene_monsters[11]},
		{"name": "CorrBomber", "node": _cutscene_monsters[12]},
	]
	var actors_s4 := [
		{"name": "Ellie", "node": _cutscene_ellie},
		{"name": "DoorRunner", "node": _cutscene_monsters[13]},
	]
	var actors_s5 := [
		{"name": "VentRunner", "node": _cutscene_monsters[14]},
	]
	var actors_s6 := [
		{"name": "Ellie", "node": _cutscene_ellie},
	]

	# Shot 0 (FULL 2.70s real duration!)
	await _wait_and_audit(1.35, "00_overview_a", actors_s012, stats)
	fps_samples.append(Engine.get_frames_per_second())
	await _save_audit_png(out_dir.path_join("00_shot0_institute_overview.png"))
	await _wait_and_audit(1.35, "00_overview_b", actors_s012, stats)

	# Shot 1 (FULL 3.20s real duration — calm typing + blackout + SHOCK_RECOIL!)
	_play_shot_1_lab_calm()
	await _wait_and_audit(0.95, "01a_calm", actors_s012, stats)
	fps_samples.append(Engine.get_frames_per_second())
	await _save_audit_png(out_dir.path_join("01a_shot1_lab_calm.png"))
	await _wait_and_audit(1.45, "01b_blackout", actors_s012, stats)
	await _save_audit_png(out_dir.path_join("01b_shot1_blackout_recoil.png"))
	await _wait_and_audit(0.80, "01c_end", actors_s012, stats)

	# Shot 2 (FULL 3.90s real duration + verify ALL 9 Mega-Lab monsters genuinely break out & move >= 2.0m!)
	_play_shot_2_lab_breach()
	await _wait_and_audit(0.18, "02_start", actors_s012, stats)
	var s2_start_pos: Array[Vector3] = []
	for mi in range(9):
		s2_start_pos.append(_cutscene_monsters[mi].position if is_instance_valid(_cutscene_monsters[mi]) else Vector3.ZERO)
	await _wait_and_audit(0.77, "02a_breach", actors_s012, stats)
	await _save_audit_png(out_dir.path_join("02a_shot2_mega_breach.png"))
	await _wait_and_audit(1.10, "02b_chase", actors_s012, stats)
	await _save_audit_png(out_dir.path_join("02b_shot2_pack_pursuit.png"))
	await _wait_and_audit(1.85, "02c_escape", actors_s012, stats)
	for mi in range(9):
		if is_instance_valid(_cutscene_monsters[mi]):
			var mv := s2_start_pos[mi].distance_to(_cutscene_monsters[mi].position)
			min_lab9_move = minf(min_lab9_move, mv)
			if mv < 2.0:
				frozen_monsters += 1
				print("[MOTION_WARN] Shot2 monster_%d moved only %.2fm (expected >= 2.0m!)" % [mi, mv])
			else:
				print("[MOTION_OK] Shot2 monster_%d moved=%.2fm final_pos=%s" % [mi, mv, str(_cutscene_monsters[mi].position)])
	fps_samples.append(Engine.get_frames_per_second())
	await _save_audit_png(out_dir.path_join("02c_shot2_through_open_airlock.png"))

	# Shot 3 (FULL 3.50s 34-METER CORRIDOR MARATHON CHASE!)
	_play_shot_3_corridor_chase()
	await _wait_and_audit(0.15, "03_start", actors_s3, stats)
	var s3_start_pos: Array[Vector3] = []
	for mi in range(9, 13):
		s3_start_pos.append(_cutscene_monsters[mi].position if is_instance_valid(_cutscene_monsters[mi]) else Vector3.ZERO)
	await _wait_and_audit(0.85, "03a_corr34m", actors_s3, stats)
	await _save_audit_png(out_dir.path_join("03a_shot3_corridor_34m_start.png"))
	await _wait_and_audit(1.50, "03b_corr34m", actors_s3, stats)
	await _save_audit_png(out_dir.path_join("03b_shot3_corridor_34m_sprint.png"))
	await _wait_and_audit(1.00, "03c_corr34m_close", actors_s3, stats)
	for idx_i in range(4):
		var mi := 9 + idx_i
		if is_instance_valid(_cutscene_monsters[mi]):
			var mv := s3_start_pos[idx_i].distance_to(_cutscene_monsters[mi].position)
			if mv < 3.0:
				frozen_monsters += 1
				print("[MOTION_WARN] Shot3 monster_%d moved only %.2fm!" % [mi, mv])
	fps_samples.append(Engine.get_frames_per_second())
	await _save_audit_png(out_dir.path_join("03c_shot3_ellie_closeup.png"))

	# Dedicated 4-angle studio close-up of Dr. Ellie mid-sprint (Front, Right/Holster, Back, Left!)
	await _capture_ellie_sprint_turnaround(out_dir)

	# Shot 4 (FULL 2.80s — INCLUDING post-lock vent-screech reaction at t=2.65s to verify ZERO 360° head spin!)
	_play_shot_4_door_slam()
	await _wait_and_audit(0.95, "04a_closing", actors_s4, stats)
	await _save_audit_png(out_dir.path_join("04a_shot4_door_closing.png"))
	await _wait_and_audit(0.70, "04b_locked", actors_s4, stats)
	await _save_audit_png(out_dir.path_join("04b_shot4_door_locked.png"))
	await _wait_and_audit(1.05, "04c_after_lock_head", actors_s4, stats)
	await _save_audit_png(out_dir.path_join("04c_shot4_after_lock_head_check.png"))
	await _wait_and_audit(0.15, "04d_tail", actors_s4, stats)

	# Shot 5 (FULL 2.10s Right Hex Air Vent Predator Reveal!)
	_play_shot_5_vent_tease()
	await _wait_and_audit(0.15, "05_start", actors_s5, stats)
	var s5_start_pos: Vector3 = _cutscene_monsters[14].position if is_instance_valid(_cutscene_monsters[14]) else Vector3.ZERO
	await _wait_and_audit(1.00, "05_vent_a", actors_s5, stats)
	await _save_audit_png(out_dir.path_join("05_shot5_vent_tease.png"))
	await _wait_and_audit(0.95, "05_vent_b", actors_s5, stats)
	if is_instance_valid(_cutscene_monsters[14]):
		var v_mv := s5_start_pos.distance_to(_cutscene_monsters[14].position)
		if v_mv < 0.45:
			frozen_monsters += 1
			print("[MOTION_WARN] Shot5 VentRunner moved only %.2fm!" % v_mv)
		else:
			print("[MOTION_OK] Shot5 VentRunner moved=%.2fm" % v_mv)

	# Shot 6 (FULL 2.70s Armory B3 Hero Shot — sprint-in + watch check!)
	_play_shot_6_armory_hero()
	await _wait_and_audit(0.55, "06a_hero_sprint", actors_s6, stats)
	await _save_audit_png(out_dir.path_join("06a_shot6_armory_sprint.png"))
	await _wait_and_audit(1.30, "06b_hero_watch", actors_s6, stats)
	fps_samples.append(Engine.get_frames_per_second())
	await _save_audit_png(out_dir.path_join("06b_shot6_armory_hero.png"))
	await _wait_and_audit(0.85, "06c_hero_end", actors_s6, stats)

	# Hand-off -> Live Wave 1 -> Wave 2 -> Wave 3 + Verify Audio Engine, Active VR Shadow Lights & Live FPS!
	finish_opening_cutscene()
	await get_tree().create_timer(0.85).timeout
	_quick_equip_weapon(pistol)
	await get_tree().create_timer(1.25).timeout
	var live_actors: Array = []
	for cm in monsters_root.get_children():
		if cm is SlekMonsterActor:
			live_actors.append({"name": str(cm.name), "node": cm})
	var live_clips := _check_cutscene_clips("07_wave1_live", live_actors)
	var live_fps := Engine.get_frames_per_second()
	var live_shadow_lights := _count_active_shadow_lights()
	var diorama_freed := (_cutscene_root == null)
	var w1_ok := (state == StageState.COMBAT_WAVES and _current_wave == 1 and _count_alive_monsters() == 3)
	var audio_ok: bool = (sfx != null and sfx.get_sound_names().size() >= 30 and sfx.get_music_bed_names().size() >= 3)
	text_issues += armory.audit_holo_board_and_signs("stage1_wave1")
	text_issues += _audit_stage1_2d_bounds("stage1_wave1")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("07_stage1_wave1.png"))

	for c in monsters_root.get_children():
		if c is SlekMonsterActor:
			(c as SlekMonsterActor).take_hit(9999.0, "head", c.global_position, Vector3.BACK)
	await get_tree().create_timer(2.85).timeout
	var w2_ok := (state == StageState.COMBAT_WAVES and _current_wave == 2 and _count_alive_monsters() == 4)
	text_issues += armory.audit_holo_board_and_signs("stage1_wave2")

	for c in monsters_root.get_children():
		if c is SlekMonsterActor:
			(c as SlekMonsterActor).take_hit(9999.0, "head", c.global_position, Vector3.BACK)
	await get_tree().create_timer(2.85).timeout
	var w3_ok := (state == StageState.COMBAT_WAVES and _current_wave == 3 and _count_alive_monsters() == 4)
	text_issues += armory.audit_holo_board_and_signs("stage1_wave3")

	var avg_fps := 0.0
	for fv in fps_samples:
		avg_fps += fv
	avg_fps = avg_fps / maxf(1.0, float(fps_samples.size()))

	print("[MONSTER_MOTION_AUDIT] frozen_monsters=%d min_lab9_move=%.2fm" % [frozen_monsters, min_lab9_move])
	print("[TEXT_BOUNDS_AUDIT] text_issues=%d" % text_issues)
	print("[BONE_SANITY_AUDIT] bone_anomalies=%d max_head_yaw=%.1f max_head_pitch=%.1f max_head_roll=%.1f max_head_dps=%.1f max_body_dps=%.1f" % [
		_audit_bone_anomalies, _audit_max_head_yaw, _audit_max_head_pitch, _audit_max_head_roll, _audit_max_head_dps, _audit_max_body_dps
	])
	print("[VR_PERF_AUDIT] cutscene_avg_fps=%.1f live_fps=%.1f live_shadow_lights=%d audio_sfx=%d music_beds=%d" % [
		avg_fps, live_fps, live_shadow_lights,
		sfx.get_sound_names().size() if sfx != null else 0,
		sfx.get_music_bed_names().size() if sfx != null else 0
	])
	print("[CLIP_CHECK_SUMMARY] samples=%d cutscene_clips=%d live_clips=%d total_clips=%d audio_sfx=%d music_beds=%d" % [
		int(stats["samples"]), int(stats["clips"]), live_clips, int(stats["clips"]) + live_clips,
		sfx.get_sound_names().size() if sfx != null else 0,
		sfx.get_music_bed_names().size() if sfx != null else 0
	])
	print("[STAGE1_BLOCKBUSTER_AUDIT_OK] diorama_freed=%s audio_ok=%s w1=%s w2=%s w3=%s total_clips=%d bone_anomalies=%d frozen_monsters=%d text_issues=%d" % [
		str(diorama_freed), str(audio_ok), str(w1_ok), str(w2_ok), str(w3_ok), int(stats["clips"]) + live_clips, _audit_bone_anomalies, frozen_monsters, text_issues
	])
	get_tree().quit(0)
