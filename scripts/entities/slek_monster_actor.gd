extends CharacterBody3D
class_name SlekMonsterActor

## Base controller for all rigged & animated SLEK Mars Bio-Horror monsters.
## Auto-discovers the imported glTF Skeleton3D + AnimationPlayer + Body MeshInstance3D,
## provides crossfaded animation playback, zone-aware hit processing, stun/knockback support,
## VFX cleanup on reset, AND an automatic VR Swarm LOD & Budget Coordinator that scales
## smoothly to 20+ simultaneous monsters on Meta Quest 3 Standalone (72-90Hz) & PCVR!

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

# VR Swarm Budgets (tuned for Meta Quest 3 Standalone 72-90Hz stereo rendering)
const MAX_REAL_SHADOW_MONSTERS: int = 6
const MAX_ACTIVE_MONSTER_LIGHTS: int = 2
const MAX_BIOLIFE_PARTICLE_MONSTERS: int = 4
const SWARM_UPDATE_INTERVAL_MSEC: int = 140

static var _last_swarm_eval_msec: int = -1000
static var _contact_shadow_mesh: QuadMesh = null
static var _contact_shadow_mat: StandardMaterial3D = null

@export var specimen_id: String = "S-01"
@export var display_name: String = "Runner"
@export var max_hp: float = 100.0
@export var weakpoint_multiplier: float = 2.0
@export var ai_active: bool = false
@export var stun_resistance: float = 0.0
@export var gravity_accel: float = 18.0
@export var move_accel: float = 14.0
@export var move_decel: float = 16.0
@export var min_player_standoff: float = 1.65

var hp: float = 100.0
var is_defeated: bool = false
var target_player: Node3D = null
var sfx: Node = null
var current_state_name: String = "IDLE"
var vr_lod_tier: int = 0
var vr_distance: float = 3.0
var bio_life_force_disabled: bool = false

var _model_root: Node3D
var _anim_player: AnimationPlayer
var _skeleton: Skeleton3D
var _body_mesh: MeshInstance3D
var _actor_light: OmniLight3D
var _contact_shadow: MeshInstance3D
var _spawned_pools: Array[Node] = []
var _stun_timer: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _current_clip: String = ""
var _bio_life: MonsterBioLife
var _avoid_side_pref: float = 0.0
var _avoid_commit_timer: float = 0.0
var _stuck_check_timer: float = 0.0
var _last_progress_pos: Vector3 = Vector3.ZERO
var _smoothed_steer_dir: Vector3 = Vector3.ZERO


static func _ensure_contact_shadow_resources() -> void:
	if _contact_shadow_mesh == null:
		_contact_shadow_mesh = QuadMesh.new()
		_contact_shadow_mesh.size = Vector2(1.0, 1.0)
	if _contact_shadow_mat == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var dx := (float(x) - 31.5) / 31.5
				var dy := (float(y) - 31.5) / 31.5
				var r2 := dx * dx + dy * dy
				var a := clampf(exp(-r2 * 4.2) * 0.56 - 0.02, 0.0, 0.58)
				img.set_pixel(x, y, Color(0.02, 0.025, 0.035, a))
		var tex := ImageTexture.create_from_image(img)
		_contact_shadow_mat = StandardMaterial3D.new()
		_contact_shadow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_contact_shadow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_contact_shadow_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_contact_shadow_mat.albedo_texture = tex


func _ready() -> void:
	add_to_group("slek_monsters")
	hp = max_hp
	_model_root = get_node_or_null("ModelRoot") as Node3D
	_discover_rig_nodes()
	_configure_looping_animations()
	_on_monster_ready()
	_setup_contact_shadow()
	_bio_life = MonsterBioLife.new()
	_bio_life.name = "MonsterBioLife"
	add_child(_bio_life)
	_bio_life.setup(self, _skeleton, specimen_id)
	play_clip("idle", 0.0)
	# Force immediate swarm budget sync on next frame
	_last_swarm_eval_msec = -1000


func _process(_delta: float) -> void:
	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_swarm_eval_msec >= SWARM_UPDATE_INTERVAL_MSEC:
		_last_swarm_eval_msec = now_ms
		_evaluate_global_swarm_budgets()


func _evaluate_global_swarm_budgets() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	if cam == null:
		return
	var cam_pos := cam.global_position
	var raw_nodes := tree.get_nodes_in_group("slek_monsters")
	var entries: Array[Dictionary] = []

	for nd in raw_nodes:
		if not (nd is SlekMonsterActor) or not is_instance_valid(nd):
			continue
		var m := nd as SlekMonsterActor
		if not m.visible:
			continue
		var dist := cam_pos.distance_to(m.global_position)
		m.vr_distance = dist
		entries.append({"m": m, "dist": dist})

	var crowd := entries.size()
	if crowd == 0:
		return

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"])
	)

	var active_lights := 0
	var active_shadows := 0
	var active_bio_particles := 0

	for rank in range(crowd):
		var m: SlekMonsterActor = entries[rank]["m"]
		var dist: float = entries[rank]["dist"]

		# 1) Distance + Crowd Adaptive Mesh LOD Bias (uses Godot's 5-6 built-in meshoptimizer LODs!)
		var lod_bias: float
		var tier: int
		if crowd <= 4:
			if dist < 3.6:
				lod_bias = 0.78
				tier = 0
			elif dist < 7.5:
				lod_bias = 0.36
				tier = 1
			else:
				lod_bias = 0.18
				tier = 2
		elif crowd <= 9:
			if dist < 4.0 and rank < 4:
				lod_bias = 0.45
				tier = 0
			elif dist < 8.0 and rank < 7:
				lod_bias = 0.22
				tier = 1
			else:
				lod_bias = 0.12
				tier = 2
		else:
			# Heavy Horde (10-20+ monsters): aggressive VR LOD keeps total Stereo Tris in Quest 3 budget!
			if dist < 4.2 and rank < 4:
				lod_bias = 0.34
				tier = 0
			elif dist < 8.5 and rank < 9:
				lod_bias = 0.16
				tier = 1
			else:
				lod_bias = 0.08
				tier = 2

		m.vr_lod_tier = tier
		if m._body_mesh != null and is_instance_valid(m._body_mesh):
			m._body_mesh.lod_bias = lod_bias

			# 2) Shadow-Casting Crowd Cap: Nearest 6 within 10.5m cast real shadow; rest use 2-tri Contact Blob Shadow!
			var allow_real_shadow := (active_shadows < MAX_REAL_SHADOW_MONSTERS) and (dist < 10.5)
			if allow_real_shadow:
				active_shadows += 1
				m._body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				m._body_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if m._contact_shadow != null and is_instance_valid(m._contact_shadow):
				m._contact_shadow.visible = (not allow_real_shadow) and m.visible

		# 3) Dynamic OmniLight3D Budget (max 2 glowing monster lights active simultaneously; Emissive stays on all!)
		if m._actor_light != null and is_instance_valid(m._actor_light):
			var high_priority := m.current_state_name.contains("GRAB")
			var allow_light := (not m.is_defeated) and (high_priority or (active_lights < MAX_ACTIVE_MONSTER_LIGHTS and dist < 11.5))
			if allow_light:
				active_lights += 1
			m._actor_light.visible = allow_light

		# 4) MonsterBioLife 3-Tier LOD + Particle Cap
		if m._bio_life != null and is_instance_valid(m._bio_life):
			if m.bio_life_force_disabled:
				m._bio_life.set_lod_tier(2, false)
			else:
				var bio_tier := tier
				if rank >= 8:
					bio_tier = 2
				var allow_p := (bio_tier == 0) and (active_bio_particles < MAX_BIOLIFE_PARTICLE_MONSTERS)
				if allow_p:
					active_bio_particles += 1
				m._bio_life.set_lod_tier(bio_tier, allow_p)


func _setup_contact_shadow() -> void:
	_ensure_contact_shadow_resources()
	_contact_shadow = MeshInstance3D.new()
	_contact_shadow.name = "VRContactShadowBlob"
	_contact_shadow.mesh = _contact_shadow_mesh
	_contact_shadow.material_override = _contact_shadow_mat
	_contact_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_contact_shadow.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var sz := 1.45 if specimen_id == "S-01" else (1.55 if specimen_id == "S-02" else 2.65)
	_contact_shadow.scale = Vector3(sz, sz, 1.0)
	_contact_shadow.position = Vector3(0.0, 0.012, 0.0)
	_contact_shadow.visible = false
	add_child(_contact_shadow)


func _on_monster_ready() -> void:
	pass


func _discover_rig_nodes() -> void:
	if _model_root == null:
		return
	_anim_player = _find_node_of_type(_model_root, "AnimationPlayer") as AnimationPlayer
	_skeleton = _find_node_of_type(_model_root, "Skeleton3D") as Skeleton3D
	_body_mesh = _find_node_of_type(_model_root, "MeshInstance3D") as MeshInstance3D
	_actor_light = _find_node_of_type(_model_root, "OmniLight3D") as OmniLight3D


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
	if _contact_shadow != null and not vis:
		_contact_shadow.visible = false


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
	_enforce_player_standoff()


## Hard minimum standoff barrier so monsters NEVER clip inside or walk through the player!
func _enforce_player_standoff() -> void:
	if is_defeated or min_player_standoff <= 0.0:
		return
	if target_player == null or not is_instance_valid(target_player):
		return
	var p_pos := _get_player_flat_pos()
	var away := Vector3(global_position.x - p_pos.x, 0.0, global_position.z - p_pos.z)
	var dist := away.length()
	if dist < min_player_standoff:
		var dir := away.normalized() if dist > 0.001 else -global_transform.basis.z
		dir.y = 0.0
		if dir.length_squared() < 0.0001:
			dir = Vector3.FORWARD
		else:
			dir = dir.normalized()
		global_position.x = p_pos.x + dir.x * min_player_standoff
		global_position.z = p_pos.z + dir.z * min_player_standoff
		# Strip any velocity pushing inward toward the player
		var vel_h := Vector3(velocity.x, 0.0, velocity.z)
		var inward := vel_h.dot(-dir)
		if inward > 0.0:
			velocity.x += dir.x * inward
			velocity.z += dir.z * inward


## Gentle monster-to-monster separation so multi-monster spawns fan out cleanly without stacking inside each other.
func _compute_crowd_separation(min_spacing: float = 0.85) -> Vector3:
	var tree := get_tree()
	if tree == null:
		return Vector3.ZERO
	var push := Vector3.ZERO
	var min_sq := min_spacing * min_spacing
	for nd in tree.get_nodes_in_group("slek_monsters"):
		if nd == self or not (nd is SlekMonsterActor):
			continue
		var other := nd as SlekMonsterActor
		if other.is_defeated or not other.visible:
			continue
		var diff := Vector3(global_position.x - other.global_position.x, 0.0, global_position.z - other.global_position.z)
		var d2 := diff.length_squared()
		if d2 > 0.0001 and d2 < min_sq:
			var d := sqrt(d2)
			push += (diff / d) * ((min_spacing - d) / min_spacing)
	if push.length() > 1.0:
		push = push.normalized()
	return push * 0.85


## Smart whisker-ray obstacle avoidance + anti-stuck steering so monsters naturally dodge
## barrels, target stands, side desks, pillars & door frames instead of walking blindly into them!
func _compute_smart_move_dir(desired_dir: Vector3, delta: float, probe_dist: float = 2.0, body_radius: float = 0.42) -> Vector3:
	var flat_dir := Vector3(desired_dir.x, 0.0, desired_dir.z)
	if flat_dir.length_squared() < 0.0001:
		return Vector3.ZERO
	flat_dir = flat_dir.normalized()

	if _avoid_commit_timer > 0.0:
		_avoid_commit_timer = maxf(0.0, _avoid_commit_timer - delta)

	# Anti-stuck progress tracker
	_stuck_check_timer += delta
	var is_stuck := false
	if _stuck_check_timer >= 0.35:
		var moved := Vector2(global_position.x - _last_progress_pos.x, global_position.z - _last_progress_pos.z).length()
		if moved < 0.08:
			is_stuck = true
		_last_progress_pos = global_position
		_stuck_check_timer = 0.0

	var space := get_world_3d().direct_space_state
	if space == null:
		return flat_dir

	var right_vec := Vector3(-flat_dir.z, 0.0, flat_dir.x)
	var origin_y := global_position.y + 0.52
	var base_origin := Vector3(global_position.x, origin_y, global_position.z)

	# Probe center + left/right body shoulders straight ahead for solid obstacles (layer 1)
	var center_hit := _probe_obstacle_ray(space, base_origin, flat_dir, probe_dist)
	var left_sh_hit := _probe_obstacle_ray(space, base_origin - right_vec * (body_radius * 0.85), flat_dir, probe_dist * 0.90)
	var right_sh_hit := _probe_obstacle_ray(space, base_origin + right_vec * (body_radius * 0.85), flat_dir, probe_dist * 0.90)

	var blocked := (center_hit < 1.0) or (left_sh_hit < 0.85) or (right_sh_hit < 0.85) or is_stuck
	var chosen_dir := flat_dir

	if blocked or _avoid_commit_timer > 0.0:
		# Measure open clearance on Left vs Right across 3 whisker angles (28, 55, 80 deg)
		var left_score := 0.0
		var right_score := 0.0
		for deg_a in [28.0, 55.0, 80.0]:
			var rad_a := deg_to_rad(deg_a)
			var l_dir := flat_dir.rotated(Vector3.UP, rad_a)
			var r_dir := flat_dir.rotated(Vector3.UP, -rad_a)
			left_score += _probe_obstacle_ray(space, base_origin, l_dir, probe_dist * 1.25)
			right_score += _probe_obstacle_ray(space, base_origin, r_dir, probe_dist * 1.25)

		# Hysteresis: prefer current avoidance side unless the opposite side is clearly much more open
		var side_sign := _avoid_side_pref
		if absf(side_sign) < 0.5 or is_stuck:
			side_sign = 1.0 if left_score >= right_score else -1.0
		elif side_sign > 0.0 and right_score > left_score + 0.45:
			side_sign = -1.0
		elif side_sign < 0.0 and left_score > right_score + 0.45:
			side_sign = 1.0

		_avoid_side_pref = side_sign
		if blocked:
			_avoid_commit_timer = maxf(_avoid_commit_timer, 0.55 if is_stuck else 0.30)

		var min_front := minf(center_hit, minf(left_sh_hit, right_sh_hit))
		var steer_deg := 72.0 if is_stuck else lerpf(64.0, 26.0, clampf(min_front, 0.0, 1.0))
		chosen_dir = flat_dir.rotated(Vector3.UP, deg_to_rad(steer_deg * side_sign)).normalized()
	else:
		_avoid_side_pref = 0.0

	if _smoothed_steer_dir.length_squared() < 0.01:
		_smoothed_steer_dir = chosen_dir
	else:
		_smoothed_steer_dir = _smoothed_steer_dir.lerp(chosen_dir, minf(1.0, delta * 9.5)).normalized()
	return _smoothed_steer_dir


func _probe_obstacle_ray(space: PhysicsDirectSpaceState3D, from_pos: Vector3, dir: Vector3, dist: float) -> float:
	# Probe solid world geometry (Layer 1) + other living monsters (Layer 2) so fast monsters overtake slow ones!
	var q := PhysicsRayQueryParameters3D.create(from_pos, from_pos + dir * dist, 1 | 2)
	q.collide_with_areas = false
	q.collide_with_bodies = true
	q.exclude = [get_rid()]
	var res := space.intersect_ray(q)
	if res.is_empty():
		return 1.0
	return clampf(from_pos.distance_to(res["position"]) / maxf(0.01, dist), 0.0, 1.0)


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


func take_damage(amount: float, is_weakpoint: bool = false) -> float:
	var zone := "head" if is_weakpoint else "body"
	var res := take_hit(amount, zone, global_position + Vector3(0.0, 0.8, 0.0), Vector3.UP)
	return float(res.get("applied", 0.0))


func trigger_preview_action(action_name: String) -> void:
	if _anim_player != null and _anim_player.has_animation(action_name):
		play_clip(action_name, 0.12, 1.0, true)
		_set_state_label("PREVIEW: " + action_name.to_upper())


func reset_monster() -> void:
	hp = max_hp
	is_defeated = false
	_stun_timer = 0.0
	_knockback_vel = Vector3.ZERO
	_avoid_side_pref = 0.0
	_avoid_commit_timer = 0.0
	_stuck_check_timer = 0.0
	_last_progress_pos = global_position
	_smoothed_steer_dir = Vector3.ZERO
	velocity = Vector3.ZERO
	_current_clip = ""
	_clear_spawned_pools()
	set_body_mesh_visible(true)
	if _skeleton != null:
		_skeleton.reset_bone_poses()
	play_clip("idle", 0.08, 1.0, true)
	_set_state_label("IDLE")
	_set_combat_colliders_enabled(true)


## Disables body & weakpoint colliders immediately upon death so fallen corpses NEVER block
## bullets or laser sights aimed at living monsters behind them!
func _set_combat_colliders_enabled(enabled: bool) -> void:
	collision_layer = 2 if enabled else 0
	collision_mask = 19 if enabled else 0 # World(1) + OtherMonsters(2) + DrEllieSolidBody(16) = 19!
	var body_col := get_node_or_null("BodyCollider") as CollisionShape3D
	if body_col != null:
		body_col.set_deferred("disabled", not enabled)
	if _model_root != null:
		for c in _model_root.get_children():
			if c is Area3D:
				var a := c as Area3D
				a.set_deferred("monitoring", enabled)
				a.set_deferred("monitorable", enabled)
				a.collision_layer = 2 if enabled else 0
