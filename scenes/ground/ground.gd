extends StaticBody3D

signal shrink_finished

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

var start_radius: float
var current_radius: float:
	get: return cylinder.radius * ground_collisionshape.global_basis.x.length()
var surface_y: float:
	get: return ground_collisionshape.global_position.y + cylinder.height * ground_collisionshape.global_basis.y.length() * 0.5

var cylinder: CylinderShape3D
var elapsed := 0.0
var mesh_size: Vector3


func _ready() -> void:
	mesh_size = ground_mesh.get_aabb().size
	cylinder = ground_collisionshape.shape.duplicate() as CylinderShape3D
	ground_collisionshape.shape = cylinder
	_resize(start_size)
	start_radius = current_radius


func _physics_process(delta: float) -> void:
	# The victory sequence stops this physics callback, including the visual shrink.
	elapsed += delta
	var progress := clampf(elapsed / maxf(shrink_duration, 0.001), 0.0, 1.0)
	_resize(start_size.lerp(end_size, progress))
	if progress >= 1.0:
		set_physics_process(false)
		shrink_finished.emit()


func _resize(size: Vector3) -> void:
	ground_mesh.scale = size
	cylinder.radius = mesh_size.x * size.x * 0.5
	cylinder.height = mesh_size.y * size.y
