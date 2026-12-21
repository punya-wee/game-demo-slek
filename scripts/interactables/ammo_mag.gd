extends "res://scripts/interactables/physics_prop_base.gd"
class_name AmmoMag3D

## Jolt Physics Spare Magazine for Slek Pistol (Two-Handed Coordinated Reload).
## Physically grabbable with Left Hand; snaps cleanly into Pistol magwell when brought close.

var pistol_ref: Node3D

func _ready() -> void:
	mass = 0.25
	display_name_th = "แม็กกาซีนกระสุน (Spare Magazine — 0.25 kg)"
	movement_hint_th = "ใช้มือซ้ายหยิบ (Shift+F) แล้วเสียบเข้าด้ามปืนในมือขวา"
	preferred_pose = HandScript.HandPose.PINCH
	super._ready()
	_build_mesh()

func _build_mesh() -> void:
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.030, 0.108, 0.042)
	col.shape = bs
	add_child(col)

	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.028, 0.105, 0.040)
	body.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.14, 0.58, 0.76)
	mat.metallic = 0.45
	mat.roughness = 0.40
	body.material_override = mat
	add_child(body)

	var stripe := MeshInstance3D.new()
	var sm := BoxMesh.new()
	sm.size = Vector3(0.031, 0.016, 0.043)
	stripe.mesh = sm
	stripe.position = Vector3(0.0, 0.036, 0.0)
	var smat := StandardMaterial3D.new()
	smat.albedo_color = Color(0.18, 0.95, 1.0)
	smat.emission_enabled = true
	smat.emission = Color(0.18, 0.95, 1.0)
	smat.emission_energy_multiplier = 1.4
	stripe.material_override = smat
	add_child(stripe)

func on_grab_update(hand: Node3D, delta: float) -> void:
	super.on_grab_update(hand, delta)
	if pistol_ref != null and global_position.distance_to(pistol_ref.get_magwell_world_position()) < 0.11:
		pistol_ref.insert_magazine()
		on_grab_end(hand)
		reset_state()
