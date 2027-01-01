extends Node3D

var dust := CPUParticles3D.new()
var streaks := CPUParticles3D.new()


func _ready() -> void:
	for effect in [dust, streaks]:
		var trail: bool = effect == streaks
		var shape := BoxMesh.new()
		shape.size = Vector3(0.018, 0.018, 0.52) if trail else Vector3.ONE * 0.085
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.albedo_color = Color("82dcff") if trail else Color("d8d1c9")
		shape.material = paint
		effect.mesh = shape
		effect.one_shot = true
		effect.emitting = false
		effect.amount = 10 if trail else 14
		effect.lifetime = 0.22 if trail else 0.35
		effect.explosiveness = 0.15 if trail else 0.74
		effect.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		effect.emission_box_extents = Vector3(0.4, 0.54, 0.1) if trail else Vector3(0.3, 0.02, 0.12)
		effect.position.y = 0.76 if trail else 0.06
		effect.direction = Vector3.BACK if trail else Vector3(0, 1, 1)
		effect.spread = 4 if trail else 42
		effect.initial_velocity_min = 1.0
		effect.initial_velocity_max = 2.4
		effect.gravity = Vector3.ZERO if trail else Vector3.DOWN * 5
		effect.scale_amount_curve = Curve.new()
		effect.scale_amount_curve.add_point(Vector2(0, 1))
		effect.scale_amount_curve.add_point(Vector2(1, 0))
		add_child(effect)


func burst(direction: Vector3, grounded: bool) -> void:
	global_basis = Basis.looking_at(direction)
	streaks.restart()
	if grounded:
		dust.restart()
