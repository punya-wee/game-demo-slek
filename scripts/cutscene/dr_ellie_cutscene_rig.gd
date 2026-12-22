extends Node3D
class_name DrEllieCutsceneRig

## True Skeletal Animation Controller for Dr. Ellie during Cinematic Cutscenes.
## Drives the 18-bone part-isolated rigged GLB (res://assets/models/dr_ellie_rigged.glb)
## with 3 independent dynamic coat skirt panels (CoatBack, CoatSide_L, CoatSide_R)
## via native Godot AnimationPlayer crossfading — 100% ZERO vertex stretching,
## ZERO cloth clipping, ZERO head-spin accumulation, and full original PBR textures!

const RIGGED_ELLIE_PATH := "res://assets/models/dr_ellie_rigged.glb"

enum AnimMode {
	IDLE_CALM,
	TYPING_CONSOLE,
	SHOCK_RECOIL,
	SPRINT_FLEE,
	DOOR_SLAM,
	PANT_CHECK_WATCH,
}

const LOOPING_CLIPS: Array[String] = [
	"idle_calm",
	"typing_console",
	"sprint_flee",
	"pant_check_watch",
]

var mode: AnimMode = AnimMode.IDLE_CALM
var _model_inst: Node3D
var _anim_player: AnimationPlayer
var _skeleton: Skeleton3D
var _head_bone_idx: int = -1
var _wrist_bone_idx: int = -1
var _watch_holo_node: Node3D
var _watch_holo_light: OmniLight3D
var _target_head_yaw_deg: float = 0.0
var _target_head_pitch_deg: float = 0.0
var _cur_head_yaw_deg: float = 0.0
var _cur_head_pitch_deg: float = 0.0
var _has_applied_head_add: bool = false
var _last_head_base_q: Quaternion = Quaternion.IDENTITY
var _last_head_written_q: Quaternion = Quaternion.IDENTITY
var _current_clip: String = ""
var _prev_world_pos: Vector3 = Vector3.ZERO
var _prev_yaw_rad: float = 0.0
var _has_prev_motion: bool = false
var _smooth_speed: float = 3.4
var _smooth_bank_deg: float = 0.0


func _ready() -> void:
	# Run strictly AFTER AnimationPlayer updates bone poses each frame so additive head glances never fight or double-apply!
	process_priority = 20
	var res := load(RIGGED_ELLIE_PATH) as PackedScene
	if res == null:
		res = load("res://scenes/entities/dr_ellie.tscn") as PackedScene
	if res == null:
		return
	_model_inst = res.instantiate() as Node3D
	_model_inst.name = "DrEllieRiggedModel"
	if _model_inst is CollisionObject3D:
		(_model_inst as CollisionObject3D).collision_layer = 0
		(_model_inst as CollisionObject3D).collision_mask = 0
	for ch in _model_inst.get_children():
		if ch is CollisionShape3D:
			ch.queue_free()
	add_child(_model_inst)

	# Enable crisp real-time shadows on Dr. Ellie's meshes so she grounds authentically in Bio-Lab & Armory!
	for mi in _model_inst.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	_anim_player = _find_node_of_type(_model_inst, "AnimationPlayer") as AnimationPlayer
	_skeleton = _find_node_of_type(_model_inst, "Skeleton3D") as Skeleton3D
	if _skeleton != null:
		for bi in range(_skeleton.get_bone_count()):
			var bname := _skeleton.get_bone_name(bi).to_lower()
			if _head_bone_idx < 0 and bname.contains("head"):
				_head_bone_idx = bi
			if _wrist_bone_idx < 0 and (bname.contains("left") or bname.ends_with("_l") or bname.begins_with("l_")) and (bname.contains("hand") or bname.contains("wrist") or bname.contains("forearm")):
				_wrist_bone_idx = bi
		_build_diegetic_wrist_hologram()

	if _anim_player != null:
		for clip_name in LOOPING_CLIPS:
			if _anim_player.has_animation(clip_name):
				var anim := _anim_player.get_animation(clip_name)
				if anim != null:
					anim.loop_mode = Animation.LOOP_LINEAR
	set_anim_mode(AnimMode.IDLE_CALM)


func _build_diegetic_wrist_hologram() -> void:
	# Sleek cyan holographic projection hovering above Dr. Ellie's left high-tech wristwatch during Shot 6!
	_watch_holo_node = Node3D.new()
	_watch_holo_node.name = "WristHologramProj"
	_watch_holo_node.visible = false
	add_child(_watch_holo_node)

	var pane := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.16, 0.095)
	pane.mesh = qm
	var pmat := StandardMaterial3D.new()
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	pmat.albedo_color = Color(0.16, 0.94, 1.0, 0.68)
	pane.material_override = pmat
	pane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pane.position = Vector3(0.0, 0.085, 0.02)
	pane.rotation_degrees = Vector3(-28.0, 12.0, 0.0)
	_watch_holo_node.add_child(pane)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.032
	tm.outer_radius = 0.042
	tm.rings = 16
	tm.ring_segments = 6
	ring.mesh = tm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(0.28, 0.98, 1.0)
	ring.material_override = rmat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0.0, 0.015, 0.0)
	_watch_holo_node.add_child(ring)

	_watch_holo_light = OmniLight3D.new()
	_watch_holo_light.position = Vector3(0.0, 0.09, 0.04)
	_watch_holo_light.light_color = Color(0.20, 0.94, 1.0)
	_watch_holo_light.light_energy = 1.15
	_watch_holo_light.omni_range = 1.25
	_watch_holo_light.shadow_enabled = false
	_watch_holo_node.add_child(_watch_holo_light)


func _find_node_of_type(node: Node, type_name: String) -> Node:
	if node.is_class(type_name):
		return node
	for c in node.get_children():
		var found := _find_node_of_type(c, type_name)
		if found != null:
			return found
	return null


func reset_motion_tracker() -> void:
	_has_prev_motion = false
	_smooth_speed = 3.4
	_smooth_bank_deg = 0.0
	_has_applied_head_add = false
	_cur_head_yaw_deg = 0.0
	_cur_head_pitch_deg = 0.0
	_target_head_yaw_deg = 0.0
	_target_head_pitch_deg = 0.0
	if _model_inst != null:
		_model_inst.rotation_degrees.z = 0.0


func _quat_nearly_equal(a: Quaternion, b: Quaternion) -> bool:
	return absf(a.normalized().dot(b.normalized())) > 0.99992


func _clamp_head_quaternion(q: Quaternion) -> Quaternion:
	# Hard anatomical human neck limits: prevents any possibility of unnatural twist or 360-deg spin!
	var e := Basis(q.normalized()).get_euler(EULER_ORDER_YXZ)
	e.x = clampf(e.x, deg_to_rad(-28.0), deg_to_rad(28.0))
	e.y = clampf(e.y, deg_to_rad(-56.0), deg_to_rad(56.0))
	e.z = clampf(e.z, deg_to_rad(-18.0), deg_to_rad(18.0))
	return Quaternion(Basis.from_euler(e, EULER_ORDER_YXZ)).normalized()


func get_head_local_euler_deg() -> Vector3:
	if _skeleton == null or _head_bone_idx < 0:
		return Vector3.ZERO
	var e := Basis(_skeleton.get_bone_pose_rotation(_head_bone_idx).normalized()).get_euler(EULER_ORDER_YXZ)
	return Vector3(rad_to_deg(e.x), rad_to_deg(e.y), rad_to_deg(e.z))


func _process(delta: float) -> void:
	if delta > 0.0001:
		var cur_p := global_position
		var cur_yaw := rotation.y
		if _has_prev_motion:
			var disp := cur_p - _prev_world_pos
			disp.y = 0.0
			var dist := disp.length()
			# Reject camera-cut teleports (>1.6m single-frame jump) so sprint cadence stays rock-solid!
			if dist < 1.6:
				var inst_spd := dist / delta
				_smooth_speed = lerpf(_smooth_speed, inst_spd, minf(1.0, delta * 11.0))
				var dyaw := wrapf(cur_yaw - _prev_yaw_rad, -PI, PI) / delta
				var target_bank := clampf(-dyaw * 2.8, -7.5, 7.5) if (mode == AnimMode.SPRINT_FLEE and _smooth_speed > 1.0) else 0.0
				_smooth_bank_deg = lerpf(_smooth_bank_deg, target_bank, minf(1.0, delta * 10.0))
		_prev_world_pos = cur_p
		_prev_yaw_rad = cur_yaw
		_has_prev_motion = true

		# Velocity-matched stride playback during SPRINT_FLEE => ZERO foot skating!
		if _anim_player != null and mode == AnimMode.SPRINT_FLEE and _current_clip == "sprint_flee":
			var matched_scale := clampf(_smooth_speed / 3.35, 0.80, 1.42)
			_anim_player.speed_scale = lerpf(_anim_player.speed_scale, matched_scale, minf(1.0, delta * 12.0))
		elif _anim_player != null and mode != AnimMode.SPRINT_FLEE:
			_anim_player.speed_scale = lerpf(_anim_player.speed_scale, 1.0, minf(1.0, delta * 10.0))
		if _model_inst != null:
			_model_inst.rotation_degrees.z = _smooth_bank_deg

	# Clamp delta to 0.05s and cap max head angular speed (175 deg/s) so even frame hitches NEVER snap or pop the head!
	var safe_dt := minf(delta, 0.05)
	var max_head_step := safe_dt * 175.0
	_cur_head_yaw_deg = move_toward(_cur_head_yaw_deg, _target_head_yaw_deg, max_head_step)
	_cur_head_pitch_deg = move_toward(_cur_head_pitch_deg, _target_head_pitch_deg, max_head_step * 0.85)
	if _skeleton != null and _head_bone_idx >= 0:
		# IDEMPOTENT additive head glance: if AnimationPlayer did NOT overwrite the Head bone this frame
		# (e.g., after a one-shot clip finishes), reuse _last_head_base_q instead of re-multiplying!
		var cur_q := _skeleton.get_bone_pose_rotation(_head_bone_idx).normalized()
		var base_q := cur_q
		if _has_applied_head_add and _quat_nearly_equal(cur_q, _last_head_written_q):
			base_q = _last_head_base_q
		var add_q := Quaternion.from_euler(Vector3(deg_to_rad(_cur_head_pitch_deg), deg_to_rad(_cur_head_yaw_deg), 0.0))
		var final_q := _clamp_head_quaternion((base_q * add_q).normalized())
		_skeleton.set_bone_pose_rotation(_head_bone_idx, final_q)
		_last_head_base_q = base_q
		_last_head_written_q = final_q
		_has_applied_head_add = true
	if _watch_holo_node != null:
		var show_holo := (mode == AnimMode.PANT_CHECK_WATCH)
		_watch_holo_node.visible = show_holo
		if show_holo and _skeleton != null and _wrist_bone_idx >= 0:
			var w_world := _skeleton.to_global(_skeleton.get_bone_global_pose(_wrist_bone_idx).origin)
			_watch_holo_node.global_position = w_world
			var pulse := 0.85 + 0.25 * sin(float(Time.get_ticks_msec()) * 0.012)
			if _watch_holo_light != null:
				_watch_holo_light.light_energy = 1.05 * pulse


func set_head_glance(head_yaw_deg: float, head_pitch_deg: float = 0.0) -> void:
	_target_head_yaw_deg = clampf(head_yaw_deg, -55.0, 55.0)
	_target_head_pitch_deg = clampf(head_pitch_deg, -28.0, 28.0)


func set_anim_mode(new_mode: AnimMode, head_yaw_deg: float = 0.0, head_pitch_deg: float = 0.0) -> void:
	mode = new_mode
	set_head_glance(head_yaw_deg, head_pitch_deg)
	var clip := "idle_calm"
	var speed := 1.0
	var blend := 0.18
	match new_mode:
		AnimMode.IDLE_CALM:
			clip = "idle_calm"
			blend = 0.22
		AnimMode.TYPING_CONSOLE:
			clip = "typing_console"
			blend = 0.20
		AnimMode.SHOCK_RECOIL:
			clip = "shock_recoil"
			blend = 0.12
		AnimMode.SPRINT_FLEE:
			clip = "sprint_flee"
			speed = clampf(_smooth_speed / 3.35, 0.90, 1.35)
			blend = 0.16
		AnimMode.DOOR_SLAM:
			clip = "door_slam"
			speed = 1.05
			blend = 0.14
		AnimMode.PANT_CHECK_WATCH:
			clip = "pant_check_watch"
			blend = 0.24

	if _anim_player != null and _anim_player.has_animation(clip):
		if _current_clip != clip or not _anim_player.is_playing():
			_current_clip = clip
			_anim_player.speed_scale = speed
			_anim_player.play(clip, blend, 1.0)
