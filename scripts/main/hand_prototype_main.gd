extends Node3D
class_name HandPrototypeMain

const SfxSynthScript := preload("res://scripts/audio/sfx_synth.gd")
const AresLabScript := preload("res://scripts/env/ares_lab_builder.gd")
const XRPlayerRigScript := preload("res://scripts/xr/xr_player_rig.gd")
const PushButtonScript := preload("res://scripts/interactables/push_button.gd")
const PullLeverScript := preload("res://scripts/interactables/pull_lever.gd")
const RotaryValveScript := preload("res://scripts/interactables/rotary_valve.gd")
const EnergyFuseScript := preload("res://scripts/interactables/fuse_socket.gd")
const SlekPistolScript := preload("res://scripts/interactables/slek_pistol.gd")
const AmmoMagScript := preload("res://scripts/interactables/ammo_mag.gd")
const MedkitItemScript := preload("res://scripts/interactables/medkit_and_core.gd")
const PhysicsBlockScript := preload("res://scripts/interactables/physics_block.gd")
const TargetRangeScript := preload("res://scripts/interactables/target_range.gd")
const ChoreographerScript := preload("res://scripts/demo/movement_choreographer.gd")
const PrototypeHUDScript := preload("res://scripts/ui/prototype_hud.gd")

## Main scene controller for the Slek VR Hand Movement & Interaction Prototype.
## Assembles Ares Station B3 Lab, Stationary XR Player Rig, all Slek interactive stations,
## 8-pattern Movement Choreographer, 4 Inspection Cameras (F1-F4), and Thai/English Telemetry HUD.

var sfx: Node
var lab: Node3D
var player_rig: Node3D
var choreographer: Node3D
var hud: CanvasLayer

var buttons: Array = []
var lever: Node3D
var valve: Node3D
var fuse: Node3D
var pistol: Node3D
var spare_mag: Node3D
var medkit: Node3D
var throw_core: Node3D
var physics_blocks: Array = []
var target_range: Node3D

# 4 Inspection Cameras: 0=F1 Quest 3 POV, 1=F2 Side Profile, 2=F3 Top-Down Iso, 3=F4 Hand Close-Up
var _inspect_cameras: Array[Camera3D] = []
var _active_cam_index: int = 0
var _closeup_cam: Camera3D
var _trails_enabled: bool = true
var _physics_enabled: bool = true
var _time_scale_val: float = 1.0

func _ready() -> void:
	sfx = SfxSynthScript.new()
	sfx.name = "SfxSynth"
	add_child(sfx)

	lab = AresLabScript.new()
	lab.name = "AresLab"
	add_child(lab)

	player_rig = XRPlayerRigScript.new()
	player_rig.name = "XRPlayerRig"
	player_rig.sfx = sfx
	add_child(player_rig)

	_build_interactive_stations()
	_build_inspection_cameras()
	_build_choreographer_and_hud()

	# Start directly in Mode 0 (Live Meta Quest 3 POV + 6-DOF Jolt Physics Hands!)
	choreographer.start_pattern(0)
	_select_camera(0)

	# Support automated visual audit capture via CLI flag `-- --verify-shots <dir>` or temp trigger file
	var args := OS.get_cmdline_user_args()
	var idx := args.find("--verify-shots")
	if idx >= 0 and idx + 1 < args.size():
		_run_automated_screenshot_audit(args[idx + 1])
	elif FileAccess.file_exists("res://.audit_shots_trigger"):
		var trigger_dir := FileAccess.get_file_as_string("res://.audit_shots_trigger").strip_edges()
		if not trigger_dir.is_empty():
			_run_automated_screenshot_audit(trigger_dir)

func _build_interactive_stations() -> void:
	var stations_root := Node3D.new()
	stations_root.name = "InteractiveStations"
	add_child(stations_root)

	# --- ZONE A: Puzzle & Fine-Motor Station (Front-Left) ---
	var btn_colors := [Color(0.18, 0.88, 0.52), Color(0.20, 0.78, 1.0), Color(1.0, 0.64, 0.16)]
	for i in 3:
		var btn := PushButtonScript.new()
		btn.name = "PushButton_%d" % (i + 1)
		btn.button_id = i + 1
		btn.button_color = btn_colors[i]
		btn.button_label_text = str(i + 1)
		btn.sfx = sfx
		btn.position = Vector3(-0.56 + float(i) * 0.105, 1.24, -0.60)
		btn.rotation_degrees = Vector3(-12.0, 8.0, 0.0)
		stations_root.add_child(btn)
		btn.register_hands(player_rig.left_hand, player_rig.right_hand)
		buttons.append(btn)

	lever = PullLeverScript.new()
	lever.name = "BreakerLever"
	lever.sfx = sfx
	lever.position = Vector3(-0.18, 1.22, -0.61)
	lever.rotation_degrees = Vector3(-10.0, 6.0, 0.0)
	stations_root.add_child(lever)

	valve = RotaryValveScript.new()
	valve.name = "RotaryValve"
	valve.sfx = sfx
	valve.position = Vector3(-0.56, 0.955, -0.46)
	stations_root.add_child(valve)

	fuse = EnergyFuseScript.new()
	fuse.name = "EnergyFuse"
	fuse.sfx = sfx
	stations_root.add_child(fuse)
	fuse.setup_home_and_socket(
		Transform3D(Basis.IDENTITY, Vector3(-0.35, 1.02, -0.46)),
		Vector3(-0.18, 0.96, -0.46)
	)

	# --- ZONE B: Weapon, Two-Handed Reload & Target Range (Front-Center) ---
	target_range = TargetRangeScript.new()
	target_range.name = "MarsTargetRange"
	target_range.sfx = sfx
	target_range.position = Vector3(0.0, 0.0, -3.5)
	stations_root.add_child(target_range)

	pistol = SlekPistolScript.new()
	pistol.name = "SlekPistol"
	pistol.sfx = sfx
	pistol.holster_node = player_rig.right_holster
	pistol.target_range = target_range
	stations_root.add_child(pistol)
	pistol.set_home_transform(Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(-18.0), 0.0)), Vector3(0.14, 1.02, -0.50)))

	spare_mag = AmmoMagScript.new()
	spare_mag.name = "SpareMagazine"
	spare_mag.pistol_ref = pistol
	stations_root.add_child(spare_mag)
	spare_mag.set_home_transform(Transform3D(Basis.IDENTITY, Vector3(-0.02, 1.005, -0.48)))

	# --- ZONE C: Medkit & Jolt Physics Stacking/Throwing Playground (Front-Right) ---
	medkit = MedkitItemScript.new()
	medkit.name = "SlekMedkit"
	medkit.is_medkit = true
	medkit.sfx = sfx
	medkit.player_rig = player_rig
	stations_root.add_child(medkit)
	medkit.set_home_transform(Transform3D(Basis.IDENTITY, Vector3(0.36, 0.995, -0.49)))

	throw_core = MedkitItemScript.new()
	throw_core.name = "EnergyCore"
	throw_core.is_medkit = false
	throw_core.sfx = sfx
	throw_core.player_rig = player_rig
	stations_root.add_child(throw_core)
	throw_core.set_home_transform(Transform3D(Basis.IDENTITY, Vector3(0.56, 1.005, -0.42)))

	# Interactive Physics Block Stack (different masses to feel collision & weight!)
	var block_specs := [
		{"name": "HeavyAlloyBlock", "pos": Vector3(0.67, 0.998, -0.54), "sz": Vector3(0.088, 0.088, 0.088), "col": Color(0.88, 0.42, 0.16), "mass": 1.80, "lbl": "1.8 kg"},
		{"name": "MediumLabBlock", "pos": Vector3(0.57, 0.998, -0.54), "sz": Vector3(0.088, 0.088, 0.088), "col": Color(0.20, 0.82, 0.96), "mass": 0.55, "lbl": "0.55 kg"},
		{"name": "LightTopBlock", "pos": Vector3(0.62, 1.088, -0.54), "sz": Vector3(0.080, 0.080, 0.080), "col": Color(0.28, 0.94, 0.52), "mass": 0.25, "lbl": "0.25 kg"},
	]
	for spec in block_specs:
		var blk := PhysicsBlockScript.new()
		blk.name = spec["name"]
		blk.display_name_th = "บล็อกฟิสิกส์ (%s)" % spec["lbl"]
		blk.block_size = spec["sz"]
		blk.block_color = spec["col"]
		blk.block_mass = spec["mass"]
		blk.label_text = spec["lbl"]
		stations_root.add_child(blk)
		blk.set_home_transform(Transform3D(Basis.IDENTITY, spec["pos"]))
		physics_blocks.append(blk)

func _build_inspection_cameras() -> void:
	# 0: First-Person VR Camera (from XRPlayerRig)
	_inspect_cameras.append(player_rig.xr_camera)

	# 1: Side-Profile Inspection Camera (sees arm reach, arcs, holster draw, torso!)
	var side_cam := Camera3D.new()
	side_cam.name = "SideProfileCamera"
	side_cam.fov = 52.0
	side_cam.cull_mask = 3 # Layers 1 + 2 (shows Dr. Ellie torso silhouette too!)
	add_child(side_cam)
	side_cam.look_at_from_position(Vector3(1.58, 1.38, -0.22), Vector3(-0.08, 1.18, -0.42), Vector3.UP)
	_inspect_cameras.append(side_cam)

	# 2: Top-Down Isometric Spatial Footprint Camera (shows full 3D trails & workbench arc!)
	var top_cam := Camera3D.new()
	top_cam.name = "TopDownIsoCamera"
	top_cam.fov = 54.0
	top_cam.cull_mask = 3
	add_child(top_cam)
	top_cam.look_at_from_position(Vector3(0.45, 2.55, 0.42), Vector3(-0.08, 1.05, -0.50), Vector3.UP)
	_inspect_cameras.append(top_cam)

	# 3: Dynamic Close-Up Hand & Finger Articulation Camera
	_closeup_cam = Camera3D.new()
	_closeup_cam.name = "CloseUpHandCamera"
	_closeup_cam.fov = 44.0
	_closeup_cam.cull_mask = 3
	add_child(_closeup_cam)
	_closeup_cam.look_at_from_position(Vector3(0.0, 1.48, 0.14), Vector3(0.0, 1.34, -0.38), Vector3.UP)
	_inspect_cameras.append(_closeup_cam)

func _build_choreographer_and_hud() -> void:
	choreographer = ChoreographerScript.new()
	choreographer.name = "MovementChoreographer"
	choreographer.player_rig = player_rig
	choreographer.buttons = buttons
	choreographer.lever = lever
	choreographer.valve = valve
	choreographer.fuse = fuse
	choreographer.pistol = pistol
	choreographer.spare_mag = spare_mag
	choreographer.target_range = target_range
	add_child(choreographer)

	hud = PrototypeHUDScript.new()
	hud.name = "PrototypeHUD"
	hud.player_rig = player_rig
	hud.choreographer = choreographer
	add_child(hud)

	# Wire signals cleanly
	choreographer.pattern_changed.connect(func(pid: int, title_th: String, desc_th: String, usage_th: String):
		hud.update_active_pattern(pid, title_th, desc_th, usage_th, choreographer.tour_all_active)
	)
	hud.pattern_selected.connect(func(pid: int): choreographer.start_pattern(pid))
	hud.tour_all_requested.connect(func(): choreographer.start_tour_all())
	hud.camera_selected.connect(func(idx: int): _select_camera(idx))
	hud.speed_selected.connect(func(spd: float): _set_sim_speed(spd))
	hud.trails_toggled.connect(func(en: bool): _set_trails(en))
	hud.physics_toggled.connect(func(en: bool): _set_physics_hands(en))
	hud.reset_requested.connect(func(): _reset_all())
	hud.hand_mode_cycle_requested.connect(func(): player_rig.cycle_hand_mode())
	hud.manual_pose_requested.connect(func(pose: int): player_rig.set_manual_pose_test(pose))
	player_rig.active_hand_mode_changed.connect(func(mode_name: String): hud.update_hand_mode(mode_name))

func _select_camera(idx: int) -> void:
	if player_rig.is_openxr_active:
		return
	_active_cam_index = clampi(idx, 0, _inspect_cameras.size() - 1)
	for i in _inspect_cameras.size():
		_inspect_cameras[i].current = (i == _active_cam_index)
	hud.update_active_camera(_active_cam_index)

func _set_sim_speed(spd: float) -> void:
	_time_scale_val = spd
	Engine.time_scale = spd
	hud.update_active_speed(spd)

func _set_trails(enabled: bool) -> void:
	_trails_enabled = enabled
	player_rig.left_hand.trail.set_trails_enabled(enabled)
	player_rig.right_hand.trail.set_trails_enabled(enabled)
	hud.update_trails_button(enabled)

func _set_physics_hands(enabled: bool) -> void:
	_physics_enabled = enabled
	player_rig.set_physics_hands_enabled(enabled)
	hud.update_physics_button(enabled)

func _reset_all() -> void:
	_set_sim_speed(1.0)
	player_rig.rotation = Vector3.ZERO
	player_rig.reset_hands_neutral()
	for b in buttons:
		b.reset_state()
	lever.reset_state()
	valve.reset_state()
	fuse.reset_state()
	pistol.reset_state()
	spare_mag.reset_state()
	medkit.reset_state()
	throw_core.reset_state()
	for blk in physics_blocks:
		blk.reset_state()
	target_range.reset_state()
	player_rig.left_hand.trail.clear_trail()
	player_rig.right_hand.trail.clear_trail()
	if choreographer.active_pattern_id != 0:
		choreographer.start_pattern(choreographer.active_pattern_id, choreographer.tour_all_active)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var kc := (event as InputEventKey).keycode
		match kc:
			KEY_0, KEY_ESCAPE:
				choreographer.start_pattern(0)
			KEY_1: choreographer.start_pattern(1)
			KEY_2: choreographer.start_pattern(2)
			KEY_3: choreographer.start_pattern(3)
			KEY_4: choreographer.start_pattern(4)
			KEY_5: choreographer.start_pattern(5)
			KEY_6: choreographer.start_pattern(6)
			KEY_7: choreographer.start_pattern(7)
			KEY_8: choreographer.start_pattern(8)
			KEY_F1: _select_camera(0)
			KEY_F2: _select_camera(1)
			KEY_F3: _select_camera(2)
			KEY_F4: _select_camera(3)
			KEY_T: _set_trails(not _trails_enabled)
			KEY_P: _set_physics_hands(not _physics_enabled)
			KEY_H: hud.toggle_hud_visibility()
			KEY_BRACKETLEFT:
				_set_sim_speed(0.25 if _time_scale_val <= 0.5 else 0.5)
			KEY_BRACKETRIGHT:
				_set_sim_speed(1.0 if _time_scale_val >= 0.5 else 0.5)

func _process(delta: float) -> void:
	# Update Diegetic Left Wristwatch readout continuously
	if player_rig != null and player_rig.left_hand != null and player_rig.left_hand.diegetic_watch != null:
		player_rig.left_hand.diegetic_watch.set_watch_data(
			player_rig.player_hp,
			target_range.total_hits if target_range != null else 0,
			choreographer.get_current_pattern_short(),
			player_rig.right_hand.get_pose_name_th().split(" ")[0]
		)

	# Keep Close-Up Hand Camera (F4) smoothly tracking the primary moving hand!
	if _active_cam_index == 3 and _closeup_cam != null and player_rig != null:
		var focus_pos: Vector3
		var pid: int = choreographer.active_pattern_id
		if pid == 1 or pid == 8:
			focus_pos = (player_rig.left_hand.palm_anchor.global_position + player_rig.right_hand.palm_anchor.global_position) * 0.5
		elif pid in [4, 5, 6]:
			focus_pos = player_rig.left_hand.palm_anchor.global_position
		else:
			focus_pos = player_rig.right_hand.palm_anchor.global_position

		# Front-quarter macro angle so all 5 articulating fingers & palm are clearly visible!
		var desired_cam := focus_pos + Vector3(0.24, 0.14, -0.40)
		_closeup_cam.global_position = _closeup_cam.global_position.lerp(desired_cam, minf(1.0, delta * 10.0))
		_closeup_cam.look_at(focus_pos, Vector3.UP)

func _run_automated_screenshot_audit(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	# 1. Verify zero hand/arm jitter at rest + Live Meta Quest 3 POV + Real Jolt Physics Hand sweeping!
	choreographer.start_pattern(0)
	_select_camera(0)
	await get_tree().create_timer(0.55).timeout
	print("[JITTER_CHECK] Idle RightHand lin_vel=", player_rig.right_hand.physics_body.linear_velocity.length(), " ang_vel=", player_rig.right_hand.physics_body.angular_velocity.length())
	print("[JITTER_CHECK] Idle LeftHand  lin_vel=", player_rig.left_hand.physics_body.linear_velocity.length(), " ang_vel=", player_rig.left_hand.physics_body.angular_velocity.length())
	# Sweep Right Physics Hand target straight through the Zone C block pyramid!
	player_rig._right_target_pos = Vector3(0.45, 1.03, -0.54)
	await get_tree().create_timer(0.35).timeout
	player_rig._right_target_pos = Vector3(0.74, 1.03, -0.54)
	await get_tree().create_timer(0.28).timeout
	await RenderingServer.frame_post_draw
	var img1 := get_viewport().get_texture().get_image()
	img1.save_png(out_dir.path_join("phys_01_quest3_pov_hand_push.png"))
	print("[AUDIT_SHOT] Saved physics push POV! Block moved dist = ", physics_blocks[2].global_position.distance_to(physics_blocks[2]._home_transform.origin))

	# 2. Side-Profile view showing tumbling blocks + full physics hand collision
	_select_camera(1)
	await get_tree().create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	var img2 := get_viewport().get_texture().get_image()
	img2.save_png(out_dir.path_join("phys_02_side_profile_collision.png"))

	# 3. Reset & verify desktop collision against solid tabletop (ghost indicator test)
	_reset_all()
	_select_camera(0)
	player_rig._right_target_pos = Vector3(0.18, 0.80, -0.52) # Try pushing hand BELOW solid tabletop (y=0.95)
	await get_tree().create_timer(0.55).timeout
	await RenderingServer.frame_post_draw
	var img3 := get_viewport().get_texture().get_image()
	img3.save_png(out_dir.path_join("phys_03_tabletop_stop_ghost.png"))
	print("[AUDIT_SHOT] Tabletop collision test: hand physics_y = ", player_rig.right_hand.physics_body.global_position.y, " | separation = ", player_rig.right_hand.physics_separation_m)

	print("[AUDIT_DONE] Physics & Quest 3 POV verification complete!")
	get_tree().quit(0)
