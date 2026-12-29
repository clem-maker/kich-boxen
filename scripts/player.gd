
extends CharacterBody3D

# Movement
@export var walk_speed: float = 4.0
@export var acceleration: float = 15.0
@export var rotation_speed: float = 12.0
@export var gravity: float = 9.8

# Camera
@export var mouse_sensitivity: float = 0.003
@export var model_rotation_offset: float = 0.0

# Animation files
const WALKING_FILE = preload("res://assets/animations/Walking.fbx")
const ATTACK_FILE = preload("res://assets/animations/Body Jab Cross.fbx")

# Nodes
@onready var visual: Node3D = $Visual
@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D

# Animations
var animation_player: AnimationPlayer

var idle_animation: StringName = &""
var walk_animation: StringName = &""
var attack_animation: StringName = &""

var is_attacking: bool = false


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Camera setup
	camera_pivot.position = Vector3(0, 1.5, 0)
	spring_arm.spring_length = 4.0
	spring_arm.rotation.x = deg_to_rad(-12.0)
	spring_arm.add_excluded_object(get_rid())

	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	camera.current = true

	setup_animations()


func setup_animations() -> void:

	animation_player = visual.find_child(
		"AnimationPlayer", true, false
	) as AnimationPlayer

	if animation_player == null:
		push_error("AnimationPlayer not found!")
		return

	# Find idle animation
	for anim_name in animation_player.get_animation_list():
		if String(anim_name).get_file() != "RESET":
			idle_animation = anim_name
			break

	# Load walking
	walk_animation = add_animation_library(
		"walking",
		extract_library(WALKING_FILE)
	)

	# Load attack
	attack_animation = add_animation_library(
		"attack",
		extract_library(ATTACK_FILE)
	)

	# Loop idle
	if idle_animation != &"":
		animation_player.get_animation(
			idle_animation
		).loop_mode = Animation.LOOP_LINEAR

	# Loop walking
	if walk_animation != &"":
		animation_player.get_animation(
			walk_animation
		).loop_mode = Animation.LOOP_LINEAR

	# Attack must not loop
	if attack_animation != &"":
		animation_player.get_animation(
			attack_animation
		).loop_mode = Animation.LOOP_NONE

	animation_player.animation_finished.connect(
		_on_animation_finished
	)

	print("AnimationPlayer: ", animation_player)
	print("Idle: ", idle_animation)
	print("Walking: ", walk_animation)
	print("Attack: ", attack_animation)

	play_animation(idle_animation)


func extract_library(resource: Resource) -> AnimationLibrary:

	# Already imported as animation library
	if resource is AnimationLibrary:
		return resource as AnimationLibrary

	# Imported as normal FBX scene
	if resource is PackedScene:

		var packed_scene := resource as PackedScene
		var model := packed_scene.instantiate()

		var source := model.find_child(
			"AnimationPlayer", true, false
		) as AnimationPlayer

		if source != null:

			for anim_name in source.get_animation_list():

				if String(anim_name).get_file() != "RESET":

					var library := AnimationLibrary.new()

					var animation := source.get_animation(
						anim_name
					).duplicate(true) as Animation

					library.add_animation("clip", animation)

					model.free()

					return library

		model.free()

	push_warning("Could not extract animation library!")

	return null


func add_animation_library(
	library_name: String,
	source: AnimationLibrary
) -> StringName:

	if source == null:
		push_warning("Missing library: " + library_name)
		return &""

	var library := source.duplicate(true) as AnimationLibrary

	if animation_player.has_animation_library(library_name):
		animation_player.remove_animation_library(library_name)

	animation_player.add_animation_library(
		library_name,
		library
	)

	for anim_name in library.get_animation_list():

		if anim_name != &"RESET":

			return StringName(
				library_name + "/" + String(anim_name)
			)

	push_warning("Empty animation library: " + library_name)

	return &""


func _unhandled_input(event: InputEvent) -> void:

	# Release mouse
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	# Camera rotation
	if event is InputEventMouseMotion:

		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:

			camera_pivot.rotate_y(
				-event.relative.x * mouse_sensitivity
			)

			spring_arm.rotation.x -= (
				event.relative.y * mouse_sensitivity
			)

			spring_arm.rotation.x = clampf(
				spring_arm.rotation.x,
				deg_to_rad(-60.0),
				deg_to_rad(30.0)
			)

	# Attack
	if event is InputEventMouseButton:

		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:

			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:

				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

			else:

				attack()


func _physics_process(delta: float) -> void:

	# Gravity
	if not is_on_floor():

		velocity.y -= gravity * delta

	elif velocity.y < 0.0:

		velocity.y = 0.0

	# WASD movement
	var input_direction := Vector2.ZERO

	if Input.is_physical_key_pressed(KEY_W):
		input_direction.y -= 1.0

	if Input.is_physical_key_pressed(KEY_S):
		input_direction.y += 1.0

	if Input.is_physical_key_pressed(KEY_A):
		input_direction.x -= 1.0

	if Input.is_physical_key_pressed(KEY_D):
		input_direction.x += 1.0

	input_direction = input_direction.normalized()

	var direction := (
		camera_pivot.global_transform.basis *
		Vector3(
			input_direction.x,
			0.0,
			input_direction.y
		)
	).normalized()

	# Stop movement during attack
	if is_attacking:

		velocity.x = 0.0
		velocity.z = 0.0

	# Walking
	elif direction.length_squared() > 0.0:

		velocity.x = move_toward(
			velocity.x,
			direction.x * walk_speed,
			acceleration * delta
		)

		velocity.z = move_toward(
			velocity.z,
			direction.z * walk_speed,
			acceleration * delta
		)

		var target_rotation := atan2(
			direction.x,
			direction.z
		) + deg_to_rad(model_rotation_offset)

		visual.rotation.y = lerp_angle(
			visual.rotation.y,
			target_rotation,
			minf(rotation_speed * delta, 1.0)
		)

		play_animation(walk_animation)

	# Idle
	else:

		velocity.x = move_toward(
			velocity.x,
			0.0,
			acceleration * delta
		)

		velocity.z = move_toward(
			velocity.z,
			0.0,
			acceleration * delta
		)

		play_animation(idle_animation)

	move_and_slide()
	for i in range(get_slide_collision_count()):

		var collision := get_slide_collision(i)
		var body := collision.get_collider()

		if body is RigidBody3D:

			body.apply_central_impulse(
				-collision.get_normal() * 2.5
			)


func attack() -> void:

	if is_attacking:
		return

	if animation_player == null:
		return

	if attack_animation == &"":
		return

	is_attacking = true

	velocity.x = 0.0
	velocity.z = 0.0

	play_animation(attack_animation)


func play_animation(animation_name: StringName) -> void:

	if animation_player == null:
		return

	if animation_name == &"":
		return

	if not animation_player.has_animation(animation_name):
		return

	if animation_player.current_animation != animation_name or not animation_player.is_playing():

		animation_player.play(
			animation_name,
			0.15
		)


func _on_animation_finished(animation_name: StringName) -> void:

	if animation_name == attack_animation:

		is_attacking = false

		play_animation(idle_animation)
