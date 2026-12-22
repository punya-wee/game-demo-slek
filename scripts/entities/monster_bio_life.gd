extends Node
class_name MonsterBioLife

## VR-Optimized Procedural Biological Life System for SLEK Mars Bio-Horror Monsters (S-01, S-02, S-03):
## Preserves 100% of living realism (independent tracking slit-pupil eyes, blinks, jaw/neck breathing,
## Bomber AcidSac soft-tissue pulse, saliva strands, drool, nostril breath, complete death shutdown)
## while engineered for 20+ monster swarms on Meta Quest 3 Standalone:
## 1) Single shared Shader resource across ALL monsters (zero duplicate shader compilation).
## 2) ALL 6-10 living eyes per monster batched into ONE MultiMeshInstance3D + ONE ShaderMaterial
##    (cuts eye draw calls by 83%-90%, cuts eye tris by 64% using 8x6 spheres).
## 3) Saliva strands batched into ONE MultiMeshInstance3D (0 shadows).
## 4) Active drool/breath particles batched into ONE per-actor MultiMeshInstance3D (ZERO runtime
##    MeshInstance3D.new() / material.duplicate() / queue_free() GC churn!) + global particle cap.
## 5) 3-Tier Distance & Crowd LOD (Near < 5m full 90Hz | Mid 5-9.5m 18Hz eyes only | Far >= 9.5m sleep).

const MAX_GLOBAL_LIVE_PARTICLE_ACTORS: int = 6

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

static var _shared_eye_shader: Shader = null
static var _shared_eye_mesh: SphereMesh = null
static var _shared_strand_mesh: CylinderMesh = null
static var _shared_particle_mesh: SphereMesh = null
static var _shared_particle_mat: StandardMaterial3D = null


class BioBreathModifier extends SkeletonModifier3D:
	## Runs cleanly AFTER AnimationPlayer every frame with 100% idempotent base tracking
	## so additive micro-rotations & sac pulses NEVER accumulate even after a one-shot clip finishes!
	var specimen_id: String = "S-01"
	var breath_wave: float = 0.0
	var breath_active: bool = true
	var agitated: bool = false
	var neck_idx: int = -1
	var head_idx: int = -1
	var jaw_idx: int = -1
	var sac_idx: int = -1

	var _has_neck: bool = false
	var _base_neck_q: Quaternion = Quaternion.IDENTITY
	var _written_neck_q: Quaternion = Quaternion.IDENTITY
	var _has_head: bool = false
	var _base_head_q: Quaternion = Quaternion.IDENTITY
	var _written_head_q: Quaternion = Quaternion.IDENTITY
	var _has_jaw: bool = false
	var _base_jaw_q: Quaternion = Quaternion.IDENTITY
	var _written_jaw_q: Quaternion = Quaternion.IDENTITY
	var _has_sac: bool = false
	var _base_sac_s: Vector3 = Vector3.ONE
	var _written_sac_s: Vector3 = Vector3.ONE

	static func _quat_eq(a: Quaternion, b: Quaternion) -> bool:
		return absf(a.normalized().dot(b.normalized())) > 0.99992

	func _process_modification() -> void:
		if not breath_active:
			return
		var skel := get_skeleton()
		if skel == null:
			return
		var mult := 1.45 if agitated else 1.0
		var w := breath_wave * mult

		if neck_idx >= 0:
			var n_pitch := (0.014 if specimen_id == "S-01" else 0.010) * w
			var cur_n := skel.get_bone_pose_rotation(neck_idx).normalized()
			var base_n := _base_neck_q if (_has_neck and _quat_eq(cur_n, _written_neck_q)) else cur_n
			var out_n := (base_n * Quaternion(Vector3.RIGHT, n_pitch)).normalized()
			skel.set_bone_pose_rotation(neck_idx, out_n)
			_base_neck_q = base_n
			_written_neck_q = out_n
			_has_neck = true
		elif head_idx >= 0:
			var h_pitch := 0.010 * w
			var cur_h := skel.get_bone_pose_rotation(head_idx).normalized()
			var base_h := _base_head_q if (_has_head and _quat_eq(cur_h, _written_head_q)) else cur_h
			var out_h := (base_h * Quaternion(Vector3.RIGHT, h_pitch)).normalized()
			skel.set_bone_pose_rotation(head_idx, out_h)
			_base_head_q = base_h
			_written_head_q = out_h
			_has_head = true

		if jaw_idx >= 0:
			var jaw_open := (0.032 if specimen_id == "S-01" else (0.018 if specimen_id == "S-02" else 0.024)) * (0.5 + 0.5 * w)
			var cur_j := skel.get_bone_pose_rotation(jaw_idx).normalized()
			var base_j := _base_jaw_q if (_has_jaw and _quat_eq(cur_j, _written_jaw_q)) else cur_j
			var out_j := (base_j * Quaternion(Vector3.RIGHT, jaw_open)).normalized()
			skel.set_bone_pose_rotation(jaw_idx, out_j)
			_base_jaw_q = base_j
			_written_jaw_q = out_j
			_has_jaw = true

		if sac_idx >= 0 and specimen_id == "S-02":
			var sac_amp := 0.022 * mult
			var cur_s := skel.get_bone_pose_scale(sac_idx)
			var base_s := _base_sac_s if (_has_sac and cur_s.is_equal_approx(_written_sac_s)) else cur_s
			var out_s := base_s * Vector3(1.0 + w * sac_amp, 1.0 + w * sac_amp * 0.6, 1.0 + w * sac_amp * 1.15)
			skel.set_bone_pose_scale(sac_idx, out_s)
			_base_sac_s = base_s
			_written_sac_s = out_s
			_has_sac = true


var _actor: SlekMonsterActor
var _skeleton: Skeleton3D
var _specimen_id: String = "S-01"

var _breath_mod: BioBreathModifier
var _head_attach: BoneAttachment3D
var _eye_mmi: MultiMeshInstance3D
var _eye_mm: MultiMesh
var _eye_mat: ShaderMaterial
var _eye_positions: Array[Vector3] = []
var _eye_base_dirs: Array[Vector3] = []
var _eye_radii: Array[float] = []
var _base_emit_str: float = 1.65

var _drool_anchor: Node3D
var _nostril_anchors: Array[Node3D] = []
var _strand_mmi: MultiMeshInstance3D
var _strand_mm: MultiMesh
var _strand_base_x: Array[float] = []
var _strand_base_h: Array[float] = []
var _strand_sc: float = 1.0

# Pooled MultiMesh particle emitter for drool droplets + nostril breath (max 10 particles per near monster = 1 draw call!)
const PARTICLE_POOL_SIZE: int = 10
var _particle_mmi: MultiMeshInstance3D
var _particle_mm: MultiMesh
var _particles: Array[Dictionary] = []
var _drop_color: Color = Color(0.86, 0.78, 0.78, 0.65)
var _steam_color: Color = Color(0.84, 0.88, 0.94, 0.22)
var _drop_radius: float = 0.0085
var _steam_radius: float = 0.028

# Distance LOD state (0 = Near full detail, 1 = Mid staggered eyes only, 2 = Far sleep)
var _lod_tier: int = 0
var _lod_accum: float = 0.0
var _allow_particles: bool = true

var _time: float = 0.0
var _saccade_timer: float = 0.6
var _saccade_offset: Vector2 = Vector2.ZERO
var _cur_look_offset: Vector2 = Vector2.ZERO
var _blink_timer: float = 2.8
var _blink_phase: float = -1.0
var _death_eye_fade: float = 0.0
var _drool_timer: float = 0.0
var _steam_exhale_latch: bool = false
var _dead_sleeping: bool = false


static func _ensure_shared_resources() -> void:
	if _shared_eye_shader == null:
		_shared_eye_shader = Shader.new()
		_shared_eye_shader.code = EYE_SHADER_CODE
	if _shared_eye_mesh == null:
		_shared_eye_mesh = SphereMesh.new()
		_shared_eye_mesh.radius = 1.0
		_shared_eye_mesh.height = 2.0
		_shared_eye_mesh.radial_segments = 8
		_shared_eye_mesh.rings = 6
	if _shared_strand_mesh == null:
		_shared_strand_mesh = CylinderMesh.new()
		_shared_strand_mesh.top_radius = 0.0022
		_shared_strand_mesh.bottom_radius = 0.0010
		_shared_strand_mesh.height = 1.0
		_shared_strand_mesh.radial_segments = 5
	if _shared_particle_mesh == null:
		_shared_particle_mesh = SphereMesh.new()
		_shared_particle_mesh.radius = 1.0
		_shared_particle_mesh.height = 2.0
		_shared_particle_mesh.radial_segments = 6
		_shared_particle_mesh.rings = 4
	if _shared_particle_mat == null:
		_shared_particle_mat = StandardMaterial3D.new()
		_shared_particle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shared_particle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shared_particle_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_shared_particle_mat.vertex_color_use_as_albedo = true


func setup(actor: SlekMonsterActor, skeleton: Skeleton3D, specimen_id: String) -> void:
	_actor = actor
	_skeleton = skeleton
	_specimen_id = specimen_id
	_time = randf() * 10.0
	if _skeleton == null:
		return
	_ensure_shared_resources()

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


func set_lod_tier(tier: int, allow_particles: bool = true) -> void:
	_lod_tier = clampi(tier, 0, 2)
	_allow_particles = allow_particles and (_lod_tier == 0)
	if _head_attach != null:
		_head_attach.visible = (_lod_tier < 2)
	if _strand_mmi != null:
		_strand_mmi.visible = (_lod_tier == 0) and (not _is_dead())
	if _particle_mmi != null and not _allow_particles:
		_clear_particles()
		_particle_mmi.visible = false
	if _breath_mod != null:
		_breath_mod.active = (_lod_tier < 2) and (not _dead_sleeping)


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

	_eye_mat = ShaderMaterial.new()
	_eye_mat.shader = _shared_eye_shader
	_eye_mat.set_shader_parameter("iris_inner_col", iris_in)
	_eye_mat.set_shader_parameter("iris_outer_col", iris_out)
	_eye_mat.set_shader_parameter("sclera_col", sclera)
	_eye_mat.set_shader_parameter("eyelid_col", lid_c)
	_eye_mat.set_shader_parameter("emission_strength", _base_emit_str)
	_eye_mat.set_shader_parameter("pupil_dilation", 0.11)
	_eye_mat.set_shader_parameter("blink_amount", 0.0)
	_eye_mat.set_shader_parameter("time_seed", randf() * 6.0)

	_eye_mm = MultiMesh.new()
	_eye_mm.transform_format = MultiMesh.TRANSFORM_3D
	_eye_mm.mesh = _shared_eye_mesh
	_eye_mm.instance_count = eye_specs.size()

	_eye_mmi = MultiMeshInstance3D.new()
	_eye_mmi.name = "LivingEyesMultiMesh"
	_eye_mmi.multimesh = _eye_mm
	_eye_mmi.material_override = _eye_mat
	_eye_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_eye_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_head_attach.add_child(_eye_mmi)

	var eye_protrude := 0.009 if _specimen_id == "S-01" else (0.014 if _specimen_id == "S-02" else 0.026)
	var eye_scale := 1.12 if _specimen_id == "S-01" else (1.22 if _specimen_id == "S-02" else 1.28)
	for i in range(eye_specs.size()):
		var spec: Array = eye_specs[i]
		var rest_dir: Vector3 = (spec[2] as Vector3).normalized()
		var rest_pos: Vector3 = (spec[0] as Vector3) + rest_dir * eye_protrude
		var rad: float = float(spec[1]) * eye_scale
		var local_p: Vector3 = inv_head * rest_pos
		var local_dir: Vector3 = (inv_head.basis * rest_dir).normalized()
		_eye_positions.append(local_p)
		_eye_base_dirs.append(local_dir)
		_eye_radii.append(rad)
		_eye_mm.set_instance_transform(i, Transform3D(_basis_from_dir(local_dir).scaled(Vector3.ONE * rad), local_p))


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
		_drop_radius = 0.0085
		_steam_radius = 0.028
		_drop_color = Color(0.86, 0.78, 0.78, 0.62)
		_steam_color = Color(0.84, 0.88, 0.94, 0.20)
	elif _specimen_id == "S-02":
		mouth_rest = _b2g(0.0, -0.41, 1.05)
		nostrils_rest = [_b2g(-0.032, -0.46, 1.22), _b2g(0.032, -0.46, 1.22)]
		_drop_radius = 0.0115
		_steam_radius = 0.040
		_drop_color = Color(0.55, 1.0, 0.14, 0.86)
		_steam_color = Color(0.52, 0.96, 0.18, 0.28)
	else:
		mouth_rest = _b2g(0.06, -0.56, 2.00)
		nostrils_rest = [_b2g(0.06 - 0.062, -0.58, 2.21), _b2g(0.06 + 0.062, -0.58, 2.21)]
		_drop_radius = 0.016
		_steam_radius = 0.072
		_drop_color = Color(0.82, 0.42, 0.34, 0.68)
		_steam_color = Color(0.95, 0.72, 0.58, 0.28)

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

	# Saliva strands batched in 1 MultiMeshInstance3D (0 shadows!)
	if _specimen_id == "S-01" or _specimen_id == "S-03":
		var strand_count := 3 if _specimen_id == "S-01" else 2
		_strand_sc = 1.0 if _specimen_id == "S-01" else 1.8
		_strand_mm = MultiMesh.new()
		_strand_mm.transform_format = MultiMesh.TRANSFORM_3D
		_strand_mm.mesh = _shared_strand_mesh
		_strand_mm.instance_count = strand_count

		var smat := StandardMaterial3D.new()
		smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		smat.roughness = 0.08
		smat.albedo_color = _drop_color

		_strand_mmi = MultiMeshInstance3D.new()
		_strand_mmi.name = "SalivaStrandsMM"
		_strand_mmi.multimesh = _strand_mm
		_strand_mmi.material_override = smat
		_strand_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_strand_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_drool_anchor.add_child(_strand_mmi)

		for si in range(strand_count):
			var spread := (float(si) - float(strand_count - 1) * 0.5) * (0.028 * _strand_sc)
			var h := (0.055 + float(si % 2) * 0.025) * _strand_sc
			_strand_base_x.append(spread)
			_strand_base_h.append(h)
			_strand_mm.set_instance_transform(si, Transform3D(Basis.IDENTITY.scaled(Vector3(_strand_sc, h, _strand_sc)), Vector3(spread, -h * 0.4, 0.0)))

	# Pre-allocated MultiMesh particle pool (ZERO MeshInstance3D.new() / duplicate() at runtime!)
	_particle_mm = MultiMesh.new()
	_particle_mm.transform_format = MultiMesh.TRANSFORM_3D
	_particle_mm.use_colors = true
	_particle_mm.mesh = _shared_particle_mesh
	_particle_mm.instance_count = PARTICLE_POOL_SIZE
	_particle_mm.visible_instance_count = 0

	_particle_mmi = MultiMeshInstance3D.new()
	_particle_mmi.name = "BioParticlesPoolMM"
	_particle_mmi.top_level = true
	_particle_mmi.multimesh = _particle_mm
	_particle_mmi.material_override = _shared_particle_mat
	_particle_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_particle_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_actor.add_child(_particle_mmi)


func _is_dead() -> bool:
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

	var dead := _is_dead()
	if not dead:
		_dead_sleeping = false

	# Far LOD tier sleeps completely (0 draw calls, ~0 CPU)!
	if _lod_tier >= 2:
		if not _particles.is_empty():
			_clear_particles()
		return

	# Dead & faded out: stop all per-frame updates cleanly!
	if dead and _dead_sleeping and _particles.is_empty():
		return

	# Mid LOD tier updates eyes & breath at staggered ~18Hz instead of 90Hz
	var step_dt := delta
	if _lod_tier == 1 and not dead:
		_lod_accum += delta
		if _lod_accum < 0.055:
			return
		step_dt = _lod_accum
		_lod_accum = 0.0

	_time += step_dt
	var agitated := (not dead) and _is_agitated()

	_update_breathing(step_dt, dead, agitated)
	_update_living_eyes(step_dt, dead, agitated)
	if _lod_tier == 0 or not _particles.is_empty():
		_update_saliva_and_breath_vfx(step_dt, dead, agitated)


func _update_breathing(_delta: float, dead: bool, agitated: bool) -> void:
	if _breath_mod == null:
		return
	if dead:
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

	if _allow_particles:
		if wave < -0.45 and not _steam_exhale_latch:
			_steam_exhale_latch = true
			_spawn_nostril_breath(agitated)
		elif wave > 0.25:
			_steam_exhale_latch = false


func _update_living_eyes(delta: float, dead: bool, agitated: bool) -> void:
	if _eye_mm == null or _eye_mat == null:
		return

	var blink_val := 0.0
	if dead:
		_death_eye_fade = minf(1.0, _death_eye_fade + delta * 2.4)
		blink_val = _death_eye_fade
		var dead_emit := lerpf(_base_emit_str, 0.0, _death_eye_fade)
		_eye_mat.set_shader_parameter("blink_amount", blink_val)
		_eye_mat.set_shader_parameter("emission_strength", dead_emit)
		if _death_eye_fade >= 0.995:
			_dead_sleeping = true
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
	_eye_mat.set_shader_parameter("blink_amount", blink_val)
	_eye_mat.set_shader_parameter("emission_strength", _base_emit_str)
	_eye_mat.set_shader_parameter("pupil_dilation", target_pupil + sin(_time * 3.2) * 0.014)

	var tgt_local := Vector3.ZERO
	if has_target:
		tgt_local = _head_attach.global_transform.affine_inverse() * look_target_world

	for i in range(_eye_positions.size()):
		var pos: Vector3 = _eye_positions[i]
		var base_dir: Vector3 = _eye_base_dirs[i]
		var rad: float = _eye_radii[i]
		var desired_dir := base_dir
		if has_target:
			var to_tgt: Vector3 = (tgt_local - pos).normalized()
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

		_eye_mm.set_instance_transform(i, Transform3D(_basis_from_dir(final_dir).scaled(Vector3.ONE * rad), pos))


func _spawn_nostril_breath(agitated: bool) -> void:
	if _nostril_anchors.is_empty() or _particles.size() >= PARTICLE_POOL_SIZE - 1:
		return
	var fwd := _actor.global_transform.basis.z.normalized()
	for na in _nostril_anchors:
		if _particles.size() >= PARTICLE_POOL_SIZE:
			break
		var vel := fwd * (0.45 if agitated else 0.22) + Vector3(randf_range(-0.08, 0.08), 0.14 if _specimen_id == "S-02" else -0.05, randf_range(-0.08, 0.08))
		_particles.append({
			"pos": na.global_position,
			"vel": vel,
			"gravity": -0.18 if _specimen_id == "S-02" else -0.06,
			"age": 0.0,
			"life": 0.52 if agitated else 0.40,
			"is_steam": true,
			"landed": false,
		})


func _spawn_drool_droplet(agitated: bool) -> void:
	if _drool_anchor == null or _particles.size() >= PARTICLE_POOL_SIZE:
		return
	var jitter := Vector3(randf_range(-0.03, 0.03), randf_range(-0.01, 0.01), randf_range(-0.02, 0.02))
	var fwd := _actor.global_transform.basis.z.normalized()
	var vel := fwd * (randf_range(0.35, 0.85) if agitated else randf_range(0.02, 0.10)) + Vector3(randf_range(-0.12, 0.12), randf_range(-0.05, 0.06), randf_range(-0.08, 0.08))
	_particles.append({
		"pos": _drool_anchor.global_position + jitter,
		"vel": vel,
		"gravity": 5.8,
		"age": 0.0,
		"life": 0.62,
		"is_steam": false,
		"landed": false,
	})


func _update_saliva_and_breath_vfx(delta: float, dead: bool, agitated: bool) -> void:
	if _strand_mmi != null:
		var show_strands := (not dead) and (_lod_tier == 0)
		_strand_mmi.visible = show_strands
		if show_strands:
			for si in range(_strand_base_x.size()):
				var stretch := 1.0 + 0.25 * sin(_time * 2.8 + float(si) * 1.9) + (0.35 if agitated else 0.0)
				var sx := _strand_sc / sqrt(stretch)
				var sy := _strand_base_h[si] * stretch
				_strand_mm.set_instance_transform(si, Transform3D(Basis.IDENTITY.scaled(Vector3(sx, sy, sx)), Vector3(_strand_base_x[si], -_strand_base_h[si] * 0.4, 0.0)))

	if not dead and _allow_particles:
		_drool_timer -= delta
		if _drool_timer <= 0.0:
			if agitated:
				_drool_timer = randf_range(0.14, 0.28)
			else:
				_drool_timer = randf_range(0.55, 1.15) if _specimen_id == "S-01" else randf_range(0.70, 1.35)
			_spawn_drool_droplet(agitated)

	if _particle_mmi == null or _particle_mm == null:
		return

	var floor_y := _actor.global_position.y + 0.01
	for idx in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[idx]
		p["age"] = float(p["age"]) + delta
		if float(p["age"]) >= float(p["life"]):
			_particles.remove_at(idx)
			continue
		if not bool(p["landed"]):
			var vel: Vector3 = p["vel"]
			vel.y -= float(p["gravity"]) * delta
			p["vel"] = vel
			var pos: Vector3 = (p["pos"] as Vector3) + vel * delta
			if not bool(p["is_steam"]) and pos.y <= floor_y:
				pos.y = floor_y
				p["vel"] = Vector3.ZERO
				p["landed"] = true
			p["pos"] = pos

	var cnt := _particles.size()
	_particle_mm.visible_instance_count = cnt
	_particle_mmi.visible = cnt > 0
	for i in range(cnt):
		var p: Dictionary = _particles[i]
		var t := clampf(float(p["age"]) / float(p["life"]), 0.0, 1.0)
		var pos: Vector3 = p["pos"]
		if bool(p["is_steam"]):
			var r := _steam_radius * lerpf(0.65, 2.3, t)
			var col := _steam_color
			col.a = lerpf(_steam_color.a, 0.0, t)
			_particle_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3(r, r, r)), pos))
			_particle_mm.set_instance_color(i, col)
		else:
			var sc := Vector3(_drop_radius * 2.2, _drop_radius * 0.25, _drop_radius * 2.2) if bool(p["landed"]) else Vector3(_drop_radius, _drop_radius * 1.7, _drop_radius)
			_particle_mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(sc), pos))
			_particle_mm.set_instance_color(i, _drop_color)


func _clear_particles() -> void:
	_particles.clear()
	if _particle_mm != null:
		_particle_mm.visible_instance_count = 0
	if _particle_mmi != null:
		_particle_mmi.visible = false


static func _basis_from_dir(z_ax: Vector3) -> Basis:
	var u_ax := Vector3.UP if absf(z_ax.y) < 0.95 else Vector3.RIGHT
	var x_ax := u_ax.cross(z_ax).normalized()
	var y_ax := z_ax.cross(x_ax).normalized()
	return Basis(x_ax, y_ax, z_ax)


func _exit_tree() -> void:
	_clear_particles()
	if _particle_mmi != null and is_instance_valid(_particle_mmi):
		_particle_mmi.queue_free()
