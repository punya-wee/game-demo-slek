extends Node3D
class_name MonsterCombatArena

## Playable Combat & AI Test Arena for SLEK Monsters (Godot 4.8).
## Left-click directly on any monster part (Head / Acid Sac / Molten Core / Armor / Body) to shoot!
## Press 1/2/3 to spawn Runner / Bomber / Brute, 4 to spawn Bomber + Runner AoE Combo, R to Heal Player.

const SfxSynthScript := preload("res://scripts/audio/sfx_synth.gd")
const RUNNER_SCENE := preload("res://scenes/entities/runner_s01.tscn")
const BOMBER_SCENE := preload("res://scenes/entities/spitter_s02.tscn")
const BRUTE_SCENE := preload("res://scenes/entities/brute_s03.tscn")

@onready var cam: Camera3D = $PlayerAnchor/Camera3D
@onready var player_anchor: Node3D = $PlayerAnchor
@onready var spawn_root: Node3D = $ActiveMonsters

var sfx: Node
var player_hp: int = 100
var trigger_lock_timer: float = 0.0
var _vignette: ColorRect
var _vignette_alpha: float = 0.0
var _hud_label: Label
var _log_label: Label
var _cam_yaw: float = 0.0
var _cam_pitch: float = -0.06
var _rmb_held: bool = false

func _ready() -> void:
	sfx = SfxSynthScript.new()
	sfx.name = "ArenaSFX"
	add_child(sfx)
	_build_hud()
	_spawn_wave_combo()

func _build_hud() -> void:
	var font := load("res://resources/thai_font.tres") as Font
	var layer := CanvasLayer.new()
	add_child(layer)

	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(0.85, 0.08, 0.06, 0.0)
	layer.add_child(_vignette)

	# Simple center crosshair
	var xhair := ColorRect.new()
	xhair.size = Vector2(6, 6)
	xhair.set_anchors_preset(Control.PRESET_CENTER)
	xhair.position = Vector2(-3, -3)
	xhair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	xhair.color = Color(0.25, 1.0, 0.72, 0.9)
	layer.add_child(xhair)

	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.85)
	sb.border_color = Color(0.25, 0.42, 0.62, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	panel.add_child(vb)

	_hud_label = Label.new()
	if font:
		_hud_label.add_theme_font_override("font", font)
	_hud_label.add_theme_font_size_override("font_size", 15)
	_hud_label.modulate = Color(0.32, 0.95, 1.0)
	vb.add_child(_hud_label)

	var help := Label.new()
	if font:
		help.add_theme_font_override("font", font)
	help.text = "คลิกซ้าย=ยิงตรงจุดที่เมาส์ชี้ (หัว/ถุงเขียว/จุดเรืองแสง/เกราะ) | คลิกขวาค้าง=หันมุมมอง\n[1] Runner  [2] Bomber  [3] Brute Boss  [4] Bomber+Runner AoE  [R] รีเซ็ตเลือด 100"
	help.add_theme_font_size_override("font_size", 12)
	help.modulate = Color(0.84, 0.89, 0.96)
	vb.add_child(help)

	_log_label = Label.new()
	if font:
		_log_label.add_theme_font_override("font", font)
	_log_label.text = "สถานะ: พร้อมทดสอบ AI มอนสเตอร์จริง!"
	_log_label.add_theme_font_size_override("font_size", 13)
	_log_label.modulate = Color(1.0, 0.82, 0.35)
	vb.add_child(_log_label)
	_refresh_hud()

func _refresh_hud() -> void:
	if _hud_label == null:
		return
	var lock_txt := " [ล็อกไก 0.5s!]" if trigger_lock_timer > 0.0 else ""
	_hud_label.text = "SLEK COMBAT ARENA  |  HP ผู้เล่น: %d / 100%s" % [player_hp, lock_txt]

func _clear_monsters() -> void:
	for c in spawn_root.get_children():
		c.queue_free()

func _spawn_monster(scene: PackedScene, pos: Vector3) -> SlekMonsterActor:
	var m := scene.instantiate() as SlekMonsterActor
	m.position = pos
	m.sfx = sfx
	m.ai_active = true
	m.set_target_player(player_anchor)
	m.player_attacked.connect(_on_monster_attacked_player)
	m.state_changed.connect(func(st: String): _log_label.text = "%s → %s" % [m.display_name, st])
	spawn_root.add_child(m)
	return m

func _spawn_wave_combo() -> void:
	_clear_monsters()
	player_hp = 100
	_spawn_monster(BOMBER_SCENE, Vector3(0.0, 0.0, -7.2))
	_spawn_monster(RUNNER_SCENE, Vector3(-1.35, 0.0, -8.0))
	_log_label.text = "สปอว์น Bomber S-02 + Runner S-01 (ลองยิงถุงเขียว Bomber ดู AoE 3.0m!)"
	_refresh_hud()

func _on_monster_attacked_player(damage: float, effect_type: String, duration: float) -> void:
	player_hp = maxi(0, player_hp - int(round(damage)))
	if effect_type == "mild_vr_concussion":
		trigger_lock_timer = maxf(trigger_lock_timer, duration)
		_vignette_alpha = 0.28
		_log_label.text = "โดน Brute ทุบ! -50 HP + Mild VR Concussion 0.5s (ล็อกไกปืนชั่วคราว ไม่สั่นแรง!)"
	elif effect_type == "instant_kill_blast":
		player_hp = 0
		_vignette_alpha = 0.62
		_log_label.text = "โดน Bomber ระเบิดตัวตายทันที! (กด R เพื่อคืนชีพ)"
	else:
		_vignette_alpha = 0.24
		_log_label.text = "โดนโจมตี -%d HP! (เหลือ %d HP)" % [int(round(damage)), player_hp]
	_refresh_hud()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_held = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_fire_mouse_ray(event.position)
	elif event is InputEventMouseMotion and _rmb_held:
		_cam_yaw -= event.relative.x * 0.004
		_cam_pitch = clampf(_cam_pitch - event.relative.y * 0.004, -0.75, 0.65)
		cam.rotation = Vector3(_cam_pitch, _cam_yaw, 0.0)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1:
				_clear_monsters()
				_spawn_monster(RUNNER_SCENE, Vector3(0.0, 0.0, -8.5))
			KEY_2:
				_clear_monsters()
				_spawn_monster(BOMBER_SCENE, Vector3(0.0, 0.0, -5.5))
			KEY_3:
				_clear_monsters()
				_spawn_monster(BRUTE_SCENE, Vector3(0.0, 0.0, -7.8))
			KEY_4:
				_spawn_wave_combo()
			KEY_R:
				player_hp = 100
				trigger_lock_timer = 0.0
				_log_label.text = "รีเซ็ตเลือดผู้เล่นเป็น 100 HP"
				_refresh_hud()

func _fire_mouse_ray(screen_pos: Vector2) -> void:
	if trigger_lock_timer > 0.0 or player_hp <= 0:
		if sfx:
			sfx.play("empty_click", -8.0)
		return
	if sfx:
		sfx.play("gunshot", -7.0, randf_range(0.95, 1.05))
	var origin := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var query := PhysicsRayQueryParameters3D.create(origin, origin + dir * 30.0, 2)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	var res := space.intersect_ray(query)
	if res.is_empty():
		return
	var col = res["collider"]
	var hit_zone := "body"
	var monster: Node = null
	if col is Area3D:
		if col.has_meta("hit_zone"):
			hit_zone = str(col.get_meta("hit_zone"))
		var cur: Node = col
		while cur != null and not cur.has_method("take_hit"):
			cur = cur.get_parent()
		monster = cur
	elif col != null and col.has_method("take_hit"):
		monster = col
	if monster != null and monster.has_method("take_hit"):
		var hit_info: Dictionary = monster.take_hit(24.0, hit_zone, res["position"], res["normal"])
		_log_label.text = "ยิงโดน %s [%s] ดาเมจ %.0f | สถานะ: %s" % [
			(monster as SlekMonsterActor).display_name,
			hit_zone.to_upper(),
			float(hit_info.get("applied", 0.0)),
			(monster as SlekMonsterActor).current_state_name,
		]

func _process(delta: float) -> void:
	if trigger_lock_timer > 0.0:
		trigger_lock_timer = maxf(0.0, trigger_lock_timer - delta)
		if trigger_lock_timer <= 0.0:
			_refresh_hud()
	if _vignette != null:
		_vignette_alpha = maxf(0.0, _vignette_alpha - delta * 0.95)
		_vignette.color.a = _vignette_alpha
