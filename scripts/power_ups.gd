extends Node3D

const Effects := preload("res://scripts/power_effects.gd")
const MODELS := [
	preload("res://assets/blender modelle/powers/SpeedBoost.obj"),
	preload("res://assets/blender modelle/powers/DashRecharge.obj"),
	preload("res://assets/blender modelle/powers/Shield.obj"),
]
const LIMIT := 3
const MARGIN := 0.65
const HEIGHT := 0.83

@onready var arena := get_node("../ground") as StaticBody3D
var pickups := {}
var sequence := 0
var rng := RandomNumberGenerator.new()
var wait: float
var query := PhysicsShapeQueryParameters3D.new()


func _ready() -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = 0.53
	query.shape = sphere
	query.collision_mask = 2
	wait = rng.randf_range(10.0, 15.0)


func _physics_process(delta: float) -> void:
	if get_parent().started:
		for item in pickups.values():
			item.queue_free()
		pickups.clear()
		set_physics_process(false)
		return

	var radius: float = arena.current_radius - MARGIN
	var host := multiplayer.is_server()
	for id in pickups.keys():
		var item: Node3D = pickups[id]
		item.global_position.y = arena.surface_y
		if host:
			var distance := (item.global_position - arena.global_position).slide(Vector3.UP).length()
			if distance > radius:
				_remove.rpc(id, NodePath())
			else:
				_check_contact(id, item)
	if not host:
		return
	wait -= delta
	if wait <= 0.0:
		wait = rng.randf_range(10.0, 15.0)
		if pickups.size() < LIMIT and radius > 0.0:
			_spawn_random(radius)


func _spawn_random(radius: float) -> void:
	for attempt in 24:
		var point := arena.global_position + Vector3.RIGHT.rotated(Vector3.UP, rng.randf_range(0, TAU)) * sqrt(rng.randf()) * radius
		point.y = arena.surface_y
		if pickups.values().any(func(item): return point.distance_to(item.global_position) < 1.6):
			continue
		query.transform.origin = point + Vector3.UP * HEIGHT
		if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			continue
		sequence += 1
		_spawn.rpc(sequence, rng.randi_range(0, MODELS.size() - 1), point)
		return


func _check_contact(id: int, item: Node3D) -> void:
	# A host-only sphere query never blocks movement, weapons or projectiles.
	query.transform.origin = item.get_node("Float").global_position
	for hit in get_world_3d().direct_space_state.intersect_shape(query):
		var body: Node = hit.collider
		if not body.is_in_group("players") or body.is_eliminated or body.round_over:
			continue
		if item.get_meta("kind") == Effects.Kind.DASH and not body.has_method("refill_dash"):
			continue
		_remove.rpc(id, get_parent().get_path_to(body))
		return


@rpc("authority", "call_local", "reliable")
func _remove(id: int, recipient: NodePath) -> void:
	if not pickups.has(id):
		return
	var item: Node3D = pickups[id]
	pickups.erase(id)
	item.queue_free()
	if not recipient.is_empty():
		var player := get_parent().get_node_or_null(recipient)
		if player:
			player.powers.activate(item.get_meta("kind"))


func send_state(peer: int) -> void:
	for id in pickups:
		var item: Node3D = pickups[id]
		_spawn.rpc_id(peer, id, item.get_meta("kind"), item.global_position)
	for body in get_tree().get_nodes_in_group("players"):
		for kind in body.powers.remaining:
			if kind != Effects.Kind.DASH:
				_restore.rpc_id(peer, get_parent().get_path_to(body), kind, body.powers.remaining[kind])


@rpc("authority", "call_remote", "reliable")
func _restore(path: NodePath, kind: int, seconds: float) -> void:
	get_parent().get_node(path).powers.activate(kind, seconds)


@rpc("authority", "call_local", "reliable")
func _spawn(id: int, kind: int, point: Vector3) -> void:
	if pickups.has(id) or get_parent().started:
		return
	var item := Node3D.new()
	item.set_meta("kind", kind)
	pickups[id] = item
	add_child(item)
	item.global_position = point
	var pivot := Node3D.new()
	pivot.name = "Float"
	item.add_child(pivot)
	pivot.position.y = HEIGHT
	var model := MeshInstance3D.new()
	model.mesh = MODELS[kind]
	var bounds := model.get_aabb()
	model.scale = Vector3.ONE * (0.95 / bounds.size.y)
	model.position = -bounds.get_center() * model.scale
	pivot.add_child(model)

	# Blender's MTL Kd values are linear. Preserve each material slot and
	# compensate for the two lightning meshes sharing the same imported color.
	for i in model.mesh.get_surface_count():
		var mat := model.mesh.surface_get_material(i).duplicate() as StandardMaterial3D
		var linear := mat.albedo_color
		if kind == Effects.Kind.DASH:
			linear = Color(0.693043, 0.021525, 0.800032)
		elif kind == Effects.Kind.SPEED:
			linear = Color(0.800023, 0.614736, 0.014381)
		mat.albedo_color = linear.linear_to_srgb()
		mat.emission_enabled = true
		mat.emission = mat.albedo_color
		mat.emission_energy_multiplier = 0.32
		model.set_surface_override_material(i, mat)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.46
	torus.outer_radius = 0.495
	torus.rings = 32
	torus.ring_segments = 6
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Effects.COLORS[kind]
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	torus.material = paint
	ring.mesh = torus
	ring.position.y = 0.035
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.add_child(ring)
	var glitter := Effects.sparks(Effects.COLORS[kind], false)
	glitter.amount = 12
	glitter.lifetime = 1.25
	glitter.direction = Vector3.UP
	glitter.gravity = Vector3.ZERO
	glitter.initial_velocity_min = 0.5
	glitter.initial_velocity_max = 1.25
	glitter.emission_box_extents = Vector3(0.4, 0.02, 0.4)
	glitter.mesh.size = Vector3.ONE * 0.052
	item.add_child(glitter)
	glitter.emitting = true
	var bob := pivot.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	bob.tween_property(pivot, "position:y", HEIGHT + 0.15, 0.85)
	bob.tween_property(pivot, "position:y", HEIGHT, 0.85)
	pivot.rotation.y = -PI / 2
	pivot.create_tween().set_loops().tween_property(pivot, "rotation:y", TAU, 4.2).as_relative()
