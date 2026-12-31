extends "res://scripts/arena_body.gd"

const SPEED = 5.0


@onready var model: MeshInstance3D = $Charakter1Hair
@onready var mesh_center := model.get_aabb().get_center()


func _physics_process(delta: float) -> void:
	var input_dir := Input.get_vector("left", "right", "up", "down")
	var jump := Input.is_action_just_pressed("ui_accept")
	if is_eliminated:
		move_eliminated(delta, Vector3(input_dir.x, 0, -input_dir.y), jump, get_gravity().length())
		# This character is a single OBJ without bones. Rotate about its mesh center.
		if is_on_floor():
			model.rotation.x = lerp_angle(model.rotation.x, PI * 0.5, minf(delta * 7.0, 1.0))
		else:
			model.rotate_x(delta * 4.0)
		model.position = player_collision.position - model.basis * mesh_center
		return

	velocity = Vector3(input_dir.x, get_gravity().y, -input_dir.y) * SPEED
	move_and_slide()
	for i in get_slide_collision_count():
		var hit := get_slide_collision(i)
		var body := hit.get_collider()
		if body is CharacterBody3D and not input_dir.is_zero_approx():
			var direction := -hit.get_normal()
			direction.y = 0.0
			push_dead_body(body, direction.normalized(), 12.0 * delta)
	check_elimination()
