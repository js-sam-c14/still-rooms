extends CharacterBody3D
## Walks until a flashlight holds it still.

var hp := 3
var dead := false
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
const EYE_Y := 2.57


func setup(who: Node3D, world: Node, is_fast: bool = false) -> void:
	fast = is_fast
	_player = who
	_world = world
	collision_layer = 1
	collision_mask = 1
	safe_margin = 0.06
	floor_snap_length = 0.25
	var shape := CapsuleShape3D.new()
	shape.radius = 0.16
	shape.height = 2.5
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 1.22
	add_child(col)
	_rig = Node3D.new()
	add_child(_rig)
	var skin := _mat(Color(0.56, 0.52, 0.46), 0.78, 0.0)
	var deep := _mat(Color(0.24, 0.2, 0.18), 0.9, 0.0)
	var bone := _mat(Color(0.7, 0.66, 0.56), 0.48, 0.05)
	var mouth := _mat(Color(0.16, 0.04, 0.04), 0.95, 0.0)
	_lleg = _limb(_rig, Vector3(0.048, 0.68, 0.048), Vector3(-0.08, 1.36, 0.0), skin)
	_rleg = _limb(_rig, Vector3(0.048, 0.68, 0.048), Vector3(0.08, 1.36, 0.0), deep)
	_lknee = _limb(_lleg, Vector3(0.036, 0.64, 0.036), Vector3(0.0, -0.68, 0.0), skin)
	_rknee = _limb(_rleg, Vector3(0.036, 0.64, 0.036), Vector3(0.0, -0.68, 0.0), deep)
	_part(_lleg, Vector3(0.055, 0.045, 0.05), Vector3(0.0, -0.66, -0.02), bone)
	_part(_rleg, Vector3(0.055, 0.045, 0.05), Vector3(0.0, -0.66, -0.02), bone)
	_part(_lknee, Vector3(0.07, 0.03, 0.16), Vector3(0.0, -0.62, -0.03), deep)
	_part(_rknee, Vector3(0.07, 0.03, 0.16), Vector3(0.0, -0.62, -0.03), deep)
	for i in 3:
		_part(_lknee, Vector3(0.014, 0.016, 0.035), Vector3(-0.018 + float(i) * 0.018, -0.62, -0.12), bone)
		_part(_rknee, Vector3(0.014, 0.016, 0.035), Vector3(-0.018 + float(i) * 0.018, -0.62, -0.12), bone)
	_torso = Node3D.new()
	_torso.position = Vector3(0.0, 1.48, 0.0)
	_rig.add_child(_torso)
	_part(_torso, Vector3(0.15, 0.11, 0.09), Vector3(0.0, -0.02, 0.0), deep)
	_part(_torso, Vector3(0.11, 0.4, 0.065), Vector3(0.0, 0.26, 0.0), skin)
	for i in 5:
		var ly := 0.14 + float(i) * 0.072
		var wide := 0.12 + float(i) * 0.014
		_part(_torso, Vector3(wide, 0.02, 0.08), Vector3(0.0, ly, 0.01), bone)
	_part(_torso, Vector3(0.03, 0.46, 0.028), Vector3(0.0, 0.3, 0.048), deep)
	_part(_torso, Vector3(0.22, 0.022, 0.028), Vector3(0.0, 0.6, 0.008), bone)
	_part(_torso, Vector3(0.055, 0.045, 0.045), Vector3(-0.12, 0.64, 0.0), bone)
	_part(_torso, Vector3(0.045, 0.04, 0.04), Vector3(0.11, 0.6, 0.0), bone)
	_larm = _limb(_torso, Vector3(0.034, 0.58, 0.034), Vector3(-0.14, 0.64, 0.0), skin)
	_rarm = _limb(_torso, Vector3(0.03, 0.62, 0.03), Vector3(0.13, 0.6, 0.0), deep)
	var lfore := _limb(_larm, Vector3(0.026, 0.7, 0.026), Vector3(0.0, -0.58, 0.0), skin)
	var rfore := _limb(_rarm, Vector3(0.024, 0.74, 0.024), Vector3(0.0, -0.62, 0.0), deep)
	_part(_larm, Vector3(0.042, 0.038, 0.042), Vector3(0.0, -0.56, 0.0), bone)
	_part(_rarm, Vector3(0.038, 0.038, 0.038), Vector3(0.0, -0.6, 0.0), bone)
	_hand(lfore, -1.0, -0.7, skin, bone)
	_hand(rfore, 1.0, -0.74, skin, bone)
	_part(_torso, Vector3(0.042, 0.26, 0.04), Vector3(0.0, 0.8, 0.01), skin)
	_part(_torso, Vector3(0.016, 0.2, 0.016), Vector3(-0.02, 0.78, 0.02), deep)
	_part(_torso, Vector3(0.016, 0.2, 0.016), Vector3(0.02, 0.78, 0.02), deep)
	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.0, 0.03)
	_torso.add_child(_head)
	_part(_head, Vector3(0.1, 0.24, 0.1), Vector3(0.0, 0.08, 0.0), skin)
	_part(_head, Vector3(0.075, 0.07, 0.12), Vector3(0.0, 0.2, 0.012), skin)
	_part(_head, Vector3(0.09, 0.028, 0.035), Vector3(0.0, 0.1, -0.05), bone)
	_part(_head, Vector3(0.028, 0.055, 0.02), Vector3(-0.04, 0.02, -0.035), deep)
	_part(_head, Vector3(0.028, 0.055, 0.02), Vector3(0.04, 0.02, -0.035), deep)
	_part(_head, Vector3(0.028, 0.022, 0.018), Vector3(-0.028, 0.07, -0.048), deep)
	_part(_head, Vector3(0.028, 0.022, 0.018), Vector3(0.028, 0.07, -0.048), deep)
	_eye(_head, Vector3(-0.028, 0.07, -0.06))
	_eye(_head, Vector3(0.028, 0.07, -0.06))
	_part(_head, Vector3(0.046, 0.028, 0.02), Vector3(0.0, -0.012, -0.05), mouth)
	_part(_head, Vector3(0.038, 0.01, 0.01), Vector3(0.0, 0.002, -0.058), bone)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0.0, -0.02, -0.02)
	_head.add_child(_jaw)
	_part(_jaw, Vector3(0.065, 0.04, 0.06), Vector3(0.0, -0.02, -0.01), skin)
	if fast:
		speed = 1.9


func _physics_process(delta: float) -> void:
	if _scaring:
		_scare_pose(delta)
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
	var pulse := 0.7 + sin(Time.get_ticks_msec() * (0.02 if _frozen else 0.008)) * 0.3
	for eye in _eyes:
		var mat := eye.material_override as StandardMaterial3D
		if mat:
			mat.emission_energy_multiplier = (9.0 if _frozen else 4.2) + pulse * 3.0
		eye.scale = Vector3.ONE * (1.45 if _frozen else 1.0)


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
		_larm.rotation.z = lerpf(_larm.rotation.z, 0.7, blend)
	if _rarm:
		_rarm.rotation.x = lerpf(_rarm.rotation.x, -1.55, blend)
		_rarm.rotation.z = lerpf(_rarm.rotation.z, -0.7, blend)
	if _jaw:
		_jaw.rotation.x = lerpf(_jaw.rotation.x, 0.7, blend)
	for eye in _eyes:
		eye.scale = Vector3.ONE * 1.85
		var mat := eye.material_override as StandardMaterial3D
		if mat:
			mat.emission_energy_multiplier = 16.0


func face_point() -> Vector3:
	if _head and is_instance_valid(_head):
		return _head.to_global(Vector3(0.0, 0.06, -0.07))
	return global_position + Vector3(0.0, EYE_Y, 0.0)


func _animate(delta: float, dist: float) -> void:
	var lean := 0.0
	if _frozen:
		lean = 0.22
		_lleg.rotation.x = lerpf(_lleg.rotation.x, 0.08, 1.0 - exp(-10.0 * delta))
		_rleg.rotation.x = lerpf(_rleg.rotation.x, -0.08, 1.0 - exp(-10.0 * delta))
		_larm.rotation.x = lerpf(_larm.rotation.x, -1.15, 1.0 - exp(-8.0 * delta))
		_rarm.rotation.x = lerpf(_rarm.rotation.x, -1.15, 1.0 - exp(-8.0 * delta))
		_larm.rotation.z = lerpf(_larm.rotation.z, 0.35, 1.0 - exp(-8.0 * delta))
		_rarm.rotation.z = lerpf(_rarm.rotation.z, -0.35, 1.0 - exp(-8.0 * delta))
		_head.rotation.z = sin(Time.get_ticks_msec() * 0.03) * 0.08
		_head.rotation.x = lerpf(_head.rotation.x, -0.15, 1.0 - exp(-8.0 * delta))
		_rig.position.y = sin(Time.get_ticks_msec() * 0.02) * 0.012
	else:
		_larm.rotation.z = lerpf(_larm.rotation.z, 0.08, 1.0 - exp(-8.0 * delta))
		_rarm.rotation.z = lerpf(_rarm.rotation.z, -0.08, 1.0 - exp(-8.0 * delta))
		var chasing := dist < 4.2
		lean = -0.32 if chasing else -0.08
		if fast:
			lean -= 0.12
		var rate := (9.2 if fast else 7.4) if chasing else (6.4 if fast else 5.0)
		var before := _phase
		_phase += delta * rate
		if int(floor(before)) != int(floor(_phase)):
			var audio := get_tree().get_first_node_in_group("audio")
			if audio and audio.has_method("scuff_at"):
				audio.call("scuff_at", global_position)
			_step += 1
		var swing := sin(_phase)
		var leg := 0.55
		_lleg.rotation.x = swing * leg
		_rleg.rotation.x = -swing * leg
		if _lknee:
			_lknee.rotation.x = maxf(-swing, 0.0) * 1.1
		if _rknee:
			_rknee.rotation.x = maxf(swing, 0.0) * 1.1
		_larm.rotation.x = -swing * 0.35
		_rarm.rotation.x = swing * 0.35
		_head.rotation.z = sin(_phase * 0.5) * 0.05
		_head.rotation.x = lerpf(_head.rotation.x, 0.18 if chasing else 0.04, 1.0 - exp(-6.0 * delta))
		_rig.position.y = absf(sin(_phase)) * (0.05 if fast else 0.03)
		_rig.rotation.z = sin(_phase) * 0.04
	if _torso:
		_torso.rotation.x = lerpf(_torso.rotation.x, lean, 1.0 - exp(-6.0 * delta))
		var shiver := sin(Time.get_ticks_msec() * 0.02) * (0.05 if _frozen else 0.015)
		_torso.rotation.z = shiver
	if not _frozen:
		_rig.rotation.z = sin(_phase) * (0.05 if fast else 0.03)
	else:
		_rig.rotation.z = lerpf(_rig.rotation.z, 0.0, 1.0 - exp(-8.0 * delta))


func _caught_in_beam() -> bool:
	if _player == null or not bool(_player.get("light_on")) or float(_player.get("battery")) <= 0.0:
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
	_part(fore, Vector3(0.04, 0.045, 0.02), Vector3(side * 0.008, wrist, -0.008), skin)
	for i in 4:
		_part(fore, Vector3(0.009, 0.15, 0.009), Vector3(side * 0.01, wrist - 0.09, -0.018 + float(i) * 0.012), bone)
	_part(fore, Vector3(0.01, 0.07, 0.01), Vector3(side * 0.028, wrist - 0.02, -0.016), bone)


func damage() -> bool:
	if dead:
		return false
	hp -= 1
	if hp <= 0:
		dead = true
		if _world and _world.has_method("entity_killed"):
			_world.call("entity_killed")
		queue_free()
	return true


func _catch() -> void:
	if dead:
		return
	dead = true
	_scaring = true
	if _world and _world.has_method("on_caught"):
		_world.call("on_caught")


func _limb(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	_part(pivot, size, Vector3(0, -size.y * 0.5, 0), mat)
	return pivot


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
	sphere.radius = 0.02
	sphere.height = 0.04
	mi.mesh = sphere
	mi.position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.95, 0.75)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.92, 0.6)
	mat.emission_energy_multiplier = 5.0
	mi.material_override = mat
	parent.add_child(mi)
	_eyes.append(mi)


func _mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat
