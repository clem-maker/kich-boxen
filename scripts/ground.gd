extends StaticBody3D

#region export variables
@export_group("shrink values")
@export_subgroup("size_values")
@export var start_size : Vector3 = Vector3(2,2,2)
@export var end_size : Vector3 = Vector3(.5,.5,.5)
@export_subgroup("","")
@export var shrink_duration : float = 50

@export_group("nodes")
@export var ground_mesh: MeshInstance3D
@export var ground_collisionshape: CollisionShape3D

#endregion


func _ready() -> void:
	ground_mesh.scale = start_size
	var shrink_ground : Tween = create_tween()
	shrink_ground.tween_property(ground_mesh,"scale",end_size,shrink_duration)
	shrink_ground.set_ease(Tween.EASE_OUT)
	ground_collisionshape.shape.radius = ground_mesh.scale.x * 10
