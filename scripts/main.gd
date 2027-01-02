extends "res://scripts/victory.gd"

const ITEMS := {
	"Sword": preload("res://scenes/sword.tscn"),
	"Chair": preload("res://scenes/chair.tscn"),
	"RPG": preload("res://scenes/rpg.tscn"),
	"Gun": preload("res://scenes/gun.tscn"),
	"FryingPan": preload("res://scenes/frying_pan.tscn"),
	"Basketball": preload("res://scenes/basketball.tscn"),
	"BowlingBall": preload("res://scenes/bowling_ball.tscn"),
	"Untitled": preload("res://scenes/bowling_ball.tscn"),
}
var layout_seed: int
var spawned := false
var power_ups := preload("res://scripts/power_ups.gd").new()


func _ready() -> void:
	super()
	power_ups.name = "PowerUps"
	add_child(power_ups)
	if multiplayer.is_server():
		layout_seed = randi()
		_spawn(layout_seed, get_node("/root/Global").champion_path)
	else:
		_request_layout.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_layout() -> void:
	if multiplayer.is_server():
		var peer := multiplayer.get_remote_sender_id()
		_spawn.rpc_id(peer, layout_seed, get_node("/root/Global").champion_path)
		power_ups.send_state(peer)


@rpc("authority", "call_remote", "reliable")
func _spawn(value: int, champion: NodePath) -> void:
	if spawned or started:
		return
	spawned = true
	_restore_champion(champion)
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	var angle := rng.randf_range(0, TAU)
	var sector := TAU / ITEMS.size()
	var radius: float = $ground.current_radius
	var surface: float = $player_adrian.get_arena_surface_y()
	# Separate angular sectors, leaving the center, crate and rim clear.
	for key in ITEMS:
		var item: RigidBody3D = ITEMS[key].instantiate()
		item.name = key
		if key == "Untitled":
			# Same source as BowlingBall_LOD. Reuse its geometry with a heavier setup.
			item.mass = 7.0
			item.throw_force = 77.0
			item.maximum_knockback = 20.0
			item.physics_material_override = item.physics_material_override.duplicate()
			item.physics_material_override.bounce = 0.1
			item.physics_material_override.friction = 0.55
		var heading := angle + rng.randf_range(-0.2, 0.2) * sector
		angle += sector
		var direction := Vector3.RIGHT.rotated(Vector3.UP, heading)
		item.position = $ground.position + direction * rng.randf_range(radius * 0.26, radius * 0.77)
		if item.position.distance_to($object.position.slide(Vector3.UP)) < 2.2:
			item.position = $ground.position + direction * radius * 0.6
		item.rotation.y = rng.randf_range(0, TAU)
		var bottom := 0.0
		for child in item.get_children():
			if child is CollisionShape3D:
				var bounds: AABB = child.transform * child.shape.get_debug_mesh().get_aabb()
				bottom = minf(bottom, bounds.position.y)
		item.position.y = surface - bottom + 0.025
		add_child(item)
