extends CharacterBody3D
## First-person body. Head bob, breath, crouch, jump, interact, pistol.

signal prompt_changed(text: String)
signal ammo_changed(text: String, show: bool)
signal note_changed(open: bool)
signal hit_marked
signal hold_changed(progress: float)

const RADIUS := 0.32
const HEIGHT_STAND := 1.74
const HEIGHT_CROUCH := 1.16
const EYE_STAND := 1.58
const EYE_CROUCH := 1.02
const WALK := 1.62
const SPRINT := 2.85
const CROUCH_SPEED := 0.9
const GRAVITY := 16.0
const JUMP_V := 4.35
const MAG_SIZE := 4
const RESERVE_START := 2
const FIRE_COOLDOWN := 0.28
const RELOAD_TIME := 1.45
const LOOK_SENS := 0.0022
const PITCH_LIM := PI * 0.5 - 0.02
const INTERACT_RANGE := 2.6
const HOLD_TIME := 2.45
const NOTE_TEXT := "The lights stay on if someone is still walking. You have been walking for a while."

var look_scale := 1.0
var invert_look := false
var active := false
var yaw := 0.0
var pitch := 0.0
var crouching := false
var eye := EYE_STAND
var bob := 0.0
var bob_amp := 0.0
var breath_t := 0.0
var land := 0.0
var coyote := 0.0
var bob_x := 0.0
var bob_y := 0.0
var breath_y := 0.0
var sprinting := false
var moving := false

var gun_owned := false
var mag := MAG_SIZE
var reserve := RESERVE_START
var cooldown := 0.0
var reload := 0.0
var recoil_pitch := 0.0
var recoil_yaw := 0.0
var recoil_roll := 0.0
var recoil_z := 0.0
var kick_fov := 0.0
var aim_blend := 0.0
var gun_bob := 0.0
var sway_x := 0.0
var sway_y := 0.0
var note_open := false
var reading := ""
var note_anchor := Vector3.ZERO
var door_open := false
var lamp_on := false
var stamina := 100.0
var stamina_lock := false
var battery := 80.0
var light_on := false
var has_key := false
var keys := 0
var level: Node = null
var scaring := false
var _scare_who: Node = null

var door_body: StaticBody3D
var crate_body: StaticBody3D
var world_gun: Node3D
var lamp_light: OmniLight3D
var lamp_mat: StandardMaterial3D
var start_light: OmniLight3D

var _shape: CapsuleShape3D
var _cam: Camera3D
var _view: Node3D
var _flash: Node3D
var _flash_light: OmniLight3D
var _muzzle: Marker3D
var _torch: SpotLight3D
var _motes: Array[MeshInstance3D] = []
var _flash_t := 0.0
var _audio: Node
var _prompt := ""
var _safe := Vector3.ZERO
var _hold := 0.0
var _hold_area: Area3D


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.2
	floor_max_angle = deg_to_rad(50.0)
	_shape = CapsuleShape3D.new()
	_shape.radius = RADIUS
	_shape.height = HEIGHT_STAND
	var col := CollisionShape3D.new()
	col.name = "Collision"
	col.shape = _shape
	col.position.y = HEIGHT_STAND * 0.5
	add_child(col)
	_cam = Camera3D.new()
	_cam.fov = 78.0
	_cam.near = 0.06
	_cam.far = 70.0
	_cam.name = "Camera3D"
	add_child(_cam)
	_view = _make_pistol(true)
	_view.position = Vector3(0.16, -0.145, -0.3)
	_view.visible = false
	_cam.add_child(_view)
	_flash = _view.get_node("Flash") as Node3D
	_flash_light = _view.get_node("Flash/Light") as OmniLight3D
	_muzzle = _view.get_node("Muzzle") as Marker3D
	_torch = SpotLight3D.new()
	_torch.name = "Torch"
	_torch.light_color = Color(1.0, 0.93, 0.78)
	_torch.light_energy = 0.0
	_torch.spot_range = 18.0
	_torch.spot_angle = 24.0
	_torch.spot_attenuation = 0.85
	_torch.shadow_enabled = false
	_torch.position = Vector3(0.04, -0.04, -0.22)
	_cam.add_child(_torch)
	_add_motes()
	_audio = get_tree().get_first_node_in_group("audio")
	_bind_inputs()
	_safe = global_position


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("pause"):
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := LOOK_SENS * look_scale * (0.48 if Input.is_action_pressed("aim") and gun_owned else 1.0)
		yaw -= event.relative.x * sens
		# Mouse down (positive Y) looks down.
		var look_y := -1.0 if invert_look else 1.0
		pitch += event.relative.y * sens * look_y
		pitch = clampf(pitch, -PITCH_LIM, PITCH_LIM)
	if event.is_action_pressed("interact"):
		_interact()
	if event.is_action_pressed("fire"):
		_try_fire()
	if event.is_action_pressed("reload"):
		_try_reload()
	if event.is_action_pressed("light"):
		_toggle_light()


func _physics_process(delta: float) -> void:
	if scaring:
		_scare_look(delta)
		return
	if not active:
		return
	var wish := _wish_dir()
	var has_wish := wish.length_squared() > 0.0001
	var want_crouch := Input.is_action_pressed("crouch")
	if want_crouch:
		crouching = true
	elif crouching and _can_stand():
		crouching = false
	var height := HEIGHT_CROUCH if crouching else HEIGHT_STAND
	_shape.height = height
	($Collision as CollisionShape3D).position.y = height * 0.5
	var eye_target := EYE_CROUCH if crouching else EYE_STAND
	eye += (eye_target - eye) * (1.0 - exp(-10.0 * delta))

	var want_sprint := Input.is_action_pressed("sprint") and not crouching and has_wish and is_on_floor() and aim_blend < 0.35
	if stamina <= 0.5:
		stamina_lock = true
	if stamina_lock:
		want_sprint = false
		if stamina >= 32.0:
			stamina_lock = false
	sprinting = want_sprint
	var max_speed := CROUCH_SPEED if crouching else (SPRINT if sprinting else WALK)
	if aim_blend > 0.2:
		max_speed *= lerpf(1.0, 0.72, aim_blend)
	var target := wish * max_speed
	var rate := 2.1
	if is_on_floor():
		rate = 10.0 if has_wish else 16.0
	var blend := 1.0 - exp(-rate * delta)
	velocity.x = lerpf(velocity.x, target.x, blend)
	velocity.z = lerpf(velocity.z, target.z, blend)
	if sprinting:
		stamina = maxf(stamina - 16.0 * delta, 0.0)
	else:
		stamina = minf(stamina + 14.0 * delta, 100.0)
	if light_on:
		battery = maxf(battery - 6.2 * delta, 0.0)
		if battery <= 0.0:
			light_on = false
	else:
		battery = minf(battery + 2.1 * delta, 100.0)
	if _torch:
		_torch.light_energy = 18.0 if light_on and battery > 0.0 else 0.0

	if Input.is_action_just_pressed("jump") and (is_on_floor() or coyote > 0.0) and velocity.y <= 0.15:
		velocity.y = JUMP_V
		coyote = 0.0

	var was_floor := is_on_floor()
	var vy := velocity.y
	velocity.y -= GRAVITY * delta
	rotation.y = yaw
	move_and_slide()
	if global_position.y < -0.55:
		global_position = _safe
		velocity = Vector3.ZERO
	elif is_on_floor() and global_position.y > -0.15:
		_safe = global_position
	if is_on_floor():
		if not was_floor and vy < -2.4:
			land = 0.055
			if _audio:
				_audio.land()
		coyote = 0.0
	else:
		if was_floor and velocity.y <= 0.0:
			coyote = 0.1
		else:
			coyote = maxf(coyote - delta, 0.0)
	land *= exp(-9.0 * delta)

	var speed := Vector2(velocity.x, velocity.z).length()
	moving = is_on_floor() and speed > 0.4
	var freq := (1.25 if crouching else (2.05 if sprinting else 1.62)) * maxf(0.55, speed / WALK)
	var foot := false
	if moving:
		var before := bob
		bob += delta * freq
		if int(floor(before * 2.0)) != int(floor(bob * 2.0)):
			foot = true
	var amp := 0.0
	if moving:
		amp = 0.012 if crouching else (0.05 if sprinting else 0.034)
	bob_amp += (amp - bob_amp) * (1.0 - exp(-8.0 * delta))
	bob_y = sin(bob * PI * 2.0) * bob_amp
	bob_x = cos(bob * PI) * bob_amp * 0.5
	var breath_rate := 0.7 if sprinting else (0.34 if moving else 0.2)
	breath_t += delta * breath_rate
	breath_y = sin(breath_t * PI * 2.0) * (0.016 if sprinting else (0.008 if moving else 0.012))
	if foot and _audio:
		_audio.foot(crouching)
	if _audio:
		var exert := 1.0 if sprinting else (0.45 if moving else 0.0)
		_audio.set_breath(exert)

	cooldown = maxf(cooldown - delta, 0.0)
	var was_reloading := reload > 0.0
	if reload > 0.0:
		reload = maxf(reload - delta, 0.0)
		if was_reloading and reload <= 0.0:
			var take := mini(MAG_SIZE - mag, reserve)
			mag += take
			reserve -= take
			if _audio:
				_audio.reload_click()
			_emit_ammo()

	recoil_pitch = lerpf(recoil_pitch, 0.0, 1.0 - exp(-9.0 * delta))
	recoil_yaw = lerpf(recoil_yaw, 0.0, 1.0 - exp(-8.0 * delta))
	recoil_roll = lerpf(recoil_roll, 0.0, 1.0 - exp(-10.0 * delta))
	recoil_z = lerpf(recoil_z, 0.0, 1.0 - exp(-16.0 * delta))
	kick_fov = lerpf(kick_fov, 0.0, 1.0 - exp(-18.0 * delta))
	_flash_t = maxf(_flash_t - delta, 0.0)
	if _flash:
		_flash.visible = _flash_t > 0.0
	if _flash_light:
		_flash_light.light_energy = 6.0 if _flash_t > 0.02 else (2.2 if _flash_t > 0.0 else 0.0)
	var want_aim := gun_owned and reload <= 0.0 and Input.is_action_pressed("aim")
	aim_blend += ((1.0 if want_aim else 0.0) - aim_blend) * (1.0 - exp(-16.0 * delta))
	var mouse_delta := Input.get_last_mouse_velocity()
	var sway_scale := 1.0 - aim_blend * 0.85
	sway_x = lerpf(sway_x, clampf(-mouse_delta.x * 0.00008, -0.03, 0.03) * sway_scale, 1.0 - exp(-8.0 * delta))
	sway_y = lerpf(sway_y, clampf(mouse_delta.y * 0.00008, -0.02, 0.02) * sway_scale, 1.0 - exp(-8.0 * delta))
	var reload_dip := 0.0
	if reload > 0.0:
		reload_dip = sin((1.0 - reload / RELOAD_TIME) * PI) * 0.08
	_cam.fov = lerpf(78.0, 50.0, aim_blend) + kick_fov
	_cam.position = Vector3(bob_x * (1.0 - aim_blend * 0.65), eye + bob_y * (1.0 - aim_blend * 0.5) + breath_y - land, -recoil_z * 0.35) + _fear_offset()
	for mote in _motes:
		mote.visible = light_on
		var base: Vector3 = mote.get_meta("base")
		var phase: float = mote.get_meta("phase")
		var t := Time.get_ticks_msec() * 0.001
		mote.position = base + Vector3(sin(t + phase) * 0.05, cos(t * 0.7 + phase) * 0.04, sin(t * 0.35 + phase) * 0.08)
	_cam.rotation = Vector3(-(pitch + recoil_pitch), recoil_yaw, recoil_roll - sway_x * 0.25)
	if gun_owned:
		_view.visible = true
		if moving:
			gun_bob += delta * freq * 0.36
		var g_amp := bob_amp * (0.25 if aim_blend > 0.5 else 1.0)
		var gun_y := sin(gun_bob * TAU) * g_amp * 0.45
		var gun_x := cos(gun_bob * PI) * g_amp * 0.22
		var hip := Vector3(0.16, -0.145, -0.3)
		var ads := Vector3(0.0, -0.052, -0.2)
		var hold := hip.lerp(ads, aim_blend)
		hold.x += (sway_x + gun_x) * (1.0 - aim_blend * 0.8)
		hold.y += sway_y * 0.4 + gun_y + breath_y * 0.25 - reload_dip
		hold.z += recoil_z
		_view.position = hold
		_view.rotation = Vector3(recoil_pitch * 0.85 + reload_dip * 0.6, sway_x * 0.25 * (1.0 - aim_blend), -sway_x * 0.15)

	_notice()
	_update_note()
	_tick_hold(delta)
	_refresh_prompt()


func begin_scare(who: Node) -> void:
	scaring = true
	active = false
	_scare_who = who
	light_on = true
	if battery < 20.0:
		battery = 45.0
	if _view:
		_view.visible = false


func _scare_look(delta: float) -> void:
	var face := global_position + Vector3(0.0, 1.5, -0.4)
	if _scare_who and is_instance_valid(_scare_who) and _scare_who.has_method("face_point"):
		var hit = _scare_who.call("face_point")
		if hit is Vector3:
			face = hit
	var to := face - _cam.global_position
	if to.length_squared() < 0.0001:
		return
	var dir := to.normalized()
	var target_yaw := atan2(-dir.x, -dir.z)
	var target_pitch := -asin(clampf(dir.y, -1.0, 1.0))
	var blend := 1.0 - exp(-26.0 * delta)
	yaw = lerp_angle(yaw, target_yaw, blend)
	pitch = lerpf(pitch, target_pitch, blend)
	rotation.y = yaw
	var t := Time.get_ticks_msec() * 0.001
	var shake := sin(t * 58.0) * 0.04 + sin(t * 103.0) * 0.015
	_cam.rotation = Vector3(-pitch + shake * 0.4, sin(t * 74.0) * 0.025, shake)
	_cam.fov = lerpf(_cam.fov, 26.0, 1.0 - exp(-7.0 * delta))
	_cam.position.z = lerpf(_cam.position.z, -0.22, blend)
	_cam.position.y = lerpf(_cam.position.y, eye - 0.05, blend)
	if _torch:
		_torch.light_energy = 10.0
		_torch.spot_angle = 16.0


func _toggle_light() -> void:
	if not light_on and battery < 6.0:
		return
	light_on = not light_on
	if _audio and _audio.has_method("click"):
		_audio.click()


func _wish_dir() -> Vector3:
	var f := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var r := Vector3(cos(yaw), 0.0, -sin(yaw))
	var dir := Vector3.ZERO
	if Input.is_action_pressed("move_forward"):
		dir += f
	if Input.is_action_pressed("move_back"):
		dir -= f
	if Input.is_action_pressed("move_right"):
		dir += r
	if Input.is_action_pressed("move_left"):
		dir -= r
	if dir.length_squared() < 0.0001:
		return Vector3.ZERO
	return dir.normalized()


func _can_stand() -> bool:
	var space := get_world_3d().direct_space_state
	var from := global_position + Vector3(0.0, 0.3, 0.0)
	var to := global_position + Vector3(0.0, HEIGHT_STAND + 0.08, 0.0)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [get_rid()]
	q.collision_mask = 1
	return space.intersect_ray(q).is_empty()


func _eye_origin() -> Vector3:
	return _cam.global_position


func _fear_offset() -> Vector3:
	if level == null or not is_instance_valid(level):
		return Vector3.ZERO
	var ent = level.get("_entity")
	if ent == null or not is_instance_valid(ent) or not (ent is Node3D):
		return Vector3.ZERO
	var d := global_position.distance_to((ent as Node3D).global_position)
	if d > 9.0:
		return Vector3.ZERO
	var rage := float(ent.get("_rage"))
	var amp := (1.0 - d / 9.0) * (0.006 + rage * 0.014)
	var t := Time.get_ticks_msec() * 0.02
	return Vector3(sin(t * 1.7) * amp, cos(t * 2.3) * amp * 0.65, 0.0)


func _add_motes() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.95, 0.82, 0.28)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	for i in 14:
		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = randf_range(0.003, 0.007)
		sphere.height = sphere.radius * 2.0
		mi.mesh = sphere
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var base := Vector3(randf_range(-0.4, 0.4), randf_range(-0.28, 0.28), randf_range(-2.6, -0.4))
		mi.position = base
		mi.set_meta("base", base)
		mi.set_meta("phase", randf() * TAU)
		mi.visible = false
		_cam.add_child(mi)
		_motes.append(mi)


func _look_dir() -> Vector3:
	return (-_cam.global_transform.basis.z).normalized()


func _interact() -> void:
	if note_open:
		note_open = false
		note_changed.emit(false)
		if _audio:
			_audio.interact()
		return
	var area := _interact_area()
	if area == null:
		return
	var kind: String = str(area.get_meta("kind"))
	if kind == "gun" and not gun_owned:
		gun_owned = true
		if world_gun:
			world_gun.visible = false
		_view.visible = true
		_emit_ammo()
		if _audio and _audio.has_method("pickup"):
			_audio.pickup()
	elif kind == "key":
		keys += 1
		has_key = true
		var held = area.get_meta("mesh", null)
		if held is Node3D:
			held.visible = false
		area.collision_layer = 0
		if level and level.has_method("note_keys"):
			level.call("note_keys", keys)
		if _audio and _audio.has_method("pickup"):
			_audio.pickup()
	elif kind == "lock":
		if keys <= 0 and _audio and _audio.has_method("rattle"):
			_audio.rattle()
		return
	elif kind == "ammo":
		reserve += 4
		_hide_pickup(area)
		if _audio and _audio.has_method("pickup"):
			_audio.pickup()
		_emit_ammo()
	elif kind == "exit":
		if keys <= 0 and not has_key:
			if _audio and _audio.has_method("rattle"):
				_audio.rattle()
			return
		area.collision_layer = 0
		if level and level.has_method("open_exit"):
			level.call("open_exit")
		if _audio and _audio.has_method("unlock"):
			_audio.unlock()
	elif kind == "door" and not door_open and door_body:
		door_open = true
		door_body.collision_layer = 0
		if _audio:
			_audio.interact()
	elif kind == "note":
		reading = str(area.get_meta("text", NOTE_TEXT))
		note_anchor = area.global_position
		note_open = true
		note_changed.emit(true)
		if _audio and _audio.has_method("rustle"):
			_audio.rustle()
		elif _audio:
			_audio.interact()
	elif kind == "lamp":
		lamp_on = not lamp_on
		if lamp_light:
			lamp_light.light_energy = 3.2 if lamp_on else 0.15
		if lamp_mat:
			lamp_mat.emission_energy_multiplier = 1.4 if lamp_on else 0.15
		if start_light:
			start_light.light_energy = 3.4 if lamp_on else 1.5
		if _audio:
			_audio.interact()
	_refresh_prompt()


func _interact_area() -> Area3D:
	var from := _eye_origin()
	var to := from + _look_dir() * INTERACT_RANGE
	var space := get_world_3d().direct_space_state
	var qa := PhysicsRayQueryParameters3D.create(from, to)
	qa.collision_mask = 4
	qa.collide_with_areas = true
	qa.collide_with_bodies = false
	qa.exclude = [get_rid()]
	var hit_a := space.intersect_ray(qa)
	if hit_a.is_empty():
		return null
	var area := hit_a.collider as Area3D
	if area == null:
		return null
	var qb := PhysicsRayQueryParameters3D.create(from, to)
	qb.collision_mask = 1
	qb.collide_with_areas = false
	qb.exclude = [get_rid()]
	var hit_b := space.intersect_ray(qb)
	if not hit_b.is_empty():
		var da: float = hit_a.position.distance_to(from)
		var db: float = hit_b.position.distance_to(from)
		if db + 0.05 < da:
			var kind := str(area.get_meta("kind"))
			var blocker = hit_b.collider
			var allowed := false
			if kind == "door" and blocker == door_body:
				allowed = true
			if kind == "gun" and blocker == crate_body:
				allowed = true
			if kind == "ammo" and blocker is Node3D and (blocker as Node3D).global_position.distance_to(area.global_position) < 1.35:
				allowed = true
			if not allowed:
				return null
	return area


func _try_fire() -> void:
	if not gun_owned:
		return
	if reload > 0.0:
		return
	if cooldown > 0.0:
		return
	if mag <= 0:
		if _audio:
			_audio.empty()
		return
	mag -= 1
	cooldown = FIRE_COOLDOWN
	recoil_pitch += randf_range(0.07, 0.1)
	recoil_yaw += randf_range(-0.02, 0.02)
	recoil_roll += randf_range(-0.035, 0.035)
	kick_fov = 2.6
	recoil_z = 0.06
	_flash_t = 0.05
	if _audio:
		_audio.shot()
	var spread := 0.003 if aim_blend > 0.65 else 0.011
	_spawn_bullet(_spread(_look_dir(), spread))
	_emit_ammo()


func register_hit() -> void:
	hit_marked.emit()


func _spawn_bullet(dir: Vector3) -> void:
	var origin := _cam.global_position
	if _muzzle:
		origin = _muzzle.global_position
	var bullet := Node3D.new()
	bullet.set_script(load("res://scripts/bullet.gd"))
	get_tree().current_scene.add_child(bullet)
	bullet.process_mode = Node.PROCESS_MODE_PAUSABLE
	bullet.setup(origin, dir, get_rid(), self)


func _try_reload() -> void:
	if not gun_owned or reload > 0.0 or mag >= MAG_SIZE or reserve <= 0:
		return
	reload = RELOAD_TIME
	cooldown = 0.0
	_emit_ammo()


func _notice() -> void:
	var from := _eye_origin()
	var to := from + _look_dir() * 9.0
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var body: Object = hit.collider
	if body != null and body.has_method("notice") and not body.get("noticed") and not body.get("dead"):
		body.call("notice")
		if _audio:
			_audio.call("knock_at", (body as Node3D).global_position + Vector3(0, 1.4, 0))


func _hide_pickup(area: Area3D) -> void:
	var held = area.get_meta("mesh", null)
	if held is Node3D:
		held.visible = false
	area.collision_layer = 0


func _update_note() -> void:
	if not note_open:
		return
	var to := note_anchor - _eye_origin()
	var dist := to.length()
	if dist > 2.4 or (dist > 0.05 and _look_dir().dot(to / dist) < 0.35):
		note_open = false
		note_changed.emit(false)


func _tick_hold(delta: float) -> void:
	var area := _interact_area()
	var holding := Input.is_action_pressed("interact") and not note_open
	var can := false
	if area != null and holding:
		var kind := str(area.get_meta("kind"))
		if kind == "lock" and not bool(area.get_meta("filled", false)) and keys > 0:
			can = true
	if not can:
		if _hold > 0.0:
			_hold = 0.0
			hold_changed.emit(0.0)
			if level and level.has_method("end_lock_flash"):
				level.call("end_lock_flash")
		_hold_area = null
		return
	var fresh := _hold_area != area or _hold <= 0.0
	_hold_area = area
	if fresh:
		_hold = 0.0
		if level and level.has_method("begin_lock"):
			level.call("begin_lock")
		if _audio and _audio.has_method("rattle"):
			_audio.rattle()
	_hold += delta
	var u := clampf(_hold / HOLD_TIME, 0.0, 1.0)
	hold_changed.emit(u)
	if _hold < HOLD_TIME:
		return
	_hold = 0.0
	_hold_area = null
	hold_changed.emit(0.0)
	if level and level.has_method("end_lock_flash"):
		level.call("end_lock_flash")
	if level and level.has_method("try_lock") and bool(level.call("try_lock", area)):
		keys = maxi(keys - 1, 0)
		has_key = keys > 0
		if _audio and _audio.has_method("unlock"):
			_audio.unlock()
	_refresh_prompt()


func _refresh_prompt() -> void:
	var next := ""
	if not note_open:
		var area := _interact_area()
		if area != null:
			var kind := str(area.get_meta("kind"))
			if not (kind == "gun" and gun_owned) and not (kind == "door" and door_open):
				if kind == "lock" and bool(area.get_meta("filled", false)):
					next = ""
				elif kind == "lock" and keys <= 0:
					next = "Need a key"
				elif kind == "lock":
					next = "Hold E"
				else:
					next = str(area.get_meta("label"))
	if next != _prompt:
		_prompt = next
		prompt_changed.emit(next)


func _emit_ammo() -> void:
	if not gun_owned:
		ammo_changed.emit("", false)
		return
	if reload > 0.0:
		ammo_changed.emit("RELOADING", true)
	else:
		ammo_changed.emit("%d  /  %d" % [mag, reserve], true)


func _spread(dir: Vector3, amount: float) -> Vector3:
	var side := dir.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.001:
		side = Vector3.RIGHT
	var up := side.cross(dir).normalized()
	var jitter := side * randf_range(-amount, amount) + up * randf_range(-amount, amount)
	return (dir + jitter).normalized()


func _make_pistol(view: bool) -> Node3D:
	var root := Node3D.new()
	var mdl := (load("res://assets/pistol.glb") as PackedScene).instantiate() as Node3D
	# Source mesh is about 4m along Z. Barrel points -Z, grip points -Y.
	var s := 0.082 if view else 0.055
	mdl.scale = Vector3.ONE * s
	if view:
		mdl.position = Vector3(0.0, -0.42 * s, 0.01)
		_brighten_gun(mdl)
		_no_shadow(mdl)
	else:
		mdl.rotation = Vector3(0.0, 0.35, PI * 0.5)
		mdl.position = Vector3(0.0, 0.414 * s, 0.0)
	mdl.name = "Model"
	root.add_child(mdl)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0.0, 0.0, -2.02 * s) if view else Vector3(0.06, 0.04, 0.0)
	root.add_child(muzzle)
	if not view:
		root.rotation.y = 1.05
		return root
	var flash := Node3D.new()
	flash.name = "Flash"
	flash.position = muzzle.position
	flash.visible = false
	var core := MeshInstance3D.new()
	var core_mesh := BoxMesh.new()
	core_mesh.size = Vector3(0.012, 0.012, 0.07)
	core.mesh = core_mesh
	core.position = Vector3(0, 0, -0.03)
	core.material_override = _flash_mat(Color(1, 0.95, 0.75), 1.0)
	flash.add_child(core)
	var bloom := MeshInstance3D.new()
	var bloom_mesh := SphereMesh.new()
	bloom_mesh.radius = 0.028
	bloom_mesh.height = 0.05
	bloom.mesh = bloom_mesh
	bloom.material_override = _flash_mat(Color(1, 0.62, 0.22, 0.85), 0.85)
	flash.add_child(bloom)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1, 0.72, 0.35)
	light.light_energy = 0.0
	light.omni_range = 3.2
	light.shadow_enabled = false
	flash.add_child(light)
	root.add_child(flash)
	return root


func _no_shadow(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_no_shadow(child)


func _brighten_gun(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var src := mi.get_active_material(0)
		if src:
			var mat := src.duplicate() as Material
			if mat is StandardMaterial3D:
				var std := mat as StandardMaterial3D
				std.emission_enabled = true
				std.emission = std.albedo_color.lerp(Color(0.65, 0.64, 0.6), 0.35)
				std.emission_energy_multiplier = 0.28
			mi.material_override = mat
	for child in node.get_children():
		_brighten_gun(child)


func _flash_mat(color: Color, alpha: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	return mat


func _cyl(parent: Node3D, radius: float, length: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	mesh_inst.mesh = cyl
	mesh_inst.material_override = mat
	mesh_inst.rotation.x = PI * 0.5
	mesh_inst.position = pos
	parent.add_child(mesh_inst)
	return mesh_inst


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh_inst := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh_inst.mesh = box
	mesh_inst.material_override = mat
	mesh_inst.position = pos
	parent.add_child(mesh_inst)
	return mesh_inst


func _mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat


func _bind_inputs() -> void:
	_key("move_forward", KEY_W)
	_key("move_back", KEY_S)
	_key("move_left", KEY_A)
	_key("move_right", KEY_D)
	_key("move_forward", KEY_UP)
	_key("move_back", KEY_DOWN)
	_key("move_left", KEY_LEFT)
	_key("move_right", KEY_RIGHT)
	_key("sprint", KEY_SHIFT)
	_key("crouch", KEY_CTRL)
	_key("crouch", KEY_C)
	_key("jump", KEY_SPACE)
	_key("interact", KEY_E)
	_key("reload", KEY_R)
	_key("pause", KEY_ESCAPE)
	_key("light", KEY_F)
	_key("debug", KEY_SLASH)
	_mouse("fire", MOUSE_BUTTON_LEFT)
	_mouse("aim", MOUSE_BUTTON_RIGHT)


func _mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventMouseButton and ev.button_index == button:
			return
	var mb := InputEventMouseButton.new()
	mb.button_index = button
	InputMap.action_add_event(action, mb)


func _key(action: String, code: Key) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey and ev.physical_keycode == code:
			return
	var key := InputEventKey.new()
	key.physical_keycode = code
	InputMap.action_add_event(action, key)
