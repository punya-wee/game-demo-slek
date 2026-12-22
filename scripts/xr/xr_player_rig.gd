extends XROrigin3D
class_name XRPlayerRig

const HandScript := preload("res://scripts/hand/articulated_hand.gd")
const DrEllieScene := preload("res://scenes/entities/dr_ellie.tscn")

## Stationary VR Player Rig for Slek (Meta Quest 3 OpenXR + 6-DOF Quest 3 POV Desktop Simulator).
## Both hands are driven by Jolt Physics PD-Spring RigidBody3D units so the entire hand moves,
## rotates in 6-DOF, collides physically with the world/props, and delivers Quest 3 haptics.

signal snap_turned(angle_deg: float)
signal active_hand_mode_changed(mode_name: String)
signal crouch_state_changed(is_crouching: bool)
signal mouse_capture_changed(is_captured: bool)
signal player_healed(new_hp: int)
signal player_damaged(new_hp: int, effect_type: String)
signal player_died()

enum SimulatorHandMode {
	RIGHT_ONLY,
	LEFT_ONLY,
	BOTH_MIRROR,
}

const MODE_NAMES := {
	SimulatorHandMode.RIGHT_ONLY: "มือขวา (Right | กด Shift ค้าง=มือซ้าย)",
	SimulatorHandMode.LEFT_ONLY: "มือซ้าย (Left | กด Shift ค้าง=มือขวา)",
	SimulatorHandMode.BOTH_MIRROR: "สองมือพร้อมกัน (Dual 6-DOF)",
}

@export var snap_turn_degrees: float = 30.0
@export var standing_eye_height: float = 1.60
@export var crouch_eye_height: float = 1.02

var xr_camera: XRCamera3D
var left_controller: XRController3D
var right_controller: XRController3D
var left_hand: Node3D
var right_hand: Node3D

var body_visual: Node3D
var _ellie_visual_root: Node3D
var player_solid_body: StaticBody3D
var right_holster: Node3D
var left_ammo_pouch: Node3D
var sfx: Node

var is_openxr_active: bool = false
var choreographer_override: bool = false
var ui_hover_blocked: bool = false
var physics_hands_enabled: bool = true
var mouse_captured: bool = false
var auto_capture_mouse: bool = false

var sim_hand_mode: SimulatorHandMode = SimulatorHandMode.RIGHT_ONLY
var watch_check_active: bool = false
var god_mode: bool = false
var is_dead_cutscene: bool = false
var player_hp: int = 100
var max_player_hp: int = 100
var trigger_lock_timer: float = 0.0
var _vignette_rect: ColorRect
var _vignette_alpha: float = 0.0

# Desktop Meta Quest 3 POV Simulator state (local to XROrigin3D)
var _head_yaw: float = 0.0
var _head_pitch: float = -0.32
var total_look_turn_rad: float = 0.0
var _rmb_looking: bool = false
var is_crouching: bool = false
var _crouch_toggled: bool = false
var _crouch_blend: float = 0.0
var _current_crouch_drop: float = 0.0

var _left_target_pos: Vector3 = Vector3(-0.24, 1.24, -0.44)
var _right_target_pos: Vector3 = Vector3(0.24, 1.24, -0.44)
var _left_target_rot_deg: Vector3 = Vector3(-6.0, 8.0, -22.0)
var _right_target_rot_deg: Vector3 = Vector3(-6.0, -8.0, 22.0)

var _manual_pose_override: int = -1
var _prev_lmb: bool = false
var _prev_hold_grab: bool = false
var _xr_snap_ready: bool = true
var _xr_left_grip_down: bool = false
var _xr_right_grip_down: bool = false
var _xr_left_trig_down: bool = false
var _xr_right_trig_down: bool = false

func _ready() -> void:
	_setup_xr_nodes()
	_setup_body_and_gear()
	_setup_vr_comfort_vignette()
	_try_init_openxr()

func _setup_vr_comfort_vignette() -> void:
	var layer := CanvasLayer.new()
	layer.name = "VRDamageVignetteLayer"
	layer.layer = 40
	add_child(layer)
	_vignette_rect = ColorRect.new()
	_vignette_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette_rect.color = Color(0.24, 0.025, 0.03, 0.0)
	layer.add_child(_vignette_rect)

## VR-safe combat damage & Mild Concussion handler:
## - Never locks HMD head rotation or applies harsh camera shake (prevents VR motion sickness!)
## - Brute Overhead Slam applies 50 HP + 0.5s gentle haptics + soft red vignette + 0.5s trigger lock.
func apply_player_damage(amount: float, effect_type: String = "claw", effect_duration: float = 0.0) -> void:
	if god_mode:
		_vignette_alpha = 0.10
		player_damaged.emit(player_hp, "god_mode_blocked")
		return
	player_hp = maxi(0, player_hp - int(round(amount)))
	if effect_type == "mild_vr_concussion":
		trigger_lock_timer = maxf(trigger_lock_timer, maxf(0.5, effect_duration))
		_vignette_alpha = 0.28 # Soft red edge flash, NOT harsh strobe
		# Gentle non-nauseating haptics on both controllers
		if left_hand != null and left_hand.has_method("send_haptic"):
			left_hand.send_haptic(0.28, 0.22, 65.0)
		if right_hand != null and right_hand.has_method("send_haptic"):
			right_hand.send_haptic(0.28, 0.22, 65.0)
	elif effect_type == "instant_kill_blast":
		player_hp = 0
		_vignette_alpha = 0.60
		if right_hand != null and right_hand.has_method("send_haptic"):
			right_hand.send_haptic(0.45, 0.30, 80.0)
	else:
		_vignette_alpha = 0.24
		if right_hand != null and right_hand.has_method("send_haptic"):
			right_hand.send_haptic(0.25, 0.10, 90.0)

	player_damaged.emit(player_hp, effect_type)
	if player_hp <= 0:
		player_died.emit()

func _setup_xr_nodes() -> void:
	xr_camera = XRCamera3D.new()
	xr_camera.name = "XRCamera3D"
	xr_camera.position = Vector3(0.0, standing_eye_height, 0.0)
	# Wide immersive Meta Quest 3 vertical FOV so both hands, wrists, and workbench stay naturally in view
	xr_camera.fov = 84.0
	xr_camera.near = 0.025
	add_child(xr_camera)

	left_controller = XRController3D.new()
	left_controller.name = "LeftController"
	left_controller.tracker = &"left_hand"
	left_controller.pose = &"pose"
	left_controller.position = _left_target_pos
	add_child(left_controller)

	right_controller = XRController3D.new()
	right_controller.name = "RightController"
	right_controller.tracker = &"right_hand"
	right_controller.pose = &"pose"
	right_controller.position = _right_target_pos
	add_child(right_controller)

	left_hand = HandScript.new()
	left_hand.name = "LeftHand"
	left_hand.is_right_hand = false
	left_hand.hand_accent_color = Color(0.16, 0.84, 1.0) # Cyan
	left_hand.xr_controller_ref = left_controller
	left_hand.sfx = sfx
	left_controller.add_child(left_hand)

	right_hand = HandScript.new()
	right_hand.name = "RightHand"
	right_hand.is_right_hand = true
	right_hand.hand_accent_color = Color(1.0, 0.56, 0.18) # Amber-Orange
	right_hand.xr_controller_ref = right_controller
	right_hand.sfx = sfx
	right_controller.add_child(right_hand)

func _setup_body_and_gear() -> void:
	body_visual = Node3D.new()
	body_visual.name = "DrEllieBody"
	body_visual.position = Vector3(0.0, 0.0, 0.06)
	add_child(body_visual)

	# Mount actual sculpted 3D Dr. Ellie model (facing -Z forward, placed on layer 2 so 1st-person VR camera never clips!)
	var ellie_inst := DrEllieScene.instantiate() as Node3D
	ellie_inst.name = "DrEllieModel3D"
	ellie_inst.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	if ellie_inst is CollisionObject3D:
		(ellie_inst as CollisionObject3D).collision_layer = 0
		(ellie_inst as CollisionObject3D).collision_mask = 0
	# Strip collision shapes from purely visual avatar so Jolt Physics never warns on crouch scaling!
	for child in ellie_inst.get_children():
		if child is CollisionShape3D:
			child.queue_free()
	body_visual.add_child(ellie_inst)
	_ellie_visual_root = ellie_inst.get_node_or_null("ModelRoot") as Node3D
	if _ellie_visual_root == null:
		_ellie_visual_root = ellie_inst
	_set_subtree_visual_layer(ellie_inst, 2)

	# 1st-person VR camera only renders layer 1 (excludes own Dr. Ellie body on layer 2; 3rd-person cam renders layers 1+2!)
	xr_camera.cull_mask = 1

	# Solid physical Dr. Ellie collision body on Layer 5 (bit 16) so monsters & physics props NEVER pass through her!
	player_solid_body = StaticBody3D.new()
	player_solid_body.name = "DrEllieSolidCollider"
	player_solid_body.collision_layer = 16
	player_solid_body.collision_mask = 0
	var p_col := CollisionShape3D.new()
	var p_cyl := CylinderShape3D.new()
	p_cyl.radius = 0.46
	p_cyl.height = 1.66
	p_col.shape = p_cyl
	p_col.position = Vector3(0.0, 0.83, 0.02)
	player_solid_body.add_child(p_col)
	add_child(player_solid_body)

	# Right hip holster
	right_holster = Node3D.new()
	right_holster.name = "RightHipHolster"
	right_holster.position = Vector3(0.27, 0.92, -0.06)
	add_child(right_holster)

	var holster_mesh := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(0.075, 0.16, 0.11)
	holster_mesh.mesh = hbm
	var holster_mat := StandardMaterial3D.new()
	holster_mat.albedo_color = Color(0.16, 0.18, 0.22)
	holster_mat.roughness = 0.7
	holster_mesh.material_override = holster_mat
	right_holster.add_child(holster_mesh)

	var holster_glow := MeshInstance3D.new()
	var hgm := BoxMesh.new()
	hgm.size = Vector3(0.08, 0.015, 0.115)
	holster_glow.mesh = hgm
	holster_glow.position = Vector3(0.0, 0.075, 0.0)
	var hg_mat := StandardMaterial3D.new()
	hg_mat.albedo_color = Color(1.0, 0.56, 0.18)
	hg_mat.emission_enabled = true
	hg_mat.emission = Color(1.0, 0.56, 0.18)
	hg_mat.emission_energy_multiplier = 1.2
	holster_glow.material_override = hg_mat
	right_holster.add_child(holster_glow)

	# Left hip ammo pouch
	left_ammo_pouch = Node3D.new()
	left_ammo_pouch.name = "LeftAmmoPouch"
	left_ammo_pouch.position = Vector3(-0.27, 0.92, -0.06)
	add_child(left_ammo_pouch)

	var pouch_mesh := MeshInstance3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3(0.075, 0.13, 0.10)
	pouch_mesh.mesh = pm
	pouch_mesh.material_override = holster_mat
	left_ammo_pouch.add_child(pouch_mesh)

	var pouch_glow := MeshInstance3D.new()
	var pgm := BoxMesh.new()
	pgm.size = Vector3(0.08, 0.015, 0.105)
	pouch_glow.mesh = pgm
	pouch_glow.position = Vector3(0.0, 0.062, 0.0)
	var pg_mat := StandardMaterial3D.new()
	pg_mat.albedo_color = Color(0.16, 0.84, 1.0)
	pg_mat.emission_enabled = true
	pg_mat.emission = Color(0.16, 0.84, 1.0)
	pg_mat.emission_energy_multiplier = 1.2
	pouch_glow.material_override = pg_mat
	left_ammo_pouch.add_child(pouch_glow)

func _set_subtree_visual_layer(root: Node, layer_mask: int) -> void:
	if root is VisualInstance3D:
		(root as VisualInstance3D).layers = layer_mask
	for c in root.get_children():
		_set_subtree_visual_layer(c, layer_mask)

func _try_init_openxr() -> void:
	var xr_iface := XRServer.find_interface("OpenXR")
	if xr_iface != null and xr_iface.is_initialized():
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
		is_openxr_active = true
		print("[Slek XR] Meta Quest 3 / OpenXR runtime ACTIVE (6-DOF Stereo VR + Jolt Physics Hands).")
	else:
		is_openxr_active = false
		print("[Slek XR] No OpenXR HMD detected — Meta Quest 3 POV Desktop Simulator + Jolt Physics Hands active.")
		if auto_capture_mouse:
			set_mouse_captured(true)


func set_mouse_captured(captured: bool) -> void:
	if is_openxr_active:
		mouse_captured = false
		return
	mouse_captured = captured
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if captured else Input.MOUSE_MODE_VISIBLE)
	if captured:
		ui_hover_blocked = false
	mouse_capture_changed.emit(mouse_captured)

func set_choreographer_override(active: bool) -> void:
	choreographer_override = active
	_manual_pose_override = -1
	var use_phys := (not active) and physics_hands_enabled
	left_hand.set_physics_mode(use_phys)
	right_hand.set_physics_mode(use_phys)
	if not active:
		reset_hands_neutral()

func set_physics_hands_enabled(enabled: bool) -> void:
	physics_hands_enabled = enabled
	var use_phys := (not choreographer_override) and physics_hands_enabled
	left_hand.set_physics_mode(use_phys)
	right_hand.set_physics_mode(use_phys)

func reset_hands_neutral() -> void:
	watch_check_active = false
	_manual_pose_override = -1
	_crouch_toggled = false
	_left_target_pos = Vector3(-0.24, 1.24, -0.40)
	_right_target_pos = Vector3(0.24, 1.24, -0.40)
	_left_target_rot_deg = Vector3(-6.0, 8.0, -22.0)
	_right_target_rot_deg = Vector3(-6.0, -8.0, 22.0)
	left_hand.set_pose(HandScript.HandPose.OPEN)
	right_hand.set_pose(HandScript.HandPose.OPEN)
	left_hand.teleport_physics_to_target()
	right_hand.teleport_physics_to_target()


func toggle_crouch() -> void:
	if is_openxr_active:
		return
	_crouch_toggled = not _crouch_toggled


func set_crouch(active: bool) -> void:
	if is_openxr_active:
		return
	_crouch_toggled = active

func cycle_hand_mode() -> void:
	sim_hand_mode = ((int(sim_hand_mode) + 1) % 3) as SimulatorHandMode
	active_hand_mode_changed.emit(get_active_hand_mode_name())

func get_active_hand_mode_name() -> String:
	return MODE_NAMES.get(sim_hand_mode, "มือขวา")

func toggle_watch_check() -> void:
	watch_check_active = not watch_check_active
	if watch_check_active and sfx != null:
		sfx.play("watch_open", -10.0)

func set_manual_pose_test(pose: int) -> void:
	_manual_pose_override = pose
	var active := _get_currently_controlled_hands()
	for h in active:
		h.set_pose(pose)

func perform_snap_turn(direction: float) -> void:
	var turn_rad := deg_to_rad(-direction * snap_turn_degrees)
	rotate_y(turn_rad)
	total_look_turn_rad += absf(turn_rad)
	left_hand.teleport_physics_to_target()
	right_hand.teleport_physics_to_target()
	if sfx != null:
		sfx.play("snap_turn", -12.0)
	snap_turned.emit(-direction * snap_turn_degrees)

func heal_player(amount: int) -> void:
	player_hp = clampi(player_hp + amount, 0, max_player_hp)
	_vignette_alpha = 0.0
	if sfx != null:
		sfx.play("heal", -8.0)
	player_healed.emit(player_hp)


## VR-Comfort-Safe Death Cutscene (identical across Meta Quest 3 HMD & Desktop POV):
## NEVER drops or tilts the camera (avoids VR motion sickness); instead drops held weapons,
## triggers pulsing deep crimson screen fade + trauma audio, and reveals the Flatline Retry overlay.
func start_death_cutscene() -> void:
	if is_dead_cutscene:
		return
	is_dead_cutscene = true
	watch_check_active = false
	trigger_lock_timer = 99.0
	_vignette_alpha = 0.36
	if left_hand != null and left_hand.held_object != null:
		_release_hand(left_hand)
	if right_hand != null and right_hand.held_object != null:
		_release_hand(right_hand)
	set_choreographer_override(true)
	if left_hand != null and left_hand.has_method("send_haptic"):
		left_hand.send_haptic(0.38, 0.25, 70.0)
	if right_hand != null and right_hand.has_method("send_haptic"):
		right_hand.send_haptic(0.38, 0.25, 70.0)
	if sfx != null:
		sfx.play("heavy_slam", -5.0, 0.75)


func reset_from_death() -> void:
	is_dead_cutscene = false
	player_hp = max_player_hp
	trigger_lock_timer = 0.0
	_vignette_alpha = 0.0
	_crouch_toggled = false
	_crouch_blend = 0.0
	_current_crouch_drop = 0.0
	_head_yaw = 0.0
	_head_pitch = -0.05
	if xr_camera != null:
		xr_camera.position = Vector3(0.0, standing_eye_height, 0.0)
		xr_camera.rotation = Vector3(-0.05, 0.0, 0.0)
	if _ellie_visual_root != null:
		_ellie_visual_root.position = Vector3.ZERO
		_ellie_visual_root.rotation_degrees = Vector3.ZERO
		_ellie_visual_root.scale = Vector3.ONE
	set_choreographer_override(false)

func _is_left_controlled() -> bool:
	var shift_held := Input.is_key_pressed(KEY_SHIFT)
	if sim_hand_mode == SimulatorHandMode.BOTH_MIRROR:
		return true
	if sim_hand_mode == SimulatorHandMode.LEFT_ONLY:
		return not shift_held
	return shift_held # In RIGHT_ONLY mode, holding Shift controls Left Hand!

func _is_right_controlled() -> bool:
	var shift_held := Input.is_key_pressed(KEY_SHIFT)
	if sim_hand_mode == SimulatorHandMode.BOTH_MIRROR:
		return true
	if sim_hand_mode == SimulatorHandMode.RIGHT_ONLY:
		return not shift_held
	return shift_held # In LEFT_ONLY mode, holding Shift controls Right Hand!

func _get_currently_controlled_hands() -> Array:
	var out: Array = []
	if _is_right_controlled():
		out.append(right_hand)
	if _is_left_controlled():
		out.append(left_hand)
	return out

func _unhandled_input(event: InputEvent) -> void:
	if is_openxr_active:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_looking = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed and not choreographer_override and not ui_hover_blocked:
			_adjust_active_hand_depth(-0.05)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed and not choreographer_override and not ui_hover_blocked:
			_adjust_active_hand_depth(0.05)

	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _rmb_looking:
			# Smooth 360-degree yaw + vertical pitch while holding RMB (visible mouse cursor stays usable!)
			var d_yaw := -mm.relative.x * 0.0044
			rotate_y(d_yaw)
			total_look_turn_rad += absf(d_yaw)
			_head_yaw = 0.0
			_head_pitch = clampf(_head_pitch - mm.relative.y * 0.0042, -1.22, 1.05)
		elif not choreographer_override and not ui_hover_blocked:
			if Input.is_key_pressed(KEY_ALT):
				_rotate_active_hand_from_mouse(mm.relative)
			else:
				_move_active_hand_from_mouse(mm.relative)

	elif event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_ESCAPE:
			# Keep ESC completely free (never hijacked) and ensure cursor stays visible!
			if mouse_captured:
				set_mouse_captured(false)
			return
		elif kc == KEY_Q:
			perform_snap_turn(-1.0)
		elif kc == KEY_E:
			perform_snap_turn(1.0)
		elif kc == KEY_TAB:
			cycle_hand_mode()
		elif kc == KEY_V and not choreographer_override:
			toggle_watch_check()
		elif kc == KEY_F and not choreographer_override:
			_toggle_grab_on_active_hands()
		elif kc == KEY_T and not choreographer_override:
			reset_hands_neutral()
		elif kc == KEY_SPACE and not choreographer_override:
			toggle_crouch()

func _adjust_active_hand_depth(dz: float) -> void:
	if _is_right_controlled():
		_right_target_pos.z = clampf(_right_target_pos.z + dz, -0.84, -0.14)
	if _is_left_controlled():
		watch_check_active = false
		_left_target_pos.z = clampf(_left_target_pos.z + dz, -0.84, -0.14)

func _move_active_hand_from_mouse(rel: Vector2) -> void:
	var dx := rel.x * 0.00155
	var dy := -rel.y * 0.00155
	var l_ctrl := _is_left_controlled()
	var r_ctrl := _is_right_controlled()

	if r_ctrl and not l_ctrl:
		_right_target_pos.x = clampf(_right_target_pos.x + dx, -0.45, 0.78)
		_right_target_pos.y = clampf(_right_target_pos.y + dy, 0.46, 1.78)
	elif l_ctrl and not r_ctrl:
		watch_check_active = false
		_left_target_pos.x = clampf(_left_target_pos.x + dx, -0.78, 0.45)
		_left_target_pos.y = clampf(_left_target_pos.y + dy, 0.46, 1.78)
	else:
		watch_check_active = false
		_right_target_pos.x = clampf(_right_target_pos.x + dx, 0.05, 0.78)
		_right_target_pos.y = clampf(_right_target_pos.y + dy, 0.46, 1.78)
		_left_target_pos.x = clampf(_left_target_pos.x + dx, -0.78, -0.05)
		_left_target_pos.y = _right_target_pos.y

func _rotate_active_hand_from_mouse(rel: Vector2) -> void:
	var d_roll := -rel.x * 0.35
	var d_pitch := -rel.y * 0.30
	if _is_right_controlled():
		_right_target_rot_deg.z = clampf(_right_target_rot_deg.z + d_roll, -155.0, 155.0)
		_right_target_rot_deg.x = clampf(_right_target_rot_deg.x + d_pitch, -80.0, 80.0)
	if _is_left_controlled():
		watch_check_active = false
		_left_target_rot_deg.z = clampf(_left_target_rot_deg.z + d_roll, -155.0, 155.0)
		_left_target_rot_deg.x = clampf(_left_target_rot_deg.x + d_pitch, -80.0, 80.0)

func _process(delta: float) -> void:
	if trigger_lock_timer > 0.0:
		trigger_lock_timer = maxf(0.0, trigger_lock_timer - delta)
	if _vignette_rect != null:
		if is_dead_cutscene:
			# Soft, eye-comfortable dark burgundy tint (never harsh neon red in VR headsets!)
			_vignette_alpha = lerpf(_vignette_alpha, 0.34, minf(1.0, delta * 2.5))
		else:
			_vignette_alpha = maxf(0.0, _vignette_alpha - delta * 0.95)
		_vignette_rect.color.a = _vignette_alpha

	if is_openxr_active:
		_current_crouch_drop = 0.0
		left_hand.shoulder_world_pos = to_global(Vector3(-0.22, 1.37, 0.04))
		right_hand.shoulder_world_pos = to_global(Vector3(0.22, 1.37, 0.04))
		_process_openxr_inputs(delta)
	elif not choreographer_override:
		# Smooth Desktop Crouch (hold Ctrl OR press Space to toggle crouch!)
		var want_crouch := _crouch_toggled or Input.is_key_pressed(KEY_CTRL)
		if want_crouch != is_crouching:
			is_crouching = want_crouch
			crouch_state_changed.emit(is_crouching)
		_crouch_blend = lerpf(_crouch_blend, 1.0 if want_crouch else 0.0, minf(1.0, delta * 11.0))
		_current_crouch_drop = (standing_eye_height - crouch_eye_height) * _crouch_blend

		# Update camera eye height, shoulders, belt holsters & Dr. Ellie 3D body crouch stance
		xr_camera.position.y = standing_eye_height - _current_crouch_drop
		xr_camera.rotation = xr_camera.rotation.lerp(Vector3(_head_pitch, _head_yaw, 0.0), minf(1.0, delta * 18.0))
		left_hand.shoulder_world_pos = to_global(Vector3(-0.22, 1.37 - _current_crouch_drop, 0.04))
		right_hand.shoulder_world_pos = to_global(Vector3(0.22, 1.37 - _current_crouch_drop, 0.04))
		if right_holster != null:
			right_holster.position.y = 0.92 - _current_crouch_drop * 0.65
		if left_ammo_pouch != null:
			left_ammo_pouch.position.y = 0.92 - _current_crouch_drop * 0.65
		if _ellie_visual_root != null:
			_ellie_visual_root.scale = Vector3(1.0 + 0.04 * _crouch_blend, 1.0 - 0.25 * _crouch_blend, 1.0 + 0.04 * _crouch_blend)
			_ellie_visual_root.rotation_degrees.x = 7.0 * _crouch_blend
	else:
		left_hand.shoulder_world_pos = to_global(Vector3(-0.22, 1.37, 0.04))
		right_hand.shoulder_world_pos = to_global(Vector3(0.22, 1.37, 0.04))

func _physics_process(delta: float) -> void:
	if not is_openxr_active and not choreographer_override:
		_process_desktop_simulator(delta)

	_update_hand_interactions(left_hand, delta)
	_update_hand_interactions(right_hand, delta)

func _process_openxr_inputs(_delta: float) -> void:
	var lt := left_controller.get_float("trigger")
	var lg := left_controller.get_float("grip")
	var rt := right_controller.get_float("trigger")
	var rg := right_controller.get_float("grip")

	left_hand.set_analog_inputs(lt, lg)
	right_hand.set_analog_inputs(rt, rg)

	_handle_grab_edge(left_hand, lg > 0.60, _xr_left_grip_down)
	_xr_left_grip_down = lg > 0.60
	_handle_grab_edge(right_hand, rg > 0.60, _xr_right_grip_down)
	_xr_right_grip_down = rg > 0.60

	_handle_trigger_edge(left_hand, lt > 0.60, _xr_left_trig_down)
	_xr_left_trig_down = lt > 0.60
	_handle_trigger_edge(right_hand, rt > 0.60, _xr_right_trig_down)
	_xr_right_trig_down = rt > 0.60

	var stick := right_controller.get_vector2("primary")
	if absf(stick.x) > 0.7 and _xr_snap_ready:
		perform_snap_turn(signf(stick.x))
		_xr_snap_ready = false
	elif absf(stick.x) < 0.25:
		_xr_snap_ready = true

func _process_desktop_simulator(delta: float) -> void:
	# Smooth keyboard 6-DOF hand adjustments (runs in _physics_process to eliminate 60Hz/90Hz beat jitter!)
	var roll_input := 0.0
	if Input.is_key_pressed(KEY_Z):
		roll_input += 1.0
	if Input.is_key_pressed(KEY_X):
		roll_input -= 1.0
	var pitch_input := 0.0
	if Input.is_key_pressed(KEY_W):
		_adjust_active_hand_depth(-delta * 0.75)
	if Input.is_key_pressed(KEY_S):
		_adjust_active_hand_depth(delta * 0.75)
	if Input.is_key_pressed(KEY_A):
		_move_active_hand_from_mouse(Vector2(-delta * 420.0, 0.0))
	if Input.is_key_pressed(KEY_D):
		_move_active_hand_from_mouse(Vector2(delta * 420.0, 0.0))
	if Input.is_key_pressed(KEY_UP):
		pitch_input += 1.0
	if Input.is_key_pressed(KEY_DOWN):
		pitch_input -= 1.0

	if absf(roll_input) > 0.01 or absf(pitch_input) > 0.01:
		var d_roll := roll_input * delta * 165.0
		var d_pitch := pitch_input * delta * 115.0
		if _is_right_controlled():
			_right_target_rot_deg.z = clampf(_right_target_rot_deg.z + d_roll, -155.0, 155.0)
			_right_target_rot_deg.x = clampf(_right_target_rot_deg.x + d_pitch, -80.0, 80.0)
		if _is_left_controlled():
			_left_target_rot_deg.z = clampf(_left_target_rot_deg.z - d_roll, -155.0, 155.0)
			_left_target_rot_deg.x = clampf(_left_target_rot_deg.x + d_pitch, -80.0, 80.0)

	var l_pos := _left_target_pos
	var l_rot := _left_target_rot_deg
	if watch_check_active:
		l_pos = Vector3(-0.08, 1.49, -0.34)
		l_rot = Vector3(26.0, 62.0, -36.0)

	# Natural biomechanical wrist yaw/pitch follow + 1:1 head-pitch & crouch aim tracking!
	var natural_r_yaw := clampf((_right_target_pos.x - 0.24) * -32.0, -28.0, 28.0)
	var natural_r_pitch := clampf((_right_target_pos.y - 1.24) * 56.0, -48.0, 34.0)
	var natural_l_yaw := clampf((l_pos.x + 0.24) * -32.0, -28.0, 28.0)
	var natural_l_pitch := clampf((l_pos.y - 1.24) * 56.0, -48.0, 34.0)

	# When looking down/up with RMB, hands & weapon track camera pitch 1:1 so aiming feels silky smooth!
	var pitch_follow_rad := _head_pitch * 0.92
	var pitch_y_shift := sin(_head_pitch) * 0.34

	var look_basis := Basis(Vector3.UP, _head_yaw)
	var desired_l_pos := look_basis * Vector3(l_pos.x, 0.0, l_pos.z)
	desired_l_pos.y = maxf(0.26, l_pos.y - _current_crouch_drop + pitch_y_shift)
	var desired_r_pos := look_basis * Vector3(_right_target_pos.x, 0.0, _right_target_pos.z)
	desired_r_pos.y = maxf(0.26, _right_target_pos.y - _current_crouch_drop + pitch_y_shift)

	var l_rot_rad := Vector3(
		deg_to_rad(l_rot.x + natural_l_pitch) + pitch_follow_rad,
		deg_to_rad(l_rot.y + natural_l_yaw) + _head_yaw,
		deg_to_rad(l_rot.z)
	)
	var r_rot_rad := Vector3(
		deg_to_rad(_right_target_rot_deg.x + natural_r_pitch) + pitch_follow_rad,
		deg_to_rad(_right_target_rot_deg.y + natural_r_yaw) + _head_yaw,
		deg_to_rad(_right_target_rot_deg.z)
	)

	# When checking watch [V]: lift left wrist directly in front of XRCamera3D so holographic status is razor-sharp!
	if left_hand != null:
		left_hand.watch_check_locked = watch_check_active
		if left_hand.diegetic_watch != null:
			left_hand.diegetic_watch.force_focused = watch_check_active
	if watch_check_active and xr_camera != null:
		var cam_xform := xr_camera.transform
		# Lift left wrist into clean upper-mid-left of viewport (100% ABOVE bottom HUD bar, zero overlap!)
		desired_l_pos = cam_xform * Vector3(-0.19, -0.02, -0.48)
		var watch_basis := cam_xform.basis * Basis.from_euler(Vector3(deg_to_rad(52.0), deg_to_rad(36.0), deg_to_rad(-28.0)))
		l_rot_rad = watch_basis.get_euler()

	var lerp_k := minf(1.0, delta * 24.0)
	left_controller.position = left_controller.position.lerp(desired_l_pos, lerp_k)
	right_controller.position = right_controller.position.lerp(desired_r_pos, lerp_k)
	left_controller.rotation = left_controller.rotation.lerp(l_rot_rad, lerp_k)
	right_controller.rotation = right_controller.rotation.lerp(r_rot_rad, lerp_k)

	var lmb := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and (mouse_captured or not ui_hover_blocked)
	var hold_grab := (Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) or Input.is_key_pressed(KEY_G)) and (mouse_captured or not ui_hover_blocked)

	if lmb or hold_grab:
		_manual_pose_override = -1

	var l_active := _is_left_controlled()
	var r_active := _is_right_controlled()

	if _manual_pose_override < 0:
		var l_trig := 1.0 if (lmb and l_active) else 0.0
		var r_trig := 1.0 if (lmb and r_active) else 0.0
		var l_grip := 1.0 if ((hold_grab and l_active) or left_hand.held_object != null) else 0.0
		var r_grip := 1.0 if ((hold_grab and r_active) or right_hand.held_object != null) else 0.0

		if watch_check_active and left_hand.held_object == null:
			left_hand.set_pose(HandScript.HandPose.WATCH_CHECK)
		else:
			left_hand.set_analog_inputs(l_trig, l_grip)
		right_hand.set_analog_inputs(r_trig, r_grip)

	if lmb != _prev_lmb:
		if l_active:
			_handle_trigger_edge(left_hand, lmb, _prev_lmb)
		if r_active:
			_handle_trigger_edge(right_hand, lmb, _prev_lmb)
		_prev_lmb = lmb

	if hold_grab != _prev_hold_grab:
		if l_active:
			_handle_grab_edge(left_hand, hold_grab, _prev_hold_grab)
		if r_active:
			_handle_grab_edge(right_hand, hold_grab, _prev_hold_grab)
		_prev_hold_grab = hold_grab

func _toggle_grab_on_active_hands() -> void:
	for h in _get_currently_controlled_hands():
		if h.held_object != null:
			_release_hand(h)
		else:
			_try_grab_hand(h)

func _handle_grab_edge(hand: Node3D, down: bool, was_down: bool) -> void:
	if down and not was_down:
		_try_grab_hand(hand)
	elif not down and was_down:
		_release_hand(hand)

func _handle_trigger_edge(hand: Node3D, down: bool, was_down: bool) -> void:
	if trigger_lock_timer > 0.0 and down:
		return
	if down and not was_down:
		if hand.held_object != null and hand.held_object.has_method("on_trigger_press"):
			hand.held_object.on_trigger_press(hand)
		else:
			var near: Node3D = hand.get_nearest_interactable()
			if near != null and near.has_method("on_trigger_press"):
				near.on_trigger_press(hand)
	elif not down and was_down:
		if hand.held_object != null and hand.held_object.has_method("on_trigger_release"):
			hand.held_object.on_trigger_release(hand)

func _try_grab_hand(hand: Node3D) -> void:
	if hand.held_object != null:
		return
	var target: Node3D = hand.get_nearest_interactable()
	# In Desktop captured-mouse mode, allow looking directly at a nearby gun/medkit/button (<= 2.2m) and pressing F!
	if target == null and not is_openxr_active and xr_camera != null:
		target = _raycast_interactable_from_camera(2.2)
	if target != null:
		if target.has_method("can_grab") and target.can_grab(hand):
			target.on_grab_start(hand)
			hand.send_haptic(0.45, 0.045, 130.0)
			if sfx != null:
				sfx.play("grab", -10.0)
		elif target.has_method("on_trigger_press"):
			target.on_trigger_press(hand)


func _raycast_interactable_from_camera(max_dist: float) -> Node3D:
	var space := get_world_3d().direct_space_state
	if space == null or xr_camera == null:
		return null
	var origin := xr_camera.global_position
	var fwd := -xr_camera.global_transform.basis.z.normalized()
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * max_dist, 2 | 8)
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var res := space.intersect_ray(q)
	if res.is_empty():
		return null
	var cur: Node = res["collider"]
	while cur != null:
		if cur.has_method("is_slek_interactable"):
			return cur as Node3D
		cur = cur.get_parent()
	return null

func _release_hand(hand: Node3D) -> void:
	if hand.held_object == null:
		return
	var obj: Node3D = hand.held_object
	if obj.has_method("on_grab_end"):
		obj.on_grab_end(hand)
	hand.send_haptic(0.22, 0.03, 95.0)
	if sfx != null:
		sfx.play("release", -11.0)

func _update_hand_interactions(hand: Node3D, delta: float) -> void:
	if hand.held_object != null:
		if hand.held_object.has_method("on_grab_update"):
			hand.held_object.on_grab_update(hand, delta)
		hand.hovered_object = hand.held_object
	else:
		var near: Node3D = hand.get_nearest_interactable()
		if near != hand.hovered_object:
			if hand.hovered_object != null and hand.hovered_object.has_method("on_hover_changed"):
				hand.hovered_object.on_hover_changed(false)
			hand.hovered_object = near
			if hand.hovered_object != null and hand.hovered_object.has_method("on_hover_changed"):
				hand.hovered_object.on_hover_changed(true)
