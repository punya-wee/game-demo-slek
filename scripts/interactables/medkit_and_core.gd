extends "res://scripts/interactables/physics_prop_base.gd"
class_name MedkitAndCoreItem

## Real Jolt Physics Slek Medkit (Bring-to-Chest Heal) or Throwable Energy Core.

signal item_used(item_name: String)

@export var is_medkit: bool = true
@export var start_docked: bool = false

var sfx: Node
var player_rig: Node3D
var _mesh_mat: StandardMaterial3D

func _ready() -> void:
	if is_medkit:
		mass = 0.65
		display_name_th = "ชุดปฐมพยาบาล (Medkit — 0.65 kg)"
		movement_hint_th = "หยิบ (F) แล้วนำมาใกล้หน้าอก/ข้อมือเพื่อฟื้นฟู HP"
		preferred_pose = HandScript.HandPose.GRIP
	else:
		mass = 0.40
		display_name_th = "ลูกบาศก์พลังงาน (Energy Core — 0.40 kg)"
		movement_hint_th = "ผลักด้วยมือ หรือหยิบ (F) แล้วเหวี่ยงโยนด้วยแรงฟิสิกส์จริง"
		preferred_pose = HandScript.HandPose.GRIP
	super._ready()
	_build_mesh()
	if start_docked:
		_dock_at_home()

func _dock_at_home() -> void:
	_is_docked = true
	gravity_scale = 0.0
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_transform = _home_transform
	reset_physics_interpolation()

func set_home_transform(xform: Transform3D) -> void:
	super.set_home_transform(xform)
	if start_docked:
		_dock_at_home()

func reset_state() -> void:
	super.reset_state()
	if start_docked:
		_dock_at_home()

func _build_mesh() -> void:
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()

	if is_medkit:
		bs.size = Vector3(0.14, 0.075, 0.11)
		col.shape = bs
		add_child(col)

		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.14, 0.075, 0.11)
		box.mesh = bm
		_mesh_mat = StandardMaterial3D.new()
		_mesh_mat.albedo_color = Color(0.95, 0.96, 0.98)
		_mesh_mat.roughness = 0.55
		box.material_override = _mesh_mat
		add_child(box)

		var red_mat := StandardMaterial3D.new()
		red_mat.albedo_color = Color(0.95, 0.16, 0.20)
		red_mat.emission_enabled = true
		red_mat.emission = Color(0.95, 0.16, 0.20)
		red_mat.emission_energy_multiplier = 0.9

		var c1 := MeshInstance3D.new()
		var cm1 := BoxMesh.new()
		cm1.size = Vector3(0.06, 0.012, 0.02)
		c1.mesh = cm1
		c1.position = Vector3(0.0, 0.040, 0.0)
		c1.material_override = red_mat
		add_child(c1)

		var c2 := MeshInstance3D.new()
		var cm2 := BoxMesh.new()
		cm2.size = Vector3(0.02, 0.012, 0.06)
		c2.mesh = cm2
		c2.position = Vector3(0.0, 0.040, 0.0)
		c2.material_override = red_mat
		add_child(c2)
	else:
		bs.size = Vector3(0.095, 0.095, 0.095)
		col.shape = bs
		add_child(col)

		var cube := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(0.095, 0.095, 0.095)
		cube.mesh = cm
		_mesh_mat = StandardMaterial3D.new()
		_mesh_mat.albedo_color = Color(0.68, 0.30, 1.0)
		_mesh_mat.emission_enabled = true
		_mesh_mat.emission = Color(0.68, 0.30, 1.0)
		_mesh_mat.emission_energy_multiplier = 1.1
		cube.material_override = _mesh_mat
		add_child(cube)

func on_grab_update(hand: Node3D, delta: float) -> void:
	super.on_grab_update(hand, delta)
	if is_medkit and player_rig != null:
		# Realistic medkit rule: only consume when player is actually injured (HP < max_hp)!
		if player_rig.player_hp >= player_rig.max_player_hp:
			return
		var chest_pos := player_rig.to_global(Vector3(0.0, 1.25 - player_rig._current_crouch_drop, -0.18))
		if global_position.distance_to(chest_pos) < 0.30:
			player_rig.heal_player(35)
			item_used.emit("ชุดปฐมพยาบาล (+35 HP)")
			on_grab_end(hand)
			reset_state()
