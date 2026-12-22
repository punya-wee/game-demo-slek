extends CharacterBody3D
class_name SlekMonsterActor

## Base controller for all rigged & animated SLEK Mars Bio-Horror monsters.
## Auto-discovers the imported glTF Skeleton3D + AnimationPlayer inside ModelRoot/Mesh,
## provides crossfaded animation playback, zone-aware hit processing, stun/knockback support,
## VFX cleanup on reset, and clean combat signals for VR & Showcase testing.

signal damaged(amount: float, is_weakpoint: bool, remaining_hp: float)
signal defeated(specimen_id: String)
signal player_attacked(damage: float, effect_type: String, effect_duration: float)
signal state_changed(state_name: String)

const LOOPING_CLIPS: Array[String] = [
	"idle",
	"sprint",
	"waddle_walk",
	"heavy_stomp_walk",
	"enrage_charge",
	"knee_stagger",
	"knee_stagger_loop",
]

@export var specimen_id: String = "S-01"
@export var display_name: String = "Runner"
@export var max_hp: float = 100.0
@export var weakpoint_multiplier: float = 2.0
@export var ai_active: bool = false
@export var stun_resistance: float = 0.0
@export var gravity_accel: float = 18.0
@export var move_accel: float = 14.0
@export var move_decel: float = 16.0

var hp: float = 100.0
var is_defeated: bool = false
var target_player: Node3D = null
var sfx: Node = null
var current_state_name: String = "IDLE"

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _skeleton: Skeleton3D
var _spawned_pools: Array[Node] = []
var _stun_timer: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_clip: String = ""
var _bio_life: MonsterBioLife

func _ready() -> void:
	add_to_group("slek_monsters")
	hp = max_hp
	_model_root = get_node_or_null("ModelRoot") as Node3D
	_discover_rig_nodes()
	_configure_looping_animations()
	_on_monster_ready()
	_bio_life = MonsterBioLife.new()
	_bio_life.name = "MonsterBioLife"
	add_child(_bio_life)
	_bio_life.setup(self, _skeleton, specimen_id)
	play_clip("idle", 0.0)

func _on_monster_ready() -> void:
	pass

func _discover_rig_nodes() -> void:
	if _model_root == null:
		return
	_anim_player = _find_node_of_type(_model_root, "AnimationPlayer") as AnimationPlayer
	_skeleton = _find_node_of_type(_model_root, "Skeleton3D") as Skeleton3D

func _find_node_of_type(root: Node, type_name: String) -> Node:
	if root.is_class(type_name):
		return root
	for child in root.get_children():
		var found := _find_node_of_type(child, type_name)
		if found != null:
			return found
	return null

func _configure_looping_animations() -> void:
	if _anim_player == null:
		return
	for clip_name in _anim_player.get_animation_list():
		var anim := _anim_player.get_animation(clip_name)
		if anim == null:
			continue
		if LOOPING_CLIPS.has(clip_name):
			anim.loop_mode = Animation.LOOP_LINEAR
		else:
			anim.loop_mode = Animation.LOOP_NONE

func get_available_clips() -> PackedStringArray:
	if _anim_player == null:
		return PackedStringArray()
	return _anim_player.get_animation_list()

func play_clip(clip_name: String, blend: float = 0.14, speed: float = 1.0, force_restart: bool = false) -> void:
	if _anim_player == null:
		return
	if not _anim_player.has_animation(clip_name):
		return
	if not force_restart and _current_clip == clip_name and _anim_player.is_playing():
		_anim_player.speed_scale = speed
		return
	_current_clip = clip_name
	_anim_player.speed_scale = speed
	_anim_player.play(clip_name, blend)

func set_target_player(player_node: Node3D) -> void:
	target_player = player_node

func _get_player_flat_pos() -> Vector3:
	if target_player != null and is_instance_valid(target_player):
		return Vector3(target_player.global_position.x, global_position.y, target_player.global_position.z)
	return global_position + global_transform.basis.z * 3.0

func _face_target(delta: float, turn_speed: float = 6.5) -> void:
	if target_player == null or not is_instance_valid(target_player):
		return
	var target_p := _get_player_flat_pos()
	var dir := target_p - global_position
	dir.y = 0.0
	if dir.length_squared() < 0.0004:
		return
	var desired_yaw := atan2(dir.x, dir.z)
	rotation.y = lerp_angle(rotation.y, desired_yaw, minf(1.0, delta * turn_speed))

func _set_state_label(new_state: String) -> void:
	if current_state_name != new_state:
		current_state_name = new_state
		state_changed.emit(new_state)

func _register_pool(pool: Node) -> void:
	if pool != null:
		_spawned_pools.append(pool)

func set_body_mesh_visible(vis: bool) -> void:
	var mesh_node := get_node_or_null("ModelRoot/Mesh") as Node3D
	if mesh_node != null:
		mesh_node.visible = vis

## Applies real physical gravity & momentum-smoothed horizontal movement on CharacterBody3D!
func _apply_grounded_physics(desired_horiz_vel: Vector3, delta: float) -> void:
	var cur_h := Vector3(velocity.x, 0.0, velocity.z)
	var rate := move_accel if desired_horiz_vel.length_squared() > 0.01 else move_decel
	var next_h := cur_h.move_toward(desired_horiz_vel, rate * delta)
	velocity.x = next_h.x
	velocity.z = next_h.z
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity_accel * delta
	move_and_slide()
	if global_position.y < 0.0:
		global_position.y = 0.0
		velocity.y = 0.0

func _clear_spawned_pools() -> void:
	for p in _spawned_pools:
		if is_instance_valid(p):
			p.queue_free()
	_spawned_pools.clear()

func _play_sfx(sound_name: String, vol_db: float = -7.0, pitch: float = 1.0) -> void:
	if sfx != null and sfx.has_method("play"):
		sfx.play(sound_name, vol_db, pitch)

func apply_stun(duration: float, knockback_vel: Vector3 = Vector3.ZERO) -> void:
	if is_defeated:
		return
	var eff_dur := duration * (1.0 - clampf(stun_resistance, 0.0, 0.9))
	if eff_dur <= 0.05:
		return
	_stun_timer = maxf(_stun_timer, eff_dur)
	_knockback_vel = knockback_vel * (1.0 - clampf(stun_resistance, 0.0, 0.85))
	_on_stun_applied(eff_dur)

func _on_stun_applied(_duration: float) -> void:
	pass

## Zone-aware combat hit entry point. Override in subclasses for specimen-specific rules.
func take_hit(amount: float, hit_zone: String = "body", _hit_pos: Vector3 = Vector3.ZERO, _hit_normal: Vector3 = Vector3.UP) -> Dictionary:
	if is_defeated:
		return {"applied": 0.0, "weakpoint": false, "killed": false}
	var is_wp := (hit_zone == "head" or hit_zone == "weakpoint" or hit_zone.begins_with("core") or hit_zone == "acid_sac")
	var final_dmg := amount * (weakpoint_multiplier if is_wp else 1.0)
	hp = maxf(0.0, hp - final_dmg)
	damaged.emit(final_dmg, is_wp, hp)
	if hp <= 0.0:
		is_defeated = true
		defeated.emit(specimen_id)
		play_clip("death", 0.12, 1.0, true)
	return {"applied": final_dmg, "weakpoint": is_wp, "killed": is_defeated}

## Backward-compatible wrapper used by TargetRange & simple callers.
func take_damage(amount: float, is_weakpoint: bool = false) -> float:
	var zone := "head" if is_weakpoint else "body"
	var res := take_hit(amount, zone, global_position + Vector3(0.0, 0.8, 0.0), Vector3.UP)
	return float(res.get("applied", 0.0))

## Preview helper for Showcase scene: lets user inspect any named animation/behavior cleanly!
func trigger_preview_action(action_name: String) -> void:
	if _anim_player != null and _anim_player.has_animation(action_name):
		play_clip(action_name, 0.12, 1.0, true)
		_set_state_label("PREVIEW: " + action_name.to_upper())

func reset_monster() -> void:
	hp = max_hp
	is_defeated = false
	_stun_timer = 0.0
	_knockback_vel = Vector3.ZERO
	velocity = Vector3.ZERO
	_current_clip = ""
	_clear_spawned_pools()
	set_body_mesh_visible(true)
	if _skeleton != null:
		_skeleton.reset_bone_poses()
	play_clip("idle", 0.08, 1.0, true)
	_set_state_label("IDLE")
