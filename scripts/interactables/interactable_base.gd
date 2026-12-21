extends Node3D
class_name InteractableBase

const HandScript := preload("res://scripts/hand/articulated_hand.gd")

## Base class for all Slek hand-interactive objects (buttons, levers, valves, fuses, weapons, items).

signal interacted(interactable: Node3D, hand: Node3D)

@export var display_name_th: String = "วัตถุโต้ตอบ"
@export var movement_hint_th: String = "กำมือ (F) เพื่อหยิบจับ"
@export var preferred_pose: int = HandScript.HandPose.GRIP

var holding_hand: Node3D = null
var _is_hovered: bool = false

func is_slek_interactable() -> bool:
	return true

func get_preferred_hand_pose() -> int:
	return preferred_pose

func on_hover_changed(hovered: bool) -> void:
	_is_hovered = hovered

func can_grab(_hand: Node3D) -> bool:
	return true

func on_grab_start(hand: Node3D) -> void:
	holding_hand = hand
	hand.held_object = self
	interacted.emit(self, hand)

func on_grab_update(_hand: Node3D, _delta: float) -> void:
	pass

func on_grab_end(hand: Node3D) -> void:
	if holding_hand == hand:
		holding_hand = null
	if hand != null and hand.held_object == self:
		hand.held_object = null

func on_trigger_press(_hand: Node3D) -> void:
	pass

func on_trigger_release(_hand: Node3D) -> void:
	pass

func reset_state() -> void:
	if holding_hand != null:
		on_grab_end(holding_hand)
