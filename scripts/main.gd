extends Node3D
## Greybox hall. The systems live on the player; this only builds the rooms.

const NOTE := "The lights stay on if someone is still walking. You have been walking for a while."

var _player
var _door: StaticBody3D
var _door_base_y := 0.0
var _playing := false
var _paused := false

var _title: CanvasLayer
var _pause: CanvasLayer
var _prompt: Label
var _ammo: Label
var _note: PanelContainer
var _hit: ColorRect
var _stam_fill: ColorRect
var _batt_fill: ColorRect
var _hold_back: ColorRect
var _hold_fill: ColorRect
var _objective: Label
var _note_label: Label
var _hurt: ColorRect
var _vhs_mat: ShaderMaterial
var _banner: Label
var _fear: ColorRect
var _win: CanvasLayer
var _death: CanvasLayer
var _rooms: Node
var _dead := false
var _pause_main: PanelContainer
var _pause_opts: PanelContainer
var _master := 0.85
var _sens := 1.0
var _auto_torch := true
var _invert := false
var _debug := false
var _map: Control
var _font_body: Font
var _font_display: Font
var _theme: Theme
var _objective_glow: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_prepare_ui()
	_build_environment()
	var rooms := Node3D.new()
	rooms.set_script(load("res://scripts/rooms.gd"))
	rooms.name = "Rooms"
	add_child(rooms)
	var spawn: Vector3 = rooms.build()
	_rooms = rooms
	if rooms.has_signal("escaped"):
		rooms.connect("escaped", _on_escaped)
	if rooms.has_signal("jolted"):
		rooms.connect("jolted", _on_jolted)
	if rooms.has_signal("startled"):
		rooms.connect("startled", _on_startled)
	if rooms.has_signal("died"):
		rooms.connect("died", _on_died)
	rooms.process_mode = Node.PROCESS_MODE_PAUSABLE
	_player = _make_player()
	_player.position = spawn
	_player.level = rooms
	add_child(_player)
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	var audio := get_node_or_null("Audio")
	if audio:
		audio.process_mode = Node.PROCESS_MODE_PAUSABLE
	rooms.bind_player(_player)
	var gun: Node3D = _world_pistol()
	var spot: Vector3 = rooms.gun_point
	gun.position = spot
	add_child(gun)
	_player.world_gun = gun
	_player.crate_body = rooms.crate
	_add_interact("gun", "Take the pistol", 0.0, spot.x - 0.55, spot.x + 0.55, spot.y - 0.35, spot.y + 0.45, spot.z - 0.55, spot.z + 0.55)
	_player.prompt_changed.connect(_on_prompt)
	_player.ammo_changed.connect(_on_ammo)
	_player.note_changed.connect(_on_note)
	_player.hit_marked.connect(_on_hit)
	_player.hold_changed.connect(_on_hold)
	_load_cfg()
	_build_hud()
	_build_title()
	_build_pause()
	_build_debug_map()


func _process(delta: float) -> void:
	if _door and _player:
		var target := 2.4 if _player.door_open else 0.0
		_door.position.y = lerpf(_door.position.y, _door_base_y + target, 1.0 - exp(-5.0 * delta))
	if _hit and _hit.modulate.a > 0.0:
		_hit.modulate.a = maxf(_hit.modulate.a - delta * 4.0, 0.0)
	if _hurt and _hurt.modulate.a > 0.0:
		_hurt.modulate.a = maxf(_hurt.modulate.a - delta * 0.65, 0.0)
	if _player and _stam_fill:
		var stamina: float = _player.stamina
		var battery: float = _player.battery
		_stam_fill.offset_right = 28.0 + 240.0 * clampf(stamina / 100.0, 0.0, 1.0)
		_batt_fill.offset_right = 28.0 + 120.0 * clampf(battery / 100.0, 0.0, 1.0)
		_batt_fill.color = Color(0.96, 0.9, 0.68) if _player.light_on else Color(0.42, 0.38, 0.28)
	if _rooms and _objective:
		_objective.text = str(_rooms.objective)
		if _objective_glow:
			_objective_glow.text = _objective.text
	if _banner and _rooms:
		var left: float = _rooms.banner_t
		_banner.visible = left > 0.05 and str(_rooms.banner) != ""
		_banner.text = str(_rooms.banner)
		_banner.modulate.a = clampf(left / 1.2, 0.0, 1.0)
	var near := 0.0
	var rage := 0.0
	var audio := get_node_or_null("Audio")
	if audio:
		near = float(audio.get("_close"))
	if _rooms and not _rooms._dark.is_empty():
		rage = clampf(float(_rooms._kills) / 3.0, 0.0, 1.0)
	if _vhs_mat:
		_vhs_mat.set_shader_parameter("threat", near)
		_vhs_mat.set_shader_parameter("rage", rage)
	if _fear:
		_fear.modulate.a = clampf(near * 0.5 + rage * 0.18, 0.0, 0.62)


func _prepare_ui() -> void:
	var file := load("res://assets/fonts/Outfit.ttf") as Font
	var body := FontVariation.new()
	body.base_font = file
	body.variation_opentype = {"wght": 420}
	body.set_spacing(TextServer.SPACING_GLYPH, 1)
	var display := FontVariation.new()
	display.base_font = file
	display.variation_opentype = {"wght": 520}
	display.set_spacing(TextServer.SPACING_GLYPH, 3)
	_font_body = body
	_font_display = display
	var theme := Theme.new()
	theme.default_font = body
	theme.default_font_size = 16
	var edge := Color(0.03, 0.02, 0.015, 0.55)
	theme.set_color("font_outline_color", "Label", edge)
	theme.set_constant("outline_size", "Label", 1)
	theme.set_color("font_shadow_color", "Label", Color(1.0, 0.8, 0.36, 0.16))
	theme.set_constant("shadow_offset_x", "Label", 0)
	theme.set_constant("shadow_offset_y", "Label", 0)
	theme.set_constant("shadow_outline_size", "Label", 2)
	theme.set_color("font_color", "Button", Color("f3efe6"))
	theme.set_color("font_hover_color", "Button", Color("fff8ea"))
	theme.set_constant("outline_size", "Button", 0)
	theme.set_color("font_color", "CheckBox", Color("e7e2d8"))
	theme.set_color("font_hover_color", "CheckBox", Color("fff8ea"))
	_theme = theme


func _glow(label: Label, fill: Color, _tone: Color, size: int, _spread: int) -> void:
	label.add_theme_font_override("font", _font_display)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	if fill.a < 0.05:
		label.add_theme_color_override("font_color", Color(0, 0, 0, 0))
		label.add_theme_color_override("font_outline_color", Color(1.0, 0.84, 0.42, 0.14))
		label.add_theme_constant_override("outline_size", 2)
		label.add_theme_color_override("font_shadow_color", Color(1.0, 0.78, 0.32, 0.08))
		label.add_theme_constant_override("shadow_outline_size", 5)
		return
	label.add_theme_color_override("font_color", fill)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.02, 0.4))
	label.add_theme_constant_override("outline_size", 1)
	label.add_theme_color_override("font_shadow_color", Color(1.0, 0.8, 0.36, 0.2))
	label.add_theme_constant_override("shadow_outline_size", 3)


func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.04
	env.fog_light_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0, 0, 0)
	env.ambient_light_energy = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	world_env.environment = env
	add_child(world_env)


func _omni(node_name: String, at: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.name = node_name
	light.position = at
	light.light_color = Color("d5e0f0")
	light.light_energy = energy
	light.omni_range = reach
	light.omni_attenuation = 1.6
	light.shadow_enabled = false
	add_child(light)


func _build_shell() -> void:
	var floor_mat := _mat(Color("4a4844"), 0.96, 0.01)
	var ceil_mat := _mat(Color("3a3835"), 0.94, 0.02)
	_visual_box(Vector3(13.4, 0.2, 31.6), Vector3(0, -0.1, -6.9), floor_mat)
	_visual_box(Vector3(13.4, 0.2, 31.6), Vector3(0, 3.16, -6.9), ceil_mat)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var floor_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(14.0, 0.4, 32.0)
	floor_shape.shape = box
	floor_body.add_child(floor_shape)
	floor_body.position = Vector3(0, -0.2, -6.9)
	add_child(floor_body)
	var ceil_body := StaticBody3D.new()
	ceil_body.collision_layer = 1
	var ceil_shape := CollisionShape3D.new()
	var cbox := BoxShape3D.new()
	cbox.size = Vector3(14.0, 0.3, 32.0)
	ceil_shape.shape = cbox
	ceil_body.add_child(ceil_shape)
	ceil_body.position = Vector3(0, 3.2, -6.9)
	add_child(ceil_body)


func _solids() -> Array:
	return [
		_aabb("south", -5.25, 5.25, 8.15, 8.75),
		_aabb("west", -5.1, -4.6, -1.28, 8.4),
		_aabb("east", 4.6, 5.1, -1.28, 8.4),
		_aabb("north_l", -5.25, -0.92, -1.55, -1.0),
		_aabb("north_r", 0.92, 5.25, -1.55, -1.0),
		_aabb("door", -1.14, 1.14, -1.4, -1.08, -0.06, 2.55),
		_aabb("hall_w", -1.85, -1.35, -14.28, -1.22),
		_aabb("hall_e", 1.35, 1.85, -14.28, -1.22),
		_aabb("far_s_l", -6.6, -1.15, -14.6, -14.0),
		_aabb("far_s_r", 1.15, 6.6, -14.6, -14.0),
		_aabb("far_w", -6.5, -6.0, -22.28, -14.22),
		_aabb("far_e", 6.0, 6.5, -22.28, -14.22),
		_aabb("far_n", -6.6, 6.6, -22.55, -21.95),
		_aabb("crate", 1.7, 2.9, 3.1, 4.3, -0.05, 0.86),
	]


func _aabb(id: String, min_x: float, max_x: float, min_z: float, max_z: float, min_y: float = -0.08, max_y: float = 3.14) -> Dictionary:
	return {
		"id": id,
		"min_x": min_x, "max_x": max_x,
		"min_y": min_y, "max_y": max_y,
		"min_z": min_z, "max_z": max_z,
	}


func _solid(box: Dictionary) -> StaticBody3D:
	var size := Vector3(box.max_x - box.min_x, box.max_y - box.min_y, box.max_z - box.min_z)
	var center := Vector3(
		(box.min_x + box.max_x) * 0.5,
		(box.min_y + box.max_y) * 0.5,
		(box.min_z + box.max_z) * 0.5
	)
	var id: String = box.id
	var mat: StandardMaterial3D
	if id == "door":
		mat = _mat(Color("6a5e52"), 0.78, 0.05)
	elif id == "crate":
		mat = _mat(Color("5c4636"), 0.84, 0.04)
	elif id.begins_with("hall") or id.begins_with("far"):
		mat = _mat(Color("62605b"), 0.9, 0.03)
	else:
		mat = _mat(Color("6f6c67"), 0.92, 0.02)
	var body := StaticBody3D.new()
	body.name = id
	body.collision_layer = 1
	body.collision_mask = 1
	var mesh_inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_inst.mesh = mesh
	mesh_inst.material_override = mat
	body.add_child(mesh_inst)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = center
	return body


func _visual_box(size: Vector3, at: Vector3, mat: Material) -> void:
	var mesh_inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_inst.mesh = mesh
	mesh_inst.material_override = mat
	mesh_inst.position = at
	add_child(mesh_inst)


func _note_mesh() -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.02, 0.28, 0.2)
	mesh_inst.mesh = mesh
	mesh_inst.material_override = _mat(Color("d9d3c4"), 0.7, 0.0)
	mesh_inst.position = Vector3(-4.55, 1.4, 2.15)
	return mesh_inst


func _lamp() -> Node3D:
	var root := Node3D.new()
	root.name = "Lamp"
	root.position = Vector3(4.48, 1.22, 1.15)
	var dark := _mat(Color("62605b"), 0.9, 0.03)
	_child_box(root, "Base", Vector3(0.16, 0.08, 0.16), Vector3.ZERO, dark)
	_child_box(root, "Stem", Vector3(0.04, 0.28, 0.04), Vector3(0, 0.16, 0), dark)
	var shade_mat := _mat(Color("c8b48a"), 0.45, 0.15)
	shade_mat.emission_enabled = true
	shade_mat.emission = Color("c9b48a")
	shade_mat.emission_energy_multiplier = 0.15
	_child_box(root, "Shade", Vector3(0.22, 0.12, 0.22), Vector3(0, 0.32, 0), shade_mat)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.position = Vector3(0, 0.4, -0.2)
	light.light_color = Color("e6d2a8")
	light.light_energy = 0.15
	light.omni_range = 8.0
	root.add_child(light)
	return root


func _world_pistol() -> Node3D:
	var gun: Node3D = _player._make_pistol(false)
	gun.name = "WorldPistol"
	return gun


func _add_figure(node_name: String, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.set_script(load("res://scripts/figure.gd"))
	body.name = node_name
	body.position = at
	body.collision_layer = 1
	body.collision_mask = 1
	var limb := _mat(Color("222428"), 0.82, 0.04)
	var torso := _mat(Color("2a2c31"), 0.78, 0.04)
	var skin := _mat(Color("d9d0c2"), 0.52, 0.02)
	var mats: Array[StandardMaterial3D] = []
	_fig_part(body, Vector3(0.16, 0.46, 0.16), Vector3(-0.1, 0.23, 0), limb, mats)
	_fig_part(body, Vector3(0.16, 0.46, 0.16), Vector3(0.1, 0.23, 0), limb, mats)
	_fig_part(body, Vector3(0.4, 0.28, 0.2), Vector3(0, 0.58, 0), torso, mats)
	_fig_part(body, Vector3(0.46, 0.42, 0.22), Vector3(0, 0.92, 0), torso, mats)
	_fig_part(body, Vector3(0.12, 0.46, 0.12), Vector3(-0.3, 1.02, 0), limb, mats)
	_fig_part(body, Vector3(0.12, 0.46, 0.12), Vector3(0.3, 1.02, 0), limb, mats)
	_fig_part(body, Vector3(0.1, 0.08, 0.1), Vector3(0, 1.18, 0), skin, mats)
	_fig_part(body, Vector3(0.22, 0.26, 0.2), Vector3(0, 1.38, 0), skin, mats)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.62, 1.78, 0.42)
	col.shape = shape
	col.position = Vector3(0, 0.89, 0)
	body.add_child(col)
	add_child(body)
	body.mats = mats


func _fig_part(parent: Node3D, size: Vector3, at: Vector3, mat: StandardMaterial3D, mats: Array[StandardMaterial3D]) -> void:
	var own := mat.duplicate() as StandardMaterial3D
	mats.append(own)
	_child_box(parent, "Part", size, at, own)


func _child_box(parent: Node3D, node_name: String, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh_inst.mesh = mesh
	mesh_inst.material_override = mat
	mesh_inst.position = at
	parent.add_child(mesh_inst)
	return mesh_inst


func _add_interact(kind: String, label: String, _pad: float, min_x: float, max_x: float, min_y: float, max_y: float, min_z: float, max_z: float) -> void:
	var area := Area3D.new()
	area.name = "Use_" + kind
	area.collision_layer = 4
	area.collision_mask = 0
	area.monitorable = true
	area.monitoring = false
	area.set_meta("kind", kind)
	area.set_meta("label", label)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(max_x - min_x, max_y - min_y, max_z - min_z)
	col.shape = shape
	area.add_child(col)
	area.position = Vector3((min_x + max_x) * 0.5, (min_y + max_y) * 0.5, (min_z + max_z) * 0.5)
	add_child(area)


func _make_player() -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.set_script(load("res://scripts/player.gd"))
	body.name = "Player"
	body.position = Vector3(0.0, 0.05, 5.2)
	return body


func _mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme
	layer.add_child(root)
	_prompt = Label.new()
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt.offset_top = -92
	_prompt.offset_bottom = -60
	_prompt.offset_left = -220
	_prompt.offset_right = 220
	_prompt.add_theme_font_size_override("font_size", 18)
	_prompt.add_theme_color_override("font_color", Color("e7e2d8"))
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_prompt)
	_hold_back = ColorRect.new()
	_hold_back.color = Color(0.08, 0.07, 0.05, 0.88)
	_hold_back.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hold_back.offset_left = -82
	_hold_back.offset_right = 82
	_hold_back.offset_top = -122
	_hold_back.offset_bottom = -110
	_hold_back.visible = false
	_hold_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hold_back)
	_hold_fill = ColorRect.new()
	_hold_fill.color = Color(0.82, 0.66, 0.32)
	_hold_fill.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hold_fill.offset_left = -80
	_hold_fill.offset_right = -80
	_hold_fill.offset_top = -120
	_hold_fill.offset_bottom = -112
	_hold_fill.visible = false
	_hold_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hold_fill)
	_ammo = Label.new()
	_ammo.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ammo.offset_left = -220
	_ammo.offset_top = -72
	_ammo.offset_right = -28
	_ammo.offset_bottom = -28
	_ammo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_ammo.add_theme_font_size_override("font_size", 22)
	_ammo.add_theme_color_override("font_color", Color("e7e2d8"))
	_ammo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_ammo)
	_crosshair(root)
	_hit = ColorRect.new()
	_hit.color = Color(1, 1, 1, 1)
	_hit.set_anchors_preset(Control.PRESET_CENTER)
	_hit.offset_left = -8
	_hit.offset_top = -1
	_hit.offset_right = 8
	_hit.offset_bottom = 1
	_hit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit.modulate.a = 0.0
	root.add_child(_hit)
	var hit_v := ColorRect.new()
	hit_v.color = Color(1, 1, 1, 1)
	hit_v.set_anchors_preset(Control.PRESET_CENTER)
	hit_v.offset_left = -1
	hit_v.offset_top = -8
	hit_v.offset_right = 1
	hit_v.offset_bottom = 8
	hit_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hit.add_child(hit_v)
	_note = PanelContainer.new()
	_note.set_anchors_preset(Control.PRESET_CENTER)
	_note.offset_left = -280
	_note.offset_top = -140
	_note.offset_right = 280
	_note.offset_bottom = 140
	_note.visible = false
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.04, 0.045, 0.88)
	style.border_color = Color(0.55, 0.5, 0.42, 0.7)
	style.set_border_width_all(1)
	style.set_content_margin_all(18)
	_note.add_theme_stylebox_override("panel", style)
	_note_label = Label.new()
	_note_label.text = "NOTE\n\n" + NOTE + "\n\nE"
	_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note_label.add_theme_color_override("font_color", Color("e7e2d8"))
	_note.add_child(_note_label)
	root.add_child(_note)
	var vhs_layer := CanvasLayer.new()
	vhs_layer.layer = 8
	add_child(vhs_layer)
	var vhs := ColorRect.new()
	vhs.set_anchors_preset(Control.PRESET_FULL_RECT)
	vhs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader_mat := ShaderMaterial.new()
	shader_mat.shader = load("res://shaders/vhs.gdshader")
	vhs.material = shader_mat
	_vhs_mat = shader_mat
	vhs_layer.add_child(vhs)
	_stam_fill = _meter(root, 118.0, "SPRINT", Color(0.86, 0.78, 0.55), 240.0, 16.0, 18)
	_batt_fill = _meter(root, 58.0, "LIGHT", Color(0.42, 0.38, 0.28), 120.0, 6.0, 11)
	_objective = Label.new()
	_objective.text = "Find the keys (0/3)"
	_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_objective.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_objective.offset_left = -380
	_objective.offset_top = 10
	_objective.offset_right = 380
	_objective.offset_bottom = 62
	_objective.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective.clip_contents = false
	_objective_glow = _objective.duplicate() as Label
	_glow(_objective_glow, Color(0, 0, 0, 0), Color(0.95, 0.72, 0.32, 0.55), 20, 16)
	_glow(_objective, Color(0.96, 0.9, 0.74), Color(0.55, 0.32, 0.08, 0.85), 20, 6)
	_hurt = ColorRect.new()
	_hurt.color = Color(0.55, 0.02, 0.02, 1.0)
	_hurt.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt.modulate.a = 0.0
	root.add_child(_hurt)
	_fear = ColorRect.new()
	_fear.color = Color(0.45, 0.02, 0.02, 1.0)
	_fear.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fear.modulate.a = 0.0
	root.add_child(_fear)
	_banner = Label.new()
	_banner.visible = false
	_banner.text = ""
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.offset_left = -400
	_banner.offset_top = 58
	_banner.offset_right = 400
	_banner.offset_bottom = 112
	_banner.clip_contents = false
	_glow(_banner, Color(0.98, 0.72, 0.58), Color(0.55, 0.08, 0.05, 0.7), 18, 10)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_banner)
	root.add_child(_objective_glow)
	root.add_child(_objective)


func _meter(root: Control, from_bottom: float, title: String, color: Color, width: float = 118.0, thick: float = 5.0, font_size: int = 11) -> ColorRect:
	var label := Label.new()
	label.text = title
	label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	label.offset_left = 28
	label.offset_top = -from_bottom - 8 - font_size
	label.offset_right = 28 + width
	label.offset_bottom = -from_bottom
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color(0.78, 0.72, 0.58))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(label)
	var back := ColorRect.new()
	back.color = Color(0.08, 0.07, 0.05, 0.85)
	back.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	back.offset_left = 28
	back.offset_top = -from_bottom
	back.offset_right = 28 + width
	back.offset_bottom = -from_bottom + thick
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(back)
	var fill := ColorRect.new()
	fill.color = color
	fill.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	fill.offset_left = 28
	fill.offset_top = -from_bottom
	fill.offset_right = 28 + width
	fill.offset_bottom = -from_bottom + thick
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fill)
	return fill


func _crosshair(root: Control) -> void:
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_CENTER)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	var dot := ColorRect.new()
	dot.color = Color(0.91, 0.89, 0.84, 0.9)
	dot.offset_left = -1
	dot.offset_top = -1
	dot.offset_right = 1
	dot.offset_bottom = 1
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(dot)
	for arm in [Vector2(0, -10), Vector2(0, 5), Vector2(-10, 0), Vector2(5, 0)]:
		var rect := ColorRect.new()
		rect.color = Color(0.91, 0.89, 0.84, 0.75)
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if arm.x == 0:
			rect.offset_left = -1
			rect.offset_right = 1
			rect.offset_top = arm.y
			rect.offset_bottom = arm.y + 6
		else:
			rect.offset_top = -1
			rect.offset_bottom = 1
			rect.offset_left = arm.x
			rect.offset_right = arm.x + 6
		c.add_child(rect)


func _build_title() -> void:
	_title = CanvasLayer.new()
	_title.layer = 40
	add_child(_title)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	panel.offset_left = 48
	panel.offset_top = -210
	panel.offset_right = 500
	panel.offset_bottom = 250
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.055, 0.9)
	style.border_color = Color(0.45, 0.42, 0.36)
	style.set_border_width_all(1)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = _theme
	_title.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var kicker := Label.new()
	kicker.text = "SYSTEMS"
	kicker.add_theme_color_override("font_color", Color("9a9488"))
	kicker.add_theme_font_size_override("font_size", 12)
	box.add_child(kicker)
	var title := Label.new()
	title.text = "Still Rooms"
	_glow(title, Color("f4efe6"), Color(0.72, 0.52, 0.22, 0.45), 46, 10)
	box.add_child(title)
	var blurb := Label.new()
	blurb.text = "Find three keys. Hold the locks until they turn. Don't let the dark walk."
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.add_theme_color_override("font_color", Color("e7e2d8"))
	box.add_child(blurb)
	var enter := Button.new()
	enter.text = "Enter"
	enter.custom_minimum_size = Vector2(140, 40)
	enter.pressed.connect(_enter)
	box.add_child(enter)
	var quit := Button.new()
	quit.text = "Quit"
	quit.custom_minimum_size = Vector2(140, 36)
	quit.pressed.connect(_quit)
	box.add_child(quit)
	var keys := Label.new()
	keys.text = "WASD   Shift run   F light   RMB aim   Hold E on a lock\nPistol on the desk. Rounds on the furniture. Three keys, three locks, then the green EXIT.\nDropping it makes the next one a little faster, and it starts a little closer."
	keys.add_theme_color_override("font_color", Color("9a9488"))
	keys.add_theme_font_size_override("font_size", 13)
	box.add_child(keys)


func _build_pause() -> void:
	_pause = CanvasLayer.new()
	_pause.layer = 45
	_pause.visible = false
	_pause.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pause.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -180
	panel.offset_top = -180
	panel.offset_right = 180
	panel.offset_bottom = 210
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.055, 0.92)
	style.border_color = Color(0.45, 0.42, 0.36)
	style.set_border_width_all(1)
	style.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = _theme
	_pause.add_child(panel)
	_pause_main = panel
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var label := Label.new()
	label.text = "PAUSED"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glow(label, Color("f4efe6"), Color(0.72, 0.52, 0.22, 0.4), 28, 8)
	box.add_child(label)
	var hint := Label.new()
	hint.text = "Each time you drop it, the next one is a little faster and starts a little closer."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.custom_minimum_size = Vector2(280, 0)
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", Color("9a9488"))
	box.add_child(hint)
	box.add_child(_menu_button("Resume", func() -> void: _set_paused(false)))
	box.add_child(_menu_button("Settings", func() -> void:
		_pause_main.visible = false
		_pause_opts.visible = true
	))
	box.add_child(_menu_button("Restart", _restart))
	box.add_child(_menu_button("Quit", _quit))
	_build_settings(style)


func _enter() -> void:
	_playing = true
	_player.active = true
	_title.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var audio := get_node("Audio")
	audio.add_to_group("audio")
	if audio.has_method("start"):
		audio.start()
	_player._audio = audio


func _set_paused(on: bool) -> void:
	if _dead or not _playing:
		return
	_paused = on
	_pause.visible = on
	_pause_main.visible = true
	if _pause_opts:
		_pause_opts.visible = false
	_player.active = not on
	get_tree().paused = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


func _on_hold(u: float) -> void:
	var show := u > 0.01
	if _hold_back:
		_hold_back.visible = show
	if _hold_fill:
		_hold_fill.visible = show
		_hold_fill.offset_right = -80.0 + 160.0 * clampf(u, 0.0, 1.0)


func _on_prompt(text: String) -> void:
	_prompt.text = text


func _on_ammo(text: String, show: bool) -> void:
	_ammo.text = text
	_ammo.visible = show


func _on_note(open: bool) -> void:
	_note.visible = open
	if open and _note_label and _player:
		_note_label.text = str(_player.reading) + "\n\nE"


func _on_startled() -> void:
	if _hit:
		_hit.modulate.a = 0.85


func _on_jolted() -> void:
	if _hurt:
		_hurt.modulate.a = 0.78
	if _player:
		_player.stamina = maxf(float(_player.stamina) - 28.0, 0.0)
		_player.stamina_lock = true


func _on_escaped() -> void:
	_playing = false
	_paused = false
	if _pause:
		_pause.visible = false
	if _player:
		_player.active = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _win == null:
		_build_win()
	_win.visible = true
	get_tree().paused = true


func _build_win() -> void:
	_win = CanvasLayer.new()
	_win.layer = 50
	_win.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_win)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_win.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -260
	panel.offset_top = -150
	panel.offset_right = 260
	panel.offset_bottom = 150
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.045, 0.94)
	style.border_color = Color(0.45, 0.7, 0.42)
	style.set_border_width_all(1)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = _theme
	_win.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "You got out"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glow(title, Color(0.82, 0.96, 0.78), Color(0.2, 0.45, 0.18, 0.45), 34, 8)
	box.add_child(title)
	var line := Label.new()
	line.text = "The last lock turned. The rooms keep their lights. You do not have to."
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override("font_color", Color("e7e2d8"))
	box.add_child(line)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	row.add_child(_menu_button("Restart", _restart))
	row.add_child(_menu_button("Quit", _quit))


func _on_hit() -> void:
	_hit.modulate.a = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug"):
		_toggle_debug()
		get_viewport().set_input_as_handled()
		return
	if _playing and not _dead and event.is_action_pressed("pause"):
		_set_paused(not _paused)
		get_viewport().set_input_as_handled()


func _toggle_debug() -> void:
	if not _playing or _dead:
		return
	_debug = not _debug
	if _map:
		_map.visible = _debug
	if _debug and _player:
		_player.keys = 3
		_player.has_key = true
		if _rooms and _rooms.has_method("note_keys"):
			_rooms.note_keys(3)


func _build_debug_map() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 30
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(root)
	var map := DebugMap.new()
	map.rooms_node = _rooms
	map.mark_font = _font_body
	map.visible = false
	map.process_mode = Node.PROCESS_MODE_ALWAYS
	map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	map.offset_left = -248
	map.offset_top = 12
	map.offset_right = -12
	map.offset_bottom = 248
	root.add_child(map)
	_map = map


func _on_died() -> void:
	if _dead:
		return
	_dead = true
	_playing = false
	_paused = false
	if _pause:
		_pause.visible = false
	var who: Node = null
	if _rooms:
		who = _rooms.get("_entity")
	if _player and who and is_instance_valid(who) and _player.has_method("begin_scare"):
		_player.begin_scare(who)
	elif _player:
		_player.active = false
	var audio := get_node_or_null("Audio")
	if audio and audio.has_method("scream"):
		audio.call("scream")
	await get_tree().create_timer(1.35).timeout
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_death()
	get_tree().paused = true


func _build_death() -> void:
	if _death:
		_death.visible = true
		return
	_death = CanvasLayer.new()
	_death.layer = 55
	_death.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_death)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_death.add_child(dim)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -240
	panel.offset_top = -120
	panel.offset_right = 240
	panel.offset_bottom = 120
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.03, 0.03, 0.94)
	style.border_color = Color(0.7, 0.28, 0.24)
	style.set_border_width_all(1)
	style.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = _theme
	_death.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "It got you"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glow(title, Color(1.0, 0.72, 0.64), Color(0.45, 0.08, 0.06, 0.55), 34, 8)
	box.add_child(title)
	var line := Label.new()
	line.text = "The lights come back. You can too."
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override("font_color", Color("e7e2d8"))
	box.add_child(line)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	row.add_child(_menu_button("Restart", _restart))
	row.add_child(_menu_button("Quit", _quit))


func _build_settings(style: StyleBoxFlat) -> void:
	var panel := PanelContainer.new()
	panel.visible = false
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -180
	panel.offset_top = -190
	panel.offset_right = 180
	panel.offset_bottom = 190
	panel.add_theme_stylebox_override("panel", style)
	panel.theme = _theme
	_pause.add_child(panel)
	_pause_opts = panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var title := Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_glow(title, Color("f4efe6"), Color(0.72, 0.52, 0.22, 0.35), 26, 7)
	box.add_child(title)
	box.add_child(_slider_row("Volume", _master, func(v: float) -> void:
		_master = v
		_apply_cfg()
		_save_cfg()
	))
	box.add_child(_slider_row("Look sensitivity", (_sens - 0.45) / 1.55, func(v: float) -> void:
		_sens = lerpf(0.45, 2.0, v)
		_apply_cfg()
		_save_cfg()
	))
	var torch := CheckBox.new()
	torch.text = "Torch on when the lights die"
	torch.button_pressed = _auto_torch
	torch.toggled.connect(func(on: bool) -> void:
		_auto_torch = on
		_apply_cfg()
		_save_cfg()
	)
	box.add_child(torch)
	var invert := CheckBox.new()
	invert.text = "Invert look"
	invert.button_pressed = _invert
	invert.toggled.connect(func(on: bool) -> void:
		_invert = on
		_apply_cfg()
		_save_cfg()
	)
	box.add_child(invert)
	box.add_child(_menu_button("Back", func() -> void:
		_pause_opts.visible = false
		_pause_main.visible = true
	))


func _slider_row(caption: String, value: float, cb: Callable) -> VBoxContainer:
	var row := VBoxContainer.new()
	var label := Label.new()
	label.text = caption
	label.add_theme_color_override("font_color", Color("c8c2b6"))
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.01
	slider.value = clampf(value, 0.0, 1.0)
	slider.custom_minimum_size = Vector2(240, 18)
	slider.value_changed.connect(cb)
	row.add_child(slider)
	return row


func _load_cfg() -> void:
	var cfg := ConfigFile.new()
	if cfg.load("user://still_rooms.cfg") == OK:
		_master = float(cfg.get_value("opt", "master", _master))
		_sens = float(cfg.get_value("opt", "sens", _sens))
		_auto_torch = cfg.get_value("opt", "torch", _auto_torch) == true
		_invert = cfg.get_value("opt", "invert", _invert) == true
	_apply_cfg()


func _save_cfg() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("opt", "master", _master)
	cfg.set_value("opt", "sens", _sens)
	cfg.set_value("opt", "torch", _auto_torch)
	cfg.set_value("opt", "invert", _invert)
	cfg.save("user://still_rooms.cfg")


func _apply_cfg() -> void:
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_volume_db(bus, linear_to_db(clampf(_master, 0.001, 1.0)))
	if _player:
		_player.look_scale = _sens
		_player.invert_look = _invert
	if _rooms:
		_rooms.auto_torch = _auto_torch


func _menu_button(text: String, cb: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(140, 36)
	button.pressed.connect(cb)
	return button


class DebugMap extends Control:
	var rooms_node: Node
	var mark_font: Font

	func _process(_delta: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.72))
		if rooms_node == null or not rooms_node.has_method("debug_layout"):
			return
		var layout: Dictionary = rooms_node.call("debug_layout")
		var rooms: Array = layout.get("rooms", [])
		var min_x: float = layout.get("min_x", 0.0)
		var max_x: float = layout.get("max_x", 1.0)
		var min_z: float = layout.get("min_z", 0.0)
		var max_z: float = layout.get("max_z", 1.0)
		var span_x := maxf(max_x - min_x, 1.0)
		var span_z := maxf(max_z - min_z, 1.0)
		var pad := 10.0
		var scale := minf((size.x - pad * 2.0) / span_x, (size.y - pad * 2.0) / span_z)
		var font := mark_font if mark_font != null else ThemeDB.fallback_font
		draw_string(font, Vector2(8, 18), "DEBUG  /", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.9, 0.85, 0.6))
		for room in rooms:
			var x := pad + (float(room.min_x) - min_x) * scale
			var y := pad + 16.0 + (float(room.min_z) - min_z) * scale
			var w := maxf((float(room.max_x) - float(room.min_x)) * scale, 2.0)
			var h := maxf((float(room.max_z) - float(room.min_z)) * scale, 2.0)
			var exit_room: bool = room.get("exit", false) == true
			draw_rect(Rect2(x, y, w, h), Color(0.25, 0.72, 0.32) if exit_room else Color(0.42, 0.4, 0.34))
			if exit_room:
				draw_string(font, Vector2(x + 2, y + 14), "EXIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.05, 0.12, 0.05))
		var who: Vector3 = layout.get("player", Vector3.ZERO)
		var px := pad + (who.x - min_x) * scale
		var py := pad + 16.0 + (who.z - min_z) * scale
		draw_circle(Vector2(px, py), 4.0, Color(0.95, 0.95, 0.9))



func _restart() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().reload_current_scene()


func _quit() -> void:
	get_tree().quit()
