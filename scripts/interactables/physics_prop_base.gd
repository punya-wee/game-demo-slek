extends RigidBody3D
class_name PhysicsPropBase

const HandScript := preload("res://scripts/hand/articulated_hand.gd")

## Base Jolt Physics RigidBody3D interactable for Slek VR.
## Supports real gravity, hand pushing, collision with desks/walls/props,
## 6-DOF velocity-tracked spring grabbing (so held items still feel physical!),
## and natural velocity-inherited throwing on release.

signal interacted(interactable: Node3D, hand: Node3D)

@export var display_name_th: String = "วัตถุฟิสิกส์"
@export var movement_hint_th: String = "ผลักด้วยมือ หรือกด F / บีบ Grip เพื่อหยิบและโยน"
@export var preferred_pose: int = HandScript.HandPose.GRIP
@export var grab_local_offset: Vector3 = Vector3.ZERO
@export var grab_local_rot_deg: Vector3 = Vector3.ZERO
@export var throw_boost: float = 1.25

var holding_hand: Node3D = null
var _is_hovered: bool = false
var _home_transform: Transform3D
var _is_docked: bool = false
var _choreographer_locked: bool = false

func _ready() -> void:
	collision_layer = 2 | 8 # Interactables (2) + PhysicsProps (8)
	collision_mask = 1 | 4 | 8 | 16 # WorldStatic (1) + PhysicsHands (4) + PhysicsProps (8) + DrEllieSolidBody (16)
	continuous_cd = true
	linear_damp = 0.25
	angular_damp = 0.45
	var pmat := PhysicsMaterial.new()
	pmat.friction = 0.72
	pmat.bounce = 0.22
	physics_material_override = pmat
	_home_transform = global_transform

func is_slek_interactable() -> bool:
	return true

func get_preferred_hand_pose() -> int:
	return preferred_pose

func on_hover_changed(hovered: bool) -> void:
	_is_hovered = hovered

func can_grab(_hand: Node3D) -> bool:
	return true

func set_home_transform(xform: Transform3D) -> void:
	_home_transform = xform
	global_transform = xform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO

func set_choreographer_locked(locked: bool) -> void:
	_choreographer_locked = locked
	if locked:
		freeze = true
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
	elif not _is_docked:
		freeze = false

func on_grab_start(hand: Node3D) -> void:
	holding_hand = hand
	hand.held_object = self
	_is_docked = false
	if not _choreographer_locked:
		freeze = false
		gravity_scale = 0.0
	if hand.has_method("set_collision_exception_for"):
		hand.set_collision_exception_for(self, true)
	interacted.emit(self, hand)

func on_grab_update(hand: Node3D, delta: float) -> void:
	if hand == null:
		return
	var target_xform := _compute_grab_target_transform(hand)
	if freeze or _choreographer_locked:
		global_transform = global_transform.interpolate_with(target_xform, minf(1.0, delta * 28.0))
		return

	# Smooth 6-DOF physics velocity servo (rock-steady in hand, respects mass & collisions!)
	var dt := maxf(delta, 0.005)
	var pos_err := target_xform.origin - global_position
	var max_spd := clampf(10.0 / maxf(0.50, sqrt(mass)), 5.0, 14.0)
	var desired_lin := Vector3.ZERO
	if pos_err.length() > 0.0008:
		desired_lin = (pos_err * 20.0).limit_length(max_spd)
	linear_velocity = linear_velocity.lerp(desired_lin, 0.55)

	var target_q := target_xform.basis.orthonormalized().get_rotation_quaternion()
	var cur_q := global_transform.basis.orthonormalized().get_rotation_quaternion()
	var err_q := target_q * cur_q.inverse()
	if err_q.w < 0.0:
		err_q = -err_q
	var ang := err_q.get_angle()
	var desired_ang := Vector3.ZERO
	if ang > 0.003:
		var ax := err_q.get_axis()
		if ax.length_squared() > 0.0001:
			desired_ang = (ax.normalized() * (ang / dt) * 0.32).limit_length(14.0)
	angular_velocity = angular_velocity.lerp(desired_ang, 0.50)

func _compute_grab_target_transform(hand: Node3D) -> Transform3D:
	var gp_xform: Transform3D = hand.grab_point.global_transform
	var rot_basis := Basis.from_euler(Vector3(
		deg_to_rad(grab_local_rot_deg.x),
		deg_to_rad(grab_local_rot_deg.y),
		deg_to_rad(grab_local_rot_deg.z)
	))
	var final_basis := gp_xform.basis * rot_basis
	var final_origin := gp_xform.origin + gp_xform.basis * grab_local_offset
	return Transform3D(final_basis, final_origin)

func on_grab_end(hand: Node3D) -> void:
	var release_vel := Vector3.ZERO
	if hand != null:
		release_vel = hand.linear_velocity * throw_boost
		if hand.has_method("set_collision_exception_for"):
			hand.set_collision_exception_for(self, false)
	if holding_hand == hand:
		holding_hand = null
	if hand != null and hand.held_object == self:
		hand.held_object = null
	if not _choreographer_locked and not _is_docked:
		gravity_scale = 1.0
		freeze = false
		if release_vel.length() > 0.25:
			linear_velocity = release_vel.limit_length(11.0)

func on_trigger_press(_hand: Node3D) -> void:
	pass

func on_trigger_release(_hand: Node3D) -> void:
	pass

func reset_state() -> void:
	if holding_hand != null:
		on_grab_end(holding_hand)
	_is_docked = false
	gravity_scale = 1.0
	freeze = _choreographer_locked
	global_transform = _home_transform
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
