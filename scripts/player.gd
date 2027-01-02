class_name ArenaPlayer
extends "res://scripts/arena_body.gd"

const HUD := preload("res://scripts/player_hud.gd")
const DashFX := preload("res://scripts/dash_fx.gd")
const DASH_DURATION := 0.25
const DASH_CHARGES := 3
const RECHARGE_TIME := 5.0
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
static var moves: AnimationLibrary

var dash_charges := DASH_CHARGES
var recharge_time := 0.0
var dash_left := 0.0
var dash_direction := Vector3.ZERO
var dash_fx := DashFX.new()

var current_attack: StringName
var last_swing: StringName
var hits := {}
var previous_sword_pose: Transform3D

const GRAVITY : float = 9.8
const ACCELERATION : float = 15.0
const ROTATION_SPEED : float = 12.0
const PUNCH_DELAY : float = 0.3
const PUSH_FORCE : float = 25.0

@export_group("movement")
@export var walk_speed : float = 4.0
@export var jump_force : float = 6.5
@export var mouse_sensitivity : float = 0.003

@export_group("combat")
@export var punch_force : float = 12.0
@export var punch_upward_force := 4.0
@export_range(0, 2, 0.01) var punch_knockback_scale := 0.5
@export var body_push_force := 12.0

@onready var visual : Node3D = $Visual
@onready var animation_player : AnimationPlayer = $Visual/Idle/AnimationPlayer
@onready var attack_hitbox : Area3D = $Visual/AttackHitbox
@onready var camera_pivot : Node3D = $CameraPivot
@onready var spring_arm : SpringArm3D = $CameraPivot/SpringArm3D
@onready var carry : PlayerCarry = $Carry


func _ready() -> void:
	super()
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


func refill_dash() -> void:
	dash_charges = DASH_CHARGES
	recharge_time = 0.0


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
	movement_velocity = movement_velocity.move_toward(direction * walk_speed * powers.speed_factor(), ACCELERATION * delta)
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
		elif body is CharacterBody3D:
			push_dead_body(body, direction, body_push_force * delta)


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


func end_round(winner: bool) -> void:
	super(winner)
	dash_left = 0
	current_attack = &""
	hits.clear()
	carry.drop_object()
	if winner:
		animation_player.play(IDLE, 0.15)


func eliminate() -> void:
	if not round_over and not is_eliminated:
		current_attack = &""
		hits.clear()
		dash_left = 0
		player_collision.rotation.y = visual.rotation.y
	super()
