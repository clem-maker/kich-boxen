extends "res://scripts/arena_body.gd"


var direction : Vector3
@export_group("movment")
@export var SPEED = 5.0
@export var player_adrian: CharacterBody3D


@onready var model: MeshInstance3D = $Charakter1Hair
@onready var mesh_center := model.get_aabb().get_center()


func _physics_process(delta: float) -> void:
	
	direction = player_adrian.position - position
	if not is_on_floor():direction.y = get_gravity().y
	var chase: Vector3 = direction.normalized() * SPEED * delta
	
	#rotation
	look_at(player_adrian.position)
	rotation.x = 0

	if not knockback_velocity.is_zero_approx() or velocity.y > 0.0:
		chase.y = velocity.y + get_gravity().y * delta
	velocity = chase + knockback_velocity
	move_and_slide()
	check_elimination()
