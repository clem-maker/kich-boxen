extends MeshInstance3D

var shooter: CharacterBody3D
var speed: float
var force: float
var remaining: float


func launch(player: CharacterBody3D, muzzle: Transform3D, velocity: float, strength: float, distance: float) -> void:
	shooter = player
	global_transform = muzzle
	speed = velocity
	force = strength
	remaining = distance
	var pellet := SphereMesh.new()
	pellet.radius = 0.085
	pellet.height = 0.32
	pellet.radial_segments = 8
	pellet.rings = 4
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = Color(1.6, 0.6, 0.04)
	pellet.material = paint
	mesh = pellet
	rotate_object_local(Vector3.RIGHT, PI / 2)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(shooter) or shooter.round_over:
		queue_free()
		return
	var direction := global_basis.y
	var step := minf(remaining, speed * delta)
	var end := global_position + direction * step
	var ray := PhysicsRayQueryParameters3D.create(global_position, end, 3, [shooter.get_rid()])
	ray.hit_from_inside = true
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		var body: Object = hit.collider
		if body.has_method("receive_knockback"):
			body.receive_knockback(direction * force + Vector3.UP * 1.5)
		elif body is RigidBody3D and not body.freeze:
			body.apply_central_impulse(direction * force)
		queue_free()
		return
	global_position = end
	remaining -= step
	if remaining <= 0:
		queue_free()
