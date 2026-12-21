extends "res://scripts/interactables/interactable_base.gd"
class_name RotaryValve3D

## Rotary power-routing valve/dial (Wrist Supination/Pronation Twist movement pattern).
## Rotates smoothly as the player twists their wrist (Z/X keys or VR wrist roll).

signal valve_rotated(normalized_power: float, angle_deg: float)

var sfx: Node
var current_angle_deg: float = 0.0 # 0 to 240 deg

var _wheel_pivot: Node3D
var _wheel_mat: StandardMaterial3D
var _power_bar_mesh: MeshInstance3D
var _power_bar_mat: StandardMaterial3D
var _prev_hand_roll: float = 0.0
var _last_tick_step: int = 0

func _ready() -> void:
	display_name_th = "วาล์วหมุนปรับพลังงาน (Rotary Valve)"
	movement_hint_th = "กำมือจับ (F) แล้วบิดข้อมือ (Z/X) เพื่อหมุน"
	preferred_pose = HandScript.HandPose.GRIP
	_build_mesh()

func _build_mesh() -> void:
	# Base plate
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.095
	bm.bottom_radius = 0.105
	bm.height = 0.025
	bm.radial_segments = 14
	base.mesh = bm
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.20, 0.22, 0.27)
	base_mat.roughness = 0.65
	base.material_override = base_mat
	add_child(base)

	# Glowing rotational guide ring around base
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.088
	tm.outer_radius = 0.098
	tm.rings = 16
	tm.ring_segments = 6
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.015, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.16, 0.84, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.16, 0.84, 1.0)
	ring_mat.emission_energy_multiplier = 0.8
	ring.material_override = ring_mat
	add_child(ring)

	# Rotating valve wheel
	_wheel_pivot = Node3D.new()
	_wheel_pivot.name = "ValveWheel"
	_wheel_pivot.position = Vector3(0.0, 0.055, 0.0)
	add_child(_wheel_pivot)

	_wheel_mat = StandardMaterial3D.new()
	_wheel_mat.albedo_color = Color(0.96, 0.72, 0.14)
	_wheel_mat.emission_enabled = true
	_wheel_mat.emission = Color(0.96, 0.72, 0.14)
	_wheel_mat.emission_energy_multiplier = 0.35

	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.025
	hm.bottom_radius = 0.028
	hm.height = 0.048
	hm.radial_segments = 10
	hub.mesh = hm
	hub.material_override = _wheel_mat
	_wheel_pivot.add_child(hub)

	var rim := MeshInstance3D.new()
	var rtm := TorusMesh.new()
	rtm.inner_radius = 0.060
	rtm.outer_radius = 0.080
	rtm.rings = 16
	rtm.ring_segments = 8
	rim.mesh = rtm
	rim.position = Vector3(0.0, 0.012, 0.0)
	rim.material_override = _wheel_mat
	_wheel_pivot.add_child(rim)

	# 3 Spokes + bright indicator fin so rotation angle is unmistakably clear
	for i in 3:
		var spoke := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.016, 0.014, 0.072)
		spoke.mesh = sm
		var a := deg_to_rad(float(i) * 120.0)
		spoke.position = Vector3(sin(a) * 0.036, 0.012, cos(a) * 0.036)
		spoke.rotation = Vector3(0.0, a, 0.0)
		spoke.material_override = _wheel_mat
		_wheel_pivot.add_child(spoke)

	var marker := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.020, 0.024, 0.038)
	marker.mesh = mm
	marker.position = Vector3(0.0, 0.026, -0.068)
	var m_mat := StandardMaterial3D.new()
	m_mat.albedo_color = Color(0.15, 1.0, 0.65)
	m_mat.emission_enabled = true
	m_mat.emission = Color(0.15, 1.0, 0.65)
	m_mat.emission_energy_multiplier = 2.0
	marker.material_override = m_mat
	_wheel_pivot.add_child(marker)

	# Power output meter bar behind valve
	_power_bar_mesh = MeshInstance3D.new()
	var pbm := BoxMesh.new()
	pbm.size = Vector3(0.14, 0.016, 0.018)
	_power_bar_mesh.mesh = pbm
	_power_bar_mesh.position = Vector3(0.0, 0.025, -0.12)
	_power_bar_mat = StandardMaterial3D.new()
	_power_bar_mat.albedo_color = Color(0.16, 0.90, 1.0)
	_power_bar_mat.emission_enabled = true
	_power_bar_mat.emission = Color(0.16, 0.90, 1.0)
	_power_bar_mat.emission_energy_multiplier = 1.6
	_power_bar_mesh.material_override = _power_bar_mat
	add_child(_power_bar_mesh)

	# Grab detection area on layer 2
	var area := Area3D.new()
	area.collision_layer = 2
	area.collision_mask = 0
	var cs := CollisionShape3D.new()
	var ss := SphereShape3D.new()
	ss.radius = 0.095
	cs.shape = ss
	cs.position = Vector3(0.0, 0.055, 0.0)
	area.add_child(cs)
	add_child(area)

	set_valve_angle(0.0)

func get_wheel_world_position() -> Vector3:
	return _wheel_pivot.global_position

func on_grab_start(hand: Node3D) -> void:
	super.on_grab_start(hand)
	_prev_hand_roll = hand.get_wrist_euler_deg().z

func on_grab_update(hand: Node3D, _delta: float) -> void:
	var cur_roll: float = hand.get_wrist_euler_deg().z
	var delta_roll := wrapf(cur_roll - _prev_hand_roll, -180.0, 180.0)
	_prev_hand_roll = cur_roll
	if absf(delta_roll) > 0.05:
		set_valve_angle(current_angle_deg - delta_roll * 1.35)

func set_valve_angle(angle_deg: float) -> void:
	current_angle_deg = clampf(angle_deg, 0.0, 240.0)
	_wheel_pivot.rotation_degrees = Vector3(0.0, -current_angle_deg, 0.0)
	var norm := current_angle_deg / 240.0
	_power_bar_mesh.scale.x = maxf(0.08, norm)
	var c := Color(0.16, 0.84, 1.0).lerp(Color(0.20, 1.0, 0.45), norm)
	_power_bar_mat.albedo_color = c
	_power_bar_mat.emission = c

	var step := int(current_angle_deg / 30.0)
	if step != _last_tick_step:
		_last_tick_step = step
		if sfx != null:
			sfx.play("dial_tick", -11.0, 0.85 + norm * 0.55)
		valve_rotated.emit(norm, current_angle_deg)

func _process(delta: float) -> void:
	var e := 1.2 if holding_hand != null else (0.75 if _is_hovered else 0.30)
	_wheel_mat.emission_energy_multiplier = lerpf(_wheel_mat.emission_energy_multiplier, e, minf(1.0, delta * 12.0))

func reset_state() -> void:
	super.reset_state()
	_last_tick_step = 0
	set_valve_angle(0.0)
