extends Node3D
class_name HandTrail3D

## Draws a live world-space 3D ribbon trail for hand & fingertip trajectories,
## plus a dynamic velocity vector arrow so movement patterns are unmistakably visible.

@export var trail_color: Color = Color(0.0, 0.72, 1.0, 0.95)
@export var max_points: int = 115
@export var sample_interval: float = 0.014
@export var min_sample_dist: float = 0.006
@export var ribbon_half_width: float = 0.024
@export var trails_enabled: bool = true

var _points: Array[Vector3] = []
var _tip_points: Array[Vector3] = []
var _accum: float = 0.0

var _ribbon_mesh: ImmediateMesh
var _ribbon_inst: MeshInstance3D
var _tip_mesh: ImmediateMesh
var _tip_inst: MeshInstance3D
var _vel_mesh: ImmediateMesh
var _vel_inst: MeshInstance3D

func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY

	_ribbon_mesh = ImmediateMesh.new()
	_ribbon_inst = MeshInstance3D.new()
	_ribbon_inst.mesh = _ribbon_mesh
	_ribbon_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.no_depth_test = false
	_ribbon_inst.material_override = mat
	add_child(_ribbon_inst)

	_tip_mesh = ImmediateMesh.new()
	_tip_inst = MeshInstance3D.new()
	_tip_inst.mesh = _tip_mesh
	_tip_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tip_mat := StandardMaterial3D.new()
	tip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tip_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tip_mat.vertex_color_use_as_albedo = true
	_tip_inst.material_override = tip_mat
	add_child(_tip_inst)

	_vel_mesh = ImmediateMesh.new()
	_vel_inst = MeshInstance3D.new()
	_vel_inst.mesh = _vel_mesh
	_vel_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var vel_mat := StandardMaterial3D.new()
	vel_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vel_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vel_mat.vertex_color_use_as_albedo = true
	_vel_inst.material_override = vel_mat
	add_child(_vel_inst)

func set_trails_enabled(enabled: bool) -> void:
	trails_enabled = enabled
	_ribbon_inst.visible = enabled
	_tip_inst.visible = enabled
	_vel_inst.visible = enabled
	if not enabled:
		clear_trail()

func clear_trail() -> void:
	_points.clear()
	_tip_points.clear()
	_ribbon_mesh.clear_surfaces()
	_tip_mesh.clear_surfaces()
	_vel_mesh.clear_surfaces()

func push_sample(delta: float, palm_pos: Vector3, tip_pos: Vector3, velocity: Vector3) -> void:
	if not trails_enabled:
		return

	_accum += delta
	if _accum >= sample_interval:
		_accum = 0.0
		if _points.is_empty() or _points.back().distance_to(palm_pos) >= min_sample_dist:
			_points.append(palm_pos)
			_tip_points.append(tip_pos)
			while _points.size() > max_points:
				_points.pop_front()
				_tip_points.pop_front()
		elif _points.size() > 1:
			# Gradually fade oldest point when stationary
			_points.pop_front()
			_tip_points.pop_front()

	_rebuild_ribbon()
	_rebuild_tip_line()
	_rebuild_velocity_arrow(palm_pos, velocity)

func _rebuild_ribbon() -> void:
	_ribbon_mesh.clear_surfaces()
	var n := _points.size()
	if n < 2:
		return

	_ribbon_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var cam := get_viewport().get_camera_3d()
	var cam_pos := cam.global_position if cam != null else Vector3(0, 1.6, 2.0)

	for i in n:
		var t := float(i) / float(n - 1)
		var p := _points[i]
		var tangent: Vector3
		if i == 0:
			tangent = (_points[1] - p)
		elif i == n - 1:
			tangent = (p - _points[n - 2])
		else:
			tangent = (_points[i + 1] - _points[i - 1])
		if tangent.length_squared() < 0.000001:
			tangent = Vector3.FORWARD
		else:
			tangent = tangent.normalized()

		var to_cam := (cam_pos - p).normalized()
		var side := tangent.cross(to_cam)
		if side.length_squared() < 0.0001:
			side = tangent.cross(Vector3.UP)
		if side.length_squared() < 0.0001:
			side = Vector3.RIGHT
		side = side.normalized()

		var half_w := ribbon_half_width * (0.25 + 0.75 * t)
		var col := Color(trail_color.r, trail_color.g, trail_color.b, trail_color.a * pow(t, 1.2) * 0.88)
		_ribbon_mesh.surface_set_color(col)
		_ribbon_mesh.surface_add_vertex(p - side * half_w)
		_ribbon_mesh.surface_set_color(col)
		_ribbon_mesh.surface_add_vertex(p + side * half_w)

	_ribbon_mesh.surface_end()

func _rebuild_tip_line() -> void:
	_tip_mesh.clear_surfaces()
	var n := _tip_points.size()
	if n < 2:
		return
	_tip_mesh.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in n:
		var t := float(i) / float(n - 1)
		var col := Color(
			minf(1.0, trail_color.r + 0.25),
			minf(1.0, trail_color.g + 0.25),
			minf(1.0, trail_color.b + 0.25),
			pow(t, 1.2) * 0.92
		)
		_tip_mesh.surface_set_color(col)
		_tip_mesh.surface_add_vertex(_tip_points[i])
	_tip_mesh.surface_end()

func _rebuild_velocity_arrow(origin: Vector3, velocity: Vector3) -> void:
	_vel_mesh.clear_surfaces()
	var speed := velocity.length()
	if speed < 0.08:
		return

	var dir := velocity / speed
	var length := clampf(speed * 0.22, 0.05, 0.35)
	var tip := origin + dir * length
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	var side := dir.cross(up).normalized()
	var head_base := tip - dir * 0.032

	var arrow_col := Color(1.0, 0.96, 0.35, 0.95)
	_vel_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	_vel_mesh.surface_set_color(arrow_col)
	_vel_mesh.surface_add_vertex(origin)
	_vel_mesh.surface_add_vertex(tip)
	_vel_mesh.surface_add_vertex(tip)
	_vel_mesh.surface_add_vertex(head_base + side * 0.018)
	_vel_mesh.surface_add_vertex(tip)
	_vel_mesh.surface_add_vertex(head_base - side * 0.018)
	_vel_mesh.surface_end()
