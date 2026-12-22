extends Node3D
class_name DiegeticWatch

## High-Contrast Diegetic Holographic Wristwatch attached to Dr. Ellie's left forearm (Sharples et al. 2025).
## Features an unshaded glare-free OLED face + pop-up camera-facing Holographic Status Card when focused
## (or when pressing [V] in Desktop mode) so HP, Ammo, Weapon, Wave & Kills are razor-sharp from any angle!

var force_focused: bool = false

var _screen_mat: StandardMaterial3D
var _status_label: Label3D
var _detail_label: Label3D
var _hp_bar_mesh: MeshInstance3D
var _hp_bar_mat: StandardMaterial3D
var _glow_ring_mat: StandardMaterial3D

# Pop-up Holographic Projection Card (billboards cleanly toward camera when checking watch!)
var _holo_root: Node3D
var _holo_header_lbl: Label3D
var _holo_hp_lbl: Label3D
var _holo_weapon_lbl: Label3D
var _holo_wave_lbl: Label3D
var _holo_hp_bar: MeshInstance3D
var _holo_hp_bar_mat: StandardMaterial3D
var _holo_blend: float = 0.0

var _is_focused: bool = false
var _hp: int = 100
var _max_hp: int = 100
var _score: int = 0
var _pattern_text: String = "บทฝึกสอน B3"
var _pose_text: String = "พร้อมใช้งาน"
var _ammo_text: String = "12 / 48"
var _stance_text: String = "ยืน"
var _god_mode: bool = false


func _ready() -> void:
	_build_watch_mesh()
	_build_holo_projection()
	refresh_display()


func _build_watch_mesh() -> void:
	var font := load("res://resources/thai_font_3d_msdf.tres") as Font
	if font == null:
		font = load("res://resources/thai_font.tres") as Font

	# Wrist strap band
	var band := MeshInstance3D.new()
	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(0.088, 0.076, 0.058)
	band.mesh = band_mesh
	var band_mat := StandardMaterial3D.new()
	band_mat.albedo_color = Color(0.14, 0.16, 0.20)
	band_mat.roughness = 0.72
	band.material_override = band_mat
	add_child(band)

	# Armored watch housing on dorsal side (+Y)
	var bezel := MeshInstance3D.new()
	var bezel_mesh := BoxMesh.new()
	bezel_mesh.size = Vector3(0.092, 0.016, 0.104)
	bezel.mesh = bezel_mesh
	bezel.position = Vector3(0.0, 0.040, 0.0)
	var bezel_mat := StandardMaterial3D.new()
	bezel_mat.albedo_color = Color(0.20, 0.24, 0.30)
	bezel_mat.metallic = 0.45
	bezel_mat.roughness = 0.42
	bezel.material_override = bezel_mat
	add_child(bezel)

	# Glowing accent rim
	var rim := MeshInstance3D.new()
	var rim_mesh := BoxMesh.new()
	rim_mesh.size = Vector3(0.096, 0.005, 0.108)
	rim.mesh = rim_mesh
	rim.position = Vector3(0.0, 0.047, 0.0)
	_glow_ring_mat = StandardMaterial3D.new()
	_glow_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_ring_mat.albedo_color = Color(0.16, 0.88, 1.0)
	rim.material_override = _glow_ring_mat
	add_child(rim)

	# Glare-free UNSHADED OLED screen face on wrist
	var screen := MeshInstance3D.new()
	var screen_mesh := QuadMesh.new()
	screen_mesh.size = Vector2(0.082, 0.092)
	screen.mesh = screen_mesh
	screen.position = Vector3(0.0, 0.050, 0.0)
	screen.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen_mat = StandardMaterial3D.new()
	_screen_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_screen_mat.albedo_color = Color(0.02, 0.06, 0.10)
	screen.material_override = _screen_mat
	add_child(screen)

	# HP bar on wrist OLED
	_hp_bar_mesh = MeshInstance3D.new()
	var hp_quad := QuadMesh.new()
	hp_quad.size = Vector2(0.070, 0.011)
	_hp_bar_mesh.mesh = hp_quad
	_hp_bar_mesh.position = Vector3(0.0, 0.0512, -0.030)
	_hp_bar_mesh.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_hp_bar_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_hp_bar_mat = StandardMaterial3D.new()
	_hp_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_hp_bar_mat.albedo_color = Color(0.18, 0.98, 0.48)
	_hp_bar_mesh.material_override = _hp_bar_mat
	add_child(_hp_bar_mesh)

	# Wrist OLED primary readout (UNSHADED + auto-fitted strictly inside 0.082m screen!)
	_status_label = Label3D.new()
	_status_label.font = font
	_status_label.shaded = false
	_status_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_status_label.pixel_size = 0.00024
	_status_label.font_size = 44
	_status_label.modulate = Color(0.88, 1.0, 0.94)
	_status_label.outline_size = 8
	_status_label.outline_modulate = Color(0.0, 0.03, 0.05)
	_status_label.position = Vector3(0.0, 0.0518, -0.011)
	_status_label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_status_label)

	# Wrist OLED secondary telemetry
	_detail_label = Label3D.new()
	_detail_label.font = font
	_detail_label.shaded = false
	_detail_label.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_detail_label.pixel_size = 0.00020
	_detail_label.font_size = 38
	_detail_label.modulate = Color(0.76, 0.96, 1.0)
	_detail_label.outline_size = 7
	_detail_label.outline_modulate = Color(0.0, 0.03, 0.05)
	_detail_label.position = Vector3(0.0, 0.0518, 0.020)
	_detail_label.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_detail_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_label.width = 360.0
	add_child(_detail_label)


func _build_holo_projection() -> void:
	var font := load("res://resources/thai_font_3d_msdf.tres") as Font
	if font == null:
		font = load("res://resources/thai_font.tres") as Font

	_holo_root = Node3D.new()
	_holo_root.name = "HoloStatusCard"
	_holo_root.position = Vector3(0.0, 0.115, 0.0)
	_holo_root.scale = Vector3(0.001, 0.001, 0.001)
	_holo_root.visible = false
	add_child(_holo_root)

	# Deep high-contrast OPAQUE unshaded holographic backing card (spacious 0.256 x 0.168m -> ZERO text overflow!)
	var bg := MeshInstance3D.new()
	var bgm := QuadMesh.new()
	bgm.size = Vector2(0.256, 0.168)
	bg.mesh = bgm
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bg_mat := StandardMaterial3D.new()
	bg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bg_mat.albedo_color = Color(0.03, 0.08, 0.14)
	bg_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	bg.material_override = bg_mat
	_holo_root.add_child(bg)

	# Glowing cyan border strips
	var border_mat := StandardMaterial3D.new()
	border_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	border_mat.albedo_color = Color(0.22, 0.90, 1.0)
	for strip_cfg in [
		[Vector3(0.0,  0.084, 0.001), Vector3(0.260, 0.0045, 0.002)],
		[Vector3(0.0, -0.084, 0.001), Vector3(0.260, 0.0045, 0.002)],
		[Vector3(-0.128, 0.0, 0.001), Vector3(0.0045, 0.168, 0.002)],
		[Vector3( 0.128, 0.0, 0.001), Vector3(0.0045, 0.168, 0.002)],
	]:
		var s := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = strip_cfg[1]
		s.mesh = sm
		s.position = strip_cfg[0]
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.material_override = border_mat
		_holo_root.add_child(s)

	# Header
	_holo_header_lbl = _make_holo_label(font, "ARES-B3 BIO-MONITOR (ดร.เอลลี่)", 22, Color(0.45, 0.97, 1.0), Vector3(0.0, 0.062, 0.008))
	_holo_root.add_child(_holo_header_lbl)

	# HP Bar background + dynamic fill bar
	var hp_bg := MeshInstance3D.new()
	var hbgm := QuadMesh.new()
	hbgm.size = Vector2(0.220, 0.016)
	hp_bg.mesh = hbgm
	hp_bg.position = Vector3(0.0, 0.035, 0.004)
	hp_bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var hbg_mat := StandardMaterial3D.new()
	hbg_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hbg_mat.albedo_color = Color(0.10, 0.14, 0.18)
	hp_bg.material_override = hbg_mat
	_holo_root.add_child(hp_bg)

	_holo_hp_bar = MeshInstance3D.new()
	var hfm := QuadMesh.new()
	hfm.size = Vector2(0.214, 0.013)
	_holo_hp_bar.mesh = hfm
	_holo_hp_bar.position = Vector3(0.0, 0.035, 0.006)
	_holo_hp_bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_holo_hp_bar_mat = StandardMaterial3D.new()
	_holo_hp_bar_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_holo_hp_bar_mat.albedo_color = Color(0.18, 0.98, 0.48)
	_holo_hp_bar.material_override = _holo_hp_bar_mat
	_holo_root.add_child(_holo_hp_bar)

	# Big Crisp HP Text
	_holo_hp_lbl = _make_holo_label(font, "พลังชีวิต: 100 / 100", 28, Color(0.45, 1.0, 0.65), Vector3(0.0, 0.004, 0.008))
	_holo_root.add_child(_holo_hp_lbl)

	# Weapon & Ammo Line
	_holo_weapon_lbl = _make_holo_label(font, "ปืน: M9-ARES  |  กระสุน: 12/48", 22, Color(1.0, 0.92, 0.45), Vector3(0.0, -0.027, 0.008))
	_holo_root.add_child(_holo_weapon_lbl)

	# Wave / Kills / Stance Line
	_holo_wave_lbl = _make_holo_label(font, "บทฝึกสอน B3  |  สังหาร: 0  |  ท่า: ยืน", 21, Color(0.95, 0.98, 1.0), Vector3(0.0, -0.058, 0.008))
	_holo_root.add_child(_holo_wave_lbl)


func _make_holo_label(font: Font, txt: String, sz: int, col: Color, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.shaded = false
	l.double_sided = true
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	l.text = txt
	l.font_size = sz * 2
	l.pixel_size = 0.00026
	l.modulate = col
	l.outline_size = 10
	l.outline_modulate = Color(0.0, 0.02, 0.04)
	l.position = pos
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


static func _fit_lbl(lbl: Label3D, max_w: float, max_h: float, base_px: float) -> void:
	if lbl == null:
		return
	lbl.pixel_size = base_px
	if lbl.text.strip_edges().is_empty():
		return
	var sz := Vector2.ZERO
	var f: Font = lbl.font
	if f != null:
		var max_px_w: float = lbl.width if lbl.autowrap_mode != TextServer.AUTOWRAP_OFF else -1.0
		var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_GRAPHEME_BOUND
		var spx := f.get_multiline_string_size(lbl.text, lbl.horizontal_alignment, max_px_w, lbl.font_size, -1, flags)
		sz = Vector2(spx.x * lbl.pixel_size * 1.04, spx.y * lbl.pixel_size * 1.12)
	else:
		var aabb := lbl.get_aabb()
		sz = Vector2(aabb.size.x, aabb.size.y)
	if sz.x <= 0.0001 and sz.y <= 0.0001:
		return
	var sx := (max_w / sz.x) if (sz.x > max_w) else 1.0
	var sy := (max_h / sz.y) if (sz.y > max_h) else 1.0
	var s := minf(sx, sy)
	if s < 0.999:
		lbl.pixel_size *= s


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var screen_normal := global_transform.basis.y.normalized()
	var to_cam := (cam.global_position - global_position).normalized()
	var dist := cam.global_position.distance_to(global_position)
	var alignment := screen_normal.dot(to_cam)
	var focused := force_focused or (alignment > 0.78 and dist < 0.65)
	if focused != _is_focused:
		_is_focused = focused

	_holo_blend = lerpf(_holo_blend, 1.0 if _is_focused else 0.0, minf(1.0, delta * 15.0))
	if _holo_root != null:
		_holo_root.visible = _holo_blend > 0.03
		if _holo_root.visible:
			_holo_root.scale = Vector3.ONE * maxf(0.001, _holo_blend)
			# Float cleanly ABOVE wrist & slightly toward camera so fingers NEVER overlap or clip the readout!
			var anchor := global_position + Vector3(0.0, 0.115, 0.0) + to_cam * 0.045
			_holo_root.global_position = anchor
			var cam_dir := (cam.global_position - anchor)
			if cam_dir.length_squared() > 0.0001:
				_holo_root.look_at(cam.global_position, cam.global_transform.basis.y)
				_holo_root.rotate_object_local(Vector3.UP, PI)

	if _glow_ring_mat != null:
		_glow_ring_mat.albedo_color = Color(0.24, 0.96, 1.0) if _is_focused else Color(0.12, 0.58, 0.72)


func is_focused() -> bool:
	return _is_focused


func set_watch_data(hp: int, score: int, pattern_text: String, pose_text: String) -> void:
	_hp = clampi(hp, 0, _max_hp)
	_score = score
	_pattern_text = pattern_text
	_pose_text = pose_text
	refresh_display()


func set_watch_status(hp: int, max_hp: int, kills: int, wave_text: String, weapon_text: String, ammo_text: String, stance_text: String, god_mode: bool = false) -> void:
	_max_hp = maxi(1, max_hp)
	_hp = clampi(hp, 0, _max_hp)
	_score = kills
	_pattern_text = wave_text
	_pose_text = weapon_text
	_ammo_text = ammo_text
	_stance_text = stance_text
	_god_mode = god_mode
	refresh_display()


func refresh_display() -> void:
	if _status_label == null:
		return
	var ratio := clampf(float(_hp) / float(maxi(1, _max_hp)), 0.04, 1.0)
	var hp_col := Color(1.0, 0.85, 0.25) if _god_mode else (Color(0.22, 0.98, 0.52) if ratio > 0.50 else (Color(1.0, 0.78, 0.16) if ratio > 0.25 else Color(1.0, 0.26, 0.22)))

	_status_label.text = "HP %d | สังหาร %d" % [_hp, _score]
	_fit_lbl(_status_label, 0.072, 0.018, 0.00024)
	_detail_label.text = "%s\n%s" % [_pattern_text, _pose_text]
	_fit_lbl(_detail_label, 0.072, 0.034, 0.00020)
	_hp_bar_mesh.scale.x = ratio
	_hp_bar_mat.albedo_color = hp_col

	if _holo_header_lbl != null:
		_fit_lbl(_holo_header_lbl, 0.232, 0.022, 0.00026)
	if _holo_hp_lbl != null:
		var god_tag := "  [อมตะ]" if _god_mode else ""
		_holo_hp_lbl.text = "พลังชีวิต: %d / %d%s" % [_hp, _max_hp, god_tag]
		_holo_hp_lbl.modulate = hp_col
		_fit_lbl(_holo_hp_lbl, 0.232, 0.025, 0.00026)
		_holo_hp_bar.scale.x = ratio
		_holo_hp_bar.position.x = -0.107 * (1.0 - ratio)
		_holo_hp_bar_mat.albedo_color = hp_col
	if _holo_weapon_lbl != null:
		_holo_weapon_lbl.text = "อาวุธ: %s  |  กระสุน: %s" % [_pose_text, _ammo_text]
		_fit_lbl(_holo_weapon_lbl, 0.232, 0.022, 0.00026)
	if _holo_wave_lbl != null:
		_holo_wave_lbl.text = "%s  |  สังหาร: %d  |  ท่า: %s" % [_pattern_text, _score, _stance_text]
		_fit_lbl(_holo_wave_lbl, 0.232, 0.022, 0.00026)
