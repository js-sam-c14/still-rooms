extends CharacterBody3D
## Walks until a flashlight holds it still.

var hp := 3
var dead := false
var speed := 1.35
var fast := false
var _player = null
var _world: Node
var _eyes: Array[MeshInstance3D] = []
var _rig: Node3D
var _torso: Node3D
var _lleg: Node3D
var _rleg: Node3D
var _larm: Node3D
var _rarm: Node3D
var _head: Node3D
var _glow: OmniLight3D
var _phase := 0.0
var _frozen := false
var _was_frozen := false
var _step := 0


func setup(who: Node3D, world: Node, is_fast: bool = false) -> void:
	fast = is_fast
	_player = who
	_world = world
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.2
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.15 if fast else 1.8
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.62 if fast else 0.95
	add_child(col)
	_rig = Node3D.new()
	add_child(_rig)
	var skin := _mat(Color(0.04, 0.035, 0.03), 0.92, 0.0)
	var hip := 0.48 if fast else 0.78
	var body_y := 0.72 if fast else 1.12
	var body_h := 0.4 if fast else 0.58
	var shoulder := 0.92 if fast else 1.42
	var head_y := 0.28 if fast else 0.42
	if fast:
		speed = 2.15
		hp = 2
	_lleg = _limb(_rig, Vector3(0.11, 0.46 if fast else 0.72, 0.11), Vector3(-0.1, hip, 0), skin)
	_rleg = _limb(_rig, Vector3(0.11, 0.46 if fast else 0.72, 0.11), Vector3(0.1, hip, 0), skin)
	_torso = Node3D.new()
	_rig.add_child(_torso)
	_part(_torso, Vector3(0.34 if fast else 0.38, body_h, 0.18 if fast else 0.2), Vector3(0, body_y, 0), skin)
	_larm = _limb(_torso, Vector3(0.07, 0.5 if fast else 0.62, 0.07), Vector3(-0.24, shoulder, 0), skin)
	_rarm = _limb(_torso, Vector3(0.07, 0.5 if fast else 0.62, 0.07), Vector3(0.24, shoulder, 0), skin)
	_head = Node3D.new()
	_head.position = Vector3(0, shoulder + head_y * 0.15, 0)
	_torso.add_child(_head)
	_part(_head, Vector3(0.18 if fast else 0.2, 0.2 if fast else 0.24, 0.16), Vector3(0, 0.12, 0), skin)
	_eye(_head, Vector3(-0.045, 0.13, -0.09))
	_eye(_head, Vector3(0.045, 0.13, -0.09))
	_glow = OmniLight3D.new()
	_glow.position = Vector3(0, shoulder + 0.12, -0.04)
	_glow.light_color = Color(1.0, 0.93, 0.7)
	_glow.light_energy = 0.45
	_glow.omni_range = 2.8
	_glow.shadow_enabled = false
	_torso.add_child(_glow)


func _physics_process(delta: float) -> void:
	if dead or _player == null:
		return
	var to: Vector3 = _player.global_position - global_position
	to.y = 0.0
	var dist: float = to.length()
	_frozen = _caught_in_beam()
	if _frozen and not _was_frozen:
		var audio := get_tree().get_first_node_in_group("audio")
		if audio and audio.has_method("freeze_hiss"):
			audio.call("freeze_hiss")
	_was_frozen = _frozen
	if dist < 1.05 and not _frozen:
		_catch()
		return
	var dir: Vector3 = to / maxf(dist, 0.001)
	if is_inside_tree() and absf(dir.x) + absf(dir.z) > 0.01:
		look_at(global_position + Vector3(dir.x, 0.0, dir.z), Vector3.UP)
	if _frozen:
		velocity.x = 0.0
		velocity.z = 0.0
	else:
		var pace := speed * (1.45 if dist < 4.2 else 1.0)
		velocity.x = dir.x * pace
		velocity.z = dir.z * pace
	velocity.y -= 16.0 * delta
	move_and_slide()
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
	if _glow:
		_glow.light_energy = 1.4 if _frozen else 0.4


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
		var leg := 0.95 if fast else 0.7
		_lleg.rotation.x = swing * leg
		_rleg.rotation.x = -swing * leg
		_larm.rotation.x = -swing * 0.55
		_rarm.rotation.x = swing * 0.55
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
	var target := global_position + Vector3(0.0, 0.78 if fast else 1.45, 0.0)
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
	if _player:
		_player.recoil_pitch = float(_player.get("recoil_pitch")) + 0.28
		_player.kick_fov = 7.0
		_player.recoil_roll = float(_player.get("recoil_roll")) + 0.08
	if _world and _world.has_method("on_caught"):
		_world.call("on_caught")
	queue_free()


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
