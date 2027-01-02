
extends Skeleton3D

# WOBBLE SETTINGS
@export var wobble_strength: float = 1.2
@export var wobble_speed: float = 5.0
@export var body_flop: float = 0.8
@export var looseness: float = 6.0

# GROUND SETTINGS
@export var ground_flop_angle: float = 90.0
@export var ground_wobble_strength: float = 0.25
@export var ground_transition_speed: float = 7.0

# PLAYER
@onready var player: CharacterBody3D = $"../../.."

var ghost_active: bool = false
var elapsed_time: float = 0.0

var animation_player: AnimationPlayer

var bone_rotations: Dictionary = {}
var bone_offsets: Dictionary = {}

var original_rotation: Vector3
var hips: int

var previous_velocity: Vector3 = Vector3.ZERO
var body_sway: Vector3 = Vector3.ZERO

var was_on_floor: bool = false
var landing_side: float = 1.0


# =========================
# READY
# =========================

func _ready() -> void:

	original_rotation = rotation
	hips = find_bone("mixamorig_Hips")

	animation_player = player.find_child(
		"AnimationPlayer", true, false
	) as AnimationPlayer

	player.connect(
		"eliminated",
		activate_ghost
	)


# =========================
# ACTIVATE DEAD BODY
# =========================

func activate_ghost() -> void:

	if ghost_active:
		return

	ghost_active = true

	if animation_player != null:

		animation_player.pause()
		animation_player.active = false

	for i in range(get_bone_count()):

		bone_rotations[i] = get_bone_pose_rotation(i)

		bone_offsets[i] = Quaternion.IDENTITY

	previous_velocity = player.velocity

	landing_side = (
		1.0 if randf() > 0.5 else -1.0
	)

# =========================
# UPDATE DEAD BODY
# =========================

func _process(delta: float) -> void:

	if not ghost_active:
		return

	if player.death_time < player.DEATH_DURATION:
		rotation.x = original_rotation.x + player.death_roll()
		_anchor_hips()
		previous_velocity = player.velocity
		return

	elapsed_time += delta

	var on_floor: bool = player.is_on_floor()

	var speed: float = player.velocity.length()

	var movement_factor := clampf(
		speed / 10.0,
		0.2,
		2.0
	)

	var acceleration := (
		player.velocity - previous_velocity
	)

	previous_velocity = player.velocity

	# Detect landing
	if on_floor and not was_on_floor:

		landing_side = (
			1.0 if randf() > 0.5 else -1.0
		)

	was_on_floor = on_floor

	# Body wobble in the air
	var target_sway := Vector3(
		sin(elapsed_time * 3.0) * body_flop,
		sin(elapsed_time * 2.0) * 0.3,
		cos(elapsed_time * 4.0) * body_flop
	)

	target_sway *= movement_factor

	target_sway.x += clampf(
		-acceleration.y * 0.04,
		-1.0,
		1.0
	)

	body_sway = body_sway.lerp(
		target_sway,
		clampf(delta * 4.0, 0.0, 1.0)
	)

	var target_body_rotation := (
		original_rotation + body_sway
	)

	# =========================
	# LYING ON THE ARENA
	# =========================

	if on_floor:

		target_body_rotation.x = (
			original_rotation.x
			+ deg_to_rad(ground_flop_angle)
			* landing_side
		)

		target_body_rotation.y = (
			original_rotation.y
			+ sin(elapsed_time * 1.5) * 0.1
		)

		target_body_rotation.z = (
			original_rotation.z
			+ sin(elapsed_time * 2.0) * 0.12
		)

	# Smooth body rotation
	var blend := clampf(
		delta * ground_transition_speed,
		0.0,
		1.0
	)

	rotation.x = lerp_angle(
		rotation.x,
		target_body_rotation.x,
		blend
	)

	rotation.y = lerp_angle(
		rotation.y,
		target_body_rotation.y,
		blend
	)

	rotation.z = lerp_angle(
		rotation.z,
		target_body_rotation.z,
		blend
	)

	# Anchor the pose at the capsule center in world space, including model scale.
	_anchor_hips()

	# =========================
	# LOOSE LIMBS
	# =========================

	for i in range(get_bone_count()):

		var bone_name := get_bone_name(i).to_lower()

		var strength: float = 0.0

		if "finger" in bone_name:
			continue

		elif "hand" in bone_name:
			strength = 0.7

		elif "forearm" in bone_name:
			strength = 1.3

		elif "arm" in bone_name:
			strength = 1.4

		elif "upleg" in bone_name:
			strength = 0.9

		elif "leg" in bone_name:
			strength = 1.2

		elif "foot" in bone_name:
			strength = 0.6

		elif "head" in bone_name:
			strength = 0.7

		elif "neck" in bone_name:
			strength = 0.4

		elif "spine" in bone_name:
			strength = 0.35

		if strength == 0.0:
			continue

		var phase := float(i) * 1.7

		var amount := (
			strength
			* wobble_strength
			* movement_factor
		)

		# Less wobble while lying still
		if on_floor:

			amount *= ground_wobble_strength

		amount = minf(amount, 1.5)

		var wobble := Vector3(

			sin(
				elapsed_time * wobble_speed + phase
			) * amount,

			cos(
				elapsed_time * wobble_speed * 0.7 + phase
			) * amount * 0.4,

			sin(
				elapsed_time * wobble_speed * 1.2 + phase
			) * amount * 0.6
		)

		var target_rotation := Quaternion.from_euler(
			wobble
		)

		var current_offset: Quaternion = bone_offsets[i]

		current_offset = current_offset.slerp(
			target_rotation,
			clampf(delta * looseness, 0.0, 1.0)
		)

		bone_offsets[i] = current_offset

		var base_rotation: Quaternion = bone_rotations[i]

		set_bone_pose_rotation(
			i,
			(base_rotation * current_offset).normalized()
		)


func _anchor_hips() -> void:
	global_position = player.player_collision.global_position - global_basis * get_bone_global_pose(hips).origin
