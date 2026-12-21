extends CanvasLayer
class_name PrototypeHUD

const HandScript := preload("res://scripts/hand/articulated_hand.gd")

## Interactive Control Sidebar & Live Hand Kinematics Telemetry HUD for Slek Hand Prototype.
## Supports Thai + English labels, clickable pattern buttons, camera views, slow-motion speed,
## 10-finger real-time curl bars, and automatic mouse hover blocking for desktop XR simulator.

signal pattern_selected(pattern_id: int)
signal tour_all_requested()
signal camera_selected(cam_index: int)
signal speed_selected(speed_scale: float)
signal trails_toggled(enabled: bool)
signal physics_toggled(enabled: bool)
signal reset_requested()
signal hand_mode_cycle_requested()
signal manual_pose_requested(pose: int)

var player_rig: Node3D
var choreographer: Node3D

var _root: Control
var _pattern_buttons: Dictionary = {}
var _cam_buttons: Array[Button] = []
var _speed_buttons: Dictionary = {}
var _trails_btn: Button
var _physics_btn: Button
var _tour_btn: Button
var _xr_status_lbl: Label
var _manual_box: VBoxContainer
var _hand_mode_btn: Button

var _title_label: Label
var _desc_label: Label
var _usage_label: Label
var _hover_hint_label: Label

# Live telemetry labels & finger bars
var _left_info_label: Label
var _right_info_label: Label
var _left_bars: Array[ProgressBar] = []
var _right_bars: Array[ProgressBar] = []

var _hud_visible: bool = true
var _trails_on: bool = true
var _physics_on: bool = true
var _ui_panels: Array[Control] = []

func _ready() -> void:
	_build_ui()

func _make_panel_style(border_col: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.84)
	sb.border_color = border_col
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb

func _make_btn_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb

func _style_button(btn: Button, active: bool = false, accent: Color = Color(0.18, 0.82, 1.0)) -> void:
	var normal_bg := Color(accent.r * 0.35, accent.g * 0.35, accent.b * 0.35, 0.92) if active else Color(0.12, 0.16, 0.22, 0.88)
	var border_col := accent if active else Color(0.28, 0.35, 0.45, 0.7)
	btn.add_theme_stylebox_override("normal", _make_btn_style(normal_bg, border_col))
	btn.add_theme_stylebox_override("hover", _make_btn_style(Color(accent.r * 0.42, accent.g * 0.42, accent.b * 0.42, 0.95), accent))
	btn.add_theme_stylebox_override("pressed", _make_btn_style(Color(accent.r * 0.55, accent.g * 0.55, accent.b * 0.55, 0.98), accent))
	btn.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
	btn.add_theme_font_size_override("font_size", 13)

func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	# ==========================================================
	# LEFT PANEL: Movement Patterns, Camera Views, Speed & Poses
	# ==========================================================
	var left_panel := PanelContainer.new()
	left_panel.position = Vector2(14, 14)
	left_panel.custom_minimum_size = Vector2(322, 0)
	left_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.18, 0.78, 0.96, 0.55)))
	_root.add_child(left_panel)
	_ui_panels.append(left_panel)

	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 5)
	left_panel.add_child(lv)

	var header := Label.new()
	header.text = "SLEK VR — โปรโตไทป์การขยับมือ"
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", Color(0.26, 0.92, 1.0))
	lv.add_child(header)

	var sub := Label.new()
	sub.text = "เลือกรูปแบบการเคลื่อนไหว (ปุ่ม 0–8)"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color(0.75, 0.82, 0.90))
	lv.add_child(sub)

	var pattern_labels := [
		[0, "[0] สวมแว่น Quest 3 / ฟิสิกส์จริง"],
		[1, "[1] ท่าทางนิ้วมือพื้นฐาน (6 Poses)"],
		[2, "[2] จิ้มและกดปุ่มแนวตรง (Linear Poke)"],
		[3, "[3] ดึงคันโยกแนวโค้ง 90° (Arc Pull)"],
		[4, "[4] บิดหมุนข้อมือรอบแกน (Wrist Twist)"],
		[5, "[5] จีบนิ้วหยิบ-ย้าย-เสียบ (Pinch Arc)"],
		[6, "[6] ยกแขนพลิกดูนาฬิกา (Watch Glance)"],
		[7, "[7] ชักปืน เล็งยิง แรงถีบ เก็บซอง"],
		[8, "[8] รีโหลดสองมือประสาน (2-Hand Reload)"],
	]

	for entry in pattern_labels:
		var pid: int = entry[0]
		var btn := Button.new()
		btn.text = entry[1]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_style_button(btn, false)
		btn.pressed.connect(func(): pattern_selected.emit(pid))
		lv.add_child(btn)
		_pattern_buttons[pid] = btn

	_tour_btn = Button.new()
	_tour_btn.text = "▶ เล่นวนครบทั้ง 8 รูปแบบ (Auto Tour)"
	_style_button(_tour_btn, false, Color(1.0, 0.62, 0.18))
	_tour_btn.pressed.connect(func(): tour_all_requested.emit())
	lv.add_child(_tour_btn)

	lv.add_child(HSeparator.new())

	# Camera Views Row
	var cam_lbl := Label.new()
	cam_lbl.text = "มุมกล้องตรวจสอบ (F1–F4)"
	cam_lbl.add_theme_font_size_override("font_size", 12)
	cam_lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.90))
	lv.add_child(cam_lbl)

	var cam_row := HBoxContainer.new()
	cam_row.add_theme_constant_override("separation", 4)
	lv.add_child(cam_row)
	var cam_names := ["F1 VR", "F2 ข้าง", "F3 บน", "F4 ซูมมือ"]
	for i in cam_names.size():
		var cb := Button.new()
		cb.text = cam_names[i]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(cb, i == 0)
		var idx := i
		cb.pressed.connect(func(): camera_selected.emit(idx))
		cam_row.add_child(cb)
		_cam_buttons.append(cb)

	# Speed & Trail Row
	var spd_row := HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 4)
	lv.add_child(spd_row)
	for spd in [0.25, 0.5, 1.0]:
		var sb := Button.new()
		sb.text = "%sx" % str(spd)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(sb, is_equal_approx(spd, 1.0), Color(0.35, 0.95, 0.58))
		var s_val: float = spd
		sb.pressed.connect(func(): speed_selected.emit(s_val))
		spd_row.add_child(sb)
		_speed_buttons[spd] = sb

	var util_row := HBoxContainer.new()
	util_row.add_theme_constant_override("separation", 4)
	lv.add_child(util_row)

	_trails_btn = Button.new()
	_trails_btn.text = "[T] เส้นทาง 3D: เปิด"
	_trails_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_trails_btn, true, Color(0.22, 0.88, 1.0))
	_trails_btn.pressed.connect(func():
		_trails_on = not _trails_on
		_trails_btn.text = "[T] เส้นทาง 3D: %s" % ("เปิด" if _trails_on else "ปิด")
		_style_button(_trails_btn, _trails_on, Color(0.22, 0.88, 1.0))
		trails_toggled.emit(_trails_on)
	)
	util_row.add_child(_trails_btn)

	_physics_btn = Button.new()
	_physics_btn.text = "[P] ฟิสิกส์มือ: เปิด"
	_physics_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_button(_physics_btn, true, Color(0.32, 0.96, 0.56))
	_physics_btn.pressed.connect(func():
		_physics_on = not _physics_on
		_physics_btn.text = "[P] ฟิสิกส์มือ: %s" % ("เปิด" if _physics_on else "ปิด")
		_style_button(_physics_btn, _physics_on, Color(0.32, 0.96, 0.56))
		physics_toggled.emit(_physics_on)
	)
	util_row.add_child(_physics_btn)

	var reset_btn := Button.new()
	reset_btn.text = "รีเซ็ต"
	_style_button(reset_btn, false, Color(1.0, 0.45, 0.35))
	reset_btn.pressed.connect(func(): reset_requested.emit())
	util_row.add_child(reset_btn)

	# Manual Mode Quick Pose Tester
	_manual_box = VBoxContainer.new()
	_manual_box.add_theme_constant_override("separation", 4)
	lv.add_child(_manual_box)
	_manual_box.add_child(HSeparator.new())

	_hand_mode_btn = Button.new()
	_hand_mode_btn.text = "[Tab] มือที่คุม: มือขวา (Right Hand)"
	_style_button(_hand_mode_btn, true, Color(1.0, 0.56, 0.18))
	_hand_mode_btn.pressed.connect(func(): hand_mode_cycle_requested.emit())
	_manual_box.add_child(_hand_mode_btn)

	var pose_grid := GridContainer.new()
	pose_grid.columns = 3
	pose_grid.add_theme_constant_override("h_separation", 4)
	pose_grid.add_theme_constant_override("v_separation", 4)
	_manual_box.add_child(pose_grid)

	var quick_poses := [
		["แบมือ", HandScript.HandPose.OPEN],
		["ชี้นิ้ว", HandScript.HandPose.POINT],
		["จีบนิ้ว", HandScript.HandPose.PINCH],
		["กำมือ", HandScript.HandPose.GRIP],
		["เหนี่ยวไก", HandScript.HandPose.TRIGGER],
		["นิ้วโป้ง", HandScript.HandPose.THUMBS_UP],
	]
	for qp in quick_poses:
		var pb := Button.new()
		pb.text = qp[0]
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_style_button(pb, false, Color(0.65, 0.80, 1.0))
		var pose_val: int = qp[1]
		pb.pressed.connect(func(): manual_pose_requested.emit(pose_val))
		pose_grid.add_child(pb)

	# ==========================================================
	# RIGHT PANEL: Real-Time Hand Kinematics Telemetry
	# ==========================================================
	var right_panel := PanelContainer.new()
	right_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right_panel.offset_left = -335
	right_panel.offset_right = -14
	right_panel.offset_top = 14
	right_panel.offset_bottom = 472
	right_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(1.0, 0.60, 0.20, 0.55)))
	_root.add_child(right_panel)
	_ui_panels.append(right_panel)

	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	right_panel.add_child(rv)

	var r_hdr := Label.new()
	r_hdr.text = "จลนศาสตร์และฟิสิกส์มือ (90Hz Jolt)"
	r_hdr.add_theme_font_size_override("font_size", 15)
	r_hdr.add_theme_color_override("font_color", Color(1.0, 0.72, 0.28))
	rv.add_child(r_hdr)

	_xr_status_lbl = Label.new()
	_xr_status_lbl.text = "มุมมอง: Meta Quest 3 POV (6-DOF)"
	_xr_status_lbl.add_theme_font_size_override("font_size", 12)
	_xr_status_lbl.add_theme_color_override("font_color", Color(0.32, 0.96, 0.62))
	rv.add_child(_xr_status_lbl)

	_left_info_label = _build_hand_telemetry_block(rv, "มือซ้าย (Left Hand — Cyan)", Color(0.18, 0.86, 1.0), _left_bars)
	rv.add_child(HSeparator.new())
	_right_info_label = _build_hand_telemetry_block(rv, "มือขวา (Right Hand — Amber)", Color(1.0, 0.58, 0.20), _right_bars)
	rv.add_child(HSeparator.new())

	_hover_hint_label = Label.new()
	_hover_hint_label.text = "วัตถุใกล้/ถือ: ไม่มี"
	_hover_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hover_hint_label.add_theme_font_size_override("font_size", 12)
	_hover_hint_label.add_theme_color_override("font_color", Color(0.65, 1.0, 0.78))
	rv.add_child(_hover_hint_label)

	# ==========================================================
	# BOTTOM BANNER: Active Movement Pattern Explanation
	# ==========================================================
	var bottom_panel := PanelContainer.new()
	bottom_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_panel.offset_left = 345
	bottom_panel.offset_right = -345
	bottom_panel.offset_top = -96
	bottom_panel.offset_bottom = -10
	bottom_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.24, 0.85, 1.0, 0.55)))
	_root.add_child(bottom_panel)
	_ui_panels.append(bottom_panel)

	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 3)
	bottom_panel.add_child(bv)

	_title_label = Label.new()
	_title_label.text = "Slek VR Hand Prototype"
	_title_label.add_theme_font_size_override("font_size", 16)
	_title_label.add_theme_color_override("font_color", Color(0.28, 0.94, 1.0))
	bv.add_child(_title_label)

	_desc_label = Label.new()
	_desc_label.text = ""
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.add_theme_font_size_override("font_size", 13)
	_desc_label.add_theme_color_override("font_color", Color(0.94, 0.96, 0.99))
	bv.add_child(_desc_label)

	_usage_label = Label.new()
	_usage_label.text = ""
	_usage_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_usage_label.add_theme_font_size_override("font_size", 12)
	_usage_label.add_theme_color_override("font_color", Color(1.0, 0.80, 0.38))
	bv.add_child(_usage_label)

	# Small floating toggle hint top-center
	var hint_lbl := Label.new()
	hint_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	hint_lbl.offset_left = -220
	hint_lbl.offset_right = 220
	hint_lbl.offset_top = 10
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.text = "[Shift ค้าง] มือซ้าย | [Alt ค้าง] หมุนข้อมือ 3 แกน | [F/Space] หยิบ-โยน | [คลิกขวาค้าง] หันหัว | [H] HUD"
	hint_lbl.add_theme_font_size_override("font_size", 12)
	hint_lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 1.0, 0.88))
	hint_lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	hint_lbl.add_theme_constant_override("outline_size", 4)
	add_child(hint_lbl)

func _build_hand_telemetry_block(parent: VBoxContainer, title: String, accent: Color, bars_out: Array[ProgressBar]) -> Label:
	var hdr := Label.new()
	hdr.text = title
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.add_theme_color_override("font_color", accent)
	parent.add_child(hdr)

	var info := Label.new()
	info.text = "ท่ามือ: -\nรูปแบบ: -\nความเร็ว: 0.00 m/s | บิดข้อมือ: 0°"
	info.add_theme_font_size_override("font_size", 12)
	info.add_theme_color_override("font_color", Color(0.88, 0.92, 0.97))
	parent.add_child(info)

	var finger_names := ["โป้ง", "ชี้", "กลาง", "นาง", "ก้อย"]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	parent.add_child(row)

	var fill_sb := StyleBoxFlat.new()
	fill_sb.bg_color = accent
	fill_sb.set_corner_radius_all(3)
	var bg_sb := StyleBoxFlat.new()
	bg_sb.bg_color = Color(0.14, 0.18, 0.24, 0.9)
	bg_sb.set_corner_radius_all(3)

	for fn in finger_names:
		var col_box := VBoxContainer.new()
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", 2)
		row.add_child(col_box)

		var pb := ProgressBar.new()
		pb.min_value = 0.0
		pb.max_value = 100.0
		pb.value = 15.0
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 10)
		pb.add_theme_stylebox_override("fill", fill_sb)
		pb.add_theme_stylebox_override("background", bg_sb)
		col_box.add_child(pb)
		bars_out.append(pb)

		var fl := Label.new()
		fl.text = fn
		fl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fl.add_theme_font_size_override("font_size", 11)
		fl.add_theme_color_override("font_color", Color(0.75, 0.80, 0.88))
		col_box.add_child(fl)

	return info

func update_active_pattern(pattern_id: int, title_th: String, desc_th: String, usage_th: String, is_tour: bool) -> void:
	_title_label.text = title_th
	_desc_label.text = desc_th
	_usage_label.text = "การประยุกต์ใน Slek: %s" % usage_th
	for pid in _pattern_buttons:
		_style_button(_pattern_buttons[pid], pid == pattern_id)
	_style_button(_tour_btn, is_tour, Color(1.0, 0.62, 0.18))
	_manual_box.visible = (pattern_id == 0)

func update_active_camera(cam_index: int) -> void:
	for i in _cam_buttons.size():
		_style_button(_cam_buttons[i], i == cam_index)

func update_active_speed(speed_scale: float) -> void:
	for spd in _speed_buttons:
		_style_button(_speed_buttons[spd], is_equal_approx(spd, speed_scale), Color(0.35, 0.95, 0.58))

func update_trails_button(enabled: bool) -> void:
	_trails_on = enabled
	_trails_btn.text = "[T] เส้นทาง 3D: %s" % ("เปิด" if _trails_on else "ปิด")
	_style_button(_trails_btn, _trails_on, Color(0.22, 0.88, 1.0))

func update_physics_button(enabled: bool) -> void:
	_physics_on = enabled
	_physics_btn.text = "[P] ฟิสิกส์มือ: %s" % ("เปิด" if _physics_on else "ปิด")
	_style_button(_physics_btn, _physics_on, Color(0.32, 0.96, 0.56))

func update_hand_mode(mode_name: String) -> void:
	_hand_mode_btn.text = "[Tab] มือที่คุม: %s" % mode_name

func toggle_hud_visibility() -> void:
	_hud_visible = not _hud_visible
	_root.visible = _hud_visible

func _process(_delta: float) -> void:
	if player_rig == null:
		return

	# Check whether mouse pointer is hovering any interactive HUD panel
	var mouse_pos := get_viewport().get_mouse_position()
	var over_ui := false
	if _hud_visible:
		for p in _ui_panels:
			if p.visible and p.get_global_rect().has_point(mouse_pos):
				over_ui = true
				break
	player_rig.ui_hover_blocked = over_ui

	if not _hud_visible:
		return

	if _xr_status_lbl != null:
		if player_rig.is_openxr_active:
			_xr_status_lbl.text = "VR: Meta Quest 3 OpenXR เชื่อมต่อแล้ว"
		else:
			_xr_status_lbl.text = "VR: มุมมอง Quest 3 POV (ฟิสิกส์มือ %s)" % ("เปิด" if player_rig.physics_hands_enabled else "ปิด")

	_update_hand_block(player_rig.left_hand, _left_info_label, _left_bars)
	_update_hand_block(player_rig.right_hand, _right_info_label, _right_bars)

	# Hovered / held object summary
	var hint_parts: Array[String] = []
	for pair in [["ซ้าย", player_rig.left_hand], ["ขวา", player_rig.right_hand]]:
		var h: Node3D = pair[1]
		if h.held_object != null and h.held_object.has_method("is_slek_interactable"):
			hint_parts.append("%sถือ: %s" % [pair[0], h.held_object.display_name_th])
		elif h.hovered_object != null and h.hovered_object.has_method("is_slek_interactable"):
			hint_parts.append("%sใกล้: %s (%s)" % [pair[0], h.hovered_object.display_name_th, h.hovered_object.movement_hint_th])
	_hover_hint_label.text = " | ".join(hint_parts) if not hint_parts.is_empty() else "วัตถุใกล้/ถือ: เอื้อมมือไปที่อุปกรณ์บนโต๊ะเพื่อโต้ตอบ"

func _update_hand_block(hand: Node3D, lbl: Label, bars: Array[ProgressBar]) -> void:
	if hand == null:
		return
	var euler: Vector3 = hand.get_wrist_euler_deg()
	var contact_str := "ชน %.0f N" % hand.contact_force_n if hand.is_physically_colliding else "อิสระ"
	lbl.text = "ท่ามือ: %s\nรูปแบบ: %s\nเร็ว: %.2f m/s | บิด: %+.0f° | ฟิสิกส์: %s" % [
		hand.get_pose_name_th(),
		hand.detected_movement_pattern,
		hand.speed_mps,
		euler.z,
		contact_str,
	]
	for i in mini(5, bars.size()):
		bars[i].value = hand.current_curls[i] * 100.0
