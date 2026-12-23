extends Node3D
## Halls, rooms, and one locked way out. Lights fail. Eyes use the dark.

const DOOR_W := 1.7
const THICK := 0.22

signal escaped
signal jolted

var crate: StaticBody3D
var gun_point := Vector3.ZERO
var objective := "Find the brass key"
var won := false

var _rng := RandomNumberGenerator.new()
var _rects: Array[Dictionary] = []
var _doors: Array[Dictionary] = []
var _player = null
var _wall_mat: ShaderMaterial
var _floor_mat: ShaderMaterial
var _ceil_mat: ShaderMaterial
var _dark: Array[int] = []
var _entity: Node = null
var _blackout_in := 18.0
var _dark_left := 0.0
var _flicker_in := 4.5
var _flicker_room := -1
var _flicker_left := 0.0
var _exit_door: StaticBody3D
var _exit_base_y := 0.0
var _exit_open := false
var _exit_i := 0
var _exit_plan: Dictionary = {}
var _exit_area: Area3D
var _key_room := 1


func build() -> Vector3:
	_rng.randomize()
	_wall_mat = _shader_mat("res://shaders/wallpaper.gdshader")
	_floor_mat = _shader_mat("res://shaders/carpet.gdshader")
	_ceil_mat = _shader_mat("res://shaders/ceiling.gdshader")
	_rects.append({
		"min_x": 0.0, "max_x": 8.2, "min_z": 0.0, "max_z": 8.2,
		"kind": "start", "links": [],
	})
	var guard := 0
	while _rects.size() < 16 and guard < 140:
		guard += 1
		_try_place()
	_choose_exit()
	for i in _rects.size():
		_build_piece(i)
	_finish_exit()
	_place_key()
	_dress()
	var start := _center(0)
	crate = _prop_crate(start + Vector3(1.5, 0.38, -1.3))
	gun_point = crate.position + Vector3(0.0, 0.52, 0.0)
	return start + Vector3(-0.6, 0.05, 0.4)


func bind_player(who: Node3D) -> void:
	_player = who


func took_key() -> void:
	objective = "Take the key to the green EXIT"
	if _exit_area:
		_exit_area.set_meta("label", "Open the exit")


func open_exit() -> void:
	if _exit_open or won:
		return
	_exit_open = true
	if _exit_door:
		_exit_door.collision_layer = 0
	objective = "You got out"
	won = true
	_end_dark(true)
	_power(true)
	escaped.emit()


func on_caught() -> void:
	if won:
		return
	objective = "It found you. Hold the light on its face."
	jolted.emit()
	var audio := get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("sting"):
		audio.call("sting")
	_end_dark(true)
	_blackout_in = 16.0


func entity_killed() -> void:
	_entity = null
	_end_dark(true)
	_blackout_in = 11.0


func _process(delta: float) -> void:
	if _exit_door and _exit_open:
		_exit_door.position.y = lerpf(_exit_door.position.y, _exit_base_y + 2.5, 1.0 - exp(-4.0 * delta))
	if _player == null or not bool(_player.get("active")) or won:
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
		_blackout_in = _rng.randf_range(13.0, 20.0)


func _try_place() -> void:
	var parent_i := _rng.randi() % _rects.size()
	var parent: Dictionary = _rects[parent_i]
	var kind := "room"
	var w := _rng.randf_range(7.2, 10.0)
	var d := _rng.randf_range(7.2, 10.0)
	var roll := _rng.randf()
	if roll < 0.46:
		kind = "hall"
		if _rng.randf() < 0.5:
			w = _rng.randf_range(11.0, 16.5)
			d = 3.2
		else:
			w = 3.2
			d = _rng.randf_range(11.0, 16.5)
	elif roll < 0.7:
		kind = "wide"
		w = _rng.randf_range(11.5, 14.5)
		d = _rng.randf_range(8.5, 11.5)
	elif roll < 0.84:
		kind = "nook"
		w = _rng.randf_range(4.8, 6.2)
		d = _rng.randf_range(4.8, 6.2)
	var sides: Array[int] = [0, 1, 2, 3]
	sides.shuffle()
	for side in sides:
		var child := _rect_against(parent, w, d, side)
		var blocked := false
		for other in _rects:
			if _overlap(child, other):
				blocked = true
				break
		if blocked:
			continue
		var door := _shared_door(parent, child, side)
		if door.is_empty():
			continue
		child["kind"] = kind
		child["links"] = [parent_i]
		parent["links"].append(_rects.size())
		_rects.append(child)
		_doors.append(door)
		return


func _rect_against(parent: Dictionary, w: float, d: float, side: int) -> Dictionary:
	var pw: float = parent.max_x - parent.min_x
	var pd: float = parent.max_z - parent.min_z
	var r := {"min_x": 0.0, "max_x": 0.0, "min_z": 0.0, "max_z": 0.0}
	if side == 0:
		var z0: float = parent.min_z if d >= pd else _rng.randf_range(parent.min_z, parent.max_z - d)
		if d >= pd:
			z0 = parent.min_z + (pd - d) * 0.5
		r.min_x = parent.max_x
		r.max_x = parent.max_x + w
		r.min_z = z0
		r.max_z = z0 + d
	elif side == 1:
		var z0: float = parent.min_z
		if d >= pd:
			z0 = parent.min_z + (pd - d) * 0.5
		else:
			z0 = _rng.randf_range(parent.min_z, parent.max_z - d)
		r.max_x = parent.min_x
		r.min_x = parent.min_x - w
		r.min_z = z0
		r.max_z = z0 + d
	elif side == 2:
		var x0: float = parent.min_x
		if w >= pw:
			x0 = parent.min_x + (pw - w) * 0.5
		else:
			x0 = _rng.randf_range(parent.min_x, parent.max_x - w)
		r.min_z = parent.max_z
		r.max_z = parent.max_z + d
		r.min_x = x0
		r.max_x = x0 + w
	else:
		var x0: float = parent.min_x
		if w >= pw:
			x0 = parent.min_x + (pw - w) * 0.5
		else:
			x0 = _rng.randf_range(parent.min_x, parent.max_x - w)
		r.max_z = parent.min_z
		r.min_z = parent.min_z - d
		r.min_x = x0
		r.max_x = x0 + w
	return r


func _overlap(a: Dictionary, b: Dictionary) -> bool:
	return a.min_x < float(b.max_x) - 0.08 and a.max_x > float(b.min_x) + 0.08 and a.min_z < float(b.max_z) - 0.08 and a.max_z > float(b.min_z) + 0.08


func _shared_door(parent: Dictionary, child: Dictionary, side: int) -> Dictionary:
	if side == 0 or side == 1:
		var z0: float = maxf(parent.min_z, child.min_z)
		var z1: float = minf(parent.max_z, child.max_z)
		if z1 - z0 < 2.15:
			return {}
		return {"vertical": true, "along": float(parent.max_x if side == 0 else parent.min_x), "center": (z0 + z1) * 0.5}
	var x0: float = maxf(parent.min_x, child.min_x)
	var x1: float = minf(parent.max_x, child.max_x)
	if x1 - x0 < 2.15:
		return {}
	return {"vertical": false, "along": float(parent.max_z if side == 2 else parent.min_z), "center": (x0 + x1) * 0.5}


func _build_piece(i: int) -> void:
	var room: Dictionary = _rects[i]
	var tint := _wall_mat.duplicate() as ShaderMaterial
	var kind := str(room.kind)
	var shift := _rng.randf_range(-0.04, 0.03)
	if kind == "hall":
		shift = 0.06
	elif kind == "nook":
		shift = -0.08
	elif kind == "wide":
		shift = 0.02
	tint.set_shader_parameter("shift", shift)
	var floor_mat := _floor_mat.duplicate() as ShaderMaterial
	floor_mat.set_shader_parameter("tint", _floor_tint(kind))
	var cx := (float(room.min_x) + float(room.max_x)) * 0.5
	var cz := (float(room.min_z) + float(room.max_z)) * 0.5
	var sx := float(room.max_x) - float(room.min_x)
	var sz := float(room.max_z) - float(room.min_z)
	_slab(Vector3(cx, -0.08, cz), Vector3(sx - 0.05, 0.16, sz - 0.05), floor_mat, false)
	_collider(Vector3(cx, -0.22, cz), Vector3(sx + 0.3, 0.4, sz + 0.3))
	_slab(Vector3(cx, 3.22, cz), Vector3(sx - 0.05, 0.16, sz - 0.05), _ceil_mat, false)
	_collider(Vector3(cx, 3.48, cz), Vector3(sx + 0.2, 0.28, sz + 0.2))
	_side(i, true, room.max_x, room.min_z, room.max_z, tint)
	_side(i, true, room.min_x, room.min_z, room.max_z, tint)
	_side(i, false, room.max_z, room.min_x, room.max_x, tint)
	_side(i, false, room.min_z, room.min_x, room.max_x, tint)
	if str(room.kind) == "wide":
		_prop_pillar(Vector3(cx, 1.55, cz))
	elif str(room.kind) == "room" and _rng.randf() < 0.4:
		_slab(Vector3(cx + _rng.randf_range(-1.2, 1.2), 0.012, cz + _rng.randf_range(-1.2, 1.2)), Vector3(1.3, 0.02, 1.0), _mat(Color(0.26, 0.2, 0.1), 1.0, 0.0), false)
	room["lights"] = _lights_for(room)
	room["on"] = true


func _side(i: int, vertical: bool, along: float, a: float, b: float, mat: Material) -> void:
	if not _should_build_side(i, vertical, along):
		return
	var gaps: Array = _door_centers(vertical, along, a, b)
	var spans: Array = [[a, b]]
	for center in gaps:
		var g0: float = float(center) - DOOR_W * 0.5
		var g1: float = float(center) + DOOR_W * 0.5
		var next: Array = []
		for span in spans:
			var s0: float = span[0]
			var s1: float = span[1]
			if g1 <= s0 or g0 >= s1:
				next.append(span)
			else:
				if s0 < g0 - 0.02:
					next.append([s0, g0])
				if g1 + 0.02 < s1:
					next.append([g1, s1])
		spans = next
	for span in spans:
		_span(vertical, along, span[0], span[1], -0.05, 3.2, mat)
	for center in gaps:
		_span(vertical, along, float(center) - DOOR_W * 0.5, float(center) + DOOR_W * 0.5, 2.35, 3.2, mat)
		_threshold(vertical, along, float(center))


func _should_build_side(i: int, vertical: bool, along: float) -> bool:
	var room: Dictionary = _rects[i]
	var positive := (vertical and absf(float(room.max_x) - along) < 0.08) or (not vertical and absf(float(room.max_z) - along) < 0.08)
	if positive:
		return true
	for j in _rects.size():
		if j == i:
			continue
		var other: Dictionary = _rects[j]
		if vertical and absf(float(other.max_x) - along) < 0.08 and _ranges(room.min_z, room.max_z, other.min_z, other.max_z):
			return false
		if not vertical and absf(float(other.max_z) - along) < 0.08 and _ranges(room.min_x, room.max_x, other.min_x, other.max_x):
			return false
	return true


func _ranges(a0, a1, b0, b1) -> bool:
	return float(a0) < float(b1) - 0.2 and float(a1) > float(b0) + 0.2


func _door_centers(vertical: bool, along: float, a: float, b: float) -> Array:
	var found: Array = []
	for door in _doors:
		if bool(door.vertical) != vertical:
			continue
		if absf(float(door.along) - along) > 0.08:
			continue
		var c: float = door.center
		if c < float(a) + 0.4 or c > float(b) - 0.4:
			continue
		found.append(c)
	return found


func _lights_for(room: Dictionary) -> Array:
	var lights: Array = []
	var cx := (float(room.min_x) + float(room.max_x)) * 0.5
	var cz := (float(room.min_z) + float(room.max_z)) * 0.5
	var sx := float(room.max_x) - float(room.min_x)
	var sz := float(room.max_z) - float(room.min_z)
	if str(room.kind) == "hall":
		if sx > sz:
			var x := float(room.min_x) + 2.2
			while x < float(room.max_x) - 1.4:
				lights.append(_fixture(Vector3(x, 2.7, cz), true))
				x += 4.2
		else:
			var z := float(room.min_z) + 2.2
			while z < float(room.max_z) - 1.4:
				lights.append(_fixture(Vector3(cx, 2.7, z), false))
				z += 4.2
	elif str(room.kind) == "wide":
		for offset in [Vector3(-2.6, 2.7, -1.8), Vector3(2.6, 2.7, -1.8), Vector3(-2.6, 2.7, 1.8), Vector3(2.6, 2.7, 1.8)]:
			lights.append(_fixture(Vector3(cx, 0.0, cz) + offset, false))
	elif str(room.kind) == "nook":
		lights.append(_fixture(Vector3(cx, 2.7, cz), false))
	else:
		lights.append(_fixture(Vector3(cx - 1.6, 2.7, cz), false))
		lights.append(_fixture(Vector3(cx + 1.6, 2.7, cz), false))
	if lights.is_empty():
		lights.append(_fixture(Vector3(cx, 2.7, cz), false))
	return lights


func _choose_exit() -> void:
	_exit_i = 0
	var best := -1.0
	var origin := _center(0)
	for i in _rects.size():
		if i == 0 or str(_rects[i].kind) == "hall":
			continue
		var d := _center(i).distance_squared_to(origin)
		if d > best:
			best = d
			_exit_i = i
	if _exit_i == 0 and _rects.size() > 1:
		_exit_i = _rects.size() - 1
	var room: Dictionary = _rects[_exit_i]
	var away := (_center(_exit_i) - origin).normalized()
	if away.length_squared() < 0.01:
		away = Vector3.RIGHT
	var candidates: Array[Dictionary] = [
		{"vertical": true, "along": room.max_x, "a": room.min_z, "b": room.max_z, "inward": Vector3(-1, 0, 0)},
		{"vertical": true, "along": room.min_x, "a": room.min_z, "b": room.max_z, "inward": Vector3(1, 0, 0)},
		{"vertical": false, "along": room.max_z, "a": room.min_x, "b": room.max_x, "inward": Vector3(0, 0, -1)},
		{"vertical": false, "along": room.min_z, "a": room.min_x, "b": room.max_x, "inward": Vector3(0, 0, 1)},
	]
	var picked: Dictionary = {}
	var score := -2.0
	for side in candidates:
		if float(side.b) - float(side.a) < 2.4:
			continue
		if not _door_centers(bool(side.vertical), float(side.along), float(side.a), float(side.b)).is_empty():
			continue
		var outward := -side.inward as Vector3
		var s := outward.dot(away)
		if s > score:
			score = s
			picked = side
	if picked.is_empty():
		picked = candidates[0]
	var center := (float(picked.a) + float(picked.b)) * 0.5
	_doors.append({"vertical": picked.vertical, "along": float(picked.along), "center": center})
	picked["center"] = center
	_exit_plan = picked


func _finish_exit() -> void:
	if _exit_plan.is_empty():
		return
	var vertical: bool = _exit_plan.vertical
	var along: float = _exit_plan.along
	var center: float = _exit_plan.center
	var inward: Vector3 = _exit_plan.inward
	var at := Vector3(center, 1.15, along) if not vertical else Vector3(along, 1.15, center)
	var size := Vector3(1.5, 2.3, 0.12) if not vertical else Vector3(0.12, 2.3, 1.5)
	_exit_door = StaticBody3D.new()
	_exit_door.collision_layer = 1
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _mat(Color(0.16, 0.14, 0.11), 0.7, 0.1)
	_exit_door.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	_exit_door.add_child(col)
	_exit_door.position = at + inward * 0.08
	_exit_base_y = _exit_door.position.y
	add_child(_exit_door)
	var sign := Label3D.new()
	sign.text = "EXIT"
	sign.font_size = 56
	sign.modulate = Color(0.5, 1.0, 0.62)
	sign.position = at + Vector3(0, 1.0, 0) + inward * 0.28
	add_child(sign)
	var facing := inward.normalized()
	var z_axis := -facing
	var x_axis := Vector3.UP.cross(z_axis)
	if x_axis.length_squared() < 0.001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	sign.basis = Basis(x_axis, y_axis, z_axis)
	var glow := OmniLight3D.new()
	glow.position = sign.position
	glow.light_color = Color(0.5, 1.0, 0.6)
	glow.light_energy = 0.9
	glow.omni_range = 3.8
	glow.shadow_enabled = false
	add_child(glow)
	_exit_area = _use_area("exit", "Needs the key", at + inward * 0.9 + Vector3(0, 0.2, 0), Vector3(1.4, 1.8, 1.4))


func _place_key() -> void:
	_key_room = 1 if _rects.size() > 1 else 0
	if _key_room == _exit_i and _rects.size() > 2:
		_key_room = 2
	var best := -1.0
	for i in _rects.size():
		if i == 0 or i == _exit_i or str(_rects[i].kind) == "hall":
			continue
		var d := _center(i).distance_squared_to(_center(0))
		if d > best and d < _center(_furthest_room()).distance_squared_to(_center(0)) * 0.85:
			best = d
			_key_room = i
	var at := _center(_key_room) + Vector3(0.0, 0.0, 0.4)
	var stand := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.42, 0.72, 0.42)
	stand.mesh = box
	stand.material_override = _mat(Color(0.4, 0.32, 0.2), 0.75, 0.05)
	stand.position = at + Vector3(0, 0.36, 0)
	add_child(stand)
	_collider(at + Vector3(0, 0.36, 0), Vector3(0.42, 0.72, 0.42))
	var key := MeshInstance3D.new()
	var card := BoxMesh.new()
	card.size = Vector3(0.18, 0.012, 0.34)
	key.mesh = card
	var mat := _mat(Color(0.85, 0.72, 0.28), 0.35, 0.6)
	mat.emission_enabled = true
	mat.emission = Color(0.9, 0.75, 0.3)
	mat.emission_energy_multiplier = 0.8
	key.material_override = mat
	key.position = at + Vector3(0, 0.74, 0)
	add_child(key)
	var area := _use_area("key", "Take the key", at + Vector3(0, 0.9, 0), Vector3(0.8, 0.8, 0.8))
	area.set_meta("mesh", key)


func _furthest_room() -> int:
	var best_i := 0
	var best := -1.0
	for i in _rects.size():
		var d := _center(i).distance_squared_to(_center(0))
		if d > best:
			best = d
			best_i = i
	return best_i


func _begin_dark() -> void:
	var here := _room_at(_player.global_position)
	_dark = [here]
	var far := here
	var far_d := -1.0
	var links: Array = _rects[here].get("links", [])
	for n in links:
		var idx := int(n)
		if idx < 0 or idx >= _rects.size():
			continue
		_dark.append(idx)
		var dist := _center(idx).distance_to(_player.global_position)
		if dist > far_d:
			far = idx
			far_d = dist
	for cell in _dark:
		_set_room(cell, false)
	_dark_left = _rng.randf_range(8.0, 13.0)
	_spawn_eyes(_center(far) + Vector3(_rng.randf_range(-0.6, 0.6), 0.02, _rng.randf_range(-0.6, 0.6)))
	_power(false)
	var audio := get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("cut"):
		audio.call("cut")


func _spawn_eyes(at: Vector3) -> void:
	if _entity and is_instance_valid(_entity):
		_entity.queue_free()
	var pos := at
	pos.y = 0.02
	if _player and pos.distance_to(_player.global_position) < 3.0:
		pos += Vector3(3.2, 0.0, 0.4)
	var quick := _rng.randf() < 0.42
	var body := CharacterBody3D.new()
	body.set_script(load("res://scripts/entity.gd"))
	add_child(body)
	body.global_position = pos
	body.setup(_player, self, quick)
	_entity = body


func _end_dark(restore: bool) -> void:
	if restore:
		for cell in _dark:
			_set_room(cell, true)
		_power(true)
	_dark.clear()
	if _entity and is_instance_valid(_entity):
		_entity.queue_free()
	_entity = null


func _set_room(i: int, on: bool) -> void:
	if i < 0 or i >= _rects.size():
		return
	var room: Dictionary = _rects[i]
	room["on"] = on
	for entry in room.get("lights", []):
		var mat: StandardMaterial3D = entry.mesh
		var light: OmniLight3D = entry.light
		mat.emission_energy_multiplier = 1.15 if on else 0.0
		light.light_energy = 1.55 if on else 0.0


func _tick_flicker(delta: float) -> void:
	if _flicker_left > 0.0:
		_flicker_left -= delta
		if _flicker_left <= 0.0 and _flicker_room >= 0 and not _dark.has(_flicker_room):
			_set_room(_flicker_room, true)
		return
	_flicker_in -= delta
	if _flicker_in > 0.0 or _rects.is_empty():
		return
	var pick := _rng.randi() % _rects.size()
	if _dark.has(pick):
		_flicker_in = 1.2
		return
	_set_room(pick, false)
	_flicker_room = pick
	_flicker_left = _rng.randf_range(0.04, 0.14)
	_flicker_in = _rng.randf_range(2.8, 7.0)


func _room_at(pos: Vector3) -> int:
	for i in _rects.size():
		var room: Dictionary = _rects[i]
		if pos.x >= float(room.min_x) and pos.x <= float(room.max_x) and pos.z >= float(room.min_z) and pos.z <= float(room.max_z):
			return i
	var best := 0
	var best_d := 1.0e12
	for i in _rects.size():
		var d := _center(i).distance_squared_to(pos)
		if d < best_d:
			best = i
			best_d = d
	return best


func _center(i: int) -> Vector3:
	var room: Dictionary = _rects[i]
	return Vector3((float(room.min_x) + float(room.max_x)) * 0.5, 0.0, (float(room.min_z) + float(room.max_z)) * 0.5)


func _power(on: bool) -> void:
	var audio := get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("set_power"):
		audio.call("set_power", on)


func _threshold(vertical: bool, along: float, center: float) -> void:
	if vertical:
		_slab(Vector3(along, 0.012, center), Vector3(0.46, 0.02, DOOR_W - 0.05), _floor_mat, false)
	else:
		_slab(Vector3(center, 0.012, along), Vector3(DOOR_W - 0.05, 0.02, 0.46), _floor_mat, false)


func _use_area(kind: String, label: String, at: Vector3, size: Vector3) -> Area3D:
	var area := Area3D.new()
	area.collision_layer = 4
	area.collision_mask = 0
	area.monitorable = true
	area.monitoring = false
	area.set_meta("kind", kind)
	area.set_meta("label", label)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	area.add_child(col)
	area.position = at
	add_child(area)
	return area


func _prop_crate(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(1.05, 0.78, 0.85)
	mi.mesh = mesh
	mi.material_override = _mat(Color(0.45, 0.32, 0.16), 0.8, 0.04)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = mesh.size
	col.shape = shape
	body.add_child(col)
	body.position = at
	add_child(body)
	return body


func _prop_pillar(at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.7, 3.1, 0.7)
	mi.mesh = mesh
	mi.material_override = _mat(Color(0.62, 0.52, 0.24), 0.88, 0.0)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = mesh.size
	col.shape = shape
	body.add_child(col)
	body.position = at
	add_child(body)


func _fixture(at: Vector3, long_along_x: bool) -> Dictionary:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.93, 0.82)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.96, 0.82)
	mat.emission_energy_multiplier = 1.15
	mat.roughness = 0.35
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.35, 0.05, 0.22) if long_along_x else Vector3(0.22, 0.05, 1.35)
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = at
	add_child(mesh_inst)
	var light := OmniLight3D.new()
	light.position = at + Vector3(0, -0.16, 0)
	light.light_color = Color(1.0, 0.95, 0.82)
	light.light_energy = 1.55
	light.omni_range = 7.5
	light.omni_attenuation = 1.3
	light.shadow_enabled = false
	add_child(light)
	return {"mesh": mat, "light": light}


func _span(vertical: bool, along: float, a: float, b: float, y0: float, y1: float, mat: Material) -> void:
	if float(b) - float(a) < 0.12 or y1 - y0 < 0.08:
		return
	var center := Vector3(along, (y0 + y1) * 0.5, (float(a) + float(b)) * 0.5)
	var size := Vector3(THICK, y1 - y0, float(b) - float(a))
	if not vertical:
		center = Vector3((float(a) + float(b)) * 0.5, (y0 + y1) * 0.5, along)
		size = Vector3(float(b) - float(a), y1 - y0, THICK)
	_slab(center, size, mat, true)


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


func _floor_tint(kind: String) -> Color:
	if kind == "hall":
		return Color(0.68, 0.64, 0.55)
	if kind == "nook":
		return Color(0.78, 0.66, 0.48)
	if kind == "wide":
		return Color(1.08, 0.96, 0.78)
	if kind == "start":
		return Color(1.0, 0.9, 0.72)
	return Color(0.95, 0.86, 0.68)


func _dress() -> void:
	var told := false
	var armed := false
	var cells := false
	for i in _rects.size():
		if i == _exit_i:
			continue
		var room: Dictionary = _rects[i]
		var kind := str(room.kind)
		var c := _center(i)
		var sx := float(room.max_x) - float(room.min_x)
		var sz := float(room.max_z) - float(room.min_z)
		if kind == "start":
			_place_note(c + Vector3(-2.1, 0.0, 1.7), "The green EXIT is the way out. A brass key opens it. When the lights die, the thing walks. Press F. The beam holds it still.")
		elif kind == "hall":
			_hall_pipes(room)
		elif kind == "wide":
			_bench(c + Vector3(clampf(sx * 0.22, 1.2, 2.4), 0.0, 0.0))
		elif kind == "nook":
			_chair(c + Vector3(0.55, 0.0, -0.4))
			if not cells:
				_place_cell(c + Vector3(-0.65, 0.0, 0.45))
				cells = true
			elif not told:
				_place_note(c + Vector3(-0.35, 0.0, 0.7), "Do not empty the sprint bar. It locks until you walk it back. The dark does not wait for that.")
				told = true
		elif kind == "room" and sx > 6.4 and sz > 6.4:
			_desk(c + Vector3(1.1, 0.0, -1.0))
			if not armed and i != _key_room:
				_place_ammo(c + Vector3(-1.3, 0.0, 1.15))
				armed = true
			elif not told and i != _key_room:
				_place_note(c + Vector3(0.15, 0.0, 1.45), "It stops in the light. It does not stop being there. Keep the beam on the eyes and step around it.")
				told = true


func _hall_pipes(room: Dictionary) -> void:
	var cx := (float(room.min_x) + float(room.max_x)) * 0.5
	var cz := (float(room.min_z) + float(room.max_z)) * 0.5
	var sx := float(room.max_x) - float(room.min_x)
	var sz := float(room.max_z) - float(room.min_z)
	var mat := _mat(Color(0.48, 0.45, 0.4), 0.42, 0.62)
	if sx > sz:
		_slab(Vector3(cx, 2.58, float(room.min_z) + 0.2), Vector3(maxf(sx - 1.5, 0.4), 0.07, 0.07), mat, false)
	else:
		_slab(Vector3(float(room.min_x) + 0.2, 2.58, cz), Vector3(0.07, 0.07, maxf(sz - 1.5, 0.4)), mat, false)


func _place_note(at: Vector3, text: String) -> void:
	var paper := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.26, 0.34, 0.012)
	paper.mesh = box
	paper.material_override = _mat(Color(0.88, 0.84, 0.72), 0.9, 0.0)
	paper.position = at + Vector3(0.0, 1.2, 0.0)
	add_child(paper)
	var area := _use_area("note", "Read", paper.position, Vector3(0.55, 0.55, 0.55))
	area.set_meta("text", text)


func _place_ammo(at: Vector3) -> void:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.24, 0.11, 0.14)
	box.mesh = mesh
	box.material_override = _mat(Color(0.28, 0.34, 0.18), 0.55, 0.25)
	box.position = at + Vector3(0.0, 0.18, 0.0)
	add_child(box)
	var area := _use_area("ammo", "Take the rounds", box.position, Vector3(0.6, 0.45, 0.6))
	area.set_meta("mesh", box)


func _place_cell(at: Vector3) -> void:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.1, 0.2, 0.07)
	box.mesh = mesh
	var mat := _mat(Color(0.12, 0.14, 0.16), 0.35, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.75, 1.0)
	mat.emission_energy_multiplier = 0.55
	box.material_override = mat
	box.position = at + Vector3(0.0, 0.22, 0.0)
	add_child(box)
	var area := _use_area("cell", "Take the cell", box.position, Vector3(0.5, 0.5, 0.5))
	area.set_meta("mesh", box)


func _desk(at: Vector3) -> void:
	_prop_box(at + Vector3(0.0, 0.38, 0.0), Vector3(1.15, 0.74, 0.56), Color(0.4, 0.28, 0.15))


func _chair(at: Vector3) -> void:
	_prop_box(at + Vector3(0.0, 0.22, 0.0), Vector3(0.4, 0.42, 0.4), Color(0.33, 0.25, 0.16))
	_slab(at + Vector3(0.0, 0.58, 0.16), Vector3(0.4, 0.36, 0.06), _mat(Color(0.33, 0.25, 0.16), 0.8, 0.02), false)


func _bench(at: Vector3) -> void:
	_prop_box(at + Vector3(0.0, 0.28, 0.0), Vector3(1.25, 0.1, 0.36), Color(0.42, 0.31, 0.16))
	_prop_box(at + Vector3(-0.52, 0.14, 0.0), Vector3(0.08, 0.28, 0.3), Color(0.3, 0.22, 0.13))
	_prop_box(at + Vector3(0.52, 0.14, 0.0), Vector3(0.08, 0.28, 0.3), Color(0.3, 0.22, 0.13))


func _prop_box(at: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = _mat(color, 0.82, 0.04)
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = at
	add_child(body)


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
