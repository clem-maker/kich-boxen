extends "res://scripts/physics_object.gd"

@export var throw_force := 14.0
@export var speed_limit := 22.0
@export var spin_limit := 35.0


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	state.linear_velocity = state.linear_velocity.limit_length(speed_limit)
	state.angular_velocity = state.angular_velocity.limit_length(spin_limit)


func toss(forward: Vector3, lift: float) -> void:
	apply_central_impulse(forward * throw_force + Vector3.UP * lift * mass * 0.55)
	angular_velocity = forward.cross(Vector3.UP) * 12.0
	previous_velocity = linear_velocity
