extends "res://scripts/interactables/physics_prop_base.gd"
class_name EnergyFuse3D

## Precision pinch-grabbable Jolt Physics Energy Fuse Cell + Power Socket.
## Can be physically pushed, dropped with bounce, picked up with pinch, and snapped into socket.

signal fuse_inserted(inserted: bool)

var sfx: Node
var socket_node: Node3D
var is_inserted: bool = false

var _core_mat: StandardMaterial3D
var _socket_ring_mat: StandardMaterial3D

func _ready() -> void:
	mass = 0.35
	display_name_th = "ฟิวส์พลังงาน (Energy Fuse — 0.35 kg)"
	movement_hint_th = "จีบนิ้วหยิบ (F) แล้วยกเสียบเข้าช่องจ่ายไฟ"
	preferred_pose = HandScript.HandPose.PINCH
	super._ready()
	_build_fuse_mesh()

func setup_home_and_socket(home_xform: Transform3D, socket_world_pos: Vector3) -> void:
	set_home_transform(home_xform)
	_build_socket_at(socket_world_pos)

func _build_fuse_mesh() -> void:
	var col := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = 0.028
	cs.height = 0.138
	col.shape = cs
	add_child(col)

	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.24, 0.27, 0.34)
	cap_mat.metallic = 0.55
	cap_mat.roughness = 0.38

	_core_mat = StandardMaterial3D.new()
	_core_mat.albedo_color = Color(0.18, 0.90, 1.0)
	_core_mat.emission_enabled = true
	_core_mat.emission = Color(0.18, 0.90, 1.0)
	_core_mat.emission_energy_multiplier = 1.4

	var core := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.022
	cm.bottom_radius = 0.022
	cm.height = 0.115
	cm.radial_segments = 10
	core.mesh = cm
	core.material_override = _core_mat
	add_child(core)

	for sy in [-0.056, 0.056]:
		var cap := MeshInstance3D.new()
		var capm := CylinderMesh.new()
		capm.top_radius = 0.028
		capm.bottom_radius = 0.028
		capm.height = 0.026
		capm.radial_segments = 10
		cap.mesh = capm
		cap.position = Vector3(0.0, sy, 0.0)
		cap.material_override = cap_mat
		add_child(cap)

func _build_socket_at(world_pos: Vector3) -> void:
	socket_node = Node3D.new()
	socket_node.name = "FusePowerSocket"
	get_parent().add_child(socket_node)
	socket_node.global_position = world_pos

	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.052
	bm.bottom_radius = 0.058
	bm.height = 0.055
	bm.radial_segments = 12
	base.mesh = bm
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = Color(0.18, 0.21, 0.27)
	base_mat.roughness = 0.65
	base.material_override = base_mat
	socket_node.add_child(base)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.032
	tm.outer_radius = 0.048
	tm.rings = 14
	tm.ring_segments = 6
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.030, 0.0)
	_socket_ring_mat = StandardMaterial3D.new()
	_socket_ring_mat.albedo_color = Color(1.0, 0.62, 0.14)
	_socket_ring_mat.emission_enabled = true
	_socket_ring_mat.emission = Color(1.0, 0.62, 0.14)
	_socket_ring_mat.emission_energy_multiplier = 1.6
	ring.material_override = _socket_ring_mat
	socket_node.add_child(ring)

func get_socket_world_position() -> Vector3:
	return socket_node.global_position + Vector3(0.0, 0.068, 0.0) if socket_node != null else global_position

func on_grab_start(hand: Node3D) -> void:
	super.on_grab_start(hand)
	if is_inserted:
		is_inserted = false
		_update_socket_color()
		fuse_inserted.emit(false)

func on_grab_end(hand: Node3D) -> void:
	super.on_grab_end(hand)
	if socket_node != null and global_position.distance_to(get_socket_world_position()) < 0.14:
		snap_into_socket()

func snap_into_socket() -> void:
	if socket_node == null:
		return
	_is_docked = true
	freeze = true
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	global_position = get_socket_world_position()
	global_rotation = Vector3.ZERO
	is_inserted = true
	_update_socket_color()
	if sfx != null:
		sfx.play("fuse_snap", -7.0)
	fuse_inserted.emit(true)

func _update_socket_color() -> void:
	if _socket_ring_mat == null:
		return
	var col := Color(0.18, 1.0, 0.48) if is_inserted else Color(1.0, 0.62, 0.14)
	_socket_ring_mat.albedo_color = col
	_socket_ring_mat.emission = col
	_core_mat.emission_energy_multiplier = 2.6 if is_inserted else 1.4

func reset_state() -> void:
	is_inserted = false
	super.reset_state()
	_update_socket_color()
