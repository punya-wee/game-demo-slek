extends Area3D
class_name AcidGlobProjectile

## Shootable glowing Acid Glob projectile fired by Spitter S-02.
## Can be intercepted mid-air by the player's pistol in VR!

signal intercepted()
signal impacted(target: Node)

@export var speed: float = 7.5
@export var damage: float = 14.0
@export var lifetime: float = 5.0

var velocity: Vector3 = Vector3.ZERO
var _age: float = 0.0
var _mesh_root: Node3D

func _ready() -> void:
	_mesh_root = get_node_or_null("ModelRoot") as Node3D
	body_entered.connect(_on_body_entered)

func launch(direction: Vector3) -> void:
	velocity = direction.normalized() * speed
	if velocity.length_squared() > 0.001:
		look_at(global_position + velocity, Vector3.UP)

func _physics_process(delta: float) -> void:
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	global_position += velocity * delta
	if _mesh_root:
		_mesh_root.rotate_z(delta * 4.5)

func intercept_shot() -> void:
	intercepted.emit()
	queue_free()

func _on_body_entered(body: Node) -> void:
	impacted.emit(body)
	queue_free()
