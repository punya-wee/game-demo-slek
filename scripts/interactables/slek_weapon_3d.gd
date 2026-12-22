extends "res://scripts/interactables/physics_prop_base.gd"
class_name SlekWeapon3D

## Unified Jolt Physics VR Weapon for SLEK — Ares Station Security Arsenal:
## Supports all 3 story weapons from the proposal (Section 5.8, Table 4):
##   1. PISTOL        — M9-ARES Tactical Sidearm (12/48, semi-auto, precise)
##   2. SHOTGUN       — SG-12 "BREACHER" Mars Riot Shotgun (6/24, 6-pellet spread burst)
##   3. ASSAULT_RIFLE — AR-47 "HELIOS" Pulse Carbine (30/90, full-auto, Holo-Sight)
## Features Diegetic Ammo Display on weapon rear (Sharples et al. 2025), laser aim assist,
## recoil kickback, two-handed magazine reload, hip-holster/rack dock, and weakpoint hit detection.

enum WeaponType {
	PISTOL,
	SHOTGUN,
	ASSAULT_RIFLE,
}

signal weapon_grabbed(weapon: SlekWeapon3D)
signal fired(ammo_left: int)
signal reloaded(ammo_left: int)
signal target_hit(target_name: String, is_weakpoint: bool)
signal shot_impacted(hit_pos: Vector3, applied_dmg: float, is_weakpoint: bool, hit_zone: String, killed: bool)
signal holstered_changed(is_holstered: bool)

const PISTOL_GLB := preload("res://assets/models/weapon_m9_pistol.glb")
const SHOTGUN_GLB := preload("res://assets/models/weapon_sg12_shotgun.glb")
const RIFLE_GLB := preload("res://assets/models/weapon_ar47_rifle.glb")

@export var weapon_type: WeaponType = WeaponType.PISTOL
@export var laser_sight_enabled: bool = true

var sfx: Node
var holster_node: Node3D
var target_range: Node3D
var ammo_pouch_node: Node3D

var weapon_label_th: String = "ปืนพก M9-ARES"
var ammo_in_mag: int = 12
var max_mag_ammo: int = 12
var reserve_ammo: int = 48
var damage_per_pellet: float = 26.0
var pellets_per_shot: int = 1
var spread_deg: float = 0.4
var fire_interval: float = 0.16
var is_full_auto: bool = false
var recoil_strength: float = 15.0
var mag_inserted: bool = true
var is_holstered: bool = false

var _visual_pivot: Node3D
var _model_inst: Node3D
var _magwell_marker: Marker3D
var _muzzle_marker: Marker3D
var _ammo_label: Label3D
var _muzzle_flash: MeshInstance3D
var _muzzle_light: OmniLight3D
var _tracer_inst: MeshInstance3D
var _tracer_mesh: ImmediateMesh
var _laser_beam: MeshInstance3D
var _laser_mat: StandardMaterial3D
var _laser_dot: MeshInstance3D
var _laser_dot_mat: StandardMaterial3D
var _highlight_ring: MeshInstance3D

var _trigger_held: bool = false
var _fire_cd: float = 0.0
var _reload_timer: float = 0.0
var _reload_duration: float = 0.65
var _recoil_z: float = 0.0
var _recoil_pitch: float = 0.0
var _flash_timer: float = 0.0
var _tracer_timer: float = 0.0
var _dock_on_rack: bool = true


func _ready() -> void:
	_apply_weapon_spec()
	preferred_pose = HandScript.HandPose.TRIGGER
	super._ready()
	_build_weapon_rig()
	_refresh_ammo_ui()
	# Start docked neatly on rack/workbench until grabbed so weapons never scatter at spawn
	if _dock_on_rack:
		freeze = true
		_is_docked = true


func _apply_weapon_spec() -> void:
	match weapon_type:
		WeaponType.PISTOL:
			mass = 0.85
			weapon_label_th = "ปืนพก M9-ARES"
			display_name_th = "ปืนพก M9-ARES (12 นัด | แม่นยำ)"
			movement_hint_th = "หยิบ (F/Grip) -> เล็งยิง (คลิกซ้าย/Trigger) -> รีโหลด (แม็กซ้าย หรือ R)"
			max_mag_ammo = 12
			ammo_in_mag = 12
			reserve_ammo = 48
			damage_per_pellet = 26.0
			pellets_per_shot = 1
			spread_deg = 0.35
			fire_interval = 0.16
			is_full_auto = false
			recoil_strength = 15.0
			_reload_duration = 0.55
		WeaponType.SHOTGUN:
			mass = 2.10
			weapon_label_th = "ลูกซอง SG-12 BREACHER"
			display_name_th = "ปืนลูกซอง SG-12 BREACHER (6 นัด | ยิงกระจาย)"
			movement_hint_th = "หยิบ (F/Grip) -> ยิงปรายแรงระยะใกล้ (คลิกซ้าย/Trigger)"
			max_mag_ammo = 6
			ammo_in_mag = 6
			reserve_ammo = 24
			damage_per_pellet = 16.0
			pellets_per_shot = 6
			spread_deg = 4.6
			fire_interval = 0.58
			is_full_auto = false
			recoil_strength = 26.0
			_reload_duration = 0.85
		WeaponType.ASSAULT_RIFLE:
			mass = 2.45
			weapon_label_th = "ไรเฟิล AR-47 HELIOS"
			display_name_th = "ปืนไรเฟิล AR-47 HELIOS (30 นัด | ยิงรัวอัตโนมัติ)"
			movement_hint_th = "หยิบ (F/Grip) -> กดไกค้างยิงรัว (คลิกซ้ายค้าง/Trigger)"
			max_mag_ammo = 30
			ammo_in_mag = 30
			reserve_ammo = 90
			damage_per_pellet = 19.0
			pellets_per_shot = 1
			spread_deg = 1.1
			fire_interval = 0.115
			is_full_auto = true
			recoil_strength = 12.5
			_reload_duration = 0.72


func _compute_grab_target_transform(hand: Node3D) -> Transform3D:
	var hand_xform: Transform3D = hand.visual_root.global_transform
	if weapon_type == WeaponType.PISTOL:
		return Transform3D(hand_xform.basis, hand_xform.origin + hand_xform.basis * Vector3(0.0, 0.012, -0.072))
	# Long guns (Shotgun / Rifle): align grip naturally in palm, level barrel straight forward!
	var rot_fix := Basis.from_euler(Vector3(0.0, 0.0, deg_to_rad(-18.0)))
	var final_b := (hand_xform.basis * rot_fix).orthonormalized()
	var offset := Vector3(0.0, 0.052, -0.105)
	return Transform3D(final_b, hand_xform.origin + final_b * offset)


func _build_weapon_rig() -> void:
	var font := load("res://resources/thai_font.tres") as Font

	# Solid Jolt physics colliders sized per weapon class
	var barrel_col := CollisionShape3D.new()
	var bb := BoxShape3D.new()
	var grip_col := CollisionShape3D.new()
	var gb := BoxShape3D.new()
	gb.size = Vector3(0.042, 0.118, 0.056)
	grip_col.shape = gb
	grip_col.position = Vector3(0.0, -0.048, 0.018)
	grip_col.rotation_degrees = Vector3(15.0, 0.0, 0.0)
	add_child(grip_col)

	var glb_scene: PackedScene = PISTOL_GLB
	var muzzle_pos := Vector3(0.0, 0.044, -0.188)
	var magwell_pos := Vector3(0.0, -0.105, 0.004)
	var screen_pos := Vector3(0.0, 0.044, 0.064)
	var screen_rot := Vector3.ZERO
	var screen_sz := Vector2(0.034, 0.023)

	match weapon_type:
		WeaponType.PISTOL:
			bb.size = Vector3(0.044, 0.072, 0.235)
			barrel_col.position = Vector3(0.0, 0.032, -0.056)
			glb_scene = PISTOL_GLB
		WeaponType.SHOTGUN:
			bb.size = Vector3(0.062, 0.095, 0.680)
			barrel_col.position = Vector3(0.0, 0.044, -0.190)
			glb_scene = SHOTGUN_GLB
			muzzle_pos = Vector3(0.0, 0.062, -0.545)
			magwell_pos = Vector3(0.0, -0.015, -0.110)
			screen_pos = Vector3(0.0, 0.075, 0.063)
			screen_rot = Vector3(-17.0, 0.0, 0.0)
			screen_sz = Vector2(0.042, 0.026)
		WeaponType.ASSAULT_RIFLE:
			bb.size = Vector3(0.056, 0.115, 0.720)
			barrel_col.position = Vector3(0.0, 0.044, -0.195)
			glb_scene = RIFLE_GLB
			muzzle_pos = Vector3(0.0, 0.048, -0.572)
			magwell_pos = Vector3(0.0, -0.125, -0.145)
			screen_pos = Vector3(0.0, 0.071, 0.063)
			screen_rot = Vector3(-16.0, 0.0, 0.0)
			screen_sz = Vector2(0.042, 0.026)

	barrel_col.shape = bb
	add_child(barrel_col)

	_visual_pivot = Node3D.new()
	_visual_pivot.name = "VisualPivot"
	add_child(_visual_pivot)

	_model_inst = glb_scene.instantiate() as Node3D
	_model_inst.name = "WeaponModelGLB"
	_visual_pivot.add_child(_model_inst)

	# Diegetic Rear OLED Ammo Display (Sharples et al. 2025)
	var screen_bg := MeshInstance3D.new()
	var sbm := QuadMesh.new()
	sbm.size = screen_sz
	screen_bg.mesh = sbm
	screen_bg.position = screen_pos
	screen_bg.rotation_degrees = screen_rot
	screen_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sbg_mat := StandardMaterial3D.new()
	sbg_mat.albedo_color = Color(0.02, 0.08, 0.12)
	sbg_mat.emission_enabled = true
	sbg_mat.emission = Color(0.03, 0.18, 0.24)
	sbg_mat.emission_energy_multiplier = 1.2
	screen_bg.material_override = sbg_mat
	_visual_pivot.add_child(screen_bg)

	_ammo_label = Label3D.new()
	_ammo_label.font = font
	_ammo_label.font_size = 22
	_ammo_label.pixel_size = 0.00042
	_ammo_label.position = screen_pos + Vector3(0.0, 0.0, 0.0025)
	_ammo_label.rotation_degrees = screen_rot
	_ammo_label.modulate = Color(0.25, 1.0, 0.72)
	_ammo_label.outline_size = 3
	_visual_pivot.add_child(_ammo_label)

	_magwell_marker = Marker3D.new()
	_magwell_marker.name = "MagwellMarker"
	_magwell_marker.position = magwell_pos
	_visual_pivot.add_child(_magwell_marker)

	_muzzle_marker = Marker3D.new()
	_muzzle_marker.name = "MuzzleMarker"
	_muzzle_marker.position = muzzle_pos
	_visual_pivot.add_child(_muzzle_marker)

	# Muzzle flash (unshaded, 0 shadows)
	_muzzle_flash = MeshInstance3D.new()
	var mfm := SphereMesh.new()
	mfm.radius = 0.042 if weapon_type != WeaponType.SHOTGUN else 0.072
	mfm.height = mfm.radius * 2.1
	mfm.radial_segments = 8
	mfm.rings = 5
	_muzzle_flash.mesh = mfm
	_muzzle_flash.position = muzzle_pos
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mf_mat := StandardMaterial3D.new()
	mf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mf_mat.albedo_color = Color(1.0, 0.85, 0.35)
	_muzzle_flash.material_override = mf_mat
	_muzzle_flash.visible = false
	_visual_pivot.add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.75, 0.35)
	_muzzle_light.light_energy = 2.6
	_muzzle_light.omni_range = 2.8
	_muzzle_light.shadow_enabled = false
	_muzzle_light.position = muzzle_pos
	_muzzle_light.visible = false
	_visual_pivot.add_child(_muzzle_light)

	# Dynamic raycast-clipped laser aim beam + glowing 3D laser dot (locks RED-ORANGE on weakpoints!)
	_laser_beam = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.0028, 0.0028, 1.0)
	_laser_beam.mesh = lm
	_laser_beam.position = muzzle_pos + Vector3(0.0, -0.008, -0.5)
	_laser_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser_mat = StandardMaterial3D.new()
	_laser_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_laser_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_mat.albedo_color = Color(0.18, 0.94, 1.0, 0.50)
	_laser_beam.material_override = _laser_mat
	_laser_beam.visible = false
	_visual_pivot.add_child(_laser_beam)

	_laser_dot = MeshInstance3D.new()
	_laser_dot.top_level = true
	var dm := SphereMesh.new()
	dm.radius = 0.017
	dm.height = 0.034
	dm.radial_segments = 8
	dm.rings = 6
	_laser_dot.mesh = dm
	_laser_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_laser_dot_mat = StandardMaterial3D.new()
	_laser_dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_laser_dot_mat.albedo_color = Color(0.22, 0.96, 1.0)
	_laser_dot.material_override = _laser_dot_mat
	_laser_dot.visible = false
	add_child(_laser_dot)

	# Sleek flat holographic scanner ring lying cleanly around weapon on rack (never sticks up vertically!)
	_highlight_ring = MeshInstance3D.new()
	var hrm := TorusMesh.new()
	hrm.inner_radius = 0.10
	hrm.outer_radius = 0.116
	hrm.rings = 20
	hrm.ring_segments = 8
	_highlight_ring.mesh = hrm
	_highlight_ring.position = Vector3(-0.015, 0.0, -0.04)
	_highlight_ring.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	_highlight_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hmat := StandardMaterial3D.new()
	hmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hmat.albedo_color = Color(0.24, 0.94, 1.0, 0.85)
	_highlight_ring.material_override = hmat
	_highlight_ring.visible = false
	add_child(_highlight_ring)

	_tracer_mesh = ImmediateMesh.new()
	_tracer_inst = MeshInstance3D.new()
	_tracer_inst.top_level = true
	_tracer_inst.mesh = _tracer_mesh
	_tracer_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var t_mat := StandardMaterial3D.new()
	t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t_mat.albedo_color = Color(1.0, 0.82, 0.28)
	_tracer_inst.material_override = t_mat
	add_child(_tracer_inst)


func set_tutorial_highlight(active: bool) -> void:
	if _highlight_ring != null:
		_highlight_ring.visible = active and holding_hand == null


func get_magwell_world_position() -> Vector3:
	return _magwell_marker.global_position


func on_grab_start(hand: Node3D) -> void:
	super.on_grab_start(hand)
	_dock_on_rack = false
	if is_holstered:
		is_holstered = false
		holstered_changed.emit(false)
	if _highlight_ring != null:
		_highlight_ring.visible = false
	if _laser_beam != null:
		_laser_beam.visible = laser_sight_enabled
	weapon_grabbed.emit(self)


func on_grab_end(hand: Node3D) -> void:
	_trigger_held = false
	if _laser_beam != null:
		_laser_beam.visible = false
	if _laser_dot != null:
		_laser_dot.visible = false
	super.on_grab_end(hand)
	if holster_node != null and global_position.distance_to(holster_node.global_position) < 0.28:
		snap_to_holster()
	elif global_position.distance_to(_home_transform.origin) < 0.26:
		# Snap neatly back onto weapon rack/table slot
		_dock_on_rack = true
		_is_docked = true
		freeze = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		global_transform = _home_transform
		if sfx != null:
			sfx.play("holster", -10.0)


func snap_to_holster() -> void:
	if holster_node == null:
		return
	is_holstered = true
	_is_docked = true
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = holster_node.global_position + Vector3(0.0, 0.04, 0.0)
	global_rotation = holster_node.global_rotation + Vector3(deg_to_rad(-82.0), 0.0, 0.0)
	if sfx != null:
		sfx.play("holster", -8.0)
	holstered_changed.emit(true)


func on_trigger_press(hand: Node3D) -> void:
	_trigger_held = true
	if _fire_cd <= 0.0:
		fire_shot(hand)


func on_trigger_release(_hand: Node3D) -> void:
	_trigger_held = false


func fire_shot(hand: Node3D = null) -> void:
	if _reload_timer > 0.0:
		return
	if not mag_inserted or ammo_in_mag <= 0:
		if sfx != null:
			sfx.play("empty_click", -8.0)
		_fire_cd = 0.22
		return

	ammo_in_mag -= 1
	_fire_cd = fire_interval
	_recoil_z = 0.036 if weapon_type == WeaponType.PISTOL else (0.055 if weapon_type == WeaponType.SHOTGUN else 0.028)
	_recoil_pitch = deg_to_rad(6.5 if weapon_type == WeaponType.PISTOL else (10.5 if weapon_type == WeaponType.SHOTGUN else 3.8))
	_flash_timer = 0.055
	_tracer_timer = 0.075
	_muzzle_flash.visible = true
	_muzzle_light.visible = true
	_refresh_ammo_ui()

	if sfx != null:
		var pitch := randf_range(0.95, 1.06)
		var vol := -6.0
		if weapon_type == WeaponType.SHOTGUN:
			pitch = randf_range(0.62, 0.72)
			vol = -3.0
		elif weapon_type == WeaponType.ASSAULT_RIFLE:
			pitch = randf_range(1.12, 1.24)
			vol = -7.0
		sfx.play("gunshot", vol, pitch)
	if hand != null and hand.has_method("apply_recoil"):
		hand.apply_recoil(recoil_strength, 0.045)

	var start := _muzzle_marker.global_position
	var base_basis := _muzzle_marker.global_transform.basis
	var space := get_world_3d().direct_space_state

	_tracer_mesh.clear_surfaces()
	_tracer_mesh.surface_begin(Mesh.PRIMITIVE_LINES)

	for _p in range(pellets_per_shot):
		var sx := deg_to_rad(randf_range(-spread_deg, spread_deg))
		var sy := deg_to_rad(randf_range(-spread_deg, spread_deg))
		var dir := -(base_basis * Vector3(sin(sx), sin(sy), 1.0)).normalized()
		var end_pos := start + dir * 24.0

		if target_range != null and target_range.has_method("check_shot_ray"):
			var hit_pt: Vector3 = target_range.check_shot_ray(start, dir, 22.0)
			if hit_pt != Vector3.INF:
				end_pos = hit_pt
				target_hit.emit("TargetRange", false)

		if space != null:
			# 1) Solid World Walls first (layer 1, excluding shootable barrels/targets on layer 2)
			var wall_hit_pos := Vector3.ZERO
			var wall_hit_norm := Vector3.UP
			var wall_q := PhysicsRayQueryParameters3D.create(start, end_pos, 1)
			wall_q.collide_with_areas = false
			wall_q.collide_with_bodies = true
			wall_q.exclude = [get_rid()]
			var wall_res := space.intersect_ray(wall_q)
			if not wall_res.is_empty():
				var wc = wall_res["collider"]
				if wc == null or not wc.has_method("take_hit"):
					end_pos = wall_res["position"]
					wall_hit_pos = wall_res["position"]
					wall_hit_norm = wall_res["normal"]

			# 2) WEAKPOINT PRIORITY RAYCAST (Layer 2 Areas ONLY — guarantees Brute chest cores/head are NEVER blocked by outer body capsule!)
			var wp_q := PhysicsRayQueryParameters3D.create(start, end_pos, 2)
			wp_q.collide_with_areas = true
			wp_q.collide_with_bodies = false
			wp_q.exclude = [get_rid()]
			var wp_res := space.intersect_ray(wp_q)

			# 3) Body / Armor / Target / Barrel Raycast (Layer 2 Bodies ONLY)
			var body_q := PhysicsRayQueryParameters3D.create(start, end_pos, 2)
			body_q.collide_with_areas = false
			body_q.collide_with_bodies = true
			body_q.exclude = [get_rid()]
			var body_res := space.intersect_ray(body_q)

			# Choose weakpoint if bullet reaches weakpoint within same monster (<= body_dist + 0.85m)!
			var m_res: Dictionary = {}
			if not wp_res.is_empty():
				var wp_dist := start.distance_to(wp_res["position"])
				var body_dist := start.distance_to(body_res["position"]) if not body_res.is_empty() else INF
				if wp_dist <= body_dist + 0.85:
					m_res = wp_res
				else:
					m_res = body_res
			elif not body_res.is_empty():
				m_res = body_res

			if not m_res.is_empty():
				end_pos = m_res["position"]
				var m_col = m_res["collider"]
				var hit_zone := "body"
				var receiver: Node = null
				if m_col is Area3D:
					if m_col.has_meta("hit_zone"):
						hit_zone = str(m_col.get_meta("hit_zone"))
					elif m_col.is_in_group("weakpoint"):
						hit_zone = "weakpoint"
					var cur: Node = m_col
					while cur != null and not cur.has_method("take_hit"):
						cur = cur.get_parent()
					receiver = cur
				elif m_col != null and m_col.has_method("take_hit"):
					receiver = m_col
				if receiver != null and receiver.has_method("take_hit"):
					var info = receiver.take_hit(damage_per_pellet, hit_zone, m_res["position"], m_res["normal"])
					var is_wp := bool(info.get("weakpoint", false)) if info is Dictionary else false
					var applied := float(info.get("applied", damage_per_pellet)) if info is Dictionary else damage_per_pellet
					var killed := bool(info.get("killed", false)) if info is Dictionary else false
					target_hit.emit(receiver.name, is_wp)
					shot_impacted.emit(m_res["position"], applied, is_wp, hit_zone, killed)
			elif wall_hit_pos != Vector3.ZERO and _p == 0:
				# Realistic bullet impact spark on solid walls, floor, or closed steel blast doors!
				SlekMonsterVFX.spawn_armor_sparks(get_parent() if get_parent() != null else self, wall_hit_pos, wall_hit_norm)

			# Layer 8 = Physics Props impulse
			var p_query := PhysicsRayQueryParameters3D.create(start, end_pos, 8)
			p_query.exclude = [get_rid()]
			var p_res := space.intersect_ray(p_query)
			if not p_res.is_empty():
				end_pos = p_res["position"]
				var hit_col = p_res["collider"]
				if hit_col is RigidBody3D:
					(hit_col as RigidBody3D).apply_impulse(dir * 3.8, p_res["position"] - (hit_col as RigidBody3D).global_position)

		_tracer_mesh.surface_add_vertex(start)
		_tracer_mesh.surface_add_vertex(end_pos)

	_tracer_mesh.surface_end()
	_tracer_inst.visible = true
	fired.emit(ammo_in_mag)


func eject_magazine() -> void:
	if not mag_inserted:
		return
	mag_inserted = false
	ammo_in_mag = 0
	_refresh_ammo_ui()
	if sfx != null:
		sfx.play("mag_eject", -8.0)


func insert_magazine() -> void:
	var need := max_mag_ammo - ammo_in_mag
	if need <= 0 and mag_inserted:
		return
	if reserve_ammo <= 0:
		# Tutorial-friendly: refill from infinite Armory ammo crate if reserve hits 0
		reserve_ammo = max_mag_ammo * 3
	var take := mini(max_mag_ammo, reserve_ammo)
	reserve_ammo = maxi(0, reserve_ammo - take)
	mag_inserted = true
	ammo_in_mag = take
	_recoil_z = 0.025
	_refresh_ammo_ui()
	if sfx != null:
		sfx.play("mag_insert", -6.0)
	reloaded.emit(ammo_in_mag)


func quick_reload() -> void:
	if _reload_timer > 0.0:
		return
	if ammo_in_mag >= max_mag_ammo and mag_inserted:
		return
	# Realistic tactical reload duration + slide/mag-out SFX + visual dip!
	_reload_timer = _reload_duration
	if sfx != null:
		sfx.play("mag_eject", -8.0, 1.05)
	_refresh_ammo_ui()


func refill_ammo() -> void:
	reserve_ammo = max_mag_ammo * 4
	_refresh_ammo_ui()
	if sfx != null:
		sfx.play("mag_insert", -9.0, 1.25)


func _refresh_ammo_ui() -> void:
	if _ammo_label == null:
		return
	if _reload_timer > 0.0:
		_ammo_label.text = "RELOAD..."
		_ammo_label.modulate = Color(1.0, 0.80, 0.22)
	elif not mag_inserted:
		_ammo_label.text = "NO MAG"
		_ammo_label.modulate = Color(1.0, 0.30, 0.25)
	elif ammo_in_mag <= 0:
		_ammo_label.text = "RELOAD"
		_ammo_label.modulate = Color(1.0, 0.36, 0.22)
	else:
		_ammo_label.text = "%02d|%02d" % [ammo_in_mag, reserve_ammo]
		var low := float(ammo_in_mag) <= float(max_mag_ammo) * 0.28
		_ammo_label.modulate = Color(1.0, 0.56, 0.20) if low else Color(0.25, 1.0, 0.72)


func _process(delta: float) -> void:
	if is_holstered and holster_node != null and holding_hand == null:
		global_position = holster_node.global_position + Vector3(0.0, 0.04, 0.0)
		global_rotation = holster_node.global_rotation + Vector3(deg_to_rad(-82.0), 0.0, 0.0)

	if _fire_cd > 0.0:
		_fire_cd = maxf(0.0, _fire_cd - delta)

	if _reload_timer > 0.0:
		_reload_timer -= delta
		if _reload_timer <= 0.0:
			_reload_timer = 0.0
			insert_magazine()

	if is_full_auto and _trigger_held and holding_hand != null and _fire_cd <= 0.0 and _reload_timer <= 0.0:
		fire_shot(holding_hand)

	# Auto-reload when dipping empty weapon near left waist ammo pouch in VR!
	if holding_hand != null and ammo_in_mag <= 0 and _reload_timer <= 0.0 and ammo_pouch_node != null:
		if get_magwell_world_position().distance_to(ammo_pouch_node.global_position) < 0.22:
			insert_magazine()

	_recoil_z = lerpf(_recoil_z, 0.0, minf(1.0, delta * 22.0))
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, minf(1.0, delta * 20.0))
	if _visual_pivot != null:
		var reload_dip := 0.0
		if _reload_timer > 0.0 and _reload_duration > 0.01:
			var prog := 1.0 - (_reload_timer / _reload_duration)
			reload_dip = sin(prog * PI)
		_visual_pivot.position.z = _recoil_z
		_visual_pivot.position.y = -reload_dip * 0.045
		_visual_pivot.rotation.x = _recoil_pitch - reload_dip * 0.55
		_visual_pivot.rotation.z = reload_dip * 0.32

	if _highlight_ring != null and _highlight_ring.visible:
		_highlight_ring.rotate_y(delta * 2.4)
		var pulse := 1.0 + 0.12 * sin(Time.get_ticks_msec() * 0.008)
		_highlight_ring.scale = Vector3.ONE * pulse

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_muzzle_flash.visible = false
			_muzzle_light.visible = false

	if _tracer_timer > 0.0:
		_tracer_timer -= delta
		if _tracer_timer <= 0.0:
			_tracer_inst.visible = false

	_update_dynamic_laser_sight()


func _update_dynamic_laser_sight() -> void:
	if _laser_beam == null or _laser_dot == null:
		return
	var show_laser := laser_sight_enabled and holding_hand != null and _muzzle_marker != null
	_laser_beam.visible = show_laser
	if not show_laser:
		_laser_dot.visible = false
		return
	var start := _muzzle_marker.global_position
	var dir := -_muzzle_marker.global_transform.basis.z.normalized()
	var max_dist := 18.0
	var hit_dist := max_dist
	var hit_pos := start + dir * max_dist
	var hit_anything := false
	var lock_level := 0 # 0=env cyan, 1=enemy body amber, 2=weakpoint/target red-orange

	var space := get_world_3d().direct_space_state
	if space != null:
		# Check body/world hit first to establish range, then check Weakpoint Area3D priority!
		var q_body := PhysicsRayQueryParameters3D.create(start, hit_pos, 1 | 2)
		q_body.collide_with_areas = false
		q_body.collide_with_bodies = true
		q_body.exclude = [get_rid()]
		var res_body := space.intersect_ray(q_body)
		var body_dist := start.distance_to(res_body["position"]) if not res_body.is_empty() else max_dist

		var q_wp := PhysicsRayQueryParameters3D.create(start, hit_pos, 2)
		q_wp.collide_with_areas = true
		q_wp.collide_with_bodies = false
		q_wp.exclude = [get_rid()]
		var res_wp := space.intersect_ray(q_wp)

		var use_wp := false
		if not res_wp.is_empty():
			var wp_dist := start.distance_to(res_wp["position"])
			if wp_dist <= body_dist + 0.85:
				use_wp = true
				hit_anything = true
				hit_pos = res_wp["position"]
				hit_dist = maxf(0.08, wp_dist)
				lock_level = 2

		if not use_wp and not res_body.is_empty():
			hit_anything = true
			hit_pos = res_body["position"]
			hit_dist = maxf(0.08, body_dist)
			var col = res_body["collider"]
			if col != null and col.has_method("take_hit"):
				lock_level = 2 if (col is StaticBody3D) else 1

	_laser_beam.scale.z = hit_dist
	_laser_beam.position = _muzzle_marker.position + Vector3(0.0, -0.008, -hit_dist * 0.5)
	_laser_dot.visible = hit_anything
	if hit_anything:
		_laser_dot.global_position = hit_pos - dir * 0.015
		_laser_dot.scale = Vector3.ONE * (1.35 if lock_level == 2 else (1.12 if lock_level == 1 else 0.85))
	var col_beam := Color(1.0, 0.24, 0.14, 0.78) if lock_level == 2 else (Color(1.0, 0.72, 0.16, 0.65) if lock_level == 1 else Color(0.18, 0.94, 1.0, 0.48))
	var col_dot := Color(1.0, 0.28, 0.12) if lock_level == 2 else (Color(1.0, 0.78, 0.18) if lock_level == 1 else Color(0.24, 0.96, 1.0))
	if _laser_mat != null:
		_laser_mat.albedo_color = col_beam
	if _laser_dot_mat != null:
		_laser_dot_mat.albedo_color = col_dot


func reset_state() -> void:
	_trigger_held = false
	_reload_timer = 0.0
	is_holstered = false
	mag_inserted = true
	ammo_in_mag = max_mag_ammo
	reserve_ammo = max_mag_ammo * 4
	if _laser_beam != null:
		_laser_beam.visible = false
	if _laser_dot != null:
		_laser_dot.visible = false
	super.reset_state()
	_dock_on_rack = true
	_is_docked = true
	gravity_scale = 0.0
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _home_transform
	reset_physics_interpolation()
	_refresh_ammo_ui()
