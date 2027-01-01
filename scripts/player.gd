class_name ArenaPlayer
extends "res://scripts/arena_body.gd"

# Namen so eintragen, wie sie im AnimationPlayer stehen
const IDLE_ANIMATION : StringName = &"mixamo_com"
const WALK_ANIMATION : StringName = &"walking/mixamo_com"
const ATTACK_ANIMATION : StringName = &"attack/mixamo_com"

const GRAVITY : float = 9.8
const ACCELERATION : float = 15.0
const ROTATION_SPEED : float = 12.0
const PUNCH_UPWARD_FORCE : float = 4.0
const PUNCH_DELAY : float = 0.2
const KNOCKBACK_DECAY : float = 3.0
const PUSH_FORCE : float = 25.0
const BODY_PUSH_FORCE : float = 12.0

@export_group("movement")
@export var walk_speed : float = 4.0
@export var jump_force : float = 6.5
@export var mouse_sensitivity : float = 0.003

@export_group("combat")
@export var punch_force : float = 12.0

@onready var visual : Node3D = $Visual
@onready var animation_player : AnimationPlayer = visual.find_child("AnimationPlayer", true, false)
@onready var attack_hitbox : Area3D = $Visual/AttackHitbox
@onready var camera_pivot : Node3D = $CameraPivot
@onready var spring_arm : SpringArm3D = $CameraPivot/SpringArm3D
@onready var carry : Node3D = $Carry
@export_group("mesh")
@onready var mesh: MeshInstance3D = $Visual/Idle/Skeleton3D/Quadsphere_001



func _ready() -> void:
	super()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	spring_arm.add_excluded_object(get_rid())

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_camera(event.relative * mouse_sensitivity)
	elif event.is_action_pressed("punch"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			attack()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func rotate_camera(amount: Vector2) -> void:
	camera_pivot.rotate_y(-amount.x)
	spring_arm.rotation.x = clampf(spring_arm.rotation.x - amount.y, deg_to_rad(-60), deg_to_rad(30))

func _physics_process(delta: float) -> void:
	var input := Input.get_vector("left","right","up","down")
	var direction : Vector3 = camera_pivot.global_basis * Vector3(input.x, 0.0, input.y)
	direction.y = 0.0
	direction = direction.normalized()
	var jump := Input.is_action_just_pressed("jump")

	if is_eliminated:
		move_eliminated(delta, direction, jump, GRAVITY)
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0
	if jump and is_on_floor():
		velocity.y = jump_force

	walk(direction, delta)
	velocity.x = movement_velocity.x + knockback_velocity.x
	velocity.z = movement_velocity.z + knockback_velocity.z
	move_and_slide()

	check_elimination()
	if not is_eliminated:
		knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, KNOCKBACK_DECAY * delta)
		push_objects(delta)

func walk(direction: Vector3, delta: float) -> void:
	if is_attacking():
		movement_velocity = Vector3.ZERO
		return
	movement_velocity = movement_velocity.move_toward(direction * walk_speed, ACCELERATION * delta)
	if direction == Vector3.ZERO:
		animation_player.play(IDLE_ANIMATION, 0.15)
		return
	var target_rotation := atan2(direction.x, direction.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, target_rotation, minf(ROTATION_SPEED * delta, 1.0))
	animation_player.play(WALK_ANIMATION, 0.15)

func push_objects(delta: float) -> void:
	if movement_velocity.length_squared() < 0.01:
		return
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		var body := collision.get_collider()
		var direction := -collision.get_normal()
		direction.y = 0.0
		direction = direction.normalized()
		if body is RigidBody3D and not body.freeze:
			body.apply_central_impulse(direction * PUSH_FORCE * delta)
		elif body is CharacterBody3D:
			push_dead_body(body, direction, BODY_PUSH_FORCE * delta)

func is_attacking() -> bool:
	return animation_player.current_animation == ATTACK_ANIMATION

func attack() -> void:
	if is_eliminated or is_attacking() or carry.is_holding():
		return
	animation_player.play(ATTACK_ANIMATION, 0.15)
	await get_tree().create_timer(PUNCH_DELAY, true, true).timeout
	if is_attacking() and not is_eliminated:
		punch_hit()

func punch_hit() -> void:
	for body in attack_hitbox.get_overlapping_bodies():
		if body == self:
			continue
		var direction : Vector3 = body.global_position - global_position
		direction.y = 0.0
		var impulse := direction.normalized() * punch_force + Vector3.UP * PUNCH_UPWARD_FORCE
		if body is RigidBody3D:
			body.apply_central_impulse(impulse)
			body.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 3.0)
		elif body.has_method("receive_knockback"):
			body.receive_knockback(impulse)

func eliminate() -> void:
	if not is_eliminated:
		player_collision.rotation.y = visual.rotation.y
	super()
	

func control_shader() ->void:
	pass
