extends RefCounted
class_name SlekMonsterVFX

## Realistic procedural 3D horror VFX & lightweight debris physics for SLEK (Godot 4.8 / Quest 3).
## - Dark wet multi-lobe bio-blood puddles
## - Realistic cracked concrete floor + 18 physics-bouncing rock chunks + dust plume (Brute Slam)
## - Visceral exploding gore gibs (flesh chunks, chitin armor plates, bone ribs, dark acid mist & splatters)
## - Metallic armor ricochet sparks, molten core burst, and dorsal fume puffs.

class BallisticDebrisSim extends Node3D:
	## Simulates real gravity, 3D tumble rotation, floor bounce, friction, and impact blood splatters!
	var items: Array[Dictionary] = []
	var floor_y: float = 0.02
	var gravity: float = -16.0
	var lifetime: float = 5.5
	var age: float = 0.0
	var leave_blood_splat: bool = false
	var splat_color: Color = Color(0.024, 0.11, 0.028)

	func _physics_process(delta: float) -> void:
		age += delta
		if age >= lifetime:
			queue_free()
			return
		var dt := clampf(delta, 0.001, 0.033)
		for it in items:
			if it["settled"]:
				continue
			var node: Node3D = it["node"]
			if not is_instance_valid(node):
				continue
			var vel: Vector3 = it["vel"]
			var ang: Vector3 = it["ang"]
			vel.y += gravity * dt
			var next_pos := node.global_position + vel * dt
			if next_pos.y <= floor_y + float(it["half_h"]):
				next_pos.y = floor_y + float(it["half_h"])
				if leave_blood_splat and not it["splatted"] and absf(vel.y) > 1.4:
					it["splatted"] = true
					SlekMonsterVFX.spawn_blood_pool(self, to_local(next_pos), splat_color, randf_range(0.14, 0.30), 0.35, 0.02)
				vel.y = -vel.y * float(it["bounce"])
				vel.x *= 0.62
				vel.z *= 0.62
				ang *= 0.55
				if absf(vel.y) < 0.45 and Vector2(vel.x, vel.z).length() < 0.25:
					vel = Vector3.ZERO
					ang = Vector3.ZERO
					it["settled"] = true
			node.global_position = next_pos
			node.rotation += ang * dt
			it["vel"] = vel
			it["ang"] = ang

static var _smoke_tex_cache: ImageTexture = null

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
			# Subtle organic grain so smoke looks gritty, not plastic
			var grain := 0.88 + 0.12 * sin(float(x) * 0.7) * cos(float(y) * 0.7)
			img.set_pixel(x, y, Color(grain, grain, grain, a))
	_smoke_tex_cache = ImageTexture.create_from_image(img)
	return _smoke_tex_cache

static func _make_soft_smoke_puff(size: float, color: Color) -> MeshInstance3D:
	var puff := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	puff.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.albedo_texture = _get_soft_smoke_texture()
	mat.albedo_color = color
	puff.material_override = mat
	return puff

static func spawn_blood_pool(parent: Node3D, local_pos: Vector3, color: Color, target_radius: float = 0.55, grow_time: float = 1.4, emissive_strength: float = 0.02) -> Node3D:
	if parent == null or not is_instance_valid(parent):
		return null
	var pool_root := Node3D.new()
	pool_root.name = "BioBloodPool"
	pool_root.position = Vector3(local_pos.x, 0.009, local_pos.z)
	pool_root.scale = Vector3(0.06, 1.0, 0.06)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.42
	mat.metallic = 0.0
	mat.metallic_specular = 0.14
	if emissive_strength > 0.005:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emissive_strength

	var lobes := [
		{"off": Vector3(0.0, 0.0, 0.0), "r": target_radius * 0.90},
		{"off": Vector3(target_radius * 0.44, -0.001, target_radius * 0.24), "r": target_radius * 0.54},
		{"off": Vector3(-target_radius * 0.38, -0.001, target_radius * 0.16), "r": target_radius * 0.48},
		{"off": Vector3(target_radius * 0.14, -0.001, -target_radius * 0.36), "r": target_radius * 0.50},
	]
	for lb in lobes:
		var m := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = float(lb["r"])
		cyl.bottom_radius = float(lb["r"]) * 1.05
		cyl.height = 0.010
		cyl.radial_segments = 16
		m.mesh = cyl
		m.position = lb["off"]
		m.material_override = mat
		pool_root.add_child(m)

	parent.add_child(pool_root)

	var tw := pool_root.create_tween()
	tw.set_ease(Tween.EASE_OUT)
	tw.set_trans(Tween.TRANS_QUAD)
	tw.tween_property(pool_root, "scale", Vector3(1.0, 1.0, 1.0), grow_time)
	return pool_root

## Realistic Brute S-03 Overhead Slam impact:
## Cracked concrete floor fissures + sunken crater rim + 18 physics-bouncing rock shards + dusty debris plume!
## (NO glowing orange arcade ring!)
static func spawn_ground_fracture_impact(host: Node3D, world_pos: Vector3) -> Node3D:
	if host == null or not is_instance_valid(host):
		return null
	var root := Node3D.new()
	root.name = "GroundFractureImpact"
	root.top_level = true
	host.add_child(root)
	var floor_y := host.global_position.y
	root.global_position = Vector3(world_pos.x, floor_y, world_pos.z)

	# 1) Dark sunken crushed concrete crater core
	var crack_mat := StandardMaterial3D.new()
	crack_mat.albedo_color = Color(0.035, 0.038, 0.045)
	crack_mat.roughness = 0.96

	var rock_mat := StandardMaterial3D.new()
	rock_mat.albedo_color = Color(0.20, 0.21, 0.23)
	rock_mat.roughness = 0.90

	var crater := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.48
	cm.height = 0.014
	cm.radial_segments = 11
	crater.mesh = cm
	crater.position = Vector3(0.0, 0.008, 0.0)
	crater.material_override = crack_mat
	root.add_child(crater)

	# 2) 8 Jagged radial fracture crack lines splitting outward through the concrete floor!
	for i in 8:
		var ang := float(i) * (TAU / 8.0) + randf_range(-0.22, 0.22)
		var crack_len := randf_range(0.75, 1.48)
		var crack := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(0.028, 0.055), 0.012, crack_len)
		crack.mesh = bm
		crack.position = Vector3(sin(ang) * crack_len * 0.52, 0.007, cos(ang) * crack_len * 0.52)
		crack.rotation.y = ang
		crack.material_override = crack_mat
		root.add_child(crack)

		# Small jagged branch crack off main fissure
		var br := MeshInstance3D.new()
		var bbm := BoxMesh.new()
		bbm.size = Vector3(0.022, 0.011, crack_len * 0.45)
		br.mesh = bbm
		var br_ang := ang + (0.48 if i % 2 == 0 else -0.48)
		br.position = Vector3(sin(ang) * crack_len * 0.58 + sin(br_ang) * 0.18, 0.007, cos(ang) * crack_len * 0.58 + cos(br_ang) * 0.18)
		br.rotation.y = br_ang
		br.material_override = crack_mat
		root.add_child(br)

		# Upturned broken concrete rim slab around the crater edge!
		var slab := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(randf_range(0.16, 0.28), 0.045, randf_range(0.14, 0.24))
		slab.mesh = sm
		slab.position = Vector3(sin(ang) * 0.48, 0.022, cos(ang) * 0.48)
		slab.rotation = Vector3(randf_range(-0.35, -0.18), ang, randf_range(-0.15, 0.15))
		slab.material_override = rock_mat
		root.add_child(slab)

	# 3) 18 Physics-Simulated Flying Concrete Rock Chunks!
	var sim := BallisticDebrisSim.new()
	sim.floor_y = floor_y
	sim.gravity = -17.5
	sim.lifetime = 6.5
	root.add_child(sim)
	for i in 18:
		var chunk := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var sz := randf_range(0.045, 0.13)
		bm.size = Vector3(sz * randf_range(0.7, 1.3), sz * randf_range(0.5, 1.0), sz * randf_range(0.7, 1.3))
		chunk.mesh = bm
		chunk.material_override = rock_mat
		sim.add_child(chunk)
		var ang := randf() * TAU
		var r_off := randf_range(0.05, 0.42)
		chunk.global_position = Vector3(world_pos.x + sin(ang) * r_off, floor_y + 0.08, world_pos.z + cos(ang) * r_off)
		var spd := randf_range(1.6, 4.6)
		sim.items.append({
			"node": chunk,
			"vel": Vector3(sin(ang) * spd, randf_range(2.6, 5.8), cos(ang) * spd),
			"ang": Vector3(randf_range(-9.0, 9.0), randf_range(-9.0, 9.0), randf_range(-9.0, 9.0)),
			"half_h": bm.size.y * 0.5,
			"bounce": 0.30,
			"settled": false,
			"splatted": false,
		})

	# 4) Soft volumetric concrete dust & grit clouds billowing low along the cracked floor (NO hard sphere bubbles!)
	var dust_tw := root.create_tween()
	dust_tw.set_parallel(true)
	for i in 12:
		var puff := _make_soft_smoke_puff(randf_range(0.55, 0.95), Color(0.42, 0.39, 0.36, 0.52))
		var d_mat := puff.material_override as StandardMaterial3D
		var ang := float(i) * (TAU / 12.0) + randf_range(-0.2, 0.2)
		puff.position = Vector3(sin(ang) * 0.24, 0.18, cos(ang) * 0.24)
		root.add_child(puff)
		var end_p := Vector3(sin(ang) * randf_range(1.2, 2.0), randf_range(0.32, 0.95), cos(ang) * randf_range(1.2, 2.0))
		dust_tw.tween_property(puff, "position", end_p, 0.78).set_ease(Tween.EASE_OUT)
		dust_tw.tween_property(puff, "scale", Vector3.ONE * 2.1, 0.82)
		dust_tw.tween_property(d_mat, "albedo_color:a", 0.0, 0.88)

	# Auto-cleanup decal after 14s
	var life_tw := root.create_tween()
	life_tw.tween_interval(14.0)
	life_tw.tween_callback(root.queue_free)
	return root

## Realistic Bomber S-02 Gore & Chitin Rupture Explosion:
## 28 physics-bouncing flesh chunks, shattered chitin carapace plates, bone rib splinters,
## dark wet acid/blood splatters on impact, and billowing dark toxic mist! (NO cartoon green balloon!)
static func spawn_realistic_gore_explosion(host: Node3D, world_pos: Vector3, radius: float = 3.0) -> Node3D:
	if host == null or not is_instance_valid(host):
		return null
	var root := Node3D.new()
	root.name = "RealisticGoreExplosion"
	root.top_level = true
	host.add_child(root)
	var floor_y := host.global_position.y
	root.global_position = Vector3(world_pos.x, floor_y, world_pos.z)

	# Wet dark horror materials
	var flesh_mat := StandardMaterial3D.new()
	flesh_mat.albedo_color = Color(0.16, 0.055, 0.052) # Dark torn flesh & organ chunk
	flesh_mat.roughness = 0.18
	flesh_mat.clearcoat_enabled = true
	flesh_mat.clearcoat = 0.7

	var acid_meat_mat := StandardMaterial3D.new()
	acid_meat_mat.albedo_color = Color(0.055, 0.18, 0.042) # Ruptured dark toxic sac tissue
	acid_meat_mat.roughness = 0.14
	acid_meat_mat.emission_enabled = true
	acid_meat_mat.emission = Color(0.08, 0.26, 0.04)
	acid_meat_mat.emission_energy_multiplier = 0.25

	var chitin_mat := StandardMaterial3D.new()
	chitin_mat.albedo_color = Color(0.16, 0.18, 0.14) # Dark broken carapace shell shards
	chitin_mat.roughness = 0.62

	var bone_mat := StandardMaterial3D.new()
	bone_mat.albedo_color = Color(0.46, 0.42, 0.35) # Broken rib bone splinters
	bone_mat.roughness = 0.55

	# 1) 28 Physics-Simulated Flying Flesh, Carapace, Rib Bone, and Acid-Tissue Gibs!
	var sim := BallisticDebrisSim.new()
	sim.floor_y = floor_y
	sim.gravity = -15.5
	sim.lifetime = 9.0
	sim.leave_blood_splat = true
	sim.splat_color = Color(0.024, 0.112, 0.026)
	root.add_child(sim)

	for i in 28:
		var gib := MeshInstance3D.new()
		var kind := i % 4
		var half_h := 0.045
		if kind == 0 or kind == 3:
			# Torn organic flesh / ruptured acid-sac chunk
			var sph := SphereMesh.new()
			var r := randf_range(0.048, 0.115)
			sph.radius = r
			sph.height = r * randf_range(1.4, 2.2)
			sph.radial_segments = 7
			sph.rings = 5
			gib.mesh = sph
			gib.scale = Vector3(randf_range(0.7, 1.3), randf_range(0.55, 1.1), randf_range(0.7, 1.3))
			gib.material_override = flesh_mat if kind == 0 else acid_meat_mat
			half_h = r * 0.55
		elif kind == 1:
			# Fractured angular chitin armor plate
			var bm := BoxMesh.new()
			bm.size = Vector3(randf_range(0.08, 0.19), randf_range(0.022, 0.042), randf_range(0.07, 0.16))
			gib.mesh = bm
			gib.material_override = chitin_mat
			half_h = bm.size.y * 0.5
		else:
			# Broken rib bone splinter
			var cm := CylinderMesh.new()
			cm.top_radius = 0.014
			cm.bottom_radius = 0.022
			cm.height = randf_range(0.14, 0.28)
			cm.radial_segments = 6
			gib.mesh = cm
			gib.material_override = bone_mat
			half_h = 0.022

		sim.add_child(gib)
		var ang := randf() * TAU
		var elev := randf_range(0.15, 0.95)
		gib.global_position = world_pos + Vector3(sin(ang) * 0.18, randf_range(-0.22, 0.25), cos(ang) * 0.18)
		gib.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		var horiz_spd := randf_range(2.2, 6.2)
		sim.items.append({
			"node": gib,
			"vel": Vector3(sin(ang) * horiz_spd, randf_range(2.2, 5.8) * elev + 1.2, cos(ang) * horiz_spd),
			"ang": Vector3(randf_range(-12.0, 12.0), randf_range(-12.0, 12.0), randf_range(-12.0, 12.0)),
			"half_h": half_h,
			"bounce": 0.22 if kind == 0 else 0.34,
			"settled": false,
			"splatted": false,
		})

	# 2) Soft billowing dark toxic vapor mist cloud expanding across blast zone (NO hard sphere bubbles!)
	var mist_tw := root.create_tween()
	mist_tw.set_parallel(true)
	for i in 14:
		var puff := _make_soft_smoke_puff(randf_range(0.75, 1.25), Color(0.08, 0.20, 0.06, 0.56))
		var m_mat := puff.material_override as StandardMaterial3D
		var ang := float(i) * (TAU / 14.0) + randf_range(-0.2, 0.2)
		puff.position = Vector3(sin(ang) * 0.18, 0.72 + randf_range(-0.18, 0.20), cos(ang) * 0.18)
		root.add_child(puff)
		var out_dist := randf_range(radius * 0.42, radius * 0.85)
		var end_p := Vector3(sin(ang) * out_dist, randf_range(0.32, 1.40), cos(ang) * out_dist)
		mist_tw.tween_property(puff, "position", end_p, 0.88).set_ease(Tween.EASE_OUT)
		mist_tw.tween_property(puff, "scale", Vector3.ONE * 2.2, 0.92)
		mist_tw.tween_property(m_mat, "albedo_color:a", 0.0, 0.98)

	# 3) Brief murky green-amber internal rupture flash
	var flash := OmniLight3D.new()
	flash.position = Vector3(0.0, 0.85, 0.0)
	flash.light_color = Color(0.28, 0.55, 0.12)
	flash.light_energy = 3.8
	flash.omni_range = radius * 1.8
	root.add_child(flash)
	mist_tw.tween_property(flash, "light_energy", 0.0, 0.28)

	var life_tw := root.create_tween()
	life_tw.tween_interval(10.0)
	life_tw.tween_callback(root.queue_free)
	return root

static func spawn_armor_sparks(host: Node3D, world_pos: Vector3, normal: Vector3 = Vector3.UP) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx_root := Node3D.new()
	fx_root.name = "ArmorSparksVFX"
	fx_root.top_level = true
	host.add_child(fx_root)
	fx_root.global_position = world_pos

	var base_dir := normal.normalized() if normal.length_squared() > 0.01 else Vector3.UP
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.82, 0.30)

	var tw := fx_root.create_tween()
	tw.set_parallel(true)
	for i in 7:
		var spark := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.016, 0.016, 0.085)
		spark.mesh = bm
		spark.material_override = mat
		fx_root.add_child(spark)
		var rand_dir := (base_dir + Vector3(randf_range(-0.9, 0.9), randf_range(-0.4, 0.9), randf_range(-0.9, 0.9))).normalized()
		var target_p := rand_dir * randf_range(0.28, 0.62)
		spark.look_at_from_position(Vector3.ZERO, rand_dir, Vector3.UP)
		tw.tween_property(spark, "position", target_p, 0.20).set_ease(Tween.EASE_OUT)
		tw.tween_property(spark, "scale", Vector3.ZERO, 0.22)
	tw.chain().tween_callback(fx_root.queue_free)

static func spawn_core_burst(host: Node3D, world_pos: Vector3) -> void:
	if host == null or not is_instance_valid(host):
		return
	var fx_root := Node3D.new()
	fx_root.name = "CoreBurstVFX"
	fx_root.top_level = true
	host.add_child(fx_root)
	fx_root.global_position = world_pos

	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	orb.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.50, 0.12, 0.88)
	orb.material_override = mat
	fx_root.add_child(orb)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.48, 0.10)
	light.light_energy = 4.2
	light.omni_range = 3.2
	fx_root.add_child(light)

	var tw := fx_root.create_tween()
	tw.set_parallel(true)
	tw.tween_property(orb, "scale", Vector3.ONE * 3.0, 0.28).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.32)
	tw.tween_property(light, "light_energy", 0.0, 0.30)
	tw.chain().tween_callback(fx_root.queue_free)

static func spawn_fume_puff(parent: Node3D, local_pos: Vector3, color: Color, rise_height: float = 0.55) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var puff := _make_soft_smoke_puff(0.28, Color(color.r, color.g, color.b, 0.40))
	var mat := puff.material_override as StandardMaterial3D
	puff.position = local_pos
	parent.add_child(puff)

	var tw := puff.create_tween()
	tw.set_parallel(true)
	tw.tween_property(puff, "position", local_pos + Vector3(randf_range(-0.12, 0.12), rise_height, randf_range(-0.12, 0.12)), 0.85)
	tw.tween_property(puff, "scale", Vector3.ONE * 2.1, 0.85)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.85)
	tw.chain().tween_callback(puff.queue_free)
