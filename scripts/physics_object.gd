
extends RigidBody3D

@export var minimum_hit_speed: float = 3.0
@export_range(0, 2, 0.01) var impact_knockback_scale := 0.5
@export var impact_force: float = 1.5
@export var upward_force: float = 3.0
@export var hit_cooldown: float = 0.5
@export var maximum_knockback: float = 20.0
@export var despawn_y := -8.0

var previous_velocity: Vector3 = Vector3.ZERO
var hit_timers: Dictionary = {}


func _ready() -> void:

	# Jolt can leave a body asleep when the static cylinder shrinks beneath it.
	# Keep contacts live until the last resize has been simulated.
	var arena := get_tree().get_first_node_in_group("arena")
	if can_sleep and arena and arena.is_physics_processing():
		can_sleep = false
		arena.shrink_finished.connect(_allow_sleep, CONNECT_ONE_SHOT)

	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = true

	body_entered.connect(_on_body_entered)


func _allow_sleep() -> void:
	can_sleep = true


func _physics_process(delta: float) -> void:

	if not freeze and global_position.y < despawn_y:
		queue_free()
		return

	previous_velocity = linear_velocity

	for id in hit_timers.keys():

		hit_timers[id] -= delta

		if hit_timers[id] <= 0.0:

			hit_timers.erase(id)


func _on_body_entered(body: Node) -> void:

	if freeze:
		return

	if not body.has_method("receive_knockback"):
		return

	var id := body.get_instance_id()

	if hit_timers.has(id):
		return

	var speed := previous_velocity.length()

	if speed < minimum_hit_speed:
		return

	var direction := previous_velocity

	direction.y = 0.0

	if direction.length_squared() < 0.001:
		return

	direction = direction.normalized()

	var strength := minf(
		speed * impact_force * sqrt(mass),
		maximum_knockback
	)

	var impulse := (
		direction * strength * impact_knockback_scale
		+ Vector3.UP * upward_force
	)

	body.receive_knockback(impulse)

	hit_timers[id] = hit_cooldown

	print("PLAYER HIT BY OBJECT")
