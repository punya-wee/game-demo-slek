extends "res://scripts/interactables/physics_prop_base.gd"
class_name SlekPistol3D

## Jolt Physics Slek M9-ARES Sidearm Pistol with Diegetic Ammo Display (Sharples et al. 2025 [4]),
## procedural slide blowback + real physics hand recoil impulse, hip holster dock, and two-handed reload.

signal fired(ammo_left: int)
signal reloaded(ammo_left: int)
signal holstered_changed(is_holstered: bool)

var sfx: Node
var holster_node: Node3D
var target_range: Node3D

var ammo_in_mag: int = 12
var max_mag_ammo: int = 12
var reserve_ammo: int = 36
var mag_inserted: bool = true
var is_holstered: bool = false

var _slide_mesh: MeshInstance3D
var _mag_visual: MeshInstance3D
var _magwell_marker: Marker3D
var _muzzle_marker: Marker3D
var _ammo_label: Label3D
var _muzzle_flash: MeshInstance3D
var _muzzle_light: OmniLight3D
var _tracer_inst: MeshInstance3D
var _tracer_mesh: ImmediateMesh
var _slide_kick: float = 0.0
var _flash_timer: float = 0.0
var _tracer_timer: float = 0.0

func _ready() -> void:
	mass = 0.85
	display_name_th = "ปืนพก M9-ARES (Slek Pistol — 0.85 kg)"
	movement_hint_th = "หยิบ (F) -> เล็งยิง (คลิกซ้าย) -> เก็บซองที่เอวขวา"
	preferred_pose = HandScript.HandPose.TRIGGER
	super._ready()
	_build_pistol_mesh()
	_refresh_ammo_ui()

func _compute_grab_target_transform(hand: Node3D) -> Transform3D:
	var hand_xform: Transform3D = hand.visual_root.global_transform
	var offset := Vector3(0.0, 0.008, -0.065)
	return Transform3D(hand_xform.basis, hand_xform.origin + hand_xform.basis * offset)

func _build_pistol_mesh() -> void:
	var font := load("res://resources/thai_font.tres") as Font

	# Solid Jolt physics colliders (barrel + grip)
	var barrel_col := CollisionShape3D.new()
	var bb := BoxShape3D.new()
	bb.size = Vector3(0.040, 0.066, 0.22)
	barrel_col.shape = bb
	barrel_col.position = Vector3(0.0, 0.030, -0.055)
	add_child(barrel_col)

	var grip_col := CollisionShape3D.new()
	var gb := BoxShape3D.new()
	gb.size = Vector3(0.038, 0.115, 0.052)
	grip_col.shape = gb
	grip_col.position = Vector3(0.0, -0.045, 0.018)
	grip_col.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	add_child(grip_col)

	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color = Color(0.18, 0.20, 0.25)
	frame_mat.roughness = 0.55
	frame_mat.metallic = 0.35

	var slide_mat := StandardMaterial3D.new()
	slide_mat.albedo_color = Color(0.32, 0.36, 0.42)
	slide_mat.roughness = 0.40
	slide_mat.metallic = 0.55

	var orange_mat := StandardMaterial3D.new()
	orange_mat.albedo_color = Color(1.0, 0.48, 0.14)
	orange_mat.emission_enabled = true
	orange_mat.emission = Color(1.0, 0.48, 0.14)
	orange_mat.emission_energy_multiplier = 1.4

	var grip := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.034, 0.115, 0.048)
	grip.mesh = gm
	grip.position = Vector3(0.0, -0.045, 0.018)
	grip.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	grip.material_override = frame_mat
	add_child(grip)

	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.036, 0.028, 0.21)
	frame.mesh = fm
	frame.position = Vector3(0.0, 0.015, -0.055)
	frame.material_override = frame_mat
	add_child(frame)

	_slide_mesh = MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.038, 0.036, 0.22)
	_slide_mesh.mesh = sm
	_slide_mesh.position = Vector3(0.0, 0.044, -0.056)
	_slide_mesh.material_override = slide_mat
	add_child(_slide_mesh)

	var front_sight := MeshInstance3D.new()
	var fsm := BoxMesh.new()
	fsm.size = Vector3(0.008, 0.010, 0.012)
	front_sight.mesh = fsm
	front_sight.position = Vector3(0.0, 0.022, -0.095)
	front_sight.material_override = orange_mat
	_slide_mesh.add_child(front_sight)

	var screen_bg := MeshInstance3D.new()
	var sbm := QuadMesh.new()
	sbm.size = Vector2(0.036, 0.024)
	screen_bg.mesh = sbm
	screen_bg.position = Vector3(0.0, 0.002, 0.112)
	var sbg_mat := StandardMaterial3D.new()
	sbg_mat.albedo_color = Color(0.03, 0.10, 0.14)
	sbg_mat.emission_enabled = true
	sbg_mat.emission = Color(0.04, 0.20, 0.26)
	sbg_mat.emission_energy_multiplier = 1.2
	screen_bg.material_override = sbg_mat
	_slide_mesh.add_child(screen_bg)

	_ammo_label = Label3D.new()
	_ammo_label.font = font
	_ammo_label.font_size = 22
	_ammo_label.pixel_size = 0.00055
	_ammo_label.position = Vector3(0.0, 0.002, 0.114)
	_ammo_label.modulate = Color(0.25, 1.0, 0.68)
	_ammo_label.outline_size = 3
	_slide_mesh.add_child(_ammo_label)

	_mag_visual = MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.028, 0.095, 0.038)
	_mag_visual.mesh = mm
	_mag_visual.position = Vector3(0.0, -0.072, 0.026)
	_mag_visual.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	var mag_mat := StandardMaterial3D.new()
	mag_mat.albedo_color = Color(0.14, 0.56, 0.72)
	mag_mat.emission_enabled = true
	mag_mat.emission = Color(0.14, 0.72, 0.90)
	mag_mat.emission_energy_multiplier = 0.55
	_mag_visual.material_override = mag_mat
	add_child(_mag_visual)

	_magwell_marker = Marker3D.new()
	_magwell_marker.name = "MagwellMarker"
	_magwell_marker.position = Vector3(0.0, -0.098, 0.032)
	add_child(_magwell_marker)

	_muzzle_marker = Marker3D.new()
	_muzzle_marker.name = "MuzzleMarker"
	_muzzle_marker.position = Vector3(0.0, 0.042, -0.175)
	add_child(_muzzle_marker)

	_muzzle_flash = MeshInstance3D.new()
	var mfm := SphereMesh.new()
	mfm.radius = 0.045
	mfm.height = 0.09
	_muzzle_flash.mesh = mfm
	_muzzle_flash.position = _muzzle_marker.position
	var mf_mat := StandardMaterial3D.new()
	mf_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mf_mat.albedo_color = Color(1.0, 0.85, 0.35)
	_muzzle_flash.material_override = mf_mat
	_muzzle_flash.visible = false
	add_child(_muzzle_flash)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.light_color = Color(1.0, 0.75, 0.35)
	_muzzle_light.light_energy = 2.8
	_muzzle_light.omni_range = 2.5
	_muzzle_light.position = _muzzle_marker.position
	_muzzle_light.visible = false
	add_child(_muzzle_light)

	_tracer_mesh = ImmediateMesh.new()
	_tracer_inst = MeshInstance3D.new()
	_tracer_inst.top_level = true
	_tracer_inst.mesh = _tracer_mesh
	var t_mat := StandardMaterial3D.new()
	t_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	t_mat.albedo_color = Color(1.0, 0.78, 0.22)
	_tracer_inst.material_override = t_mat
	add_child(_tracer_inst)

func get_magwell_world_position() -> Vector3:
	return _magwell_marker.global_position

func on_grab_start(hand: Node3D) -> void:
	super.on_grab_start(hand)
	if is_holstered:
		is_holstered = false
		holstered_changed.emit(false)

func on_grab_end(hand: Node3D) -> void:
	super.on_grab_end(hand)
	if holster_node != null and global_position.distance_to(holster_node.global_position) < 0.24:
		snap_to_holster()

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
	fire_shot(hand)

func fire_shot(hand: Node3D = null) -> void:
	if not mag_inserted or ammo_in_mag <= 0:
		if sfx != null:
			sfx.play("empty_click", -8.0)
		return

	ammo_in_mag -= 1
	_slide_kick = 0.042
	_flash_timer = 0.055
	_tracer_timer = 0.08
	_muzzle_flash.visible = true
	_muzzle_light.visible = true
	_refresh_ammo_ui()

	if sfx != null:
		sfx.play("gunshot", -6.0, randf_range(0.95, 1.06))
	if hand != null:
		hand.apply_recoil(16.0, 0.042)

	var start := _muzzle_marker.global_position
	var dir := -_muzzle_marker.global_transform.basis.z.normalized()
	var end_pos := start + dir * 8.0

	if target_range != null and target_range.has_method("check_shot_ray"):
		var hit_point: Vector3 = target_range.check_shot_ray(start, dir, 10.0)
		if hit_point != Vector3.INF:
			end_pos = hit_point

	# Check direct hits against live rigged Monsters (Layer 2 Areas = WeakPoints, Layer 2 Bodies = Armor/Body)
	var space := get_world_3d().direct_space_state
	if space != null:
		var m_query := PhysicsRayQueryParameters3D.create(start, end_pos, 2)
		m_query.collide_with_areas = true
		m_query.collide_with_bodies = true
		m_query.exclude = [get_rid()]
		var m_res := space.intersect_ray(m_query)
		if not m_res.is_empty():
			end_pos = m_res["position"]
			var m_col = m_res["collider"]
			var hit_zone := "body"
			var monster_node: Node = null
			if m_col is Area3D:
				if m_col.has_meta("hit_zone"):
					hit_zone = str(m_col.get_meta("hit_zone"))
				elif m_col.is_in_group("weakpoint"):
					hit_zone = "weakpoint"
				var cur: Node = m_col
				while cur != null and not cur.has_method("take_hit"):
					cur = cur.get_parent()
				monster_node = cur
			elif m_col != null and m_col.has_method("take_hit"):
				monster_node = m_col
			if monster_node != null and monster_node.has_method("take_hit"):
				monster_node.take_hit(24.0, hit_zone, m_res["position"], m_res["normal"])

		# Also impart real physics impulse if shot hits any RigidBody3D physics block!
		var query := PhysicsRayQueryParameters3D.create(start, end_pos, 8)
		query.exclude = [get_rid()]
		var res := space.intersect_ray(query)
		if not res.is_empty():
			end_pos = res["position"]
			var hit_col = res["collider"]
			if hit_col is RigidBody3D:
				(hit_col as RigidBody3D).apply_impulse(dir * 4.5, res["position"] - (hit_col as RigidBody3D).global_position)

	_tracer_mesh.clear_surfaces()
	_tracer_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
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
	_mag_visual.visible = false
	_refresh_ammo_ui()
	if sfx != null:
		sfx.play("mag_eject", -8.0)

func insert_magazine() -> void:
	mag_inserted = true
	ammo_in_mag = max_mag_ammo
	_mag_visual.visible = true
	_slide_kick = 0.032
	_refresh_ammo_ui()
	if sfx != null:
		sfx.play("mag_insert", -6.0)
	reloaded.emit(ammo_in_mag)

func _refresh_ammo_ui() -> void:
	if _ammo_label == null:
		return
	if not mag_inserted:
		_ammo_label.text = "NO MAG"
		_ammo_label.modulate = Color(1.0, 0.30, 0.25)
	else:
		_ammo_label.text = "%02d|%02d" % [ammo_in_mag, reserve_ammo]
		_ammo_label.modulate = Color(0.25, 1.0, 0.68) if ammo_in_mag > 3 else Color(1.0, 0.45, 0.20)

func _process(delta: float) -> void:
	if is_holstered and holster_node != null and holding_hand == null:
		global_position = holster_node.global_position + Vector3(0.0, 0.04, 0.0)
		global_rotation = holster_node.global_rotation + Vector3(deg_to_rad(-82.0), 0.0, 0.0)

	_slide_kick = lerpf(_slide_kick, 0.0, minf(1.0, delta * 24.0))
	_slide_mesh.position.z = -0.056 + _slide_kick

	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0:
			_muzzle_flash.visible = false
			_muzzle_light.visible = false

	if _tracer_timer > 0.0:
		_tracer_timer -= delta
		if _tracer_timer <= 0.0:
			_tracer_inst.visible = false

func reset_state() -> void:
	is_holstered = false
	mag_inserted = true
	ammo_in_mag = max_mag_ammo
	_mag_visual.visible = true
	super.reset_state()
	_refresh_ammo_ui()
