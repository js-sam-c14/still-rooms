extends Node3D
## A visible round. Flies from the muzzle and hits whatever it reaches.

var dir := Vector3.FORWARD
var speed := 78.0
var life := 0.55
var exclude: Array = []
var shooter: Node = null


func setup(origin: Vector3, direction: Vector3, ignore: RID, who: Node) -> void:
	dir = direction.normalized()
	exclude = [ignore]
	shooter = who
	global_position = origin + dir * 0.12
	global_basis = Basis.looking_at(dir, Vector3.UP)
	var body := MeshInstance3D.new()
	var slug := CylinderMesh.new()
	slug.top_radius = 0.007
	slug.bottom_radius = 0.007
	slug.height = 0.045
	body.mesh = slug
	body.rotation.x = PI * 0.5
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.72, 0.55, 0.28)
	metal.roughness = 0.35
	metal.metallic = 0.8
	body.material_override = metal
	add_child(body)
	var streak := MeshInstance3D.new()
	var tail := CylinderMesh.new()
	tail.top_radius = 0.004
	tail.bottom_radius = 0.001
	tail.height = 0.16
	streak.mesh = tail
	streak.rotation.x = PI * 0.5
	streak.position = Vector3(0, 0, 0.09)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.78, 0.42, 0.9)
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak.material_override = glow
	add_child(streak)


func _physics_process(delta: float) -> void:
	life -= delta
	var next := global_position + dir * speed * delta
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(global_position, next)
	query.collision_mask = 1
	query.exclude = exclude
	var hit := space.intersect_ray(query)
	if not hit.is_empty():
		var body: Object = hit.collider
		if body != null and body.has_method("damage") and body.call("damage"):
			if shooter != null and shooter.has_method("register_hit"):
				shooter.call("register_hit")
		_spark(hit.position)
		queue_free()
		return
	global_position = next
	if life <= 0.0:
		queue_free()


func _spark(at: Vector3) -> void:
	var n := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.03
	sphere.height = 0.06
	n.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.72, 0.35, 1)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	n.material_override = mat
	get_parent().add_child(n)
	n.global_position = at
	var tw := n.create_tween()
	tw.tween_property(n, "scale", Vector3(1.6, 1.6, 1.6), 0.06)
	tw.parallel().tween_property(mat, "albedo_color", Color(1, 0.45, 0.15, 0), 0.06)
	tw.tween_callback(n.queue_free)
