extends Node3D
class_name AresLabBuilder

## Procedurally builds the Ares Station B3 Hand-Kinematics Test Bay in Slek's retro-PSX style:
## Bright clean white/gray lab panels, ceiling neon strips, Mars orange exterior backdrop,
## stationary VR standing ring, curved ergonomic workbench, and Thai/English station signage.

func _ready() -> void:
	_build_lighting_and_sky()
	_build_room_architecture()
	_build_stationary_pad()
	_build_workbench_and_signage()

func _build_lighting_and_sky() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.58, 0.30, 0.18) # Martian dust orange sky visible outside window
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.76, 0.80, 0.86)
	env.ambient_light_energy = 0.72
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.15

	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var main_light := DirectionalLight3D.new()
	main_light.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	main_light.light_color = Color(0.96, 0.97, 1.0)
	main_light.light_energy = 1.15
	main_light.shadow_enabled = true
	main_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	main_light.directional_shadow_max_distance = 16.0
	add_child(main_light)

	# Warm rim fill light over workbench so finger joints & silhouettes read sharply
	var bench_light := OmniLight3D.new()
	bench_light.position = Vector3(0.0, 2.35, -0.55)
	bench_light.light_color = Color(0.94, 0.96, 1.0)
	bench_light.light_energy = 0.85
	bench_light.omni_range = 6.5
	add_child(bench_light)

	var rear_fill := OmniLight3D.new()
	rear_fill.position = Vector3(0.0, 2.2, 1.6)
	rear_fill.light_color = Color(0.85, 0.92, 1.0)
	rear_fill.light_energy = 0.85
	rear_fill.omni_range = 5.5
	add_child(rear_fill)

func _build_room_architecture() -> void:
	var wall_mat := StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.84, 0.86, 0.89)
	wall_mat.roughness = 0.82

	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.76, 0.79, 0.83)
	floor_mat.roughness = 0.78

	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.22, 0.25, 0.30)
	trim_mat.roughness = 0.65

	var hazard_mat := StandardMaterial3D.new()
	hazard_mat.albedo_color = Color(0.92, 0.44, 0.14)
	hazard_mat.roughness = 0.55

	var neon_mat := StandardMaterial3D.new()
	neon_mat.albedo_color = Color(0.95, 0.99, 1.0)
	neon_mat.emission_enabled = true
	neon_mat.emission = Color(0.88, 0.96, 1.0)
	neon_mat.emission_energy_multiplier = 2.2

	# Floor (solid physics collider so dropped/thrown objects bounce!)
	_add_solid_box(Vector3(0.0, -0.05, -1.2), Vector3(7.2, 0.1, 7.6), floor_mat)
	# Ceiling
	_add_box(Vector3(0.0, 3.25, -1.2), Vector3(7.2, 0.1, 7.6), wall_mat)

	# Back wall (target range backdrop — solid physics)
	_add_solid_box(Vector3(0.0, 1.6, -4.4), Vector3(7.2, 3.3, 0.16), wall_mat)
	# Rear wall behind player (solid physics)
	_add_solid_box(Vector3(0.0, 1.6, 2.5), Vector3(7.2, 3.3, 0.16), wall_mat)
	# Left wall (with Mars observation window cutout frame)
	_add_solid_box(Vector3(-3.55, 0.55, -1.2), Vector3(0.16, 1.1, 7.6), wall_mat)
	_add_box(Vector3(-3.55, 2.75, -1.2), Vector3(0.16, 1.0, 7.6), wall_mat)
	_add_solid_box(Vector3(-3.55, 1.65, -3.5), Vector3(0.16, 1.3, 2.8), wall_mat)
	_add_solid_box(Vector3(-3.55, 1.65, 1.3), Vector3(0.16, 1.3, 2.5), wall_mat)
	# Right wall (solid physics)
	_add_solid_box(Vector3(3.55, 1.6, -1.2), Vector3(0.16, 3.3, 7.6), wall_mat)

	# Wall structural ribs & Martian orange accent stripe (retro PSX lab vibe)
	for z_rib in [-4.0, -2.5, -1.0, 0.5, 2.0]:
		_add_box(Vector3(3.44, 1.6, z_rib), Vector3(0.14, 3.2, 0.16), trim_mat)
	_add_box(Vector3(0.0, 0.18, -4.30), Vector3(7.0, 0.24, 0.05), trim_mat)
	_add_box(Vector3(0.0, 0.34, -4.30), Vector3(7.0, 0.06, 0.06), hazard_mat)

	# Ceiling neon strip lights
	for x_light in [-1.5, 0.0, 1.5]:
		_add_box(Vector3(x_light, 3.16, -1.2), Vector3(0.16, 0.06, 5.2), neon_mat)

	# Floor subtle grid lines for spatial scale reference (especially awesome in Top-Down F3 camera!)
	var grid_mesh := ImmediateMesh.new()
	grid_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	var g_col := Color(0.55, 0.60, 0.68, 0.55)
	for i in range(-6, 7):
		var v := float(i) * 0.5
		grid_mesh.surface_set_color(g_col)
		grid_mesh.surface_add_vertex(Vector3(v, 0.004, -4.2))
		grid_mesh.surface_set_color(g_col)
		grid_mesh.surface_add_vertex(Vector3(v, 0.004, 2.2))
	for j in range(-8, 5):
		var z := float(j) * 0.5
		grid_mesh.surface_set_color(g_col)
		grid_mesh.surface_add_vertex(Vector3(-3.3, 0.004, z))
		grid_mesh.surface_set_color(g_col)
		grid_mesh.surface_add_vertex(Vector3(3.3, 0.004, z))
	grid_mesh.surface_end()
	var grid_inst := MeshInstance3D.new()
	grid_inst.mesh = grid_mesh
	var grid_mat := StandardMaterial3D.new()
	grid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	grid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grid_mat.vertex_color_use_as_albedo = true
	grid_inst.material_override = grid_mat
	add_child(grid_inst)

func _build_stationary_pad() -> void:
	# Stationary VR Standing Zone pad at (0, 0, 0)
	var pad := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.52
	pm.bottom_radius = 0.56
	pm.height = 0.022
	pm.radial_segments = 24
	pad.mesh = pm
	pad.position = Vector3(0.0, 0.011, 0.0)
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.20, 0.24, 0.30)
	pad.material_override = pad_mat
	add_child(pad)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.50
	tm.outer_radius = 0.54
	tm.rings = 28
	tm.ring_segments = 6
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.022, 0.0)
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.16, 0.84, 1.0)
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.16, 0.84, 1.0)
	ring_mat.emission_energy_multiplier = 1.4
	ring.material_override = ring_mat
	add_child(ring)

func _build_workbench_and_signage() -> void:
	var font := load("res://resources/thai_font.tres") as Font

	var desk_mat := StandardMaterial3D.new()
	desk_mat.albedo_color = Color(0.24, 0.28, 0.34)
	desk_mat.roughness = 0.62

	var top_mat := StandardMaterial3D.new()
	top_mat.albedo_color = Color(0.34, 0.38, 0.44)
	top_mat.roughness = 0.52

	# Main front workbench (Center + Left + Right ergonomic U-arc) — SOLID JOLT PHYSICS COLLIDERS!
	_add_solid_box(Vector3(0.0, 0.46, -0.58), Vector3(1.56, 0.92, 0.38), desk_mat)
	_add_solid_box(Vector3(0.0, 0.93, -0.56), Vector3(1.62, 0.04, 0.44), top_mat)

	# Left angled puzzle backing board (holds Push Buttons & Breaker Lever upright!)
	var puzzle_back := _add_solid_box(Vector3(-0.36, 1.18, -0.64), Vector3(0.58, 0.46, 0.05), desk_mat, Vector3(-12.0, 8.0, 0.0))
	puzzle_back.name = "PuzzleBackingBoard"

	# Containment basket hoop on far right for throwable core demo
	var hoop_pole := _add_box(Vector3(1.55, 0.55, -2.0), Vector3(0.08, 1.10, 0.08), desk_mat)
	hoop_pole.name = "ThrowTargetPole"
	var hoop := MeshInstance3D.new()
	var hm := TorusMesh.new()
	hm.inner_radius = 0.24
	hm.outer_radius = 0.28
	hm.rings = 18
	hm.ring_segments = 6
	hoop.mesh = hm
	hoop.position = Vector3(1.55, 1.12, -1.78)
	var h_mat := StandardMaterial3D.new()
	h_mat.albedo_color = Color(0.74, 0.34, 1.0)
	h_mat.emission_enabled = true
	h_mat.emission = Color(0.74, 0.34, 1.0)
	h_mat.emission_energy_multiplier = 1.6
	hoop.material_override = h_mat
	add_child(hoop)

	# Diegetic in-world signage mounted cleanly on dark tabletop plaques (Song & Chung 2025 [5])
	_add_plaque_sign(font, "สถานี A : ปริศนา\nกดปุ่ม • คันโยก • วาล์ว • ฟิวส์", Vector3(-0.42, 0.99, -0.74), Color(0.22, 0.92, 1.0))
	_add_plaque_sign(font, "สถานี B : อาวุธ & รีโหลด\nชักปืน • เล็งยิง • รีโหลดสองมือ", Vector3(0.08, 0.99, -0.74), Color(1.0, 0.64, 0.22))
	_add_plaque_sign(font, "สถานี C : ไอเทม & โยน\nชุดปฐมพยาบาล • ลูกบาศก์", Vector3(0.55, 0.99, -0.74), Color(0.78, 0.50, 1.0))
	_add_sign(font, "ARES STATION B3 — ห้องทดลองรูปแบบการเคลื่อนไหวมือ (SLEK VR PROTOTYPE)", Vector3(0.0, 2.86, -4.28), Color(0.18, 0.24, 0.34), 0.0030)

func _add_plaque_sign(font: Font, text: String, pos: Vector3, color: Color) -> void:
	var plaque := Node3D.new()
	plaque.position = pos
	plaque.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
	add_child(plaque)

	var bg := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.36, 0.095, 0.016)
	bg.mesh = bm
	var bg_mat := StandardMaterial3D.new()
	bg_mat.albedo_color = Color(0.10, 0.13, 0.18)
	bg_mat.roughness = 0.6
	bg.material_override = bg_mat
	plaque.add_child(bg)

	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = text
	lbl.font_size = 24
	lbl.pixel_size = 0.00072
	lbl.position = Vector3(0.0, 0.0, 0.011)
	lbl.modulate = color
	lbl.outline_size = 4
	lbl.outline_modulate = Color(0.02, 0.04, 0.06)
	plaque.add_child(lbl)

func _add_sign(font: Font, text: String, pos: Vector3, color: Color, px_size: float = 0.0014) -> void:
	var lbl := Label3D.new()
	lbl.font = font
	lbl.text = text
	lbl.font_size = 24
	lbl.pixel_size = px_size
	lbl.position = pos
	lbl.modulate = color
	lbl.outline_size = 5
	lbl.outline_modulate = Color(0.05, 0.07, 0.10)
	add_child(lbl)

func _add_box(pos: Vector3, sz: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	m.mesh = bm
	m.position = pos
	m.material_override = mat
	add_child(m)
	return m

func _add_solid_box(pos: Vector3, sz: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1 # WorldStatic
	body.collision_mask = 0
	body.position = pos
	body.rotation_degrees = rot_deg
	var phys_mat := PhysicsMaterial.new()
	phys_mat.friction = 0.72
	phys_mat.bounce = 0.18
	body.physics_material_override = phys_mat
	add_child(body)

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = sz
	col.shape = bs
	body.add_child(col)

	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	m.mesh = bm
	m.material_override = mat
	body.add_child(m)
	return body
