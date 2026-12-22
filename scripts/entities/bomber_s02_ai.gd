extends SlekMonsterActor
class_name BomberS02AI

## Specimen S-02 ("Bomber / Fermenter / ตัวระเบิด") AI & Animation State Machine:
## - Heavy clumsy shoulder-swaying waddle (0.75 m/s, 95 HP, Acid Sac sub-HP 40)
## - Reaches 0.65m -> Grabs player shoulders at 0.60m (leaves room to aim pistol at head!)
##   for 2.5s countdown -> INSTANT KILL BLAST (100% Fatal)!
## - Headshot during 2.5s grab -> IMMEDIATELY CANCELS explosion and plays normal_death!
## - Normal/Headshot Death (shared between walking kill & grab-cancel):
##   collapses with massive green blood/acid pool from mouth + AcidSac bone rapidly deflates flat!
## - Sac-Shot Death: detonates 3.0m green AoE acid explosion dealing attenuated damage
##   (48 -> 18 dmg, guaranteed NOT to one-shot 60 HP Runner!) + distance-scaled stun (2.8s -> 0.9s).

enum State {
	IDLE,
	WADDLE_WALK,
	GRAB_DETONATE,
	HEADSHOT_CANCEL,
	STUNNED,
	NORMAL_DEATH,
	SAC_EXPLOSION,
}

@export var walk_speed: float = 0.75
@export var grab_trigger_dist: float = 1.65
@export var grab_hold_dist: float = 1.55
@export var grab_fuse_duration: float = 2.50
@export var sac_max_hp: float = 40.0
@export var aoe_radius: float = 3.0
@export var aoe_max_damage: float = 48.0
@export var aoe_min_damage: float = 18.0

var state: State = State.IDLE
var sac_hp: float = 40.0
var _state_timer: float = 0.0
var _fume_timer: float = 0.0
var _sac_light: OmniLight3D
var _grab_warn_lbl: Label3D

func _on_monster_ready() -> void:
	specimen_id = "S-02"
	display_name = "Bomber S-02"
	max_hp = 95.0
	hp = max_hp
	sac_hp = sac_max_hp
	weakpoint_multiplier = 2.5
	move_accel = 6.5
	move_decel = 9.0
	min_player_standoff = maxf(min_player_standoff, grab_hold_dist)
	_sac_light = get_node_or_null("ModelRoot/AcidSacGlow") as OmniLight3D
	_setup_grab_warning_label()
	_set_state_label("IDLE")

func _setup_grab_warning_label() -> void:
	var font := load("res://resources/thai_font.tres") as Font
	_grab_warn_lbl = Label3D.new()
	_grab_warn_lbl.name = "GrabFuseWarnLabel"
	_grab_warn_lbl.font = font
	_grab_warn_lbl.shaded = false
	_grab_warn_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_grab_warn_lbl.no_depth_test = true
	_grab_warn_lbl.pixel_size = 0.0040
	_grab_warn_lbl.font_size = 28
	_grab_warn_lbl.outline_size = 6
	_grab_warn_lbl.modulate = Color(1.0, 0.25, 0.16)
	_grab_warn_lbl.position = Vector3(0.0, 1.85, 0.0)
	_grab_warn_lbl.visible = false
	add_child(_grab_warn_lbl)

func _physics_process(delta: float) -> void:
	if state == State.NORMAL_DEATH or state == State.SAC_EXPLOSION:
		if _sac_light != null:
			_sac_light.light_energy = lerpf(_sac_light.light_energy, 0.0, minf(1.0, delta * 3.5))
		return

	# Ambient dorsal vent acid fumes while alive (only when near player in VR to save swarm budget!)
	if vr_lod_tier == 0:
		_fume_timer += delta
		if _fume_timer >= 0.85 and _model_root != null:
			_fume_timer = 0.0
			var side := -1.0 if randf() < 0.5 else 1.0
			SlekMonsterVFX.spawn_fume_puff(_model_root, Vector3(side * 0.20, 1.58, -0.10), Color(0.58, 0.96, 0.22), 0.48)

	if _stun_timer > 0.0:
		_stun_timer -= delta
		velocity = _knockback_vel
		_knockback_vel = _knockback_vel.lerp(Vector3.ZERO, minf(1.0, delta * 6.0))
		move_and_slide()
		if _stun_timer <= 0.0:
			_enter_state(State.WADDLE_WALK if ai_active else State.IDLE)
		return

	if state == State.HEADSHOT_CANCEL:
		_state_timer += delta
		if _state_timer >= 0.35:
			_enter_state(State.NORMAL_DEATH)
		return

	if state == State.GRAB_DETONATE:
		_state_timer += delta
		_face_target(delta, 10.0)
		_enforce_player_standoff()
		var time_left := maxf(0.0, grab_fuse_duration - _state_timer)
		if _grab_warn_lbl != null:
			_grab_warn_lbl.visible = true
			_grab_warn_lbl.text = "กำลังระเบิด %.1fs — ยิงหัว!" % time_left
		if _sac_light != null:
			var t := clampf(_state_timer / grab_fuse_duration, 0.0, 1.0)
			var pulse := 0.5 + 0.5 * sin(_state_timer * lerpf(8.0, 34.0, t))
			_sac_light.light_energy = lerpf(1.4, 5.5, t) + pulse * 1.6
		if _state_timer >= grab_fuse_duration:
			_detonate_grab_instant_kill()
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
				_enter_state(State.WADDLE_WALK)

		State.WADDLE_WALK:
			_face_target(delta, 4.5)
			var effective_hold := maxf(grab_hold_dist, min_player_standoff)
			if dist <= maxf(grab_trigger_dist, effective_hold + 0.08):
				# Slide smoothly to comfortable standoff distance via physics so Bomber NEVER teleports through walls/props!
				var away := -to_target.normalized() if dist > 0.01 else -global_transform.basis.z
				var hold_pos := target_p + away * effective_hold
				var corr := Vector3(hold_pos.x - global_position.x, 0.0, hold_pos.z - global_position.z)
				if delta > 0.0001 and corr.length() > 0.005:
					velocity.x = clampf(corr.x / delta, -4.0, 4.0)
					velocity.z = clampf(corr.z / delta, -4.0, 4.0)
					velocity.y = 0.0
					move_and_slide()
				_enforce_player_standoff()
				_enter_state(State.GRAB_DETONATE)
				return
			var move_dir := to_target.normalized() if dist > 0.01 else global_transform.basis.z
			var smart_dir := _compute_smart_move_dir(move_dir, delta, 2.1, 0.46)
			var sep := _compute_crowd_separation(0.95) * 0.28
			var dir_final := (smart_dir + sep)
			dir_final.y = 0.0
			dir_final = dir_final.normalized() if dir_final.length_squared() > 0.001 else smart_dir
			_apply_grounded_physics(dir_final * walk_speed, delta)

func _enter_state(new_state: State) -> void:
	state = new_state
	_state_timer = 0.0
	match state:
		State.IDLE:
			_set_state_label("IDLE")
			play_clip("idle", 0.16)
			if _sac_light != null:
				_sac_light.light_energy = 1.15
		State.WADDLE_WALK:
			_set_state_label("WADDLE WALK (0.75 m/s)")
			play_clip("waddle_walk", 0.14)
		State.GRAB_DETONATE:
			_set_state_label("GRAB DETONATE! (2.5s — HEADSHOT TO CANCEL!)")
			play_clip("grab_detonate", 0.10, 1.0, true)
			_play_sfx("acid_hiss", -4.0, 1.1)
		State.HEADSHOT_CANCEL:
			is_defeated = true
			_set_combat_colliders_enabled(false)
			if _grab_warn_lbl != null:
				_grab_warn_lbl.visible = false
			_set_state_label("HEADSHOT CANCEL! (NO BLAST)")
			play_clip("headshot_cancel", 0.05, 1.0, true)
			_play_sfx("acid_hiss", -6.0, 0.65)
		State.STUNNED:
			if _grab_warn_lbl != null:
				_grab_warn_lbl.visible = false
			_set_state_label("STUNNED (AOE)")
			play_clip("headshot_cancel", 0.10, 0.65, true)
		State.NORMAL_DEATH:
			is_defeated = true
			_set_combat_colliders_enabled(false)
			if _grab_warn_lbl != null:
				_grab_warn_lbl.visible = false
			_set_state_label("NORMAL DEATH (GREEN BLOOD + SAC DEFLATE)")
			play_clip("normal_death", 0.10, 1.0, true)
			_play_sfx("acid_hiss", -6.0, 0.55)
			var pool := SlekMonsterVFX.spawn_blood_pool(
				self, Vector3(0.0, 0.010, 0.82), Color(0.022, 0.105, 0.026), 0.72, 1.55, 0.02
			)
			_register_pool(pool)
			defeated.emit(specimen_id)
		State.SAC_EXPLOSION:
			is_defeated = true
			_set_combat_colliders_enabled(false)
			if _grab_warn_lbl != null:
				_grab_warn_lbl.visible = false
			_set_state_label("SAC-SHOT AOE EXPLOSION (3.0m)")
			play_clip("sac_explosion", 0.05, 1.0, true)
			_trigger_aoe_explosion(false)
			defeated.emit(specimen_id)

func _detonate_grab_instant_kill() -> void:
	is_defeated = true
	_set_combat_colliders_enabled(false)
	if _grab_warn_lbl != null:
		_grab_warn_lbl.visible = false
	state = State.SAC_EXPLOSION
	_set_state_label("GRAB BLAST — INSTANT KILL (100%)!")
	play_clip("sac_explosion", 0.05, 1.0, true)
	_trigger_aoe_explosion(true)
	# Approved Comment #1: Strictly Instant Kill (100% Fatal) if player fails to headshot in 2.5s!
	player_attacked.emit(999.0, "instant_kill_blast", 0.0)
	defeated.emit(specimen_id)

func _trigger_aoe_explosion(is_grab_blast: bool) -> void:
	var blast_pos := global_position + Vector3(0.0, 0.92, 0.12)
	# Hide intact body right as the torso ruptures into 28 flying flesh/chitin/bone gibs!
	var hide_tw := create_tween()
	hide_tw.tween_interval(0.11)
	hide_tw.tween_callback(func():
		if is_defeated:
			set_body_mesh_visible(false)
			var gore_fx := SlekMonsterVFX.spawn_realistic_gore_explosion(self, blast_pos, aoe_radius)
			_register_pool(gore_fx)
			var pool := SlekMonsterVFX.spawn_blood_pool(
				self, Vector3(0.0, 0.010, 0.12), Color(0.026, 0.118, 0.028), 1.15, 0.75, 0.03
			)
			_register_pool(pool)
	)
	_play_sfx("acid_explosion", -2.0, 0.95 if not is_grab_blast else 0.80)

	# Apply attenuated AoE damage + distance-scaled stun to nearby enemies within 3.0m!
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group("slek_monsters"):
		if node == self or not (node is SlekMonsterActor):
			continue
		var other := node as SlekMonsterActor
		if other.is_defeated:
			continue
		var dist := global_position.distance_to(other.global_position)
		if dist > aoe_radius:
			continue
		var frac := clampf(dist / aoe_radius, 0.0, 1.0)
		# Attenuated damage: max 48 -> min 18 (guaranteed NOT to one-shot 60 HP Runner!)
		var dmg := lerpf(aoe_max_damage, aoe_min_damage, frac)
		var stun_sec := 2.8 if dist <= 1.0 else (1.8 if dist <= 2.0 else 0.9)
		var push_dir := (other.global_position - global_position)
		push_dir.y = 0.0
		push_dir = push_dir.normalized() if push_dir.length_squared() > 0.001 else Vector3.BACK
		other.take_hit(dmg, "aoe_blast", other.global_position, -push_dir)
		if not other.is_defeated:
			other.apply_stun(stun_sec, push_dir * lerpf(5.5, 2.0, frac))

func _on_stun_applied(_duration: float) -> void:
	_enter_state(State.STUNNED)

func take_hit(amount: float, hit_zone: String = "body", _hit_pos: Vector3 = Vector3.ZERO, _hit_normal: Vector3 = Vector3.UP) -> Dictionary:
	if is_defeated:
		return {"applied": 0.0, "weakpoint": false, "killed": false}

	# Special rule: Headshot during GRAB_DETONATE immediately cancels blast & kills cleanly!
	if state == State.GRAB_DETONATE and hit_zone == "head":
		hp = 0.0
		damaged.emit(amount * weakpoint_multiplier, true, 0.0)
		_enter_state(State.HEADSHOT_CANCEL)
		return {"applied": amount * weakpoint_multiplier, "weakpoint": true, "killed": true}

	# Special rule: Shooting the glowing green Acid Sac drains sac_hp & triggers 3.0m AoE Explosion!
	if hit_zone == "acid_sac" or hit_zone == "weakpoint":
		var sac_dmg := amount * 1.8
		sac_hp = maxf(0.0, sac_hp - sac_dmg)
		hp = maxf(0.0, hp - sac_dmg)
		damaged.emit(sac_dmg, true, hp)
		_play_sfx("flesh_hit", -6.0, 1.25)
		if sac_hp <= 0.0 or hp <= 0.0:
			hp = 0.0
			_enter_state(State.SAC_EXPLOSION)
			return {"applied": sac_dmg, "weakpoint": true, "killed": true}
		return {"applied": sac_dmg, "weakpoint": true, "killed": false}

	var is_head := (hit_zone == "head")
	var final_dmg := amount * (weakpoint_multiplier if is_head else 1.0)
	hp = maxf(0.0, hp - final_dmg)
	damaged.emit(final_dmg, is_head, hp)
	_play_sfx("flesh_hit", -7.0, 1.05 if is_head else 0.90)

	if hp <= 0.0:
		_enter_state(State.NORMAL_DEATH)
		return {"applied": final_dmg, "weakpoint": is_head, "killed": true}
	return {"applied": final_dmg, "weakpoint": is_head, "killed": false}

func trigger_preview_action(action_name: String) -> void:
	_clear_spawned_pools()
	set_body_mesh_visible(true)
	is_defeated = false
	if _sac_light != null:
		_sac_light.light_energy = 1.15
	match action_name:
		"idle":
			_enter_state(State.IDLE)
		"waddle_walk":
			_enter_state(State.WADDLE_WALK)
		"grab_detonate":
			_enter_state(State.GRAB_DETONATE)
		"headshot_cancel":
			_enter_state(State.HEADSHOT_CANCEL)
		"normal_death":
			_enter_state(State.NORMAL_DEATH)
		"sac_explosion":
			_enter_state(State.SAC_EXPLOSION)
		_:
			super.trigger_preview_action(action_name)

func reset_monster() -> void:
	super.reset_monster()
	sac_hp = sac_max_hp
	state = State.IDLE
	_state_timer = 0.0
	if _grab_warn_lbl != null:
		_grab_warn_lbl.visible = false
	if _sac_light != null:
		_sac_light.light_energy = 1.15
	_set_state_label("IDLE")
