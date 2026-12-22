extends Node3D
class_name ArticulatedHand

const HandTrail3DScript := preload("res://scripts/hand/hand_trail_3d.gd")
const DiegeticWatchScript := preload("res://scripts/hand/diegetic_watch.gd")

## 6-DOF Jolt Physics-Driven Articulated VR Hand for Slek (Meta Quest 3 OpenXR + Desktop Quest 3 POV).
## Uses a critically-damped PD Spring-Damper RigidBody3D so the entire hand physically collides with
## desks, walls, buttons, and physics props (with ghost offset indicator & Quest 3 haptics).

enum HandPose {
	OPEN,
	POINT,
	PINCH,
	GRIP,
	TRIGGER,
	THUMBS_UP,
	WATCH_CHECK,
}

const POSE_NAMES_TH := {
	HandPose.OPEN: "แบมือ (Open Palm)",
	HandPose.POINT: "ชี้นิ้ว (Index Point)",
	HandPose.PINCH: "จีบนิ้ว (Precision Pinch)",
	HandPose.GRIP: "กำมือจับ (Power Grip)",
	HandPose.TRIGGER: "จับปืน/เหนี่ยวไก (Trigger)",
	HandPose.THUMBS_UP: "ยกนิ้วโป้ง (Thumbs Up)",
	HandPose.WATCH_CHECK: "ยกข้อมือดูนาฬิกา (Watch)",
}

@export var is_right_hand: bool = true
@export var hand_accent_color: Color = Color(1.0, 0.56, 0.18)

# Velocity-Servo Physics parameters (unconditionally stable regardless of small hand inertia!)
@export var physics_enabled: bool = true
@export var hand_mass: float = 1.6
@export var servo_linear_gain: float = 0.42
@export var max_linear_speed: float = 6.5
@export var servo_angular_gain: float = 0.38
@export var max_angular_speed: float = 14.0
@export var max_snap_distance: float = 0.45

# Finger curl targets & current values: [thumb, index, middle, ring, pinky] in 0.0..1.0
var target_curls: Array[float] = [0.1, 0.1, 0.12, 0.14, 0.16]
var current_curls: Array[float] = [0.1, 0.1, 0.12, 0.14, 0.16]
var current_pose: HandPose = HandPose.OPEN

# Analog VR inputs (0..1)
var trigger_value: float = 0.0
var grip_value: float = 0.0

# Procedural recoil offset (applied to visual wrist root when shooting)
var recoil_pos_offset: Vector3 = Vector3.ZERO
var recoil_pitch_rad: float = 0.0

# Shoulder anchor (in world space, set by player rig for natural forearm orientation)
var shoulder_world_pos: Vector3 = Vector3(0.25, 1.38, 0.0)
var xr_controller_ref: XRController3D = null
var sfx: Node = null

# Real-time kinematic & physics telemetry
var linear_velocity: Vector3 = Vector3.ZERO
var angular_velocity_deg: Vector3 = Vector3.ZERO
var speed_mps: float = 0.0
var wrist_roll_speed_dps: float = 0.0
var contact_force_n: float = 0.0
var is_physically_colliding: bool = false
var physics_separation_m: float = 0.0
var detected_movement_pattern: String = "นิ่งพร้อมใช้งาน (Idle)"

# Core nodes
var physics_body: RigidBody3D
var visual_root: Node3D
var forearm_pivot: Node3D
var palm_anchor: Node3D
var grab_point: Marker3D
var index_tip_marker: Marker3D
var thumb_tip_marker: Marker3D
var grab_area: Area3D
var trail: Node3D
var diegetic_watch: Node3D

# Held & hovered interactables
var held_object: Node3D = null
var hovered_object: Node3D = null

# Internal collision & ghost visual refs
var _finger_joints: Array = []
var _thumb_base: Node3D
var _tip_glow_mat: StandardMaterial3D
var _finger_collider: CollisionShape3D
var _ghost_mesh: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _prev_world_pos: Vector3 = Vector3.ZERO
var _prev_basis: Basis = Basis.IDENTITY
var _has_prev: bool = false
var _recoil_timer: float = 0.0
var _was_colliding: bool = false
var _haptic_cooldown: float = 0.0
var watch_check_locked: bool = false

func _ready() -> void:
	_build_physics_body()
	_build_hand_geometry()
	_build_ghost_indicator()
	_build_grab_detector()

	trail = HandTrail3DScript.new()
	trail.trail_color = hand_accent_color
	add_child(trail)

	if not is_right_hand:
		diegetic_watch = DiegeticWatchScript.new()
		diegetic_watch.position = Vector3(0.0, 0.0, 0.105)
		forearm_pivot.add_child(diegetic_watch)

	call_deferred("teleport_physics_to_target")

func _build_physics_body() -> void:
	physics_body = RigidBody3D.new()
	physics_body.name = "PhysicsHandBody"
	physics_body.top_level = true
	physics_body.mass = hand_mass
	physics_body.gravity_scale = 0.0
	physics_body.linear_damp = 0.0
	physics_body.angular_damp = 0.0
	physics_body.continuous_cd = true
	physics_body.can_sleep = false
	physics_body.contact_monitor = true
	physics_body.max_contacts_reported = 6
	physics_body.collision_layer = 4 # Layer 3: PhysicsHands
	physics_body.collision_mask = 1 | 8 # Collides with WorldStatic (1) + PhysicsProps (8)

	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.75
	pmat.bounce = 0.06
	physics_body.physics_material_override = pmat
	add_child(physics_body)

	# Palm solid collider
	var palm_col := CollisionShape3D.new()
	var palm_box := BoxShape3D.new()
	palm_box.size = Vector3(0.088, 0.032, 0.098)
	palm_col.shape = palm_box
	palm_col.position = Vector3(0.0, 0.0, -0.008)
	physics_body.add_child(palm_col)

	# Dynamic finger volume collider (adapts between flat open palm, fist grip, and index poke!)
	_finger_collider = CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(0.080, 0.026, 0.078)
	_finger_collider.shape = fbox
	_finger_collider.position = Vector3(0.0, 0.0, -0.090)
	physics_body.add_child(_finger_collider)

func _build_ghost_indicator() -> void:
	# Translucent controller-position ghost shown whenever a solid desk/wall blocks the physics hand
	_ghost_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.086, 0.024, 0.13)
	_ghost_mesh.mesh = bm
	_ghost_mesh.position = Vector3(0.0, 0.0, -0.03)
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.albedo_color = Color(hand_accent_color.r, hand_accent_color.g, hand_accent_color.b, 0.0)
	_ghost_mesh.material_override = _ghost_mat
	_ghost_mesh.visible = false
	add_child(_ghost_mesh)

func _build_hand_geometry() -> void:
	var side := 1.0 if is_right_hand else -1.0

	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	physics_body.add_child(visual_root)

	# Materials styled cleanly after Dr. Ellie (white scientist lab coat sleeve + natural skin + subtle bandage/tech cuff!)
	var suit_mat := StandardMaterial3D.new()
	suit_mat.albedo_color = Color(0.86, 0.69, 0.59) # Dr. Ellie natural skin tone on articulated hand/fingers
	suit_mat.roughness = 0.68

	var sleeve_mat := StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.90, 0.92, 0.95) # Crisp white Dr. Ellie research lab coat sleeve
	sleeve_mat.roughness = 0.72

	var palm_pad_mat := StandardMaterial3D.new()
	palm_pad_mat.albedo_color = Color(0.80, 0.76, 0.68) if is_right_hand else Color(0.82, 0.65, 0.55) # Bandage wrap on right palm / skin on left
	palm_pad_mat.roughness = 0.78

	var joint_mat := StandardMaterial3D.new()
	joint_mat.albedo_color = Color(0.76, 0.58, 0.49)
	joint_mat.roughness = 0.72
	joint_mat.metallic = 0.0

	var accent_mat := StandardMaterial3D.new()
	accent_mat.albedo_color = Color(0.18, 0.22, 0.28)
	accent_mat.metallic = 0.45
	accent_mat.roughness = 0.40
	if not is_right_hand:
		accent_mat.emission_enabled = true
		accent_mat.emission = Color(0.14, 0.78, 0.96)
		accent_mat.emission_energy_multiplier = 0.35

	_tip_glow_mat = StandardMaterial3D.new()
	_tip_glow_mat.albedo_color = Color(0.88, 0.72, 0.62)
	_tip_glow_mat.roughness = 0.64

	# Forearm segment (Dr. Ellie white lab coat sleeve + high-tech titanium cuff)
	forearm_pivot = Node3D.new()
	forearm_pivot.name = "ForearmPivot"
	forearm_pivot.position = Vector3(0.0, 0.0, 0.045)
	visual_root.add_child(forearm_pivot)

	var wrist_ring := MeshInstance3D.new()
	var wrist_cyl := CylinderMesh.new()
	wrist_cyl.top_radius = 0.034
	wrist_cyl.bottom_radius = 0.037
	wrist_cyl.height = 0.032
	wrist_cyl.radial_segments = 10
	wrist_ring.mesh = wrist_cyl
	wrist_ring.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	wrist_ring.position = Vector3(0.0, 0.0, 0.016)
	wrist_ring.material_override = accent_mat
	forearm_pivot.add_child(wrist_ring)

	var forearm_mesh := MeshInstance3D.new()
	var arm_cyl := CylinderMesh.new()
	arm_cyl.top_radius = 0.038
	arm_cyl.bottom_radius = 0.048
	arm_cyl.height = 0.26
	arm_cyl.radial_segments = 10
	forearm_mesh.mesh = arm_cyl
	forearm_mesh.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	forearm_mesh.position = Vector3(0.0, 0.0, 0.16)
	forearm_mesh.material_override = sleeve_mat
	forearm_pivot.add_child(forearm_mesh)

	var elbow_cap := MeshInstance3D.new()
	var elbow_sphere := SphereMesh.new()
	elbow_sphere.radius = 0.046
	elbow_sphere.height = 0.092
	elbow_sphere.radial_segments = 8
	elbow_sphere.rings = 6
	elbow_cap.mesh = elbow_sphere
	elbow_cap.position = Vector3(0.0, 0.0, 0.29)
	elbow_cap.material_override = joint_mat
	forearm_pivot.add_child(elbow_cap)

	# Palm anchor
	palm_anchor = Node3D.new()
	palm_anchor.name = "PalmAnchor"
	visual_root.add_child(palm_anchor)

	var palm_box := MeshInstance3D.new()
	var pb := BoxMesh.new()
	pb.size = Vector3(0.086, 0.026, 0.094)
	palm_box.mesh = pb
	palm_box.position = Vector3(0.0, 0.0, -0.008)
	palm_box.material_override = suit_mat
	palm_anchor.add_child(palm_box)

	var grip_pad := MeshInstance3D.new()
	var gp := BoxMesh.new()
	gp.size = Vector3(0.076, 0.008, 0.076)
	grip_pad.mesh = gp
	grip_pad.position = Vector3(0.0, -0.013, -0.010)
	grip_pad.material_override = palm_pad_mat
	palm_anchor.add_child(grip_pad)

	var dorsal_stripe := MeshInstance3D.new()
	var ds := BoxMesh.new()
	ds.size = Vector3(0.024, 0.006, 0.062)
	dorsal_stripe.mesh = ds
	dorsal_stripe.position = Vector3(0.0, 0.014, -0.006)
	dorsal_stripe.material_override = accent_mat
	palm_anchor.add_child(dorsal_stripe)

	grab_point = Marker3D.new()
	grab_point.name = "GrabPoint"
	grab_point.position = Vector3(0.0, -0.034, -0.042)
	palm_anchor.add_child(grab_point)

	# Build 5 articulated fingers: 0=Thumb, 1=Index, 2=Middle, 3=Ring, 4=Pinky
	_finger_joints.clear()

	_thumb_base = Node3D.new()
	_thumb_base.name = "ThumbBase"
	_thumb_base.position = Vector3(-side * 0.044, -0.004, 0.006)
	_thumb_base.rotation_degrees = Vector3(-8.0, side * 38.0, side * 32.0)
	palm_anchor.add_child(_thumb_base)

	var thumb_chain: Array[Node3D] = []
	var t_parent: Node3D = _thumb_base
	var thumb_lens := [0.034, 0.028]
	var thumb_rads := [0.0115, 0.0095]
	for seg_i in thumb_lens.size():
		var pivot := Node3D.new()
		pivot.position = Vector3(0.0, 0.0, -thumb_lens[seg_i - 1]) if seg_i > 0 else Vector3.ZERO
		t_parent.add_child(pivot)
		_add_phalanx_mesh(pivot, thumb_lens[seg_i], thumb_rads[seg_i], suit_mat, joint_mat, seg_i == thumb_lens.size() - 1)
		thumb_chain.append(pivot)
		t_parent = pivot

	thumb_tip_marker = Marker3D.new()
	thumb_tip_marker.position = Vector3(0.0, 0.0, -thumb_lens.back())
	t_parent.add_child(thumb_tip_marker)
	_finger_joints.append(thumb_chain)

	var finger_configs := [
		{"name": "Index", "x": -side * 0.031, "z": -0.055, "lens": [0.034, 0.025, 0.020], "rad": 0.0092},
		{"name": "Middle", "x": -side * 0.010, "z": -0.058, "lens": [0.038, 0.028, 0.022], "rad": 0.0095},
		{"name": "Ring", "x": side * 0.011, "z": -0.055, "lens": [0.035, 0.025, 0.020], "rad": 0.0088},
		{"name": "Pinky", "x": side * 0.032, "z": -0.050, "lens": [0.027, 0.020, 0.017], "rad": 0.0078},
	]

	for f_idx in finger_configs.size():
		var cfg: Dictionary = finger_configs[f_idx]
		var chain: Array[Node3D] = []
		var parent_node: Node3D = palm_anchor
		var lens: Array = cfg["lens"]
		var base_rad: float = cfg["rad"]
		for seg_i in lens.size():
			var pivot := Node3D.new()
			pivot.name = "%s_J%d" % [cfg["name"], seg_i]
			if seg_i == 0:
				pivot.position = Vector3(cfg["x"], 0.001, cfg["z"])
			else:
				pivot.position = Vector3(0.0, 0.0, -float(lens[seg_i - 1]))
			parent_node.add_child(pivot)
			var seg_rad := base_rad * (1.0 - float(seg_i) * 0.13)
			var is_index_tip := (f_idx == 0 and seg_i == lens.size() - 1)
			_add_phalanx_mesh(pivot, float(lens[seg_i]), seg_rad, suit_mat, joint_mat, is_index_tip)
			chain.append(pivot)
			parent_node = pivot
		if f_idx == 0:
			index_tip_marker = Marker3D.new()
			index_tip_marker.name = "IndexTipMarker"
			index_tip_marker.position = Vector3(0.0, 0.0, -float(lens.back()))
			parent_node.add_child(index_tip_marker)
		_finger_joints.append(chain)

func _add_phalanx_mesh(pivot: Node3D, length: float, radius: float, seg_mat: Material, joint_mat: Material, add_tip_dot: bool) -> void:
	var kn := MeshInstance3D.new()
	var ks := SphereMesh.new()
	ks.radius = radius * 1.05
	ks.height = radius * 2.1
	ks.radial_segments = 8
	ks.rings = 5
	kn.mesh = ks
	kn.material_override = joint_mat
	pivot.add_child(kn)

	var bone := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(radius * 1.85, radius * 1.75, length)
	bone.mesh = bm
	bone.position = Vector3(0.0, 0.0, -length * 0.5)
	bone.material_override = seg_mat
	pivot.add_child(bone)

	if add_tip_dot:
		var dot := MeshInstance3D.new()
		var ds := SphereMesh.new()
		ds.radius = radius * 0.92
		ds.height = radius * 1.84
		ds.radial_segments = 8
		ds.rings = 5
		dot.mesh = ds
		dot.position = Vector3(0.0, 0.0, -length)
		dot.material_override = _tip_glow_mat
		pivot.add_child(dot)

func _build_grab_detector() -> void:
	grab_area = Area3D.new()
	grab_area.name = "GrabArea"
	grab_area.collision_layer = 0
	grab_area.collision_mask = 2 | 8 # Interactables (2) + PhysicsProps (8)
	grab_area.monitoring = true
	grab_area.monitorable = false
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.125
	shape.shape = sphere
	shape.position = Vector3(0.0, -0.02, -0.045)
	grab_area.add_child(shape)
	palm_anchor.add_child(grab_area)

func set_physics_mode(enabled: bool) -> void:
	physics_enabled = enabled
	if physics_body != null:
		physics_body.freeze = not enabled
		physics_body.linear_velocity = Vector3.ZERO
		physics_body.angular_velocity = Vector3.ZERO
		if not enabled:
			physics_body.global_transform = global_transform
			if _ghost_mesh != null:
				_ghost_mesh.visible = false
		else:
			teleport_physics_to_target()

func teleport_physics_to_target() -> void:
	if physics_body == null:
		return
	physics_body.global_transform = global_transform
	physics_body.linear_velocity = Vector3.ZERO
	physics_body.angular_velocity = Vector3.ZERO
	physics_body.reset_physics_interpolation()

func set_collision_exception_for(body: PhysicsBody3D, ignore: bool) -> void:
	if physics_body == null or body == null:
		return
	if ignore:
		physics_body.add_collision_exception_with(body)
	else:
		physics_body.remove_collision_exception_with(body)

func send_haptic(amplitude: float = 0.4, duration: float = 0.045, frequency: float = 120.0) -> void:
	if xr_controller_ref != null and xr_controller_ref.get_is_active():
		xr_controller_ref.trigger_haptic_pulse("haptic", frequency, clampf(amplitude, 0.0, 1.0), duration, 0.0)

func _physics_process(delta: float) -> void:
	if physics_body == null:
		return
	if _haptic_cooldown > 0.0:
		_haptic_cooldown = maxf(0.0, _haptic_cooldown - delta)

	if not physics_enabled:
		physics_body.global_transform = global_transform
		contact_force_n = 0.0
		is_physically_colliding = false
		physics_separation_m = 0.0
		return

	# Adapt finger collider box dynamically to current pose (Open / Point / Fist)
	_update_finger_collider_shape()

	var target_xform := global_transform
	var cur_xform := physics_body.global_transform
	var pos_err := target_xform.origin - cur_xform.origin
	physics_separation_m = pos_err.length()

	# Safety teleport if controller jumped or got too far behind a solid wall
	if physics_separation_m > max_snap_distance:
		teleport_physics_to_target()
		contact_force_n = 0.0
		return

	# Unconditionally stable velocity-based 6-DOF Jolt servo (zero angular oscillation!)
	var dt := maxf(delta, 0.004)
	var desired_lin_vel := Vector3.ZERO
	if physics_separation_m > 0.0005:
		desired_lin_vel = ((pos_err / dt) * servo_linear_gain).limit_length(max_linear_speed)
	physics_body.linear_velocity = physics_body.linear_velocity.lerp(desired_lin_vel, 0.55)

	# Shortest-arc Quaternion Angular Velocity Servo (immune to tiny hand moment of inertia)
	var target_q := target_xform.basis.orthonormalized().get_rotation_quaternion()
	var cur_q := cur_xform.basis.orthonormalized().get_rotation_quaternion()
	var err_q := target_q * cur_q.inverse()
	if err_q.w < 0.0:
		err_q = -err_q
	var angle := err_q.get_angle()
	var desired_ang_vel := Vector3.ZERO
	if angle > 0.0025:
		var axis := err_q.get_axis()
		if axis.length_squared() > 0.0001:
			desired_ang_vel = (axis.normalized() * (angle / dt) * servo_angular_gain).limit_length(max_angular_speed)
	physics_body.angular_velocity = physics_body.angular_velocity.lerp(desired_ang_vel, 0.50)

	# Contact telemetry (estimated contact force from spring compression + real Jolt contact monitor)
	is_physically_colliding = physics_body.get_contact_count() > 0
	contact_force_n = clampf(physics_separation_m * 520.0, 0.0, 120.0) if is_physically_colliding else 0.0

	if is_physically_colliding and not _was_colliding and _haptic_cooldown <= 0.0:
		var impact := clampf(speed_mps * 0.45, 0.15, 0.85)
		send_haptic(impact, 0.04, 140.0)
		if sfx != null and speed_mps > 0.25:
			sfx.play("dial_tick", -16.0 + impact * 6.0, 0.65)
		_haptic_cooldown = 0.14
	_was_colliding = is_physically_colliding

	# Show translucent ghost hand when blocked by solid geometry
	if _ghost_mesh != null:
		var show_ghost := physics_separation_m > 0.048
		_ghost_mesh.visible = show_ghost
		if show_ghost:
			var a := clampf((physics_separation_m - 0.048) * 3.5, 0.08, 0.42)
			_ghost_mat.albedo_color = Color(hand_accent_color.r, hand_accent_color.g, hand_accent_color.b, a)

func _update_finger_collider_shape() -> void:
	if _finger_collider == null:
		return
	var bs := _finger_collider.shape as BoxShape3D
	if bs == null:
		return
	var side := 1.0 if is_right_hand else -1.0
	if current_pose == HandPose.POINT:
		bs.size = Vector3(0.024, 0.024, 0.082)
		_finger_collider.position = Vector3(-side * 0.031, 0.0, -0.095)
	elif current_pose == HandPose.GRIP or current_pose == HandPose.TRIGGER:
		bs.size = Vector3(0.080, 0.044, 0.034)
		_finger_collider.position = Vector3(0.0, -0.015, -0.068)
	else:
		bs.size = Vector3(0.082, 0.024, 0.078)
		_finger_collider.position = Vector3(0.0, 0.0, -0.092)

func _process(delta: float) -> void:
	var dt := maxf(delta, 0.0001)

	recoil_pos_offset = recoil_pos_offset.lerp(Vector3.ZERO, minf(1.0, dt * 13.0))
	recoil_pitch_rad = lerpf(recoil_pitch_rad, 0.0, minf(1.0, dt * 13.0))
	if _recoil_timer > 0.0:
		_recoil_timer = maxf(0.0, _recoil_timer - dt)

	visual_root.position = recoil_pos_offset
	visual_root.rotation = Vector3(recoil_pitch_rad, 0.0, 0.0)

	for f_idx in 5:
		current_curls[f_idx] = lerpf(current_curls[f_idx], target_curls[f_idx], minf(1.0, dt * 18.0))
	_apply_finger_kinematics()
	_update_forearm_alignment(dt)
	_update_kinematics(dt)

	if trail != null and index_tip_marker != null:
		trail.push_sample(dt, palm_anchor.global_position, index_tip_marker.global_position, linear_velocity)

func _apply_finger_kinematics() -> void:
	var side := 1.0 if is_right_hand else -1.0

	var thumb_c := current_curls[0]
	var thumb_chain: Array = _finger_joints[0]
	_thumb_base.rotation_degrees = Vector3(
		lerpf(-6.0, -28.0, thumb_c),
		side * lerpf(42.0, 12.0, thumb_c),
		side * lerpf(28.0, 56.0, thumb_c)
	)
	(thumb_chain[0] as Node3D).rotation = Vector3(-deg_to_rad(lerpf(5.0, 42.0, thumb_c)), 0.0, 0.0)
	(thumb_chain[1] as Node3D).rotation = Vector3(-deg_to_rad(lerpf(5.0, 58.0, thumb_c)), 0.0, 0.0)

	for f_idx in range(1, 5):
		var c := current_curls[f_idx]
		var chain: Array = _finger_joints[f_idx]
		(chain[0] as Node3D).rotation = Vector3(-deg_to_rad(lerpf(6.0, 82.0, c)), 0.0, 0.0)
		(chain[1] as Node3D).rotation = Vector3(-deg_to_rad(lerpf(8.0, 96.0, c)), 0.0, 0.0)
		(chain[2] as Node3D).rotation = Vector3(-deg_to_rad(lerpf(5.0, 68.0, c)), 0.0, 0.0)

func _update_forearm_alignment(dt: float = 0.016) -> void:
	if watch_check_locked:
		forearm_pivot.rotation = forearm_pivot.rotation.lerp(Vector3.ZERO, minf(1.0, dt * 18.0))
		return
	var wrist_world := forearm_pivot.global_position
	var to_shoulder := shoulder_world_pos - wrist_world
	if to_shoulder.length_squared() < 0.01:
		return
	var local_dir := visual_root.global_transform.basis.inverse() * to_shoulder.normalized()
	var blended := Vector3(
		clampf(local_dir.x * 0.42, -0.52, 0.52),
		clampf(local_dir.y * 0.42, -0.52, 0.52),
		maxf(0.50, local_dir.z)
	).normalized()
	var yaw := atan2(blended.x, blended.z)
	var pitch := -asin(clampf(blended.y, -0.78, 0.78))
	var target_rot := Vector3(pitch, yaw, 0.0)
	forearm_pivot.rotation = forearm_pivot.rotation.lerp(target_rot, minf(1.0, dt * 16.0))

func _update_kinematics(dt: float) -> void:
	var cur_pos := palm_anchor.global_position
	var cur_basis := visual_root.global_transform.basis.orthonormalized()

	if not _has_prev:
		_prev_world_pos = cur_pos
		_prev_basis = cur_basis
		_has_prev = true
		return

	var inst_vel := (cur_pos - _prev_world_pos) / dt
	linear_velocity = linear_velocity.lerp(inst_vel, 0.28)
	speed_mps = linear_velocity.length()

	var delta_basis := _prev_basis.inverse() * cur_basis
	var delta_euler := delta_basis.get_euler()
	var inst_ang_deg := Vector3(
		rad_to_deg(delta_euler.x) / dt,
		rad_to_deg(delta_euler.y) / dt,
		rad_to_deg(delta_euler.z) / dt
	)
	angular_velocity_deg = angular_velocity_deg.lerp(inst_ang_deg, 0.28)
	wrist_roll_speed_dps = absf(angular_velocity_deg.z)

	_prev_world_pos = cur_pos
	_prev_basis = cur_basis

	if _recoil_timer > 0.0:
		detected_movement_pattern = "แรงถีบปืน (Recoil Kick)"
	elif is_physically_colliding and contact_force_n > 8.0:
		detected_movement_pattern = "ปะทะ/ผลักวัตถุ (Physics Contact)"
	elif diegetic_watch != null and diegetic_watch.is_focused():
		detected_movement_pattern = "พลิกข้อมือดูนาฬิกา (Wrist Glance)"
	elif wrist_roll_speed_dps > 65.0 and speed_mps < 0.35:
		detected_movement_pattern = "หมุนบิดข้อมือ (Wrist Twist)"
	elif speed_mps < 0.06 and angular_velocity_deg.length() < 18.0:
		detected_movement_pattern = "นิ่งพร้อมใช้งาน (Idle / Hold)"
	else:
		var local_v := cur_basis.inverse() * linear_velocity
		var abs_x := absf(local_v.x)
		var abs_y := absf(local_v.y)
		var abs_z := absf(local_v.z)
		if current_pose == HandPose.POINT and abs_z > abs_x * 1.2:
			detected_movement_pattern = "จิ้ม/กดแนวตรง (Linear Poke)"
		elif abs_z > maxf(abs_x, abs_y) * 1.15:
			detected_movement_pattern = "เอื้อม/ดึงแนวลึก (Reach / Pull)"
		elif abs_y > maxf(abs_x, abs_z) * 1.15:
			detected_movement_pattern = "ยก/ลดระดับแนวดิ่ง (Vertical Arc)"
		elif angular_velocity_deg.length() > 75.0:
			detected_movement_pattern = "กวาดเล็ง/โค้งหมุน (Arc Sweep)"
		else:
			detected_movement_pattern = "เคลื่อนย้ายแนวระนาบ (Lateral Sweep)"

func set_pose(pose: HandPose) -> void:
	current_pose = pose
	match pose:
		HandPose.OPEN:
			target_curls = [0.06, 0.06, 0.08, 0.10, 0.12]
		HandPose.POINT:
			target_curls = [0.68, 0.04, 0.92, 0.95, 0.96]
		HandPose.PINCH:
			target_curls = [0.62, 0.64, 0.25, 0.32, 0.38]
		HandPose.GRIP:
			target_curls = [0.85, 0.94, 0.96, 0.96, 0.95]
		HandPose.TRIGGER:
			target_curls = [0.72, lerpf(0.28, 0.88, trigger_value), 0.94, 0.96, 0.96]
		HandPose.THUMBS_UP:
			target_curls = [0.02, 0.94, 0.96, 0.96, 0.96]
		HandPose.WATCH_CHECK:
			target_curls = [0.22, 0.25, 0.32, 0.38, 0.42]

func set_analog_inputs(trigger: float, grip: float) -> void:
	trigger_value = clampf(trigger, 0.0, 1.0)
	grip_value = clampf(grip, 0.0, 1.0)
	if held_object != null and held_object.has_method("get_preferred_hand_pose"):
		var pref: int = held_object.get_preferred_hand_pose()
		set_pose(pref as HandPose)
		if pref == HandPose.TRIGGER:
			target_curls[1] = lerpf(0.26, 0.90, trigger_value)
		return
	if grip_value > 0.55 and trigger_value < 0.2:
		set_pose(HandPose.GRIP)
	elif trigger_value > 0.5 and grip_value > 0.35:
		set_pose(HandPose.PINCH)
	elif trigger_value > 0.45:
		set_pose(HandPose.POINT)
	else:
		current_pose = HandPose.OPEN if grip_value < 0.25 and trigger_value < 0.25 else HandPose.GRIP
		target_curls = [
			lerpf(0.08, 0.78, maxf(grip_value, trigger_value * 0.5)),
			lerpf(0.06, 0.88, maxf(trigger_value, grip_value)),
			lerpf(0.08, 0.95, grip_value),
			lerpf(0.10, 0.95, grip_value),
			lerpf(0.12, 0.95, grip_value),
		]

func apply_recoil(kick_pitch_deg: float = 16.0, kick_back_m: float = 0.045) -> void:
	recoil_pitch_rad = deg_to_rad(kick_pitch_deg * 0.72)
	recoil_pos_offset = Vector3(0.0, 0.012, kick_back_m * 0.78)
	_recoil_timer = 0.24
	send_haptic(0.82, 0.075, 155.0)
	if physics_enabled and physics_body != null:
		var back_dir := physics_body.global_transform.basis.z
		physics_body.apply_central_impulse(back_dir * 0.38 + Vector3.UP * 0.16)

func get_pose_name_th() -> String:
	return POSE_NAMES_TH.get(current_pose, "กำหนดเอง (Custom)")

func get_wrist_euler_deg() -> Vector3:
	var basis_src := physics_body.global_transform.basis if physics_body != null else global_transform.basis
	var e := basis_src.get_euler()
	return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))

func get_nearest_interactable() -> Node3D:
	if grab_area == null:
		return null
	var best: Node3D = null
	var best_dist := INF
	var origin := grab_point.global_position
	for body in grab_area.get_overlapping_bodies():
		if body == physics_body:
			continue
		var candidate := _find_interactable_owner(body)
		if candidate != null:
			var d := origin.distance_to(candidate.global_position)
			if d < best_dist:
				best_dist = d
				best = candidate
	for area in grab_area.get_overlapping_areas():
		var candidate := _find_interactable_owner(area)
		if candidate != null:
			var d := origin.distance_to(candidate.global_position)
			if d < best_dist:
				best_dist = d
				best = candidate
	return best

func _find_interactable_owner(node: Node) -> Node3D:
	var cur := node
	while cur != null:
		if cur.has_method("is_slek_interactable"):
			return cur as Node3D
		cur = cur.get_parent()
	return null
