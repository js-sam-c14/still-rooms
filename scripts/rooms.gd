extends Node3D
## A small run of yellow rooms. Lights fail. Something walks out of the dark.

const S := 9.0
const DOOR_W := 1.75
const THICK := 0.24

var crate: StaticBody3D
var _rng := RandomNumberGenerator.new()
var _cells: Dictionary = {}
var _rooms: Dictionary = {}
var _player: Node3D
var _wall_mat: ShaderMaterial
var _floor_mat: ShaderMaterial
var _ceil_mat: ShaderMaterial
var _dark: Array = []
var _entity: Node = null
var _blackout_in := 16.0
var _dark_left := 0.0
var _flicker_in := 5.0
var _flicker_room: Vector2i = Vector2i(9999, 9999)
var _flicker_left := 0.0


func build() -> Vector3:
	_rng.randomize()
	_wall_mat = _shader_mat("res://shaders/wallpaper.gdshader")
	_floor_mat = _shader_mat("res://shaders/carpet.gdshader")
	_ceil_mat = _shader_mat("res://shaders/ceiling.gdshader")
	_carve(12)
	for key in _cells.keys():
		_build_room(key)
	crate = _prop_crate(Vector3(S * 0.5 + 1.6, 0.38, S * 0.5 - 1.5))
	return Vector3(S * 0.5, 0.05, S * 0.5 + 1.2)


func bind_player(who: Node3D) -> void:
	_player = who


func on_caught() -> void:
	_end_dark(true)
	_blackout_in = 20.0


func entity_killed() -> void:
	_entity = null
	_end_dark(true)
	_blackout_in = 12.0


func _process(delta: float) -> void:
	if _player == null or not _player.active:
		return
	_tick_flicker(delta)
	if _dark.is_empty():
		_blackout_in -= delta
		if _blackout_in <= 0.0:
			_begin_dark()
		return
	_dark_left -= delta
	var gone := _entity == null or not is_instance_valid(_entity)
	if _dark_left <= 0.0 or gone:
		_end_dark(true)
		_blackout_in = _rng.randf_range(14.0, 22.0)


func _carve(count: int) -> void:
	var here := Vector2i.ZERO
	_cells[here] = true
	var guard := 0
	while _cells.size() < count and guard < 80:
		guard += 1
		var step: Vector2i = [_east(), _west(), _north(), _south()][_rng.randi() % 4]
		var next: Vector2i = here + step
		if absi(next.x) > 3 or absi(next.y) > 3:
			continue
		_cells[next] = true
		here = next


func _build_room(cell: Vector2i) -> void:
	var origin := Vector3(cell.x * S, 0.0, cell.y * S)
	var tint := _wall_mat.duplicate() as ShaderMaterial
	tint.set_shader_parameter("shift", _rng.randf_range(-0.05, 0.05))
	_slab(origin + Vector3(S * 0.5, -0.08, S * 0.5), Vector3(S - 0.06, 0.16, S - 0.06), _floor_mat, false)
	_collider(origin + Vector3(S * 0.5, -0.22, S * 0.5), Vector3(S + 0.5, 0.4, S + 0.5))
	_slab(origin + Vector3(S * 0.5, 3.22, S * 0.5), Vector3(S - 0.06, 0.16, S - 0.06), _ceil_mat, false)
	_collider(origin + Vector3(S * 0.5, 3.46, S * 0.5), Vector3(S + 0.4, 0.3, S + 0.4))
	_edge(cell, Vector2i(1, 0), origin.x + S, origin.z, origin.z + S, true, tint)
	_edge(cell, Vector2i(0, 1), origin.z + S, origin.x, origin.x + S, false, tint)
	if not _cells.has(cell + Vector2i(-1, 0)):
		_edge(cell, Vector2i(-1, 0), origin.x, origin.z, origin.z + S, true, tint)
	if not _cells.has(cell + Vector2i(0, -1)):
		_edge(cell, Vector2i(0, -1), origin.z, origin.x, origin.x + S, false, tint)
	if _rng.randf() < 0.45:
		var stain := _mat(Color(0.28, 0.21, 0.1), 1.0, 0.0)
		_slab(origin + Vector3(_rng.randf_range(2.0, 7.0), 0.012, _rng.randf_range(2.0, 7.0)), Vector3(1.4, 0.02, 1.1), stain, false)
	var lights: Array = []
	lights.append(_fixture(origin + Vector3(S * 0.5 - 1.7, 2.78, S * 0.5)))
	lights.append(_fixture(origin + Vector3(S * 0.5 + 1.7, 2.78, S * 0.5)))
	_rooms[cell] = {"lights": lights, "on": true}


func _edge(cell: Vector2i, dir: Vector2i, along: float, a: float, b: float, vertical: bool, mat: Material) -> void:
	var open := _cells.has(cell + dir)
	var mid := (a + b) * 0.5
	if not open:
		_span(vertical, along, a, b, -0.05, 3.2, mat)
		return
	var gap0 := mid - DOOR_W * 0.5
	var gap1 := mid + DOOR_W * 0.5
	_span(vertical, along, a, gap0, -0.05, 3.2, mat)
	_span(vertical, along, gap1, b, -0.05, 3.2, mat)
	_span(vertical, along, gap0, gap1, 2.35, 3.2, mat)


func _span(vertical: bool, along: float, a: float, b: float, y0: float, y1: float, mat: Material) -> void:
	if b - a < 0.15 or y1 - y0 < 0.08:
		return
	var center := Vector3(along, (y0 + y1) * 0.5, (a + b) * 0.5)
	var size := Vector3(THICK, y1 - y0, b - a)
	if not vertical:
		center = Vector3((a + b) * 0.5, (y0 + y1) * 0.5, along)
		size = Vector3(b - a, y1 - y0, THICK)
	_slab(center, size, mat, true)


func _fixture(at: Vector3) -> Dictionary:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.93, 0.82)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.96, 0.82)
	mat.emission_energy_multiplier = 1.15
	mat.roughness = 0.35
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.28, 0.05, 1.5)
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = at
	add_child(mesh_inst)
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, -0.18, 0)
	light.light_color = Color(1.0, 0.95, 0.82)
	light.light_energy = 1.7
	light.omni_range = 8.5
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	add_child(light)
	return {"mesh": mat, "light": light}


func _set_room(cell: Vector2i, on: bool) -> void:
	if not _rooms.has(cell):
		return
	var room: Dictionary = _rooms[cell]
	room.on = on
	for entry in room.lights:
		var mat: StandardMaterial3D = entry.mesh
		var light: OmniLight3D = entry.light
		mat.emission_energy_multiplier = 1.15 if on else 0.0
		light.light_energy = 1.7 if on else 0.0


func _begin_dark() -> void:
	var here := _cell_at(_player.global_position)
	if not _rooms.has(here):
		here = Vector2i.ZERO
	_dark = [here]
	var far := here
	var far_d := -1.0
	for dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var n: Vector2i = here + dir
		if not _rooms.has(n):
			continue
		_dark.append(n)
		var d := _center(n).distance_to(_player.global_position)
		if d > far_d:
			far = n
			far_d = d
	for cell in _dark:
		_set_room(cell, false)
	_dark_left = _rng.randf_range(8.0, 13.0)
	_spawn_eyes(_center(far))
	var audio := get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("cut"):
		audio.call("cut")


func _spawn_eyes(at: Vector3) -> void:
	if _entity and is_instance_valid(_entity):
		_entity.queue_free()
	var pos := at
	pos.y = 0.02
	if _player and pos.distance_to(_player.global_position) < 3.2:
		pos.x += 3.4
	var body := CharacterBody3D.new()
	body.set_script(load("res://scripts/entity.gd"))
	add_child(body)
	body.global_position = pos
	body.setup(_player, self)
	_entity = body


func _end_dark(restore: bool) -> void:
	if restore:
		for cell in _dark:
			_set_room(cell, true)
	_dark.clear()
	if _entity and is_instance_valid(_entity):
		_entity.queue_free()
	_entity = null


func _tick_flicker(delta: float) -> void:
	if _flicker_left > 0.0:
		_flicker_left -= delta
		if _flicker_left <= 0.0 and _rooms.has(_flicker_room):
			var room: Dictionary = _rooms[_flicker_room]
			if not _dark.has(_flicker_room):
				_set_room(_flicker_room, true)
		return
	_flicker_in -= delta
	if _flicker_in > 0.0 or _rooms.is_empty():
		return
	var keys: Array = _rooms.keys()
	var pick: Vector2i = keys[_rng.randi() % keys.size()]
	if _dark.has(pick):
		_flicker_in = 1.5
		return
	_set_room(pick, false)
	_flicker_room = pick
	_flicker_left = _rng.randf_range(0.05, 0.16)
	_flicker_in = _rng.randf_range(3.5, 8.0)


func _cell_at(pos: Vector3) -> Vector2i:
	return Vector2i(int(floor(pos.x / S)), int(floor(pos.z / S)))


func _center(cell: Vector2i) -> Vector3:
	return Vector3(cell.x * S + S * 0.5, 0.0, cell.y * S + S * 0.5)


func _collider(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = center
	add_child(body)


func _prop_crate(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var mat := _mat(Color(0.45, 0.32, 0.16), 0.8, 0.04)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.05, 0.78, 0.85)
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = mesh.size
	col.shape = shape
	body.add_child(col)
	body.position = at
	add_child(body)
	return body


func _slab(center: Vector3, size: Vector3, mat: Material, solid: bool) -> void:
	if solid:
		var body := StaticBody3D.new()
		body.collision_layer = 1
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mi.mesh = mesh
		mi.material_override = mat
		body.add_child(mi)
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		body.position = center
		add_child(body)
	else:
		var deco := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		deco.mesh = mesh
		deco.material_override = mat
		deco.position = center
		add_child(deco)


func _shader_mat(path: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load(path)
	return mat


func _mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat


func _east() -> Vector2i:
	return Vector2i(1, 0)


func _west() -> Vector2i:
	return Vector2i(-1, 0)


func _north() -> Vector2i:
	return Vector2i(0, -1)


func _south() -> Vector2i:
	return Vector2i(0, 1)
