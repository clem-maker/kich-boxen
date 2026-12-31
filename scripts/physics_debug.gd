
extends Node

@onready var player: CharacterBody3D = get_parent()

var last_floor: bool = false
var last_velocity_y: float = 0.0
var last_returning: bool = false


func _physics_process(_delta: float) -> void:

	if not player.get("is_eliminated"):
		return

	var grounded := player.is_on_floor()
	var returning: bool = player.get("returning_from_void")

	if grounded != last_floor \
	or returning != last_returning \
	or (player.velocity.y > 1.0 and last_velocity_y <= 0.0):

		print(
			"Y: ", player.global_position.y,
			" | Speed Y: ", player.velocity.y,
			" | On Floor: ", grounded,
			" | Returning: ", returning,
			" | Arena Y: ", player.call("get_arena_surface_y")
		)

		for i in range(player.get_slide_collision_count()):

			var collision := player.get_slide_collision(i)

			print("Collision: ", collision.get_collider())

	last_floor = grounded
	last_velocity_y = player.velocity.y
	last_returning = returning
