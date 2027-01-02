
extends CharacterBody3D

signal eliminated
signal round_won

enum State { ALIVE, ELIMINATED_FALLING, ELIMINATED_BOUNCING, ELIMINATED_LANDED }

const HUD := preload("res://scripts/player_hud.gd")
const DashFX := preload("res://scripts/dash_fx.gd")
const CLIPS := {
	&"dash_forward": preload("res://assets/animations/Standing Dodge Forward.fbx"),
	&"dash_backward": preload("res://assets/animations/Standing Dodge Backward.fbx"),
	&"dash_left": preload("res://assets/animations/Standing Dodge Left.fbx"),
	&"dash_right": preload("res://assets/animations/Standing Dodge Right.fbx"),
	&"walk": preload("res://assets/animations/Walking.fbx"),
	&"punch": preload("res://assets/animations/Body Jab Cross.fbx"),
	&"sword_idle": preload("res://assets/animations/Great Sword Idle.fbx"),
	&"sword_walk": preload("res://assets/animations/Great Sword Walk.fbx"),
	&"slash": preload("res://assets/animations/Great Sword Slash.fbx"),
	&"combo": preload("res://assets/animations/Great Sword Slash (1).fbx"),
	&"spin": preload("res://assets/animations/Great Sword High Spin Attack.fbx"),
}
# Active swing frames in the 30 fps FBXs. A multi-swing clip shares a single hit list.
const SWINGS := {
	&"moves/slash": [Vector2(21, 35)],
	&"moves/combo": [Vector2(18, 32), Vector2(45, 59), Vector2(72, 85)],
	&"moves/spin": [Vector2(10, 40)],
}
const IDLE := &"mixamo_com"
const PUNCH := &"moves/punch"
const DASH_DURATION := 0.25
const DASH_CHARGES := 3
const RECHARGE_TIME := 5.0
const GRAVITY : float = 9.8
const ACCELERATION : float = 15.0
const ROTATION_SPEED : float = 12.0
const PUNCH_DELAY : float = 0.3
const PUSH_FORCE : float = 25.0
const DEATH_DURATION := 0.65

static var moves: AnimationLibrary

@export var player_name := ""

@export_group("movement")
@export var walk_speed : float = 4.0
@export var jump_force : float = 6.5
@export var mouse_sensitivity : float = 0.003

@export_group("combat")
@export var punch_force : float = 12.0
@export var punch_upward_force := 4.0
@export_range(0, 2, 0.01) var punch_knockback_scale := 0.5
@export var body_push_force := 12.0

@export_group("knockback")
@export_range(0, 1, 0.01) var vertical_knockback_scale := 0.4
@export_range(0, 30) var max_horizontal_knockback := 16.0
@export_range(0, 15) var max_vertical_knockback := 3.0
@export_range(0.1, 30) var knockback_decay := 7.0

@export_group("elimination")
@export var elimination_height : float = -5.0
@export var ghost_jump_force : float = 8.0
@export var ghost_walk_speed : float = 2.5
@export var dead_knockback_multiplier : float = 1.2
@export var dead_ground_friction : float = 8.0
@export var dead_body_radius : float = 0.3
@export var dead_body_length : float = 1.5
@export var void_return_depth : float = 7.0

var state := State.ALIVE
var is_eliminated: bool:
	get: return state != State.ALIVE
var won_round := false
var round_over := false
var returning_from_void := false
var death_time := 0.0
var movement_velocity := Vector3.ZERO
var knockback_velocity := Vector3.ZERO

var dash_charges := DASH_CHARGES
var recharge_time := 0.0
var dash_left := 0.0
var dash_direction := Vector3.ZERO
var dash_fx := DashFX.new()

var current_attack: StringName
var last_swing: StringName
var hits := {}
var previous_sword_pose: Transform3D

@onready var visual : Node3D = $Visual
@onready var animation_player : AnimationPlayer = $Visual/Idle/AnimationPlayer
@onready var attack_hitbox : Area3D = $Visual/AttackHitbox
@onready var camera_pivot : Node3D = $CameraPivot
@onready var spring_arm : SpringArm3D = $CameraPivot/SpringArm3D
@onready var carry : PlayerCarry = $Carry
@onready var player_collision : CollisionShape3D = $CollisionShape3D
@onready var arena := get_tree().get_first_node_in_group("arena") as StaticBody3D
@onready var platform := arena.get_node("ground_collisionshape") as CollisionShape3D if arena else null

func _ready() -> void:
	add_to_group("players")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	spring_arm.add_excluded_object(get_rid())
	if moves == null:
		moves = build_moves()
	animation_player.add_animation_library(&"moves", moves)
	animation_player.get_animation(IDLE).loop_mode = Animation.LOOP_LINEAR
	animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	animation_player.animation_finished.connect(_finish_attack)
	animation_player.play(IDLE)
	add_child(dash_fx)
	var overlay := CanvasLayer.new()
	add_child(overlay)
	overlay.add_child(HUD.new(self))

func build_moves() -> AnimationLibrary:
	# All supplied FBXs use the same Skeleton3D:mixamorig_* tracks and clip name.
	var library := AnimationLibrary.new()
	for key in CLIPS:
		var source: Node = CLIPS[key].instantiate()
		var animator := source.get_node("AnimationPlayer") as AnimationPlayer
		var clip := animator.get_animation(IDLE).duplicate() as Animation
		source.free()
		var loops: bool = key in [&"walk", &"sword_walk", &"sword_idle"]
		clip.loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
		# Keep vertical hip movement. Horizontal travel belongs to the controller.
		var hips := clip.find_track(^"Skeleton3D:mixamorig_Hips", Animation.TYPE_POSITION_3D)
		for frame in clip.track_get_key_count(hips):
			var value: Vector3 = clip.track_get_key_value(hips, frame)
			clip.track_set_key_value(hips, frame, Vector3(0, value.y, 0))
		library.add_animation(key, clip)
	return library

# --- Input und Bewegung ---

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if is_multiplayer_authority():
			rotate_camera(event.relative * mouse_sensitivity)
	elif not round_over and event.is_action_pressed("attack"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			attack()
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func rotate_camera(amount: Vector2) -> void:
	camera_pivot.rotate_y(-amount.x)
	spring_arm.rotation.x = clampf(spring_arm.rotation.x - amount.y, deg_to_rad(-60), deg_to_rad(30))

func _physics_process(delta: float) -> void:
	var input := Input.get_vector("left", "right", "up", "down")
	var direction : Vector3 = camera_pivot.global_basis * Vector3(input.x, 0.0, input.y)
	direction.y = 0.0
	direction = direction.normalized()
	var jump := Input.is_action_just_pressed("jump")

	if is_eliminated:
		move_eliminated(delta, direction, jump)
		return

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif velocity.y < 0.0:
		velocity.y = 0.0
	if jump and is_on_floor():
		velocity.y = jump_force

	var travel := _dash_velocity(direction, delta)
	if travel.is_zero_approx():
		walk(direction, delta)
		travel = movement_velocity
	velocity.x = travel.x + knockback_velocity.x
	velocity.z = travel.z + knockback_velocity.z
	move_and_slide()

	check_elimination()
	if not is_eliminated:
		knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, knockback_decay * delta)
		push_objects(delta)
		if not round_over:
			update_attack()

func _dash_velocity(direction: Vector3, delta: float) -> Vector3:
	if round_over:
		return Vector3.ZERO
	if dash_charges < DASH_CHARGES:
		recharge_time += delta
		if recharge_time >= RECHARGE_TIME - 0.000001:
			dash_charges += 1
			recharge_time = maxf(0, recharge_time - RECHARGE_TIME) if dash_charges < DASH_CHARGES else 0.0

	if Input.is_action_just_pressed("dash") and dash_left <= 0 and dash_charges > 0 and not is_attacking():
		dash_direction = visual.global_basis.z if direction.is_zero_approx() else direction
		dash_charges -= 1
		dash_left = DASH_DURATION
		var local := visual.global_basis.inverse() * dash_direction
		# This Mixamo rig faces +Z, with the character's left along +X.
		var clip := &"moves/dash_forward" if local.z >= 0 else &"moves/dash_backward"
		if absf(local.x) > absf(local.z):
			clip = &"moves/dash_left" if local.x > 0 else &"moves/dash_right"
		animation_player.play(clip, 0.045, animation_player.get_animation(clip).length / DASH_DURATION)
		dash_fx.burst(dash_direction, is_on_floor())

	if dash_left <= 0:
		return Vector3.ZERO
	# Keep the boost out of movement_velocity so it cannot bleed into normal walking.
	var fraction := minf(1, dash_left / delta)
	dash_left = maxf(0, dash_left - delta)
	if dash_left < 0.000001:
		dash_left = 0
	return dash_direction * walk_speed * 3.0 * fraction

func walk(direction: Vector3, delta: float) -> void:
	if is_attacking():
		movement_velocity = Vector3.ZERO
		return
	movement_velocity = movement_velocity.move_toward(direction * walk_speed, ACCELERATION * delta)
	var moving := not direction.is_zero_approx()
	if moving:
		var target_rotation := atan2(direction.x, direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_rotation, minf(ROTATION_SPEED * delta, 1.0))
	var clip := &"moves/walk" if moving else IDLE
	if carry.has_sword() or carry.has_gun():
		clip = &"moves/sword_walk" if moving else &"moves/sword_idle"
	if animation_player.current_animation != clip:
		animation_player.play(clip, 0.15)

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
		elif body is CharacterBody3D and body.get("is_eliminated") == true:
			body.receive_knockback(direction * body_push_force * delta, true)

# --- Kampf ---

func is_attacking() -> bool:
	return current_attack != &""

func attack() -> void:
	if round_over or is_eliminated or is_attacking():
		return
	if carry.has_gun():
		carry.held_object.fire()
		return
	if dash_left > 0:
		return
	hits.clear()
	if carry.has_sword():
		var options := SWINGS.keys()
		options.erase(last_swing)
		current_attack = options.pick_random()
		last_swing = current_attack
		previous_sword_pose = carry.held_object.global_transform
	elif not carry.is_holding():
		current_attack = PUNCH
	else:
		return
	animation_player.play(current_attack, 0.12)

func update_attack() -> void:
	if not is_attacking():
		return
	var time := animation_player.current_animation_position
	if current_attack == PUNCH:
		if time >= PUNCH_DELAY and time <= 0.68:
			for body in attack_hitbox.get_overlapping_bodies():
				strike(body, punch_force, punch_upward_force, punch_knockback_scale)
	elif carry.has_sword():
		var sword := carry.held_object as ArenaSword
		for window: Vector2 in SWINGS[current_attack]:
			if time * 30.0 >= window.x and time * 30.0 <= window.y:
				sword.sweep(previous_sword_pose, self)
				break
		previous_sword_pose = sword.global_transform

func _finish_attack(clip: StringName) -> void:
	if clip == current_attack:
		current_attack = &""
		hits.clear()

func cancel_actions() -> void:
	dash_left = 0
	current_attack = &""
	hits.clear()

func strike(body: Node3D, force: float, lift: float, player_scale: float) -> void:
	if round_over or body == self or body is StaticBody3D or hits.has(body):
		return
	hits[body] = true
	var direction := body.global_position - global_position
	direction.y = 0.0
	if direction.is_zero_approx():
		direction = visual.global_basis.z
	var impulse := direction.normalized() * force + Vector3.UP * lift
	if body is RigidBody3D and not body.freeze:
		body.apply_central_impulse(impulse)
		body.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 3.0)
	elif body.has_method("receive_knockback"):
		body.receive_knockback(Vector3(impulse.x * player_scale, lift, impulse.z * player_scale))

func receive_knockback(impulse: Vector3, continuous_push := false) -> void:
	if round_over and not (is_eliminated and continuous_push):
		return
	var multiplier := dead_knockback_multiplier if is_eliminated else 1.0
	var hit := Vector3(impulse.x, 0.0, impulse.z) * multiplier
	# Hits can redirect momentum, but cannot stack beyond the stronger hit.
	# Walking against a body still applies continuous pressure.
	var limit := max_horizontal_knockback
	if not continuous_push:
		limit = minf(limit, maxf(knockback_velocity.length(), hit.length()))
	knockback_velocity = (knockback_velocity + hit).limit_length(limit)
	if impulse.y > 0.0:
		velocity.y = maxf(velocity.y, minf(impulse.y * multiplier * vertical_knockback_scale, max_vertical_knockback))

# --- Ausscheiden und Rundenende ---

func check_elimination() -> void:
	if round_over:
		if won_round:
			keep_winner_on_stage()
		return
	if not is_eliminated and global_position.y < get_arena_surface_y() + elimination_height:
		eliminate()

func eliminate() -> void:
	if round_over or is_eliminated:
		return

	cancel_actions()
	state = State.ELIMINATED_FALLING
	velocity.y = clampf(velocity.y, -20.0, 15.0)
	movement_velocity = Vector3.ZERO
	knockback_velocity = Vector3.ZERO
	floor_snap_length = 0.0
	platform_floor_layers = 0

	var capsule := CapsuleShape3D.new()
	capsule.radius = dead_body_radius
	capsule.height = maxf(dead_body_length, 2.0 * dead_body_radius)
	player_collision.shape = capsule
	player_collision.rotation = Vector3(PI * 0.5, visual.rotation.y, player_collision.rotation.z)
	player_collision.position = Vector3.UP * dead_body_radius
	update_platform_collision(get_arena_surface_y())
	eliminated.emit()

	var survivors := get_tree().get_nodes_in_group("players").filter(
		func(body): return not body.is_eliminated
	)
	if survivors.size() == 1 and not survivors[0].won_round:
		survivors[0].won_round = true
		survivors[0].round_won.emit()

# Ausgeschiedene Körper behalten Einweg-Plattform und Void-Bewegung.
func end_round(winner: bool) -> void:
	round_over = true
	won_round = winner
	knockback_velocity = Vector3.ZERO
	if winner:
		keep_winner_on_stage()
	cancel_actions()
	carry.drop_object()
	if winner:
		animation_player.play(IDLE, 0.15)

func keep_winner_on_stage() -> void:
	var center := platform.global_position
	var offset := global_position - center
	offset.y = 0.0
	var radius: float = platform.shape.radius - 0.4
	if offset.length() > radius or global_position.y < get_arena_surface_y() - 0.05:
		var safe := offset.limit_length(radius)
		global_position = Vector3(center.x + safe.x, maxf(global_position.y, get_arena_surface_y()), center.z + safe.z)
		velocity.y = maxf(velocity.y, 0.0)

func get_arena_surface_y() -> float:
	if not platform:
		return 0.5
	return platform.global_position.y + platform.shape.height * platform.global_basis.y.length() * 0.5

# --- Toter Körper ---

# A single visual tumble around the capsule center, independent of void bounces.
func death_roll() -> float:
	return TAU * smoothstep(0.0, DEATH_DURATION, death_time)

func move_eliminated(delta: float, direction: Vector3, jump: bool) -> void:
	death_time = minf(death_time + delta, DEATH_DURATION)
	var surface := get_arena_surface_y()
	var grounded := state == State.ELIMINATED_LANDED
	if jump and grounded:
		velocity.y = minf(ghost_jump_force, 8.0)
	velocity.y = clampf(velocity.y - GRAVITY * delta, -20.0, 15.0)
	movement_velocity = movement_velocity.move_toward(direction * ghost_walk_speed, 12.0 * delta)
	var horizontal := (movement_velocity + knockback_velocity).limit_length(18.0)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	update_platform_collision(surface)
	var vertical_speed := velocity.y
	move_and_slide()
	update_platform_collision(surface)

	# Never turn slide recovery or an edge normal into a launch.
	velocity.y = minf(velocity.y, maxf(vertical_speed, 0.0))
	if is_on_floor() and vertical_speed <= 0.0 and global_position.y > surface - void_return_depth:
		if not grounded:
			knockback_velocity = Vector3.ZERO
		state = State.ELIMINATED_LANDED
		velocity.y = 0.0
		knockback_velocity = knockback_velocity.move_toward(Vector3.ZERO, dead_ground_friction * delta)
		return

	state = State.ELIMINATED_BOUNCING if velocity.y > 0.0 else State.ELIMINATED_FALLING
	bounce_in_void(surface)

# Only the arena is one-way. The body's origin is the bottom of the horizontal capsule.
func update_platform_collision(surface: float) -> void:
	if not arena:
		return
	if returning_from_void:
		if global_position.y >= surface + safe_margin:
			remove_collision_exception_with(arena)
			returning_from_void = false
	elif global_position.y + 2.0 * dead_body_radius < surface:
		# A shallow contact correction must never disable support under a piled-up body.
		add_collision_exception_with(arena)
		returning_from_void = true

func bounce_in_void(surface: float) -> void:
	var center := platform.global_position if platform else Vector3.ZERO
	var offset := global_position - center
	offset.y = 0.0
	var radius: float = platform.shape.radius * platform.global_basis.x.length() if platform else 15.0
	var wall: float = (arena.start_radius if arena else radius) + 5.0
	if offset.length() > wall:
		var normal := offset.normalized()
		offset = normal * wall
		global_position.x = center.x + offset.x
		global_position.z = center.z + offset.z
		var incoming := Vector3(velocity.x, 0.0, velocity.z)
		if incoming.dot(normal) > 0.0:
			knockback_velocity = incoming.bounce(normal) * 0.75 - normal * 3.0
			knockback_velocity = knockback_velocity.limit_length(16.0)

	var bottom := surface - void_return_depth
	if global_position.y > bottom or velocity.y >= 0.0:
		return

	global_position.y = bottom
	state = State.ELIMINATED_BOUNCING
	# Mix short ricochets with arcs aimed inside the current shrinking disk.
	var high := randf() < 0.65
	var rise := void_return_depth + randf_range(1.0, 3.5) if high else randf_range(2.0, 5.0)
	velocity.y = minf(sqrt(2.0 * GRAVITY * rise), 15.0)
	var heading := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	if high:
		var flight := velocity.y / GRAVITY + sqrt(2.0 * (rise - void_return_depth) / GRAVITY)
		knockback_velocity = (heading * radius * randf_range(0.1, 0.75) - offset) / flight
	else:
		knockback_velocity = heading * randf_range(3.0, 8.0)
	knockback_velocity = knockback_velocity.limit_length(16.0)
