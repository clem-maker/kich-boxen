class_name PlayerCarry
extends Node3D


const THROW_UPWARD_FORCE : float = 3.0
const MAX_PICKUP_MASS : float = 20.0

@export var throw_force : float = 18.0

var held_object : RigidBody3D
var saved_layer : int
var saved_mask : int

@onready var player : CharacterBody3D = $".."
@onready var pickup_area : Area3D = $"../Visual/PickupArea"
@onready var hold_point : Marker3D = $"../Visual/HoldPoint"
@onready var hand : BoneAttachment3D = $"../Visual/Idle/Skeleton3D/SwordHand"


func _ready() -> void:
	# BoneAttachment3D updates after the animation has been applied.
	hand.get_parent().skeleton_updated.connect(_sync_weapon)


func _unhandled_input(event: InputEvent) -> void:
	if player.round_over or player.is_eliminated or player.is_attacking():
		return
	if event.is_action_pressed("pickup"):
		if is_holding():
			drop_object()
		else:
			pick_up_nearest()
	elif event.is_action_pressed("throw") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		throw_object()


func _sync_weapon() -> void:
	if has_gun():
		held_object.follow_hand(hand, player)
	elif has_sword():
		held_object.follow_hand(hand)


func _physics_process(_delta: float) -> void:
	if is_holding() and not has_sword() and not has_gun():
		if held_object.has_method("toss"):
			held_object.global_transform = player.visual.global_transform.translated_local(Vector3(0, 1.05, 1.2))
		else:
			held_object.global_transform = hold_point.global_transform


func is_holding() -> bool:
	return is_instance_valid(held_object)


func has_gun() -> bool:
	return is_holding() and held_object.has_method("fire")


func has_sword() -> bool:
	return is_holding() and held_object is ArenaSword


func pick_up_nearest() -> void:
	if player.round_over or is_holding() or player.is_eliminated or player.is_attacking():
		return
	var nearest : RigidBody3D = null
	var nearest_distance : float = INF
	for body in pickup_area.get_overlapping_bodies():
		if body is RigidBody3D and not body.freeze and body.mass <= MAX_PICKUP_MASS:
			if body.has_method("fire") and body.ammo == 0:
				continue
			var distance : float = player.global_position.distance_to(body.global_position)
			if distance < nearest_distance:
				nearest = body
				nearest_distance = distance
	if nearest == null:
		return
	held_object = nearest
	saved_layer = nearest.collision_layer
	saved_mask = nearest.collision_mask
	nearest.linear_velocity = Vector3.ZERO
	nearest.angular_velocity = Vector3.ZERO
	nearest.freeze = true
	nearest.collision_layer = 0
	nearest.collision_mask = 0
	_sync_weapon()


# Also connected to the player's eliminated signal.
func drop_object(thrown := false) -> void:
	if not is_holding():
		return
	var body := held_object
	if has_gun():
		body.release_hand()
	held_object = null
	var forward := hold_point.global_position - player.global_position
	forward.y = 0.0
	forward = forward.normalized()
	body.angular_velocity = Vector3.ZERO
	if body is ArenaSword:
		body.prepare_release(player, forward, thrown)
	body.collision_layer = saved_layer
	body.collision_mask = saved_mask
	body.freeze = false
	body.sleeping = false
	body.linear_velocity = player.velocity
	if body is ArenaSword:
		body.spin_on_release(forward, thrown)
	if thrown and body.has_method("toss"):
		body.toss(forward, THROW_UPWARD_FORCE)
	elif thrown:
		body.apply_central_impulse(forward * throw_force + Vector3.UP * THROW_UPWARD_FORCE)
		if not body is ArenaSword:
			body.apply_torque_impulse(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 5.0)


func throw_object() -> void:
	if not player.round_over and is_holding() and not player.is_eliminated and not player.is_attacking():
		drop_object(true)
