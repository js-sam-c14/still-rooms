extends CharacterBody3D
## Hunts until the beam holds it. Runs when the lights return or the shots land.

var hp := 3
var dead := false
var fleeing := false
var speed := 1.72
var fast := false
var _player = null
var _world: Node
var _eyes: Array[MeshInstance3D] = []
var _rig: Node3D
var _torso: Node3D
var _lleg: Node3D
var _rleg: Node3D
var _lknee: Node3D
var _rknee: Node3D
var _larm: Node3D
var _rarm: Node3D
var _head: Node3D
var _jaw: Node3D
var _scaring := false
var _lunged := false
var _phase := 0.0
var _frozen := false
var _was_frozen := false
var _step := 0
var _stuck := 0.0
var _bias := 0.0
var _flee_t := 0.0
var _fled := false
const EYE_Y := 2.2


func setup(who: Node3D, world: Node, is_fast: bool = false) -> void:
	fast = is_fast
	_player = who
	_world = world
	collision_layer = 1
	collision_mask = 1
	safe_margin = 0.05
	floor_snap_length = 0.25
	var shape := CapsuleShape3D.new()
	shape.radius = 0.22
	shape.height = 2.25
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 1.12
	add_child(col)
	_rig = Node3D.new()
	add_child(_rig)
	var skin := _mat(Color(0.012, 0.011, 0.013), 0.34, 0.06)
	var deep := _mat(Color(0.003, 0.003, 0.004), 0.62, 0.0)
	var wet := _mat(Color(0.045, 0.042, 0.046), 0.16, 0.14)
	_lleg = _limb_cap(_rig, 0.11, 0.56, Vector3(-0.13, 1.18, 0.02), skin)
	_rleg = _limb_cap(_rig, 0.105, 0.58, Vector3(0.14, 1.16, 0.0), deep)
	_lknee = _limb_cap(_lleg, 0.078, 0.56, Vector3(0.0, -0.54, 0.03), skin)
	_rknee = _limb_cap(_rleg, 0.074, 0.56, Vector3(0.0, -0.56, 0.02), deep)
	_sphere(_lknee, 0.09, Vector3(0.0, 0.02, 0.0), wet)
	_sphere(_rknee, 0.086, Vector3(0.0, 0.02, 0.0), wet)
	_cap(_lknee, 0.055, 0.16, Vector3(0.0, -0.56, -0.08), deep)
	_cap(_rknee, 0.052, 0.16, Vector3(0.02, -0.54, -0.07), deep)
	_torso = Node3D.new()
	_torso.position = Vector3(0.0, 1.16, 0.05)
	_torso.rotation.x = -0.32
	_rig.add_child(_torso)
	_sphere(_torso, 0.24, Vector3(0.0, 0.02, 0.04), deep)
	_sphere(_torso, 0.2, Vector3(0.0, 0.26, 0.02), skin)
	_sphere(_torso, 0.16, Vector3(0.0, 0.46, 0.0), skin)
	_sphere(_torso, 0.12, Vector3(-0.24, 0.48, 0.0), wet)
	_sphere(_torso, 0.12, Vector3(0.24, 0.46, 0.02), wet)
	_sphere(_torso, 0.07, Vector3(-0.1, 0.18, 0.16), wet)
	_sphere(_torso, 0.065, Vector3(0.1, 0.16, 0.15), wet)
	_sphere(_torso, 0.055, Vector3(-0.08, 0.32, 0.16), deep)
	_sphere(_torso, 0.05, Vector3(0.08, 0.3, 0.15), deep)
	_cap(_torso, 0.05, 0.26, Vector3(0.0, 0.62, 0.08), deep)
	_larm = _limb_cap(_torso, 0.075, 0.7, Vector3(-0.3, 0.44, 0.02), skin)
	_rarm = _limb_cap(_torso, 0.07, 0.76, Vector3(0.28, 0.42, 0.04), deep)
	var lfore := _limb_cap(_larm, 0.052, 0.68, Vector3(0.02, -0.68, 0.04), skin)
	var rfore := _limb_cap(_rarm, 0.048, 0.72, Vector3(-0.02, -0.74, 0.03), deep)
	_sphere(_larm, 0.07, Vector3(0.0, -0.66, 0.0), wet)
	_sphere(_rarm, 0.066, Vector3(0.0, -0.72, 0.0), wet)
	_hand(lfore, -1.0, -0.66, skin, deep)
	_hand(rfore, 1.0, -0.7, skin, deep)
	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.84, 0.1)
	_torso.add_child(_head)
	_sphere(_head, 0.115, Vector3(0.0, 0.08, 0.0), skin)
	_sphere(_head, 0.09, Vector3(0.0, 0.18, -0.02), deep)
	_cap(_head, 0.07, 0.22, Vector3(0.0, 0.02, -0.05), deep)
	_sphere(_head, 0.035, Vector3(-0.06, 0.04, -0.04), deep)
	_sphere(_head, 0.035, Vector3(0.06, 0.04, -0.04), deep)
	_eye(_head, Vector3(-0.038, 0.05, -0.1))
	_eye(_head, Vector3(0.04, 0.048, -0.102))
	_jaw = Node3D.new()
	_jaw.position = Vector3(0.0, -0.02, -0.04)
	_head.add_child(_jaw)
	_cap(_jaw, 0.055, 0.12, Vector3(0.0, -0.05, -0.04), skin)
	_part(_jaw, Vector3(0.07, 0.012, 0.03), Vector3(0.0, -0.02, -0.07), deep)
	_part(_jaw, Vector3(0.05, 0.02, 0.015), Vector3(0.0, 0.0, -0.08), wet)
	if fast:
		speed = 1.9


func _physics_process(delta: float) -> void:
	if _scaring:
		_scare_pose(delta)
		return
	if fleeing:
		_run_away(delta)
		return
	if dead or _player == null:
		return
	var player_pos: Vector3 = _player.global_position
	var goal := player_pos
	if _world and _world.has_method("next_waypoint"):
		var stepped = _world.call("next_waypoint", global_position, player_pos)
		if stepped is Vector3:
			goal = stepped
	var to: Vector3 = goal - global_position
	to.y = 0.0
	var dist := Vector2(player_pos.x - global_position.x, player_pos.z - global_position.z).length()
	_frozen = _caught_in_beam()
	if _frozen and not _was_frozen:
		var audio := get_tree().get_first_node_in_group("audio")
		if audio and audio.has_method("freeze_hiss"):
			audio.call("freeze_hiss")
	_was_frozen = _frozen
	if dist < 1.2 and not _frozen and _clear_to_player():
		_catch()
		return
	var dir: Vector3 = to / maxf(to.length(), 0.001)
	if _bias != 0.0:
		dir = (dir + Vector3(-dir.z, 0.0, dir.x) * _bias).normalized()
	if is_inside_tree() and absf(dir.x) + absf(dir.z) > 0.01:
		look_at(global_position + Vector3(dir.x, 0.0, dir.z), Vector3.UP)
	if _frozen:
		velocity.x = 0.0
		velocity.z = 0.0
		_stuck = 0.0
	else:
		var pace := speed * (1.18 if dist < 5.0 else 1.0)
		velocity.x = dir.x * pace
		velocity.z = dir.z * pace
	velocity.y -= 16.0 * delta
	var before := Vector2(global_position.x, global_position.z)
	move_and_slide()
	var moved := before.distance_to(Vector2(global_position.x, global_position.z))
	if not _frozen and to.length() > 0.8 and moved < 0.012:
		_stuck += delta
		if _stuck > 0.35:
			_bias = 1.0 if _bias <= 0.0 else -1.0
			_stuck = 0.0
	else:
		_stuck = 0.0
		_bias = lerpf(_bias, 0.0, 1.0 - exp(-3.0 * delta))
	_animate(delta, dist)
	var audio := get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("threat"):
		audio.call("threat", dist)
	_pulse_eyes(dist < 5.0)


func flee() -> void:
	if fleeing or _fled or _scaring:
		return
	fleeing = true
	dead = true
	_frozen = false
	_flee_t = 0.0


func _run_away(delta: float) -> void:
	_flee_t += delta
	var dest := global_position + Vector3(0, 0, 4)
	if _player:
		var away: Vector3 = global_position - _player.global_position
		away.y = 0.0
		if away.length() < 0.2:
			away = Vector3(1, 0, 0)
		dest = global_position + away.normalized() * 8.0
	if _world and _world.has_method("flee_point"):
		var stepped = _world.call("flee_point", global_position)
		if stepped is Vector3:
			dest = stepped
	var to: Vector3 = dest - global_position
	to.y = 0.0
	var dir: Vector3 = to / maxf(to.length(), 0.001)
	if _bias != 0.0:
		dir = (dir + Vector3(-dir.z, 0.0, dir.x) * _bias).normalized()
	if absf(dir.x) + absf(dir.z) > 0.01:
		look_at(global_position + Vector3(dir.x, 0.0, dir.z), Vector3.UP)
	velocity.x = dir.x * 8.4
	velocity.z = dir.z * 8.4
	velocity.y -= 16.0 * delta
	var before := Vector2(global_position.x, global_position.z)
	move_and_slide()
	var moved := before.distance_to(Vector2(global_position.x, global_position.z))
	if to.length() > 1.2 and moved < 0.02:
		_stuck += delta
		if _stuck > 0.25:
			_bias = 1.0 if _bias <= 0.0 else -1.0
			_stuck = 0.0
	else:
		_stuck = 0.0
		_bias = lerpf(_bias, 0.0, 1.0 - exp(-4.0 * delta))
	_animate(delta, 1.0)
	_pulse_eyes(true)
	if (_flee_t > 1.25 and to.length() < 1.1) or _flee_t > 4.0:
		_finish_flee()


func _finish_flee() -> void:
	if _fled:
		return
	_fled = true
	if _world and is_instance_valid(_world) and _world.has_method("entity_departed"):
		_world.call("entity_departed")
	queue_free()


func _pulse_eyes(hot: bool) -> void:
	var pulse := 0.7 + sin(Time.get_ticks_msec() * (0.02 if _frozen else 0.01)) * 0.3
	for eye in _eyes:
		var mat := eye.material_override as StandardMaterial3D
		if mat:
			mat.emission_energy_multiplier = (8.0 if _frozen or hot else 3.4) + pulse * 2.4
		eye.scale = Vector3.ONE * (1.35 if _frozen else 1.0)


func _scare_pose(delta: float) -> void:
	if _player == null:
		return
	if not _lunged:
		_lunged = true
		var origin: Vector3 = _player.global_position
		var flat := global_position - origin
		flat.y = 0.0
		if flat.length() < 0.05:
			flat = Vector3(0.0, 0.0, 0.95)
		else:
			flat = flat.normalized() * 0.95
		global_position = Vector3(origin.x + flat.x, global_position.y, origin.z + flat.z)
		look_at(global_position + flat.normalized(), Vector3.UP)
	var cam := _player.get_node_or_null("Camera3D") as Node3D
	var aim: Vector3 = _player.global_position + Vector3(0.0, 1.45, 0.0)
	if cam:
		aim = cam.global_position
	var to_cam := aim - global_position
	to_cam.y = 0.0
	if to_cam.length() > 0.05:
		look_at(global_position + to_cam.normalized(), Vector3.UP)
	velocity = Vector3(0.0, -4.0, 0.0)
	move_and_slide()
	var blend := 1.0 - exp(-14.0 * delta)
	if _torso:
		_torso.rotation.x = lerpf(_torso.rotation.x, -0.78, blend)
	if _head:
		_head.rotation.x = lerpf(_head.rotation.x, 0.22, blend)
		_head.rotation.z = sin(Time.get_ticks_msec() * 0.05) * 0.16
	if _larm:
		_larm.rotation.x = lerpf(_larm.rotation.x, -1.55, blend)
		_larm.rotation.z = lerpf(_larm.rotation.z, 0.55, blend)
	if _rarm:
		_rarm.rotation.x = lerpf(_rarm.rotation.x, -1.55, blend)
		_rarm.rotation.z = lerpf(_rarm.rotation.z, -0.5, blend)
	if _jaw:
		_jaw.rotation.x = lerpf(_jaw.rotation.x, 0.55, blend)
	for eye in _eyes:
		eye.scale = Vector3.ONE * 1.7
		var mat := eye.material_override as StandardMaterial3D
		if mat:
			mat.emission_energy_multiplier = 14.0


func face_point() -> Vector3:
	if _head and is_instance_valid(_head):
		return _head.to_global(Vector3(0.0, 0.05, -0.08))
	return global_position + Vector3(0.0, EYE_Y, 0.0)


func _animate(delta: float, dist: float) -> void:
	var lean := -0.2
	var rate_boost := 1.7 if fleeing else 1.0
	if _frozen and not fleeing:
		lean = 0.18
		_lleg.rotation.x = lerpf(_lleg.rotation.x, 0.08, 1.0 - exp(-10.0 * delta))
		_rleg.rotation.x = lerpf(_rleg.rotation.x, -0.08, 1.0 - exp(-10.0 * delta))
		_larm.rotation.x = lerpf(_larm.rotation.x, -1.05, 1.0 - exp(-8.0 * delta))
		_rarm.rotation.x = lerpf(_rarm.rotation.x, -1.05, 1.0 - exp(-8.0 * delta))
		_larm.rotation.z = lerpf(_larm.rotation.z, 0.28, 1.0 - exp(-8.0 * delta))
		_rarm.rotation.z = lerpf(_rarm.rotation.z, -0.28, 1.0 - exp(-8.0 * delta))
		_head.rotation.z = sin(Time.get_ticks_msec() * 0.03) * 0.08
		_head.rotation.x = lerpf(_head.rotation.x, -0.12, 1.0 - exp(-8.0 * delta))
		_rig.position.y = sin(Time.get_ticks_msec() * 0.02) * 0.01
	else:
		_larm.rotation.z = lerpf(_larm.rotation.z, 0.12, 1.0 - exp(-8.0 * delta))
		_rarm.rotation.z = lerpf(_rarm.rotation.z, -0.1, 1.0 - exp(-8.0 * delta))
		var chasing := dist < 4.2 or fleeing
		lean = -0.42 if chasing else -0.2
		var rate := (11.0 if fleeing else (8.4 if chasing else 5.2)) * rate_boost
		var before := _phase
		_phase += delta * rate
		if int(floor(before)) != int(floor(_phase)):
			var audio := get_tree().get_first_node_in_group("audio")
			if audio and audio.has_method("scuff_at"):
				audio.call("scuff_at", global_position)
			_step += 1
		var swing := sin(_phase)
		var leg := 0.7 if fleeing else 0.5
		_lleg.rotation.x = swing * leg
		_rleg.rotation.x = -swing * leg
		if _lknee:
			_lknee.rotation.x = maxf(-swing, 0.0) * 1.05
		if _rknee:
			_rknee.rotation.x = maxf(swing, 0.0) * 1.05
		_larm.rotation.x = -swing * (0.55 if fleeing else 0.32)
		_rarm.rotation.x = swing * (0.55 if fleeing else 0.32)
		_head.rotation.z = sin(_phase * 0.5) * 0.06
		_head.rotation.x = lerpf(_head.rotation.x, 0.2 if chasing else 0.06, 1.0 - exp(-6.0 * delta))
		_rig.position.y = absf(sin(_phase)) * (0.07 if fleeing else 0.03)
	if _torso:
		_torso.rotation.x = lerpf(_torso.rotation.x, lean, 1.0 - exp(-6.0 * delta))
		_torso.rotation.z = sin(Time.get_ticks_msec() * 0.02) * (0.04 if _frozen else 0.02)


func _caught_in_beam() -> bool:
	if fleeing or _player == null or _player.get("light_on") != true:
		return false
	var battery = _player.get("battery")
	if battery == null or float(battery) <= 0.0:
		return false
	var cam := _player.get_node_or_null("Camera3D") as Camera3D
	if cam == null:
		return false
	var origin := cam.global_position
	var target := global_position + Vector3(0.0, EYE_Y, 0.0)
	var to := target - origin
	var dist := to.length()
	if dist > 15.0 or dist < 0.2:
		return false
	var aim := (-cam.global_basis.z).normalized()
	if aim.dot(to / dist) < cos(deg_to_rad(23.0)):
		return false
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.collision_mask = 1
	query.exclude = [_player.get_rid(), get_rid()]
	var hit := space.intersect_ray(query)
	return hit.is_empty() or hit.position.distance_to(origin) > dist - 0.45


func _clear_to_player() -> bool:
	if _player == null:
		return false
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 1.2, 0.0)
	var to: Vector3 = _player.global_position + Vector3(0.0, 1.0, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	query.exclude = [get_rid(), _player.get_rid()]
	return space.intersect_ray(query).is_empty()


func _hand(fore: Node3D, side: float, wrist: float, skin: Material, bone: Material) -> void:
	_sphere(fore, 0.038, Vector3(side * 0.01, wrist, -0.01), skin)
	for i in 4:
		_cap(fore, 0.012, 0.07, Vector3(side * 0.012, wrist - 0.06, -0.02 + float(i) * 0.014), bone)


func damage() -> bool:
	if dead or fleeing or _scaring:
		return false
	hp -= 1
	if hp <= 0:
		dead = true
		if _world and _world.has_method("entity_killed"):
			_world.call("entity_killed")
		else:
			flee()
	return true


func _catch() -> void:
	if dead or fleeing:
		return
	dead = true
	_scaring = true
	if _world and _world.has_method("on_caught"):
		_world.call("on_caught")


func _limb_cap(parent: Node3D, radius: float, length: float, at: Vector3, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	_cap(pivot, radius, length, Vector3(0, -length * 0.5, 0), mat)
	return pivot


func _cap(parent: Node3D, radius: float, height: float, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = radius
	cap.height = maxf(height, radius * 2.0 + 0.001)
	mi.mesh = cap
	mi.position = at
	mi.material_override = mat
	parent.add_child(mi)


func _sphere(parent: Node3D, radius: float, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	mi.mesh = sphere
	mi.position = at
	mi.material_override = mat
	parent.add_child(mi)


func _part(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = at
	mi.material_override = mat
	parent.add_child(mi)


func _eye(parent: Node3D, at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.018
	sphere.height = 0.036
	mi.mesh = sphere
	mi.position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.93, 0.62)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.86, 0.45)
	mat.emission_energy_multiplier = 4.0
	mi.material_override = mat
	parent.add_child(mi)
	_eyes.append(mi)


func _mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat
