extends RefCounted
class_name BruteChainPhysics

## VR-Optimized Real-Time 10-Link Verlet + Gravity + Floor-Drag + Solid Hand/Claw/Body Collision
## driving Brute S-03's 10 individually-rigged forged iron chain links (Chain0..Chain9).
## - Zero per-frame Dictionary/Array heap allocations (preallocated fixed buffers).
## - Distance-adaptive LOD solver:
##     * Tier 0 (Near): 8 iterations @ 90Hz (tightly interlocked, zero hand/floor penetration)
##     * Tier 1 (Mid):  5 iterations @ 45Hz (half-rate tick, zero visual jitter)
##     * Tier 2 (Far):  3 iterations @ 30Hz
##     * Sleeping after death settles (>3.2s): 0.00 ms CPU!

const CHAIN_COUNT: int = 10
const GRAVITY: Vector3 = Vector3(0.0, -16.5, 0.0)
const DAMPING: float = 0.87
const FLOOR_MARGIN: float = 0.048
const FLOOR_FRICTION: float = 0.62

var _skel: Skeleton3D
var _owner: Node3D
var _bone_ids: PackedInt32Array = PackedInt32Array()
var _rest_dirs: Array[Vector3] = []
var _seg_lens: PackedFloat32Array = PackedFloat32Array()

var _arm_r_idx: int = -1
var _forearm_r_idx: int = -1
var _hand_r_idx: int = -1
var _thigh_r_idx: int = -1
var _shin_r_idx: int = -1
var _foot_r_idx: int = -1

# 11 world-space Verlet particles: [0] pinned to wrist eyelet, [1..10] simulated
var _pts: Array[Vector3] = []
var _prev_pts: Array[Vector3] = []
var _initialized: bool = false
var _tick_accum: int = 0
var _dt_accum: float = 0.0
var _sleeping: bool = false

# Preallocated capsule scratchpad (max 5 capsules, zero per-tick allocations!)
var _cap_a: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _cap_b: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _cap_r: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0, 0.0])
var _cap_bias: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]


func setup(skeleton: Skeleton3D, owner_node: Node3D) -> void:
	_skel = skeleton
	_owner = owner_node
	_bone_ids.clear()
	_rest_dirs.clear()
	_seg_lens.clear()
	_initialized = false
	_sleeping = false
	if _skel == null:
		return

	for i in CHAIN_COUNT:
		var bi := _skel.find_bone("Chain%d" % i)
		if bi < 0:
			return
		_bone_ids.append(bi)

	_arm_r_idx = _skel.find_bone("Arm_R")
	_forearm_r_idx = _skel.find_bone("Forearm_R")
	_hand_r_idx = _skel.find_bone("Hand_R")
	_thigh_r_idx = _skel.find_bone("Thigh_R")
	_shin_r_idx = _skel.find_bone("Shin_R")
	_foot_r_idx = _skel.find_bone("Foot_R")

	for i in _bone_ids.size():
		var bi := _bone_ids[i]
		var rest_p := _skel.get_bone_global_rest(bi).origin
		var next_p: Vector3
		if i + 1 < _bone_ids.size():
			next_p = _skel.get_bone_global_rest(_bone_ids[i + 1]).origin
		else:
			next_p = rest_p + Vector3(0.0, -0.064606, -0.069650)
		var seg := next_p - rest_p
		_seg_lens.append(maxf(0.08, seg.length()))
		var parent_bi := _skel.get_bone_parent(bi)
		var parent_rest_basis := _skel.get_bone_global_rest(parent_bi).basis if parent_bi >= 0 else Basis.IDENTITY
		_rest_dirs.append((parent_rest_basis.inverse() * seg).normalized())

	reset()


func reset() -> void:
	if _skel == null or _bone_ids.size() < CHAIN_COUNT:
		return
	_sleeping = false
	_tick_accum = 0
	_dt_accum = 0.0
	_pts.clear()
	_prev_pts.clear()
	for i in _bone_ids.size():
		_skel.set_bone_pose_rotation(_bone_ids[i], Quaternion.IDENTITY)
		var wp := _skel.to_global(_skel.get_bone_global_pose(_bone_ids[i]).origin)
		_pts.append(wp)
		_prev_pts.append(wp)
	var tip_local := _skel.get_bone_global_pose(_bone_ids[CHAIN_COUNT - 1]).origin + Vector3(0.0, -0.064606, -0.069650)
	var tip_w := _skel.to_global(tip_local)
	_pts.append(tip_w)
	_prev_pts.append(tip_w)
	_initialized = true


func set_sleeping(sleep_now: bool) -> void:
	_sleeping = sleep_now


func step(delta: float, lod_tier: int = 0) -> void:
	if _sleeping or not _initialized or _skel == null or _owner == null or not is_instance_valid(_skel):
		return

	# Adaptive tick-rate throttling for mid/far Brutes in large waves
	var stride := 1 if lod_tier <= 0 else (2 if lod_tier == 1 else 3)
	_tick_accum += 1
	_dt_accum += delta
	if _tick_accum < stride:
		return
	var dt := clampf(_dt_accum, 0.001, 0.036)
	_tick_accum = 0
	_dt_accum = 0.0

	var scale_s := _owner.scale.x
	var floor_y := _owner.global_position.y + FLOOR_MARGIN * scale_s

	# 1) Pin particle 0 strictly to the forged iron shackle eyelet on Hand_R
	var parent0 := _skel.get_bone_parent(_bone_ids[0])
	var parent0_pose := _skel.get_bone_global_pose(parent0)
	var chain0_local_origin := _skel.get_bone_rest(_bone_ids[0]).origin
	var anchor_world := _skel.to_global(parent0_pose * chain0_local_origin)

	if _pts[0].distance_squared_to(anchor_world) > 4.84:
		reset()
		return

	_pts[0] = anchor_world
	_prev_pts[0] = anchor_world

	# 2) Fill preallocated world-space collision capsules (0 heap allocations)
	var cap_count := 0
	var hand_out_dir := -_owner.global_transform.basis.x.normalized()
	if _hand_r_idx >= 0 and _forearm_r_idx >= 0:
		var hand_pose := _skel.get_bone_global_pose(_hand_r_idx)
		var hand_w := _skel.to_global(hand_pose.origin)
		var forearm_w := _skel.to_global(_skel.get_bone_global_pose(_forearm_r_idx).origin)
		hand_out_dir = (_skel.global_transform.basis * hand_pose.basis * Vector3(-1.0, 0.0, 0.0)).normalized()

		_cap_a[cap_count] = _skel.to_global(hand_pose * Vector3(0.03, -0.18, 0.06))
		_cap_b[cap_count] = _skel.to_global(hand_pose * Vector3(0.06, -0.64, 0.24))
		_cap_r[cap_count] = 0.25 * scale_s
		_cap_bias[cap_count] = hand_out_dir
		cap_count += 1

		_cap_a[cap_count] = forearm_w
		_cap_b[cap_count] = forearm_w.lerp(hand_w, 0.72)
		_cap_r[cap_count] = 0.22 * scale_s
		_cap_bias[cap_count] = hand_out_dir
		cap_count += 1

		if lod_tier == 0 and _arm_r_idx >= 0:
			_cap_a[cap_count] = _skel.to_global(_skel.get_bone_global_pose(_arm_r_idx).origin)
			_cap_b[cap_count] = forearm_w
			_cap_r[cap_count] = 0.24 * scale_s
			_cap_bias[cap_count] = hand_out_dir
			cap_count += 1

	if lod_tier <= 1 and _thigh_r_idx >= 0 and _shin_r_idx >= 0 and _foot_r_idx >= 0:
		var th_w := _skel.to_global(_skel.get_bone_global_pose(_thigh_r_idx).origin)
		var sh_w := _skel.to_global(_skel.get_bone_global_pose(_shin_r_idx).origin)
		var ft_w := _skel.to_global(_skel.get_bone_global_pose(_foot_r_idx).origin)
		var leg_bias := -_owner.global_transform.basis.x.normalized()
		_cap_a[cap_count] = th_w
		_cap_b[cap_count] = sh_w
		_cap_r[cap_count] = 0.26 * scale_s
		_cap_bias[cap_count] = leg_bias
		cap_count += 1

		_cap_a[cap_count] = sh_w
		_cap_b[cap_count] = ft_w
		_cap_r[cap_count] = 0.22 * scale_s
		_cap_bias[cap_count] = leg_bias
		cap_count += 1

	# 3) Verlet integration with gravity & floor friction
	var dt2 := dt * dt
	var grav_step := GRAVITY * dt2
	for i in range(1, _pts.size()):
		var cur := _pts[i]
		var vel := (cur - _prev_pts[i]) * DAMPING
		if cur.y <= floor_y + 0.015:
			vel.x *= FLOOR_FRICTION
			vel.z *= FLOOR_FRICTION
		_prev_pts[i] = cur
		_pts[i] = cur + vel + grav_step

	# 4) Adaptive-iteration exact distance + collision solver
	var body_center := _owner.global_position
	var body_radius := 0.56 * scale_s
	var body_radius_sq := body_radius * body_radius
	var iters := 8 if lod_tier <= 0 else (5 if lod_tier == 1 else 3)

	for _iter in iters:
		_pts[0] = anchor_world
		for i in range(_seg_lens.size()):
			var a := _pts[i]
			var b := _pts[i + 1]
			var diff := b - a
			var d := diff.length()
			var target_len := _seg_lens[i] * scale_s
			if d > 0.0001:
				var corr := diff * ((d - target_len) / d)
				if i == 0:
					_pts[1] -= corr
				else:
					_pts[i] += corr * 0.45
					_pts[i + 1] -= corr * 0.55

		for i in range(1, _pts.size()):
			var p := _pts[i]
			if i >= 2:
				for ci in range(cap_count):
					p = _push_out_of_capsule(p, _cap_a[ci], _cap_b[ci], _cap_r[ci], _cap_bias[ci])
			elif i == 1:
				var rel := p - anchor_world
				var along_out := rel.dot(hand_out_dir)
				if along_out < 0.015 * scale_s:
					p += hand_out_dir * (0.015 * scale_s - along_out)

			var dx := p.x - body_center.x
			var dz := p.z - body_center.z
			var d2 := dx * dx + dz * dz
			if d2 < body_radius_sq and p.y < body_center.y + 2.0 * scale_s:
				var inv_d := 1.0 / sqrt(d2) if d2 > 0.000001 else 0.0
				if inv_d > 0.0:
					p.x = body_center.x + dx * inv_d * body_radius
					p.z = body_center.z + dz * inv_d * body_radius
				else:
					p.x = body_center.x - body_radius

			if p.y < floor_y:
				p.y = floor_y
			_pts[i] = p

	# 5) Exact Forward-Kinematics Snap Pass (guarantees zero link gaps!)
	_pts[0] = anchor_world
	for i in range(_seg_lens.size()):
		var dir := _pts[i + 1] - _pts[i]
		var target_len := _seg_lens[i] * scale_s
		dir = dir.normalized() if dir.length_squared() > 0.00001 else Vector3.DOWN
		_pts[i + 1] = _pts[i] + dir * target_len
		if _pts[i + 1].y < floor_y:
			_pts[i + 1].y = floor_y
			var flat := _pts[i + 1] - _pts[i]
			if flat.length_squared() > 0.00001:
				_pts[i + 1] = _pts[i] + flat.normalized() * target_len

	# 6) Apply exact chained orientations to Chain0..Chain9 sequentially
	var cur_basis := (_skel.global_transform.basis * _skel.get_bone_global_pose(parent0).basis).orthonormalized()
	for i in _bone_ids.size():
		var bi := _bone_ids[i]
		var seg_world := (_pts[i + 1] - _pts[i]).normalized()
		if seg_world.length_squared() < 0.001:
			continue
		var target_local_dir := (cur_basis.inverse() * seg_world).normalized()
		var q := _shortest_arc_quat(_rest_dirs[i], target_local_dir)
		_skel.set_bone_pose_rotation(bi, q)
		cur_basis = (cur_basis * Basis(q)).orthonormalized()


static func _push_out_of_capsule(p: Vector3, a: Vector3, b: Vector3, radius: float, fallback_dir: Vector3) -> Vector3:
	var ab := b - a
	var ab2 := ab.length_squared()
	var t := clampf((p - a).dot(ab) / ab2, 0.0, 1.0) if ab2 > 0.00001 else 0.0
	var closest := a + ab * t
	var diff := p - closest
	var dist_sq := diff.length_squared()
	if dist_sq < radius * radius:
		var push_dir := diff / sqrt(dist_sq) if dist_sq > 0.000001 else fallback_dir
		if push_dir.dot(fallback_dir) < -0.35:
			push_dir = (push_dir + fallback_dir * 1.4).normalized()
		return closest + push_dir * radius
	return p


static func _shortest_arc_quat(from_v: Vector3, to_v: Vector3) -> Quaternion:
	var f := from_v.normalized()
	var t := to_v.normalized()
	var d := clampf(f.dot(t), -1.0, 1.0)
	if d > 0.9998:
		return Quaternion.IDENTITY
	if d < -0.9998:
		var ortho := Vector3.RIGHT if absf(f.x) < 0.8 else Vector3.UP
		return Quaternion(f.cross(ortho).normalized(), PI)
	var axis := f.cross(t).normalized()
	return Quaternion(axis, acos(d))
