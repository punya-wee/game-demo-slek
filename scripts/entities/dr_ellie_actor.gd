extends CharacterBody3D
class_name DrEllieActor

## Protagonist actor wrapper for Dr. Ellie (1.62m) with subtle breathing idle.

@export var max_hp: float = 100.0
@export var breath_speed: float = 1.85

var hp: float = 100.0
var _time: float = 0.0
var _model_root: Node3D
var _base_scale: Vector3 = Vector3.ONE

func _ready() -> void:
	hp = max_hp
	_model_root = get_node_or_null("ModelRoot") as Node3D
	if _model_root:
		_base_scale = _model_root.scale

func _process(delta: float) -> void:
	_time += delta
	if _model_root:
		var b := sin(_time * breath_speed) * 0.008
		_model_root.scale = Vector3(_base_scale.x, _base_scale.y * (1.0 + b), _base_scale.z)
