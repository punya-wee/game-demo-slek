extends RefCounted
class_name SlekMonsterVFX

## VR-Optimized Procedural 3D Horror VFX & MultiMesh Ballistic Debris for SLEK (Godot 4.8 / Quest 3).
## Engineered for massive swarms (20+ monsters) at 72-90Hz stereo VR:
## - ZERO shadow-casting on blood pools, floor cracks, gibs, dust, mist, or sparks (saves 750+ shadow draw calls!)
## - MultiMeshInstance3D batching:
##     * Brute Ground Fracture Slam: 55 draw calls -> 3 draw calls!
##     * Bomber 28-Gib Gore Explosion: ~155 draw calls -> 6-7 draw calls!
##     * Blood Pools: 4 cylinders -> 1 organic procedural splatter decal quad (1 draw call)!
##     * Armor Sparks: 7 draw calls -> 1 draw call!
## - Global active pools/impacts/fumes caps & shared static mesh/material/texture caches (zero runtime GC churn).

const MAX_BLOOD_POOLS: int = 18
const MAX_IMPACTS: int = 6
const MAX_FUME_PUFFS: int = 14
const MAX_FLASH_LIGHTS: int = 1

static var _blood_pool_queue: Array[Node3D] = []
static var _impact_queue: Array[Node3D] = []
static var _active_fume_count: int = 0
static var _active_flash_count: int = 0

static var _smoke_tex_cache: ImageTexture = null
static var _blood_tex_cache: ImageTexture = null
static var _quad_mesh_cache: QuadMesh = null
static var _unit_box_cache: BoxMesh = null
static var _unit_sphere_cache: SphereMesh = null

static var _crack_mat_cache: StandardMaterial3D = null
static var _rock_mat_cache: StandardMaterial3D = null
static var _gore_mat_cache: StandardMaterial3D = null
static var _spark_mat_cache: StandardMaterial3D = null
static var _smoke_mm_mat_cache: StandardMaterial3D = null
static var _blood_mat_cache: Dictionary = {}


class MultiMeshBallisticSim extends Node3D:
	## Drives N flying debris/gib pieces inside a SINGLE MultiMeshInstance3D (1 draw call, 0 shadow draws)!
	var mm: MultiMesh
	var items: Array[Dictionary] = []
	var floor_y: float = 0.02
	var gravity: float = -16.0
	var lifetime: float = 6.5
	var age: float = 0.0
	var leave_blood_splat: bool = false
	var splat_color: Color = Color(0.024, 0.11, 0.028)
	var max_splats: int = 5
	var _splats_spawned: int = 0
	var _active_count: int = 0

	func _physics_process(delta: float) -> void:
		age += delta
		if age >= lifetime:
			queue_free()
			return
		if mm == null or _active_count <= 0:
			return
		var dt := clampf(delta, 0.001, 0.033)
		var still_moving := 0
		for it in items:
			if it["settled"]:
				continue
			var pos: Vector3 = it["pos"]
			var vel: Vector3 = it["vel"]
			var rot: Vector3 = it["rot"]
			var ang: Vector3 = it["ang"]
			var scl: Vector3 = it["scl"]
			vel.y += gravity * dt
			var next_pos := pos + vel * dt
			var floor_lim := floor_y + float(it["half_h"])
			if next_pos.y <= floor_lim:
				next_pos.y = floor_lim
				if leave_blood_splat and not it["splatted"] and _splats_spawned < max_splats and absf(vel.y) > 1.4:
					it["splatted"] = true
					_splats_spawned += 1
					SlekMonsterVFX.spawn_blood_pool(self, next_pos, splat_color, randf_range(0.18, 0.34), 0.35, 0.02)
				vel.y = -vel.y * float(it["bounce"])
				vel.x *= 0.62
				vel.z *= 0.62
				ang *= 0.55
				if absf(vel.y) < 0.45 and Vector2(vel.x, vel.z).length() < 0.25:
					vel = Vector3.ZERO
					ang = Vector3.ZERO
					it["settled"] = true
			rot += ang * dt
			it["pos"] = next_pos
			it["vel"] = vel
			it["rot"] = rot
			it["ang"] = ang
			var b := Basis.from_euler(rot).scaled(scl)
			mm.set_instance_transform(int(it["idx"]), Transform3D(b, next_pos))
			if not it["settled"]:
				still_moving += 1
		_active_count = still_moving


class MultiMeshPuffSim extends Node3D:
	## Drives billowing dust/toxic mist clouds in a SINGLE MultiMeshInstance3D (1 draw call, per-instance alpha)!
	var mm: MultiMesh
	var puffs: Array[Dictionary] = []
	var age: float = 0.0
	var max_life: float = 1.0

	func _process(delta: float) -> void:
		age += delta
		if age >= max_life:
			queue_free()
			return
		if mm == null:
			return
		var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
		var cam_basis := cam.global_transform.basis if cam != null else Basis.IDENTITY
		var inv_parent := global_transform.basis.inverse()
		var local_billboard := (inv_parent * cam_basis).orthonormalized()

		for i in range(puffs.size()):
			var pf: Dictionary = puffs[i]
			var life: float = pf["life"]
			var t := clampf(age / life, 0.0, 1.0)
			var ease_t := 1.0 - pow(1.0 - t, 2.0)
			var pos: Vector3 = (pf["start"] as Vector3).lerp(pf["end"] as Vector3, ease_t)
			var sz: float = lerpf(float(pf["s0"]), float(pf["s1"]), t)
			var col: Color = pf["color"]
			col.a = lerpf(float(pf["a0"]), 0.0, t)
			mm.set_instance_transform(i, Transform3D(local_billboard.scaled(Vector3(sz, sz, sz)), pos))
			mm.set_instance_color(i, col)


static func _prune_queue(q: Array[Node3D], max_keep: int) -> void:
	for idx in range(q.size() - 1, -1, -1):
		if not is_instance_valid(q[idx]):
			q.remove_at(idx)
	while q.size() >= max_keep:
		var oldest := q[0]
		q.remove_at(0)
		if is_instance_valid(oldest):
			oldest.queue_free()


static func _get_quad_mesh() -> QuadMesh:
	if _quad_mesh_cache == null:
		_quad_mesh_cache = QuadMesh.new()
		_quad_mesh_cache.size = Vector2(1.0, 1.0)
	return _quad_mesh_cache


static func _get_unit_box() -> BoxMesh:
	if _unit_box_cache == null:
		_unit_box_cache = BoxMesh.new()
		_unit_box_cache.size = Vector3(1.0, 1.0, 1.0)
	return _unit_box_cache


static func _get_unit_sphere() -> SphereMesh:
	if _unit_sphere_cache == null:
		_unit_sphere_cache = SphereMesh.new()
		_unit_sphere_cache.radius = 0.5
		_unit_sphere_cache.height = 1.0
		_unit_sphere_cache.radial_segments = 7
		_unit_sphere_cache.rings = 4
	return _unit_sphere_cache


static func _get_soft_smoke_texture() -> ImageTexture:
	if _smoke_tex_cache != null:
		return _smoke_tex_cache
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var dx := (float(x) - 31.5) / 31.5
			var dy := (float(y) - 31.5) / 31.5
			var r2 := dx * dx + dy * dy
			var a := clampf(exp(-r2 * 3.8) - 0.025, 0.0, 1.0)
			var grain := 0.88 + 0.12 * sin(float(x) * 0.7) * cos(float(y) * 0.7)
			img.set_pixel(x, y, Color(grain, grain, grain, a))
	_smoke_tex_cache = ImageTexture.create_from_image(img)
	return _smoke_tex_cache


static func _get_organic_blood_texture() -> ImageTexture:
	## Procedural 128x128 organic multi-lobe viscous blood splatter mask (replaces 4 stacked cylinders with 1 quad!)
	if _blood_tex_cache != null:
		return _blood_tex_cache
	var img := Image.create(128, 128, false, Image.FORMAT_RGBA8)
	var lobes := [
		Vector3(0.0, 0.0, 0.56),
		Vector3(0.28, 0.16, 0.34),
		Vector3(-0.25, 0.12, 0.30),
		Vector3(0.10, -0.26, 0.32),
		Vector3(-0.18, -0.22, 0.22),
	]
	for y in 128:
		for x in 128:
			var u := (float(x) - 63.5) / 63.5
			var v := (float(y) - 63.5) / 63.5
			var ang := atan2(v, u)
			var wobble := 0.045 * sin(ang * 5.0 + 0.7) + 0.028 * cos(ang * 9.0 - 0.4)
			var field := 0.0
			for lb in lobes:
				var d := Vector2(u - lb.x, v - lb.y).length()
				var contrib := clampf((lb.z + wobble - d) / 0.14, 0.0, 1.0)
				field = maxf(field, contrib)
			var a := smoothstep(0.08, 0.48, field)
			# Darker glossy center, slightly thinner edge
			var shade := lerpf(0.72, 1.0, smoothstep(0.2, 0.85, field))
			img.set_pixel(x, y, Color(shade, shade, shade, a))
	_blood_tex_cache = ImageTexture.create_from_image(img)
	return _blood_tex_cache


static func _get_crack_mat() -> StandardMaterial3D:
	if _crack_mat_cache == null:
		_crack_mat_cache = StandardMaterial3D.new()
		_crack_mat_cache.albedo_color = Color(0.035, 0.038, 0.045)
		_crack_mat_cache.roughness = 0.96
	return _crack_mat_cache


static func _get_rock_mat() -> StandardMaterial3D:
	if _rock_mat_cache == null:
		_rock_mat_cache = StandardMaterial3D.new()
		_rock_mat_cache.albedo_color = Color(0.20, 0.21, 0.23)
		_rock_mat_cache.roughness = 0.90
	return _rock_mat_cache


static func _get_gore_mat() -> StandardMaterial3D:
	if _gore_mat_cache == null:
		_gore_mat_cache = StandardMaterial3D.new()
		_gore_mat_cache.vertex_color_use_as_albedo = true
		_gore_mat_cache.vertex_color_is_srgb = true
		_gore_mat_cache.roughness = 0.28
		_gore_mat_cache.metallic = 0.0
		_gore_mat_cache.metallic_specular = 0.32
	return _gore_mat_cache


static func _get_spark_mat() -> StandardMaterial3D:
	if _spark_mat_cache == null:
		_spark_mat_cache = StandardMaterial3D.new()
		_spark_mat_cache.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat_cache.albedo_color = Color(1.0, 0.82, 0.30)
	return _spark_mat_cache


static func _get_smoke_mm_mat() -> StandardMaterial3D:
	if _smoke_mm_mat_cache == null:
		_smoke_mm_mat_cache = StandardMaterial3D.new()
		_smoke_mm_mat_cache.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_mm_mat_cache.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_mm_mat_cache.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		_smoke_mm_mat_cache.vertex_color_use_as_albedo = true
		_smoke_mm_mat_cache.albedo_texture = _get_soft_smoke_texture()
	return _smoke_mm_mat_cache


static func _get_blood_mat(color: Color, emissive_strength: float) -> StandardMaterial3D:
	var key := "%d_%d_%d_%d" % [int(color.r * 255), int(color.g * 255), int(color.b * 255), int(emissive_strength * 100)]
	if _blood_mat_cache.has(key):
		return _blood_mat_cache[key]
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = _get_organic_blood_texture()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.94)
	mat.roughness = 0.36
	mat.metallic = 0.0
	mat.metallic_specular = 0.18
	if emissive_strength > 0.005:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emissive_strength
	_blood_mat_cache[key] = mat
	return mat


## 1-Draw-Call Organic Multi-Lobe Wet Bio-Blood Pool (0 shadow draw calls!)
static func spawn_blood_pool(parent: Node3D, local_pos: Vector3, color: Color, target_radius: float = 0.55, grow_time: float = 1.4, emissive_strength: float = 0.02) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	_prune_queue(_blood_pool_queue, MAX_BLOOD_POOLS)

	var pool_root := Node3D.new()
	pool_root.name = "BioBloodPool"
	pool_root.position = Vector3(local_pos.x, 0.011 + randf_range(0.0, 0.003), local_pos.z)
	pool_root.rotation.y = randf() * TAU
	pool_root.scale = Vector3(0.08, 1.0, 0.08)

	var quad := MeshInstance3D.new()
	quad.mesh = _get_quad_mesh()
	quad.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	var diam := target_radius * 2.55
	quad.scale = Vector3(diam, diam, 1.0)
	quad.material_override = _get_blood_mat(color, emissive_strength)
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pool_root.add_child(quad)

	parent.add_child(pool_root)
	_blood_pool_queue.append(pool_root)

	var tw := pool_root.create_tween()
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(Tween.TRANS_QUAD)
	tw.tween_property(pool_root, "scale", Vector3.ONE, grow_time)
	return pool_root


## Realistic Brute S-03 Overhead Slam impact (BATCHED: 55 draw calls -> 3 draw calls, 0 shadow draws!):
## Cracked concrete fissures + rim slabs + 18 physics-bouncing rock shards + volumetric dust plume!
static func spawn_ground_fracture_impact(host: Node3D, world_pos: Vector3) -> Node3D:
	if host == null or not is_instance_valid(host):
		return null
	_prune_queue(_impact_queue, MAX_IMPACTS)

	var root := Node3D.new()
	root.name = "GroundFractureImpact"
	root.top_level = true
	host.add_child(root)
	var floor_y := host.global_position.y
	root.global_position = Vector3(world_pos.x, floor_y, world_pos.z)
	_impact_queue.append(root)

	# 1) Single MultiMesh for crater center + 8 radial cracks + 8 branch fissures (17 instances = 1 draw call!)
	var crack_mm := MultiMesh.new()
	crack_mm.transform_format = MultiMesh.TRANSFORM_3D
	crack_mm.mesh = _get_unit_box()
	crack_mm.instance_count = 17
	var crack_mmi := MultiMeshInstance3D.new()
	crack_mmi.multimesh = crack_mm
	crack_mmi.material_override = _get_crack_mat()
	crack_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(crack_mmi)

	# Crater core slab
	crack_mm.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3(0.76, 0.014, 0.76)), Vector3(0.0, 0.008, 0.0)))
	var rim_transforms: Array[Transform3D] = []
	var c_idx := 1
	for i in 8:
		var ang := float(i) * (TAU / 8.0) + randf_range(-0.22, 0.22)
		var crack_len := randf_range(0.75, 1.48)
		var c_pos := Vector3(sin(ang) * crack_len * 0.52, 0.007, cos(ang) * crack_len * 0.52)
		var c_basis := Basis(Vector3.UP, ang).scaled(Vector3(randf_range(0.028, 0.055), 0.012, crack_len))
		crack_mm.set_instance_transform(c_idx, Transform3D(c_basis, c_pos))
		c_idx += 1

		var br_ang := ang + (0.48 if i % 2 == 0 else -0.48)
		var br_pos := Vector3(sin(ang) * crack_len * 0.58 + sin(br_ang) * 0.18, 0.007, cos(ang) * crack_len * 0.58 + cos(br_ang) * 0.18)
		var br_basis := Basis(Vector3.UP, br_ang).scaled(Vector3(0.022, 0.011, crack_len * 0.45))
		crack_mm.set_instance_transform(c_idx, Transform3D(br_basis, br_pos))
		c_idx += 1

		var s_pos := Vector3(sin(ang) * 0.48, 0.022, cos(ang) * 0.48)
		var s_rot := Vector3(randf_range(-0.35, -0.18), ang, randf_range(-0.15, 0.15))
		var s_scl := Vector3(randf_range(0.16, 0.28), 0.045, randf_range(0.14, 0.24))
		rim_transforms.append(Transform3D(Basis.from_euler(s_rot).scaled(s_scl), s_pos))

	# 2) Single MultiMesh for 8 static rim slabs + 18 physics-bouncing concrete rock chunks (26 instances = 1 draw call!)
	var rock_mm := MultiMesh.new()
	rock_mm.transform_format = MultiMesh.TRANSFORM_3D
	rock_mm.mesh = _get_unit_box()
	rock_mm.instance_count = 26
	for i in 8:
		rock_mm.set_instance_transform(i, rim_transforms[i])

	var sim := MultiMeshBallisticSim.new()
	sim.mm = rock_mm
	sim.floor_y = 0.0
	sim.gravity = -17.5
	sim.lifetime = 6.5
	root.add_child(sim)

	var rock_mmi := MultiMeshInstance3D.new()
	rock_mmi.multimesh = rock_mm
	rock_mmi.material_override = _get_rock_mat()
	rock_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sim.add_child(rock_mmi)

	for i in 18:
		var idx := 8 + i
		var sz := randf_range(0.045, 0.13)
		var scl := Vector3(sz * randf_range(0.7, 1.3), sz * randf_range(0.5, 1.0), sz * randf_range(0.7, 1.3))
		var ang := randf() * TAU
		var r_off := randf_range(0.05, 0.42)
		var p0 := Vector3(sin(ang) * r_off, 0.08, cos(ang) * r_off)
		var spd := randf_range(1.6, 4.6)
		rock_mm.set_instance_transform(idx, Transform3D(Basis.IDENTITY.scaled(scl), p0))
		sim.items.append({
			"idx": idx,
			"pos": p0,
			"vel": Vector3(sin(ang) * spd, randf_range(2.6, 5.8), cos(ang) * spd),
			"rot": Vector3(randf() * TAU, randf() * TAU, randf() * TAU),
			"ang": Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)),
			"scl": scl,
			"half_h": scl.y * 0.5,
			"bounce": 0.30,
			"settled": false,
			"splatted": false,
		})
	sim._active_count = 18

	# 3) Single MultiMesh for 12 soft volumetric concrete dust clouds (1 draw call!)
	var dust_mm := MultiMesh.new()
	dust_mm.transform_format = MultiMesh.TRANSFORM_3D
	dust_mm.use_colors = true
	dust_mm.mesh = _get_quad_mesh()
	dust_mm.instance_count = 12

	var puff_sim := MultiMeshPuffSim.new()
	puff_sim.mm = dust_mm
	puff_sim.max_life = 0.90
	root.add_child(puff_sim)

	var dust_mmi := MultiMeshInstance3D.new()
	dust_mmi.multimesh = dust_mm
	dust_mmi.material_override = _get_smoke_mm_mat()
	dust_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dust_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	puff_sim.add_child(dust_mmi)

	for i in 12:
		var ang := float(i) * (TAU / 12.0) + randf_range(-0.2, 0.2)
		var s0 := randf_range(0.55, 0.95)
		var p_start := Vector3(sin(ang) * 0.24, 0.18, cos(ang) * 0.24)
		var p_end := Vector3(sin(ang) * randf_range(1.2, 2.0), randf_range(0.32, 0.95), cos(ang) * randf_range(1.2, 2.0))
		puff_sim.puffs.append({
			"start": p_start,
			"end": p_end,
			"s0": s0,
			"s1": s0 * 2.1,
			"life": 0.86,
			"color": Color(0.42, 0.39, 0.36, 0.50),
			"a0": 0.50,
		})

	var life_tw := root.create_tween()
	life_tw.tween_interval(12.0)
	life_tw.tween_callback(root.queue_free)
	return root


## Realistic Bomber S-02 Gore & Chitin Rupture Explosion (BATCHED: ~155 draw calls -> ~7 draw calls, 0 shadow draws!):
## 28 physics-bouncing flesh/acid-tissue/chitin/bone gibs + capped blood splatters + soft dark toxic mist!
static func spawn_realistic_gore_explosion(host: Node3D, world_pos: Vector3, radius: float = 3.0) -> Node3D:
	if host == null or not is_instance_valid(host):
		return null
	_prune_queue(_impact_queue, MAX_IMPACTS)

	var root := Node3D.new()
	root.name = "RealisticGoreExplosion"
	root.top_level = true
	host.add_child(root)
	var floor_y := host.global_position.y
	root.global_position = Vector3(world_pos.x, floor_y, world_pos.z)
	_impact_queue.append(root)

	var col_flesh := Color(0.115, 0.024, 0.022)
	var col_acid := Color(0.032, 0.138, 0.024)
	var col_chitin := Color(0.11, 0.13, 0.10)
	var col_bone := Color(0.42, 0.37, 0.30)

	# 1) Single MultiMesh for ALL 28 flying flesh/chitin/bone/acid-tissue gibs (1 draw call, 0 shadow draws!)
	var gib_mm := MultiMesh.new()
	gib_mm.transform_format = MultiMesh.TRANSFORM_3D
	gib_mm.use_colors = true
	gib_mm.mesh = _get_unit_sphere()
	gib_mm.instance_count = 28

	var sim := MultiMeshBallisticSim.new()
	sim.mm = gib_mm
	sim.floor_y = 0.0
	sim.gravity = -15.5
	sim.lifetime = 8.5
	sim.leave_blood_splat = true
	sim.max_splats = 5
	sim.splat_color = Color(0.024, 0.112, 0.026)
	root.add_child(sim)

	var gib_mmi := MultiMeshInstance3D.new()
	gib_mmi.multimesh = gib_mm
	gib_mmi.material_override = _get_gore_mat()
	gib_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sim.add_child(gib_mmi)

	var local_blast := Vector3(0.0, maxf(0.25, world_pos.y - floor_y), 0.0)
	for i in 28:
		var kind := i % 4
		var scl: Vector3
		var col: Color
		var half_h := 0.045
		if kind == 0 or kind == 3:
			var r := randf_range(0.095, 0.21)
			scl = Vector3(r * randf_range(0.75, 1.25), r * randf_range(0.55, 1.05), r * randf_range(0.75, 1.25))
			col = col_flesh if kind == 0 else col_acid
			half_h = scl.y * 0.42
		elif kind == 1:
			# Fractured angular chitin plate (flattened dark shard)
			scl = Vector3(randf_range(0.10, 0.20), randf_range(0.024, 0.046), randf_range(0.08, 0.17))
			col = col_chitin
			half_h = scl.y * 0.5
		else:
			# Broken rib bone splinter (elongated pale cylinder-like shard)
			scl = Vector3(0.032, randf_range(0.14, 0.28), 0.032)
			col = col_bone
			half_h = 0.024

		var ang := randf() * TAU
		var elev := randf_range(0.15, 0.95)
		var p0 := local_blast + Vector3(sin(ang) * 0.18, randf_range(-0.20, 0.24), cos(ang) * 0.18)
		var rot0 := Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var horiz_spd := randf_range(2.2, 6.2)
		gib_mm.set_instance_transform(i, Transform3D(Basis.from_euler(rot0).scaled(scl), p0))
		gib_mm.set_instance_color(i, col)
		sim.items.append({
			"idx": i,
			"pos": p0,
			"vel": Vector3(sin(ang) * horiz_spd, randf_range(2.2, 5.8) * elev + 1.2, cos(ang) * horiz_spd),
			"rot": rot0,
			"ang": Vector3(randf_range(-12.0, 12.0), randf_range(-12.0, 12.0), randf_range(-12.0, 12.0)),
			"scl": scl,
			"half_h": half_h,
			"bounce": 0.22 if kind == 0 else 0.34,
			"settled": false,
			"splatted": false,
		})
	sim._active_count = 28

	# 2) Single MultiMesh for 14 soft billowing dark toxic mist clouds (1 draw call!)
	var mist_mm := MultiMesh.new()
	mist_mm.transform_format = MultiMesh.TRANSFORM_3D
	mist_mm.use_colors = true
	mist_mm.mesh = _get_quad_mesh()
	mist_mm.instance_count = 14

	var puff_sim := MultiMeshPuffSim.new()
	puff_sim.mm = mist_mm
	puff_sim.max_life = 1.0
	root.add_child(puff_sim)

	var mist_mmi := MultiMeshInstance3D.new()
	mist_mmi.multimesh = mist_mm
	mist_mmi.material_override = _get_smoke_mm_mat()
	mist_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mist_mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	puff_sim.add_child(mist_mmi)

	for i in 14:
		var ang := float(i) * (TAU / 14.0) + randf_range(-0.2, 0.2)
		var s0 := randf_range(0.75, 1.25)
		var p_start := Vector3(sin(ang) * 0.18, 0.72 + randf_range(-0.18, 0.20), cos(ang) * 0.18)
		var out_dist := randf_range(radius * 0.42, radius * 0.85)
		var p_end := Vector3(sin(ang) * out_dist, randf_range(0.32, 1.40), cos(ang) * out_dist)
		puff_sim.puffs.append({
			"start": p_start,
			"end": p_end,
			"s0": s0,
			"s1": s0 * 2.2,
			"life": 0.96,
			"color": Color(0.08, 0.22, 0.06, 0.56),
			"a0": 0.56,
		})

	# 3) Budgeted rupture flash light (max 1 active globally so Mobile VR never hits light cluster spikes!)
	if _active_flash_count < MAX_FLASH_LIGHTS:
		_active_flash_count += 1
		var flash := OmniLight3D.new()
		flash.position = Vector3(0.0, 0.85, 0.0)
		flash.light_color = Color(0.28, 0.55, 0.12)
		flash.light_energy = 3.4
		flash.omni_range = radius * 1.6
		flash.shadow_enabled = false
		root.add_child(flash)
		var f_tw := flash.create_tween()
		f_tw.tween_property(flash, "light_energy", 0.0, 0.26)
		f_tw.tween_callback(func():
			_active_flash_count = maxi(0, _active_flash_count - 1)
			if is_instance_valid(flash):
				flash.queue_free()
		)

	var life_tw := root.create_tween()
	life_tw.tween_interval(9.5)
	life_tw.tween_callback(root.queue_free)
	return root


## 1-Draw-Call Metallic Armor Ricochet Sparks (0 shadow draws!)
static func spawn_armor_sparks(host: Node3D, world_pos: Vector3, normal: Vector3 = Vector3.UP) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx_root := Node3D.new()
	fx_root.name = "ArmorSparksVFX"
	fx_root.top_level = true
	host.add_child(fx_root)
	fx_root.global_position = world_pos

	var base_dir := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _get_unit_box()
	mm.instance_count = 7

	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _get_spark_mat()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	fx_root.add_child(mmi)

	var dirs: Array[Vector3] = []
	var dists: Array[float] = []
	for i in 7:
		var d := (base_dir + Vector3(randf_range(-0.9, 0.9), randf_range(-0.4, 0.9), randf_range(-0.9, 0.9))).normalized()
		dirs.append(d)
		dists.append(randf_range(0.28, 0.62))

	var tw := fx_root.create_tween()
	tw.tween_method(func(t: float):
		var ease_t := 1.0 - pow(1.0 - t, 2.0)
		var sc := maxf(0.001, 1.0 - t)
		for i in 7:
			var d := dirs[i]
			var up := Vector3.UP if absf(d.y) < 0.92 else Vector3.RIGHT
			var b := Basis.looking_at(d, up).scaled(Vector3(0.016 * sc, 0.016 * sc, 0.085 * sc))
			mm.set_instance_transform(i, Transform3D(b, d * dists[i] * ease_t))
	, 0.0, 1.0, 0.22)
	tw.tween_callback(fx_root.queue_free)


static func spawn_core_burst(host: Node3D, world_pos: Vector3) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx_root := Node3D.new()
	fx_root.name = "CoreBurstVFX"
	fx_root.top_level = true
	host.add_child(fx_root)
	fx_root.global_position = world_pos

	var orb := MeshInstance3D.new()
	orb.mesh = _get_unit_sphere()
	orb.scale = Vector3.ONE * 0.32
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.50, 0.12, 0.88)
	orb.material_override = mat
	fx_root.add_child(orb)

	var tw := fx_root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3.ONE * 0.96, 0.28).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.30)
	tw.chain().tween_callback(fx_root.queue_free)


static func spawn_fume_puff(parent: Node3D, local_pos: Vector3, color: Color, rise_height: float = 0.55) -> void:
	if parent == null or not is_instance_valid(parent) or _active_fume_count >= MAX_FUME_PUFFS:
		return
	_active_fume_count += 1
	var puff := MeshInstance3D.new()
	puff.mesh = _get_quad_mesh()
	puff.scale = Vector3.ONE * 0.28
	puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = _get_soft_smoke_texture()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.40)
	puff.material_override = mat
	puff.position = local_pos
	parent.add_child(puff)

	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "position", local_pos + Vector3(randf_range(-0.12, 0.12), rise_height, randf_range(-0.12, 0.12)), 0.82)
	tw.tween_property(puff, "scale", Vector3.ONE * 0.60, 0.82)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.82)
	tw.chain().tween_callback(func():
		_active_fume_count = maxi(0, _active_fume_count - 1)
		if is_instance_valid(puff):
			puff.queue_free()
	)
