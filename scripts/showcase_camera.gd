extends Node3D

## Interactive Orbit Camera + Live Animation & VFX Preview HUD for SLEK ModelShowcase.
## Lets you focus any character/monster (0-5), orbit with LMB/wheel, change lighting (L),
## and trigger EVERY baked Skeleton3D animation & VFX clip for Runner S-01, Bomber S-02, and Brute S-03!

const SfxSynthScript := preload("res://scripts/audio/sfx_synth.gd")

@export var target: Vector3 = Vector3(0.25, 1.15, 0.0)
@export var distance: float = 5.6
@export var yaw: float = 0.24
@export var pitch: float = -0.16
@export var auto_rotate: bool = false

@onready var cam: Camera3D = $Camera3D
@onready var key_light: DirectionalLight3D = $"../KeyLight"
@onready var rim_light: DirectionalLight3D = $"../RimLight"
@onready var world_env: WorldEnvironment = $"../WorldEnvironment"
@onready var runner: SlekMonsterActor = $"../RunnerS01"
@onready var bomber: SlekMonsterActor = $"../SpitterS02"
@onready var brute: SlekMonsterActor = $"../BruteS03"

var _dragging: bool = false
var _env_index: int = 0
var _env_names: Array[String] = ["studio", "lab", "mars"]
var _sfx: Node
var _status_label: Label
var _selected_monster: String = "runner"
var _btn_box: VBoxContainer

func _ready() -> void:
	_sfx = SfxSynthScript.new()
	_sfx.name = "ShowcaseSFX"
	add_child(_sfx)
	for m in [runner, bomber, brute]:
		if m != null:
			m.sfx = _sfx
			m.ai_active = false
	_build_animation_hud()
	_select_monster_panel("runner")
	_update_camera()

func _build_animation_hud() -> void:
	var font := load("res://resources/thai_font.tres") as Font
	var layer := CanvasLayer.new()
	layer.name = "AnimationPreviewHUD"
	add_child(layer)

	var panel := PanelContainer.new()
	panel.position = Vector2(16, 16)
	panel.custom_minimum_size = Vector2(310, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.12, 0.86)
	sb.border_color = Color(0.22, 0.34, 0.52, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	layer.add_child(panel)

	var root_v := VBoxContainer.new()
	root_v.add_theme_constant_override("separation", 8)
	panel.add_child(root_v)

	var title := Label.new()
	if font:
		title.add_theme_font_override("font", font)
	title.text = "SLEK — ทดสอบแอนิเมชันจริง (Godot 4.8)"
	title.add_theme_font_size_override("font_size", 16)
	title.modulate = Color(0.35, 0.88, 1.0)
	root_v.add_child(title)

	var hint := Label.new()
	if font:
		hint.add_theme_font_override("font", font)
	hint.text = "ลากเมาส์ซ้าย=หมุน | ลูกกลิ้ง=ซูม | L=เปลี่ยนแสง | Space=หมุนอัตโนมัติ"
	hint.add_theme_font_size_override("font_size", 11)
	hint.modulate = Color(0.75, 0.82, 0.92)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	root_v.add_child(hint)

	# Monster Selector Tabs
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	root_v.add_child(tab_row)
	for spec in [
		{"id": "all", "label": "รวมทั้งหมด"},
		{"id": "runner", "label": "1. Runner"},
		{"id": "bomber", "label": "2. Bomber"},
		{"id": "brute", "label": "3. Brute"},
	]:
		var b := Button.new()
		if font:
			b.add_theme_font_override("font", font)
		b.text = spec["label"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var mid: String = spec["id"]
		b.pressed.connect(func(): _select_monster_panel(mid))
		tab_row.add_child(b)

	_status_label = Label.new()
	if font:
		_status_label.add_theme_font_override("font", font)
	_status_label.text = "สถานะ: IDLE"
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.modulate = Color(0.98, 0.82, 0.34)
	root_v.add_child(_status_label)

	_btn_box = VBoxContainer.new()
	_btn_box.add_theme_constant_override("separation", 5)
	root_v.add_child(_btn_box)

	var reset_btn := Button.new()
	if font:
		reset_btn.add_theme_font_override("font", font)
	reset_btn.text = "รีเซ็ตท่าเริ่มต้นทุกตัว (Reset All)"
	reset_btn.pressed.connect(_reset_all_monsters)
	root_v.add_child(reset_btn)

func _select_monster_panel(mid: String) -> void:
	_selected_monster = mid
	for child in _btn_box.get_children():
		child.queue_free()

	var font := load("res://resources/thai_font.tres") as Font
	var actions: Array = []
	match mid:
		"all":
			_focus(Vector3(0.45, 1.15, 0.0), 5.8)
			actions = [
				{"lbl": "เดิน/วิ่งพร้อมกันทุกตัว (Move All)", "fn": _preview_move_all},
				{"lbl": "ท่าโจมตีพร้อมกันทุกตัว (Attack All)", "fn": _preview_attack_all},
				{"lbl": "ท่าตายพร้อมเลือดทุกตัว (Death All)", "fn": _preview_death_all},
			]
		"runner":
			_focus(Vector3(-0.85, 0.55, 0.10), 2.15)
			actions = [
				{"lbl": "Idle — หายใจหมอบรอ", "act": "idle"},
				{"lbl": "Sprint — วิ่งหมอบ 4 ขา (3.5 m/s)", "act": "sprint"},
				{"lbl": "Lunge Telegraph — หมอบขู่ 0.35s", "act": "lunge_telegraph"},
				{"lbl": "Lunge Attack — พุ่งกระโจนฟันกรงเล็บ", "act": "lunge_attack"},
				{"lbl": "Hit Stagger — โดนยิงหยุดส่ายหัว (0.45s)", "act": "hit_stagger"},
				{"lbl": "Death — ฟุบลงพื้น + เลือดเขียวออกปาก", "act": "death"},
			]
		"bomber":
			_focus(Vector3(0.85, 0.92, 0.08), 2.45)
			actions = [
				{"lbl": "Idle — หายใจ + ถุงกรดกระเพื่อม", "act": "idle"},
				{"lbl": "Waddle Walk — เดินอุ้ยอ้ายโยกไหล่ (0.75 m/s)", "act": "waddle_walk"},
				{"lbl": "Grab Detonate — กอด 2.5s พองแสง -> ตายทันที", "act": "grab_detonate"},
				{"lbl": "Headshot Cancel — ยิงหัวหยุดกอด -> ตายปกติ", "act": "headshot_cancel"},
				{"lbl": "Normal Death — เลือดเขียวออกปาก + ถุงแฟ็บแบน", "act": "normal_death"},
				{"lbl": "Sac Explosion — ยิงถุงแตก ระเบิด AoE 3.0m", "act": "sac_explosion"},
			]
		"brute":
			_focus(Vector3(2.85, 1.48, -0.08), 4.05)
			actions = [
				{"lbl": "Idle — ยืนหายใจลากโซ่", "act": "idle"},
				{"lbl": "Heavy Stomp — เดินลากโซ่แกว่ง (0.90 m/s)", "act": "heavy_stomp_walk"},
				{"lbl": "Overhead Slam — ทุบ 50 HP + Mild VR 0.5s", "act": "overhead_slam"},
				{"lbl": "Armor Hit — ยิงเกราะ (สะเก็ดไฟ / ไม่ชะงัก!)", "act": "armor_hit"},
				{"lbl": "Core Hit Roar — ยิงจุดอ่อน คำรามโกรธ (0.7s)", "act": "core_enrage_roar"},
				{"lbl": "Enrage Charge — วิ่งชาร์จดุดัน (1.60 m/s)", "act": "enrage_charge"},
				{"lbl": "5s Knee Stagger — จุดอ่อนแตก 3 จุด คุกเข่า 5 วิ", "act": "knee_stagger"},
				{"lbl": "Timeout 5s — ซ่อมจุดอ่อนงอกเหลือ 1 จุดกลางอก!", "act": "regen_1_core"},
				{"lbl": "Boss Death — โยกเยก 1.2s -> ล้มตึงเลือดไหล", "act": "boss_death"},
			]

	for item in actions:
		var btn := Button.new()
		if font:
			btn.add_theme_font_override("font", font)
		btn.text = item["lbl"]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if item.has("fn"):
			btn.pressed.connect(item["fn"])
		else:
			var act_name: String = item["act"]
			btn.pressed.connect(func(): _trigger_selected(act_name))
		_btn_box.add_child(btn)

func _preview_move_all() -> void:
	if runner: runner.trigger_preview_action("sprint")
	if bomber: bomber.trigger_preview_action("waddle_walk")
	if brute: brute.trigger_preview_action("heavy_stomp_walk")
	_status_label.text = "กำลังเล่น: Runner Sprint + Bomber Waddle + Brute Stomp"

func _preview_attack_all() -> void:
	if runner: runner.trigger_preview_action("lunge_attack")
	if bomber: bomber.trigger_preview_action("grab_detonate")
	if brute: brute.trigger_preview_action("overhead_slam")
	_status_label.text = "กำลังเล่น: Lunge + Grab 2.5s + Overhead Slam 50HP"

func _preview_death_all() -> void:
	if runner: runner.trigger_preview_action("death")
	if bomber: bomber.trigger_preview_action("normal_death")
	if brute: brute.trigger_preview_action("boss_death")
	_status_label.text = "กำลังเล่น: ท่าตาย + เลือดไหลครบทั้ง 3 ตัว"

func _trigger_selected(act_name: String) -> void:
	var target_m: SlekMonsterActor = runner if _selected_monster == "runner" else (bomber if _selected_monster == "bomber" else brute)
	if target_m != null:
		target_m.trigger_preview_action(act_name)
		_status_label.text = "%s → %s" % [target_m.display_name, target_m.current_state_name]

func _reset_all_monsters() -> void:
	for m in [runner, bomber, brute]:
		if m != null:
			m.reset_monster()
	_status_label.text = "รีเซ็ตทุกตัวกลับท่า IDLE เรียบร้อย"

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if _dragging:
				auto_rotate = false
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			distance = maxf(0.55, distance - 0.35)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			distance = minf(12.0, distance + 0.35)
	elif event is InputEventMouseMotion and _dragging:
		yaw -= event.relative.x * 0.008
		pitch = clampf(pitch - event.relative.y * 0.008, -1.2, 0.45)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_SPACE:
				auto_rotate = !auto_rotate
			KEY_0:
				_select_monster_panel("all")
			KEY_1:
				_focus(Vector3(-2.4, 0.92, 0.0), 2.15) # Dr. Ellie
			KEY_2:
				_select_monster_panel("runner")
			KEY_3:
				_select_monster_panel("bomber")
			KEY_4:
				_select_monster_panel("brute")
			KEY_5:
				_focus(Vector3(-2.4, 1.00, 1.15), 0.90) # VR Left Arm HUD
			KEY_L:
				_env_index = (_env_index + 1) % _env_names.size()
				_set_lighting_preset(_env_names[_env_index])

func _focus(new_target: Vector3, new_dist: float) -> void:
	target = new_target
	distance = new_dist
	yaw = 0.28
	pitch = -0.14

func _process(delta: float) -> void:
	if auto_rotate:
		yaw += delta * 0.25
	_update_camera()

func _update_camera() -> void:
	var offset := Vector3(
		sin(yaw) * cos(pitch),
		-sin(pitch),
		cos(yaw) * cos(pitch)
	) * distance
	cam.global_position = target + offset
	cam.look_at(target, Vector3.UP)

func _set_lighting_preset(preset: String) -> void:
	var env := world_env.environment
	match preset:
		"studio":
			env.background_color = Color(0.08, 0.09, 0.11)
			env.ambient_light_color = Color(0.38, 0.44, 0.50)
			key_light.light_color = Color(0.92, 0.96, 1.0)
			key_light.light_energy = 1.65
			rim_light.light_color = Color(0.38, 0.74, 0.88)
		"lab":
			env.background_color = Color(0.86, 0.88, 0.90)
			env.ambient_light_color = Color(0.95, 0.97, 1.0)
			key_light.light_color = Color(0.96, 0.98, 1.0)
			key_light.light_energy = 2.1
			rim_light.light_color = Color(0.75, 0.88, 1.0)
		"mars":
			env.background_color = Color(0.76, 0.41, 0.22)
			env.ambient_light_color = Color(0.85, 0.48, 0.28)
			key_light.light_color = Color(1.0, 0.74, 0.48)
			key_light.light_energy = 2.3
			rim_light.light_color = Color(0.95, 0.48, 0.24)
