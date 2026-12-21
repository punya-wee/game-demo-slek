extends "res://scripts/interactables/interactable_base.gd"
class_name PullLever3D

## Hinged 90-degree breaker lever (Curved Arc Pull movement pattern).
## Renders a translucent 3D arc guide so the user sees the exact rotational trajectory.

signal lever_toggled(is_down: bool, normalized_value: float)

var sfx: Node
var lever_angle_deg: float = 45.0 # +45 (UP / OFF) to -45 (DOWN / ON)
var is_pulled_down: bool = false

var _pivot: Node3D
var _handle_grip: Node3D
var _handle_mat: StandardMaterial3D
var _status_led_mat: StandardMaterial3D
var _last_snapped_state: bool = false

func _ready() -> void:
	display_name_th = "คันโยกเบรกเกอร์ (Breaker Lever)"
	movement_hint_th = "กำมือจับ (F) แล้วดึงลงตามแนวโค้ง 90°"
	preferred_pose = HandScript.HandPose.GRIP
	_build_mesh()

func _build_mesh() -> void:
	var dark_mat := StandardMaterial3D.new()
	dark_mat.albedo_color = Color(0.20, 0.23, 0.28)
	dark_mat.roughness = 0.65

	# Wall/console mounting box
	var mount := MeshInstance3D.new()
	var mm := BoxMesh.new()
	mm.size = Vector3(0.11, 0.22, 0.05)
	mount.mesh = mm
	mount.material_override = dark_mat
	add_child(mount)

	# Status LED at top of housing
	var led := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.065, 0.022, 0.014)
	led.mesh = lm
	led.position = Vector3(0.0, 0.082, 0.028)
	_status_led_mat = StandardMaterial3D.new()
	_status_led_mat.albedo_color = Color(1.0, 0.25, 0.18)
	_status_led_mat.emission_enabled = true
	_status_led_mat.emission = Color(1.0, 0.25, 0.18)
	_status_led_mat.emission_energy_multiplier = 1.6
	led.material_override = _status_led_mat
	add_child(led)

	# Translucent 3D arc guide showing the 90-degree pull curve!
	_build_arc_guide()

	# Hinged lever arm pivot
	_pivot = Node3D.new()
	_pivot.name = "LeverPivot"
	_pivot.position = Vector3(0.0, -0.01, 0.02)
	add_child(_pivot)

	var rod := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.011
	rm.bottom_radius = 0.011
	rm.height = 0.20
	rm.radial_segments = 8
	rod.mesh = rm
	rod.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	rod.position = Vector3(0.0, 0.0, 0.10)
	var metal_mat := StandardMaterial3D.new()
	metal_mat.albedo_color = Color(0.68, 0.72, 0.78)
	metal_mat.metallic = 0.65
	metal_mat.roughness = 0.35
	rod.material_override = metal_mat
	_pivot.add_child(rod)

	_handle_grip = Node3D.new()
	_handle_grip.name = "HandleGrip"
	_handle_grip.position = Vector3(0.0, 0.0, 0.20)
	_pivot.add_child(_handle_grip)

	var handle_mesh := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.020
	hm.bottom_radius = 0.020
	hm.height = 0.115
	hm.radial_segments = 10
	handle_mesh.mesh = hm
	handle_mesh.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	_handle_mat = StandardMaterial3D.new()
	_handle_mat.albedo_color = Color(0.95, 0.32, 0.14)
	_handle_mat.emission_enabled = true
	_handle_mat.emission = Color(0.95, 0.32, 0.14)
	_handle_mat.emission_energy_multiplier = 0.35
	handle_mesh.material_override = _handle_mat
	_handle_grip.add_child(handle_mesh)

	# Detection area on layer 2
	var area := Area3D.new()
	area.collision_layer = 2
	area.collision_mask = 0
	var cs := CollisionShape3D.new()
	var ss := SphereShape3D.new()
	ss.radius = 0.085
	cs.shape = ss
	area.add_child(cs)
	_handle_grip.add_child(area)

	set_lever_angle(45.0)

func _build_arc_guide() -> void:
	var guide_mesh := ImmediateMesh.new()
	guide_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var radius := 0.20
	var col := Color(1.0, 0.72, 0.20, 0.75)
	for i in 19:
		var a_deg := lerpf(-45.0, 45.0, float(i) / 18.0)
		var a := deg_to_rad(a_deg)
		guide_mesh.surface_set_color(col)
		guide_mesh.surface_add_vertex(Vector3(0.068, sin(a) * radius - 0.01, cos(a) * radius + 0.02))
	guide_mesh.surface_end()
	var inst := MeshInstance3D.new()
	inst.mesh = guide_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	inst.material_override = mat
	add_child(inst)

func get_handle_world_position() -> Vector3:
	return _handle_grip.global_position

func set_lever_angle(angle_deg: float) -> void:
	lever_angle_deg = clampf(angle_deg, -45.0, 45.0)
	# +45 deg tilts rod UP (+Y), -45 deg tilts rod DOWN (-Y) -> rotation around X is -angle
	_pivot.rotation_degrees = Vector3(-lever_angle_deg, 0.0, 0.0)
	is_pulled_down = lever_angle_deg < -10.0
	var norm := inverse_lerp(45.0, -45.0, lever_angle_deg)
	var led_col := Color(0.18, 0.96, 0.45) if is_pulled_down else Color(1.0, 0.28, 0.18)
	_status_led_mat.albedo_color = led_col
	_status_led_mat.emission = led_col
	if is_pulled_down != _last_snapped_state:
		_last_snapped_state = is_pulled_down
		if sfx != null:
			sfx.play("lever_clunk", -7.0, 0.85 if is_pulled_down else 1.15)
		lever_toggled.emit(is_pulled_down, norm)

func on_grab_update(hand: Node3D, _delta: float) -> void:
	var local_hand := to_local(hand.grab_point.global_position) - _pivot.position
	var ang_rad := atan2(local_hand.y, maxf(0.05, local_hand.z))
	set_lever_angle(rad_to_deg(ang_rad))

func _process(delta: float) -> void:
	var e := 1.2 if holding_hand != null else (0.75 if _is_hovered else 0.30)
	_handle_mat.emission_energy_multiplier = lerpf(_handle_mat.emission_energy_multiplier, e, minf(1.0, delta * 12.0))

func reset_state() -> void:
	super.reset_state()
	_last_snapped_state = false
	set_lever_angle(45.0)
