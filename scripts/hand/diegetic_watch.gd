extends Node3D
class_name DiegeticWatch

## Diegetic Wristwatch UI attached to Dr. Ellie's left forearm (Sharples et al. 2025 [4]).
## Brightens and highlights automatically when the player lifts/rotates their left wrist toward the camera.

var _screen_mat: StandardMaterial3D
var _status_label: Label3D
var _detail_label: Label3D
var _hp_bar_mesh: MeshInstance3D
var _hp_bar_mat: StandardMaterial3D
var _glow_ring_mat: StandardMaterial3D

var _is_focused: bool = false
var _hp: int = 100
var _score: int = 0
var _pattern_text: String = "โหมดอิสระ (Manual)"
var _pose_text: String = "แบมือ (Open)"

func _ready() -> void:
	_build_watch_mesh()
	refresh_display()

func _build_watch_mesh() -> void:
	var font := load("res://resources/thai_font.tres") as Font

	# Wrist strap band
	var band := MeshInstance3D.new()
	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.088, 0.076, 0.056)
	band.mesh = band_mesh
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color(0.14, 0.16, 0.20)
	band_mat.roughness = 0.75
	band.material_override = band_mat
	add_child(band)

	# Armored watch housing on dorsal side (+Y)
	var bezel := MeshInstance3D.new()
	var bezel_mesh := BoxMesh.new()
	bezel_mesh.size = Vector3(0.086, 0.016, 0.098)
	bezel.mesh = bezel_mesh
	bezel.position = Vector3(0.0, 0.040, 0.0)
	var bezel_mat := StandardMaterial3D.new()
	bezel_mat.albedo_color = Color(0.22, 0.26, 0.32)
	bezel_mat.metallic = 0.4
	bezel_mat.roughness = 0.45
	bezel.material_override = bezel_mat
	add_child(bezel)

	# Glowing accent rim
	var rim := MeshInstance3D.new()
	var rim_mesh := BoxMesh.new()
	rim_mesh.size = Vector3(0.090, 0.005, 0.102)
	rim.mesh = rim_mesh
	rim.position = Vector3(0.0, 0.047, 0.0)
	_glow_ring_mat = StandardMaterial3D.new()
	_glow_ring_mat.albedo_color = Color(0.10, 0.75, 0.95)
	_glow_ring_mat.emission_enabled = true
	_glow_ring_mat.emission = Color(0.12, 0.82, 1.0)
	_glow_ring_mat.emission_energy_multiplier = 1.2
	rim.material_override = _glow_ring_mat
	add_child(rim)

	# Diegetic OLED screen face
	var screen := MeshInstance3D.new()
	var screen_mesh := QuadMesh.new()
	screen_mesh.size = Vector2(0.076, 0.086)
	screen.mesh = screen_mesh
	screen.position = Vector3(0.0, 0.050, 0.0)
	screen.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_screen_mat = StandardMaterial3D.new()
	_screen_mat.albedo_color = Color(0.03, 0.10, 0.14)
	_screen_mat.emission_enabled = true
	_screen_mat.emission = Color(0.04, 0.22, 0.28)
	_screen_mat.emission_energy_multiplier = 1.0
	screen.material_override = _screen_mat
	add_child(screen)

	# HP bar on screen
	_hp_bar_mesh = MeshInstance3D.new()
	var hp_quad := QuadMesh.new()
	hp_quad.size = Vector2(0.064, 0.009)
	_hp_bar_mesh.mesh = hp_quad
	_hp_bar_mesh.position = Vector3(0.0, 0.0512, -0.028)
	_hp_bar_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_hp_bar_mat = StandardMaterial3D.new()
	_hp_bar_mat.albedo_color = Color(0.15, 0.95, 0.45)
	_hp_bar_mat.emission_enabled = true
	_hp_bar_mat.emission = Color(0.15, 0.95, 0.45)
	_hp_bar_mat.emission_energy_multiplier = 1.6
	_hp_bar_mesh.material_override = _hp_bar_mat
	add_child(_hp_bar_mesh)

	# Main status readout (HP & Score)
	_status_label = Label3D.new()
	_status_label.font = font
	_status_label.pixel_size = 0.00055
	_status_label.font_size = 24
	_status_label.modulate = Color(0.65, 1.0, 0.82)
	_status_label.outline_size = 4
	_status_label.outline_modulate = Color(0.0, 0.05, 0.08)
	_status_label.position = Vector3(0.0, 0.0518, -0.011)
	_status_label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status_label)

	# Detailed telemetry on watch
	_detail_label = Label3D.new()
	_detail_label.font = font
	_detail_label.pixel_size = 0.00046
	_detail_label.font_size = 20
	_detail_label.modulate = Color(0.75, 0.93, 1.0)
	_detail_label.outline_size = 3
	_detail_label.outline_modulate = Color(0.0, 0.05, 0.08)
	_detail_label.position = Vector3(0.0, 0.0518, 0.017)
	_detail_label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_label.width = 155.0
	add_child(_detail_label)

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var screen_normal := global_transform.basis.y.normalized()
	var to_cam := (cam.global_position - global_position).normalized()
	var dist := cam.global_position.distance_to(global_position)
	var alignment := screen_normal.dot(to_cam)
	var focused := alignment > 0.48 and dist < 1.15
	if focused != _is_focused:
		_is_focused = focused
	var target_energy := 2.4 if _is_focused else 0.75
	_screen_mat.emission_energy_multiplier = lerpf(_screen_mat.emission_energy_multiplier, target_energy, 0.14)
	_glow_ring_mat.emission_energy_multiplier = lerpf(_glow_ring_mat.emission_energy_multiplier, 3.0 if _is_focused else 0.9, 0.14)
	var target_scale := 1.12 if _is_focused else 1.0
	scale = scale.lerp(Vector3.ONE * target_scale, 0.14)

func is_focused() -> bool:
	return _is_focused

func set_watch_data(hp: int, score: int, pattern_text: String, pose_text: String) -> void:
	_hp = clampi(hp, 0, 100)
	_score = score
	_pattern_text = pattern_text
	_pose_text = pose_text
	refresh_display()

func refresh_display() -> void:
	if _status_label == null:
		return
	_status_label.text = "HP %d  |  เป้า %d" % [_hp, _score]
	_detail_label.text = "%s\nท่า: %s" % [_pattern_text, _pose_text]
	var ratio := clampf(float(_hp) / 100.0, 0.05, 1.0)
	_hp_bar_mesh.scale.x = ratio
	var hp_col := Color(0.15, 0.95, 0.45) if _hp > 50 else (Color(1.0, 0.78, 0.15) if _hp > 25 else Color(1.0, 0.25, 0.25))
	_hp_bar_mat.albedo_color = hp_col
	_hp_bar_mat.emission = hp_col
