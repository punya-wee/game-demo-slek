extends XROrigin3D
class_name XRPlayerRig

const HandScript := preload("res://scripts/hand/articulated_hand.gd")

## Stationary VR Player Rig for Slek (Meta Quest 3 OpenXR + 6-DOF Quest 3 POV Desktop Simulator).
## Both hands are driven by Jolt Physics PD-Spring RigidBody3D units so the entire hand moves,
## rotates in 6-DOF, collides physically with the world/props, and delivers Quest 3 haptics.

signal snap_turned(angle_deg: float)
signal active_hand_mode_changed(mode_name: String)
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

var xr_camera: XRCamera3D
var left_controller: XRController3D
var right_controller: XRController3D
var left_hand: Node3D
var right_hand: Node3D

var body_visual: Node3D
var right_holster: Node3D
var left_ammo_pouch: Node3D
var sfx: Node

var is_openxr_active: bool = false
var choreographer_override: bool = false
var ui_hover_blocked: bool = false
var physics_hands_enabled: bool = true

var sim_hand_mode: SimulatorHandMode = SimulatorHandMode.RIGHT_ONLY
var watch_check_active: bool = false
var player_hp: int = 100
var max_player_hp: int = 100
var trigger_lock_timer: float = 0.0
var _vignette_rect: ColorRect
var _vignette_alpha: float = 0.0

# Desktop Meta Quest 3 POV Simulator state (local to XROrigin3D)
var _head_yaw: float = 0.0
var _head_pitch: float = -0.32
var _rmb_looking: bool = false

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
	_vignette_rect.color = Color(0.85, 0.08, 0.06, 0.0)
	layer.add_child(_vignette_rect)

## VR-safe combat damage & Mild Concussion handler:
## - Never locks HMD head rotation or applies harsh camera shake (prevents VR motion sickness!)
## - Brute Overhead Slam applies 50 HP + 0.5s gentle haptics + soft red vignette + 0.5s trigger lock.
func apply_player_damage(amount: float, effect_type: String = "claw", effect_duration: float = 0.0) -> void:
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
	body_visual.name = "DrEllieTorso"
	body_visual.position = Vector3(0.0, 0.0, 0.08)
	add_child(body_visual)

	var suit_mat := StandardMaterial3D.new()
	suit_mat.albedo_color = Color(0.86, 0.89, 0.93)
	suit_mat.roughness = 0.7

	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.18, 0.21, 0.27)
	dark_mat.roughness = 0.65

	var orange_mat := StandardMaterial3D.new()
	orange_mat.albedo_color = Color(0.95, 0.45, 0.14)
	orange_mat.roughness = 0.5

	var chest := MeshInstance3D.new()
	var chest_m := BoxMesh.new()
	chest_m.size = Vector3(0.36, 0.46, 0.20)
	chest.mesh = chest_m
	chest.position = Vector3(0.0, 1.18, 0.04)
	chest.material_override = suit_mat
	chest.layers = 2
	body_visual.add_child(chest)

	for s in [-1.0, 1.0]:
		var sh := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.075
		sm.height = 0.15
		sm.radial_segments = 8
		sm.rings = 6
		sh.mesh = sm
		sh.position = Vector3(s * 0.22, 1.37, 0.03)
		sh.material_override = orange_mat
		sh.layers = 2
		body_visual.add_child(sh)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.20, 0.22, 0.22)
	head.mesh = hm
	head.position = Vector3(0.0, 1.58, 0.02)
	head.material_override = suit_mat
	head.layers = 2
	body_visual.add_child(head)

	var visor := MeshInstance3D.new()
	var vm := BoxMesh.new()
	vm.size = Vector3(0.17, 0.08, 0.04)
	visor.mesh = vm
	visor.position = Vector3(0.0, 1.60, -0.095)
	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.10, 0.72, 0.92)
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(0.10, 0.72, 0.92)
	visor_mat.emission_energy_multiplier = 0.8
	visor.material_override = visor_mat
	visor.layers = 2
	body_visual.add_child(visor)

	var waist := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.15
	wm.bottom_radius = 0.17
	wm.height = 0.92
	wm.radial_segments = 10
	waist.mesh = wm
	waist.position = Vector3(0.0, 0.48, 0.04)
	waist.material_override = dark_mat
	waist.layers = 2
	body_visual.add_child(waist)

	# 1st-person VR camera only renders layer 1 (excludes own torso proxy on layer 2)
	xr_camera.cull_mask = 1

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
	_left_target_pos = Vector3(-0.24, 1.24, -0.40)
	_right_target_pos = Vector3(0.24, 1.24, -0.40)
	_left_target_rot_deg = Vector3(-6.0, 8.0, -22.0)
	_right_target_rot_deg = Vector3(-6.0, -8.0, 22.0)
	left_hand.set_pose(HandScript.HandPose.OPEN)
	right_hand.set_pose(HandScript.HandPose.OPEN)
	left_hand.teleport_physics_to_target()
	right_hand.teleport_physics_to_target()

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
	rotate_y(deg_to_rad(-direction * snap_turn_degrees))
	left_hand.teleport_physics_to_target()
	right_hand.teleport_physics_to_target()
	if sfx != null:
		sfx.play("snap_turn", -12.0)
	snap_turned.emit(-direction * snap_turn_degrees)

func heal_player(amount: int) -> void:
	player_hp = clampi(player_hp + amount, 0, 100)
	if sfx != null:
		sfx.play("heal", -8.0)
	player_healed.emit(player_hp)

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
			_head_yaw = clampf(_head_yaw - mm.relative.x * 0.0042, -1.55, 1.55)
			_head_pitch = clampf(_head_pitch - mm.relative.y * 0.0042, -1.10, 1.10)
		elif not choreographer_override and not ui_hover_blocked:
			if Input.is_key_pressed(KEY_ALT):
				_rotate_active_hand_from_mouse(mm.relative)
			else:
				_move_active_hand_from_mouse(mm.relative)

	elif event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		if kc == KEY_Q:
			perform_snap_turn(-1.0)
		elif kc == KEY_E:
			perform_snap_turn(1.0)
		elif kc == KEY_TAB:
			cycle_hand_mode()
		elif kc == KEY_V and not choreographer_override:
			toggle_watch_check()
		elif kc == KEY_F and not choreographer_override:
			_toggle_grab_on_active_hands()
		elif kc == KEY_R and not choreographer_override:
			reset_hands_neutral()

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
		_right_target_pos.y = clampf(_right_target_pos.y + dy, 0.78, 1.76)
	elif l_ctrl and not r_ctrl:
		watch_check_active = false
		_left_target_pos.x = clampf(_left_target_pos.x + dx, -0.78, 0.45)
		_left_target_pos.y = clampf(_left_target_pos.y + dy, 0.78, 1.76)
	else:
		watch_check_active = false
		_right_target_pos.x = clampf(_right_target_pos.x + dx, 0.05, 0.78)
		_right_target_pos.y = clampf(_right_target_pos.y + dy, 0.78, 1.76)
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
		_vignette_alpha = maxf(0.0, _vignette_alpha - delta * 0.95)
		_vignette_rect.color.a = _vignette_alpha

	left_hand.shoulder_world_pos = to_global(Vector3(-0.22, 1.37, 0.04))
	right_hand.shoulder_world_pos = to_global(Vector3(0.22, 1.37, 0.04))

	if is_openxr_active:
		_process_openxr_inputs(delta)
	elif not choreographer_override:
		# Smooth camera look in _process for ultra-responsive mouse look
		xr_camera.rotation = xr_camera.rotation.lerp(Vector3(_head_pitch, _head_yaw, 0.0), minf(1.0, delta * 18.0))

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

	# Natural biomechanical wrist yaw/pitch follow as hand reaches across the Quest 3 workspace
	var natural_r_yaw := clampf((_right_target_pos.x - 0.24) * -28.0, -24.0, 24.0)
	var natural_r_pitch := clampf((_right_target_pos.y - 1.24) * 24.0, -20.0, 20.0)
	var natural_l_yaw := clampf((l_pos.x + 0.24) * -28.0, -24.0, 24.0)
	var natural_l_pitch := clampf((l_pos.y - 1.24) * 24.0, -20.0, 20.0)

	var look_basis := Basis(Vector3.UP, _head_yaw * 0.65)
	var desired_l_pos := look_basis * Vector3(l_pos.x, 0.0, l_pos.z)
	desired_l_pos.y = l_pos.y
	var desired_r_pos := look_basis * Vector3(_right_target_pos.x, 0.0, _right_target_pos.z)
	desired_r_pos.y = _right_target_pos.y

	var lerp_k := minf(1.0, delta * 22.0)
	left_controller.position = left_controller.position.lerp(desired_l_pos, lerp_k)
	right_controller.position = right_controller.position.lerp(desired_r_pos, lerp_k)

	var l_rot_rad := Vector3(
		deg_to_rad(l_rot.x + (0.0 if watch_check_active else natural_l_pitch)),
		deg_to_rad(l_rot.y + (0.0 if watch_check_active else natural_l_yaw)) + _head_yaw * 0.65,
		deg_to_rad(l_rot.z)
	)
	var r_rot_rad := Vector3(
		deg_to_rad(_right_target_rot_deg.x + natural_r_pitch),
		deg_to_rad(_right_target_rot_deg.y + natural_r_yaw) + _head_yaw * 0.65,
		deg_to_rad(_right_target_rot_deg.z)
	)
	left_controller.rotation = left_controller.rotation.lerp(l_rot_rad, lerp_k)
	right_controller.rotation = right_controller.rotation.lerp(r_rot_rad, lerp_k)

	var lmb := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not ui_hover_blocked
	var hold_grab := (Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_G)) and not ui_hover_blocked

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
	if target != null and target.has_method("can_grab") and target.can_grab(hand):
		target.on_grab_start(hand)
		hand.send_haptic(0.45, 0.045, 130.0)
		if sfx != null:
			sfx.play("grab", -10.0)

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
