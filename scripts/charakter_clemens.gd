extends "res://scripts/arena_body.gd"


var direction : Vector3
@export_group("movment")
@export var SPEED = 5.0
@export var player_adrian: CharacterBody3D


@onready var model: MeshInstance3D = $Charakter1Hair
@onready var mesh_center := model.get_aabb().get_center()
@onready var upright := model.basis
var tumble := 0.0
var sway := 0.0


func _physics_process(delta: float) -> void:
	if is_eliminated:
		move_eliminated(delta, Vector3.ZERO, false, get_gravity().length())
		# Clemens is a single OBJ. Rotate around its center, never around its feet.
		if death_time < DEATH_DURATION:
			tumble = death_roll()
		elif is_on_floor():
			tumble = lerp_angle(tumble, PI * 0.5, minf(delta * 7.0, 1.0))
			sway = move_toward(sway, 0.0, delta * 1.8)
		else:
			tumble += delta * 4.0
			sway = lerpf(sway, 0.35 * sin(tumble * 1.5), minf(delta * 6.0, 1.0))
		model.basis = upright * Basis(Vector3.RIGHT, tumble) * Basis(Vector3.BACK, sway)
		model.position = player_collision.position - model.basis * mesh_center
		return

	if won_round:
		velocity = Vector3.UP * (3.4 if is_on_floor() else velocity.y + get_gravity().y * delta)
		move_and_slide()
		keep_winner_on_stage()
		return

	direction = (player_adrian.global_position - global_position).slide(Vector3.UP)
	if not direction.is_zero_approx():
		look_at(global_position + direction)
	var chase: Vector3 = direction.normalized() * SPEED * delta * powers.speed_factor()
	chase.y = velocity.y + get_gravity().y * delta
	velocity = chase + knockback_velocity
	move_and_slide()
	knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, knockback_decay * delta)
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		if hit.get_collider() is CharacterBody3D:
			push_dead_body(hit.get_collider(), -hit.get_normal().slide(Vector3.UP), 12.0 * delta)
	check_elimination()
