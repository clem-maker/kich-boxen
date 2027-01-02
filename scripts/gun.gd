extends "res://scripts/physics_object.gd"

const Shot := preload("res://scripts/projectile.gd")
const PALM := Vector3(0, 0.04, -0.035)

@export var grip := Vector3(0, -0.14, -0.21)
@export var projectile_scene: PackedScene
@export_range(1, 8) var capacity := 4
@export_range(0.1, 2.0) var shot_interval := 0.36
@export_range(4, 30) var shot_speed := 17.0
@export var shot_force := 5.0
@export var laser_range := 55.0
@export_range(1, 30) var aim_range := 18.0
@export_range(30, 540, 5, "degrees") var turn_speed := 230.0

@onready var ammo := capacity
@onready var laser := get_node_or_null("Muzzle/Laser") as MeshInstance3D
var cooldown := 0.0
var holder: CharacterBody3D
var target: CharacterBody3D
var aim := Basis.IDENTITY
var palm_position: Vector3
var exit_velocity: Vector3
var exit_delay := 0.0


func follow_hand(hand: BoneAttachment3D, player: CharacterBody3D) -> void:
	if holder != player:
		holder = player
		aim = player.visual.global_basis.orthonormalized()
	palm_position = hand.global_transform.orthonormalized() * PALM
	_place_in_hand()
	if laser:
		laser.visible = true


func _place_in_hand() -> void:
	global_transform = Transform3D(aim, palm_position - aim * grip)


func release_hand() -> void:
	holder = null
	target = null
	if laser:
		laser.visible = false


func _ray(start: Vector3, end: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start, end, 3, [get_rid(), holder.get_rid()])
	query.hit_from_inside = true
	return get_world_3d().direct_space_state.intersect_ray(query)


func _find_target() -> CharacterBody3D:
	var best: CharacterBody3D
	var best_distance := aim_range
	var view := holder.spring_arm.get_node("Camera3D") as Camera3D
	for body in get_tree().get_nodes_in_group("players"):
		if body == holder or body.is_eliminated or body.round_over or not body.is_visible_in_tree():
			continue
		var point: Vector3 = body.player_collision.global_position
		var distance := palm_position.distance_to(point)
		if distance > aim_range or not view.is_position_in_frustum(point):
			continue
		# Prefer the current target until another one is clearly closer.
		var score := distance * (0.8 if body == target else 1.0)
		if score >= best_distance:
			continue
		if _ray(palm_position, point).get("collider") != body:
			continue
		if _ray(view.global_position, point).get("collider") != body:
			continue
		best = body
		best_distance = score
	return best


func _physics_process(delta: float) -> void:
	super(delta)
	cooldown = maxf(0, cooldown - delta)
	if ammo == 0:
		if exit_delay > 0:
			exit_delay -= delta
			if exit_delay <= 0:
				linear_velocity = exit_velocity + Vector3.UP * linear_velocity.y
		if global_position.y < -8:
			queue_free()
		return
	if not is_instance_valid(holder):
		return

	target = _find_target()
	var desired: Basis = holder.visual.global_basis.orthonormalized()
	if target:
		var offset: Vector3 = target.player_collision.global_position - palm_position
		var horizontal := offset.slide(Vector3.UP)
		if horizontal.length_squared() > 0.0001:
			# The bore sits above the hand pivot. Compensate for that at close range.
			var height: float = $Muzzle.position.y - grip.y
			var pitch := atan2(offset.y, horizontal.length()) - asin(clampf(height / offset.length(), 0, 1))
			desired = Basis.looking_at(horizontal, Vector3.UP, true) * Basis(Vector3.RIGHT, -pitch)
	# Limit angular speed while still compensating for small movements of the animated hand.
	var angle := aim.get_rotation_quaternion().angle_to(desired.get_rotation_quaternion())
	var turn := deg_to_rad(turn_speed) * delta
	aim = desired if angle <= turn else aim.slerp(desired, turn / angle).orthonormalized()
	_place_in_hand()
	if not laser:
		return
	var start: Vector3 = $Muzzle.global_position
	var hit := _ray(start, start + aim.z * laser_range)
	var length := start.distance_to(hit.get("position", start + aim.z * laser_range))
	laser.scale.z = maxf(length, 0.001)
	laser.position.z = length * 0.5


func fire() -> void:
	if ammo == 0 or cooldown > 0.000001 or not is_instance_valid(holder) or holder.round_over or holder.is_eliminated:
		return
	cooldown = shot_interval
	ammo -= 1
	var shot := projectile_scene.instantiate() if projectile_scene else Shot.new()
	holder.get_parent().add_child(shot)
	shot.launch(holder, $Muzzle.global_transform, shot_speed, shot_force, laser_range)
	if ammo == 0:
		_eject()


func _eject() -> void:
	var player := holder
	var radial: Vector3 = (global_position - player.arena.global_position).slide(Vector3.UP)
	var outward: Vector3 = radial.normalized() if radial.length() > 0.1 else aim.z.slide(Vector3.UP).normalized()
	var distance: float = player.arena.current_radius - radial.length() + 2.5
	player.carry.drop_object()
	# The empty prop is purely visual. It must never enter pickup or impact queries.
	collision_layer = 0
	collision_mask = 0
	contact_monitor = false
	exit_delay = 0.25
	exit_velocity = outward * maxf(5, distance / 1.1)
	linear_velocity = Vector3.UP * 7.5
	angular_velocity = Vector3(randf_range(15, 23), randf_range(-18, 18), -14)
