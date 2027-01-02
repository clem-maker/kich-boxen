extends Node3D

enum Kind { SPEED, DASH, SHIELD }
const COLORS := [Color("ffdb28"), Color("d976ff"), Color("45caff")]
const LABELS := ["SPEED BOOST", "DASH FULL", "SHIELD"]
const DURATION := 10.0
const BUBBLE := preload("res://scripts/power_shield.gdshader")

var remaining := {}
var trail: CPUParticles3D
var shield: MeshInstance3D
var burst: CPUParticles3D
@onready var player := get_parent() as CharacterBody3D


func speed_factor() -> float:
	return 1.5 if remaining.has(Kind.SPEED) else 1.0


func impact_factor() -> float:
	return 0.2 if remaining.has(Kind.SHIELD) else 1.0


func activate(kind: int, duration := DURATION) -> void:
	if player.is_eliminated or player.round_over:
		return
	match kind:
		Kind.SPEED:
			if not trail:
				trail = sparks(COLORS[kind], false)
				add_child(trail)
		Kind.DASH:
			if not player.has_method("refill_dash"):
				return
			player.refill_dash()
			if not burst:
				burst = sparks(COLORS[kind], true)
				add_child(burst)
				burst.position.y = 0.8
			burst.restart()
			duration = 0.8 # Only the HUD flash persists.
		Kind.SHIELD:
			if not shield:
				shield = MeshInstance3D.new()
				var sphere := SphereMesh.new()
				sphere.radius = 1.05
				sphere.height = 2.1
				sphere.radial_segments = 32
				sphere.rings = 16
				shield.mesh = sphere
				var paint := ShaderMaterial.new()
				paint.shader = BUBBLE
				shield.material_override = paint
				shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(shield)
				shield.position.y = 0.92
			shield.show()
	remaining[kind] = duration


func clear() -> void:
	remaining.clear()
	if shield:
		shield.hide()
	if trail:
		trail.emitting = false
		trail.hide()
	if burst:
		burst.hide()


func _physics_process(delta: float) -> void:
	for kind in remaining.keys():
		remaining[kind] -= delta
		if remaining[kind] <= 0.00001:
			remaining.erase(kind)
	if shield:
		shield.visible = remaining.has(Kind.SHIELD)
	if trail:
		var travel := player.velocity.slide(Vector3.UP)
		trail.emitting = remaining.has(Kind.SPEED) and travel.length_squared() > 0.25
		if trail.emitting:
			trail.global_position = player.global_position + Vector3.UP * 0.65 - travel.normalized() * 0.32
			trail.global_basis = Basis.looking_at(travel)


static func sparks(tint: Color, pulse: bool) -> CPUParticles3D:
	var fx := CPUParticles3D.new()
	var shape := BoxMesh.new()
	shape.size = Vector3(0.045, 0.105, 0.045) if pulse else Vector3(0.032, 0.032, 0.26)
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.albedo_color = tint
	shape.material = paint
	fx.mesh = shape
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fx.emitting = false
	fx.one_shot = pulse
	fx.amount = 36 if pulse else 22
	fx.lifetime = 0.52 if pulse else 0.3
	fx.explosiveness = 0.94 if pulse else 0.0
	fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fx.emission_box_extents = Vector3(0.32, 0.38, 0.14)
	fx.direction = Vector3.UP if pulse else Vector3.BACK
	fx.spread = 95 if pulse else 12
	fx.initial_velocity_min = 1.0
	fx.initial_velocity_max = 3.8 if pulse else 2.0
	fx.gravity = Vector3.DOWN * 1.5
	fx.scale_amount_curve = Curve.new()
	fx.scale_amount_curve.add_point(Vector2(0, 1))
	fx.scale_amount_curve.add_point(Vector2.RIGHT)
	return fx
