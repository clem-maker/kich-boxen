extends "res://scripts/arena_body.gd"


var direction : Vector3
@export_group("movment")
@export var SPEED = 5.0
@export var player_adrian: CharacterBody3D


@onready var model: MeshInstance3D = $Charakter1Hair
@onready var mesh_center := model.get_aabb().get_center()


func _physics_process(delta: float) -> void:
	direction = player_adrian.position - position
	if not is_on_floor():
		direction.y = get_gravity().y
	velocity = direction.normalized() * SPEED * delta
	move_and_slide()
	check_elimination()
	
