extends CharacterBody3D
## Mostly a dark shape. The eyes are what you see.

var hp := 3
var dead := false
var speed := 1.45
var _player: Node3D
var _world: Node
var _eyes: Array[MeshInstance3D] = []


func setup(who: Node3D, world: Node) -> void:
	_player = who
	_world = world
	collision_layer = 1
	collision_mask = 1
	floor_snap_length = 0.2
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28
	shape.height = 1.85
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.95
	add_child(col)
	var skin := _mat(Color(0.05, 0.045, 0.04), 0.9, 0.0)
	_part(Vector3(0.34, 0.7, 0.22), Vector3(0, 1.05, 0), skin)
	_part(Vector3(0.12, 0.7, 0.12), Vector3(-0.16, 0.4, 0), skin)
	_part(Vector3(0.12, 0.7, 0.12), Vector3(0.16, 0.4, 0), skin)
	_part(Vector3(0.08, 0.62, 0.08), Vector3(-0.24, 1.15, 0), skin)
	_part(Vector3(0.08, 0.62, 0.08), Vector3(0.24, 1.15, 0), skin)
	_part(Vector3(0.2, 0.26, 0.18), Vector3(0, 1.58, 0), skin)
	_eye(Vector3(-0.05, 1.64, -0.1))
	_eye(Vector3(0.05, 1.64, -0.1))
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 1.6, -0.12)
	glow.light_color = Color(1.0, 0.93, 0.7)
	glow.light_energy = 0.55
	glow.omni_range = 3.2
	glow.shadow_enabled = false
	add_child(glow)


func _eye(at: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.018
	sphere.height = 0.036
	mi.mesh = sphere
	mi.position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.94, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.9, 0.55)
	mat.emission_energy_multiplier = 6.0
	mi.material_override = mat
	add_child(mi)
	_eyes.append(mi)


func _physics_process(delta: float) -> void:
	if dead or _player == null:
		return
	var to := _player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < 1.05:
		_catch()
		return
	var dir := to / maxf(dist, 0.001)
	var pace := 2.35 if dist < 4.5 else speed
	velocity.x = dir.x * pace
	velocity.z = dir.z * pace
	velocity.y -= 16.0 * delta
	if absf(dir.x) + absf(dir.z) > 0.01:
		look_at(global_position + Vector3(dir.x, 0.0, dir.z), Vector3.UP)
	move_and_slide()
	var pulse := 0.75 + sin(Time.get_ticks_msec() * 0.01) * 0.25
	for eye in _eyes:
		var mat := eye.material_override as StandardMaterial3D
		if mat:
			mat.emission_energy_multiplier = 4.0 + pulse * 4.0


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
		_player.recoil_pitch += 0.28
		_player.kick_fov = 7.0
		_player.recoil_roll += 0.08
	if _world and _world.has_method("on_caught"):
		_world.call("on_caught")
	queue_free()


func _part(size: Vector3, at: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = at
	mi.material_override = mat
	add_child(mi)


func _mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat
