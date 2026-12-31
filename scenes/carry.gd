class_name PlayerCarry
extends Node

const THROW_UPWARD_FORCE : float = 3.0
const MAX_PICKUP_MASS : float = 20.0

@export var throw_force : float = 18.0

var held_object : RigidBody3D
var saved_layer : int
var saved_mask : int

@onready var player : CharacterBody3D = $'..'
@onready var pickup_area : Area3D = $"../Visual/PickupArea"
@onready var hold_point : Marker3D = $"../Visual/HoldPoint"

func _unhandled_input(event: InputEvent) -> void:
	if player.is_eliminated:
		return
	if event.is_action_pressed("pickup") and not player.is_attacking():
		if is_holding():
			drop_object()
		else:
			pick_up_nearest()
	elif event.is_action_pressed("throw") and is_holding() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		throw_object()

func _physics_process(_delta: float) -> void:
	if is_holding():
		held_object.global_position = hold_point.global_position
		held_object.global_rotation = hold_point.global_rotation

func is_holding() -> bool:
	return is_instance_valid(held_object)

func pick_up_nearest() -> void:
	var nearest : RigidBody3D = null
	var nearest_distance : float = INF
	for body in pickup_area.get_overlapping_bodies():
		if body is RigidBody3D and not body.freeze and body.mass <= MAX_PICKUP_MASS:
			var distance : float = player.global_position.distance_to(body.global_position)
			if distance < nearest_distance:
				nearest = body
				nearest_distance = distance
	if nearest == null:
		return
	held_object = nearest
	saved_layer = nearest.collision_layer
	saved_mask = nearest.collision_mask
	nearest.freeze = true
	nearest.collision_layer = 0
	nearest.collision_mask = 0

# Auch mit dem Signal "eliminated" des Spielers verbunden
func drop_object() -> void:
	if not is_holding():
		return
	held_object.collision_layer = saved_layer
	held_object.collision_mask = saved_mask
	held_object.freeze = false
	held_object.linear_velocity = player.velocity
	held_object.angular_velocity = Vector3.ZERO
	held_object = null

func throw_object() -> void:
	var body := held_object
	var direction := hold_point.global_position - player.global_position
	direction.y = 0.0
	drop_object()
	body.apply_central_impulse(direction.normalized() * throw_force + Vector3.UP * THROW_UPWARD_FORCE)
	body.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 5.0)
