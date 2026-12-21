extends "res://scripts/interactables/physics_prop_base.gd"
class_name PhysicsLabBlock

## Stackable / pushable / throwable Jolt Physics lab block for testing hand collisions,
## weight perception (light vs heavy), stacking, and physics throwing in Quest 3 POV.

@export var block_size: Vector3 = Vector3(0.085, 0.085, 0.085)
@export var block_color: Color = Color(0.68, 0.30, 1.0)
@export var block_mass: float = 0.45
@export var label_text: String = "0.45 kg"

func _ready() -> void:
	mass = block_mass
	preferred_pose = HandScript.HandPose.GRIP
	super._ready()
	_build_mesh_and_collider()

func _build_mesh_and_collider() -> void:
	var font := load("res://resources/thai_font.tres") as Font

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = block_size
	col.shape = bs
	add_child(col)

	var mesh_inst := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = block_size
	mesh_inst.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = block_color
	mat.emission_enabled = true
	mat.emission = block_color
	mat.emission_energy_multiplier = 0.45
	mat.roughness = 0.45
	mesh_inst.material_override = mat
	add_child(mesh_inst)

	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = label_text
	lbl.font_size = 20
	lbl.pixel_size = 0.00075
	lbl.position = Vector3(0.0, 0.0, block_size.z * 0.5 + 0.002)
	lbl.modulate = Color(1.0, 1.0, 1.0)
	lbl.outline_size = 4
	add_child(lbl)
