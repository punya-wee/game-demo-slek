extends Node3D
class_name MarsTargetRange

## 3 Live 3D Mars Bio-Horror Shooting Targets using Slek's actual .glb monster prefabs:
## Runner S-01, Spitter S-02 (glowing acid sac), and Brute S-03 (3 molten weak-point cores).

signal target_hit(target_name: String, total_hits: int)

const RUNNER_SCENE := preload("res://scenes/entities/runner_s01.tscn")
const SPITTER_SCENE := preload("res://scenes/entities/spitter_s02.tscn")
const BRUTE_SCENE := preload("res://scenes/entities/brute_s03.tscn")

var sfx: Node
var total_hits: int = 0

var _targets: Array[Dictionary] = []
var _score_label: Label3D

func _ready() -> void:
	_build_range()

func _build_range() -> void:
	var font := load("res://resources/thai_font.tres") as Font

	# Scoreboard header above monster shooting bay
	var board := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.40, 0.34, 0.06)
	board.mesh = bm
	board.position = Vector3(0.0, 2.55, 0.0)
	var board_mat := StandardMaterial3D.new()
	board_mat.albedo_color = Color(0.10, 0.13, 0.18)
	board.material_override = board_mat
	add_child(board)

	_score_label = Label3D.new()
	_score_label.font = font
	_score_label.text = "สนามทดสอบการเล็งยิง (TARGET RANGE)  |  ยิงโดน: 0"
	_score_label.font_size = 34
	_score_label.pixel_size = 0.0022
	_score_label.position = Vector3(0.0, 2.55, 0.04)
	_score_label.modulate = Color(0.25, 0.95, 1.0)
	_score_label.outline_size = 5
	add_child(_score_label)

	var specs := [
		{
			"name": "ตัววิ่ง Runner S-01",
			"scene": RUNNER_SCENE,
			"x": -1.25,
			"scale": 0.92,
			"aim_y": 0.58,
			"radius": 0.44,
			"label_y": 1.18,
		},
		{
			"name": "ตัวระเบิด Bomber S-02",
			"scene": SPITTER_SCENE,
			"x": 0.0,
			"scale": 0.85,
			"aim_y": 0.82,
			"radius": 0.46,
			"label_y": 1.62,
		},
		{
			"name": "ตัวยักษ์ Brute S-03",
			"scene": BRUTE_SCENE,
			"x": 1.32,
			"scale": 0.68,
			"aim_y": 1.12,
			"radius": 0.58,
			"label_y": 2.12,
		},
	]

	for s in specs:
		var pivot := Node3D.new()
		pivot.position = Vector3(s["x"], 0.0, 0.0)
		add_child(pivot)

		# Sleek dark pedestal base ring
		var pad := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.46
		pm.bottom_radius = 0.52
		pm.height = 0.06
		pad.mesh = pm
		pad.position = Vector3(s["x"], 0.03, 0.0)
		var pad_mat := StandardMaterial3D.new()
		pad_mat.albedo_color = Color(0.14, 0.17, 0.22)
		pad_mat.roughness = 0.72
		pad.material_override = pad_mat
		add_child(pad)

		# Instantiate actual 3D Monster Prefab
		var monster: Node3D = (s["scene"] as PackedScene).instantiate()
		monster.position = Vector3(0.0, 0.06, 0.0)
		monster.scale = Vector3.ONE * float(s["scale"])
		if monster is SlekMonsterActor:
			(monster as SlekMonsterActor).sfx = sfx
			(monster as SlekMonsterActor).ai_active = false
		pivot.add_child(monster)

		# Invisible aim anchor centered on monster weak-point / torso
		var aim_anchor := Node3D.new()
		aim_anchor.position = Vector3(0.0, float(s["aim_y"]), 0.12)
		pivot.add_child(aim_anchor)

		var lbl := Label3D.new()
		lbl.font = font
		lbl.text = s["name"]
		lbl.font_size = 28
		lbl.pixel_size = 0.0020
		lbl.position = Vector3(0.0, float(s["label_y"]), 0.05)
		lbl.modulate = Color(0.95, 0.96, 1.0)
		lbl.outline_size = 5
		pivot.add_child(lbl)

		# Physical hit detector so throwing physics blocks at monsters also hits them!
		var hit_area := Area3D.new()
		hit_area.collision_layer = 0
		hit_area.collision_mask = 8 # PhysicsProps
		var hcs := CollisionShape3D.new()
		var hss := SphereShape3D.new()
		hss.radius = float(s["radius"])
		hcs.shape = hss
		hcs.position = aim_anchor.position
		hit_area.add_child(hcs)
		var target_index := _targets.size()
		hit_area.body_entered.connect(func(_body: Node3D):
			if not _targets[target_index]["knocked"]:
				_trigger_hit(target_index)
		)
		pivot.add_child(hit_area)

		_targets.append({
			"name": s["name"],
			"pivot": pivot,
			"plate": aim_anchor,
			"monster": monster,
			"radius": float(s["radius"]),
			"knocked": false,
			"timer": 0.0,
		})

func get_target_world_position(index: int) -> Vector3:
	if index < 0 or index >= _targets.size():
		return global_position + Vector3(0.0, 1.05, 0.0)
	return (_targets[index]["plate"] as Node3D).global_position

func check_shot_ray(origin: Vector3, dir: Vector3, max_dist: float) -> Vector3:
	var best_t := max_dist
	var hit_idx := -1
	var hit_pt := Vector3.INF

	for i in _targets.size():
		var t_dict: Dictionary = _targets[i]
		if t_dict["knocked"]:
			continue
		var center: Vector3 = (t_dict["plate"] as Node3D).global_position
		var radius: float = t_dict["radius"]
		var to_c := center - origin
		var proj := to_c.dot(dir)
		if proj < 0.0 or proj > best_t:
			continue
		var closest := origin + dir * proj
		if closest.distance_to(center) <= radius:
			best_t = proj
			hit_idx = i
			hit_pt = closest

	if hit_idx >= 0:
		_trigger_hit(hit_idx)
	return hit_pt

func _trigger_hit(idx: int) -> void:
	var t_dict: Dictionary = _targets[idx]
	t_dict["knocked"] = true
	t_dict["timer"] = 2.2
	total_hits += 1
	_score_label.text = "สนามทดสอบการเล็งยิง (TARGET RANGE)  |  ยิงโดน: %d" % total_hits
	var monster = t_dict["monster"]
	if monster != null and monster.has_method("trigger_preview_action"):
		if idx == 0:
			monster.trigger_preview_action("death")
		elif idx == 1:
			monster.trigger_preview_action("sac_explosion")
		else:
			monster.trigger_preview_action("boss_death")
	elif monster != null and monster.has_method("take_damage"):
		monster.take_damage(999.0, true)
	if sfx != null:
		sfx.play("target_hit", -6.0, 0.95 + float(idx) * 0.12)
	target_hit.emit(t_dict["name"], total_hits)

func _process(delta: float) -> void:
	for t_dict in _targets:
		if t_dict["knocked"]:
			t_dict["timer"] -= delta
			if t_dict["timer"] <= 0.0:
				t_dict["knocked"] = false
				var monster = t_dict["monster"]
				if monster != null and monster.has_method("reset_monster"):
					monster.reset_monster()

func reset_state() -> void:
	total_hits = 0
	_score_label.text = "สนามทดสอบการเล็งยิง (TARGET RANGE)  |  ยิงโดน: 0"
	for t_dict in _targets:
		t_dict["knocked"] = false
		t_dict["timer"] = 0.0
		(t_dict["pivot"] as Node3D).rotation_degrees = Vector3.ZERO
		var monster = t_dict["monster"]
		if monster != null and monster.has_method("reset_monster"):
			monster.reset_monster()
