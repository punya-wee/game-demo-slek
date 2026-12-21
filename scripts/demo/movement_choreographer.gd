extends Node3D
class_name MovementChoreographer

const HandScript := preload("res://scripts/hand/articulated_hand.gd")

## Automated 8-Pattern VR Hand Movement Demonstration Engine for Slek.
## Smoothly drives Left & Right ArticulatedHands, finger poses, and Slek interactables
## so users & advisors can clearly observe every movement pattern from any camera angle
## and at any playback speed (0.25x, 0.5x, 1.0x).

signal pattern_changed(pattern_id: int, title_th: String, description_th: String, slek_usage_th: String)

const PATTERNS := {
	0: {
		"title": "โหมดสวมแว่น Meta Quest 3 / ฟิสิกส์มือจริง (Live 6-DOF Physics)",
		"short": "Quest 3 ฟิสิกส์จริง",
		"desc": "ขยับเมาส์=ขยับมือทั้งก้อน | Shift ค้าง=สลับคุมมือซ้าย | Alt ค้าง=หมุนข้อมือ 3 แกน | Scroll/WS=ดัน-ดึง | F หรือ Space=หยิบ/โยน | คลิกขวาค้าง=หันหัว | Q/E=หมุนตัว 30°",
		"usage": "ขยับมือชน-ผลัก-หยิบ-โยนวัตถุด้วย Jolt Physics 90Hz เหมือนสวม Meta Quest 3 จริง (ต่อแว่น OpenXR เล่นได้ทันที)",
		"duration": 0.0,
	},
	1: {
		"title": "1. ท่าทางนิ้วและมือพื้นฐาน (Finger Pose Spectrum)",
		"short": "1. ท่าทางนิ้วมือ",
		"desc": "แสดงการงอข้อต่อนิ้วทั้ง 5 นิ้วอย่างอิสระ: แบมือ → ชี้นิ้ว → จีบนิ้ว → กำมือ → เหนี่ยวไก → ยกนิ้วโป้ง",
		"usage": "พื้นฐานการสื่อสารท่ามือในโลก VR ของดร.เอลลี่ (แนะนำมุมกล้อง F4 ซูมมือ)",
		"duration": 9.0,
	},
	2: {
		"title": "2. การจิ้มและกดปุ่มแนวเส้นตรง (Linear Poke & Press)",
		"short": "2. จิ้มกดปุ่มแนวตรง",
		"desc": "มือขวาเหยียดนิ้วชี้ (Point) เคลื่อนไปหน้าปุ่ม 1-2-3 แล้วจิ้มพุ่งตรงตามแกน Z พร้อมแรงดีดกลับ",
		"usage": "ใช้ในด่านไขปริศนา (ด่าน 3 ใส่รหัสเปิดประตู, ด่าน 9 เปิดสวิตช์ยานตามลำดับ)",
		"duration": 5.4,
	},
	3: {
		"title": "3. การดึงคันโยกแนวโค้ง 90° (Hinged Arc Pull)",
		"short": "3. ดึงคันโยกแนวโค้ง",
		"desc": "มือขวากำด้ามคันโยก (Power Grip) แล้วดึงลงตามเส้นทางโค้งรัศมีคงที่จาก +45° ลงสู่ -45°",
		"usage": "ใช้ดึงเบรกเกอร์ไฟฟ้าสำรองและคันโยกเปิดระบบในด่าน 3 และด่าน 8",
		"duration": 4.8,
	},
	4: {
		"title": "4. การบิดหมุนข้อมือรอบแกน (Wrist Pronation/Supination)",
		"short": "4. บิดหมุนข้อมือ",
		"desc": "มือซ้ายจับวาล์วแล้วบิดหมุนท่อนแขนและข้อมือ 0° → 240° ขณะตำแหน่งฝ่ามืออยู่คงที่บนแกนหมุน",
		"usage": "ใช้จัดเส้นทางพลังงานและหมุนแผงควบคุมในด่าน 8 (ประตูโรงเก็บยาน)",
		"duration": 5.2,
	},
	5: {
		"title": "5. การจีบนิ้วหยิบ-ย้ายโค้ง-เสียบปลั๊ก (Pinch Transfer & Insert)",
		"short": "5. หยิบ-ย้าย-เสียบฟิวส์",
		"desc": "มือซ้ายจีบนิ้ว (Pinch) หยิบฟิวส์พลังงาน ยกข้ามตามเส้นโค้งพาราโบลา และกดเสียบลงช่องจ่ายไฟ",
		"usage": "ใช้ต่อวงจรไฟฟ้าสำรองในด่าน 3 และหยิบชิ้นส่วนละเอียดในฉาก",
		"duration": 5.6,
	},
	6: {
		"title": "6. การยกแขนและพลิกข้อมือดูนาฬิกา (Diegetic Watch Glance)",
		"short": "6. ยกข้อมือดูนาฬิกา",
		"desc": "มือซ้ายยกจากข้างลำตัวขึ้นระดับสายตาพร้อมหงายข้อมือ ทำให้นาฬิกา Diegetic HUD สว่างและอ่านง่าย",
		"usage": "ประยุกต์จากงานวิจัย Sharples และคณะ [4] ดู HP, คลื่นศัตรู และเป้าหมายโดยไม่บังจอ",
		"duration": 4.8,
	},
	7: {
		"title": "7. ชักปืน เล็งกวาด ยิงรับแรงถีบ เก็บซอง (Draw, Sweep & Recoil)",
		"short": "7. ชักปืน-ยิง-เก็บซอง",
		"desc": "มือขวาเอื้อมลงซองเอวขวา ชักปืนขึ้นแนวโค้ง กวาดเล็งยิง 3 เป้าหมายพร้อมแรงถีบข้อมือ แล้วเก็บเข้าซอง",
		"usage": "วงจรการต่อสู้หลักทั้ง 7 ด่านต่อสู้ของ Slek แบบยืนอยู่กับที่",
		"duration": 7.6,
	},
	8: {
		"title": "8. การประสานงานสองมือ — บรรจุกระสุน (Two-Handed Reload)",
		"short": "8. รีโหลดสองมือ",
		"desc": "มือขวาเอียงปืนเปิดช่องแม็กกาซีนและปลดซองเก่า ขณะมือซ้ายเอื้อมเอวซ้ายหยิบซองใหม่เสียบประสานกลางอก",
		"usage": "ระบบบรรจุกระสุนด้วยสองมือจริงใน VR (บทสอนด่านที่ 1 และด่านต่อสู้)",
		"duration": 6.4,
	},
}

var player_rig: Node3D
var buttons: Array = []
var lever: Node3D
var valve: Node3D
var fuse: Node3D
var pistol: Node3D
var spare_mag: Node3D
var target_range: Node3D

var active_pattern_id: int = 0
var tour_all_active: bool = false

var _t: float = 0.0
var _step_flags: Dictionary = {}
var _guide_mesh: ImmediateMesh
var _guide_inst: MeshInstance3D

func _ready() -> void:
	_guide_mesh = ImmediateMesh.new()
	_guide_inst = MeshInstance3D.new()
	_guide_inst.mesh = _guide_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	_guide_inst.material_override = mat
	add_child(_guide_inst)

func start_pattern(pattern_id: int, keep_tour: bool = false) -> void:
	if not keep_tour:
		tour_all_active = false
	active_pattern_id = clampi(pattern_id, 0, 8)
	_t = 0.0
	_step_flags.clear()
	_guide_mesh.clear_surfaces()

	if player_rig != null:
		# Release anything held cleanly before switching patterns
		_release_both_hands()
		player_rig.left_hand.trail.clear_trail()
		player_rig.right_hand.trail.clear_trail()
		player_rig.rotation = Vector3.ZERO
		player_rig.set_choreographer_override(active_pattern_id != 0)

	# Reset interactables to clean starting positions for the selected demo
	_prepare_scene_for_pattern(active_pattern_id)
	_build_ghost_guide_for_pattern(active_pattern_id)

	var info: Dictionary = PATTERNS[active_pattern_id]
	pattern_changed.emit(active_pattern_id, info["title"], info["desc"], info["usage"])

func start_tour_all() -> void:
	tour_all_active = true
	start_pattern(1, true)

func get_current_pattern_short() -> String:
	return PATTERNS[active_pattern_id]["short"]

func _release_both_hands() -> void:
	if player_rig == null:
		return
	for h in [player_rig.left_hand, player_rig.right_hand]:
		if h.held_object != null and h.held_object.has_method("on_grab_end"):
			h.held_object.on_grab_end(h)

func _prepare_scene_for_pattern(pid: int) -> void:
	if lever != null:
		lever.reset_state()
	if valve != null:
		valve.reset_state()
	var lock_props := (pid != 0)
	if fuse != null:
		fuse.set_choreographer_locked(lock_props)
		fuse.reset_state()
	if pistol != null:
		pistol.set_choreographer_locked(lock_props)
		pistol.reset_state()
		if pid == 7:
			pistol.snap_to_holster()
	if spare_mag != null:
		spare_mag.set_choreographer_locked(lock_props)
		spare_mag.reset_state()

func _process(delta: float) -> void:
	if active_pattern_id == 0 or player_rig == null:
		return

	var duration: float = PATTERNS[active_pattern_id]["duration"]
	_t += delta
	if _t >= duration:
		if tour_all_active:
			var next_id := active_pattern_id + 1
			if next_id > 8:
				next_id = 1
			start_pattern(next_id, true)
			return
		else:
			_t = 0.0
			_step_flags.clear()
			_prepare_scene_for_pattern(active_pattern_id)

	match active_pattern_id:
		1: _run_pattern_1_poses(_t)
		2: _run_pattern_2_linear_poke(_t)
		3: _run_pattern_3_hinged_arc(_t)
		4: _run_pattern_4_wrist_twist(_t)
		5: _run_pattern_5_pinch_insert(_t)
		6: _run_pattern_6_watch_glance(_t)
		7: _run_pattern_7_draw_aim_recoil(_t)
		8: _run_pattern_8_two_handed_reload(_t)

# ==============================================================================
# PATTERN 1: Finger Pose Spectrum (Open -> Point -> Pinch -> Grip -> Trigger -> Thumbs Up)
# ==============================================================================
func _run_pattern_1_poses(t: float) -> void:
	_aim_head(Vector3(-0.08, 0.0, 0.0))
	var poses := [
		HandScript.HandPose.OPEN,
		HandScript.HandPose.POINT,
		HandScript.HandPose.PINCH,
		HandScript.HandPose.GRIP,
		HandScript.HandPose.TRIGGER,
		HandScript.HandPose.THUMBS_UP,
	]
	var idx := mini(int(t / 1.5), poses.size() - 1)
	var sub_t := fmod(t, 1.5) / 1.5
	var sway_roll := sin(sub_t * TAU) * 26.0
	var bob_y := sin(t * 2.1) * 0.025

	_set_hand_pose_local(
		player_rig.left_controller,
		Vector3(-0.14, 1.48 + bob_y, -0.40),
		Vector3(28.0, 34.0, -48.0 + sway_roll)
	)
	_set_hand_pose_local(
		player_rig.right_controller,
		Vector3(0.14, 1.48 - bob_y, -0.40),
		Vector3(28.0, -34.0, 48.0 - sway_roll)
	)

	var p: int = poses[idx]
	player_rig.left_hand.trigger_value = 0.85 if (p == HandScript.HandPose.TRIGGER and sub_t > 0.4) else 0.1
	player_rig.right_hand.trigger_value = player_rig.left_hand.trigger_value
	player_rig.left_hand.set_pose(p)
	player_rig.right_hand.set_pose(p)

# ==============================================================================
# PATTERN 2: Linear Poke & Keypad Press (Index finger linear Z thrust)
# ==============================================================================
func _run_pattern_2_linear_poke(t: float) -> void:
	_aim_head(Vector3(-0.28, 0.34, 0.0))
	# Keep left hand steady at relaxed posture
	_set_hand_pose_local(player_rig.left_controller, Vector3(-0.34, 1.08, -0.30), Vector3(-15.0, 10.0, -15.0))
	player_rig.left_hand.set_pose(HandScript.HandPose.OPEN)

	if buttons.size() < 3:
		return

	var step := mini(int(t / 1.8), 2)
	var st := fmod(t, 1.8) / 1.8
	var btn: Node3D = buttons[step]
	var btn_local: Vector3 = player_rig.to_local(btn.global_position)
	# Approach point 15cm in front of button, poke straight in along -Z to touch cap
	var hover_pos := btn_local + Vector3(0.03, 0.01, 0.21)
	var press_pos := btn_local + Vector3(0.03, 0.01, 0.105)

	var r_pos: Vector3
	if st < 0.35:
		var k := _smoothstep(st / 0.35)
		var prev_btn: Node3D = buttons[maxi(0, step - 1)]
		var prev_hover: Vector3 = player_rig.to_local(prev_btn.global_position) + Vector3(0.03, 0.01, 0.21)
		r_pos = prev_hover.lerp(hover_pos, k)
	elif st < 0.62:
		var k := _smoothstep((st - 0.35) / 0.27)
		r_pos = hover_pos.lerp(press_pos, k)
		if k > 0.85 and not _step_flags.has("btn_%d" % step):
			_step_flags["btn_%d" % step] = true
			btn.trigger_press(player_rig.right_hand)
	else:
		var k := _smoothstep((st - 0.62) / 0.38)
		r_pos = press_pos.lerp(hover_pos, k)

	_set_hand_pose_local(player_rig.right_controller, r_pos, Vector3(-6.0, 10.0, 8.0))
	player_rig.right_hand.set_pose(HandScript.HandPose.POINT)

# ==============================================================================
# PATTERN 3: Hinged Arc Pull (Breaker Lever 90-degree arc)
# ==============================================================================
func _run_pattern_3_hinged_arc(t: float) -> void:
	_aim_head(Vector3(-0.30, 0.18, 0.0))
	_set_hand_pose_local(player_rig.left_controller, Vector3(-0.36, 1.08, -0.28), Vector3(-15.0, 12.0, -18.0))
	player_rig.left_hand.set_pose(HandScript.HandPose.OPEN)

	if lever == null:
		return

	var angle_deg := 45.0
	var pose := HandScript.HandPose.OPEN
	var approach_offset := Vector3.ZERO

	if t < 0.9:
		# Reach up to lever top handle
		var k := _smoothstep(t / 0.9)
		angle_deg = 45.0
		approach_offset = Vector3(0.16, -0.08, 0.18).lerp(Vector3.ZERO, k)
		pose = HandScript.HandPose.OPEN if k < 0.8 else HandScript.HandPose.GRIP
	elif t < 2.2:
		# Pull down along clean 90-degree arc
		var k := _smoothstep((t - 0.9) / 1.3)
		angle_deg = lerpf(45.0, -45.0, k)
		pose = HandScript.HandPose.GRIP
	elif t < 2.9:
		# Hold at bottom ON state
		angle_deg = -45.0
		pose = HandScript.HandPose.GRIP
	elif t < 4.1:
		# Push back up along arc
		var k := _smoothstep((t - 2.9) / 1.2)
		angle_deg = lerpf(-45.0, 45.0, k)
		pose = HandScript.HandPose.GRIP
	else:
		# Release and pull back slightly
		var k := _smoothstep((t - 4.1) / 0.7)
		angle_deg = 45.0
		approach_offset = Vector3.ZERO.lerp(Vector3(0.16, -0.08, 0.18), k)
		pose = HandScript.HandPose.OPEN

	lever.set_lever_angle(angle_deg)
	var handle_local: Vector3 = player_rig.to_local(lever.get_handle_world_position()) + Vector3(0.0, 0.02, 0.04) + approach_offset
	_set_hand_pose_local(player_rig.right_controller, handle_local, Vector3(angle_deg * 0.55 - 12.0, 6.0, 4.0))
	player_rig.right_hand.set_pose(pose)

# ==============================================================================
# PATTERN 4: Wrist Supination/Pronation Twist (Rotary Power Valve)
# ==============================================================================
func _run_pattern_4_wrist_twist(t: float) -> void:
	_aim_head(Vector3(-0.46, 0.42, 0.0))
	_set_hand_pose_local(player_rig.right_controller, Vector3(0.28, 1.12, -0.32), Vector3(-12.0, -10.0, 16.0))
	player_rig.right_hand.set_pose(HandScript.HandPose.OPEN)

	if valve == null:
		return

	var wheel_local: Vector3 = player_rig.to_local(valve.get_wheel_world_position())
	var hover := wheel_local + Vector3(0.0, 0.14, 0.04)
	var grip_pos := wheel_local + Vector3(0.0, 0.055, 0.03)

	var l_pos := grip_pos
	var twist_deg := 0.0
	var pose := HandScript.HandPose.GRIP

	if t < 0.8:
		var k := _smoothstep(t / 0.8)
		l_pos = hover.lerp(grip_pos, k)
		pose = HandScript.HandPose.OPEN if k < 0.8 else HandScript.HandPose.GRIP
	elif t < 2.6:
		var k := _smoothstep((t - 0.8) / 1.8)
		twist_deg = lerpf(0.0, 220.0, k)
		valve.set_valve_angle(twist_deg)
	elif t < 3.2:
		twist_deg = 220.0
		valve.set_valve_angle(twist_deg)
	elif t < 4.5:
		var k := _smoothstep((t - 3.2) / 1.3)
		twist_deg = lerpf(220.0, 0.0, k)
		valve.set_valve_angle(twist_deg)
	else:
		var k := _smoothstep((t - 4.5) / 0.7)
		l_pos = grip_pos.lerp(hover, k)
		pose = HandScript.HandPose.OPEN

	# Pitch hand down over top of horizontal valve wheel and apply pure wrist roll!
	_set_hand_pose_local(player_rig.left_controller, l_pos, Vector3(-68.0, 12.0, -twist_deg * 0.55 + 45.0))
	player_rig.left_hand.set_pose(pose)

# ==============================================================================
# PATTERN 5: Precision Pinch, Parabolic Transfer Arc & Insert (Energy Fuse)
# ==============================================================================
func _run_pattern_5_pinch_insert(t: float) -> void:
	_aim_head(Vector3(-0.44, 0.22, 0.0))
	_set_hand_pose_local(player_rig.right_controller, Vector3(0.30, 1.12, -0.32), Vector3(-12.0, -10.0, 15.0))
	player_rig.right_hand.set_pose(HandScript.HandPose.OPEN)

	if fuse == null:
		return

	var start_local: Vector3 = player_rig.to_local(fuse._home_transform.origin)
	var end_local: Vector3 = player_rig.to_local(fuse.get_socket_world_position())
	var hand_offset := Vector3(0.0, 0.055, 0.045)

	var l_pos: Vector3
	var pose := HandScript.HandPose.PINCH

	if t < 0.85:
		var k := _smoothstep(t / 0.85)
		l_pos = (start_local + Vector3(-0.08, 0.16, 0.12)).lerp(start_local + hand_offset, k)
		pose = HandScript.HandPose.OPEN if k < 0.75 else HandScript.HandPose.PINCH
	elif t < 2.6:
		# Lift along parabolic transfer arc from bench to socket!
		var k := _smoothstep((t - 0.85) / 1.75)
		var arc_pos := start_local.lerp(end_local, k)
		arc_pos.y += sin(k * PI) * 0.20
		l_pos = arc_pos + hand_offset
		fuse.global_position = player_rig.to_global(arc_pos)
		fuse.global_rotation = Vector3(0.0, 0.0, sin(k * PI) * 0.25)
	elif t < 3.1:
		# Press downward cleanly into socket
		var k := _smoothstep((t - 2.6) / 0.5)
		var insert_pos := end_local + Vector3(0.0, lerpf(0.05, 0.0, k), 0.0)
		l_pos = insert_pos + hand_offset
		fuse.global_position = player_rig.to_global(insert_pos)
		if k > 0.85 and not _step_flags.has("fuse_snapped"):
			_step_flags["fuse_snapped"] = true
			fuse.snap_into_socket()
	elif t < 4.1:
		# Release and show green powered state
		var k := _smoothstep((t - 3.1) / 1.0)
		l_pos = (end_local + hand_offset).lerp(end_local + Vector3(-0.04, 0.18, 0.10), k)
		pose = HandScript.HandPose.OPEN
	else:
		# Smooth reset sweep back
		var k := _smoothstep((t - 4.1) / 1.5)
		l_pos = (end_local + Vector3(-0.04, 0.18, 0.10)).lerp(start_local + Vector3(-0.08, 0.16, 0.12), k)
		pose = HandScript.HandPose.OPEN

	_set_hand_pose_local(player_rig.left_controller, l_pos, Vector3(-24.0, 14.0, -18.0))
	player_rig.left_hand.set_pose(pose)

# ==============================================================================
# PATTERN 6: Forearm Lift & Wrist Supination (Diegetic Wristwatch Glance)
# ==============================================================================
func _run_pattern_6_watch_glance(t: float) -> void:
	_set_hand_pose_local(player_rig.right_controller, Vector3(0.28, 1.10, -0.34), Vector3(-12.0, -8.0, 18.0))
	player_rig.right_hand.set_pose(HandScript.HandPose.OPEN)

	var idle_pos := Vector3(-0.30, 1.04, -0.26)
	var watch_pos := Vector3(-0.08, 1.49, -0.34)
	var idle_rot := Vector3(-18.0, 8.0, -70.0)
	var watch_rot := Vector3(26.0, 62.0, -36.0)

	var k := 0.0
	if t < 1.3:
		k = _smoothstep(t / 1.3)
		if k > 0.85 and not _step_flags.has("watch_chime"):
			_step_flags["watch_chime"] = true
			if player_rig.sfx != null:
				player_rig.sfx.play("watch_open", -10.0)
	elif t < 3.4:
		k = 1.0
	else:
		k = 1.0 - _smoothstep((t - 3.4) / 1.4)

	# Natural inward forearm lift curve
	var pos := idle_pos.lerp(watch_pos, k)
	pos.x -= sin(k * PI) * 0.05
	var rot := idle_rot.lerp(watch_rot, k)
	_aim_head(Vector3(lerpf(-0.08, -0.14, k), lerpf(0.0, 0.14, k), 0.0))

	_set_hand_pose_local(player_rig.left_controller, pos, rot)
	player_rig.left_hand.set_pose(HandScript.HandPose.WATCH_CHECK if k > 0.4 else HandScript.HandPose.OPEN)

# ==============================================================================
# PATTERN 7: Draw Arc, Horizontal Aim Sweep, Recoil & Holster (Slek Pistol)
# ==============================================================================
func _run_pattern_7_draw_aim_recoil(t: float) -> void:
	_set_hand_pose_local(player_rig.left_controller, Vector3(-0.26, 1.14, -0.34), Vector3(-12.0, 10.0, -20.0))
	player_rig.left_hand.set_pose(HandScript.HandPose.OPEN)

	if pistol == null or target_range == null:
		return

	var holster_local: Vector3 = player_rig.right_holster.position + Vector3(0.0, 0.08, 0.04)
	var aim_center := Vector3(0.20, 1.38, -0.46)

	var r_pos := aim_center
	var r_rot := Vector3(0.0, 0.0, 0.0)
	var pose := HandScript.HandPose.TRIGGER
	var trig := 0.15

	if t < 0.85:
		# Reach down to hip holster
		var k := _smoothstep(t / 0.85)
		r_pos = Vector3(0.26, 1.18, -0.32).lerp(holster_local, k)
		r_rot = Vector3(-10.0, 0.0, 15.0).lerp(Vector3(-75.0, -10.0, 22.0), k)
		pose = HandScript.HandPose.OPEN if k < 0.7 else HandScript.HandPose.GRIP
	elif t < 1.9:
		# Draw pistol along upward forward draw arc!
		if pistol.holding_hand != player_rig.right_hand:
			pistol.on_grab_start(player_rig.right_hand)
		var k := _smoothstep((t - 0.85) / 1.05)
		r_pos = holster_local.lerp(aim_center + Vector3(-0.08, 0.0, 0.0), k)
		r_pos.x += sin(k * PI) * 0.10
		r_rot = Vector3(-75.0, -10.0, 22.0).lerp(Vector3(0.0, 18.0, 4.0), k)
	elif t < 5.6:
		# Aim sweep left -> center -> right, firing at all 3 Mars targets!
		if pistol.holding_hand != player_rig.right_hand:
			pistol.on_grab_start(player_rig.right_hand)
		var sweep_t := t - 1.9
		var target_idx := mini(int(sweep_t / 1.22), 2)
		var sub := fmod(sweep_t, 1.22) / 1.22
		var target_world: Vector3 = target_range.get_target_world_position(target_idx)
		var yaw_angles: Array[float] = [18.5, 2.5, -15.5]
		var prev_yaw: float = yaw_angles[maxi(0, target_idx - 1)]
		var cur_yaw: float = yaw_angles[target_idx]
		var k := _smoothstep(minf(1.0, sub / 0.45))
		var yaw_deg := lerpf(prev_yaw, cur_yaw, k)

		r_pos = aim_center + Vector3(lerpf(-0.08, 0.08, float(target_idx) * 0.5), 0.0, 0.0)
		r_rot = Vector3(2.0, yaw_deg, 4.0)
		_aim_head(Vector3(-0.06, deg_to_rad(yaw_deg * 0.45), 0.0))

		if sub > 0.52 and sub < 0.75:
			trig = 1.0
		if sub > 0.55 and not _step_flags.has("shot_%d" % target_idx):
			_step_flags["shot_%d" % target_idx] = true
			# Point pistol cleanly at the target right as it fires
			var muzzle_world := player_rig.to_global(r_pos)
			var look_dir := (target_world - muzzle_world).normalized()
			var exact_yaw := atan2(-look_dir.x, -look_dir.z)
			var exact_pitch := asin(clampf(look_dir.y, -0.5, 0.5))
			player_rig.right_controller.rotation = Vector3(exact_pitch, exact_yaw, 0.0)
			pistol.global_transform = Transform3D(
				player_rig.right_hand.visual_root.global_transform.basis,
				player_rig.right_hand.visual_root.global_position + player_rig.right_hand.visual_root.global_transform.basis * Vector3(0.0, 0.008, -0.065)
			)
			pistol.fire_shot(player_rig.right_hand)
	elif t < 6.8:
		# Sweep down into Right Hip Holster!
		var k := _smoothstep((t - 5.6) / 1.2)
		r_pos = (aim_center + Vector3(0.08, 0.0, 0.0)).lerp(holster_local, k)
		r_pos.x += sin(k * PI) * 0.08
		r_rot = Vector3(2.0, -15.5, 4.0).lerp(Vector3(-75.0, -10.0, 22.0), k)
		_aim_head(Vector3(-0.10, 0.0, 0.0))
		if k > 0.90 and not _step_flags.has("reholstered"):
			_step_flags["reholstered"] = true
			pistol.on_grab_end(player_rig.right_hand)
			pistol.snap_to_holster()
	else:
		# Lift empty hand away from holster
		var k := _smoothstep((t - 6.8) / 0.8)
		r_pos = holster_local.lerp(Vector3(0.26, 1.18, -0.32), k)
		r_rot = Vector3(-75.0, -10.0, 22.0).lerp(Vector3(-10.0, 0.0, 15.0), k)
		pose = HandScript.HandPose.OPEN

	player_rig.right_hand.trigger_value = trig
	_set_hand_pose_local(player_rig.right_controller, r_pos, r_rot)
	player_rig.right_hand.set_pose(pose)

# ==============================================================================
# PATTERN 8: Two-Handed Coordinated Reload (Right tilts pistol, Left grabs hip mag & inserts)
# ==============================================================================
func _run_pattern_8_two_handed_reload(t: float) -> void:
	_aim_head(Vector3(-0.12, 0.0, 0.0))
	if pistol == null or spare_mag == null:
		return

	if pistol.holding_hand != player_rig.right_hand:
		pistol.on_grab_start(player_rig.right_hand)

	var aim_pos := Vector3(0.15, 1.46, -0.46)
	var reload_r_pos := Vector3(0.08, 1.42, -0.40)
	var pouch_l_pos: Vector3 = player_rig.left_ammo_pouch.position + Vector3(0.0, 0.08, 0.04)
	var ready_l_pos := Vector3(-0.18, 1.34, -0.38)

	var r_pos := aim_pos
	var r_rot := Vector3(0.0, 0.0, 6.0)
	var l_pos := ready_l_pos
	var l_rot := Vector3(-10.0, 15.0, -25.0)
	var l_pose := HandScript.HandPose.OPEN

	if t < 1.1:
		# Right hand brings pistol to chest reload tilt & ejects empty mag; Left sweeps to hip pouch!
		var k := _smoothstep(t / 1.1)
		r_pos = aim_pos.lerp(reload_r_pos, k)
		r_rot = Vector3(0.0, 0.0, 6.0).lerp(Vector3(16.0, 28.0, -34.0), k)
		l_pos = ready_l_pos.lerp(pouch_l_pos, k)
		l_rot = Vector3(-10.0, 15.0, -25.0).lerp(Vector3(-55.0, 10.0, -30.0), k)
		if k > 0.65 and not _step_flags.has("ejected"):
			_step_flags["ejected"] = true
			pistol.eject_magazine()
	elif t < 3.1:
		# Left hand pinches fresh magazine from pouch and sweeps up along convergence curve to magwell!
		var k := _smoothstep((t - 1.1) / 2.0)
		r_pos = reload_r_pos
		r_rot = Vector3(16.0, 28.0, -34.0)
		var magwell_local: Vector3 = player_rig.to_local(pistol.get_magwell_world_position())
		var approach_local := magwell_local + Vector3(-0.04, -0.11, 0.04)
		l_pos = pouch_l_pos.lerp(approach_local, k)
		l_pos.x -= sin(k * PI) * 0.08
		l_rot = Vector3(-55.0, 10.0, -30.0).lerp(Vector3(12.0, 25.0, -42.0), k)
		l_pose = HandScript.HandPose.PINCH
		if spare_mag.holding_hand != player_rig.left_hand:
			spare_mag.on_grab_start(player_rig.left_hand)
	elif t < 4.1:
		# Push magazine cleanly upward into magwell!
		var k := _smoothstep((t - 3.1) / 1.0)
		r_pos = reload_r_pos
		r_rot = Vector3(16.0, 28.0, -34.0)
		var magwell_local: Vector3 = player_rig.to_local(pistol.get_magwell_world_position())
		l_pos = (magwell_local + Vector3(-0.04, -0.11, 0.04)).lerp(magwell_local + Vector3(0.0, 0.01, 0.02), k)
		l_rot = Vector3(12.0, 25.0, -42.0)
		l_pose = HandScript.HandPose.PINCH
		if k > 0.85 and not _step_flags.has("inserted"):
			_step_flags["inserted"] = true
			if spare_mag.holding_hand == player_rig.left_hand:
				spare_mag.on_grab_end(player_rig.left_hand)
			pistol.insert_magazine()
	elif t < 5.3:
		# Two-handed synchronized return to firing stance (left hand supports right wrist/grip!)
		var k := _smoothstep((t - 4.1) / 1.2)
		r_pos = reload_r_pos.lerp(aim_pos, k)
		r_rot = Vector3(16.0, 28.0, -34.0).lerp(Vector3(0.0, 0.0, 4.0), k)
		l_pos = (reload_r_pos + Vector3(-0.04, -0.06, 0.02)).lerp(aim_pos + Vector3(-0.045, -0.03, 0.025), k)
		l_rot = Vector3(12.0, 25.0, -42.0).lerp(Vector3(0.0, -14.0, -35.0), k)
		l_pose = HandScript.HandPose.GRIP
	else:
		# Hold two-handed stabilized aim stance!
		r_pos = aim_pos
		r_rot = Vector3(0.0, 0.0, 4.0)
		l_pos = aim_pos + Vector3(-0.045, -0.03, 0.025)
		l_rot = Vector3(0.0, -14.0, -35.0)
		l_pose = HandScript.HandPose.GRIP

	_set_hand_pose_local(player_rig.right_controller, r_pos, r_rot)
	_set_hand_pose_local(player_rig.left_controller, l_pos, l_rot)
	player_rig.right_hand.set_pose(HandScript.HandPose.TRIGGER)
	player_rig.left_hand.set_pose(l_pose)

# ==============================================================================
# Ghost Trajectory Guides (3D preview curves for current pattern)
# ==============================================================================
func _build_ghost_guide_for_pattern(pid: int) -> void:
	_guide_mesh.clear_surfaces()
	if player_rig == null or pid == 0:
		return

	var pts: Array[Vector3] = []
	var col := Color(0.25, 0.95, 1.0, 0.65)

	if pid == 2 and buttons.size() >= 3:
		col = Color(0.25, 1.0, 0.62, 0.7)
		for b in buttons:
			var p: Vector3 = b.global_position
			pts.append(p + Vector3(0.0, 0.0, 0.16))
			pts.append(p + Vector3(0.0, 0.0, 0.03))
	elif pid == 5 and fuse != null:
		col = Color(0.25, 0.92, 1.0, 0.75)
		var a: Vector3 = fuse._home_transform.origin
		var b: Vector3 = fuse.get_socket_world_position()
		for i in 25:
			var k := float(i) / 24.0
			var p := a.lerp(b, k)
			p.y += sin(k * PI) * 0.20
			pts.append(p)
	elif pid == 6:
		col = Color(0.20, 0.90, 1.0, 0.7)
		var a: Vector3 = player_rig.to_global(Vector3(-0.30, 1.02, -0.26))
		var b: Vector3 = player_rig.to_global(Vector3(-0.14, 1.38, -0.33))
		for i in 21:
			var k := float(i) / 20.0
			var p := a.lerp(b, k)
			p.x -= sin(k * PI) * 0.05
			pts.append(p)
	elif pid == 7:
		col = Color(1.0, 0.62, 0.18, 0.75)
		var h: Vector3 = player_rig.to_global(player_rig.right_holster.position + Vector3(0.0, 0.08, 0.04))
		var aim: Vector3 = player_rig.to_global(Vector3(0.20, 1.38, -0.46))
		for i in 21:
			var k := float(i) / 20.0
			var p := h.lerp(aim, k)
			p.x += sin(k * PI) * 0.10
			pts.append(p)
	elif pid == 8:
		col = Color(0.22, 0.92, 1.0, 0.75)
		var p1: Vector3 = player_rig.to_global(player_rig.left_ammo_pouch.position + Vector3(0.0, 0.08, 0.04))
		var p2: Vector3 = player_rig.to_global(Vector3(0.08, 1.18, -0.36))
		for i in 21:
			var k := float(i) / 20.0
			var p := p1.lerp(p2, k)
			p.x -= sin(k * PI) * 0.08
			pts.append(p)

	if pts.size() >= 2:
		_guide_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP if pid != 2 else Mesh.PRIMITIVE_LINES)
		for p in pts:
			_guide_mesh.surface_set_color(col)
			_guide_mesh.surface_add_vertex(p)
		_guide_mesh.surface_end()

func _set_hand_pose_local(ctrl: XRController3D, local_pos: Vector3, local_rot_deg: Vector3) -> void:
	ctrl.position = local_pos
	ctrl.rotation = Vector3(deg_to_rad(local_rot_deg.x), deg_to_rad(local_rot_deg.y), deg_to_rad(local_rot_deg.z))

func _aim_head(rot_rad: Vector3) -> void:
	if player_rig != null and not player_rig.is_openxr_active:
		player_rig.xr_camera.rotation = player_rig.xr_camera.rotation.lerp(rot_rad, 0.12)

func _smoothstep(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
