extends Node3D
## Halls, rooms, and one locked way out. Lights fail. Eyes use the dark.

const DOOR_W := 2.4
const THICK := 0.22
const TILE := 4.0

signal escaped
signal jolted
signal died
signal startled

var crate: StaticBody3D
var gun_point := Vector3.ZERO
var objective := "Find the key rooms (0/3)"
var banner := ""
var banner_t := 0.0
var won := false
var dead_run := false
var locks_open := 0
var _key_marks: Array = []
var _busy: Array[Vector3] = []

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
var _exit_lift := 2.9
var _leaving := false
var _exit_i := 0
var _exit_plan: Dictionary = {}
var _exit_area: Area3D
var _key_room := 1
var _kills := 0
var _surfaces: Array[Vector3] = []
var _clock_hand: Node3D
var _tick_in := 0.8
var _dart: Node3D
var _dart_lleg: Node3D
var _dart_rleg: Node3D
var _dart_a := Vector3.ZERO
var _dart_b := Vector3.ZERO
var _dart_t := 0.0
var _dart_dur := 0.3
var _dart_back := false
var _dart_in := 9.0
var auto_torch := true
var _blink_left := 0
var _blink_on := true
var _blink_t := 0.0
var _blink_room := -1
var _dart_rooms: Array[int] = []
var _dart_step := 0.0
var _ghost_left := 0
var _ghost_at := Vector3.ZERO
var _ghost_t := 0.0
var _ghost_room := -1
var _lock_flash := false
var _lock_flash_t := 0.0
var _lock_flash_on := false


func build() -> Vector3:
	if has_meta("seed"):
		_rng.seed = int(get_meta("seed"))
	else:
		_rng.randomize()
	_wall_mat = _shader_mat("res://shaders/wallpaper.gdshader")
	_floor_mat = _shader_mat("res://shaders/carpet.gdshader")
	_ceil_mat = _shader_mat("res://shaders/ceiling.gdshader")
	_rects.append({
		"min_x": 0.0, "max_x": 8.0, "min_z": 0.0, "max_z": 8.0,
		"kind": "start", "links": [],
	})
	var guard := 0
	while _rects.size() < 26 and guard < 360:
		guard += 1
		_try_place()
	_add_vestibule()
	_add_key_rooms()
	for i in _rects.size():
		_build_piece(i)
	_finish_exit()
	_place_keys()
	_dress()
	_scatter_ammo()
	var start := _center(0)
	var desk_at := start + Vector3(0.15, 0.0, -1.45)
	crate = _desk(desk_at)
	var top := desk_at.y + 0.75
	gun_point = Vector3(desk_at.x - 0.18, top, desk_at.z + 0.02)
	_place_ammo(Vector3(desk_at.x + 0.32, top, desk_at.z + 0.04))
	_cup(Vector3(desk_at.x + 0.02, top, desk_at.z - 0.16))
	_sheet(Vector3(desk_at.x + 0.14, top + 0.004, desk_at.z - 0.08))
	_mount_clock(0)
	return start + Vector3(0.0, 0.05, 1.45)


func bind_player(who: Node3D) -> void:
	_player = who


func note_keys(held: int) -> void:
	if won or locks_open >= 3:
		return
	var found := held + locks_open
	if found < 3:
		objective = "Find the key rooms (%d/3)" % found
	else:
		objective = "Put the keys in the locks (%d/3)" % locks_open


func begin_lock() -> void:
	if won:
		return
	if locks_open >= 2:
		_lock_flash = false
		if _dark.is_empty():
			_begin_dark()
			_dark_left = maxf(_dark_left, 16.0)
		else:
			_dark_left = maxf(_dark_left, 10.0)
		objective = "Last lock. Hold it."
		return
	if _dark.is_empty():
		_lock_flash = true
		_lock_flash_t = 0.0
		_lock_flash_on = false


func end_lock_flash() -> void:
	if not _lock_flash:
		return
	_lock_flash = false
	if _dark.is_empty():
		for i in _rects.size():
			_set_room_level(i, 1.0)


func try_lock(area: Area3D) -> bool:
	if won or bool(area.get_meta("filled", false)):
		return false
	area.set_meta("filled", true)
	area.set_meta("label", "Unlocked")
	var mesh = area.get_meta("mesh", null)
	if mesh is Node:
		var mat := _mat(Color(0.35, 0.72, 0.38), 0.35, 0.45)
		mat.emission_enabled = true
		mat.emission = Color(0.4, 0.9, 0.45)
		mat.emission_energy_multiplier = 0.45
		_paint_lock(mesh, mat)
	locks_open += 1
	if locks_open >= 3:
		open_exit()
	else:
		objective = "Put the keys in the locks (%d/3)" % locks_open
	return true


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
	if won or dead_run:
		return
	dead_run = true
	objective = "It got you"
	died.emit()


func entity_killed() -> void:
	_kills += 1
	_leaving = true
	_end_dark(true)


func entity_departed() -> void:
	_entity = null
	_leaving = false
	if not won and not dead_run:
		_blackout_in = maxf(7.0, 12.0 - float(_kills) * 1.5)


func _process(delta: float) -> void:
	if banner_t > 0.0:
		banner_t = maxf(banner_t - delta, 0.0)
		if banner_t <= 0.0:
			banner = ""
	if _clock_hand:
		_clock_hand.rotation.z -= delta * TAU / 60.0
		_tick_in -= delta
		if _tick_in <= 0.0:
			_tick_in = 1.0
			if _player and _player.global_position.distance_to(_clock_hand.global_position) < 9.0:
				var clock_audio := get_tree().get_first_node_in_group("audio")
				if clock_audio and clock_audio.has_method("tick"):
					clock_audio.call("tick")
	if _exit_door and _exit_open:
		_exit_door.position.y = lerpf(_exit_door.position.y, _exit_base_y + _exit_lift, 1.0 - exp(-4.0 * delta))
	if _leaving:
		if _entity == null or not is_instance_valid(_entity):
			entity_departed()
		return
	if _player == null or _player.get("active") != true or won or dead_run:
		return
	_tick_flicker(delta)
	_tick_lock_flash(delta)
	if _dark.is_empty():
		_tick_darts(delta)
		_blackout_in -= delta
		if _blackout_in <= 0.0:
			_begin_dark()
		return
	_dark_left -= delta
	var gone := _entity == null or not is_instance_valid(_entity)
	if _dark_left <= 0.0 or gone:
		_end_dark(true)
		if not _leaving:
			_blackout_in = _rng.randf_range(13.0, 20.0)
		return


func _try_place() -> void:
	var parent_i := _rng.randi() % _rects.size()
	var parent: Dictionary = _rects[parent_i]
	if str(parent.get("kind", "")) == "exit":
		return
	var kind := "hall"
	var roll := _rng.randf()
	if roll > 0.78:
		kind = "nook"
	elif roll > 0.52:
		kind = "room"
	var sides: Array[int] = [0, 1, 2, 3]
	sides.shuffle()
	for side in sides:
		var size := _footprint(kind, side)
		var slots := _slots(parent, size.x, size.y, side)
		slots.shuffle()
		for child in slots:
			if _blocked(child):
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


func _footprint(kind: String, side: int) -> Vector2:
	var x_face := side == 0 or side == 1
	if kind == "hall":
		var long := TILE * float(_rng.randi_range(2, 5))
		if x_face:
			return Vector2(long, TILE)
		return Vector2(TILE, long)
	if kind == "nook":
		return Vector2(TILE, TILE)
	if x_face:
		return Vector2(TILE * 2.0, TILE)
	return Vector2(TILE, TILE * 2.0)


func _slots(parent: Dictionary, sx: float, sz: float, side: int) -> Array:
	var out: Array = []
	if side == 0 or side == 1:
		var origins := _origins(float(parent.min_z), float(parent.max_z) - float(parent.min_z), sz)
		for z0 in origins:
			var r := {
				"min_x": float(parent.max_x) if side == 0 else float(parent.min_x) - sx,
				"max_x": (float(parent.max_x) + sx) if side == 0 else float(parent.min_x),
				"min_z": float(z0),
				"max_z": float(z0) + sz,
			}
			out.append(r)
	else:
		var origins := _origins(float(parent.min_x), float(parent.max_x) - float(parent.min_x), sx)
		for x0 in origins:
			var r := {
				"min_x": float(x0),
				"max_x": float(x0) + sx,
				"min_z": float(parent.max_z) if side == 2 else float(parent.min_z) - sz,
				"max_z": (float(parent.max_z) + sz) if side == 2 else float(parent.min_z),
			}
			out.append(r)
	return out


func _origins(start: float, span: float, child: float) -> Array:
	var found: Array = []
	if child <= span + 0.01:
		var steps := int(floor((span - child) / TILE + 0.001))
		for s in steps + 1:
			found.append(start + float(s) * TILE)
		return found
	if span >= TILE - 0.01:
		found.append(start + (span - child) * 0.5)
	return found


func _blocked(child: Dictionary) -> bool:
	for other in _rects:
		if _overlap(child, other):
			return true
	return false


func _overlap(a: Dictionary, b: Dictionary) -> bool:
	return a.min_x < float(b.max_x) - 0.08 and a.max_x > float(b.min_x) + 0.08 and a.min_z < float(b.max_z) - 0.08 and a.max_z > float(b.min_z) + 0.08


func _shared_door(parent: Dictionary, child: Dictionary, side: int) -> Dictionary:
	if side == 0 or side == 1:
		var z0: float = maxf(parent.min_z, child.min_z)
		var z1: float = minf(parent.max_z, child.max_z)
		if z1 - z0 < 3.6:
			return {}
		return {"vertical": true, "along": float(parent.max_x if side == 0 else parent.min_x), "center": (z0 + z1) * 0.5}
	var x0: float = maxf(parent.min_x, child.min_x)
	var x1: float = minf(parent.max_x, child.max_x)
	if x1 - x0 < 3.6:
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
	_slab(Vector3(cx, -0.08, cz), Vector3(sx - 0.06, 0.16, sz - 0.06), floor_mat, false)
	_collider(Vector3(cx, -0.22, cz), Vector3(sx + 0.5, 0.4, sz + 0.5))
	_slab(Vector3(cx, 3.22, cz), Vector3(sx - 0.06, 0.16, sz - 0.06), _ceil_mat, false)
	_collider(Vector3(cx, 3.48, cz), Vector3(sx + 0.4, 0.28, sz + 0.4))
	_side(i, true, room.max_x, room.min_z, room.max_z, tint)
	_side(i, true, room.min_x, room.min_z, room.max_z, tint)
	_side(i, false, room.max_z, room.min_x, room.max_x, tint)
	_side(i, false, room.min_z, room.min_x, room.max_x, tint)
	room["lights"] = _lights_for(room)
	room["on"] = true


func _side(i: int, vertical: bool, along: float, a: float, b: float, mat: Material) -> void:
	var spans: Array = [[float(a), float(b)]]
	if not _owns_edge(i, vertical, along):
		for j in _rects.size():
			if j == i or not _owns_edge(j, vertical, along):
				continue
			var other: Dictionary = _rects[j]
			if vertical:
				spans = _subtract_spans(spans, float(other.min_z), float(other.max_z))
			else:
				spans = _subtract_spans(spans, float(other.min_x), float(other.max_x))
		for span in spans:
			_span(vertical, along, span[0], span[1], -0.08, 3.22, mat)
		return
	var gaps: Array = []
	for center in _door_centers(vertical, along, a, b):
		if _opening_is_inside(vertical, along, float(center)):
			gaps.append(float(center))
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
		_span(vertical, along, span[0], span[1], -0.08, 3.22, mat)
	for center in gaps:
		_span(vertical, along, float(center) - DOOR_W * 0.5, float(center) + DOOR_W * 0.5, 2.86, 3.22, mat)
		_threshold(vertical, along, float(center))


func _owns_edge(i: int, vertical: bool, along: float) -> bool:
	var room: Dictionary = _rects[i]
	if vertical:
		return absf(float(room.max_x) - along) < 0.12
	return absf(float(room.max_z) - along) < 0.12


func _subtract_spans(spans: Array, c0: float, c1: float) -> Array:
	var cut0 := c0 - 0.05
	var cut1 := c1 + 0.05
	var next: Array = []
	for span in spans:
		var s0: float = span[0]
		var s1: float = span[1]
		if cut1 <= s0 or cut0 >= s1:
			next.append(span)
		else:
			if s0 < cut0:
				next.append([s0, cut0])
			if cut1 < s1:
				next.append([cut1, s1])
	return next


func _opening_is_inside(vertical: bool, along: float, center: float) -> bool:
	var half := DOOR_W * 0.5 - 0.08
	var lo := center - half
	var hi := center + half
	var neg := false
	var pos := false
	for room in _rects:
		if vertical:
			if absf(float(room.max_x) - along) < 0.12 and float(room.min_z) <= lo and float(room.max_z) >= hi:
				neg = true
			if absf(float(room.min_x) - along) < 0.12 and float(room.min_z) <= lo and float(room.max_z) >= hi:
				pos = true
		else:
			if absf(float(room.max_z) - along) < 0.12 and float(room.min_x) <= lo and float(room.max_x) >= hi:
				neg = true
			if absf(float(room.min_z) - along) < 0.12 and float(room.min_x) <= lo and float(room.max_x) >= hi:
				pos = true
	return neg and pos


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
	elif str(room.kind) == "nook" or str(room.kind) == "exit" or str(room.kind) == "key" or str(room.kind) == "room":
		lights.append(_fixture(Vector3(cx, 2.7, cz), false))
	elif str(room.kind) == "start":
		lights.append(_fixture(Vector3(cx - 1.6, 2.7, cz), false))
		lights.append(_fixture(Vector3(cx + 1.6, 2.7, cz), false))
	if lights.is_empty():
		lights.append(_fixture(Vector3(cx, 2.7, cz), false))
	return lights


func _add_vestibule() -> void:
	var order: Array[int] = []
	for i in _rects.size():
		order.append(i)
	order.sort_custom(_farther)
	for i in order:
		if i == 0 or str(_rects[i].kind) == "hall":
			continue
		if _attach_vestibule(i):
			return
	_exit_i = 0
	var best := -1.0
	for i in _rects.size():
		if i == 0:
			continue
		var d := _center(i).distance_squared_to(_center(0))
		if d > best:
			best = d
			_exit_i = i
	var c := _center(_exit_i)
	_exit_plan = {
		"interior": true,
		"vertical": false,
		"along": c.z,
		"center": c.x,
		"inward": Vector3(0, 0, 1),
	}


func _farther(a, b) -> bool:
	return _center(int(a)).distance_squared_to(_center(0)) > _center(int(b)).distance_squared_to(_center(0))


func _attach_vestibule(i: int) -> bool:
	var parent: Dictionary = _rects[i]
	var away := (_center(i) - _center(0))
	if away.length_squared() < 0.01:
		away = Vector3.RIGHT
	else:
		away = away.normalized()
	var sides: Array[int] = [0, 1, 2, 3]
	sides.sort_custom(func(a: int, b: int) -> bool:
		return _outward(a).dot(away) > _outward(b).dot(away)
	)
	for side in sides:
		var slots := _slots(parent, TILE, TILE, side)
		for child in slots:
			if _blocked(child):
				continue
			var door := _shared_door(parent, child, side)
			if door.is_empty():
				continue
			child["kind"] = "exit"
			child["links"] = [i]
			parent["links"].append(_rects.size())
			_exit_i = _rects.size()
			_rects.append(child)
			_doors.append(door)
			_exit_plan = {
				"interior": false,
				"vertical": door.vertical,
				"along": float(door.along),
				"center": float(door.center),
				"inward": -_outward(side),
			}
			return true
	return false


func _add_key_rooms() -> void:
	var made := 0
	var order: Array[int] = []
	for i in _rects.size():
		if i == _exit_i or str(_rects[i].kind) == "exit":
			continue
		order.append(i)
	order.shuffle()
	var guard := 0
	while made < 3 and guard < 140 and not order.is_empty():
		guard += 1
		var parent_i: int = order[guard % order.size()]
		if _attach_box(parent_i, "key"):
			made += 1
	var scan := 0
	while made < 3 and scan < _rects.size():
		if scan != 0 and scan != _exit_i and str(_rects[scan].kind) != "exit" and str(_rects[scan].kind) != "key":
			_rects[scan]["kind"] = "key"
			made += 1
		scan += 1


func _attach_box(i: int, kind: String) -> bool:
	var parent: Dictionary = _rects[i]
	var sides: Array[int] = [0, 1, 2, 3]
	sides.shuffle()
	for side in sides:
		var slots := _slots(parent, TILE, TILE, side)
		slots.shuffle()
		for child in slots:
			if _blocked(child):
				continue
			var door := _shared_door(parent, child, side)
			if door.is_empty():
				continue
			child["kind"] = kind
			child["links"] = [i]
			parent["links"].append(_rects.size())
			_rects.append(child)
			_doors.append(door)
			return true
	return false


func _outward(side: int) -> Vector3:
	if side == 0:
		return Vector3.RIGHT
	if side == 1:
		return Vector3.LEFT
	if side == 2:
		return Vector3(0, 0, 1)
	return Vector3(0, 0, -1)


func _finish_exit() -> void:
	if _exit_plan.is_empty():
		return
	var inward: Vector3 = _exit_plan.inward
	if bool(_exit_plan.get("interior", false)):
		var c := _center(_exit_i)
		_place_exit_mark(c + Vector3(0.0, 2.05, 0.0), inward)
		_place_locks(c + Vector3(0.0, 1.15, 0.0), inward, false)
		return
	var vertical: bool = _exit_plan.vertical
	var along: float = _exit_plan.along
	var center: float = _exit_plan.center
	var scale := 0.64
	var leaf_w := 3.482608 * scale
	var leaf_h := 4.187836 * scale
	var leaf_t := 0.429797 * scale
	_exit_lift = leaf_h + 0.15
	_exit_door = StaticBody3D.new()
	_exit_door.collision_layer = 1
	var visual := (load("res://assets/door_double.glb") as PackedScene).instantiate() as Node3D
	visual.scale = Vector3.ONE * scale
	if vertical:
		visual.rotation.y = PI * 0.5 if inward.x >= 0.0 else -PI * 0.5
	else:
		visual.rotation.y = 0.0 if inward.z >= 0.0 else PI
	_exit_door.add_child(visual)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(leaf_t, leaf_h, leaf_w) if vertical else Vector3(leaf_w, leaf_h, leaf_t)
	col.shape = shape
	col.position = Vector3(0.0, leaf_h * 0.5, 0.0)
	_exit_door.add_child(col)
	_exit_door.position = Vector3(along, 0.0, center) if vertical else Vector3(center, 0.0, along)
	_exit_base_y = 0.0
	add_child(_exit_door)
	var face: Vector3 = _exit_door.position + inward.normalized() * (leaf_t * 0.5 + 0.04)
	_place_exit_mark(Vector3(face.x, 2.28, face.z), inward, _exit_door)
	_place_locks(Vector3(face.x, 1.05, face.z), inward, vertical, _exit_door)


func _place_locks(origin: Vector3, inward: Vector3, vertical: bool, host: Node3D = null) -> void:
	var side := Vector3.UP.cross(inward.normalized())
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	side = side.normalized()
	var parent := host if host else self
	for i in 3:
		var pos := origin + side * float(i - 1) * 0.58
		var lock := _lock_visual()
		lock.position = pos - host.position if host else pos
		parent.add_child(lock)
		_face_label(lock, inward)
		var area := _use_area("lock", "Hold E", pos + inward.normalized() * 0.22, Vector3(0.42, 0.55, 0.42))
		area.set_meta("mesh", lock)
		area.set_meta("filled", false)
		area.set_meta("index", i)


func _place_exit_mark(at: Vector3, inward: Vector3, host: Node3D = null) -> void:
	var sign := Label3D.new()
	sign.text = "EXIT"
	sign.font_size = 64
	sign.modulate = Color(0.45, 1.0, 0.58)
	sign.position = at - host.position if host else at
	sign.outline_size = 12
	sign.outline_modulate = Color(0.02, 0.08, 0.03)
	sign.set_draw_flag(Label3D.FLAG_SHADED, true)
	sign.set_draw_flag(Label3D.FLAG_DOUBLE_SIDED, false)
	if host:
		host.add_child(sign)
	else:
		add_child(sign)
	_face_label(sign, inward)


func _place_keys() -> void:
	var rooms: Array[int] = []
	for i in _rects.size():
		if str(_rects[i].kind) == "key":
			rooms.append(i)
	if rooms.is_empty():
		rooms.append(1 if _rects.size() > 1 else 0)
	var placed := 0
	while placed < 3:
		var idx: int = rooms[placed % rooms.size()]
		var spot := _center(idx)
		if placed >= rooms.size():
			spot += Vector3(0.7, 0.0, 0.45 * float(placed))
		_pedestal(spot)
		_drop_key(spot + Vector3(0.0, 0.66, 0.0))
		_key_sign(idx)
		_busy.append(spot)
		placed += 1
	_key_room = rooms[0]


func _drop_key(at: Vector3) -> void:
	var root := Node3D.new()
	root.position = at
	add_child(root)
	var brass := _mat(Color(0.95, 0.74, 0.28), 0.28, 0.88)
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.016
	cyl.bottom_radius = 0.016
	cyl.height = 0.36
	shaft.mesh = cyl
	shaft.position = Vector3(0.0, 0.22, 0.0)
	shaft.material_override = brass
	root.add_child(shaft)
	var bow := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.04
	ring.outer_radius = 0.075
	ring.rings = 12
	ring.ring_segments = 8
	bow.mesh = ring
	bow.rotation.x = PI * 0.5
	bow.position = Vector3(0.0, 0.46, 0.0)
	bow.material_override = brass
	root.add_child(bow)
	_part_on(root, Vector3(0.05, 0.018, 0.02), Vector3(0.03, 0.1, 0.0), brass)
	_part_on(root, Vector3(0.04, 0.016, 0.02), Vector3(0.028, 0.15, 0.0), brass)
	var area := _use_area("key", "Take the key", at + Vector3(0.0, 0.28, 0.0), Vector3(0.7, 0.7, 0.7))
	area.set_meta("mesh", root)
	_key_marks.append({"at": at, "node": root})


func _part_on(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = at
	mi.material_override = mat
	parent.add_child(mi)


func _furthest_room() -> int:
	var best_i := 0
	var best := -1.0
	for i in _rects.size():
		var d := _center(i).distance_squared_to(_center(0))
		if d > best:
			best = d
			best_i = i
	return best_i


func _arm_flashlight() -> void:
	if _player == null:
		return
	var left = _player.get("battery")
	if not auto_torch:
		if left == null or float(left) < 20.0:
			_player.set("battery", 45.0)
		return
	_player.set("light_on", true)
	if left == null or float(left) < 100.0:
		_player.set("battery", 100.0)
	var cam := _player.get_node_or_null("Camera3D") as Node3D
	if cam == null:
		return
	var torch := cam.get_node_or_null("Torch") as SpotLight3D
	if torch:
		torch.shadow_enabled = false
		torch.spot_angle = 24.0
		torch.spot_range = 18.0
		torch.light_energy = 18.0


func _begin_dark() -> void:
	_clear_dart(true)
	_end_blink()
	_lock_flash = false
	_ghost_left = 0
	_ghost_room = -1
	_dark.clear()
	for i in _rects.size():
		_dark.append(i)
		_set_room(i, false)
	_dark_left = _rng.randf_range(9.0, 14.0)
	var here := _room_at(_player.global_position)
	var lair := _lair_room(here)
	var at := _center(lair)
	at.x += _rng.randf_range(-0.4, 0.4)
	at.z += _rng.randf_range(-0.4, 0.4)
	_spawn_eyes(at)
	_power(false)
	_arm_flashlight()
	objective = "Lights out. Keep the beam on it."
	var audio := get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("set_anger"):
		audio.call("set_anger", clampf(float(_kills) / 3.0, 0.0, 1.0))
	if _kills > 0:
		banner = "It came back faster. And closer."
		banner_t = 4.6
		if audio and audio.has_method("return_sting"):
			audio.call("return_sting")
	if audio and audio.has_method("cut"):
		audio.call("cut")
	startled.emit()


func _spawn_eyes(at: Vector3) -> void:
	if _entity and is_instance_valid(_entity):
		_entity.queue_free()
		_entity = null
	var pos := at
	pos.y = 0.02
	var room_i := _room_at(pos)
	if room_i == _exit_i or str(_rects[room_i].kind) == "exit":
		room_i = _lair_room(_room_at(_player.global_position))
		pos = _center(room_i)
	if room_i == _exit_i or str(_rects[room_i].kind) == "exit":
		for i in _rects.size():
			if i != _exit_i and str(_rects[i].kind) != "exit":
				room_i = i
				pos = _center(i)
				break
	var room: Dictionary = _rects[room_i]
	pos.x = clampf(pos.x, float(room.min_x) + 0.8, float(room.max_x) - 0.8)
	pos.z = clampf(pos.z, float(room.min_z) + 0.8, float(room.max_z) - 0.8)
	var quick := _rng.randf() < 0.35
	var body := CharacterBody3D.new()
	body.set_script(load("res://scripts/entity.gd"))
	add_child(body)
	body.global_position = pos
	body.setup(_player, self, quick, _kills)
	_entity = body


func _end_dark(restore: bool) -> void:
	if restore:
		for i in _rects.size():
			_set_room(i, true)
		_power(true)
		var audio := get_tree().get_first_node_in_group("audio")
		if audio and audio.has_method("set_anger"):
			audio.call("set_anger", 0.0)
		if _player and not won:
			var held = _player.get("keys")
			note_keys(int(held) if held != null else 0)
	_dark.clear()
	if _entity and is_instance_valid(_entity) and _entity.has_method("flee") and not bool(_entity.get("fleeing")) and not bool(_entity.get("_scaring")):
		_entity.call("flee")
		_leaving = true
	elif _entity and is_instance_valid(_entity) and bool(_entity.get("fleeing")):
		_leaving = true
	elif _entity and is_instance_valid(_entity) and not bool(_entity.get("_scaring")):
		_entity.queue_free()
		_entity = null


func _set_room(i: int, on: bool) -> void:
	_set_room_level(i, 1.0 if on else 0.0)


func _set_room_level(i: int, level: float) -> void:
	if i < 0 or i >= _rects.size():
		return
	var room: Dictionary = _rects[i]
	room["on"] = level > 0.5
	for entry in room.get("lights", []):
		var mat: StandardMaterial3D = entry.mesh
		var light: OmniLight3D = entry.light
		mat.emission_energy_multiplier = 0.28 * level
		light.light_energy = 0.55 * level


func _tick_flicker(delta: float) -> void:
	if _lock_flash or not _dark.is_empty() or (_dart and is_instance_valid(_dart)):
		return
	if _blink_left > 0:
		_blink_t -= delta
		if _blink_t <= 0.0:
			_blink_on = not _blink_on
			_set_room_level(_blink_room, 0.95 if _blink_on else 0.22)
			_blink_t = 0.09 if _blink_on else 0.045
			if _blink_on:
				_blink_left -= 1
				if _blink_left <= 0:
					_set_room_level(_blink_room, 1.0)
					_blink_room = -1
		return
	_flicker_in -= delta
	if _flicker_in > 0.0 or _rects.is_empty() or _player == null:
		return
	var pick := _room_at(_player.global_position)
	if _rng.randf() < 0.4:
		pick = _rng.randi() % _rects.size()
	_blink_room = pick
	_blink_left = _rng.randi_range(3, 5)
	_blink_on = false
	_blink_t = 0.04
	_set_room_level(pick, 0.22)
	_flicker_in = _rng.randf_range(5.5, 11.0)


func _tick_lock_flash(delta: float) -> void:
	if not _lock_flash or not _dark.is_empty():
		return
	_lock_flash_t -= delta
	if _lock_flash_t > 0.0:
		return
	_lock_flash_on = not _lock_flash_on
	_lock_flash_t = 0.04 if _lock_flash_on else 0.055
	var level := 1.0 if _lock_flash_on else 0.05
	for i in _rects.size():
		_set_room_level(i, level)


func _end_blink() -> void:
	if _blink_room >= 0:
		_set_room_level(_blink_room, 1.0)
	_blink_left = 0
	_blink_room = -1


func next_waypoint(from: Vector3, to: Vector3) -> Vector3:
	var a := _room_at(from)
	var b := _room_at(to)
	if a == b:
		return to
	var prev := {}
	var queue: Array[int] = [a]
	var seen := {a: true}
	var guard := 0
	while not queue.is_empty() and guard < 80:
		guard += 1
		var cur: int = int(queue.pop_front())
		if cur == b:
			break
		for n in _rects[cur].get("links", []):
			var j := int(n)
			if j < 0 or j >= _rects.size() or bool(seen.get(j, false)):
				continue
			seen[j] = true
			prev[j] = cur
			queue.append(j)
	if not bool(seen.get(b, false)):
		return to
	var step := b
	var hops := 0
	while int(prev.get(step, a)) != a and hops < 80:
		if not prev.has(step):
			break
		step = int(prev[step])
		hops += 1
	var near := _inside(a, step, 0.8)
	var far := _inside(step, a, 0.55)
	var portal := _portal(a, step)
	if from.distance_to(near) < 1.15 or from.distance_to(portal) + 0.15 < from.distance_to(near):
		return far
	return near


func _inside(room_i: int, other_i: int, pull: float) -> Vector3:
	var gate := _portal(room_i, other_i)
	var back := _center(room_i) - gate
	back.y = 0.0
	if back.length() > 0.2:
		gate += back.normalized() * pull
	gate.y = 0.02
	return gate


func _portal(i: int, j: int) -> Vector3:
	var a: Dictionary = _rects[i]
	var b: Dictionary = _rects[j]
	if absf(float(a.max_x) - float(b.min_x)) < 0.25 or absf(float(b.max_x) - float(a.min_x)) < 0.25:
		var along := float(a.max_x) if absf(float(a.max_x) - float(b.min_x)) < 0.25 else float(a.min_x)
		var z0 := maxf(float(a.min_z), float(b.min_z))
		var z1 := minf(float(a.max_z), float(b.max_z))
		return Vector3(along, 0.0, (z0 + z1) * 0.5)
	if absf(float(a.max_z) - float(b.min_z)) < 0.25 or absf(float(b.max_z) - float(a.min_z)) < 0.25:
		var alongz := float(a.max_z) if absf(float(a.max_z) - float(b.min_z)) < 0.25 else float(a.min_z)
		var x0 := maxf(float(a.min_x), float(b.min_x))
		var x1 := minf(float(a.max_x), float(b.max_x))
		return Vector3((x0 + x1) * 0.5, 0.0, alongz)
	return (_center(i) + _center(j)) * 0.5


func map_rects() -> Array:
	var out: Array = []
	for room in _rects:
		out.append({
			"min_x": float(room.min_x),
			"max_x": float(room.max_x),
			"min_z": float(room.min_z),
			"max_z": float(room.max_z),
			"kind": str(room.kind),
		})
	return out


func debug_layout() -> Dictionary:
	var rooms: Array = []
	var min_x := 1.0e9
	var max_x := -1.0e9
	var min_z := 1.0e9
	var max_z := -1.0e9
	for i in _rects.size():
		var room: Dictionary = _rects[i]
		var a := float(room.min_x)
		var b := float(room.max_x)
		var c := float(room.min_z)
		var d := float(room.max_z)
		min_x = minf(min_x, a)
		max_x = maxf(max_x, b)
		min_z = minf(min_z, c)
		max_z = maxf(max_z, d)
		rooms.append({
			"min_x": a, "max_x": b, "min_z": c, "max_z": d,
			"exit": i == _exit_i,
		})
	var who := Vector3.ZERO
	if _player:
		who = _player.global_position
	return {
		"rooms": rooms,
		"min_x": min_x, "max_x": max_x, "min_z": min_z, "max_z": max_z,
		"player": who,
	}


func map_threat() -> Vector3:
	if _entity and is_instance_valid(_entity):
		return (_entity as Node3D).global_position
	return Vector3(99999.0, 0.0, 99999.0)


func map_keys() -> Array:
	var out: Array = []
	for mark in _key_marks:
		var node: Object = mark.get("node")
		if node is Node3D and (node as Node3D).visible:
			out.append(mark.get("at"))
	return out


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
	mat.emission_energy_multiplier = 0.28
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
	light.light_energy = 0.55
	light.omni_range = 6.2
	light.omni_attenuation = 1.45
	light.shadow_enabled = false
	add_child(light)
	var house := _mat(Color(0.18, 0.17, 0.16), 0.45, 0.4)
	var cap := Vector3(0.08, 0.04, 0.26) if long_along_x else Vector3(0.26, 0.04, 0.08)
	_slab(at + (Vector3(-0.62, 0.03, 0) if long_along_x else Vector3(0, 0.03, -0.62)), cap, house, false)
	_slab(at + (Vector3(0.62, 0.03, 0) if long_along_x else Vector3(0, 0.03, 0.62)), cap, house, false)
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
	if kind == "exit":
		return Color(0.72, 0.9, 0.74)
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
	var radio := false
	for i in _rects.size():
		if i == _exit_i or str(_rects[i].kind) == "exit" or str(_rects[i].kind) == "key":
			continue
		var room: Dictionary = _rects[i]
		var kind := str(room.kind)
		var c := _center(i)
		if kind == "start":
			_place_note(c + Vector3(-2.2, 0.0, 1.2), "Three key rooms. Each holds one brass key. Hold each lock until it turns. The pistol is on the desk. More rounds are on the furniture.")
			_shelf(_wall_spot(room, 0.9), _inward_of(room, _wall_spot(room, 0.9)))
			continue
		if kind == "hall":
			_hall_pipes(room)
			_hall_clutter(room)
			continue
		var spots := _furnish_spots(room)
		if spots.is_empty():
			continue
		if not radio:
			_radio(spots[0])
			radio = true
			spots.remove_at(0)
		elif not told:
			_place_note(spots[0], "It stops in the light. It does not stop being there. When the lights return, it runs.")
			told = true
			spots.remove_at(0)
		var kinds := ["chair", "table", "shelf", "crate", "cabinet", "stool", "bench"]
		for spot in spots:
			var pick: String = kinds[_rng.randi() % kinds.size()]
			_furnish(pick, spot, room)


func _furnish_spots(room: Dictionary) -> Array:
	var out: Array = []
	var pts: Array[Vector3] = [
		Vector3(float(room.min_x) + 0.85, 0.0, float(room.min_z) + 0.85),
		Vector3(float(room.max_x) - 0.85, 0.0, float(room.min_z) + 0.85),
		Vector3(float(room.min_x) + 0.85, 0.0, float(room.max_z) - 0.85),
		Vector3(float(room.max_x) - 0.85, 0.0, float(room.max_z) - 0.85),
	]
	pts.shuffle()
	for p in pts:
		if _clear_of_doors(p, 1.35) and not _near_busy(p, 1.15):
			out.append(p)
			_busy.append(p)
		if out.size() >= 3:
			break
	return out


func _furnish(kind: String, at: Vector3, room: Dictionary) -> void:
	if kind == "chair":
		_chair(at)
	elif kind == "table":
		var top := _side_table(at)
		_surfaces.append(Vector3(at.x, top, at.z))
	elif kind == "shelf":
		var face := _inward_of(room, at)
		_shelf(at, face)
		_surfaces.append(Vector3(at.x, 0.97, at.z) + (-face) * 0.15)
	elif kind == "crate":
		_crate(at)
		_surfaces.append(at + Vector3(0.0, 0.56, 0.0))
	elif kind == "cabinet":
		_cabinet(at)
		_surfaces.append(at + Vector3(0.0, 1.08, 0.0))
	elif kind == "stool":
		_stool(at)
	else:
		_bench(at)
		_surfaces.append(at + Vector3(0.0, 0.49, 0.0))


func _inward_of(room: Dictionary, at: Vector3) -> Vector3:
	var c := _center_of(room)
	var d := c - at
	d.y = 0.0
	if d.length_squared() < 0.01:
		return Vector3(0, 0, 1)
	return d.normalized()


func _center_of(room: Dictionary) -> Vector3:
	return Vector3((float(room.min_x) + float(room.max_x)) * 0.5, 0.0, (float(room.min_z) + float(room.max_z)) * 0.5)


func _wall_spot(room: Dictionary, y: float) -> Vector3:
	var z := _avoid_door(true, float(room.min_x), _center_of(room).z, room)
	return Vector3(float(room.min_x) + 0.55, y, z)


func _hall_clutter(room: Dictionary) -> void:
	var sx := float(room.max_x) - float(room.min_x)
	var sz := float(room.max_z) - float(room.min_z)
	var along := float(room.min_x) + 2.4
	var limit := float(room.max_x) - 2.0
	var side := float(room.min_z) + 0.75
	var vertical_hall := sz > sx
	if vertical_hall:
		along = float(room.min_z) + 2.4
		limit = float(room.max_z) - 2.0
		side = float(room.min_x) + 0.75
	var guard := 0
	while along < limit and guard < 4:
		guard += 1
		var at := Vector3(along, 0.0, side) if not vertical_hall else Vector3(side, 0.0, along)
		if _clear_of_doors(at, 1.5) and not _near_busy(at, 1.4) and _rng.randf() < 0.7:
			if _rng.randf() < 0.45:
				_crate(at)
				_surfaces.append(at + Vector3(0.0, 0.56, 0.0))
			elif _rng.randf() < 0.5:
				_stool(at)
			else:
				_bench(at)
				_surfaces.append(at + Vector3(0.0, 0.49, 0.0))
			_busy.append(at)
		along += _rng.randf_range(3.2, 5.4)


func _nudge(room: Dictionary, corner: Vector3) -> Vector3:
	var c := Vector3((float(room.min_x) + float(room.max_x)) * 0.5, 0.0, (float(room.min_z) + float(room.max_z)) * 0.5)
	var away := (c - corner)
	away.y = 0.0
	if away.length_squared() < 0.01:
		return Vector3(0.4, 0.0, 0.0)
	return away.normalized() * 0.55


func _clear_corner(room: Dictionary) -> Variant:
	var inset := 1.15
	var pts: Array[Vector3] = [
		Vector3(float(room.min_x) + inset, 0.0, float(room.min_z) + inset),
		Vector3(float(room.max_x) - inset, 0.0, float(room.min_z) + inset),
		Vector3(float(room.min_x) + inset, 0.0, float(room.max_z) - inset),
		Vector3(float(room.max_x) - inset, 0.0, float(room.max_z) - inset),
	]
	for p in pts:
		if _clear_of_doors(p, 1.9) and not _near_busy(p, 1.6):
			return p
	return null


func _clear_of_doors(at: Vector3, margin: float) -> bool:
	for door in _doors:
		var p := Vector3(float(door.center), 0.0, float(door.along))
		if bool(door.vertical):
			p = Vector3(float(door.along), 0.0, float(door.center))
		if Vector2(at.x, at.z).distance_to(Vector2(p.x, p.z)) < margin:
			return false
	return true


func _hall_pipes(room: Dictionary) -> void:
	var cx := (float(room.min_x) + float(room.max_x)) * 0.5
	var cz := (float(room.min_z) + float(room.max_z)) * 0.5
	var sx := float(room.max_x) - float(room.min_x)
	var sz := float(room.max_z) - float(room.min_z)
	var mat := _mat(Color(0.42, 0.4, 0.38), 0.4, 0.7)
	var strap := _mat(Color(0.3, 0.28, 0.26), 0.5, 0.5)
	if sx > sz:
		_slab(Vector3(cx, 3.05, float(room.min_z) + 0.18), Vector3(maxf(sx - 1.2, 0.4), 0.06, 0.06), mat, false)
		_slab(Vector3(float(room.min_x) + 1.2, 3.12, float(room.min_z) + 0.18), Vector3(0.04, 0.12, 0.04), strap, false)
		_slab(Vector3(float(room.max_x) - 1.2, 3.12, float(room.min_z) + 0.18), Vector3(0.04, 0.12, 0.04), strap, false)
	else:
		_slab(Vector3(float(room.min_x) + 0.18, 3.05, cz), Vector3(0.06, 0.06, maxf(sz - 1.2, 0.4)), mat, false)
		_slab(Vector3(float(room.min_x) + 0.18, 3.12, float(room.min_z) + 1.2), Vector3(0.04, 0.12, 0.04), strap, false)
		_slab(Vector3(float(room.min_x) + 0.18, 3.12, float(room.max_z) - 1.2), Vector3(0.04, 0.12, 0.04), strap, false)


func _place_note(at: Vector3, text: String) -> void:
	var room_i := _room_at(at)
	var room: Dictionary = _rects[room_i]
	var px := clampf(at.x, float(room.min_x) + 0.4, float(room.max_x) - 0.4)
	var pz := clampf(at.z, float(room.min_z) + 0.4, float(room.max_z) - 0.4)
	var left := px - float(room.min_x)
	var right := float(room.max_x) - px
	var south := pz - float(room.min_z)
	var north := float(room.max_z) - pz
	var best := minf(left, minf(right, minf(south, north)))
	var pos := Vector3(px, 1.45, pz)
	var facing := Vector3.RIGHT
	var inset := 0.124
	if is_equal_approx(best, left):
		var tz := _avoid_door(true, float(room.min_x), pz, room)
		pos = Vector3(float(room.min_x) + inset, 1.45, tz)
		facing = Vector3.RIGHT
	elif is_equal_approx(best, right):
		var tz := _avoid_door(true, float(room.max_x), pz, room)
		pos = Vector3(float(room.max_x) - inset, 1.45, tz)
		facing = Vector3.LEFT
	elif is_equal_approx(best, south):
		var tx := _avoid_door(false, float(room.min_z), px, room)
		pos = Vector3(tx, 1.45, float(room.min_z) + inset)
		facing = Vector3(0, 0, 1)
	else:
		var tx := _avoid_door(false, float(room.max_z), px, room)
		pos = Vector3(tx, 1.45, float(room.max_z) - inset)
		facing = Vector3(0, 0, -1)
	var paper := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.42, 0.3, 0.012)
	paper.mesh = box
	paper.material_override = _mat(Color(0.9, 0.86, 0.74), 0.9, 0.0)
	paper.position = pos
	add_child(paper)
	_face_label(paper, facing)
	var tack := MeshInstance3D.new()
	var pin := BoxMesh.new()
	pin.size = Vector3(0.03, 0.03, 0.02)
	tack.mesh = pin
	tack.material_override = _mat(Color(0.15, 0.13, 0.12), 0.4, 0.3)
	tack.position = pos + Vector3(0.0, 0.12, 0.0) + facing * 0.01
	add_child(tack)
	var area := _use_area("note", "Read", pos + facing * 0.22, Vector3(0.46, 0.4, 0.36))
	area.set_meta("text", text)


func _avoid_door(vertical: bool, along: float, t: float, room: Dictionary) -> float:
	var shifted := t
	for door in _doors:
		if bool(door.vertical) != vertical:
			continue
		if absf(float(door.along) - along) > 0.25:
			continue
		var c: float = float(door.center)
		if absf(shifted - c) < DOOR_W * 0.5 + 0.45:
			shifted = c - DOOR_W * 0.5 - 0.5 if shifted < c else c + DOOR_W * 0.5 + 0.5
	if vertical:
		return clampf(shifted, float(room.min_z) + 0.45, float(room.max_z) - 0.45)
	return clampf(shifted, float(room.min_x) + 0.45, float(room.max_x) - 0.45)


func _face_label(node: Node3D, toward: Vector3) -> void:
	# Label3D glyphs face local +Z. Point that face at the reader.
	var facing := toward
	facing.y = 0.0
	if facing.length_squared() < 0.0001:
		facing = Vector3(0, 0, 1)
	facing = facing.normalized()
	var z_axis := facing
	var x_axis := Vector3.UP.cross(z_axis)
	if x_axis.length_squared() < 0.001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	node.basis = Basis(x_axis, y_axis, z_axis)
	if node is Label3D:
		(node as Label3D).set_draw_flag(Label3D.FLAG_DOUBLE_SIDED, false)


func _near_busy(at: Vector3, margin: float) -> bool:
	for p in _busy:
		if Vector2(at.x, at.z).distance_to(Vector2(p.x, p.z)) < margin:
			return true
	return false


func _side_table(at: Vector3) -> float:
	var wood := Color(0.4, 0.27, 0.15)
	var leg := Color(0.22, 0.15, 0.09)
	_prop_box(at + Vector3(0.0, 0.72, 0.0), Vector3(0.78, 0.045, 0.5), wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_prop_box(at + Vector3(sx * 0.32, 0.35, sz * 0.19), Vector3(0.045, 0.7, 0.045), leg)
	_slab(at + Vector3(0.0, 0.66, 0.22), Vector3(0.68, 0.05, 0.02), _mat(leg, 0.8, 0.04), false)
	_slab(at + Vector3(0.0, 0.52, 0.0), Vector3(0.52, 0.1, 0.36), _mat(Color(0.32, 0.2, 0.12), 0.75, 0.05), false)
	_slab(at + Vector3(0.0, 0.52, 0.16), Vector3(0.06, 0.02, 0.02), _mat(Color(0.55, 0.48, 0.32), 0.4, 0.6), false)
	return at.y + 0.743


func _scatter_ammo() -> void:
	if _surfaces.is_empty():
		return
	_surfaces.shuffle()
	var count := mini(7, _surfaces.size())
	if _surfaces.size() > 4:
		count = mini(6, int(float(_surfaces.size()) * 0.55))
		count = maxi(count, 4)
	for i in count:
		var spot: Vector3 = _surfaces[i]
		spot.x += _rng.randf_range(-0.05, 0.05)
		spot.z += _rng.randf_range(-0.04, 0.04)
		_place_ammo(spot)


func _place_ammo(surface: Vector3) -> void:
	var root := Node3D.new()
	root.position = surface + Vector3(0.0, 0.045, 0.0)
	add_child(root)
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.2, 0.09, 0.13)
	box.mesh = mesh
	box.material_override = _mat(Color(0.28, 0.33, 0.18), 0.55, 0.2)
	root.add_child(box)
	_part_on(root, Vector3(0.16, 0.012, 0.09), Vector3(0.0, 0.04, 0.0), _mat(Color(0.55, 0.5, 0.32), 0.45, 0.35))
	_part_on(root, Vector3(0.04, 0.05, 0.012), Vector3(0.0, 0.0, 0.06), _mat(Color(0.15, 0.16, 0.1), 0.6, 0.1))
	var area := _use_area("ammo", "Take the rounds", root.position, Vector3(0.4, 0.22, 0.36))
	area.set_meta("mesh", root)


func _desk(at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.position = at + Vector3(0.0, 0.38, 0.0)
	var wood := _mat(Color(0.42, 0.28, 0.16), 0.72, 0.05)
	var dark := _mat(Color(0.24, 0.16, 0.1), 0.8, 0.04)
	var metal := _mat(Color(0.55, 0.5, 0.4), 0.35, 0.7)
	_part_on(body, Vector3(1.46, 0.05, 0.7), Vector3(0.0, 0.345, 0.0), wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_part_on(body, Vector3(0.06, 0.72, 0.06), Vector3(sx * 0.64, -0.04, sz * 0.26), dark)
	_part_on(body, Vector3(1.2, 0.16, 0.5), Vector3(0.0, 0.16, 0.0), dark)
	_part_on(body, Vector3(0.08, 0.03, 0.02), Vector3(0.0, 0.16, 0.26), metal)
	_part_on(body, Vector3(1.3, 0.04, 0.04), Vector3(0.0, 0.28, 0.3), dark)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.46, 0.76, 0.7)
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return body


func _cup(surface: Vector3) -> void:
	var root := Node3D.new()
	root.position = surface
	add_child(root)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.038
	cyl.bottom_radius = 0.03
	cyl.height = 0.08
	mi.mesh = cyl
	mi.material_override = _mat(Color(0.78, 0.8, 0.82), 0.18, 0.65)
	mi.position = Vector3(0.0, 0.04, 0.0)
	root.add_child(mi)
	var handle := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.012
	ring.outer_radius = 0.022
	ring.rings = 8
	ring.ring_segments = 6
	handle.mesh = ring
	handle.rotation.z = PI * 0.5
	handle.position = Vector3(0.046, 0.045, 0.0)
	handle.material_override = _mat(Color(0.72, 0.74, 0.76), 0.22, 0.6)
	root.add_child(handle)


func _sheet(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.008, 0.28)
	mi.mesh = box
	mi.material_override = _mat(Color(0.9, 0.88, 0.8), 0.9, 0.0)
	mi.position = at
	add_child(mi)


func _clock(at: Vector3, facing: Vector3) -> void:
	var root := Node3D.new()
	root.position = at
	var z_axis := -facing.normalized()
	var x_axis := Vector3.UP.cross(z_axis)
	if x_axis.length_squared() < 0.001:
		x_axis = Vector3.RIGHT
	x_axis = x_axis.normalized()
	var y_axis := z_axis.cross(x_axis).normalized()
	root.basis = Basis(x_axis, y_axis, z_axis)
	add_child(root)
	var plate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.46, 0.46, 0.04)
	plate.mesh = box
	plate.material_override = _mat(Color(0.9, 0.86, 0.74), 0.35, 0.08)
	root.add_child(plate)
	for i in 12:
		var tick := MeshInstance3D.new()
		var mark := BoxMesh.new()
		var ang := float(i) / 12.0 * TAU
		mark.size = Vector3(0.012, 0.04 if i % 3 == 0 else 0.02, 0.008)
		tick.mesh = mark
		tick.position = Vector3(sin(ang) * 0.16, cos(ang) * 0.16, -0.03)
		tick.rotation.z = -ang
		tick.material_override = _mat(Color(0.12, 0.1, 0.08), 0.5, 0.2)
		root.add_child(tick)
	_clock_hand = Node3D.new()
	root.add_child(_clock_hand)
	var hand := MeshInstance3D.new()
	var needle := BoxMesh.new()
	needle.size = Vector3(0.012, 0.15, 0.008)
	hand.mesh = needle
	hand.position = Vector3(0.0, 0.06, -0.034)
	hand.material_override = _mat(Color(0.12, 0.1, 0.08), 0.45, 0.2)
	_clock_hand.add_child(hand)
	var hour := MeshInstance3D.new()
	var short := BoxMesh.new()
	short.size = Vector3(0.016, 0.09, 0.008)
	hour.mesh = short
	hour.position = Vector3(0.03, 0.02, -0.036)
	hour.rotation.z = -1.1
	hour.material_override = _mat(Color(0.2, 0.16, 0.12), 0.45, 0.2)
	root.add_child(hour)


func _radio(at: Vector3) -> void:
	var wood := Color(0.33, 0.22, 0.13)
	_prop_box(at + Vector3(0.0, 0.28, 0.0), Vector3(0.62, 0.56, 0.4), wood)
	var top := at.y + 0.56
	var set := Node3D.new()
	set.position = Vector3(at.x, top, at.z)
	add_child(set)
	var body_mat := _mat(Color(0.16, 0.15, 0.14), 0.45, 0.35)
	_part_on(set, Vector3(0.36, 0.16, 0.16), Vector3(0.0, 0.08, 0.0), body_mat)
	var speaker := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.045
	disc.bottom_radius = 0.045
	disc.height = 0.02
	speaker.mesh = disc
	speaker.rotation.x = PI * 0.5
	speaker.position = Vector3(-0.08, 0.08, -0.08)
	speaker.material_override = _mat(Color(0.08, 0.08, 0.08), 0.7, 0.1)
	set.add_child(speaker)
	var dial := MeshInstance3D.new()
	var knob := CylinderMesh.new()
	knob.top_radius = 0.018
	knob.bottom_radius = 0.018
	knob.height = 0.02
	dial.mesh = knob
	dial.rotation.x = PI * 0.5
	dial.position = Vector3(0.1, 0.09, -0.08)
	var dial_mat := _mat(Color(0.45, 0.16, 0.1), 0.4, 0.3)
	dial.material_override = dial_mat
	set.add_child(dial)
	var ant := MeshInstance3D.new()
	var rod := CylinderMesh.new()
	rod.top_radius = 0.004
	rod.bottom_radius = 0.004
	rod.height = 0.22
	ant.mesh = rod
	ant.position = Vector3(0.14, 0.27, 0.0)
	ant.rotation.z = -0.4
	ant.material_override = _mat(Color(0.6, 0.58, 0.52), 0.3, 0.8)
	set.add_child(ant)
	var audio := get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("attach_radio"):
		audio.call("attach_radio", set.global_position)


func _chair(at: Vector3) -> void:
	var wood := Color(0.36, 0.24, 0.14)
	var dark := Color(0.22, 0.14, 0.09)
	_prop_box(at + Vector3(0.0, 0.46, 0.0), Vector3(0.42, 0.04, 0.42), wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_prop_box(at + Vector3(sx * 0.16, 0.22, sz * 0.16), Vector3(0.04, 0.44, 0.04), dark)
	_prop_box(at + Vector3(-0.16, 0.74, 0.16), Vector3(0.04, 0.52, 0.04), dark)
	_prop_box(at + Vector3(0.16, 0.74, 0.16), Vector3(0.04, 0.52, 0.04), dark)
	_prop_box(at + Vector3(0.0, 0.86, 0.16), Vector3(0.32, 0.035, 0.025), wood)
	_prop_box(at + Vector3(0.0, 0.72, 0.16), Vector3(0.32, 0.035, 0.025), wood)
	_prop_box(at + Vector3(0.0, 0.6, 0.16), Vector3(0.32, 0.035, 0.025), wood)


func _bench(at: Vector3) -> void:
	var wood := Color(0.4, 0.28, 0.16)
	var dark := Color(0.26, 0.17, 0.1)
	_prop_box(at + Vector3(0.0, 0.46, 0.0), Vector3(1.2, 0.05, 0.36), wood)
	for sx in [-1.0, 1.0]:
		_prop_box(at + Vector3(sx * 0.5, 0.22, -0.12), Vector3(0.06, 0.44, 0.06), dark)
		_prop_box(at + Vector3(sx * 0.5, 0.22, 0.12), Vector3(0.06, 0.44, 0.06), dark)
	_prop_box(at + Vector3(0.0, 0.16, 0.0), Vector3(0.9, 0.04, 0.04), dark)


func _prop_box(at: Vector3, size: Vector3, color: Color) -> StaticBody3D:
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
	return body


func _shelf(at: Vector3, facing: Vector3) -> void:
	var back := -facing.normalized()
	var pos := Vector3(at.x, 0.0, at.z) + back * 0.15
	var wood := Color(0.34, 0.22, 0.13)
	_prop_box(pos + Vector3(0.0, 0.95, 0.0), Vector3(0.7, 0.04, 0.28), wood)
	_prop_box(pos + Vector3(0.0, 0.55, 0.0), Vector3(0.7, 0.04, 0.28), wood)
	_prop_box(pos + Vector3(0.0, 0.18, 0.0), Vector3(0.7, 0.04, 0.28), wood)
	_prop_box(pos + Vector3(-0.32, 0.55, 0.0), Vector3(0.04, 1.1, 0.26), Color(0.22, 0.14, 0.09))
	_prop_box(pos + Vector3(0.32, 0.55, 0.0), Vector3(0.04, 1.1, 0.26), Color(0.22, 0.14, 0.09))


func _crate(at: Vector3) -> void:
	_prop_box(at + Vector3(0.0, 0.28, 0.0), Vector3(0.55, 0.48, 0.48), Color(0.4, 0.27, 0.14))
	_slab(at + Vector3(0.0, 0.54, 0.0), Vector3(0.58, 0.04, 0.5), _mat(Color(0.32, 0.2, 0.11), 0.8, 0.04), false)


func _cabinet(at: Vector3) -> void:
	var wood := Color(0.3, 0.2, 0.12)
	_prop_box(at + Vector3(0.0, 0.55, 0.0), Vector3(0.72, 1.05, 0.38), wood)
	_slab(at + Vector3(0.0, 0.7, -0.2), Vector3(0.02, 0.7, 0.02), _mat(Color(0.55, 0.48, 0.28), 0.4, 0.5), false)


func _stool(at: Vector3) -> void:
	_prop_box(at + Vector3(0.0, 0.46, 0.0), Vector3(0.34, 0.05, 0.34), Color(0.36, 0.24, 0.14))
	_prop_box(at + Vector3(0.0, 0.22, 0.0), Vector3(0.06, 0.44, 0.06), Color(0.22, 0.14, 0.09))


func _pedestal(at: Vector3) -> void:
	_prop_box(at + Vector3(0.0, 0.28, 0.0), Vector3(0.5, 0.56, 0.5), Color(0.22, 0.2, 0.17))
	_prop_box(at + Vector3(0.0, 0.58, 0.0), Vector3(0.32, 0.05, 0.32), Color(0.72, 0.55, 0.22))


func _key_sign(room_i: int) -> void:
	var room: Dictionary = _rects[room_i]
	var z := _avoid_door(true, float(room.min_x), _center(room_i).z, room)
	var sign := Label3D.new()
	sign.text = "KEY"
	sign.font_size = 92
	sign.modulate = Color(0.95, 0.78, 0.32)
	sign.position = Vector3(float(room.min_x) + 0.13, 1.55, z)
	sign.outline_size = 8
	sign.set_draw_flag(Label3D.FLAG_SHADED, true)
	add_child(sign)
	_face_label(sign, Vector3.RIGHT)


func _mount_clock(room_i: int) -> void:
	var room: Dictionary = _rects[room_i]
	var z := _avoid_door(true, float(room.min_x), _center(room_i).z, room)
	var at := Vector3(float(room.min_x) + 0.122, 1.65, z)
	_clock(at, Vector3.RIGHT)


func _lock_visual() -> Node3D:
	var root := Node3D.new()
	var brass := _mat(Color(0.72, 0.55, 0.24), 0.32, 0.78)
	var iron := _mat(Color(0.16, 0.15, 0.14), 0.4, 0.62)
	var dark := _mat(Color(0.02, 0.02, 0.02), 0.5, 0.1)
	var plate := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.09
	disc.bottom_radius = 0.09
	disc.height = 0.02
	plate.mesh = disc
	plate.rotation.x = PI * 0.5
	plate.position = Vector3(0.0, 0.0, 0.01)
	plate.material_override = brass
	root.add_child(plate)
	var body := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.042
	cyl.bottom_radius = 0.048
	cyl.height = 0.055
	body.mesh = cyl
	body.rotation.x = PI * 0.5
	body.position = Vector3(0.0, 0.0, 0.04)
	body.material_override = iron
	root.add_child(body)
	var hole := MeshInstance3D.new()
	hole.name = "Hole"
	var hc := CylinderMesh.new()
	hc.top_radius = 0.012
	hc.bottom_radius = 0.012
	hc.height = 0.02
	hole.mesh = hc
	hole.rotation.x = PI * 0.5
	hole.position = Vector3(0.0, 0.012, 0.068)
	hole.material_override = dark
	root.add_child(hole)
	_part_on(root, Vector3(0.01, 0.032, 0.012), Vector3(0.0, -0.018, 0.068), dark)
	var shackle := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.026
	tor.outer_radius = 0.042
	tor.rings = 8
	tor.ring_segments = 8
	shackle.mesh = tor
	shackle.rotation.x = PI * 0.5
	shackle.position = Vector3(0.0, 0.072, 0.03)
	shackle.material_override = brass
	root.add_child(shackle)
	return root


func _paint_lock(node: Node, mat: Material) -> void:
	if node is MeshInstance3D and node.name != "Hole":
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_paint_lock(child, mat)


func flee_point(from: Vector3) -> Vector3:
	var origin := from
	var push := Vector3(1, 0, 0)
	var player_room := -1
	if _player:
		origin = _player.global_position
		player_room = _room_at(origin)
		push = from - origin
		push.y = 0.0
		if push.length() < 0.25:
			push = Vector3(1, 0, 0)
		else:
			push = push.normalized()
	var best := from + push * 6.0
	var best_score := -1.0e9
	for i in _rects.size():
		if i == _exit_i or i == player_room or str(_rects[i].kind) == "exit":
			continue
		var center := _center(i)
		var dir := center - from
		dir.y = 0.0
		if dir.length() < 0.4:
			continue
		var score := dir.normalized().dot(push) * 3.0 + minf(dir.length(), 18.0) * 0.04
		var closest := _segment_closest(from, center, origin)
		if closest.distance_to(origin) < 2.5:
			score -= 6.0
		if score > best_score:
			best_score = score
			best = center
	var step := next_waypoint(from, best)
	var to_step := step - from
	var to_player := origin - from
	to_step.y = 0.0
	to_player.y = 0.0
	if to_player.length() < 5.0 and to_step.length() > 0.2 and to_step.normalized().dot(to_player.normalized()) > 0.35:
		return from + push * 6.0
	return step


func _segment_closest(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	ab.y = 0.0
	var denom := ab.length_squared()
	if denom < 0.001:
		return a
	var t := clampf((p - a).dot(ab) / denom, 0.0, 1.0)
	return a + ab * t


func _lair_room(here: int) -> int:
	var max_hops := 3
	if _kills >= 2:
		max_hops = 1
	elif _kills == 1:
		max_hops = 2
	var want_far := _kills <= 0
	var best := -1
	var best_d := -1.0 if want_far else 1.0e12
	var queue: Array[int] = [here]
	var dist := {here: 0}
	var qi := 0
	while qi < queue.size():
		var cur: int = queue[qi]
		qi += 1
		var hops := int(dist[cur])
		if hops > 0 and hops <= max_hops and cur != _exit_i and str(_rects[cur].kind) != "exit":
			var d := _center(cur).distance_squared_to(_player.global_position)
			var better := d > best_d if want_far else d < best_d
			if better:
				best_d = d
				best = cur
		if hops >= max_hops:
			continue
		for n in _rects[cur].get("links", []):
			var j := int(n)
			if dist.has(j) or j == _exit_i or str(_rects[j].kind) == "exit":
				continue
			dist[j] = hops + 1
			queue.append(j)
	if best >= 0:
		return best
	for i in _rects.size():
		if i != here and i != _exit_i and str(_rects[i].kind) != "exit":
			return i
	return here


func _tick_darts(delta: float) -> void:
	if _dart and is_instance_valid(_dart):
		_dart_t += delta
		_dart_step -= delta
		var u := clampf(_dart_t / _dart_dur, 0.0, 1.0)
		_dart.global_position = _dart_a.lerp(_dart_b, u)
		var dir := _dart_b - _dart_a
		dir.y = 0.0
		if dir.length() > 0.05:
			_dart.look_at(_dart.global_position + dir.normalized(), Vector3.UP)
		var swing := sin(_dart_t * 16.0)
		if _dart_lleg:
			_dart_lleg.rotation.x = swing * 0.9
		if _dart_rleg:
			_dart_rleg.rotation.x = -swing * 0.9
		var pulse := 0.28 + absf(sin(_dart_t * 22.0)) * 0.72
		for room_i in _dart_rooms:
			_set_room_level(room_i, pulse)
		if _dart_step <= 0.0:
			_dart_step = 0.2
			var audio := get_tree().get_first_node_in_group("audio")
			if audio and audio.has_method("monster_step"):
				audio.call("monster_step", _dart.global_position, true)
		if u >= 1.0:
			_clear_dart(true)
			_dart_in = _rng.randf_range(14.0, 26.0)
		return
	if _ghost_left > 0:
		_ghost_t -= delta
		if _ghost_room >= 0 and _dark.is_empty():
			_set_room_level(_ghost_room, 0.45 + absf(sin(_ghost_t * 18.0)) * 0.4)
		if _ghost_t <= 0.0:
			_ghost_t = 0.22
			var audio := get_tree().get_first_node_in_group("audio")
			if audio and audio.has_method("monster_step"):
				audio.call("monster_step", _ghost_at, true)
			_ghost_left -= 1
			if _ghost_left <= 0:
				if _ghost_room >= 0 and _dark.is_empty():
					_set_room_level(_ghost_room, 1.0)
				_ghost_room = -1
				_dart_in = _rng.randf_range(9.0, 16.0)
		return
	_dart_in -= delta
	if _dart_in > 0.0:
		return
	var want_ghost := _rng.randf() < 0.55
	if want_ghost:
		if _try_ghost():
			return
		if _try_dart():
			return
	else:
		if _try_dart():
			return
		if _try_ghost():
			return
	_dart_in = _rng.randf_range(4.0, 7.5)


func _clear_dart(restore: bool) -> void:
	if restore:
		for room_i in _dart_rooms:
			if _dark.is_empty():
				_set_room_level(room_i, 1.0)
	_dart_rooms.clear()
	if _dart and is_instance_valid(_dart):
		_dart.queue_free()
	_dart = null
	_dart_lleg = null
	_dart_rleg = null



func _try_ghost() -> bool:
	if _player == null:
		return false
	var cam := _player.get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return false
	var eye: Vector3 = cam.global_position
	var aim := -cam.global_basis.z
	aim.y = 0.0
	if aim.length_squared() < 0.001:
		return false
	aim = aim.normalized()
	var best_score := -1.0
	var best := {}
	for door in _doors:
		var vertical := bool(door.get("vertical", false))
		var along := float(door.along)
		var center := float(door.center)
		var portal := Vector3(along, 0.0, center) if vertical else Vector3(center, 0.0, along)
		if _exit_door and portal.distance_to(_exit_door.global_position) < 2.2:
			continue
		var flat := portal - eye
		flat.y = 0.0
		var dist := flat.length()
		if dist < 3.4 or dist > 13.5:
			continue
		var dir := flat / dist
		var facing := aim.dot(dir)
		if facing > 0.62:
			continue
		var score := (1.0 - maxf(facing, 0.0)) * 1.4 + (1.0 - dist / 13.5)
		if score > best_score:
			best_score = score
			best = {"vertical": vertical, "along": along, "portal": portal}
	if best.is_empty():
		return false
	var vertical: bool = best.vertical
	var along: float = best.along
	var portal: Vector3 = best.portal
	var into := Vector3.ZERO
	if vertical:
		into = Vector3(-1.0, 0.0, 0.0) if eye.x < along else Vector3(1.0, 0.0, 0.0)
	else:
		into = Vector3(0.0, 0.0, -1.0) if eye.z < along else Vector3(0.0, 0.0, 1.0)
	var far := portal - into * _rng.randf_range(1.6, 2.6)
	var far_i := _room_at(far)
	far = _clamp_room(far, far_i, 0.55)
	_ghost_at = far + Vector3(0.0, 0.15, 0.0)
	_ghost_left = _rng.randi_range(5, 7)
	_ghost_t = 0.0
	_ghost_room = far_i if far_i != _room_at(eye) else -1
	return true


func _try_dart() -> bool:
	if _player == null:
		return false
	var cam := _player.get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return false
	var eye: Vector3 = cam.global_position
	var aim := -cam.global_basis.z
	aim.y = 0.0
	if aim.length_squared() < 0.001:
		return false
	aim = aim.normalized()
	var best_score := -1.0
	var best := {}
	var space := get_world_3d().direct_space_state
	for door in _doors:
		var vertical := bool(door.get("vertical", false))
		var along := float(door.along)
		var center := float(door.center)
		var portal := Vector3(along, 0.0, center) if vertical else Vector3(center, 0.0, along)
		if _exit_door and portal.distance_to(_exit_door.global_position) < 2.2:
			continue
		var flat := portal - eye
		flat.y = 0.0
		var dist := flat.length()
		if dist < 2.6 or dist > 11.0:
			continue
		var dir := flat / dist
		var facing := aim.dot(dir)
		if facing < 0.2:
			continue
		var query := PhysicsRayQueryParameters3D.create(eye, portal + Vector3(0.0, 1.35, 0.0))
		query.collision_mask = 1
		query.exclude = [_player.get_rid()]
		if not space.intersect_ray(query).is_empty():
			continue
		var score := facing * 2.0 + (1.0 - dist / 11.0)
		if score > best_score:
			best_score = score
			best = {"vertical": vertical, "along": along, "center": center, "portal": portal}
	if best.is_empty():
		return false
	var vertical: bool = best.vertical
	var along: float = best.along
	var center: float = best.center
	var portal: Vector3 = best.portal
	var into := Vector3.ZERO
	if vertical:
		into = Vector3(-1.0, 0.0, 0.0) if eye.x < along else Vector3(1.0, 0.0, 0.0)
	else:
		into = Vector3(0.0, 0.0, -1.0) if eye.z < along else Vector3(0.0, 0.0, 1.0)
	var side := Vector3(-into.z, 0.0, into.x)
	var side_sign := 1.0 if _rng.randf() < 0.5 else -1.0
	var far_i := _room_at(portal - into * 1.5)
	var near_i := _room_at(portal + into * 1.3)
	if far_i == near_i:
		return false
	var a := portal - into * _rng.randf_range(2.0, 3.1) + side * side_sign * _rng.randf_range(0.3, 1.3)
	var b := portal + into * _rng.randf_range(3.4, 5.4) - side * side_sign * _rng.randf_range(1.0, 2.4)
	a = _clamp_room(a, far_i, 0.55)
	b = _clamp_room(b, near_i, 0.7)
	var travel := b - a
	if absf(travel.dot(into)) < 2.3:
		return false
	var player_flat := Vector3(eye.x, 0.0, eye.z)
	var closest := _segment_closest(a, b, player_flat)
	if closest.distance_to(player_flat) < 2.15:
		b += side * side_sign * 1.6
		b = _clamp_room(b, near_i, 0.7)
		closest = _segment_closest(a, b, player_flat)
		if closest.distance_to(player_flat) < 1.7:
			return false
	_end_blink()
	_dart = _make_wisp()
	add_child(_dart)
	_dart.global_position = a
	_dart_a = a
	_dart_b = b
	_dart_t = 0.0
	_dart_dur = clampf(a.distance_to(b) / 6.0, 0.7, 1.35)
	_dart_step = 0.0
	_dart_lleg = _dart.get_node_or_null("LegL") as Node3D
	_dart_rleg = _dart.get_node_or_null("LegR") as Node3D
	_dart_rooms = [far_i, near_i]
	return true


func _clamp_room(p: Vector3, i: int, margin: float) -> Vector3:
	if i < 0 or i >= _rects.size():
		return Vector3(p.x, 0.0, p.z)
	var room: Dictionary = _rects[i]
	return Vector3(
		clampf(p.x, float(room.min_x) + margin, float(room.max_x) - margin),
		0.0,
		clampf(p.z, float(room.min_z) + margin, float(room.max_z) - margin)
	)


func _make_wisp() -> Node3D:
	var root := Node3D.new()
	root.name = "Dart"
	var skin := _mat(Color(0.012, 0.011, 0.012), 0.55, 0.0)
	var bone := _mat(Color(0.004, 0.004, 0.005), 0.4, 0.0)
	var lleg := Node3D.new()
	lleg.name = "LegL"
	lleg.position = Vector3(-0.06, 1.45, 0.0)
	root.add_child(lleg)
	_wisp_cap(lleg, 0.035, 0.7, Vector3(0.0, -0.35, 0.0), skin)
	_wisp_cap(lleg, 0.02, 0.68, Vector3(0.0, -1.02, 0.02), bone)
	var rleg := Node3D.new()
	rleg.name = "LegR"
	rleg.position = Vector3(0.07, 1.42, 0.0)
	root.add_child(rleg)
	_wisp_cap(rleg, 0.032, 0.72, Vector3(0.0, -0.36, 0.0), bone)
	_wisp_cap(rleg, 0.018, 0.66, Vector3(0.0, -1.04, 0.0), skin)
	_wisp_cap(root, 0.07, 0.5, Vector3(0.0, 1.55, 0.02), skin)
	_wisp_cap(root, 0.04, 0.28, Vector3(0.0, 1.9, 0.04), bone)
	_wisp_cap(root, 0.02, 0.85, Vector3(-0.12, 1.35, 0.02), skin)
	_wisp_cap(root, 0.016, 0.95, Vector3(-0.14, 0.55, 0.04), bone)
	_wisp_cap(root, 0.018, 0.9, Vector3(0.12, 1.32, 0.0), skin)
	_wisp_cap(root, 0.014, 1.0, Vector3(0.14, 0.48, 0.02), bone)
	var head := MeshInstance3D.new()
	var skull := SphereMesh.new()
	skull.radius = 0.13
	skull.height = 0.3
	head.mesh = skull
	head.position = Vector3(0.02, 2.2, 0.05)
	head.material_override = skin
	root.add_child(head)
	_wisp_eye(root, Vector3(-0.04, 2.22, -0.06))
	_wisp_eye(root, Vector3(0.05, 2.21, -0.055))
	return root


func _wisp_cap(parent: Node3D, radius: float, height: float, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = maxf(height, radius * 2.0 + 0.001)
	mi.mesh = cap
	mi.position = at
	mi.material_override = mat
	parent.add_child(mi)


func _wisp_eye(parent: Node3D, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.016
	sphere.height = 0.032
	mi.mesh = sphere
	mi.position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.9, 0.55)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.82, 0.35)
	mat.emission_energy_multiplier = 6.0
	mi.material_override = mat
	parent.add_child(mi)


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
