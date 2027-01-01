class_name ArenaSword
extends "res://scripts/physics_object.gd"

# The GLB is centered on the rigid body. The blade points along local -Z.
@export var grip := Vector3(0, 0, 0.39)
@export_range(-180, 180) var grip_roll := 0.0
@export var head_hitbox: Shape3D
const PALM := Vector3(0, 0.04, -0.035)
const BLADE_CENTER := Vector3(0, 0, -0.15)

@export_group("Weapon physics")
@export_range(1, 40) var max_speed := 24.0
@export_range(1, 50) var max_spin := 26.0
@export_range(0, 30) var throw_spin := 19.0
@export_range(0, 10) var drop_spin := 4.0
@export_range(0, 10) var bounce_spin := 3.0
@export_group("Weapon combat")
@export_range(0, 2, 0.01) var swing_knockback_scale := 0.6
@export var swing_force := 16.0
@export var swing_lift := 4.5
@export_range(0.08, 0.35) var hit_radius := 0.17

var blade := CapsuleShape3D.new()


func _ready() -> void:
	super()
	blade.radius = hit_radius
	blade.height = 0.8 + hit_radius * 2.0
	body_entered.connect(_tumble)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	state.linear_velocity = state.linear_velocity.limit_length(max_speed)
	state.angular_velocity = state.angular_velocity.limit_length(max_spin)


func _tumble(_body: Node) -> void:
	if not freeze and previous_velocity.length() > minimum_hit_speed:
		angular_velocity = (angular_velocity + Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * bounce_spin).limit_length(max_spin)


func follow_hand(hand: BoneAttachment3D) -> void:
	# Strip the character's 10x import scale before applying offsets in meters.
	var pose := hand.global_transform.orthonormalized()
	var grip_basis := pose.basis * Basis.looking_at(Vector3(-0.88, 0.47, 0), Vector3.BACK)
	grip_basis = grip_basis.rotated(grip_basis.z, deg_to_rad(grip_roll))
	global_transform = Transform3D(grip_basis, pose * PALM - grip_basis * grip)


func prepare_release(player: CharacterBody3D, forward: Vector3, thrown: bool) -> void:
	# Clear the owner's capsule and floor before restoring collision, even mid-blend.
	var offset := global_position - player.global_position
	if thrown:
		global_position = player.global_position + forward + Vector3.UP * 0.95
	elif offset.dot(forward) < 1.0:
		global_position += forward * (1.0 - offset.dot(forward))
	global_position.y = maxf(global_position.y, player.global_position.y + 0.65)


func spin_on_release(forward: Vector3, thrown: bool) -> void:
	var spin := throw_spin if thrown else drop_spin
	angular_velocity = (forward.cross(Vector3.UP) + Vector3.UP * randf_range(-0.5, 0.5)).normalized() * spin


func sweep(previous: Transform3D, wielder: CharacterBody3D) -> void:
	# Bound tip travel per sample so even the fast spin cannot skip a thin target.
	var current := global_transform
	var turn := previous.basis.get_rotation_quaternion().angle_to(current.basis.get_rotation_quaternion())
	var travel := previous.origin.distance_to(current.origin) + turn * 0.55
	var samples := maxi(1, ceili(travel / hit_radius))
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = head_hitbox if head_hitbox else blade
	var alignment := Basis.IDENTITY if head_hitbox else Basis(Vector3.RIGHT, PI / 2)
	query.collision_mask = 3
	query.exclude = [wielder.get_rid(), get_rid()]
	var space := get_world_3d().direct_space_state
	for i in range(1, samples + 1):
		var pose := previous.interpolate_with(current, float(i) / samples)
		query.transform = pose * Transform3D(alignment, BLADE_CENTER)
		for result in space.intersect_shape(query):
			wielder.strike(result.collider, swing_force, swing_lift, swing_knockback_scale)
