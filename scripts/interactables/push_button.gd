extends "res://scripts/interactables/interactable_base.gd"
class_name PushButton3D

## Tactile linear push-button (Poke / Press movement pattern from Slek Puzzle Stages 3 & 9).
## Responds both to direct index-fingertip touch and trigger press near the button.

signal pressed(button_id: int)

@export var button_id: int = 1
@export var button_color: Color = Color(0.18, 0.85, 0.55)
@export var button_label_text: String = "1"

var sfx: Node
var _cap: MeshInstance3D
var _cap_mat: StandardMaterial3D
var _press_depth: float = 0.0
var _target_depth: float = 0.0
var _is_lit: bool = false
var _cooldown: float = 0.0
var _hands_ref: Array = []

func _ready() -> void:
	display_name_th = "ปุ่มกด #%d (Push Button)" % button_id
	movement_hint_th = "ชี้นิ้วจิ้มแนวตรง หรือคลิกซ้ายเพื่อกด"
	preferred_pose = HandScript.HandPose.POINT
	_build_mesh()

func register_hands(left: Node3D, right: Node3D) -> void:
	_hands_ref = [left, right]

func _build_mesh() -> void:
	var font := load("res://resources/thai_font.tres") as Font

	# Housing bezel
	var base := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.088, 0.088, 0.024)
	base.mesh = bm
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.18, 0.21, 0.26)
	base_mat.roughness = 0.65
	base.material_override = base_mat
	add_child(base)

	# Depressible button cap (extends along +Z toward player)
	_cap = MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.068, 0.068, 0.026)
	_cap.mesh = cm
	_cap.position = Vector3(0.0, 0.0, 0.018)
	_cap_mat = StandardMaterial3D.new()
	_cap_mat.albedo_color = button_color * 0.72
	_cap_mat.emission_enabled = true
	_cap_mat.emission = button_color
	_cap_mat.emission_energy_multiplier = 0.45
	_cap.material_override = _cap_mat
	add_child(_cap)

	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = button_label_text
	lbl.font_size = 34
	lbl.pixel_size = 0.00072
	lbl.position = Vector3(0.0, 0.0, 0.015)
	lbl.modulate = Color(1.0, 1.0, 1.0)
	lbl.outline_size = 5
	var la := lbl.get_aabb()
	if la.size.x > 0.056 and la.size.x > 0.001:
		lbl.pixel_size *= (0.056 / la.size.x)
	_cap.add_child(lbl)

	# Interactable detection volume on layer 2
	var area := Area3D.new()
	area.collision_layer = 2
	area.collision_mask = 0
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.095, 0.095, 0.07)
	cs.shape = bs
	cs.position = Vector3(0.0, 0.0, 0.025)
	area.add_child(cs)
	add_child(area)

func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)

	# Check physical index fingertip poke proximity
	var touching := false
	for h in _hands_ref:
		if h == null or h.index_tip_marker == null:
			continue
		var local_tip := to_local(h.index_tip_marker.global_position)
		if absf(local_tip.x) < 0.044 and absf(local_tip.y) < 0.044 and local_tip.z > -0.01 and local_tip.z < 0.042:
			touching = true
			if _cooldown <= 0.0:
				trigger_press(h)

	if not touching:
		_target_depth = 0.0

	_press_depth = lerpf(_press_depth, _target_depth, minf(1.0, delta * 24.0))
	_cap.position.z = 0.018 - _press_depth

	var target_e := 2.4 if _is_lit else (1.0 if _is_hovered else 0.42)
	_cap_mat.emission_energy_multiplier = lerpf(_cap_mat.emission_energy_multiplier, target_e, minf(1.0, delta * 12.0))

func can_grab(_hand: Node3D) -> bool:
	return false

func on_trigger_press(hand: Node3D) -> void:
	trigger_press(hand)

func trigger_press(hand: Node3D = null) -> void:
	_target_depth = 0.015
	_press_depth = 0.015
	_is_lit = true
	_cooldown = 0.32
	if sfx != null:
		sfx.play("button_click", -8.0, 0.92 + float(button_id) * 0.12)
	pressed.emit(button_id)
	interacted.emit(self, hand)
	get_tree().create_timer(0.65).timeout.connect(func(): _is_lit = false)

func reset_state() -> void:
	super.reset_state()
	_is_lit = false
	_target_depth = 0.0
	_press_depth = 0.0
