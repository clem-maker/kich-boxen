
extends CharacterBody3D

signal eliminated

# =========================
# MOVEMENT
# =========================

@export var walk_speed: float = 4.0
@export var acceleration: float = 15.0
@export var rotation_speed: float = 12.0
@export var gravity: float = 9.8
@export var jump_force: float = 6.5

# =========================
# COMBAT
# =========================

@export var punch_force: float = 12.0
@export var punch_upward_force: float = 4.0
@export var punch_delay: float = 0.2
@export var knockback_decay: float = 3.0
@export var push_force: float = 2.5

# =========================
# OBJECT INTERACTION
# =========================

@export var throw_force: float = 18.0
@export var throw_upward_force: float = 3.0
@export var maximum_pickup_mass: float = 20.0

var held_object: RigidBody3D = null

var saved_collision_layer: int = 0
var saved_collision_mask: int = 0

# =========================
# GHOST MODE
# =========================

@export var elimination_height: float = -5.0
@export var ghost_jump_force: float = 10.0
@export var ghost_bounce_height: float = -15.0

var is_eliminated: bool = false

# =========================
# CAMERA
# =========================

@export var mouse_sensitivity: float = 0.003
@export var model_rotation_offset: float = 0.0
@export var camera_distance: float = 4.5

# =========================
# ANIMATION FILES
# =========================

const WALKING_FILE = preload(
	"res://assets/animations/Walking.fbx"
)

const ATTACK_FILE = preload(
	"res://assets/animations/Body Jab Cross.fbx"
)

# =========================
# NODES
# =========================

@onready var visual: Node3D = $Visual

@onready var attack_hitbox: Area3D = (
	$Visual/AttackHitbox
)

@onready var pickup_area: Area3D = (
	$Visual/PickupArea
)

@onready var hold_point: Marker3D = (
	$Visual/HoldPoint
)

@onready var camera_pivot: Node3D = (
	$CameraPivot
)

@onready var spring_arm: SpringArm3D = (
	$CameraPivot/SpringArm3D
)

@onready var camera: Camera3D = (
	$CameraPivot/SpringArm3D/Camera3D
)

# =========================
# VARIABLES
# =========================

var animation_player: AnimationPlayer

var idle_animation: StringName = &""
var walk_animation: StringName = &""
var attack_animation: StringName = &""

var is_attacking: bool = false

var movement_velocity: Vector3 = Vector3.ZERO
var knockback_velocity: Vector3 = Vector3.ZERO

var jump_requested: bool = false
var pickup_requested: bool = false
var throw_requested: bool = false

# =========================
# READY
# =========================

func _ready() -> void:

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	add_to_group("players")

	# Camera setup
	camera_pivot.top_level = false
	spring_arm.top_level = false
	camera.top_level = false

	camera_pivot.position = Vector3(0, 1.5, 0)

	spring_arm.spring_length = camera_distance
	spring_arm.rotation.x = deg_to_rad(-12.0)
	spring_arm.add_excluded_object(get_rid())

	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	camera.current = true

	# Player collision
	collision_layer = 1
	collision_mask = 3

	# Attack hitbox
	attack_hitbox.monitoring = true
	attack_hitbox.collision_layer = 0
	attack_hitbox.collision_mask = 1

	# Pickup area
	pickup_area.monitoring = true
	pickup_area.collision_layer = 0
	pickup_area.collision_mask = 1

	setup_animations()


# =========================
# ANIMATION SETUP
# =========================

func setup_animations() -> void:

	animation_player = visual.find_child(
		"AnimationPlayer", true, false
	) as AnimationPlayer

	if animation_player == null:
		push_error("AnimationPlayer not found!")
		return

	for anim_name in animation_player.get_animation_list():

		if String(anim_name).get_file() != "RESET":

			idle_animation = anim_name
			break

	walk_animation = add_animation_library(
		"walking",
		extract_library(WALKING_FILE)
	)

	attack_animation = add_animation_library(
		"attack",
		extract_library(ATTACK_FILE)
	)

	if idle_animation != &"":

		animation_player.get_animation(
			idle_animation
		).loop_mode = Animation.LOOP_LINEAR

	if walk_animation != &"":

		animation_player.get_animation(
			walk_animation
		).loop_mode = Animation.LOOP_LINEAR

	if attack_animation != &"":

		animation_player.get_animation(
			attack_animation
		).loop_mode = Animation.LOOP_NONE

	animation_player.animation_finished.connect(
		_on_animation_finished
	)

	print("Idle: ", idle_animation)
	print("Walking: ", walk_animation)
	print("Attack: ", attack_animation)

	play_animation(idle_animation)


func extract_library(
	resource: Resource
) -> AnimationLibrary:

	if resource is AnimationLibrary:

		return resource as AnimationLibrary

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

					library.add_animation(
						"clip",
						animation
					)

					model.free()

					return library

		model.free()

	push_warning("Could not extract animation!")

	return null


func add_animation_library(
	library_name: String,
	source: AnimationLibrary
) -> StringName:

	if source == null:

		push_warning(
			"Missing library: " + library_name
		)

		return &""

	var library := source.duplicate(
		true
	) as AnimationLibrary

	if animation_player.has_animation_library(
		library_name
	):

		animation_player.remove_animation_library(
			library_name
		)

	animation_player.add_animation_library(
		library_name,
		library
	)

	for anim_name in library.get_animation_list():

		if anim_name != &"RESET":

			return StringName(
				library_name + "/" + String(anim_name)
			)

	return &""


# =========================
# INPUT
# =========================

func _unhandled_input(event: InputEvent) -> void:

	# Escape
	if event.is_action_pressed("ui_cancel"):

		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return

	# Keyboard
	if event is InputEventKey:

		if event.pressed and not event.echo:

			# Jump
			if event.physical_keycode == KEY_SPACE:

				jump_requested = true

			# Pick up or drop
			if event.physical_keycode == KEY_E:

				pickup_requested = true

	# Camera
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

	# Mouse buttons
	if event is InputEventMouseButton:

		if not event.pressed:
			return

		# Left click
		if event.button_index == MOUSE_BUTTON_LEFT:

			if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:

				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

			else:

				attack()

		# Right click
		if event.button_index == MOUSE_BUTTON_RIGHT:

			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:

				throw_requested = true


# =========================
# PHYSICS
# =========================

func _physics_process(delta: float) -> void:

	# Gravity
	if not is_on_floor():

		velocity.y -= gravity * delta

	elif velocity.y < 0.0:

		velocity.y = 0.0

	# Jump
	if jump_requested:

		if is_eliminated:

			velocity.y = ghost_jump_force

		elif is_on_floor():

			velocity.y = jump_force

		jump_requested = false

	# Movement input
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
	)

	direction.y = 0.0
	direction = direction.normalized()

	# Stop movement during attack
	if is_attacking:

		movement_velocity = Vector3.ZERO

	# Walking
	elif direction.length_squared() > 0.0:

		movement_velocity = movement_velocity.move_toward(
			direction * walk_speed,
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

		movement_velocity = movement_velocity.move_toward(
			Vector3.ZERO,
			acceleration * delta
		)

		play_animation(idle_animation)

	# Combine movement and knockback
	velocity.x = (
		movement_velocity.x
		+ knockback_velocity.x
	)

	velocity.z = (
		movement_velocity.z
		+ knockback_velocity.z
	)

	move_and_slide()

	# Reduce knockback
	knockback_velocity = knockback_velocity.move_toward(
		Vector3.ZERO,
		knockback_decay * delta
	)

	# Push objects
	if not is_eliminated:

		push_physics_objects(delta)

	# Elimination
	if global_position.y < elimination_height:

		if not is_eliminated:

			eliminate()

	# Ghost automatic bounce
	if is_eliminated:

		if global_position.y < ghost_bounce_height:

			global_position.y = ghost_bounce_height

			velocity.y = ghost_jump_force

	# Pick up or drop object
	if pickup_requested:

		pickup_object()
		pickup_requested = false

	# Update carried object
	update_held_object()

	# Throw object
	if throw_requested:

		throw_object()
		throw_requested = false


# =========================
# PUSH PHYSICS OBJECTS
# =========================

func push_physics_objects(delta: float) -> void:

	if movement_velocity.length_squared() < 0.01:

		return

	for i in range(get_slide_collision_count()):

		var collision := get_slide_collision(i)
		var body := collision.get_collider()

		if body is RigidBody3D:

			if body.freeze:
				continue

			var direction := -collision.get_normal()

			direction.y = 0.0
			direction = direction.normalized()

			body.apply_central_impulse(
				direction * push_force * delta * 10.0
			)


# =========================
# ATTACK
# =========================

func attack() -> void:

	if is_eliminated:
		return

	if is_attacking:
		return

	if is_instance_valid(held_object):
		return

	if animation_player == null:
		return

	if attack_animation == &"":
		return

	is_attacking = true

	movement_velocity = Vector3.ZERO

	play_animation(attack_animation)

	await get_tree().create_timer(
		punch_delay
	).timeout

	if is_attacking and not is_eliminated:

		punch_hit()


# =========================
# ATTACK HITBOX
# =========================

func punch_hit() -> void:

	if is_eliminated:
		return

	for body in attack_hitbox.get_overlapping_bodies():

		if body == self:
			continue

		if not body is Node3D:
			continue

		var direction: Vector3 = (
			body.global_position - global_position
		)

		direction.y = 0.0

		if direction.length_squared() < 0.001:

			direction = visual.global_transform.basis.z

		direction = direction.normalized()

		var impulse := (
			direction * punch_force
			+ Vector3.UP * punch_upward_force
		)

		# Hit physics objects
		if body is RigidBody3D:

			if body.freeze:
				continue

			body.sleeping = false

			body.apply_central_impulse(impulse)

			body.apply_torque_impulse(
				Vector3(
					randf_range(-3.0, 3.0),
					randf_range(-3.0, 3.0),
					randf_range(-3.0, 3.0)
				)
			)

		# Hit other players
		elif body.has_method("receive_knockback"):

			body.receive_knockback(impulse)


# =========================
# PLAYER KNOCKBACK
# =========================

func receive_knockback(impulse: Vector3) -> void:

	if is_eliminated:
		return

	knockback_velocity += Vector3(
		impulse.x,
		0.0,
		impulse.z
	)

	velocity.y = maxf(
		velocity.y,
		impulse.y
	)


# =========================
# PICK UP OBJECT
# =========================

func pickup_object() -> void:

	if is_eliminated or is_attacking:
		return

	# Press E again to drop
	if is_instance_valid(held_object):

		drop_object()
		return

	var nearest_object: RigidBody3D = null
	var nearest_distance: float = INF

	for body in pickup_area.get_overlapping_bodies():

		if not body is RigidBody3D:
			continue

		if body.mass > maximum_pickup_mass:
			continue

		if body.freeze:
			continue

		var distance: float = global_position.distance_to(
			body.global_position
		)

		if distance < nearest_distance:

			nearest_distance = distance
			nearest_object = body

	if nearest_object == null:
		return

	held_object = nearest_object

	# Save original collision settings
	saved_collision_layer = held_object.collision_layer
	saved_collision_mask = held_object.collision_mask

	# Stop physics
	held_object.linear_velocity = Vector3.ZERO
	held_object.angular_velocity = Vector3.ZERO

	held_object.freeze = true

	held_object.collision_layer = 0
	held_object.collision_mask = 0

	held_object.global_position = hold_point.global_position

	print("Object picked up")


# =========================
# CARRY OBJECT
# =========================

func update_held_object() -> void:

	if not is_instance_valid(held_object):

		held_object = null
		return

	held_object.global_position = hold_point.global_position

	held_object.global_rotation = hold_point.global_rotation


# =========================
# DROP OBJECT
# =========================

func drop_object() -> void:

	if not is_instance_valid(held_object):

		held_object = null
		return

	var body := held_object

	held_object = null

	# Restore collisions
	body.collision_layer = saved_collision_layer
	body.collision_mask = saved_collision_mask

	body.freeze = false
	body.sleeping = false

	body.linear_velocity = velocity
	body.angular_velocity = Vector3.ZERO

	print("Object dropped")


# =========================
# THROW OBJECT
# =========================

func throw_object() -> void:

	if is_eliminated:
		return

	if not is_instance_valid(held_object):
		return

	var body := held_object

	# Throw in character direction
	var direction := (
		hold_point.global_position - global_position
	)

	direction.y = 0.0
	direction = direction.normalized()

	drop_object()

	var impulse := (
		direction * throw_force
		+ Vector3.UP * throw_upward_force
	)

	body.apply_central_impulse(impulse)

	body.apply_torque_impulse(
		Vector3(
			randf_range(-5.0, 5.0),
			randf_range(-5.0, 5.0),
			randf_range(-5.0, 5.0)
		)
	)

	print("Object thrown")


# =========================
# GHOST MODE
# =========================

func eliminate() -> void:

	if is_eliminated:
		return

	# Drop carried object
	drop_object()

	is_eliminated = true
	is_attacking = false

	knockback_velocity = Vector3.ZERO

	# Disable player collisions
	collision_layer = 0

	# Ghost only collides with arena
	collision_mask = 0
	set_collision_mask_value(2, true)

	# Disable interactions
	attack_hitbox.set_deferred(
		"monitoring",
		false
	)

	pickup_area.set_deferred(
		"monitoring",
		false
	)

	# Ghost material
	for node in visual.find_children(
		"*", "MeshInstance3D", true, false
	):

		var mesh := node as MeshInstance3D

		if mesh.mesh == null:
			continue

		for surface in range(mesh.mesh.get_surface_count()):

			var original := mesh.get_active_material(
				surface
			)

			var ghost_material: StandardMaterial3D

			if original is StandardMaterial3D:

				ghost_material = original.duplicate() as StandardMaterial3D

			else:

				ghost_material = StandardMaterial3D.new()

			ghost_material.transparency = (
				BaseMaterial3D.TRANSPARENCY_ALPHA
			)

			ghost_material.albedo_color = Color(
				0.65,
				0.85,
				1.0,
				0.35
			)

			mesh.set_surface_override_material(
				surface,
				ghost_material
			)

	play_animation(idle_animation)

	eliminated.emit()

	print("PLAYER ELIMINATED - GHOST MODE")


# =========================
# PLAY ANIMATION
# =========================

func play_animation(
	animation_name: StringName
) -> void:

	if animation_player == null:
		return

	if animation_name == &"":
		return

	if not animation_player.has_animation(animation_name):
		return

	if (
		animation_player.current_animation != animation_name
		or not animation_player.is_playing()
	):

		animation_player.play(
			animation_name,
			0.15
		)


func _on_animation_finished(
	animation_name: StringName
) -> void:

	if animation_name == attack_animation:

		is_attacking = false

		play_animation(idle_animation)
