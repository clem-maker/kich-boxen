
extends StaticBody3D

# Arena settings
@export var start_radius: float = 15.0
@export var minimum_radius: float = 2.0

# Timing
@export var start_delay: float = 10.0
@export var shrink_duration: float = 120.0

@onready var arena_mesh: MeshInstance3D = $MeshInstance3D
@onready var arena_collision: CollisionShape3D = $CollisionShape3D

var current_radius: float
var elapsed_time: float = 0.0

var cylinder_mesh: CylinderMesh
var cylinder_shape: CylinderShape3D


func _ready() -> void:

	cylinder_mesh = arena_mesh.mesh.duplicate() as CylinderMesh
	cylinder_shape = arena_collision.shape.duplicate() as CylinderShape3D

	arena_mesh.mesh = cylinder_mesh
	arena_collision.shape = cylinder_shape

	current_radius = start_radius

	update_arena()


func _physics_process(delta: float) -> void:

	elapsed_time += delta

	# Wait before shrinking
	if elapsed_time < start_delay:
		return

	# Calculate shrink progress
	var progress := clampf(
		(elapsed_time - start_delay) / maxf(shrink_duration, 0.01),
		0.0,
		1.0
	)

	current_radius = lerpf(
		start_radius,
		minimum_radius,
		progress
	)

	update_arena()

	if progress >= 1.0:
		set_physics_process(false)


func update_arena() -> void:

	# Shrink visible platform
	cylinder_mesh.top_radius = current_radius
	cylinder_mesh.bottom_radius = current_radius

	# Shrink collision
	cylinder_shape.radius = current_radius


func reset_arena() -> void:

	elapsed_time = 0.0
	current_radius = start_radius

	update_arena()

	set_physics_process(true)
