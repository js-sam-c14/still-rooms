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
var _step_sign := 0.0
var _stuck := 0.0
var _bias := 0.0
var _reach := 1.15
var _kills := 0
var _rage := 0.0
var _eye_light: OmniLight3D
var _flee_t := 0.0
var _fled := false
const EYE_Y := 2.32


func setup(who: Node3D, world: Node, is_fast: bool = false, kills: int = 0) -> void:
	fast = is_fast
	_player = who
	_world = world
	collision_layer = 1
	collision_mask = 1
	safe_margin = 0.05
	floor_snap_length = 0.25
	var shape := CapsuleShape3D.new()
	shape.radius = 0.14
	shape.height = 2.55
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 1.28
	add_child(col)
	_rig = Node3D.new()
	add_child(_rig)
	var skin := _flesh(Color(0.045, 0.04, 0.042), 0.42)
	var deep := _flesh(Color(0.02, 0.018, 0.02), 0.22)
	var wet := _flesh(Color(0.03, 0.027, 0.028), 0.75)
	var pit := _mat(Color(0.01, 0.004, 0.004), 0.9, 0.0)
	_lleg = _bone(_rig, 0.055, 0.036, 0.74, Vector3(-0.07, 1.5, 0.0), skin, 0.4)
	_rleg = _bone(_rig, 0.05, 0.034, 0.76, Vector3(0.075, 1.48, 0.02), deep, 1.7)
	_lknee = _bone(_lleg, 0.04, 0.022, 0.72, Vector3(0.0, -0.74, 0.01), skin, 0.2)
	_rknee = _bone(_rleg, 0.038, 0.02, 0.7, Vector3(0.0, -0.76, 0.0), deep, 2.1)
	_foot(_lknee, -0.72, skin, deep)
	_foot(_rknee, -0.7, deep, skin)
	_torso = Node3D.new()
	_torso.position = Vector3(0.0, 1.46, 0.04)
	_torso.rotation.x = -0.34
	_rig.add_child(_torso)
	_sphere(_torso, 0.09, Vector3(0.0, 0.02, 0.0), deep)
	_sphere(_torso, 0.055, Vector3(0.0, 0.16, 0.03), skin)
	_sphere(_torso, 0.07, Vector3(0.0, 0.34, 0.0), skin)
	_sphere(_torso, 0.05, Vector3(0.0, 0.5, -0.01), wet)
	for i in 6:
		var t := float(i) / 5.0
		var rib_r := lerpf(0.1, 0.055, t)
		var rib_y := lerpf(0.08, 0.5, t)
		_rib(_torso, rib_y, rib_r, deep if i % 2 == 0 else skin)
	_sphere(_torso, 0.018, Vector3(0.0, 0.14, 0.075), wet)
	_sphere(_torso, 0.014, Vector3(0.0, 0.26, 0.07), wet)
	_sphere(_torso, 0.012, Vector3(0.0, 0.38, 0.062), deep)
	_sphere(_torso, 0.045, Vector3(-0.1, 0.52, 0.0), wet)
	_sphere(_torso, 0.04, Vector3(0.11, 0.5, 0.02), wet)
	_add_tube(_torso, 0.18, 0.011, 0.011, Vector3(0.0, 0.54, 0.0), deep, 0.0, 0.0, PI * 0.5)
	_cap(_torso, 0.018, 0.22, Vector3(0.02, 0.68, 0.05), deep)
	_larm = _bone(_torso, 0.034, 0.022, 0.86, Vector3(-0.13, 0.5, 0.02), skin, 0.6)
	_rarm = _bone(_torso, 0.03, 0.02, 0.94, Vector3(0.12, 0.48, 0.04), deep, 1.3)
	var lfore := _bone(_larm, 0.024, 0.014, 0.78, Vector3(0.0, -0.86, 0.02), skin, 2.4)
	var rfore := _bone(_rarm, 0.022, 0.013, 0.84, Vector3(0.0, -0.94, 0.0), deep, 0.9)
	_hand(lfore, -1.0, -0.78, skin, deep)
	_hand(rfore, 1.0, -0.84, skin, wet)
	_head = Node3D.new()
	_head.position = Vector3(0.015, 0.9, 0.08)
	_head.rotation.z = -0.14
	_torso.add_child(_head)
	var skull := MeshInstance3D.new()
	skull.mesh = _head_mesh()
	skull.material_override = skin
	_head.add_child(skull)
	_sphere(_head, 0.02, Vector3(-0.04, 0.02, -0.07), deep)
	_sphere(_head, 0.02, Vector3(0.046, 0.015, -0.068), deep)
	_eye(_head, Vector3(-0.036, 0.02, -0.095))
	_eye(_head, Vector3(0.042, 0.016, -0.092))
	var mouth := MeshInstance3D.new()
	var maw := SphereMesh.new()
	maw.radius = 0.028
	maw.height = 0.04
	mouth.mesh = maw
	mouth.position = Vector3(0.005, -0.045, -0.075)
	mouth.material_override = pit
	_head.add_child(mouth)
	_jaw = Node3D.new()
	_jaw.position = Vector3(0.0, -0.02, -0.02)
	_head.add_child(_jaw)
	_add_tube(_jaw, 0.08, 0.042, 0.018, Vector3(0.005, -0.015, -0.03), skin, PI * 0.55, 0.2, 0.0)
	_part(_jaw, Vector3(0.06, 0.008, 0.016), Vector3(0.0, -0.02, -0.07), deep)
	speed = minf(1.68 + float(kills) * 0.07, 2.05)
	if fast:
		speed += 0.14
	_reach = 1.12 + minf(float(kills) * 0.02, 0.08)
	_kills = kills
	_rage = clampf(float(kills) / 3.0, 0.0, 1.0)
	_eye_light = OmniLight3D.new()
	_eye_light.light_color = Color(1.0, 0.86, 0.45)
	_eye_light.omni_range = 3.4
	_eye_light.omni_attenuation = 1.2
	_eye_light.shadow_enabled = false
	_eye_light.light_energy = 0.2 + _rage * 2.2
	_head.add_child(_eye_light)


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
	if dist < _reach and not _frozen and _clear_to_player():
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
	if _player:
		var push: Vector3 = global_position - _player.global_position
		push.y = 0.0
		if push.length() < 2.6 and push.length() > 0.05:
			dir = (dir + push.normalized() * 1.8).normalized()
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
	var boost := 1.0 + _rage * 2.6
	var glow := Color(1.0, lerpf(0.86, 0.5, _rage), lerpf(0.45, 0.22, _rage))
	for eye in _eyes:
		var mat := eye.material_override as StandardMaterial3D
		if mat:
			mat.emission = glow
			mat.emission_energy_multiplier = ((8.0 if _frozen or hot else 3.4) + pulse * 2.4) * boost
		eye.scale = Vector3.ONE * ((1.35 if _frozen else 1.0) + _rage * 0.45)
	if _eye_light:
		_eye_light.light_color = glow
		_eye_light.light_energy = (0.25 + _rage * 2.6) * (1.5 if _frozen or hot else 1.0)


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
		return _head.to_global(Vector3(0.0, 0.02, -0.1))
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
		_phase += delta * rate
		var swing := sin(_phase)
		var sign := 1.0 if swing >= 0.0 else -1.0
		if sign != _step_sign:
			_step_sign = sign
			var audio := get_tree().get_first_node_in_group("audio")
			if audio and audio.has_method("monster_step"):
				audio.call("monster_step", global_position, fleeing or _kills > 0)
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
	if aim.dot(to / dist) < cos(deg_to_rad(28.0)):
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



func _bone(parent: Node3D, r0: float, r1: float, length: float, at: Vector3, mat: Material, twist: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	parent.add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = _tube_mesh(length, r0, r1, twist)
	mi.material_override = mat
	pivot.add_child(mi)
	_sphere(pivot, r1 * 1.45, Vector3(0.0, -length, 0.0), mat)
	return pivot


func _add_tube(parent: Node3D, length: float, r0: float, r1: float, at: Vector3, mat: Material, rx: float, ry: float, rz: float) -> void:
	var pivot := Node3D.new()
	pivot.position = at
	pivot.rotation = Vector3(rx, ry, rz)
	parent.add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = _tube_mesh(length, r0, r1, rx + ry)
	mi.material_override = mat
	pivot.add_child(mi)


func _foot(knee: Node3D, y: float, skin: Material, deep: Material) -> void:
	var pivot := Node3D.new()
	pivot.position = Vector3(0.0, y, 0.02)
	pivot.rotation.x = PI * 0.5
	knee.add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = _tube_mesh(0.2, 0.022, 0.014, 0.3)
	mi.material_override = skin
	pivot.add_child(mi)
	for i in 3:
		_add_tube(pivot, 0.045, 0.008, 0.004, Vector3(-0.012 + float(i) * 0.012, -0.19, 0.0), deep, 0.0, 0.0, 0.0)


func _rib(parent: Node3D, y: float, radius: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = maxf(radius * 0.78, 0.01)
	ring.outer_radius = radius
	ring.rings = 10
	ring.ring_segments = 6
	mi.mesh = ring
	mi.position = Vector3(0.0, y, 0.01)
	mi.scale = Vector3(1.0, 0.72, 1.0)
	mi.material_override = mat
	parent.add_child(mi)


func _tube_mesh(length: float, r0: float, r1: float, twist: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 8
	var segs := 7
	var rows: Array = []
	for i in rings:
		var t := float(i) / float(rings - 1)
		var y := -length * t
		var radius := lerpf(r0, r1, t)
		radius *= 1.0 + sin(t * PI) * 0.08
		var row := PackedVector3Array()
		for s in segs:
			var a := TAU * float(s) / float(segs) + twist
			var wobble := 1.0 + sin(a * 2.0 + twist + t * 6.0) * 0.07
			row.append(Vector3(cos(a) * radius * wobble, y, sin(a) * radius * wobble))
		rows.append(row)
	for i in rings - 1:
		var a: PackedVector3Array = rows[i]
		var b: PackedVector3Array = rows[i + 1]
		for s in segs:
			var n := (s + 1) % segs
			_tri(st, a[s], b[s], a[n])
			_tri(st, a[n], b[s], b[n])
	var top: PackedVector3Array = rows[0]
	var bot: PackedVector3Array = rows[rings - 1]
	var top_c := Vector3(0.0, 0.0, 0.0)
	var bot_c := Vector3(0.0, -length, 0.0)
	for s in segs:
		var n := (s + 1) % segs
		_tri(st, top_c, top[n], top[s])
		_tri(st, bot_c, bot[s], bot[n])
	return st.commit()


func _head_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stacks := 16
	var slices := 18
	var grid: Array = []
	for i in stacks + 1:
		var row := PackedVector3Array()
		var phi := PI * float(i) / float(stacks)
		for j in slices:
			var theta := TAU * float(j) / float(slices)
			var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
			var p := Vector3(dir.x * 0.125, dir.y * 0.15, dir.z * 0.13)
			if p.x > 0.0:
				p.x *= 1.12
				p.y += 0.008
			if p.y < 0.0:
				p.y *= 1.18
			for side in [-1.0, 1.0]:
				var socket := Vector3(side * 0.04, 0.018, -0.105)
				var dist := p.distance_to(socket)
				if dist < 0.042:
					var k := 1.0 - dist / 0.042
					p += dir * (-0.038 * k * k)
			if p.y > 0.03 and p.y < 0.07 and p.z < -0.05:
				p.z -= 0.014
			if absf(p.x) < 0.045 and p.y < -0.015 and p.y > -0.07 and p.z < -0.04:
				p.z += 0.028
			if p.y > 0.09:
				p += Vector3(sin(theta * 3.0) * 0.006, 0.01, cos(theta * 2.0) * 0.004)
			row.append(p)
		grid.append(row)
	for i in stacks:
		var a: PackedVector3Array = grid[i]
		var b: PackedVector3Array = grid[i + 1]
		for j in slices:
			var n := (j + 1) % slices
			_tri(st, a[j], b[j], a[n])
			_tri(st, a[n], b[j], b[n])
	return st.commit()


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 0.0000001:
		n = Vector3.UP
	else:
		n = n.normalized()
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


func _flesh(color: Color, wet: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/flesh.gdshader")
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("wetness", wet)
	return mat


func _hand(fore: Node3D, side: float, wrist: float, skin: Material, bone: Material) -> void:
	_sphere(fore, 0.022, Vector3(side * 0.008, wrist + 0.01, -0.015), skin)
	var lengths := [0.09, 0.16, 0.18, 0.15, 0.12]
	for i in 5:
		var curl := 1.05 + float(i) * 0.06
		_add_tube(fore, lengths[i], 0.009, 0.0035, Vector3(side * 0.01, wrist, -0.04 + float(i) * 0.014), bone, curl, side * 0.18, side * 0.25)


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
	sphere.radius = 0.022
	sphere.height = 0.044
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
