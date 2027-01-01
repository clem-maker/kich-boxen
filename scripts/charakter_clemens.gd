extends "res://scripts/arena_body.gd"


var direction : Vector3
@export_group("movment")
@export var SPEED = 5.0
@export var player_adrian: CharacterBody3D


@onready var model: MeshInstance3D = $Charakter1Hair
@onready var mesh_center := model.get_aabb().get_center()


func _physics_process(delta: float) -> void:
	if is_eliminated:
		move_eliminated(delta, Vector3.ZERO, false, get_gravity().length())
		if is_on_floor():
			model.rotation.x = lerp_angle(model.rotation.x, PI * 0.5, minf(delta * 7.0, 1.0))
		else:
			model.rotate_x(delta * 4.0)
		model.position = player_collision.position - model.basis * mesh_center
		return

	if won_round:
		# Celebrate instead of chasing an eliminated player into the void.
		velocity = Vector3.UP * (3.4 if is_on_floor() else velocity.y + get_gravity().y * delta)
		move_and_slide()
		keep_winner_on_stage()
		return

	direction = player_adrian.position - position
	if not is_on_floor():
		direction.y = get_gravity().y
	var chase: Vector3 = direction.normalized() * SPEED * delta
	# Preserve the AI's chase, but don't overwrite a punch or weapon impulse.
	if not knockback_velocity.is_zero_approx() or velocity.y > 0.0:
		chase.y = velocity.y + get_gravity().y * delta
	velocity = chase + knockback_velocity
	move_and_slide()
	knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, knockback_decay * delta)
	check_elimination()
