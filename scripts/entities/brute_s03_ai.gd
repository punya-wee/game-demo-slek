extends SlekMonsterActor
class_name BruteS03AI

## Specimen S-03 ("Brute / Excavator / ตัวยักษ์" — 2.88m Boss) AI & Animation State Machine:
## - Heavy deliberate stomp (0.90 m/s) dragging colossal excavator arm & articulated 3D iron chain
## - Overhead Slam at 1.45m (0.65s telegraph) -> 50 HP (50% player HP!) + 0.5s MILD VR Concussion
##   (gentle haptics, soft red edge vignette, 0.5s trigger lock — NO strong camera shake!)
## - Armor Hit (non-weakpoint): ZERO FLINCH / ZERO STAGGER! Sparks + ricochet SFX + 25% dmg only
## - Glowing Molten Core Hit: 0.70s Enrage Roar -> accelerates to 1.60 m/s Enrage Charge!
## - All active chest cores destroyed (3 initially): 5.0s EXPOSED KNEE STAGGER (head drops to 1.35m):
##     * 3 Headshots in 5.0s -> BOSS_DEATH (1.2s unsteady sway -> heavy crash + head & chest blood!)
##     * Timeout 5.0s -> regenerates ONLY 1 CENTER CORE (side cores stay shattered!) -> resumes hunt!
##     * Breaking that 1 regenerated center core re-triggers 5.0s EXPOSED KNEE STAGGER (Option 1 locked!)

enum State {
	IDLE,
	HEAVY_STOMP_WALK,
	OVERHEAD_SLAM,
	CORE_ENRAGE_ROAR,
	ENRAGE_CHARGE,
	KNEE_STAGGER_ENTER,
	KNEE_STAGGER_LOOP,
	CORE_REGEN_RECOVER,
	BOSS_DEATH,
}

@export var walk_speed: float = 0.90
@export var enrage_speed: float = 1.60
@export var slam_range: float = 1.48
@export var slam_damage: float = 50.0
@export var slam_concussion_sec: float = 0.50
@export var core_max_hp: float = 55.0
@export var knee_stagger_window: float = 5.0
@export var finisher_headshots_needed: int = 3

var state: State = State.IDLE
var is_enraged: bool = false
var cores_hp: Dictionary = {
	"core_center": 55.0,
	"core_left": 55.0,
	"core_right": 55.0,
}
var cores_active: Dictionary = {
	"core_center": true,
	"core_left": true,
	"core_right": true,
}

var _state_timer: float = 0.0
var _slam_cooldown: float = 0.0
var _slam_hit_done: bool = false
var _finisher_hits: int = 0
var _death_knee_thud_done: bool = false
var _death_pools_spawned: bool = false
var _steam_timer: float = 0.0
var _core_light: OmniLight3D
var _head_area: Area3D
var _core_bone_idx: Dictionary = {}
var _chain_phys: BruteChainPhysics

func _on_monster_ready() -> void:
	specimen_id = "S-03"
	display_name = "Brute S-03"
	max_hp = 300.0
	hp = max_hp
	weakpoint_multiplier = 2.5
	stun_resistance = 0.50 # Brute resists 50% of Bomber AoE stun
	move_accel = 5.5
	move_decel = 8.5
	_core_light = get_node_or_null("ModelRoot/MoltenCoreGlow") as OmniLight3D
	_head_area = get_node_or_null("ModelRoot/WeakPoint_Head") as Area3D
	_cache_core_bones()
	_sync_core_visuals()
	_chain_phys = BruteChainPhysics.new()
	_chain_phys.setup(_skeleton, self)
	_set_state_label("IDLE")

func _cache_core_bones() -> void:
	_core_bone_idx.clear()
	if _skeleton == null:
		return
	_core_bone_idx["core_center"] = _skeleton.find_bone("CoreCenter")
	_core_bone_idx["core_left"] = _skeleton.find_bone("CoreLeft")
	_core_bone_idx["core_right"] = _skeleton.find_bone("CoreRight")

func _sync_core_visuals() -> void:
	var active_count := 0
	for k in cores_active.keys():
		var alive: bool = cores_active[k]
		if alive:
			active_count += 1
		if _skeleton != null and _core_bone_idx.has(k):
			var bi: int = _core_bone_idx[k]
			if bi >= 0:
				_skeleton.set_bone_pose_scale(bi, Vector3.ONE if alive else Vector3(0.04, 0.04, 0.04))
		var area_name := "WeakPoint_CoreCenter" if k == "core_center" else ("WeakPoint_CoreLeft" if k == "core_left" else "WeakPoint_CoreRight")
		var area := get_node_or_null("ModelRoot/" + area_name) as Area3D
		if area != null:
			area.monitoring = alive
			area.monitorable = alive

	if _core_light != null:
		_core_light.light_energy = 0.0 if active_count == 0 else (1.25 if active_count == 1 else 2.2)

func _physics_process(delta: float) -> void:
	if _slam_cooldown > 0.0:
		_slam_cooldown = maxf(0.0, _slam_cooldown - delta)

	# Keep shattered cores hidden even while animations play on other bones
	_enforce_broken_core_scales()
	# Step real Verlet + Gravity + Floor-Drag + Body-Repulsion physics for Brute's 5 solid iron chain bones!
	if _chain_phys != null:
		_chain_phys.step(delta)

	if state == State.BOSS_DEATH:
		_state_timer += delta
		# Stage 2 knee-buckle thud at 1.45s!
		if not _death_knee_thud_done and _state_timer >= 1.45:
			_death_knee_thud_done = true
			_play_sfx("heavy_slam", -7.0, 0.80)
		# Stage 3 heavy chest & head crash onto floor at 2.08s -> blood pools!
		if not _death_pools_spawned and _state_timer >= 2.08:
			_death_pools_spawned = true
			_play_sfx("heavy_slam", -3.0, 0.58)
			_register_pool(SlekMonsterVFX.spawn_blood_pool(self, Vector3(0.0, 0.010, 1.55), Color(0.24, 0.025, 0.025), 0.78, 1.6, 0.04))
			_register_pool(SlekMonsterVFX.spawn_blood_pool(self, Vector3(0.0, 0.010, 0.95), Color(0.30, 0.045, 0.025), 0.92, 1.8, 0.07))
		return

	if _stun_timer > 0.0 and state != State.KNEE_STAGGER_LOOP and state != State.KNEE_STAGGER_ENTER:
		_stun_timer -= delta
		velocity = _knockback_vel
		_knockback_vel = _knockback_vel.lerp(Vector3.ZERO, minf(1.0, delta * 8.0))
		move_and_slide()
		return

	_state_timer += delta

	# Handle timed animation transitions even in preview mode!
	match state:
		State.OVERHEAD_SLAM:
			if not _slam_hit_done and _state_timer >= 0.72:
				_slam_hit_done = true
				var impact_pos := global_position + global_transform.basis.z * 0.95
				var crack_fx := SlekMonsterVFX.spawn_ground_fracture_impact(self, impact_pos)
				_register_pool(crack_fx)
				_play_sfx("heavy_slam", -2.0, 0.85)
				if ai_active and global_position.distance_to(_get_player_flat_pos()) <= slam_range + 0.55:
					# Approved Comment #2: 50 HP damage + 0.5s MILD VR Concussion (gentle haptics, no strong shake!)
					player_attacked.emit(slam_damage, "mild_vr_concussion", slam_concussion_sec)
			if _state_timer >= 1.30:
				_slam_cooldown = 1.65
				if ai_active:
					_enter_state(State.ENRAGE_CHARGE if is_enraged else State.HEAVY_STOMP_WALK)
				else:
					_enter_state(State.IDLE)
			return

		State.CORE_ENRAGE_ROAR:
			if _state_timer >= 0.70:
				_enter_state(State.ENRAGE_CHARGE if ai_active else State.ENRAGE_CHARGE)
			return

		State.KNEE_STAGGER_ENTER:
			if _state_timer >= 0.55:
				_enter_state(State.KNEE_STAGGER_LOOP)
			return

		State.KNEE_STAGGER_LOOP:
			_steam_timer += delta
			if _steam_timer >= 0.40 and _model_root != null:
				_steam_timer = 0.0
				SlekMonsterVFX.spawn_fume_puff(_model_root, Vector3(0.0, 1.08, 0.42), Color(0.95, 0.58, 0.25), 0.65)
			# 5.0s vulnerable knee stagger window -> timeout regenerates ONLY 1 CENTER CORE!
			if _state_timer >= knee_stagger_window:
				_enter_state(State.CORE_REGEN_RECOVER)
			return

		State.CORE_REGEN_RECOVER:
			if _state_timer >= 0.95:
				# Approved Comment #4: Regenerate ONLY 1 core (central chest core)!
				cores_active["core_center"] = true
				cores_hp["core_center"] = core_max_hp
				cores_active["core_left"] = false
				cores_active["core_right"] = false
				_sync_core_visuals()
				_enter_state(State.ENRAGE_CHARGE if ai_active else State.IDLE)
			return

	if not ai_active:
		return

	var target_p := _get_player_flat_pos()
	var to_target := target_p - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	match state:
		State.IDLE:
			if target_player != null:
				_enter_state(State.ENRAGE_CHARGE if is_enraged else State.HEAVY_STOMP_WALK)

		State.HEAVY_STOMP_WALK, State.ENRAGE_CHARGE:
			_face_target(delta, 4.2 if not is_enraged else 6.0)
			if dist <= slam_range and _slam_cooldown <= 0.0:
				_enter_state(State.OVERHEAD_SLAM)
				return
			var spd := enrage_speed if state == State.ENRAGE_CHARGE else walk_speed
			var move_dir := to_target.normalized() if dist > 0.01 else global_transform.basis.z
			_apply_grounded_physics(move_dir * spd, delta)

func _enforce_broken_core_scales() -> void:
	if _skeleton == null:
		return
	for k in cores_active.keys():
		if not cores_active[k] and _core_bone_idx.has(k):
			var bi: int = _core_bone_idx[k]
			if bi >= 0:
				_skeleton.set_bone_pose_scale(bi, Vector3(0.04, 0.04, 0.04))

func _enter_state(new_state: State) -> void:
	state = new_state
	_state_timer = 0.0
	# Update Head hitbox height cleanly (drops down to 1.35m when kneeling!)
	if _head_area != null:
		if state == State.KNEE_STAGGER_ENTER or state == State.KNEE_STAGGER_LOOP:
			_head_area.position = Vector3(0.0, 1.35, 0.56)
		else:
			_head_area.position = Vector3(0.0, 2.00, 0.36)

	match state:
		State.IDLE:
			_set_state_label("IDLE")
			play_clip("idle", 0.18)
		State.HEAVY_STOMP_WALK:
			_set_state_label("HEAVY STOMP WALK (0.90 m/s)")
			play_clip("heavy_stomp_walk", 0.16)
		State.OVERHEAD_SLAM:
			_slam_hit_done = false
			_set_state_label("OVERHEAD SLAM (0.65s TELEGRAPH -> 50 HP)")
			play_clip("overhead_slam", 0.10, 1.0, true)
			_play_sfx("monster_roar", -6.0, 0.72)
		State.CORE_ENRAGE_ROAR:
			is_enraged = true
			_set_state_label("CORE HIT! ENRAGE ROAR (0.70s)")
			play_clip("core_enrage_roar", 0.08, 1.0, true)
			_play_sfx("monster_roar", -3.0, 0.62)
		State.ENRAGE_CHARGE:
			_set_state_label("ENRAGE CHARGE (1.60 m/s)")
			play_clip("enrage_charge", 0.12)
		State.KNEE_STAGGER_ENTER:
			_finisher_hits = 0
			_set_state_label("ALL CORES BROKEN! DROPPING TO KNEES...")
			play_clip("knee_stagger_enter", 0.08, 1.0, true)
			_play_sfx("heavy_slam", -5.0, 0.75)
		State.KNEE_STAGGER_LOOP:
			_set_state_label("5.0s KNEE STAGGER — SHOOT HEAD x3!")
			play_clip("knee_stagger", 0.10)
		State.CORE_REGEN_RECOVER:
			_set_state_label("TIMEOUT! REGEN ONLY 1 CENTER CORE!")
			play_clip("core_regen_recover", 0.10, 1.0, true)
			_play_sfx("monster_roar", -4.0, 0.68)
		State.BOSS_DEATH:
			is_defeated = true
			_death_knee_thud_done = false
			_death_pools_spawned = false
			_set_state_label("BOSS DEATH (SWAY -> KNEES BUCKLE -> CRASH!)")
			play_clip("boss_death", 0.10, 1.0, true)
			_play_sfx("monster_roar", -3.0, 0.45)
			defeated.emit(specimen_id)

func _count_active_cores() -> int:
	var n := 0
	for alive in cores_active.values():
		if alive:
			n += 1
	return n

func take_hit(amount: float, hit_zone: String = "body", hit_pos: Vector3 = Vector3.ZERO, hit_normal: Vector3 = Vector3.UP) -> Dictionary:
	if is_defeated:
		return {"applied": 0.0, "weakpoint": false, "killed": false}

	var world_hit := hit_pos if hit_pos != Vector3.ZERO else (global_position + Vector3(0.0, 1.65, 0.35))

	# 1) FINISHER PHASE: Headshots during 5.0s EXPOSED_KNEE_STAGGER!
	if (state == State.KNEE_STAGGER_LOOP or state == State.KNEE_STAGGER_ENTER) and hit_zone == "head":
		_finisher_hits += 1
		var fin_dmg := amount * 3.0
		hp = maxf(0.0, hp - fin_dmg)
		SlekMonsterVFX.spawn_core_burst(self, world_hit)
		_play_sfx("flesh_hit", -4.0, 0.90 + float(_finisher_hits) * 0.12)
		damaged.emit(fin_dmg, true, hp)
		_set_state_label("KNEE STAGGER — HEADSHOT %d / %d!" % [_finisher_hits, finisher_headshots_needed])
		if _finisher_hits >= finisher_headshots_needed:
			hp = 0.0
			_enter_state(State.BOSS_DEATH)
			return {"applied": fin_dmg, "weakpoint": true, "killed": true}
		return {"applied": fin_dmg, "weakpoint": true, "killed": false}

	# 2) WEAK-POINT MOLTEN CORE HIT: Enrage + Core Destruction!
	var core_key := hit_zone
	if hit_zone == "weakpoint":
		for k in ["core_center", "core_left", "core_right"]:
			if cores_active[k]:
				core_key = k
				break

	if cores_active.has(core_key) and cores_active[core_key]:
		var c_dmg := amount * weakpoint_multiplier
		cores_hp[core_key] = maxf(0.0, float(cores_hp[core_key]) - c_dmg)
		hp = maxf(1.0, hp - c_dmg * 0.65) # Boss is finished via headshot phase
		damaged.emit(c_dmg, true, hp)
		SlekMonsterVFX.spawn_core_burst(self, world_hit)

		var broke_core := float(cores_hp[core_key]) <= 0.0
		if broke_core:
			cores_active[core_key] = false
			_sync_core_visuals()
			_play_sfx("core_shatter", -3.0, 0.95)
			if _count_active_cores() == 0:
				# All active cores destroyed (all 3 initially OR the 1 regenerated center core -> Option 1!)
				_enter_state(State.KNEE_STAGGER_ENTER)
				return {"applied": c_dmg, "weakpoint": true, "killed": false}

		# Enrage roar on first core hit or core break!
		if not is_enraged or broke_core:
			_enter_state(State.CORE_ENRAGE_ROAR)
		else:
			_play_sfx("flesh_hit", -6.0, 0.85)
		return {"applied": c_dmg, "weakpoint": true, "killed": false}

	# 3) ARMOR / NON-WEAKPOINT HIT — Approved Comment #3: ZERO FLINCH / ZERO STAGGER!
	var armor_dmg := amount * 0.25
	hp = maxf(1.0, hp - armor_dmg)
	SlekMonsterVFX.spawn_armor_sparks(self, world_hit, hit_normal)
	_play_sfx("armor_ricochet", -7.0, randf_range(0.92, 1.12))
	damaged.emit(armor_dmg, false, hp)
	# Deliberately do NOT interrupt current walk/charge/slam animation!
	return {"applied": armor_dmg, "weakpoint": false, "killed": false}

func trigger_preview_action(action_name: String) -> void:
	_clear_spawned_pools()
	is_defeated = false
	match action_name:
		"idle":
			_restore_all_cores()
			_enter_state(State.IDLE)
		"heavy_stomp_walk":
			_restore_all_cores()
			is_enraged = false
			_enter_state(State.HEAVY_STOMP_WALK)
		"overhead_slam":
			_enter_state(State.OVERHEAD_SLAM)
		"armor_hit":
			# Visually demonstrates Comment #3: Sparks fly off armor with ZERO flinch!
			SlekMonsterVFX.spawn_armor_sparks(self, global_position + Vector3(-0.45, 1.85, 0.35), Vector3(0.0, 0.2, 1.0))
			_play_sfx("armor_ricochet", -6.0, 1.0)
			_set_state_label("ARMOR HIT -> ZERO FLINCH!")
		"core_enrage_roar":
			SlekMonsterVFX.spawn_core_burst(self, global_position + Vector3(0.0, 1.56, 0.36))
			_enter_state(State.CORE_ENRAGE_ROAR)
		"enrage_charge":
			is_enraged = true
			_enter_state(State.ENRAGE_CHARGE)
		"knee_stagger":
			for k in cores_active.keys():
				cores_active[k] = false
				cores_hp[k] = 0.0
			_sync_core_visuals()
			_enter_state(State.KNEE_STAGGER_ENTER)
		"regen_1_core":
			cores_active["core_center"] = false
			cores_active["core_left"] = false
			cores_active["core_right"] = false
			_sync_core_visuals()
			_enter_state(State.CORE_REGEN_RECOVER)
		"boss_death":
			_enter_state(State.BOSS_DEATH)
		_:
			super.trigger_preview_action(action_name)

func _restore_all_cores() -> void:
	for k in cores_active.keys():
		cores_active[k] = true
		cores_hp[k] = core_max_hp
	_sync_core_visuals()

func reset_monster() -> void:
	super.reset_monster()
	is_enraged = false
	_slam_cooldown = 0.0
	_slam_hit_done = false
	_finisher_hits = 0
	_death_pools_spawned = false
	_restore_all_cores()
	if _chain_phys != null:
		_chain_phys.reset()
	state = State.IDLE
	_state_timer = 0.0
	_set_state_label("IDLE")
