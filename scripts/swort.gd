extends Area3D

signal hit(body_path : NodePath)
@export var knockback = 10

func _on_body_entered(body: Node3D) -> void:
	hit.emit(body.get_path())
