extends SlekMonsterActor
class_name RunnerS01AI

## Specimen S-01 ("Runner / ตัววิ่ง") AI & Animation State Machine:
## - Fast agile sprinter (3.5 m/s, 60 HP)
## - Coils for 0.35s Telegraph at 2.0m -> Leaps & scythe-slashes stopping cleanly at 0.70m (16 HP)
## - Getting shot triggers 0.45s abrupt brake + violent head-shake stagger (1.2s cooldown prevents stunlock;
##   shooting mid-lunge interrupts the leap immediately!)
## - On death: collapses flat + expanding glowing green bio-blood pool flows from mouth.

enum State {
	IDLE,
	SPRINT,
	LUNGE_TELEGRAPH,
	LUNGE_ATTACK,
	HIT_STAGGER,
	STUNNED,
	DEAD,
}

@export var sprint_speed: float = 3.5
@export var lunge_trigger_dist: float = 2.65
@export var lunge_stop_dist: float = 1.65
@export var lunge_damage: float = 16.0
@export var telegraph_duration: float = 0.35
@export var lunge_duration: float = 0.55
@export var stagger_duration: float = 0.45
@export var stagger_cooldown_time: float = 1.20

var state: State = State.IDLE
var _state_timer: float = 0.0
var _stagger_cd: float = 0.0
var _lunge_start_pos: Vector3 = Vector3.ZERO
var _lunge_end_pos: Vector3 = Vector3.ZERO
var _lunge_damage_dealt: bool = false
var _attack_recovery_cd: float = 0.0

func _on_monster_ready() -> void:
	specimen_id = "S-01"
	display_name = "Runner S-01"
	max_hp = 60.0
	hp = max_hp
	weakpoint_multiplier = 2.0
	move_accel = 22.0
	move_decel = 24.0
	min_player_standoff = maxf(min_player_standoff, lunge_stop_dist)
	_set_state_label("IDLE")

func _physics_process(delta: float) -> void:
	if _stagger_cd > 0.0:
		_stagger_cd = maxf(0.0, _stagger_cd - delta)
	if _attack_recovery_cd > 0.0:
		_attack_recovery_cd = maxf(0.0, _attack_recovery_cd - delta)

	if state == State.DEAD:
		return

	if _stun_timer > 0.0:
		_stun_timer -= delta
		velocity = _knockback_vel
		_knockback_vel = _knockback_vel.lerp(Vector3.ZERO, minf(1.0, delta * 7.0))
		move_and_slide()
		if _stun_timer <= 0.0:
			_enter_state(State.SPRINT if ai_active else State.IDLE)
		return

	if not ai_active:
		return

	_state_timer += delta
	var target_p := _get_player_flat_pos()
	var to_target := target_p - global_position
	to_target.y = 0.0
	var dist := to_target.length()

	match state:
		State.IDLE:
			if target_player != null:
				_enter_state(State.SPRINT)

		State.SPRINT:
			_face_target(delta, 9.5)
			var effective_stop := maxf(lunge_stop_dist, min_player_standoff)
			if dist <= lunge_trigger_dist and _attack_recovery_cd <= 0.0:
				_enter_state(State.LUNGE_TELEGRAPH)
				return
			var move_dir := to_target.normalized() if dist > 0.01 else global_transform.basis.z
			if dist <= effective_stop + 0.12:
				# Stop cleanly right in front of the player during attack recovery — ZERO orbiting/circling!
				play_clip("idle", 0.14)
				var sep := _compute_crowd_separation(0.82)
				# Only separate tangentially if two monsters overlap on the exact same spot
				var tangent_sep := sep - move_dir * sep.dot(move_dir)
				_apply_grounded_physics(tangent_sep * 0.9, delta)
			else:
				# Charge STRAIGHT toward player while smartly dodging obstacles in the lane!
				play_clip("sprint", 0.12)
				var smart_dir := _compute_smart_move_dir(move_dir, delta, 2.0, 0.44)
				var sep := _compute_crowd_separation(1.68) * 0.80
				var dir_final := (smart_dir + sep)
				dir_final.y = 0.0
				dir_final = dir_final.normalized() if dir_final.length_squared() > 0.001 else smart_dir
				_apply_grounded_physics(dir_final * sprint_speed, delta)

		State.LUNGE_TELEGRAPH:
			_face_target(delta, 12.0)
			_enforce_player_standoff()
			if _state_timer >= telegraph_duration:
				_lunge_start_pos = global_position
				var dir := to_target.normalized() if dist > 0.01 else global_transform.basis.z
				var effective_stop := maxf(lunge_stop_dist, min_player_standoff)
				var travel := maxf(0.0, dist - effective_stop)
				_lunge_end_pos = global_position + dir * travel
				_lunge_damage_dealt = false
				_enter_state(State.LUNGE_ATTACK)

		State.LUNGE_ATTACK:
			var t := clampf(_state_timer / lunge_duration, 0.0, 1.0)
			var move_t := clampf(t / 0.72, 0.0, 1.0)
			var next_pos := _lunge_start_pos.lerp(_lunge_end_pos, 1.0 - pow(1.0 - move_t, 2.0))
			var step_delta := Vector3(next_pos.x - global_position.x, 0.0, next_pos.z - global_position.z)
			if delta > 0.0001:
				velocity.x = step_delta.x / delta
				velocity.z = step_delta.z / delta
			else:
				velocity.x = 0.0
				velocity.z = 0.0
			velocity.y = 0.0 if is_on_floor() else velocity.y - gravity_accel * delta
			move_and_slide()
			if global_position.y < 0.0:
				global_position.y = 0.0
				velocity.y = 0.0
			_enforce_player_standoff()
			if not _lunge_damage_dealt and t >= 0.45:
				_lunge_damage_dealt = true
				var effective_stop := maxf(lunge_stop_dist, min_player_standoff)
				if global_position.distance_to(_get_player_flat_pos()) <= maxf(1.25, effective_stop + 0.65):
					_play_sfx("flesh_hit", -5.0, 1.25)
					player_attacked.emit(lunge_damage, "claw", 0.0)
			if _state_timer >= lunge_duration:
				_attack_recovery_cd = 0.85
				_enter_state(State.SPRINT)

		State.HIT_STAGGER:
			if _state_timer >= stagger_duration:
				_enter_state(State.SPRINT if ai_active else State.IDLE)

func _enter_state(new_state: State) -> void:
	state = new_state
	_state_timer = 0.0
	match state:
		State.IDLE:
			_set_state_label("IDLE")
			play_clip("idle", 0.15)
		State.SPRINT:
			_set_state_label("SPRINT (3.5 m/s)")
			play_clip("sprint", 0.12)
		State.LUNGE_TELEGRAPH:
			_set_state_label("LUNGE TELEGRAPH (0.35s)")
			play_clip("lunge_telegraph", 0.08, 1.0, true)
			_play_sfx("monster_roar", -8.0, 1.65)
		State.LUNGE_ATTACK:
			_set_state_label("LUNGE ATTACK!")
			play_clip("lunge_attack", 0.05, 1.0, true)
		State.HIT_STAGGER:
			_set_state_label("HIT STAGGER (HEAD SHAKE)")
			play_clip("hit_stagger", 0.06, 1.0, true)
			_play_sfx("flesh_hit", -7.0, 1.35)
		State.STUNNED:
			_set_state_label("STUNNED (AOE)")
			play_clip("hit_stagger", 0.10, 0.7, true)
		State.DEAD:
			is_defeated = true
			_set_combat_colliders_enabled(false)
			_set_state_label("DEAD (GREEN BIO-BLOOD)")
			play_clip("death", 0.10, 1.0, true)
			_play_sfx("flesh_hit", -5.0, 0.78)
			# Spawn dark viscous horror bio-green blood pool flowing from mouth!
			var pool := SlekMonsterVFX.spawn_blood_pool(
				self, Vector3(0.04, 0.010, 0.56), Color(0.020, 0.098, 0.028), 0.48, 1.40, 0.02
			)
			_register_pool(pool)

func _on_stun_applied(_duration: float) -> void:
	_enter_state(State.STUNNED)

func take_hit(amount: float, hit_zone: String = "body", _hit_pos: Vector3 = Vector3.ZERO, _hit_normal: Vector3 = Vector3.UP) -> Dictionary:
	if is_defeated:
		return {"applied": 0.0, "weakpoint": false, "killed": false}
	var is_head := (hit_zone == "head" or hit_zone == "weakpoint")
	var final_dmg := amount * (weakpoint_multiplier if is_head else 1.0)
	hp = maxf(0.0, hp - final_dmg)
	damaged.emit(final_dmg, is_head, hp)

	if hp <= 0.0:
		is_defeated = true
		_enter_state(State.DEAD)
		defeated.emit(specimen_id)
		return {"applied": final_dmg, "weakpoint": is_head, "killed": true}

	# Mid-air lunge interrupt OR normal stagger (respecting 1.2s anti-stunlock cooldown)
	if state == State.LUNGE_ATTACK or state == State.LUNGE_TELEGRAPH or _stagger_cd <= 0.0 or is_head:
		_stagger_cd = stagger_cooldown_time
		_enter_state(State.HIT_STAGGER)
	else:
		_play_sfx("flesh_hit", -9.0, 1.15)

	return {"applied": final_dmg, "weakpoint": is_head, "killed": false}

func trigger_preview_action(action_name: String) -> void:
	_clear_spawned_pools()
	is_defeated = false
	match action_name:
		"idle":
			_enter_state(State.IDLE)
		"sprint":
			_enter_state(State.SPRINT)
		"lunge_telegraph":
			_enter_state(State.LUNGE_TELEGRAPH)
		"lunge_attack":
			_enter_state(State.LUNGE_ATTACK)
		"hit_stagger":
			_enter_state(State.HIT_STAGGER)
		"death":
			_enter_state(State.DEAD)
		_:
			super.trigger_preview_action(action_name)

func reset_monster() -> void:
	super.reset_monster()
	state = State.IDLE
	_state_timer = 0.0
	_stagger_cd = 0.0
	_attack_recovery_cd = 0.0
	_lunge_damage_dealt = false
	_set_state_label("IDLE")
