extends Node3D
class_name ArmoryB3Tutorial

## Stage 1: Armory B3 Tutorial, Live 3-Wave Defense & Interactive Sandbox Arena (SLEK).
## Features:
## - 100% open front combat lane with angled LEFT Weapon Rack & RIGHT Supply/SKIP Station
## - Straight-line monster pursuit + hard standoff barrier (no circling, no player clipping)
## - Full Dr. Ellie 3D body + lab-coat VR hands + [Ctrl/Space] Desktop Crouch + 360-deg smooth RMB turn
## - Glare-free camera-facing Holographic Wristwatch [V] (HP, Weapon, Ammo, Wave, Kills, Stance)
## - Dynamic 3D Laser Sight + impact dot (locks RED-ORANGE on Weakpoints/Targets/Barrels!)
## - Interactive Sandbox Drawer [M]: pick monster type (Runner / Bomber / Brute Boss / Mixed),
##   adjust spawn count (1..12), pick spawn lane, toggle Moving Target Drill, spawn Explosive Barrels,
##   toggle God Mode, and refill HP/Ammo anytime!

const SfxSynthScript := preload("res://scripts/audio/sfx_synth.gd")
const ArmoryBuilderScript := preload("res://scripts/env/armory_b3_builder.gd")
const XRPlayerRigScript := preload("res://scripts/xr/xr_player_rig.gd")
const SlekWeaponScript := preload("res://scripts/interactables/slek_weapon_3d.gd")
const AmmoMagScript := preload("res://scripts/interactables/ammo_mag.gd")
const PushButtonScript := preload("res://scripts/interactables/push_button.gd")
const MedkitScript := preload("res://scripts/interactables/medkit_and_core.gd")

const RUNNER_SCENE := preload("res://scenes/entities/runner_s01.tscn")
const BOMBER_SCENE := preload("res://scenes/entities/spitter_s02.tscn")
const BRUTE_SCENE := preload("res://scenes/entities/brute_s03.tscn")
const STAGE1_SCENE_PATH := "res://scenes/stage1_armory_b3.tscn"

enum TutorialPhase {
	INTRO_CUTSCENE,
	STEP_1_LOOK_TURN,
	STEP_2_GRAB_WEAPON,
	STEP_3_AIM_SHOOT,
	STEP_4_RELOAD,
	STEP_5_WATCH_ARSENAL,
	COMBAT_WAVES,
	FREE_SANDBOX,
	DEATH_CUTSCENE,
	VICTORY,
	GAME_OVER,
}

## Set true in scenes/player_tutorial_stage1.tscn for the clean Player-facing Tutorial Mode
## (hides Dev Sandbox drawer, God Mode, 3rd-Person debug cam & dev skip-all cheats).
@export var player_tutorial_mode: bool = false

enum SandboxMonsterChoice {
	RUNNER,
	BOMBER,
	BRUTE,
	MIXED,
}

enum SandboxSpawnLane {
	FRONT_DOOR,
	RIGHT_VENT,
	BOTH_LANES,
}


class PopUpTarget extends StaticBody3D:
	signal target_down(target_id: int)
	var target_id: int = 0
	var is_up: bool = false
	var is_hit: bool = false
	var moving_enabled: bool = false
	var auto_respawn: bool = false
	var base_pos: Vector3 = Vector3.ZERO
	var move_phase: float = 0.0
	var _move_time: float = 0.0
	var _respawn_timer: float = 0.0
	var _pivot: Node3D
	var _panel_mat: StandardMaterial3D
	var _sfx: Node

	func setup(tid: int, sfx_node: Node) -> void:
		target_id = tid
		_sfx = sfx_node
		base_pos = position
		move_phase = float(tid) * 1.9
		collision_layer = 0 # Enabled (1 | 2) only when raised upright!
		collision_mask = 0

		var base := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.46, 0.08, 0.26)
		base.mesh = bm
		base.position = Vector3(0.0, 0.04, 0.0)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.20, 0.24, 0.30)
		base.material_override = bmat
		add_child(base)

		# Solid pedestal base collider on Layer 1 so props never sink through the target rail base
		var base_body := StaticBody3D.new()
		base_body.collision_layer = 1
		base_body.collision_mask = 0
		var base_col := CollisionShape3D.new()
		var base_bs := BoxShape3D.new()
		base_bs.size = Vector3(0.46, 0.08, 0.26)
		base_col.shape = base_bs
		base_col.position = Vector3(0.0, 0.04, 0.0)
		base_body.add_child(base_col)
		add_child(base_body)

		_pivot = Node3D.new()
		_pivot.position = Vector3(0.0, 0.08, 0.0)
		_pivot.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
		add_child(_pivot)

		var pole := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.06, 0.98, 0.04)
		pole.mesh = pm
		pole.position = Vector3(0.0, 0.49, 0.0)
		pole.material_override = bmat
		_pivot.add_child(pole)

		var plate := MeshInstance3D.new()
		var plm := BoxMesh.new()
		plm.size = Vector3(0.52, 0.58, 0.04)
		plate.mesh = plm
		plate.position = Vector3(0.0, 1.18, 0.0)
		_panel_mat = StandardMaterial3D.new()
		_panel_mat.albedo_color = Color(0.18, 0.85, 1.0)
		_panel_mat.emission_enabled = true
		_panel_mat.emission = Color(0.18, 0.85, 1.0)
		_panel_mat.emission_energy_multiplier = 1.1
		plate.material_override = _panel_mat
		_pivot.add_child(plate)

		var bull := MeshInstance3D.new()
		var bulm := CylinderMesh.new()
		bulm.top_radius = 0.14
		bulm.bottom_radius = 0.14
		bulm.height = 0.055
		bulm.radial_segments = 12
		bull.mesh = bulm
		bull.position = Vector3(0.0, 1.18, 0.01)
		bull.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		var bull_mat := StandardMaterial3D.new()
		bull_mat.albedo_color = Color(1.0, 0.42, 0.12)
		bull_mat.emission_enabled = true
		bull_mat.emission = Color(1.0, 0.42, 0.12)
		bull_mat.emission_energy_multiplier = 1.6
		bull.material_override = bull_mat
		_pivot.add_child(bull)

		var col := CollisionShape3D.new()
		var cs := BoxShape3D.new()
		cs.size = Vector3(0.58, 0.66, 0.16)
		col.shape = cs
		col.position = Vector3(0.0, 1.24, 0.0)
		add_child(col)

	func _process(delta: float) -> void:
		if is_up and moving_enabled:
			_move_time += delta
			position.x = base_pos.x + sin(_move_time * 1.85 + move_phase) * 1.15
		elif not moving_enabled:
			position.x = lerpf(position.x, base_pos.x, minf(1.0, delta * 8.0))
		if _respawn_timer > 0.0:
			_respawn_timer -= delta
			if _respawn_timer <= 0.0 and auto_respawn:
				set_raised(true)

	func set_raised(raised: bool) -> void:
		is_up = raised
		is_hit = false
		_respawn_timer = 0.0
		collision_layer = (1 | 2) if raised else 0
		if _panel_mat != null:
			if raised:
				_panel_mat.albedo_color = Color(0.18, 0.85, 1.0)
				_panel_mat.emission = Color(0.18, 0.85, 1.0)
				_panel_mat.emission_energy_multiplier = 1.1
			else:
				_panel_mat.albedo_color = Color(0.22, 0.26, 0.32)
				_panel_mat.emission = Color(0.0, 0.0, 0.0)
				_panel_mat.emission_energy_multiplier = 0.0
		if _pivot != null:
			_pivot.visible = raised
		var tw := create_tween()
		tw.tween_property(_pivot, "rotation_degrees:x", 0.0 if raised else -90.0, 0.24).set_ease(Tween.EASE_OUT)

	func take_hit(_amount: float, _hit_zone: String = "body", hit_pos: Vector3 = Vector3.ZERO, hit_normal: Vector3 = Vector3.UP) -> Dictionary:
		if not is_up or is_hit:
			return {"applied": 0.0, "weakpoint": false, "killed": false}
		is_hit = true
		collision_layer = 0
		if _sfx != null:
			_sfx.play("target_hit", -5.0, 1.15)
		SlekMonsterVFX.spawn_armor_sparks(self, hit_pos if hit_pos != Vector3.ZERO else global_position + Vector3(0.0, 1.2, 0.0), hit_normal)
		if _panel_mat != null:
			_panel_mat.albedo_color = Color(0.24, 0.96, 0.45)
			_panel_mat.emission = Color(0.24, 0.96, 0.45)
		var tw := create_tween()
		tw.tween_property(_pivot, "rotation_degrees:x", -90.0, 0.24).set_ease(Tween.EASE_IN)
		if auto_respawn:
			_respawn_timer = 1.65
		target_down.emit(target_id)
		return {"applied": 100.0, "weakpoint": true, "killed": true}


class ExplosiveBarrel extends StaticBody3D:
	signal exploded(barrel_pos: Vector3)
	var _sfx: Node
	var _exploded: bool = false
	var _aoe_radius: float = 4.2
	var _aoe_damage: float = 65.0

	func setup(sfx_node: Node) -> void:
		_sfx = sfx_node
		collision_layer = 1 | 2 # Layer 1 (Obstacle for smart monster dodging) + Layer 2 (Shootable!)
		collision_mask = 0

		var body := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.28
		cm.bottom_radius = 0.28
		cm.height = 0.92
		cm.radial_segments = 14
		body.mesh = cm
		body.position = Vector3(0.0, 0.46, 0.0)
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(0.86, 0.14, 0.10)
		bmat.roughness = 0.42
		bmat.metallic = 0.28
		body.material_override = bmat
		add_child(body)

		var stripe := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.292
		sm.bottom_radius = 0.292
		sm.height = 0.18
		sm.radial_segments = 14
		stripe.mesh = sm
		stripe.position = Vector3(0.0, 0.48, 0.0)
		var smat := StandardMaterial3D.new()
		smat.albedo_color = Color(1.0, 0.72, 0.12)
		smat.emission_enabled = true
		smat.emission = Color(1.0, 0.56, 0.10)
		smat.emission_energy_multiplier = 1.6
		stripe.material_override = smat
		add_child(stripe)

		var col := CollisionShape3D.new()
		var cs := CylinderShape3D.new()
		cs.radius = 0.30
		cs.height = 0.95
		col.shape = cs
		col.position = Vector3(0.0, 0.47, 0.0)
		add_child(col)

	func take_hit(_amount: float, _hit_zone: String = "body", _hit_pos: Vector3 = Vector3.ZERO, _hit_normal: Vector3 = Vector3.UP) -> Dictionary:
		if _exploded:
			return {"applied": 0.0, "weakpoint": false, "killed": false}
		_exploded = true
		var blast_pos := global_position + Vector3(0.0, 0.55, 0.0)
		if _sfx != null:
			_sfx.play("acid_explosion", -1.0, 0.76)
		var host := get_parent()
		if host != null:
			SlekMonsterVFX.spawn_core_burst(host, blast_pos)
			SlekMonsterVFX.spawn_ground_fracture_impact(host, global_position)
		# Damage & stun all monsters within 4.2m blast radius!
		var tree := get_tree()
		if tree != null:
			for nd in tree.get_nodes_in_group("slek_monsters"):
				if not (nd is SlekMonsterActor):
					continue
				var m := nd as SlekMonsterActor
				if m.is_defeated:
					continue
				var d := global_position.distance_to(m.global_position)
				if d > _aoe_radius:
					continue
				var frac := clampf(d / _aoe_radius, 0.0, 1.0)
				var dmg := lerpf(_aoe_damage, 25.0, frac)
				var push := Vector3(m.global_position.x - global_position.x, 0.0, m.global_position.z - global_position.z)
				push = push.normalized() if push.length_squared() > 0.001 else Vector3.FORWARD
				m.take_hit(dmg, "weakpoint" if m.specimen_id == "S-03" else "body", m.global_position + Vector3(0.0, 0.8, 0.0), -push)
				if not m.is_defeated:
					m.apply_stun(lerpf(2.5, 1.0, frac), push * lerpf(5.0, 1.8, frac))
		exploded.emit(global_position)
		queue_free()
		return {"applied": _aoe_damage, "weakpoint": true, "killed": true}


var sfx: Node
var armory: ArmoryB3Builder
var player_rig: XRPlayerRig
var third_person_cam: Camera3D
var _is_third_person: bool = false

var pistol: SlekWeapon3D
var shotgun: SlekWeapon3D
var rifle: SlekWeapon3D
var weapons: Array[SlekWeapon3D] = []
var spare_mag: AmmoMag3D
var medkit: Node3D
var skip_3d_btn: Node3D
var targets: Array[PopUpTarget] = []
var monsters_root: Node3D
var barrels_root: Node3D
var popups_root: Node3D

var phase: TutorialPhase = TutorialPhase.INTRO_CUTSCENE
var _phase_timer: float = 0.0
var _intro_line_idx: int = 0
var _intro_cameo_monster: SlekMonsterActor = null
var _intro_cameo_tween: Tween = null
var _start_turn_rad: float = 0.0
var _targets_hit: int = 0
var _target_drill_score: int = 0
var _target_drill_mode: int = 0 # 0=Off, 1=Static, 2=Moving
var _shots_fired_in_step: int = 0
var _watch_checked_sec: float = 0.0
var _current_wave: int = 0
var _wave_enemies_left: int = 0
var _wave_intermission: float = 0.0
var _wave_spawn_grace: float = 0.0
var _is_transitioning_phase: bool = false
var _victory_auto_timer: float = 0.0
var _victory_auto_cancelled: bool = false
var _total_kills: int = 0
var _xr_b_was_down: bool = false
var _xr_y_was_down: bool = false
var _xr_a_was_down: bool = false

# Sandbox Spawner Configuration
var sandbox_choice: SandboxMonsterChoice = SandboxMonsterChoice.RUNNER
var sandbox_count: int = 3
var sandbox_lane: SandboxSpawnLane = SandboxSpawnLane.FRONT_DOOR
var sandbox_panel_open: bool = false

var _font: Font
var _hud_layer: CanvasLayer
var _fade_rect: ColorRect
var _step_badge_lbl: Label
var _title_lbl: Label
var _body_lbl: Label
var _progress_lbl: Label
var _controls_lbl: Label
var _skip_step_btn: Button
var _skip_all_btn: Button
var _goto_stage1_btn: Button
var _crouch_btn: Button
var _watch_btn: Button
var _sandbox_toggle_btn: Button
var _cam_toggle_btn: Button
var _restart_btn: Button
var _reticle_dot: ColorRect
var _mouse_hint_panel: PanelContainer

# Cinematic Dr. Ellie Death Cutscene Overlay
var _death_overlay: Control
var _death_bg: ColorRect
var _death_card: PanelContainer
var _death_sub_lbl: Label
var _death_stats_lbl: Label
var _death_retry_wave_btn: Button
var _death_restart_all_btn: Button
var _death_stage: int = 0

# Sandbox Control Drawer Widgets
var _sandbox_panel: PanelContainer
var _sb_monster_btns: Dictionary = {}
var _sb_lane_btns: Dictionary = {}
var _sb_count_lbl: Label
var _sb_target_btn: Button
var _sb_god_btn: Button
var _sb_status_lbl: Label


func _ready() -> void:
	_font = load("res://resources/thai_font.tres") as Font

	sfx = SfxSynthScript.new()
	sfx.name = "TutorialSFX"
	add_child(sfx)

	armory = ArmoryBuilderScript.new()
	armory.name = "ArmoryB3"
	add_child(armory)

	player_rig = XRPlayerRigScript.new()
	player_rig.name = "XRPlayerRig"
	player_rig.sfx = sfx
	add_child(player_rig)
	player_rig._head_pitch = -0.05
	player_rig.snap_turned.connect(_on_player_snap_turned)
	player_rig.player_died.connect(_on_player_died)
	player_rig.crouch_state_changed.connect(_on_crouch_state_changed)
	player_rig.mouse_capture_changed.connect(_on_mouse_capture_changed)
	if player_rig.left_hand != null and player_rig.left_hand.trail != null:
		player_rig.left_hand.trail.set_trails_enabled(false)
	if player_rig.right_hand != null and player_rig.right_hand.trail != null:
		player_rig.right_hand.trail.set_trails_enabled(false)

	# 3rd-Person Over-Shoulder Camera attached to player_rig (cull_mask=3 displays full Dr. Ellie 3D model!)
	third_person_cam = Camera3D.new()
	third_person_cam.name = "DrEllieThirdPersonCam"
	third_person_cam.fov = 62.0
	third_person_cam.cull_mask = 3
	third_person_cam.position = Vector3(0.62, 1.72, 1.48)
	player_rig.add_child(third_person_cam)
	third_person_cam.look_at(Vector3(0.0, 1.25, -2.5), Vector3.UP)
	third_person_cam.current = false

	monsters_root = Node3D.new()
	monsters_root.name = "ActiveMonsters"
	add_child(monsters_root)

	barrels_root = Node3D.new()
	barrels_root.name = "ExplosiveBarrels"
	add_child(barrels_root)

	popups_root = Node3D.new()
	popups_root.name = "DamagePopups"
	add_child(popups_root)

	_build_arsenal_and_props()
	_build_training_targets()
	_build_tutorial_hud()
	_build_death_cutscene_overlay()
	if not player_tutorial_mode:
		_build_sandbox_drawer()

	_enter_phase(TutorialPhase.INTRO_CUTSCENE)
	_check_cli_audit()


func _build_arsenal_and_props() -> void:
	var props := Node3D.new()
	props.name = "ArmoryProps"
	add_child(props)

	# Mount EVERY weapon & prop directly onto ArmoryB3Builder's exact non-overlapping sockets!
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
		w.weapon_grabbed.connect(_on_any_weapon_grabbed)
		w.fired.connect(_on_any_weapon_fired)
		w.reloaded.connect(_on_any_weapon_reloaded)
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

	skip_3d_btn = PushButtonScript.new()
	skip_3d_btn.name = "SkipStep3DButton"
	skip_3d_btn.button_id = 99
	skip_3d_btn.button_color = Color(1.0, 0.68, 0.16)
	skip_3d_btn.button_label_text = "SKIP"
	skip_3d_btn.display_name_th = "ปุ่มข้ามขั้นตอนนี้ (SKIP)"
	skip_3d_btn.sfx = sfx
	props.add_child(skip_3d_btn)
	skip_3d_btn.global_transform = armory.skip_btn_mount.global_transform
	skip_3d_btn.register_hands(player_rig.left_hand, player_rig.right_hand)
	skip_3d_btn.pressed.connect(func(_id: int): skip_current_step())


func _build_training_targets() -> void:
	var positions := [
		Vector3(-1.85, 0.0, -5.8),
		Vector3( 0.00, 0.0, -6.5),
		Vector3( 1.85, 0.0, -5.8),
	]
	for i in positions.size():
		var t := PopUpTarget.new()
		t.name = "TrainingTarget_%d" % (i + 1)
		t.position = positions[i]
		add_child(t)
		t.setup(i + 1, sfx)
		t.target_down.connect(_on_training_target_down)
		targets.append(t)


func _build_tutorial_hud() -> void:
	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "TutorialHUD"
	_hud_layer.layer = 20
	add_child(_hud_layer)

	_fade_rect = ColorRect.new()
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0.0, 0.0, 0.0, 0.0)
	_hud_layer.add_child(_fade_rect)

	var card := PanelContainer.new()
	card.name = "TutorialBottomHUDCard"
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 1.0
	card.anchor_bottom = 1.0
	card.offset_left = -540
	card.offset_right = 540
	card.offset_top = -12
	card.offset_bottom = -12
	card.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.065, 0.11, 0.88)
	sb.border_color = Color(0.20, 0.80, 0.98, 0.92)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(11)
	card.add_theme_stylebox_override("panel", sb)
	card.mouse_entered.connect(func(): player_rig.ui_hover_blocked = true)
	card.mouse_exited.connect(func(): player_rig.ui_hover_blocked = false)
	_hud_layer.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	card.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	vb.add_child(top_row)

	_step_badge_lbl = _mk_lbl("ด่านที่ 1: ห้องเก็บอาวุธ B3 (ดร.เอลลี่)", 13, Color(0.32, 0.94, 1.0))
	_step_badge_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_step_badge_lbl)

	_progress_lbl = _mk_lbl("HP: 100 | คลื่น: เตรียมพร้อม", 13, Color(0.45, 0.98, 0.65))
	top_row.add_child(_progress_lbl)

	_title_lbl = _mk_lbl("กำลังโหลดบทฝึกสอน...", 16, Color(1.0, 0.88, 0.42))
	_title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_title_lbl)

	_body_lbl = _mk_lbl("", 13, Color(0.94, 0.97, 1.0))
	_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_body_lbl)

	if player_tutorial_mode:
		_controls_lbl = _mk_lbl("[คลิกขวาค้าง] หันมอง | [คลิกซ้าย] ยิง | [F] หยิบปืน/ยา | [1/2/3] อาวุธ | [R] รีโหลด | [Space/Ctrl] ย่อตัว | [V] ดูนาฬิกา", 11, Color(0.76, 0.86, 0.94))
	else:
		_controls_lbl = _mk_lbl("[คลิกขวาค้าง] หัน 360° | [คลิกซ้าย] ยิง | [F] หยิบ | [1/2/3] อาวุธ | [R] รีโหลด | [Space/Ctrl] ย่อตัว | [V] นาฬิกา", 11, Color(0.74, 0.84, 0.92))
	_controls_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(_controls_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	vb.add_child(btn_row)

	_watch_btn = _mk_btn("ดูนาฬิกา [V]", func(): player_rig.toggle_watch_check())
	btn_row.add_child(_watch_btn)

	_crouch_btn = _mk_btn("ก้มย่อตัว [Space]", func(): player_rig.toggle_crouch())
	btn_row.add_child(_crouch_btn)

	_sandbox_toggle_btn = _mk_btn("สนามซ้อม [M]", toggle_sandbox_drawer)
	_sandbox_toggle_btn.visible = not player_tutorial_mode
	btn_row.add_child(_sandbox_toggle_btn)

	_cam_toggle_btn = _mk_btn("มุมมอง 3rd [C]", toggle_camera_view)
	_cam_toggle_btn.visible = not player_tutorial_mode
	btn_row.add_child(_cam_toggle_btn)

	_skip_step_btn = _mk_btn("ข้ามขั้น [Enter]", skip_current_step)
	btn_row.add_child(_skip_step_btn)

	_skip_all_btn = _mk_btn("ข้ามไปสู้ 3 คลื่น [Backspace]", skip_entire_tutorial)
	btn_row.add_child(_skip_all_btn)

	_goto_stage1_btn = _mk_btn("ไปคัทซีนด่าน 1 [Enter]", transition_to_stage1_cutscene)
	_goto_stage1_btn.modulate = Color(0.45, 1.0, 0.72)
	_goto_stage1_btn.visible = false
	btn_row.add_child(_goto_stage1_btn)

	_restart_btn = _mk_btn("เริ่มฝึกใหม่", restart_stage)
	_restart_btn.visible = false
	btn_row.add_child(_restart_btn)


func _build_death_cutscene_overlay() -> void:
	_death_overlay = Control.new()
	_death_overlay.name = "DrEllieDeathCutsceneOverlay"
	_death_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_overlay.visible = false
	_hud_layer.add_child(_death_overlay)

	_death_bg = ColorRect.new()
	_death_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death_bg.color = Color(0.04, 0.012, 0.016, 0.0)
	_death_overlay.add_child(_death_bg)

	# Dramatic bottom-center radio subtitle during Dr. Ellie's collapse beat
	_death_sub_lbl = _mk_lbl("", 20, Color(1.0, 0.86, 0.82))
	_death_sub_lbl.anchor_left = 0.1
	_death_sub_lbl.anchor_right = 0.9
	_death_sub_lbl.anchor_top = 0.72
	_death_sub_lbl.anchor_bottom = 0.84
	_death_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_sub_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD
	_death_overlay.add_child(_death_sub_lbl)

	# Full Cinematic "DR. ELLIE DOWN" retry card revealed AFTER the collapse cutscene completes!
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
	dsb.set_content_margin_all(22)
	_death_card.add_theme_stylebox_override("panel", dsb)
	_death_card.mouse_entered.connect(func(): player_rig.ui_hover_blocked = true)
	_death_card.mouse_exited.connect(func(): player_rig.ui_hover_blocked = false)
	_death_card.visible = false
	_death_overlay.add_child(_death_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_death_card.add_child(vb)

	var flatline_tag := _mk_lbl("[ CRITICAL FLATLINE — ARES STATION B3 ]", 13, Color(1.0, 0.42, 0.35))
	flatline_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(flatline_tag)

	var dead_title := _mk_lbl("สัญญาณชีพขาดหาย — ดร.เอลลี่ พลาดท่า", 23, Color(0.96, 0.44, 0.38))
	dead_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(dead_title)

	var dead_quote := _mk_lbl("ฝูงสิ่งมีชีวิตทดลองชั้น B3 เข้าถึงตัวดร.เอลลี่ได้สำเร็จ...\nเตรียมอาวุธให้พร้อมและลองป้องกันห้องเก็บอาวุธอีกครั้ง", 14, Color(0.94, 0.90, 0.90))
	dead_quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dead_quote.autowrap_mode = TextServer.AUTOWRAP_WORD
	vb.add_child(dead_quote)

	_death_stats_lbl = _mk_lbl("คลื่นที่ไปถึง: 1/3  |  กำจัดมอนสเตอร์: 0 ตัว", 14, Color(1.0, 0.85, 0.42))
	_death_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_death_stats_lbl)

	var btn_box := HBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 12)
	btn_box.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(btn_box)

	_death_retry_wave_btn = _mk_btn("เริ่มสู้คลื่นที่ 1 ใหม่ [Enter]", retry_from_combat_waves)
	_death_retry_wave_btn.add_theme_font_size_override("font_size", 14)
	_death_retry_wave_btn.modulate = Color(0.45, 1.0, 0.72)
	btn_box.add_child(_death_retry_wave_btn)

	_death_restart_all_btn = _mk_btn("เริ่มด่านฝึกสอนตั้งแต่ต้น", restart_stage)
	_death_restart_all_btn.add_theme_font_size_override("font_size", 14)
	btn_box.add_child(_death_restart_all_btn)


func _build_sandbox_drawer() -> void:
	_sandbox_panel = PanelContainer.new()
	_sandbox_panel.name = "SandboxSpawnerDrawer"
	_sandbox_panel.anchor_left = 1.0
	_sandbox_panel.anchor_right = 1.0
	_sandbox_panel.anchor_top = 0.0
	_sandbox_panel.anchor_bottom = 0.0
	_sandbox_panel.offset_left = -360
	_sandbox_panel.offset_right = -14
	_sandbox_panel.offset_top = 14
	_sandbox_panel.offset_bottom = 14
	_sandbox_panel.grow_vertical = Control.GROW_DIRECTION_END
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.06, 0.105, 0.92)
	sb.border_color = Color(1.0, 0.62, 0.18, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(12)
	_sandbox_panel.add_theme_stylebox_override("panel", sb)
	_sandbox_panel.mouse_entered.connect(func(): player_rig.ui_hover_blocked = true)
	_sandbox_panel.mouse_exited.connect(func(): player_rig.ui_hover_blocked = false)
	_sandbox_panel.visible = false
	_hud_layer.add_child(_sandbox_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	_sandbox_panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var title := _mk_lbl("แผงสนามซ้อม & ปล่อยมอน (Sandbox)", 14, Color(1.0, 0.78, 0.28))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	hdr.add_child(_mk_btn("ปิด [M]", toggle_sandbox_drawer))

	vb.add_child(_mk_lbl("1. เลือกประเภทมอนสเตอร์:", 12, Color(0.60, 0.92, 1.0)))
	var m_grid := GridContainer.new()
	m_grid.columns = 2
	m_grid.add_theme_constant_override("h_separation", 6)
	m_grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(m_grid)

	var monster_opts := [
		[SandboxMonsterChoice.RUNNER, "Runner S-01 (ตัววิ่ง)"],
		[SandboxMonsterChoice.BOMBER, "Bomber S-02 (ตัวระเบิด)"],
		[SandboxMonsterChoice.BRUTE, "Brute S-03 (บอสยักษ์)"],
		[SandboxMonsterChoice.MIXED, "คละฝูง (Mixed Squad)"],
	]
	for opt in monster_opts:
		var ch: SandboxMonsterChoice = opt[0]
		var b := _mk_btn(opt[1], func(): _select_sandbox_monster(ch))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		m_grid.add_child(b)
		_sb_monster_btns[ch] = b

	vb.add_child(_mk_lbl("2. จำนวนมอนสเตอร์ที่จะปล่อย:", 12, Color(0.60, 0.92, 1.0)))
	var cnt_row := HBoxContainer.new()
	cnt_row.add_theme_constant_override("separation", 6)
	vb.add_child(cnt_row)
	cnt_row.add_child(_mk_btn(" - ", func(): _set_sandbox_count(sandbox_count - 1)))
	_sb_count_lbl = _mk_lbl("3 ตัว", 15, Color(1.0, 0.92, 0.45))
	_sb_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sb_count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cnt_row.add_child(_sb_count_lbl)
	cnt_row.add_child(_mk_btn(" + ", func(): _set_sandbox_count(sandbox_count + 1)))
	for preset in [1, 3, 6, 10]:
		var p_val: int = preset
		cnt_row.add_child(_mk_btn("x%d" % p_val, func(): _set_sandbox_count(p_val)))

	vb.add_child(_mk_lbl("3. ทิศทางที่มอนสเตอร์บุก:", 12, Color(0.60, 0.92, 1.0)))
	var lane_row := HBoxContainer.new()
	lane_row.add_theme_constant_override("separation", 5)
	vb.add_child(lane_row)
	for l_opt in [
		[SandboxSpawnLane.FRONT_DOOR, "ประตูหน้า"],
		[SandboxSpawnLane.RIGHT_VENT, "ช่องลมขวา"],
		[SandboxSpawnLane.BOTH_LANES, "ทั้ง 2 ทาง"],
	]:
		var ln: SandboxSpawnLane = l_opt[0]
		var lb := _mk_btn(l_opt[1], func(): _select_sandbox_lane(ln))
		lb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lane_row.add_child(lb)
		_sb_lane_btns[ln] = lb

	# Big Primary Spawn & Clear buttons
	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 6)
	vb.add_child(act_row)
	var spawn_btn := _mk_btn("ปล่อยมอนทันที!", spawn_sandbox_wave)
	spawn_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spawn_btn.modulate = Color(1.0, 0.88, 0.45)
	act_row.add_child(spawn_btn)
	var clear_btn := _mk_btn("ล้างมอนทั้งหมด", clear_all_sandbox_monsters)
	clear_btn.modulate = Color(1.0, 0.58, 0.52)
	act_row.add_child(clear_btn)

	vb.add_child(_mk_lbl("4. ลูกเล่นฝึกซ้อมพิเศษ:", 12, Color(0.60, 0.92, 1.0)))
	var toys_grid := GridContainer.new()
	toys_grid.columns = 2
	toys_grid.add_theme_constant_override("h_separation", 6)
	toys_grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(toys_grid)

	_sb_target_btn = _mk_btn("เป้าฝึกยิง: ปิด", cycle_target_drill_mode)
	_sb_target_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toys_grid.add_child(_sb_target_btn)

	var barrel_btn := _mk_btn("วางถังระเบิด (x2)", spawn_explosive_barrels)
	barrel_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toys_grid.add_child(barrel_btn)

	_sb_god_btn = _mk_btn("อมตะ: ปิด", toggle_god_mode)
	_sb_god_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toys_grid.add_child(_sb_god_btn)

	var refill_btn := _mk_btn("เติมเลือด + กระสุนเต็ม", refill_player_and_ammo)
	refill_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toys_grid.add_child(refill_btn)

	var test_death_btn := _mk_btn("จำลองคัทซีนตาย (Test)", func():
		player_rig.god_mode = false
		_refresh_sandbox_ui()
		player_rig.apply_player_damage(999.0, "instant_kill_blast", 0.0)
	)
	test_death_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	test_death_btn.modulate = Color(1.0, 0.56, 0.50)
	vb.add_child(test_death_btn)

	_sb_status_lbl = _mk_lbl("มอนในสนาม: 0 ตัว | คะแนนเป้า: 0", 11, Color(0.75, 0.96, 0.82))
	vb.add_child(_sb_status_lbl)

	_refresh_sandbox_ui()


func _mk_lbl(txt: String, sz: int, col: Color) -> Label:
	var l := Label.new()
	if _font != null:
		l.add_theme_font_override("font", _font)
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.modulate = col
	return l


func _mk_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	if _font != null:
		b.add_theme_font_override("font", _font)
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE # Prevents clicked HUD buttons from stealing Enter/Space skip & crouch keys!
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Color(0.95, 0.98, 1.0))
	b.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	b.add_theme_color_override("font_pressed_color", Color(0.82, 0.96, 1.0))
	var normal_sb := StyleBoxFlat.new()
	normal_sb.bg_color = Color(0.11, 0.18, 0.28, 0.96)
	normal_sb.border_color = Color(0.26, 0.56, 0.80, 0.90)
	normal_sb.set_border_width_all(1)
	normal_sb.set_corner_radius_all(6)
	normal_sb.set_content_margin_all(5)
	var hover_sb := normal_sb.duplicate() as StyleBoxFlat
	hover_sb.bg_color = Color(0.17, 0.28, 0.42, 1.0)
	hover_sb.border_color = Color(0.36, 0.88, 1.0, 1.0)
	var pressed_sb := normal_sb.duplicate() as StyleBoxFlat
	pressed_sb.bg_color = Color(0.08, 0.13, 0.21, 1.0)
	b.add_theme_stylebox_override("normal", normal_sb)
	b.add_theme_stylebox_override("hover", hover_sb)
	b.add_theme_stylebox_override("pressed", pressed_sb)
	b.pressed.connect(cb)
	return b


func toggle_sandbox_drawer() -> void:
	if player_tutorial_mode:
		return
	sandbox_panel_open = not sandbox_panel_open
	if sandbox_panel_open and phase == TutorialPhase.VICTORY:
		_victory_auto_cancelled = true
	if _sandbox_panel != null:
		_sandbox_panel.visible = sandbox_panel_open
	if not sandbox_panel_open:
		player_rig.ui_hover_blocked = false
	_refresh_sandbox_ui()


func _on_mouse_capture_changed(_captured: bool) -> void:
	pass


func _select_sandbox_monster(ch: SandboxMonsterChoice) -> void:
	sandbox_choice = ch
	if ch == SandboxMonsterChoice.BRUTE and sandbox_count > 3:
		sandbox_count = 1
	_refresh_sandbox_ui()


func _set_sandbox_count(n: int) -> void:
	var max_n := 4 if sandbox_choice == SandboxMonsterChoice.BRUTE else 12
	sandbox_count = clampi(n, 1, max_n)
	_refresh_sandbox_ui()


func _select_sandbox_lane(ln: SandboxSpawnLane) -> void:
	sandbox_lane = ln
	_refresh_sandbox_ui()


func _refresh_sandbox_ui() -> void:
	for k in _sb_monster_btns.keys():
		var b: Button = _sb_monster_btns[k]
		b.modulate = Color(0.35, 1.0, 0.72) if k == sandbox_choice else Color(0.82, 0.86, 0.92)
	for k in _sb_lane_btns.keys():
		var b: Button = _sb_lane_btns[k]
		b.modulate = Color(0.35, 1.0, 0.72) if k == sandbox_lane else Color(0.82, 0.86, 0.92)
	if _sb_count_lbl != null:
		_sb_count_lbl.text = "%d ตัว" % sandbox_count
	if _sb_god_btn != null:
		_sb_god_btn.text = "อมตะ: เปิด" if player_rig.god_mode else "อมตะ: ปิด"
		_sb_god_btn.modulate = Color(1.0, 0.86, 0.28) if player_rig.god_mode else Color(0.88, 0.90, 0.94)
	if _sb_target_btn != null:
		var t_names := ["เป้าฝึกยิง: ปิด", "เป้าฝึกยิง: นิ่ง", "เป้าฝึกยิง: เคลื่อนที่!"]
		_sb_target_btn.text = t_names[_target_drill_mode]
		_sb_target_btn.modulate = Color(0.35, 1.0, 0.95) if _target_drill_mode > 0 else Color(0.88, 0.90, 0.94)


func spawn_sandbox_wave() -> void:
	if phase != TutorialPhase.FREE_SANDBOX:
		_enter_phase(TutorialPhase.FREE_SANDBOX)
	armory.set_front_door_open(true)
	armory.set_emergency_alarm(true)
	var use_front := (sandbox_lane == SandboxSpawnLane.FRONT_DOOR or sandbox_lane == SandboxSpawnLane.BOTH_LANES)
	var use_vent := (sandbox_lane == SandboxSpawnLane.RIGHT_VENT or sandbox_lane == SandboxSpawnLane.BOTH_LANES)
	armory.set_direction_warnings(use_front, use_vent)

	if _get_held_weapon() == null:
		_quick_equip_weapon(pistol)

	for i in range(sandbox_count):
		var scene: PackedScene = RUNNER_SCENE
		match sandbox_choice:
			SandboxMonsterChoice.RUNNER:
				scene = RUNNER_SCENE
			SandboxMonsterChoice.BOMBER:
				scene = BOMBER_SCENE
			SandboxMonsterChoice.BRUTE:
				scene = BRUTE_SCENE
			SandboxMonsterChoice.MIXED:
				if i == 0 and sandbox_count >= 5:
					scene = BRUTE_SCENE
				elif i % 3 == 1:
					scene = BOMBER_SCENE
				else:
					scene = RUNNER_SCENE

		var spawn_from_vent := false
		if sandbox_lane == SandboxSpawnLane.RIGHT_VENT:
			spawn_from_vent = true
		elif sandbox_lane == SandboxSpawnLane.BOTH_LANES:
			spawn_from_vent = (i % 3 == 2) and (scene != BRUTE_SCENE)

		var pos := Vector3.ZERO
		if spawn_from_vent:
			var row := i / 2
			pos = Vector3(4.5, 0.0, -7.2 - float(row) * 1.15 + randf_range(-0.20, 0.20))
		else:
			var col_idx := i % 3
			var row_idx := i / 3
			var x_off := (float(col_idx) - 1.0) * 1.25
			if sandbox_count == 1:
				x_off = 0.0
			pos = Vector3(x_off, 0.0, -11.6 - float(row_idx) * 1.65)
		_spawn_combat_monster(scene, pos)

	if sfx != null:
		sfx.play("monster_roar", -6.0, 0.72 if sandbox_choice == SandboxMonsterChoice.BRUTE else 1.45)

	var label_map := {
		SandboxMonsterChoice.RUNNER: "Runner S-01",
		SandboxMonsterChoice.BOMBER: "Bomber S-02",
		SandboxMonsterChoice.BRUTE: "Brute S-03 (Boss)",
		SandboxMonsterChoice.MIXED: "ฝูงผสม (Mixed)",
	}
	_set_prompt(
		"โหมดสนามซ้อมอิสระ (Sandbox Arena)",
		"ปล่อย %s จำนวน %d ตัวแล้ว!" % [label_map[sandbox_choice], sandbox_count],
		"มอนสเตอร์วิ่งเข้าหาตัวตรงๆ พร้อมระยะกันชน — เล็งตามจุดเลเซอร์สีแดง (จุดอ่อน) หรือยิงถังระเบิดช่วยกำจัดฝูงได้เลย!",
		"เปิด/ปิดแผงปล่อยมอน [M] | ย่อตัว [Ctrl/Space] | ดูนาฬิกา [V]"
	)


func clear_all_sandbox_monsters() -> void:
	_clear_monsters()
	_wave_enemies_left = 0
	if phase == TutorialPhase.COMBAT_WAVES:
		_enter_phase(TutorialPhase.FREE_SANDBOX)
	armory.set_emergency_alarm(false)
	armory.set_direction_warnings(false, false)
	if sfx != null:
		sfx.play("button_click", -8.0, 0.9)


func cycle_target_drill_mode() -> void:
	_target_drill_mode = (_target_drill_mode + 1) % 3
	for t in targets:
		t.auto_respawn = (_target_drill_mode > 0)
		t.moving_enabled = (_target_drill_mode == 2)
		t.set_raised(_target_drill_mode > 0)
	if sfx != null:
		sfx.play("button_click", -8.0, 1.15)
	_refresh_sandbox_ui()


func spawn_explosive_barrels() -> void:
	for c in barrels_root.get_children():
		c.queue_free()
	# Placed cleanly at z = -4.35m (1.45m clear of the z = -5.8m moving targets rail — ZERO overlap!)
	for b_pos in [Vector3(-1.55, 0.0, -4.35), Vector3(1.55, 0.0, -4.35)]:
		var b := ExplosiveBarrel.new()
		b.position = b_pos
		barrels_root.add_child(b)
		b.setup(sfx)
	if sfx != null:
		sfx.play("grab", -9.0, 0.85)


func toggle_god_mode() -> void:
	player_rig.god_mode = not player_rig.god_mode
	if player_rig.god_mode:
		player_rig.player_hp = player_rig.max_player_hp
	if sfx != null:
		sfx.play("heal" if player_rig.god_mode else "button_click", -8.0)
	_refresh_sandbox_ui()


func refill_player_and_ammo() -> void:
	player_rig.player_hp = player_rig.max_player_hp
	player_rig.trigger_lock_timer = 0.0
	for w in weapons:
		w.ammo_in_mag = w.max_mag_ammo
		w.reserve_ammo = w.max_mag_ammo * 5
		w.mag_inserted = true
		w._refresh_ammo_ui()
	if sfx != null:
		sfx.play("heal", -6.0, 1.15)


func toggle_camera_view() -> void:
	if player_rig.is_openxr_active or player_tutorial_mode:
		return
	_is_third_person = not _is_third_person
	third_person_cam.current = _is_third_person
	player_rig.xr_camera.current = not _is_third_person
	if _cam_toggle_btn != null:
		_cam_toggle_btn.text = "มุมมอง VR 1st [C]" if _is_third_person else "มุมมอง ดร.เอลลี่ [C]"


func _on_crouch_state_changed(crouching: bool) -> void:
	if _crouch_btn != null:
		_crouch_btn.text = "ลุกยืน [Space]" if crouching else "ก้มย่อตัว [Space]"


func _spawn_damage_popup(world_pos: Vector3, dmg: float, is_wp: bool, hit_zone: String, killed: bool) -> void:
	if popups_root == null or dmg <= 0.5:
		return
	var lbl := Label3D.new()
	lbl.font = _font
	lbl.shaded = false
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.pixel_size = 0.0042
	lbl.font_size = 30 if (is_wp or killed) else 22
	lbl.outline_size = 6
	lbl.outline_modulate = Color(0.0, 0.0, 0.0)
	if killed:
		lbl.text = "-%d KILL!" % int(round(dmg))
		lbl.modulate = Color(1.0, 0.34, 0.18)
	elif is_wp:
		lbl.text = "-%d CRIT!" % int(round(dmg))
		lbl.modulate = Color(1.0, 0.82, 0.16)
	elif hit_zone == "body" and dmg < 10.0:
		lbl.text = "-%d ARMOR" % int(round(dmg))
		lbl.modulate = Color(0.70, 0.78, 0.88)
	else:
		lbl.text = "-%d" % int(round(dmg))
		lbl.modulate = Color(0.95, 0.98, 1.0)
	lbl.position = world_pos + Vector3(randf_range(-0.12, 0.12), 0.12, 0.0)
	popups_root.add_child(lbl)

	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y + 0.55, 0.65).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.65).set_delay(0.18)
	tw.chain().tween_callback(lbl.queue_free)


func _on_weapon_shot_impacted(hit_pos: Vector3, applied_dmg: float, is_weakpoint: bool, hit_zone: String, killed: bool) -> void:
	_spawn_damage_popup(hit_pos, applied_dmg, is_weakpoint, hit_zone, killed)
	if is_weakpoint and sfx != null:
		sfx.play("target_hit", -11.0, 1.55 if killed else 1.32)


func _cleanup_intro_cutscene() -> void:
	if _intro_cameo_tween != null and _intro_cameo_tween.is_valid():
		_intro_cameo_tween.kill()
		_intro_cameo_tween = null
	if _intro_cameo_monster != null and is_instance_valid(_intro_cameo_monster):
		_intro_cameo_monster.queue_free()
		_intro_cameo_monster = null
	if armory != null:
		armory.set_lighting_state("combat")
		armory.set_front_door_open(false)


func _spawn_intro_breach_cameo() -> void:
	_cleanup_intro_cutscene()
	if armory != null:
		armory.set_lighting_state("emergency")
	var cameo := RUNNER_SCENE.instantiate() as SlekMonsterActor
	cameo.name = "IntroCutsceneRunnerCameo"
	cameo.ai_active = false
	cameo.sfx = sfx
	cameo.position = Vector3(-1.85, 0.0, -12.4)
	cameo.rotation_degrees = Vector3(0.0, 52.0, 0.0)
	add_child(cameo)
	cameo._set_combat_colliders_enabled(false)
	cameo.play_clip("sprint", 0.05)
	_intro_cameo_monster = cameo

	# Choreograph Runner darting into the red-lit half-open B3-LAB doorway, screeching, then vanishing!
	_intro_cameo_tween = create_tween()
	_intro_cameo_tween.tween_property(cameo, "position", Vector3(0.05, 0.0, -11.35), 1.05).set_ease(Tween.EASE_OUT)
	_intro_cameo_tween.parallel().tween_property(cameo, "rotation_degrees:y", 4.0, 0.95)
	_intro_cameo_tween.tween_callback(func():
		if is_instance_valid(cameo):
			cameo.play_clip("lunge_telegraph", 0.08, 1.0, true)
		if sfx != null:
			sfx.play("monster_roar", -4.0, 1.55)
		if armory != null:
			armory.play_vent_spark_burst()
			armory.set_direction_warnings(true, true)
	)
	_intro_cameo_tween.tween_interval(1.35)
	_intro_cameo_tween.tween_callback(func():
		if is_instance_valid(cameo):
			cameo.play_clip("sprint", 0.08)
	)
	_intro_cameo_tween.tween_property(cameo, "rotation_degrees:y", 72.0, 0.25)
	_intro_cameo_tween.parallel().tween_property(cameo, "position", Vector3(2.25, 0.0, -13.1), 1.10).set_ease(Tween.EASE_IN)
	_intro_cameo_tween.tween_callback(func():
		if is_instance_valid(cameo):
			cameo.queue_free()
		if _intro_cameo_monster == cameo:
			_intro_cameo_monster = null
	)


func _enter_phase(new_phase: TutorialPhase) -> void:
	if phase == TutorialPhase.INTRO_CUTSCENE and new_phase != TutorialPhase.INTRO_CUTSCENE:
		_cleanup_intro_cutscene()
	_is_transitioning_phase = false
	phase = new_phase
	_phase_timer = 0.0
	_shots_fired_in_step = 0
	if _goto_stage1_btn != null:
		_goto_stage1_btn.visible = (phase == TutorialPhase.VICTORY or phase == TutorialPhase.FREE_SANDBOX)
	for w in weapons:
		w.set_tutorial_highlight(false)

	match phase:
		TutorialPhase.INTRO_CUTSCENE:
			_cleanup_intro_cutscene()
			_intro_line_idx = 0
			armory.set_lighting_state("combat")
			armory.set_emergency_alarm(false)
			armory.set_front_door_open(false)
			armory.set_direction_warnings(false, false)
			_set_all_targets_raised(false)
			_skip_step_btn.visible = true
			_skip_all_btn.visible = true
			_restart_btn.visible = false
			_set_prompt(
				"บทฝึกสอน (Tutorial) — ห้องเก็บอาวุธชั้น B3",
				"ยินดีต้อนรับสู่การฝึกสอนระบบควบคุม & การใช้อาวุธ SLEK",
				"ฝึกหันมอง หยิบอาวุธ ยิงเป้า รีโหลด ดูนาฬิกาข้อมือ และทดสอบป้องกัน 3 คลื่น — เมื่อผ่านครบจะเข้าสู่เนื้อเรื่อง ด่านที่ 1 อัตโนมัติ!",
				"[เริ่มฝึกทันที: Enter / N]   [ข้ามไปฝึกยิง 3 คลื่น: Backspace]"
			)

		TutorialPhase.STEP_1_LOOK_TURN:
			armory.set_emergency_alarm(false)
			armory.set_direction_warnings(false, false)
			_skip_step_btn.visible = true
			_skip_all_btn.visible = true
			_start_turn_rad = player_rig.total_look_turn_rad
			_set_prompt(
				"บทฝึกสอน 1 / 5 — การมองรอบตัว (Stationary VR)",
				"ลองหันมองรอบห้องเก็บอาวุธ B3",
				"คลิกขวาค้างแล้วลากเมาส์เพื่อหันรอบตัว 360° (หรือกด Q / E หรือหันศีรษะในแว่น VR) สังเกตชั้นวางอาวุธด้านซ้ายและประตู B3-LAB ด้านหน้า",
				"[ข้ามขั้น: Enter / N]   [ข้ามไปฝึกยิง 3 คลื่น: Backspace]"
			)

		TutorialPhase.STEP_2_GRAB_WEAPON:
			pistol.set_tutorial_highlight(true)
			_set_prompt(
				"บทฝึกสอน 2 / 5 — การหยิบอาวุธ",
				"หยิบปืนพก M9-ARES จากชั้นด้านซ้าย หรือกดเลข 1 / 2 / 3",
				"กด F (สลับจับ/ปล่อย) หรือ G (กดค้าง) หยิบปืนจากชั้นซ้าย — หรือกดลัด [1] ปืนพก M9-ARES, [2] ลูกซอง SG-12, [3] ไรเฟิล AR-47 ได้ทันที!",
				"[ข้ามขั้น: Enter / N]   [ข้ามทั้งหมด: Backspace]"
			)

		TutorialPhase.STEP_3_AIM_SHOOT:
			_targets_hit = 0
			_set_all_targets_raised(true)
			if _get_held_weapon() == null:
				_quick_equip_weapon(pistol)
			_set_prompt(
				"บทฝึกสอน 3 / 5 — การเล็งและยิงเป้าหมาย (0 / 3)",
				"เล็งจุดเลเซอร์สีแดงให้ตรงเป้าทั้ง 3 ด้านหน้าแล้วยิงให้ล้ม!",
				"จุดเลเซอร์ปลายลำแสงจะเปลี่ยนเป็นสีแดงส้มเมื่อเล็งตรงจุดอ่อนหรือเป้าฝึกยิง — กดคลิกซ้าย (Trigger) เพื่อยิง!",
				"[ข้ามขั้น: Enter / N]   [ข้ามทั้งหมด: Backspace]"
			)

		TutorialPhase.STEP_4_RELOAD:
			_set_all_targets_raised(false)
			var w := _get_held_weapon()
			if w == null:
				w = pistol
				_quick_equip_weapon(pistol)
			if w.ammo_in_mag >= w.max_mag_ammo:
				w.ammo_in_mag = maxi(0, w.max_mag_ammo - 4)
				w._refresh_ammo_ui()
			_set_prompt(
				"บทฝึกสอน 4 / 5 — การบรรจุกระสุน (Reload)",
				"บรรจุกระสุนกลับเข้าตัวปืนให้เต็มแม็ก",
				"วิธีที่ 1 (VR สองมือ): ใช้มือซ้ายหยิบแม็กกาซีนสีฟ้าจากชั้นซ้ายมาเสียบเข้าช่องแม็กปืน\nวิธีที่ 2 (ด่วน): กดปุ่ม R (คอม) หรือปุ่ม A (คอนโทรลเลอร์ขวา) เพื่อรีโหลดทันที!",
				"[ข้ามขั้น: Enter / N]   [ข้ามทั้งหมด: Backspace]"
			)

		TutorialPhase.STEP_5_WATCH_ARSENAL:
			_watch_checked_sec = 0.0
			_set_prompt(
				"บทฝึกสอน 5 / 5 — นาฬิกาโฮโลแกรม ดร.เอลลี่ [V]",
				"กด V เพื่อยกข้อมือซ้ายดูหน้าจอโฮโลแกรมสถานะแบบคมชัด!",
				"กดปุ่ม V (หรือยกข้อมือซ้ายใน VR) หน้าจอโฮโลแกรมจะเด้งขึ้นมาหันตรงเข้าหากล้องแสดง HP, กระสุน, อาวุธ และคลื่นศัตรูอย่างชัดเจน!",
				"[เริ่มคลื่นที่ 1: กด V หรือ Enter]"
			)

		TutorialPhase.COMBAT_WAVES:
			_set_all_targets_raised(false)
			if _get_held_weapon() == null:
				_quick_equip_weapon(pistol)
			_skip_step_btn.visible = false
			_skip_all_btn.visible = false
			_restart_btn.visible = true
			_current_wave = 0
			_wave_enemies_left = 0
			_wave_intermission = 0.0
			_wave_spawn_grace = 0.0
			_total_kills = 0
			armory.set_emergency_alarm(true)
			armory.set_front_door_open(true)
			_start_next_wave()

		TutorialPhase.FREE_SANDBOX:
			_skip_step_btn.visible = false
			_skip_all_btn.visible = false
			_restart_btn.visible = true
			if _get_held_weapon() == null:
				_quick_equip_weapon(pistol)
			armory.set_front_door_open(true)
			_set_prompt(
				"โหมดสนามซ้อมอิสระ (Sandbox Arena)",
				"พร้อมฝึกยิงและทดสอบการต่อสู้ตามใจชอบ!",
				"ใช้แผง [M] เพื่อเลือกมอนสเตอร์ (Runner / Bomber / บอส Brute) หรือกดปุ่มไปคัทซีนด่าน 1 เพื่อเข้าสู่เนื้อเรื่องหลักได้ทันที",
				"แผงสนามซ้อม [M] | ย่อตัว [Space/Ctrl] | ดูนาฬิกา [V]"
			)

		TutorialPhase.VICTORY:
			armory.set_emergency_alarm(false)
			armory.set_direction_warnings(false, false)
			armory.set_front_door_open(false)
			_skip_step_btn.visible = false
			_skip_all_btn.visible = false
			_restart_btn.visible = true
			_victory_auto_timer = 3.8
			_victory_auto_cancelled = false
			if sfx != null:
				sfx.play("heal", -5.0, 1.1)
			_set_prompt(
				"ผ่านบทฝึกสอนครบทั้ง 3 คลื่นแล้ว! (กำจัด %d ตัว)" % _total_kills,
				"พร้อมเข้าสู่เนื้อเรื่องจริง — กำลังตัดเข้าคัทซีนเปิดเรื่อง ด่านที่ 1...",
				"ยอดเยี่ยมมาก! ระบบกำลังพาคุณเข้าสู่คัทซีนเหตุการณ์สถานีแอรีสชั้น B3 ก่อนเริ่มด่านที่ 1 ใน 3 วินาที (กด Enter เพื่อเข้าทันที)",
				"[เข้าสู่คัทซีนด่าน 1 ทันที: Enter]   [ซ้อมต่อในสนามซ้อม: M]"
			)

		TutorialPhase.DEATH_CUTSCENE:
			_death_stage = 0
			armory.set_emergency_alarm(true)
			_skip_step_btn.visible = false
			_skip_all_btn.visible = false
			_restart_btn.visible = false
			if sandbox_panel_open:
				toggle_sandbox_drawer()
			if _death_overlay != null:
				_death_overlay.visible = true
				_death_card.visible = false
				# Eye-friendly dark obsidian-burgundy fade (low red saturation, zero harsh glare!)
				_death_bg.color = Color(0.06, 0.015, 0.02, 0.12)
				_death_sub_lbl.visible = true
				_death_sub_lbl.text = "ดร.เอลลี่: \"ไม่... มันเข้ามาใกล้เกินไป... ระบบช่วยชีวิตกำลังดับ...\""
				var bg_tw := create_tween()
				bg_tw.tween_property(_death_bg, "color", Color(0.04, 0.012, 0.016, 0.76), 1.65).set_ease(Tween.EASE_IN_OUT)
			player_rig.start_death_cutscene()
			_set_prompt(
				"สัญญาณชีพวิกฤต — CRITICAL",
				"ดร.เอลลี่ถูกโจมตีบาดเจ็บสาหัส!",
				"\"ไม่... ระบบช่วยชีวิตกำลังดับลง...\"",
				"กำลังเข้าสู่หน้าต่างเริ่มใหม่..."
			)

		TutorialPhase.GAME_OVER:
			Engine.time_scale = 1.0
			armory.set_emergency_alarm(true)
			_skip_step_btn.visible = false
			_skip_all_btn.visible = false
			_restart_btn.visible = true
			if _death_overlay != null:
				_death_overlay.visible = true
				_death_bg.color = Color(0.035, 0.012, 0.016, 0.78)
				_death_sub_lbl.visible = false
				_death_card.visible = true
				var w_lbl := "คลื่น %d / 3" % maxi(1, _current_wave) if _current_wave > 0 else "สนามฝึกซ้อม"
				_death_stats_lbl.text = "ความคืบหน้า: %s  |  กำจัดมอนสเตอร์: %d ตัว" % [w_lbl, _total_kills]
			_set_prompt(
				"ภารกิจล้มเหลว — สัญญาณชีพขาดหาย",
				"ดร.เอลลี่พลาดท่าให้ฝูงสิ่งมีชีวิตทดลอง!",
				"กด [Enter] เพื่อเริ่มสู้คลื่นที่ 1 ใหม่ทันที หรือกดปุ่มเริ่มด่านฝึกสอนตั้งแต่ต้น",
				"[เริ่มสู้คลื่นที่ 1 ใหม่: Enter]"
			)


func skip_current_step() -> void:
	if phase == TutorialPhase.DEATH_CUTSCENE:
		return
	if sfx != null:
		sfx.play("button_click", -8.0, 1.15)
	match phase:
		TutorialPhase.INTRO_CUTSCENE:
			_enter_phase(TutorialPhase.STEP_1_LOOK_TURN)
		TutorialPhase.STEP_1_LOOK_TURN:
			_enter_phase(TutorialPhase.STEP_2_GRAB_WEAPON)
		TutorialPhase.STEP_2_GRAB_WEAPON:
			_quick_equip_weapon(pistol)
			_enter_phase(TutorialPhase.STEP_3_AIM_SHOOT)
		TutorialPhase.STEP_3_AIM_SHOOT:
			_enter_phase(TutorialPhase.STEP_4_RELOAD)
		TutorialPhase.STEP_4_RELOAD:
			_enter_phase(TutorialPhase.STEP_5_WATCH_ARSENAL)
		TutorialPhase.STEP_5_WATCH_ARSENAL:
			_fade_transition_to(TutorialPhase.COMBAT_WAVES)
		TutorialPhase.GAME_OVER:
			retry_from_combat_waves()
		TutorialPhase.VICTORY:
			transition_to_stage1_cutscene()


func skip_entire_tutorial() -> void:
	if phase == TutorialPhase.COMBAT_WAVES or phase == TutorialPhase.DEATH_CUTSCENE or _is_transitioning_phase:
		return
	if sfx != null:
		sfx.play("button_click", -7.0, 1.35)
	if _get_held_weapon() == null:
		_quick_equip_weapon(pistol)
	_fade_transition_to(TutorialPhase.COMBAT_WAVES)


func transition_to_stage1_cutscene() -> void:
	if _is_transitioning_phase:
		return
	_is_transitioning_phase = true
	_victory_auto_cancelled = true
	if sfx != null:
		sfx.play("button_ok", -6.0, 1.05)
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 1.0, 0.45)
	tw.tween_callback(func():
		Engine.time_scale = 1.0
		get_tree().change_scene_to_file(STAGE1_SCENE_PATH)
	)


func _fade_transition_to(target_phase: TutorialPhase) -> void:
	if _is_transitioning_phase:
		return
	_is_transitioning_phase = true
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", 0.92, 0.24)
	tw.tween_callback(func(): _enter_phase(target_phase))
	tw.tween_property(_fade_rect, "color:a", 0.0, 0.28)


func retry_from_combat_waves() -> void:
	Engine.time_scale = 1.0
	if _death_overlay != null:
		_death_overlay.visible = false
	_clear_monsters()
	for b in barrels_root.get_children():
		b.queue_free()
	player_rig.rotation = Vector3.ZERO
	player_rig.reset_from_death()
	for w in weapons:
		w.reset_state()
	spare_mag.reset_state()
	if medkit != null and medkit.has_method("reset_state"):
		medkit.reset_state()
	_quick_equip_weapon(pistol)
	_fade_transition_to(TutorialPhase.COMBAT_WAVES)


func restart_stage() -> void:
	Engine.time_scale = 1.0
	if _death_overlay != null:
		_death_overlay.visible = false
	_clear_monsters()
	for b in barrels_root.get_children():
		b.queue_free()
	player_rig.rotation = Vector3.ZERO
	player_rig.reset_from_death()
	for w in weapons:
		w.reset_state()
	spare_mag.reset_state()
	if medkit != null and medkit.has_method("reset_state"):
		medkit.reset_state()
	_fade_transition_to(TutorialPhase.INTRO_CUTSCENE)


func _set_prompt(badge: String, title_th: String, body_th: String, skip_hint: String) -> void:
	if _step_badge_lbl != null:
		_step_badge_lbl.text = badge
	if _title_lbl != null:
		_title_lbl.text = title_th
	if _body_lbl != null:
		_body_lbl.text = body_th
	if armory != null:
		armory.update_holo_board(title_th, body_th, skip_hint)


func _set_all_targets_raised(raised: bool) -> void:
	for t in targets:
		t.auto_respawn = false
		t.moving_enabled = false
		t.set_raised(raised)


func _clear_monsters() -> void:
	_wave_enemies_left = 0
	for c in monsters_root.get_children():
		c.queue_free()


func _start_next_wave() -> void:
	_current_wave += 1
	if _current_wave > 3:
		_enter_phase(TutorialPhase.VICTORY)
		return

	_clear_monsters()
	_wave_enemies_left = 0
	_wave_intermission = 0.0
	_wave_spawn_grace = 0.45
	match _current_wave:
		1:
			armory.set_direction_warnings(true, false)
			_spawn_combat_monster(RUNNER_SCENE, Vector3(-0.9, 0.0, -12.6))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 0.9, 0.0, -14.4))
			_set_prompt(
				"ฝึกต่อสู้ภาคสนาม — คลื่นที่ 1 / 3",
				"ศัตรูบุกมาจาก: ประตูห้องทดลอง B3-LAB (ด้านหน้า)!",
				"กำจัดตัววิ่ง Runner S-01 (2 ตัว) ที่วิ่งตรงเข้ามา — สลับปืน [1/2/3] และรีโหลด [R] เพื่อผ่านไปยังคลื่นที่ 2 อัตโนมัติ!",
				"คลื่นที่ 1 / 3 | กำจัดทั้งหมดเพื่อเริ่มคลื่นที่ 2"
			)
		2:
			armory.set_direction_warnings(true, true)
			armory.play_vent_spark_burst()
			_spawn_combat_monster(RUNNER_SCENE, Vector3(-0.85, 0.0, -12.8))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 0.85, 0.0, -14.6))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 4.15, 0.0, -7.2))
			if sfx != null:
				sfx.play("monster_roar", -5.0, 1.55)
			_set_prompt(
				"ฝึกต่อสู้ภาคสนาม — คลื่นที่ 2 / 3",
				"ระวัง! ศัตรูบุกจากประตูหน้า และ ช่องระบายอากาศด้านขวา!",
				"หันขวาระวังตัววิ่งจากช่องระบายอากาศ (คลิกขวาหัน 360° หรือกด E) — กำจัดให้ครบ 3 ตัว เพื่อเข้าสู่คลื่นสุดท้าย!",
				"คลื่นที่ 2 / 3 | ระวังช่องระบายอากาศด้านขวา!"
			)
		3:
			armory.set_direction_warnings(true, true)
			armory.play_door_spark_burst()
			_spawn_combat_monster(BOMBER_SCENE, Vector3( 0.0, 0.0, -12.6))
			_spawn_combat_monster(RUNNER_SCENE, Vector3(-1.15, 0.0, -14.1))
			_spawn_combat_monster(RUNNER_SCENE, Vector3( 4.15, 0.0, -7.2))
			if sfx != null:
				sfx.play("acid_hiss", -5.0, 0.95)
			_set_prompt(
				"ฝึกต่อสู้ภาคสนาม — คลื่นสุดท้าย 3 / 3",
				"ตัวระเบิด Bomber S-02 โผล่มาพร้อมฝูง Runner!",
				"ยิงถุงกรดสีเขียวกลางท้อง Bomber ให้ระเบิดสตั๊นฝูง หรือยิงหัวทันที! กำจัดครบทั้ง 3 ตัวเพื่อเข้าสู่คัทซีนด่านที่ 1!",
				"คลื่นสุดท้าย 3 / 3 | จบคลื่นนี้จะเข้าสู่คัทซีนเปิดเรื่องด่านที่ 1"
			)


func _spawn_combat_monster(scene: PackedScene, pos: Vector3) -> SlekMonsterActor:
	var m := scene.instantiate() as SlekMonsterActor
	m.position = pos
	m.sfx = sfx
	m.ai_active = true
	if m is RunnerS01AI:
		var r := m as RunnerS01AI
		r.sprint_speed = 2.25
		r.lunge_trigger_dist = 3.15
		r.lunge_stop_dist = 2.15
		r.min_player_standoff = 2.15
	elif m is BomberS02AI:
		var b := m as BomberS02AI
		b.walk_speed = 0.65
		b.grab_trigger_dist = 2.15
		b.grab_hold_dist = 2.05
		b.min_player_standoff = 2.05
	elif m is BruteS03AI:
		var br := m as BruteS03AI
		br.walk_speed = 0.85
		br.enrage_speed = 1.95
		br.slam_range = 2.45
		br.min_player_standoff = 2.35
	m.set_target_player(player_rig)
	m.defeated.connect(_on_combat_monster_defeated.bind(m))
	m.player_attacked.connect(func(dmg: float, eff: String, dur: float):
		player_rig.apply_player_damage(dmg, eff, dur)
	)
	monsters_root.add_child(m)
	_wave_enemies_left += 1
	return m


func _count_alive_monsters() -> int:
	var alive := 0
	for c in monsters_root.get_children():
		if c is SlekMonsterActor and not (c as SlekMonsterActor).is_defeated:
			alive += 1
	return alive


func _trigger_wave_cleared_intermission() -> void:
	if _wave_intermission > 0.0:
		return
	_wave_intermission = 2.1
	if _current_wave < 3:
		_set_prompt(
			"เคลียร์คลื่นที่ %d / 3 สำเร็จ!" % _current_wave,
			"รีโหลดกระสุนและเตรียมรับมือคลื่นที่ %d..." % (_current_wave + 1),
			"คลื่นถัดไปจะบุกเข้ามาในอีก 2 วินาที — กด R หรือหยิบแม็กซ้ายเติมกระสุนได้เลย!",
			"กำลังเปิดคลื่นที่ %d / 3..." % (_current_wave + 1)
		)
	else:
		_set_prompt(
			"เคลียร์คลื่นสุดท้าย 3 / 3 สำเร็จ!",
			"ยอดเยี่ยมมาก! กำจัดสิ่งมีชีวิตทดลองครบทุกคลื่นแล้ว!",
			"กำลังเตรียมตัดเข้าสู่คัทซีนเปิดเรื่อง ด่านที่ 1 : สถานีแอรีส ชั้น B3...",
			"เตรียมเข้าสู่เนื้อเรื่องด่านที่ 1..."
		)


func _on_combat_monster_defeated(_spec_id: String, monster_node: SlekMonsterActor = null) -> void:
	_total_kills += 1
	_wave_enemies_left = maxi(0, _wave_enemies_left - 1)
	# Auto-clean fallen corpses after 12s in Free Sandbox so long practice sessions stay 100% clean & lag-free!
	if phase == TutorialPhase.FREE_SANDBOX and monster_node != null and is_instance_valid(monster_node):
		var cleanup_tw := create_tween()
		cleanup_tw.tween_interval(12.0)
		cleanup_tw.tween_callback(func():
			if is_instance_valid(monster_node):
				var sink_tw := create_tween()
				sink_tw.tween_property(monster_node, "position:y", -0.65, 1.2)
				sink_tw.tween_callback(monster_node.queue_free)
		)
	if phase == TutorialPhase.COMBAT_WAVES and _count_alive_monsters() <= 0:
		_trigger_wave_cleared_intermission()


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
	if phase == TutorialPhase.STEP_4_RELOAD and target_w.ammo_in_mag >= target_w.max_mag_ammo:
		target_w.ammo_in_mag = maxi(0, target_w.max_mag_ammo - 2)
		target_w._refresh_ammo_ui()
	if sfx != null:
		sfx.play("grab", -9.0)


func _on_player_snap_turned(_angle_deg: float) -> void:
	if phase == TutorialPhase.STEP_1_LOOK_TURN:
		_enter_phase(TutorialPhase.STEP_2_GRAB_WEAPON)


func _on_any_weapon_grabbed(_w: SlekWeapon3D) -> void:
	if phase == TutorialPhase.STEP_2_GRAB_WEAPON:
		_enter_phase(TutorialPhase.STEP_3_AIM_SHOOT)


func _on_any_weapon_fired(_ammo_left: int) -> void:
	_shots_fired_in_step += 1


func _on_training_target_down(_tid: int) -> void:
	_target_drill_score += 1
	if phase != TutorialPhase.STEP_3_AIM_SHOOT:
		return
	_targets_hit += 1
	_set_prompt(
		"บทฝึกสอน 3 / 5 — การเล็งและยิงเป้าหมาย (%d / 3)" % _targets_hit,
		"ยิงโดนแล้ว %d / 3 เป้า!" % _targets_hit,
		"ยอดเยี่ยม! ยิงเป้าฝึกยิงที่เหลือให้ครบ 3 เป้า เพื่อไปยังบทสอนการบรรจุกระสุน",
		"[ข้ามขั้น: Enter / N]   [ข้ามไปฝึกยิง 3 คลื่น: Backspace]"
	)
	if _targets_hit >= 3:
		_enter_phase(TutorialPhase.STEP_4_RELOAD)


func _on_any_weapon_reloaded(_ammo_left: int) -> void:
	if phase == TutorialPhase.STEP_4_RELOAD:
		_enter_phase(TutorialPhase.STEP_5_WATCH_ARSENAL)


func _on_player_died() -> void:
	if phase != TutorialPhase.DEATH_CUTSCENE and phase != TutorialPhase.GAME_OVER:
		_enter_phase(TutorialPhase.DEATH_CUTSCENE)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		match kc:
			KEY_ENTER, KEY_KP_ENTER, KEY_N:
				skip_current_step()
				get_viewport().set_input_as_handled()
			KEY_BACKSPACE:
				skip_entire_tutorial()
				get_viewport().set_input_as_handled()
			KEY_M:
				toggle_sandbox_drawer()
			KEY_C:
				toggle_camera_view()
			KEY_1:
				_quick_equip_weapon(pistol)
			KEY_2:
				_quick_equip_weapon(shotgun)
			KEY_3:
				_quick_equip_weapon(rifle)
			KEY_R:
				var w := _get_held_weapon()
				if w != null:
					w.quick_reload()


func _physics_process(delta: float) -> void:
	# Smoothly track crouch height on 3rd-person camera inside _physics_process (zero interpolation warnings!)
	if third_person_cam != null and player_rig != null:
		third_person_cam.position.y = lerpf(third_person_cam.position.y, 1.72 - player_rig._current_crouch_drop * 0.52, minf(1.0, delta * 10.0))


func _process(delta: float) -> void:
	_phase_timer += delta

	if player_rig != null and player_rig.is_openxr_active:
		var b_down := player_rig.right_controller.is_button_pressed("by_button")
		if b_down and not _xr_b_was_down:
			skip_current_step()
		_xr_b_was_down = b_down

		var y_down := player_rig.left_controller.is_button_pressed("by_button")
		if y_down and not _xr_y_was_down:
			skip_entire_tutorial()
		_xr_y_was_down = y_down

		var a_down := player_rig.right_controller.is_button_pressed("ax_button")
		if a_down and not _xr_a_was_down:
			var hw := _get_held_weapon()
			if hw != null:
				hw.quick_reload()
		_xr_a_was_down = a_down

	var active_w := _get_held_weapon()
	var ammo_s := ("%d/%d" % [active_w.ammo_in_mag, active_w.reserve_ammo]) if active_w != null else "-"
	var gun_txt := active_w.weapon_label_th.split(" ")[0] if active_w != null else "มือเปล่า"
	var alive_n := _count_alive_monsters()
	var stance_s := "ย่อตัว" if player_rig.is_crouching else "ยืน"
	var w_txt := "คลื่น %d/3" % _current_wave if phase == TutorialPhase.COMBAT_WAVES else ("สนามซ้อม (%d)" % alive_n if phase == TutorialPhase.FREE_SANDBOX else "บทฝึกสอน B3")

	if player_rig != null and player_rig.left_hand != null and player_rig.left_hand.diegetic_watch != null:
		player_rig.left_hand.diegetic_watch.set_watch_status(
			player_rig.player_hp, player_rig.max_player_hp, _total_kills, w_txt, gun_txt, ammo_s, stance_s, player_rig.god_mode
		)

	if _watch_btn != null:
		_watch_btn.text = "ปิดนาฬิกา [V]" if player_rig.watch_check_active else "ดูนาฬิกา [V]"

	if _progress_lbl != null:
		var god_s := " [อมตะ]" if player_rig.god_mode else ""
		var wave_s := "คลื่น %d/3 (เหลือ %d)" % [_current_wave, alive_n] if phase == TutorialPhase.COMBAT_WAVES else ("สนามซ้อม (มอน %d | สังหาร %d)" % [alive_n, _total_kills] if phase == TutorialPhase.FREE_SANDBOX else "โหมดฝึกสอน")
		_progress_lbl.text = "HP: %d%s  |  ท่า: %s  |  กระสุน: %s  |  %s" % [player_rig.player_hp, god_s, stance_s, ammo_s, wave_s]

	if _sb_status_lbl != null and sandbox_panel_open:
		_sb_status_lbl.text = "มอนในสนาม: %d ตัว | สังหารรวม: %d | เป้า: %d" % [alive_n, _total_kills, _target_drill_score]

	match phase:
		TutorialPhase.INTRO_CUTSCENE:
			# Clean quick Tutorial welcome — auto-advances straight to Step 1 in 4.0s (no heavy story cutscene!)
			if _phase_timer >= 4.0:
				_enter_phase(TutorialPhase.STEP_1_LOOK_TURN)

		TutorialPhase.STEP_1_LOOK_TURN:
			var yaw_diff := absf(player_rig.total_look_turn_rad - _start_turn_rad)
			if player_rig.is_openxr_active:
				yaw_diff = absf(player_rig.xr_camera.rotation.y)
			if yaw_diff > 0.34:
				_enter_phase(TutorialPhase.STEP_2_GRAB_WEAPON)

		TutorialPhase.STEP_5_WATCH_ARSENAL:
			var watch_ok := player_rig.watch_check_active
			if player_rig.left_hand != null and player_rig.left_hand.diegetic_watch != null:
				if player_rig.left_hand.diegetic_watch.is_focused():
					watch_ok = true
			if watch_ok and not _is_transitioning_phase:
				_watch_checked_sec += delta
				if _watch_checked_sec >= 1.1:
					player_rig.watch_check_active = false
					_fade_transition_to(TutorialPhase.COMBAT_WAVES)

		TutorialPhase.COMBAT_WAVES:
			if _wave_spawn_grace > 0.0:
				_wave_spawn_grace -= delta
			if _wave_intermission > 0.0:
				_wave_intermission -= delta
				if _wave_intermission <= 0.0:
					_start_next_wave()
			elif _wave_spawn_grace <= 0.0 and _count_alive_monsters() <= 0:
				# Self-healing wave-clear guarantee: Wave 1 -> 2 -> 3 -> Stage 1 Cutscene can NEVER stall!
				_trigger_wave_cleared_intermission()

		TutorialPhase.VICTORY:
			if not _victory_auto_cancelled and not _is_transitioning_phase:
				_victory_auto_timer -= delta
				if _victory_auto_timer <= 0.0:
					transition_to_stage1_cutscene()

		TutorialPhase.DEATH_CUTSCENE:
			if _death_stage == 0 and _phase_timer >= 1.35:
				_death_stage = 1
				if _death_sub_lbl != null:
					_death_sub_lbl.text = "ระบบสถานีแอรีส: \"[CRITICAL ALERT] สัญญาณชีพ ดร.เอลลี่ ขาดหาย — FLATLINE\""
					_death_sub_lbl.modulate = Color(1.0, 0.32, 0.24)
				if sfx != null:
					sfx.play("empty_click", -5.0, 0.55)
			elif _phase_timer >= 2.25:
				_enter_phase(TutorialPhase.GAME_OVER)


func _check_cli_audit() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--audit-tutorial="):
			_run_tutorial_audit(a.substr("--audit-tutorial=".length()))
			return


func _audit_2d_hud_bounds(tag: String) -> int:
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


func _run_tutorial_audit(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var text_issues := 0
	await get_tree().create_timer(0.60).timeout
	await RenderingServer.frame_post_draw
	text_issues += armory.audit_holo_board_and_signs("tut_welcome")
	text_issues += _audit_2d_hud_bounds("tut_welcome")
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("01_tutorial_welcome.png"))

	# Step through EVERY Tutorial step, auditing Holo-Board & 2D HUD text bounds on EVERY ONE!
	skip_current_step() # Step 1
	await get_tree().create_timer(0.15).timeout
	text_issues += armory.audit_holo_board_and_signs("tut_step1")
	text_issues += _audit_2d_hud_bounds("tut_step1")

	skip_current_step() # Step 2
	await get_tree().create_timer(0.15).timeout
	text_issues += armory.audit_holo_board_and_signs("tut_step2")
	text_issues += _audit_2d_hud_bounds("tut_step2")

	_quick_equip_weapon(pistol) # Triggers Step 3 via weapon_grabbed!
	await get_tree().create_timer(0.15).timeout
	var reached_step3 := (phase == TutorialPhase.STEP_3_AIM_SHOOT)
	text_issues += armory.audit_holo_board_and_signs("tut_step3")
	text_issues += _audit_2d_hud_bounds("tut_step3")

	for t in targets:
		t.take_hit(100.0, "body", t.global_position + Vector3(0.0, 1.2, 0.0), Vector3.BACK)
	await get_tree().create_timer(0.20).timeout
	var reached_step4 := (phase == TutorialPhase.STEP_4_RELOAD)
	await RenderingServer.frame_post_draw
	text_issues += armory.audit_holo_board_and_signs("tut_step4_reload")
	text_issues += _audit_2d_hud_bounds("tut_step4_reload")
	# Capture exact Step 4 Reload Holo-Board & HUD screen for visual inspection!
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("02_step4_reload_holoboard.png"))

	pistol.quick_reload()
	await get_tree().create_timer(1.55).timeout
	var reached_step5 := (phase == TutorialPhase.STEP_5_WATCH_ARSENAL)
	player_rig.toggle_watch_check()
	await get_tree().create_timer(0.55).timeout
	await RenderingServer.frame_post_draw
	text_issues += armory.audit_holo_board_and_signs("tut_step5_watch")
	text_issues += _audit_2d_hud_bounds("tut_step5_watch")
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("03_step5_watch_open.png"))

	await get_tree().create_timer(1.25).timeout
	var wave1_ok := (phase == TutorialPhase.COMBAT_WAVES and _current_wave == 1 and _count_alive_monsters() == 2)
	await RenderingServer.frame_post_draw
	text_issues += armory.audit_holo_board_and_signs("tut_wave1")
	text_issues += _audit_2d_hud_bounds("tut_wave1")
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("04_tutorial_wave1.png"))

	# Defeat ALL Wave 1 monsters -> verify Wave 2 starts AUTOMATICALLY (NO pressing M!)
	for c in monsters_root.get_children():
		if c is SlekMonsterActor:
			(c as SlekMonsterActor).take_hit(9999.0, "head", c.global_position, Vector3.BACK)
	await get_tree().create_timer(2.65).timeout
	var wave2_ok := (phase == TutorialPhase.COMBAT_WAVES and _current_wave == 2 and _count_alive_monsters() == 3)
	await RenderingServer.frame_post_draw
	text_issues += armory.audit_holo_board_and_signs("tut_wave2")
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("05_tutorial_wave2.png"))

	# Defeat ALL Wave 2 monsters -> verify Wave 3 starts AUTOMATICALLY!
	for c in monsters_root.get_children():
		if c is SlekMonsterActor:
			(c as SlekMonsterActor).take_hit(9999.0, "head", c.global_position, Vector3.BACK)
	await get_tree().create_timer(2.65).timeout
	var wave3_ok := (phase == TutorialPhase.COMBAT_WAVES and _current_wave == 3 and _count_alive_monsters() == 3)
	await RenderingServer.frame_post_draw
	text_issues += armory.audit_holo_board_and_signs("tut_wave3")
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("06_tutorial_wave3.png"))

	# Defeat ALL Wave 3 monsters -> verify VICTORY -> Auto-Transition into Stage 1 Opening Cutscene!
	for c in monsters_root.get_children():
		if c is SlekMonsterActor:
			(c as SlekMonsterActor).take_hit(9999.0, "head", c.global_position, Vector3.BACK)
	await get_tree().create_timer(2.55).timeout
	var victory_ok := (phase == TutorialPhase.VICTORY)
	var linked_stage1 := ResourceLoader.exists(STAGE1_SCENE_PATH)
	await RenderingServer.frame_post_draw
	text_issues += armory.audit_holo_board_and_signs("tut_victory")
	text_issues += _audit_2d_hud_bounds("tut_victory")
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("07_tutorial_victory_to_stage1.png"))

	# Also audit Sandbox Drawer open layout (cancels auto-transition cleanly!)
	if not player_tutorial_mode:
		toggle_sandbox_drawer()
		await get_tree().create_timer(0.15).timeout
		await RenderingServer.frame_post_draw
		text_issues += _audit_2d_hud_bounds("tut_sandbox_drawer")
		get_viewport().get_texture().get_image().save_png(out_dir.path_join("08_sandbox_drawer.png"))

	print("[TEXT_BOUNDS_AUDIT] text_issues=%d" % text_issues)
	print("[TUTORIAL_FULL_FLOW_AUDIT_OK] step3=%s step4=%s step5=%s wave1=%s wave2=%s wave3=%s victory=%s linked_stage1=%s text_issues=%d" % [
		str(reached_step3), str(reached_step4), str(reached_step5), str(wave1_ok), str(wave2_ok), str(wave3_ok), str(victory_ok), str(linked_stage1), text_issues
	])
	get_tree().quit(0)
