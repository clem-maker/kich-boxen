class_name ThrowableChair
extends "res://scripts/physics_object.gd"

@export_group("Chair")
@export_range(1, 100) var throw_force := 54.0
@export_range(0, 20) var throw_spin := 10.0
@export_range(1, 35) var speed_limit := 21.0
@export_range(1, 35) var spin_limit := 18.0


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	state.linear_velocity = state.linear_velocity.limit_length(speed_limit)
	state.angular_velocity = state.angular_velocity.limit_length(spin_limit)


func toss(forward: Vector3, lift: float) -> void:
	apply_central_impulse(forward * throw_force + Vector3.UP * lift)
	var axis := forward.cross(Vector3.UP) + Vector3.UP * randf_range(-0.65, 0.65)
	angular_velocity = axis.normalized() * throw_spin
	previous_velocity = linear_velocity
