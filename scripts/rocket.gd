extends Node3D

const Blast := preload("res://assets/effects/explosion/addons/pyrolux_fx/presets/3d/explosion_grenade.tscn")
# PYROLUX grenade ring uses radius * 4 * (1 - exp(-3.5 * age)).
const RING_SECONDS := 0.55
const EXPANSION := 3.5

@export_range(1.0, 10.0, 0.1) var blast_radius := 4.5
@export_range(0, 10, 0.1) var lift := 3.8
@export_range(0, 15, 0.1) var object_speed := 8.0
@export_range(0, 0.15, 0.005) var shake_strength := 0.055

@onready var contact: ShapeCast3D = $Contact
var shooter: CharacterBody3D
var speed: float
var force: float
var remaining: float
var effect: PyroluxExplosion3D
var wave_shape := SphereShape3D.new()
var wave_query := PhysicsShapeQueryParameters3D.new()
var affected := {}
var shake_camera: Camera3D
var shake := Vector2.ZERO


func launch(player: CharacterBody3D, muzzle: Transform3D, velocity: float, strength: float, distance: float) -> void:
	shooter = player
	global_transform = muzzle
	speed = velocity
	force = strength
	remaining = distance
	contact.add_exception(player)
	# Include the barrel on the first sweep so close obstacles cannot be skipped.
	contact.position.z = -1.0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(shooter) or shooter.round_over:
		queue_free()
		return
	if effect:
		var age := effect.get_age()
		_wave(age)
		_shake(age)
		if age >= RING_SECONDS:
			set_physics_process(false)
		return

	var step := minf(remaining, speed * delta)
	contact.target_position.z = step + 0.23 - contact.position.z
	contact.force_shapecast_update()
	if contact.is_colliding():
		_explode(contact.get_collision_point(0), contact.get_collider(0) == shooter.arena)
		return
	contact.position.z = 0.23
	global_position += global_basis.z * step
	remaining -= step
	if remaining <= 0:
		queue_free()


func _explode(point: Vector3, grounded: bool) -> void:
	$Model.hide()
	$Trail.emitting = false
	global_transform = Transform3D(Basis.IDENTITY, point)
	effect = Blast.instantiate()
	effect.scorch = false
	effect.style = PyroluxExplosion3D.Style.GROUND if grounded else PyroluxExplosion3D.Style.AIR
	effect.radius = blast_radius / (4.0 * (1.0 - exp(-EXPANSION * RING_SECONDS)))
	effect.finished.connect(queue_free)
	add_child(effect)
	wave_query.shape = wave_shape
	wave_query.transform = global_transform
	wave_query.collision_mask = 3
	shake_camera = get_viewport().get_camera_3d()


func _wave(age: float) -> void:
	var reach := minf(blast_radius, effect.radius * 4.0 * (1.0 - exp(-EXPANSION * age)))
	if reach <= 0:
		return
	wave_shape.radius = reach
	for hit in get_world_3d().direct_space_state.intersect_shape(wave_query, 64):
		var body: Node3D = hit.collider
		if body is StaticBody3D or affected.has(body):
			continue
		var offset := body.global_position - global_position
		if body is CharacterBody3D:
			offset = body.player_collision.global_position - global_position
		var weight := clampf(1.0 - offset.length() / blast_radius, 0.0, 1.0)
		if weight <= 0:
			continue
		affected[body] = true
		var direction := offset.slide(Vector3.UP).normalized()
		if direction.is_zero_approx():
			direction = Vector3.RIGHT
		if body.has_method("receive_knockback"):
			body.receive_knockback((direction * force + Vector3.UP * lift) * weight)
		elif body is RigidBody3D and not body.freeze:
			var impulse := (direction + Vector3.UP * 0.45).normalized() * object_speed * weight
			body.linear_velocity = (body.linear_velocity + impulse).limit_length(maxf(12, body.linear_velocity.length()))
			body.angular_velocity = (body.angular_velocity + direction.cross(Vector3.UP) * weight * 9).limit_length(22)


func _shake(age: float) -> void:
	if not is_instance_valid(shake_camera):
		return
	var fade := maxf(0, 1.0 - age / 0.19)
	var distance := shake_camera.global_position.distance_to(global_position)
	var strength := shake_strength * fade * clampf(1.0 - distance / 20.0, 0, 1)
	var next := Vector2(sin(age * 122), cos(age * 97)) * strength
	shake_camera.h_offset += next.x - shake.x
	shake_camera.v_offset += next.y - shake.y
	shake = next


func _exit_tree() -> void:
	if is_instance_valid(shake_camera):
		shake_camera.h_offset -= shake.x
		shake_camera.v_offset -= shake.y
