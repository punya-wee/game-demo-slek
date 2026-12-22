extends Node
class_name MonsterBioLife

## Procedural Biological Life System for SLEK Mars Bio-Horror Monsters (S-01, S-02, S-03):
## - HARD CHITIN CARAPACE STAYS 100% RIGID (ZERO rubbery Chest/Spine scaling!)
## - Living organic motion comes from:
##   1) MOVING 3D LIVING EYEBALLS (slit-pupils, veined irises, saccades, player/camera tracking, blinks)
##   2) SUBTLE ANATOMICAL BREATHING via SkeletonModifier3D (runs cleanly AFTER AnimationPlayer):
##      - Tiny micro-jaw panting + subtle head/neck posture heave (ZERO carapace wobble!)
##      - Soft-tissue ONLY inflation on Bomber's membranous AcidSac (±2.2%, never touching hard armor!)
##      - Synchronized nostril exhale vapor/steam wisps
##   3) CONTEXTUAL SALIVA / ACID DROOL VFX (drips naturally, intensifies when agitated/attacking)
##   4) COMPLETE DEATH SHUTDOWN: immediately halts breathing, steam, drool, and closes/dims dead eyes
##      (works identically in real combat AND Showcase death previews!).

const EYE_SHADER_CODE := """
shader_type spatial;
render_mode cull_back, specular_schlick_ggx;

uniform vec3 iris_inner_col : source_color = vec3(1.0, 0.32, 0.04);
uniform vec3 iris_outer_col : source_color = vec3(0.45, 0.03, 0.01);
uniform vec3 sclera_col : source_color = vec3(0.05, 0.02, 0.02);
uniform vec3 eyelid_col : source_color = vec3(0.06, 0.04, 0.05);
uniform float emission_strength : hint_range(0.0, 4.0) = 1.6;
uniform float pupil_dilation : hint_range(0.04, 0.32) = 0.11;
uniform float blink_amount : hint_range(0.0, 1.0) = 0.0;
uniform float time_seed = 0.0;

varying vec3 v_loc;

void vertex() {
	v_loc = normalize(VERTEX);
}

void fragment() {
	vec3 p = normalize(v_loc);
	float front_z = p.z;
	float r_xy = length(p.xy);

	float lid_edge = mix(1.05, -0.05, blink_amount);
	float lid_mask = smoothstep(lid_edge - 0.08, lid_edge + 0.08, abs(p.y));

	float ang = atan(p.y, p.x);
	float fibers = 0.5 + 0.5 * sin(ang * 22.0 + sin(ang * 7.0 + time_seed) * 1.4);
	float iris_mask = smoothstep(0.62, 0.52, r_xy) * step(0.0, front_z);
	float limbal = smoothstep(0.48, 0.60, r_xy);

	float slit_x = abs(p.x) / max(0.03, pupil_dilation);
	float slit_y = abs(p.y) / 0.36;
	float pupil_dist = slit_x * slit_x + slit_y * slit_y * 0.72;
	float pupil_mask = smoothstep(1.05, 0.65, pupil_dist) * step(0.2, front_z);

	vec3 iris_c = mix(iris_inner_col, iris_outer_col, clamp(limbal * 0.85 + fibers * 0.35, 0.0, 1.0));
	vec3 eye_col = mix(sclera_col, iris_c, iris_mask);
	eye_col = mix(eye_col, vec3(0.004, 0.002, 0.003), pupil_mask);

	vec3 final_albedo = mix(eye_col, eyelid_col, lid_mask);
	ALBEDO = final_albedo;
	ROUGHNESS = mix(0.035, 0.52, lid_mask);
	SPECULAR = mix(0.95, 0.25, lid_mask);
	METALLIC = 0.0;

	float glow_mask = iris_mask * (1.0 - pupil_mask) * (1.0 - lid_mask);
	EMISSION = iris_c * glow_mask * emission_strength;
}
"""


class BioBreathModifier extends SkeletonModifier3D:
	## Runs cleanly AFTER AnimationPlayer every frame so additive micro-rotations
	## never accumulate and rigid chitin armor never stretches like rubber!
	var specimen_id: String = "S-01"
	var breath_wave: float = 0.0
	var breath_active: bool = true
	var agitated: bool = false
	var neck_idx: int = -1
	var head_idx: int = -1
	var jaw_idx: int = -1
	var sac_idx: int = -1

	func _process_modification() -> void:
		if not breath_active:
			return
		var skel := get_skeleton()
		if skel == null:
			return
		var mult := 1.45 if agitated else 1.0
		var w := breath_wave * mult

		# 1) Subtle rigid-posture head/neck breath heave (tiny ±0.6..1.1 deg — NO rubber shell scaling!)
		if neck_idx >= 0:
			var n_pitch := (0.014 if specimen_id == "S-01" else 0.010) * w
			var cur_n := skel.get_bone_pose_rotation(neck_idx)
			skel.set_bone_pose_rotation(neck_idx, cur_n * Quaternion(Vector3.RIGHT, n_pitch))
		elif head_idx >= 0:
			var h_pitch := 0.010 * w
			var cur_h := skel.get_bone_pose_rotation(head_idx)
			skel.set_bone_pose_rotation(head_idx, cur_h * Quaternion(Vector3.RIGHT, h_pitch))

		# 2) Subtle biological jaw panting (mouth gently opens/closes as creature breathes!)
		if jaw_idx >= 0:
			var jaw_open := (0.032 if specimen_id == "S-01" else (0.018 if specimen_id == "S-02" else 0.024)) * (0.5 + 0.5 * w)
			var cur_j := skel.get_bone_pose_rotation(jaw_idx)
			skel.set_bone_pose_rotation(jaw_idx, cur_j * Quaternion(Vector3.RIGHT, jaw_open))

		# 3) ONLY soft membranous AcidSac pulses on Bomber (±2.2% — NEVER scales hard Chest/Spine shell!)
		if sac_idx >= 0 and specimen_id == "S-02":
			var sac_amp := 0.022 * mult
			var cur_s := skel.get_bone_pose_scale(sac_idx)
			skel.set_bone_pose_scale(sac_idx, cur_s * Vector3(1.0 + w * sac_amp, 1.0 + w * sac_amp * 0.6, 1.0 + w * sac_amp * 1.15))


var _actor: SlekMonsterActor
var _skeleton: Skeleton3D
var _specimen_id: String = "S-01"

var _breath_mod: BioBreathModifier
var _head_attach: BoneAttachment3D
var _eye_pivots: Array[Node3D] = []
var _eye_base_dirs: Array[Vector3] = []
var _eye_mats: Array[ShaderMaterial] = []
var _base_emit_str: float = 1.65
var _drool_anchor: Node3D
var _nostril_anchors: Array[Node3D] = []
var _saliva_strands: Array[MeshInstance3D] = []

var _time: float = 0.0
var _saccade_timer: float = 0.6
var _saccade_offset: Vector2 = Vector2.ZERO
var _cur_look_offset: Vector2 = Vector2.ZERO
var _blink_timer: float = 2.8
var _blink_phase: float = -1.0
var _death_eye_fade: float = 0.0
var _drool_timer: float = 0.0
var _steam_exhale_latch: bool = false

var _drop_mesh: SphereMesh
var _drop_mat: StandardMaterial3D
var _steam_mesh: SphereMesh
var _steam_mat: StandardMaterial3D
var _active_particles: Array[Dictionary] = []


func setup(actor: SlekMonsterActor, skeleton: Skeleton3D, specimen_id: String) -> void:
	_actor = actor
	_skeleton = skeleton
	_specimen_id = specimen_id
	_time = randf() * 10.0
	if _skeleton == null:
		return

	_breath_mod = BioBreathModifier.new()
	_breath_mod.name = "BioBreathModifier"
	_breath_mod.specimen_id = specimen_id
	_breath_mod.neck_idx = _skeleton.find_bone("Neck")
	_breath_mod.head_idx = _skeleton.find_bone("Head")
	_breath_mod.jaw_idx = _skeleton.find_bone("Jaw")
	_breath_mod.sac_idx = _skeleton.find_bone("AcidSac")
	_skeleton.add_child(_breath_mod)

	_setup_head_attachment_and_eyes()
	_setup_saliva_and_breath_vfx()


func _b2g(bx: float, by: float, bz: float) -> Vector3:
	return Vector3(bx, bz, -by)


func _setup_head_attachment_and_eyes() -> void:
	var head_idx := _skeleton.find_bone("Head")
	if head_idx < 0:
		return
	var head_rest: Transform3D = _skeleton.get_bone_global_rest(head_idx)
	var inv_head: Transform3D = head_rest.affine_inverse()

	_head_attach = BoneAttachment3D.new()
	_head_attach.name = "BioLifeHeadAttachment"
	_head_attach.bone_name = "Head"
	_skeleton.add_child(_head_attach)

	var eye_shader := Shader.new()
	eye_shader.code = EYE_SHADER_CODE

	var eye_specs: Array = []
	var iris_in := Color(1.0, 0.25, 0.03)
	var iris_out := Color(0.45, 0.02, 0.01)
	var sclera := Color(0.05, 0.015, 0.015)
	var lid_c := Color(0.08, 0.04, 0.04)
	_base_emit_str = 1.65

	if _specimen_id == "S-01":
		iris_in = Color(1.0, 0.20, 0.02)
		iris_out = Color(0.42, 0.01, 0.01)
		lid_c = Color(0.06, 0.05, 0.06)
		eye_specs = [
			[_b2g(-0.078, -0.535, 0.6977), 0.0165, Vector3(-0.90, 0.20, 0.38)],
			[_b2g(-0.075, -0.500, 0.7217), 0.0142, Vector3(-0.88, 0.30, 0.36)],
			[_b2g(-0.072, -0.566, 0.6727), 0.0142, Vector3(-0.86, 0.10, 0.50)],
			[_b2g(-0.064, -0.580, 0.7077), 0.0132, Vector3(-0.82, 0.25, 0.52)],
			[_b2g(-0.055, -0.618, 0.6837), 0.0132, Vector3(-0.74, 0.16, 0.65)],
			[_b2g( 0.055, -0.618, 0.6837), 0.0132, Vector3( 0.74, 0.16, 0.65)],
			[_b2g( 0.064, -0.580, 0.7077), 0.0132, Vector3( 0.82, 0.25, 0.52)],
			[_b2g( 0.072, -0.566, 0.6727), 0.0142, Vector3( 0.86, 0.10, 0.50)],
			[_b2g( 0.075, -0.500, 0.7217), 0.0142, Vector3( 0.88, 0.30, 0.36)],
			[_b2g( 0.078, -0.535, 0.6977), 0.0165, Vector3( 0.90, 0.20, 0.38)],
		]
	elif _specimen_id == "S-02":
		iris_in = Color(0.68, 1.0, 0.08)
		iris_out = Color(0.14, 0.36, 0.02)
		sclera = Color(0.03, 0.06, 0.02)
		lid_c = Color(0.05, 0.08, 0.04)
		_base_emit_str = 1.55
		eye_specs = [
			[_b2g(-0.104, -0.365, 1.2874), 0.0135, Vector3(-0.55, 0.22, 0.80)],
			[_b2g(-0.076, -0.405, 1.2674), 0.0155, Vector3(-0.38, 0.18, 0.90)],
			[_b2g(-0.042, -0.432, 1.2474), 0.0155, Vector3(-0.20, 0.14, 0.97)],
			[_b2g( 0.042, -0.432, 1.2474), 0.0155, Vector3( 0.20, 0.14, 0.97)],
			[_b2g( 0.076, -0.405, 1.2674), 0.0155, Vector3( 0.38, 0.18, 0.90)],
			[_b2g( 0.104, -0.365, 1.2874), 0.0135, Vector3( 0.55, 0.22, 0.80)],
		]
	else:
		iris_in = Color(1.0, 0.42, 0.04)
		iris_out = Color(0.55, 0.04, 0.01)
		lid_c = Color(0.05, 0.05, 0.07)
		_base_emit_str = 1.75
		var lift := _b2g(0.0, -0.045, 0.165)
		eye_specs = [
			[_b2g(-0.0919, -0.462, 2.1454) + lift, 0.0195, Vector3(-0.52, 0.18, 0.83)],
			[_b2g(-0.0439, -0.512, 2.1054) + lift, 0.0215, Vector3(-0.34, 0.12, 0.93)],
			[_b2g( 0.0081, -0.545, 2.0754) + lift, 0.0225, Vector3(-0.14, 0.08, 0.98)],
			[_b2g( 0.1201, -0.545, 2.0754) + lift, 0.0225, Vector3( 0.14, 0.08, 0.98)],
			[_b2g( 0.1721, -0.512, 2.1054) + lift, 0.0215, Vector3( 0.34, 0.12, 0.93)],
			[_b2g( 0.2201, -0.462, 2.1454) + lift, 0.0195, Vector3( 0.52, 0.18, 0.83)],
		]

	var eye_protrude := 0.009 if _specimen_id == "S-01" else (0.014 if _specimen_id == "S-02" else 0.026)
	var eye_scale := 1.12 if _specimen_id == "S-01" else (1.22 if _specimen_id == "S-02" else 1.28)
	for i in range(eye_specs.size()):
		var spec: Array = eye_specs[i]
		var rest_dir: Vector3 = (spec[2] as Vector3).normalized()
		var rest_pos: Vector3 = (spec[0] as Vector3) + rest_dir * eye_protrude
		var rad: float = float(spec[1]) * eye_scale

		var pivot := Node3D.new()
		pivot.name = "LivingEye_%d" % i
		pivot.position = inv_head * rest_pos
		var local_dir: Vector3 = (inv_head.basis * rest_dir).normalized()
		_head_attach.add_child(pivot)

		var sphere := SphereMesh.new()
		sphere.radius = rad
		sphere.height = rad * 2.0
		sphere.radial_segments = 14
		sphere.rings = 8

		var mat := ShaderMaterial.new()
		mat.shader = eye_shader
		mat.set_shader_parameter("iris_inner_col", iris_in)
		mat.set_shader_parameter("iris_outer_col", iris_out)
		mat.set_shader_parameter("sclera_col", sclera)
		mat.set_shader_parameter("eyelid_col", lid_c)
		mat.set_shader_parameter("emission_strength", _base_emit_str)
		mat.set_shader_parameter("pupil_dilation", 0.11)
		mat.set_shader_parameter("blink_amount", 0.0)
		mat.set_shader_parameter("time_seed", float(i) * 1.7)

		var mi := MeshInstance3D.new()
		mi.mesh = sphere
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(mi)

		_eye_pivots.append(pivot)
		_eye_base_dirs.append(local_dir)
		_eye_mats.append(mat)


func _setup_saliva_and_breath_vfx() -> void:
	if _head_attach == null:
		return
	var head_idx := _skeleton.find_bone("Head")
	var inv_head: Transform3D = _skeleton.get_bone_global_rest(head_idx).affine_inverse()

	var mouth_rest := _b2g(0.0, -0.64, 0.59)
	var nostrils_rest: Array[Vector3] = []
	if _specimen_id == "S-01":
		mouth_rest = _b2g(0.0, -0.64, 0.59)
		nostrils_rest = [_b2g(-0.025, -0.71, 0.68), _b2g(0.025, -0.71, 0.68)]
	elif _specimen_id == "S-02":
		mouth_rest = _b2g(0.0, -0.41, 1.05)
		nostrils_rest = [_b2g(-0.032, -0.46, 1.22), _b2g(0.032, -0.46, 1.22)]
	else:
		mouth_rest = _b2g(0.06, -0.56, 2.00)
		nostrils_rest = [_b2g(0.06 - 0.062, -0.58, 2.21), _b2g(0.06 + 0.062, -0.58, 2.21)]

	_drool_anchor = Node3D.new()
	_drool_anchor.name = "BioMouthDroolAnchor"
	_drool_anchor.position = inv_head * mouth_rest
	_head_attach.add_child(_drool_anchor)

	for ni in range(nostrils_rest.size()):
		var na := Node3D.new()
		na.name = "BioNostril_%d" % ni
		na.position = inv_head * nostrils_rest[ni]
		_head_attach.add_child(na)
		_nostril_anchors.append(na)

	_drop_mesh = SphereMesh.new()
	_drop_mesh.radius = 0.0085 if _specimen_id == "S-01" else (0.0115 if _specimen_id == "S-02" else 0.016)
	_drop_mesh.height = _drop_mesh.radius * 3.4
	_drop_mesh.radial_segments = 8
	_drop_mesh.rings = 5

	_drop_mat = StandardMaterial3D.new()
	_drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_mat.roughness = 0.05
	_drop_mat.metallic = 0.0
	if _specimen_id == "S-02":
		_drop_mat.albedo_color = Color(0.55, 1.0, 0.12, 0.85)
		_drop_mat.emission_enabled = true
		_drop_mat.emission = Color(0.45, 0.95, 0.10)
		_drop_mat.emission_energy_multiplier = 1.4
	elif _specimen_id == "S-03":
		_drop_mat.albedo_color = Color(0.82, 0.42, 0.34, 0.68)
		_drop_mat.emission_enabled = true
		_drop_mat.emission = Color(0.55, 0.15, 0.04)
		_drop_mat.emission_energy_multiplier = 0.45
	else:
		_drop_mat.albedo_color = Color(0.86, 0.78, 0.78, 0.62)

	if _specimen_id == "S-01" or _specimen_id == "S-03":
		var strand_count := 3 if _specimen_id == "S-01" else 2
		for si in range(strand_count):
			var cyl := CylinderMesh.new()
			var sc := 1.0 if _specimen_id == "S-01" else 1.8
			cyl.top_radius = 0.0022 * sc
			cyl.bottom_radius = 0.0010 * sc
			cyl.height = (0.055 + float(si % 2) * 0.025) * sc
			cyl.radial_segments = 6
			var sm := MeshInstance3D.new()
			sm.mesh = cyl
			sm.material_override = _drop_mat
			sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var spread := (float(si) - float(strand_count - 1) * 0.5) * (0.028 * sc)
			sm.position = Vector3(spread, -cyl.height * 0.4, 0.0)
			_drool_anchor.add_child(sm)
			_saliva_strands.append(sm)

	_steam_mesh = SphereMesh.new()
	_steam_mesh.radius = 0.028 if _specimen_id == "S-01" else (0.040 if _specimen_id == "S-02" else 0.072)
	_steam_mesh.height = _steam_mesh.radius * 2.0
	_steam_mesh.radial_segments = 8
	_steam_mesh.rings = 5

	_steam_mat = StandardMaterial3D.new()
	_steam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_steam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if _specimen_id == "S-02":
		_steam_mat.albedo_color = Color(0.52, 0.96, 0.18, 0.28)
	elif _specimen_id == "S-03":
		_steam_mat.albedo_color = Color(0.95, 0.72, 0.58, 0.30)
	else:
		_steam_mat.albedo_color = Color(0.84, 0.88, 0.94, 0.20)


func _is_dead() -> bool:
	## Catches BOTH real combat kills AND Showcase death preview clips!
	if _actor == null:
		return true
	if _actor.is_defeated:
		return true
	var clip := _actor._current_clip.to_lower()
	if clip == "death" or clip == "normal_death" or clip == "sac_explosion" or clip == "boss_death" or clip == "headshot_cancel":
		return true
	var st := _actor.current_state_name.to_upper()
	if st.contains("DEAD") or st.contains("DEATH") or st.contains("EXPLOSION") or st.contains("CANCEL"):
		return true
	return false


func _is_agitated() -> bool:
	if _actor == null:
		return false
	var st := _actor.current_state_name.to_upper()
	return (
		st.contains("LUNGE") or st.contains("SPRINT") or st.contains("STAGGER")
		or st.contains("GRAB") or st.contains("DETONATE")
		or st.contains("ENRAGE") or st.contains("SLAM") or st.contains("ROAR")
	)


func _process(delta: float) -> void:
	if _actor == null or _skeleton == null:
		return
	_time += delta
	var dead := _is_dead()
	var agitated := (not dead) and _is_agitated()

	_update_breathing(delta, dead, agitated)
	_update_living_eyes(delta, dead, agitated)
	_update_saliva_and_breath_vfx(delta, dead, agitated)


func _update_breathing(_delta: float, dead: bool, agitated: bool) -> void:
	if _breath_mod == null:
		return
	if dead:
		# Completely halt ALL breathing & exhale puffs when dead (never touches AcidSac deflate!)
		_breath_mod.breath_active = false
		_breath_mod.breath_wave = 0.0
		_steam_exhale_latch = false
		return

	var freq := 1.85 if _specimen_id == "S-01" else (0.78 if _specimen_id == "S-02" else 0.52)
	if agitated:
		freq *= 1.55
	var wave := sin(_time * freq * TAU)

	_breath_mod.breath_active = true
	_breath_mod.breath_wave = wave
	_breath_mod.agitated = agitated

	# Synchronized nostril exhale breath puffs right as lungs exhale (wave dipping past -0.45)!
	if wave < -0.45 and not _steam_exhale_latch:
		_steam_exhale_latch = true
		_spawn_nostril_breath(agitated)
	elif wave > 0.25:
		_steam_exhale_latch = false


func _update_living_eyes(delta: float, dead: bool, agitated: bool) -> void:
	if _eye_pivots.is_empty():
		return

	var blink_val := 0.0
	if dead:
		# Smoothly shut eyelids and extinguish glowing irises on death!
		_death_eye_fade = minf(1.0, _death_eye_fade + delta * 2.4)
		blink_val = _death_eye_fade
		var dead_emit := lerpf(_base_emit_str, 0.0, _death_eye_fade)
		for mat in _eye_mats:
			mat.set_shader_parameter("blink_amount", blink_val)
			mat.set_shader_parameter("emission_strength", dead_emit)
		return
	else:
		_death_eye_fade = maxf(0.0, _death_eye_fade - delta * 4.0)
		_blink_timer -= delta
		if _blink_timer <= 0.0 and _blink_phase < 0.0:
			_blink_phase = 0.0
			_blink_timer = randf_range(2.2, 5.2) if not agitated else randf_range(1.2, 3.0)
		if _blink_phase >= 0.0:
			_blink_phase += delta * 6.5
			if _blink_phase >= 1.0:
				_blink_phase = -1.0
				blink_val = 0.0
			else:
				blink_val = sin(_blink_phase * PI)
		blink_val = maxf(blink_val, _death_eye_fade)

	_saccade_timer -= delta
	if _saccade_timer <= 0.0:
		if _specimen_id == "S-01":
			_saccade_timer = randf_range(0.28, 1.15)
			_saccade_offset = Vector2(randf_range(-0.42, 0.42), randf_range(-0.22, 0.24))
		elif _specimen_id == "S-02":
			_saccade_timer = randf_range(0.65, 1.85)
			_saccade_offset = Vector2(randf_range(-0.36, 0.36), randf_range(-0.28, 0.28))
		else:
			_saccade_timer = randf_range(0.55, 1.60)
			_saccade_offset = Vector2(randf_range(-0.28, 0.28), randf_range(-0.18, 0.16))

	var track_speed := 14.0 if _specimen_id == "S-01" else (5.5 if _specimen_id == "S-02" else 8.0)
	_cur_look_offset = _cur_look_offset.lerp(_saccade_offset, minf(1.0, delta * track_speed))

	var look_target_world := Vector3.ZERO
	var has_target := false
	if _actor.target_player != null and is_instance_valid(_actor.target_player):
		look_target_world = _actor.target_player.global_position + Vector3(0.0, 1.45, 0.0)
		has_target = true
	else:
		var cam := _actor.get_viewport().get_camera_3d() if _actor.get_viewport() != null else null
		if cam != null:
			look_target_world = cam.global_position
			has_target = true

	var target_pupil := 0.22 if agitated else (0.10 if _specimen_id == "S-01" else 0.13)
	var head_inv_xform := _head_attach.global_transform.affine_inverse()

	for i in range(_eye_pivots.size()):
		var pivot: Node3D = _eye_pivots[i]
		var base_dir: Vector3 = _eye_base_dirs[i]
		var mat: ShaderMaterial = _eye_mats[i]
		mat.set_shader_parameter("blink_amount", blink_val)
		mat.set_shader_parameter("emission_strength", _base_emit_str)
		mat.set_shader_parameter("pupil_dilation", target_pupil + sin(_time * 3.2 + float(i)) * 0.015)

		var desired_dir := base_dir
		if has_target:
			var tgt_local: Vector3 = head_inv_xform * look_target_world
			var to_tgt: Vector3 = (tgt_local - pivot.position).normalized()
			if to_tgt.dot(base_dir) > 0.35:
				desired_dir = base_dir.lerp(to_tgt, 0.62).normalized()

		var up_ref := Vector3.UP if absf(desired_dir.y) < 0.92 else Vector3.RIGHT
		var right_v := desired_dir.cross(up_ref).normalized()
		var up_v := right_v.cross(desired_dir).normalized()
		var jitter_scale := 1.0 if (i % 2 == 0) else 0.72
		var final_dir := (
			desired_dir
			+ right_v * (_cur_look_offset.x * jitter_scale)
			+ up_v * (_cur_look_offset.y * jitter_scale)
		).normalized()

		var z_ax := final_dir
		var u_ax := Vector3.UP if absf(z_ax.y) < 0.95 else Vector3.RIGHT
		var x_ax := u_ax.cross(z_ax).normalized()
		var y_ax := z_ax.cross(x_ax).normalized()
		pivot.basis = Basis(x_ax, y_ax, z_ax)


func _spawn_nostril_breath(agitated: bool) -> void:
	if _nostril_anchors.is_empty() or _actor == null or _actor.get_parent() == null:
		return
	var host := _actor.get_parent()
	for na in _nostril_anchors:
		var mi := MeshInstance3D.new()
		mi.mesh = _steam_mesh
		mi.material_override = _steam_mat.duplicate()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(mi)
		mi.global_position = na.global_position
		var fwd := _actor.global_transform.basis.z.normalized()
		var vel := fwd * (0.45 if agitated else 0.22) + Vector3(randf_range(-0.08, 0.08), 0.14 if _specimen_id == "S-02" else -0.05, randf_range(-0.08, 0.08))
		_active_particles.append({
			"node": mi,
			"vel": vel,
			"gravity": -0.18 if _specimen_id == "S-02" else -0.06,
			"age": 0.0,
			"life": 0.55 if agitated else 0.42,
			"is_steam": true,
		})


func _spawn_drool_droplet(agitated: bool) -> void:
	if _drool_anchor == null or _actor == null or _actor.get_parent() == null:
		return
	var host := _actor.get_parent()
	var mi := MeshInstance3D.new()
	mi.mesh = _drop_mesh
	mi.material_override = _drop_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var jitter := Vector3(randf_range(-0.03, 0.03), randf_range(-0.01, 0.01), randf_range(-0.02, 0.02))
	host.add_child(mi)
	mi.global_position = _drool_anchor.global_position + jitter
	var fwd := _actor.global_transform.basis.z.normalized()
	var vel := fwd * (randf_range(0.35, 0.85) if agitated else randf_range(0.02, 0.10)) + Vector3(randf_range(-0.12, 0.12), randf_range(-0.05, 0.06), randf_range(-0.08, 0.08))
	_active_particles.append({
		"node": mi,
		"vel": vel,
		"gravity": 5.8,
		"age": 0.0,
		"life": 0.65,
		"is_steam": false,
	})


func _update_saliva_and_breath_vfx(delta: float, dead: bool, agitated: bool) -> void:
	for si in range(_saliva_strands.size()):
		var sm: MeshInstance3D = _saliva_strands[si]
		if not is_instance_valid(sm):
			continue
		sm.visible = not dead
		if not dead:
			var stretch := 1.0 + 0.25 * sin(_time * 2.8 + float(si) * 1.9) + (0.35 if agitated else 0.0)
			sm.scale = Vector3(1.0 / sqrt(stretch), stretch, 1.0 / sqrt(stretch))

	if not dead:
		_drool_timer -= delta
		if _drool_timer <= 0.0:
			if agitated:
				_drool_timer = randf_range(0.08, 0.18)
			else:
				_drool_timer = randf_range(0.45, 0.95) if _specimen_id == "S-01" else randf_range(0.55, 1.20)
			_spawn_drool_droplet(agitated)

	var floor_y := _actor.global_position.y + 0.01
	for idx in range(_active_particles.size() - 1, -1, -1):
		var p: Dictionary = _active_particles[idx]
		var nd: MeshInstance3D = p["node"]
		if not is_instance_valid(nd):
			_active_particles.remove_at(idx)
			continue
		p["age"] += delta
		var age: float = p["age"]
		var life: float = p["life"]
		if age >= life:
			nd.queue_free()
			_active_particles.remove_at(idx)
			continue
		var vel: Vector3 = p["vel"]
		vel.y -= float(p["gravity"]) * delta
		p["vel"] = vel
		nd.global_position += vel * delta
		if bool(p["is_steam"]):
			var t := age / life
			var sc := lerpf(0.65, 2.4, t)
			nd.scale = Vector3(sc, sc, sc)
			var smat := nd.material_override as StandardMaterial3D
			if smat != null:
				smat.albedo_color.a = lerpf(0.28, 0.0, t)
		else:
			if nd.global_position.y <= floor_y:
				nd.global_position.y = floor_y
				nd.scale = Vector3(2.2, 0.15, 2.2)
				p["vel"] = Vector3.ZERO
				p["gravity"] = 0.0


func _exit_tree() -> void:
	for p in _active_particles:
		var nd: Node = p.get("node")
		if nd != null and is_instance_valid(nd):
			nd.queue_free()
	_active_particles.clear()
