extends Camera3D

const TRANSITION := 1.5

var local_player: CharacterBody3D
var target: CharacterBody3D
var start: Transform3D
var elapsed := 0.0
var offset: Vector3
var focus: Vector3
var ceremony := false
var framed := false
var initial_fov: float
var stage_angle: float


func begin_ceremony() -> void:
	# Snapshot before the winner is moved clear of the pedestal.
	var previous := get_viewport().get_camera_3d()
	start = previous.global_transform if previous else global_transform
	initial_fov = previous.fov if previous else fov
	global_transform = start
	fov = initial_fov
	ceremony = true
	target = null
	make_current()


func _film_ceremony(delta: float) -> void:
	var stage := get_parent()
	if not is_instance_valid(stage.winner) or not is_instance_valid(stage.crown):
		return
	var time: float = stage.elapsed
	var approach := smoothstep(0.0, stage.takeoff_time - 0.1, time)
	var portrait := smoothstep(stage.landing_time, stage.landing_time + 2.0, time)
	var hero: Vector3 = stage.winner.global_position + Vector3.UP * 1.05
	if not framed:
		framed = true
		# Watch the flight from the side so the winner cannot obscure the launch.
		var radial: Vector3 = hero - stage.crown.global_position
		if radial.slide(Vector3.UP).length_squared() < 0.5:
			radial = hero - stage.center
		stage_angle = atan2(radial.x, radial.z) + PI * 0.5
		focus = stage.crown.global_position
	# Frame both the defender and the little hop above their head.
	var defense: bool = stage.coronation == stage.Coronation.DEFENSE
	var frame_hero := lerpf(0.52, 1.0, portrait) if defense else portrait
	var aim: Vector3 = stage.crown.global_position.lerp(hero, frame_hero)
	# Match the crown exactly during the fast climb out of the void.
	var follow := 1.0 - portrait * exp(-7.0 * delta)
	focus = focus.lerp(aim, follow)
	var angle := stage_angle + 0.7 * smoothstep(1.0, 8.0, time) + 0.6 * smoothstep(8.0, 30.0, time)
	var height := 0.95 * smoothstep(0.0, 1.2, focus.y - stage.center.y)
	var arm := Vector3(0, height, lerpf(5.1 if defense else 3.65, 4.6, portrait)).rotated(Vector3.UP, angle)
	var shot := Transform3D(Basis.looking_at(-arm), focus + arm)
	var view := start.interpolate_with(shot, approach)
	if start.origin.y < stage.center.y:
		view.origin.y = lerpf(start.origin.y, shot.origin.y, smoothstep(0.0, 0.85, time))
	global_transform = view
	fov = lerpf(initial_fov, 49.0, approach)


func _ready() -> void:
	_process(0.0)


func _local_camera() -> Camera3D:
	# Offline, Adrian and the bot both belong to the server. Prefer a player rig.
	var fallback: CharacterBody3D
	for body in get_tree().get_nodes_in_group("players"):
		if not get_parent().is_ancestor_of(body) or not body.is_multiplayer_authority():
			continue
		var rig := body.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if rig:
			local_player = body
			return rig
		if body.has_node("Camera3D"):
			fallback = body
	local_player = fallback
	return fallback.get_node("Camera3D") if fallback else null


func _alive(body: CharacterBody3D) -> bool:
	return is_instance_valid(body) and body.is_inside_tree() and not body.is_eliminated \
			and (not body.round_over or body.won_round)


func _next_target() -> CharacterBody3D:
	var clemens := get_node_or_null("../Charakter_clemens") as CharacterBody3D
	if _alive(clemens):
		return clemens
	for body in get_tree().get_nodes_in_group("players"):
		if get_parent().is_ancestor_of(body) and _alive(body):
			return body
	return null


func _process(delta: float) -> void:
	if ceremony:
		_film_ceremony(delta)
		return
	if not is_instance_valid(local_player) or not local_player.is_inside_tree() or not local_player.is_multiplayer_authority():
		var own := _local_camera()
		if not own:
			if not current:
				make_current()
			return
		target = null
		own.make_current()
	if _alive(local_player):
		return

	if not _alive(target):
		# Capture the current view even when a target dies midway through a blend.
		var previous := get_viewport().get_camera_3d()
		if previous:
			global_transform = previous.global_transform
			fov = previous.fov
		if not current:
			make_current()
		target = _next_target()
		if not target:
			return
		start = global_transform
		elapsed = 0.0
		focus = target.global_position + Vector3.UP * 1.05
		# Keep a stable viewing angle even when the bot turns to chase a player.
		offset = start.basis.z.slide(Vector3.UP).normalized() * 4.0 + Vector3.UP * 1.35

	elapsed = minf(elapsed + delta, TRANSITION)
	# Soften jumps and landing impacts without using the target's own camera.
	focus = focus.lerp(target.global_position + Vector3.UP * 1.05, 1.0 - exp(-10.0 * delta))
	var destination := Transform3D(Basis.looking_at(-offset), focus + offset)
	var weight := smoothstep(0.0, TRANSITION, elapsed)
	var view := start.interpolate_with(destination, weight)
	# Rise out of the void before crossing the platform rim.
	if start.origin.y < focus.y:
		view.origin.y = lerpf(start.origin.y, destination.origin.y, smoothstep(0.0, 0.7, elapsed))
	global_transform = view
