extends Skeleton3D

const WOBBLE_STRENGTH : float = 1.2
const WOBBLE_SPEED : float = 5.0
const BODY_FLOP : float = 0.8
const LOOSENESS : float = 6.0
const GROUND_FLOP_ANGLE : float = 90.0
const GROUND_WOBBLE_STRENGTH : float = 0.25
const GROUND_TRANSITION_SPEED : float = 7.0

# Reihenfolge wichtig: "forearm" vor "arm", "upleg" vor "leg"
const LIMB_STRENGTHS : Dictionary = {
	"hand": 0.7, "forearm": 1.3, "arm": 1.4, "upleg": 0.9, "leg": 1.2,
	"foot": 0.6, "head": 0.7, "neck": 0.4, "spine": 0.35
}

@onready var player : CharacterBody3D = $"../../.."
@onready var original_rotation : Vector3 = rotation
@onready var hips : int = find_bone("mixamorig_Hips")

var elapsed_time : float = 0.0
var previous_velocity : Vector3
var body_sway : Vector3
var was_on_floor : bool = false
var landing_side : float = 1.0

var bone_strengths : Dictionary = {}
var base_rotations : Dictionary = {}
var bone_offsets : Dictionary = {}

func _ready() -> void:
	set_process(false)
	player.eliminated.connect(activate_ghost)

func activate_ghost() -> void:
	if is_processing():
		return
	set_process(true)
	previous_velocity = player.velocity

	var animation_player := player.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation_player:
		animation_player.active = false

	for i in get_bone_count():
		var strength := get_limb_strength(get_bone_name(i).to_lower())
		if strength > 0.0:
			bone_strengths[i] = strength
			base_rotations[i] = get_bone_pose_rotation(i)
			bone_offsets[i] = Quaternion.IDENTITY

func get_limb_strength(bone_name: String) -> float:
	for part in LIMB_STRENGTHS:
		if part in bone_name:
			return LIMB_STRENGTHS[part]
	return 0.0

func _process(delta: float) -> void:
	if player.death_time < player.DEATH_DURATION:
		rotation.x = original_rotation.x + player.death_roll()
		_anchor_hips()
		previous_velocity = player.velocity
		return

	elapsed_time += delta
	var on_floor := player.is_on_floor()
	var movement_factor := clampf(player.velocity.length() / 10.0, 0.2, 2.0)

	if on_floor and not was_on_floor:
		landing_side = [-1.0, 1.0].pick_random()
	was_on_floor = on_floor

	rotate_body(delta, movement_factor, on_floor)
	_anchor_hips()
	wobble_limbs(delta, movement_factor, on_floor)

func rotate_body(delta: float, movement_factor: float, on_floor: bool) -> void:
	var acceleration := player.velocity - previous_velocity
	previous_velocity = player.velocity

	var target_sway := Vector3(
		sin(elapsed_time * 3.0) * BODY_FLOP,
		sin(elapsed_time * 2.0) * 0.3,
		cos(elapsed_time * 4.0) * BODY_FLOP
	) * movement_factor
	target_sway.x += clampf(-acceleration.y * 0.04, -1.0, 1.0)
	body_sway = body_sway.lerp(target_sway, minf(delta * 4.0, 1.0))

	var target := original_rotation + body_sway
	if on_floor: # liegt auf der Arena
		target = original_rotation + Vector3(
			deg_to_rad(GROUND_FLOP_ANGLE) * landing_side,
			sin(elapsed_time * 1.5) * 0.1,
			sin(elapsed_time * 2.0) * 0.12
		)

	var blend := minf(delta * GROUND_TRANSITION_SPEED, 1.0)
	for axis in 3:
		rotation[axis] = lerp_angle(rotation[axis], target[axis], blend)

func wobble_limbs(delta: float, movement_factor: float, on_floor: bool) -> void:
	var time := elapsed_time * WOBBLE_SPEED

	for i in bone_strengths:
		var amount : float = bone_strengths[i] * WOBBLE_STRENGTH * movement_factor
		if on_floor:
			amount *= GROUND_WOBBLE_STRENGTH
		amount = minf(amount, 1.5)

		var phase : float = i * 1.7
		var wobble := Vector3(
			sin(time + phase),
			cos(time * 0.7 + phase) * 0.4,
			sin(time * 1.2 + phase) * 0.6
		) * amount

		bone_offsets[i] = bone_offsets[i].slerp(Quaternion.from_euler(wobble), minf(delta * LOOSENESS, 1.0))
		set_bone_pose_rotation(i, (base_rotations[i] * bone_offsets[i]).normalized())

# Hüfte bleibt in der Mitte der Capsule (inkl. Model-Scale)
func _anchor_hips() -> void:
	global_position = player.player_collision.global_position - global_basis * get_bone_global_pose(hips).origin
