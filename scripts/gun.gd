extends "res://scripts/physics_object.gd"

const Shot := preload("res://scripts/projectile.gd")
@export_range(0.1, 2.0) var shot_interval := 0.36
@export_range(4, 30) var shot_speed := 13.0
@export var shot_force := 5.0
@export var laser_range := 55.0
var cooldown := 0.0
var holder: CharacterBody3D


func follow_hand(hand: BoneAttachment3D, player: CharacterBody3D) -> void:
	holder = player
	# Keep the muzzle level while the animated palm moves.
	var palm := hand.global_transform.orthonormalized() * Vector3(0, 0.04, -0.035)
	global_basis = player.visual.global_basis
	global_position = palm - global_basis * Vector3(0, -0.14, -0.21)
	$Muzzle/Laser.visible = true


func release_hand() -> void:
	holder = null
	$Muzzle/Laser.visible = false


func _physics_process(delta: float) -> void:
	super(delta)
	cooldown = maxf(0, cooldown - delta)
	if not is_instance_valid(holder):
		return
	var start: Vector3 = $Muzzle.global_position
	var ray := PhysicsRayQueryParameters3D.create(start, start + global_basis.z * laser_range, 3, [get_rid(), holder.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	var length := start.distance_to(hit.get("position", ray.to))
	$Muzzle/Laser.scale.z = maxf(length, 0.001)
	$Muzzle/Laser.position.z = length * 0.5


func fire() -> void:
	if cooldown > 0 or not is_instance_valid(holder) or holder.round_over or holder.is_eliminated:
		return
	cooldown = shot_interval
	var shot := Shot.new()
	holder.get_parent().add_child(shot)
	shot.launch(holder, $Muzzle.global_transform, shot_speed, shot_force, laser_range)
