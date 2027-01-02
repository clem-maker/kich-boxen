extends CharacterBody3D

signal eliminated
signal round_won

enum State { ALIVE, ELIMINATED_FALLING, ELIMINATED_BOUNCING, ELIMINATED_LANDED }
const DEATH_DURATION := 0.65

@export var elimination_height: float = -5.0
@export var ghost_jump_force: float = 8.0
@export var ghost_walk_speed: float = 2.5
@export var dead_knockback_multiplier: float = 1.2
@export_range(0, 1, 0.01) var vertical_knockback_scale := 0.4
@export_range(0, 30) var max_horizontal_knockback := 16.0
@export_range(0, 15) var max_vertical_knockback := 3.0
@export_range(0.1, 30) var knockback_decay := 7.0
@export var dead_ground_friction: float = 8.0
@export var dead_body_radius: float = 0.3
@export var dead_body_length: float = 1.5
@export var void_return_depth: float = 7.0

var state := State.ALIVE
var is_eliminated: bool:
	get: return state != State.ALIVE
@export var player_name := ""
var won_round := false
var round_over := false
var returning_from_void := false
var death_time := 0.0
var movement_velocity := Vector3.ZERO
var knockback_velocity := Vector3.ZERO

@onready var player_collision: CollisionShape3D = $CollisionShape3D
@onready var arena := get_tree().get_first_node_in_group("arena") as StaticBody3D
@onready var platform := arena.get_node("ground_collisionshape") as CollisionShape3D if arena else null


func _ready() -> void:
	add_to_group("players")


func get_arena_surface_y() -> float:
	if not platform:
		return 0.5
	return platform.global_position.y + platform.shape.height * platform.global_basis.y.length() * 0.5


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
	player_collision.rotation.x = PI * 0.5
	player_collision.position = Vector3.UP * dead_body_radius
	update_platform_collision(get_arena_surface_y())
	eliminated.emit()

	var survivors := get_tree().get_nodes_in_group("players").filter(
		func(body): return not body.is_eliminated
	)
	if survivors.size() == 1 and not survivors[0].won_round:
		survivors[0].won_round = true
		survivors[0].round_won.emit()


func end_round(winner: bool) -> void:
	round_over = true
	won_round = winner
	knockback_velocity = Vector3.ZERO
	if winner:
		keep_winner_on_stage()
	# Eliminated bodies keep their one-way platform collision and void motion.


func keep_winner_on_stage() -> void:
	var center := platform.global_position
	var offset := global_position - center
	offset.y = 0.0
	var radius: float = platform.shape.radius - 0.4
	if offset.length() > radius or global_position.y < get_arena_surface_y() - 0.05:
		var safe := offset.limit_length(radius)
		global_position = Vector3(center.x + safe.x, maxf(global_position.y, get_arena_surface_y()), center.z + safe.z)
		velocity.y = maxf(velocity.y, 0.0)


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


func push_dead_body(body: CharacterBody3D, direction: Vector3, force: float) -> void:
	if body.get("is_eliminated") == true:
		body.receive_knockback(direction * force, true)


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


# A single visual tumble around the capsule center, independent of void bounces.
func death_roll() -> float:
	return TAU * smoothstep(0.0, DEATH_DURATION, death_time)


func move_eliminated(delta: float, direction: Vector3, jump: bool, gravity: float) -> void:
	death_time = minf(death_time + delta, DEATH_DURATION)
	var surface := get_arena_surface_y()
	var grounded := state == State.ELIMINATED_LANDED
	if jump and grounded:
		velocity.y = minf(ghost_jump_force, 8.0)
	velocity.y = clampf(velocity.y - gravity * delta, -20.0, 15.0)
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
	bounce_in_void(surface, gravity)


func bounce_in_void(surface: float, gravity: float) -> void:
	var center := platform.global_position if platform else Vector3.ZERO
	var offset := global_position - center
	offset.y = 0.0
	var radius: float = platform.shape.radius * platform.global_basis.x.length() if platform else 15.0
	var wall: Vector3 = (arena.start_radius if arena else radius) + 5.0
	if offset.length() > wall.x:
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
	velocity.y = minf(sqrt(2.0 * gravity * rise), 15.0)
	var heading := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	if high:
		var flight := velocity.y / gravity + sqrt(2.0 * (rise - void_return_depth) / gravity)
		knockback_velocity = (heading * radius * randf_range(0.1, 0.75) - offset) / flight
	else:
		knockback_velocity = heading * randf_range(3.0, 8.0)
	knockback_velocity = knockback_velocity.limit_length(16.0)
