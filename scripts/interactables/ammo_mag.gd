extends "res://scripts/interactables/physics_prop_base.gd"
class_name AmmoMag3D

## Jolt Physics Spare Magazine for Ares Station Weapons (Two-Handed Coordinated Reload).
## Uses custom weapon_pistol_mag.glb; snaps cleanly into any held SlekWeapon3D or SlekPistol3D magwell!

const MAG_GLB := preload("res://assets/models/weapon_pistol_mag.glb")

@export var start_docked: bool = false

var pistol_ref: Node3D
var weapon_refs: Array[Node3D] = []


func _ready() -> void:
	mass = 0.25
	display_name_th = "แม็กกาซีนกระสุน Ares (Spare Magazine — 0.25 kg)"
	movement_hint_th = "ใช้มือซ้ายหยิบ (Shift+F / Grip) แล้วเสียบเข้าช่องแม็กปืนในมือขวา"
	preferred_pose = HandScript.HandPose.PINCH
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
	bs.size = Vector3(0.032, 0.112, 0.046)
	col.shape = bs
	add_child(col)

	var model := MAG_GLB.instantiate() as Node3D
	model.name = "MagModelGLB"
	add_child(model)


func on_grab_update(hand: Node3D, delta: float) -> void:
	super.on_grab_update(hand, delta)
	var candidates: Array[Node3D] = []
	if pistol_ref != null and is_instance_valid(pistol_ref):
		candidates.append(pistol_ref)
	for w in weapon_refs:
		if is_instance_valid(w) and not candidates.has(w):
			candidates.append(w)
	for w in candidates:
		if w.has_method("get_magwell_world_position") and w.has_method("insert_magazine"):
			if global_position.distance_to(w.get_magwell_world_position()) < 0.14:
				w.insert_magazine()
				on_grab_end(hand)
				reset_state()
				return
