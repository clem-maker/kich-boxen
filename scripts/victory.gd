extends Node3D

signal ceremony_finished
const DURATION := 30.0
const LAND := 5.2
const GOLD := Color("ffbf24")
const INK := Color("251838")

const BUTTON_TIME := LAND + 1.2
var next_button: Button
var button_tween: Tween
var finished := false
@export var pedestal_model: PackedScene
@export var crown_model: PackedScene

var winner: CharacterBody3D
var elapsed := 0.0
var center: Vector3
var pedestal: Node3D
var crown: Node3D
var anchor: Node3D
var camera: Camera3D
var attached := false
var started := false
var launch: Vector3


func _ready() -> void:
	set_process(false)
	for body in get_tree().get_nodes_in_group("players"):
		_watch(body)
	get_tree().node_added.connect(_watch)


func _watch(body: Node) -> void:
	if body.has_signal("round_won") and is_ancestor_of(body):
		body.round_won.connect(_declare.bind(body))


func _declare(body: CharacterBody3D) -> void:
	if started or body.is_eliminated or not is_multiplayer_authority():
		return
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_begin.rpc(get_path_to(body))
	else:
		_begin(get_path_to(body))


@rpc("authority", "call_local", "reliable")
func _begin(path: NodePath) -> void:
	if started:
		return
	winner = get_node(path)
	started = true
	$ground.set_physics_process(false)
	for body in get_tree().get_nodes_in_group("players"):
		if is_ancestor_of(body):
			body.end_round(body == winner)
	for body in find_children("*", "RigidBody3D", true, false):
		body.hide()
		body.freeze = true
		body.collision_layer = 0
		body.collision_mask = 0

	center = $ground.global_position
	center.y = winner.get_arena_surface_y()
	# Leave room for the pedestal when a round ends at the very center.
	if (winner.global_position - center).slide(Vector3.UP).length() < 1.3:
		winner.global_position.x = center.x - 1.4
		winner.global_position.z = center.z
	pedestal = pedestal_model.instantiate() if pedestal_model else _podium()
	crown = crown_model.instantiate() if crown_model else _diadem()
	add_child(pedestal)
	add_child(crown)
	anchor = _head_anchor()
	camera = Camera3D.new()
	camera.fov = 49
	add_child(camera)
	camera.make_current()
	_banner(winner.player_name if winner.player_name else winner.name)
	launch = center + Vector3.UP * 1.65
	_process(0.0)
	set_process(true)


func _head_anchor() -> Node3D:
	var skeleton := winner.find_child("Skeleton3D", true, false) as Skeleton3D
	var socket := Node3D.new()
	socket.name = "CrownSocket"
	if skeleton and skeleton.find_bone("mixamorig_Head") >= 0:
		var head := BoneAttachment3D.new()
		skeleton.add_child(head)
		head.bone_name = "mixamorig_Head"
		head.add_child(socket)
		var unit := 1.0 / skeleton.global_basis.y.length()
		socket.scale = Vector3.ONE * unit
		socket.position = Vector3(0, 0.16, 0) * unit
	else:
		winner.add_child(socket)
		socket.position.y = winner.player_collision.shape.height - 0.065
		socket.scale = Vector3.ONE * 0.82
	return socket


func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= DURATION - 0.000001:
		set_process(false)
		if multiplayer.is_server():
			get_node("/root/Global").next_game()
		return
	if elapsed >= BUTTON_TIME and not next_button.visible:
		next_button.show()
		if multiplayer.is_server():
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		next_button.scale = Vector2.ONE * 0.8
		_scale_button(1.0, 0.24)

	if not is_instance_valid(winner):
		return

	var rise := clampf(elapsed / 1.15, 0, 1)
	var sink := smoothstep(3.2, 4.2, elapsed)
	pedestal.global_position = center + Vector3.UP * (pow(rise - 1, 3) + 1.9 * rise * pow(1 - rise, 2) - sink) * 1.15
	pedestal.visible = elapsed < 4.2
	if elapsed < 2.2:
		crown.global_position = pedestal.global_position + Vector3.UP * (1.42 + 0.23 * rise + 0.09 * sin(elapsed * TAU / 1.1))
		crown.rotation.y = TAU * elapsed / 2.2
	elif elapsed < LAND:
		var t := (elapsed - 2.2) / (LAND - 2.2)
		var u := smoothstep(0, 1, t)
		var target := anchor.global_position
		var forward := (target - launch).slide(Vector3.UP).normalized()
		if forward.is_zero_approx():
			forward = Vector3.RIGHT
		var arc := Vector3.UP * 2.15 + forward.cross(Vector3.UP) * 0.85
		var overshoot := sin(PI * smoothstep(0.62, 1.0, t))
		crown.global_position = launch.lerp(target, u) + arc * sin(PI * t) + forward * overshoot * 0.78
		var flips := Basis.from_euler(Vector3(TAU * 2 * u, TAU * 3 * u, 0.42 * sin(5 * PI * t)))
		var settle := smoothstep(0.82, 1, t)
		crown.global_basis = flips.slerp(anchor.global_basis.orthonormalized(), settle)
		crown.scale = Vector3.ONE.lerp(anchor.global_basis.get_scale(), settle)
	else:
		if not attached:
			attached = true
			crown.reparent(anchor, false)
			crown.transform = Transform3D.IDENTITY
			_shower(winner, GOLD, 42, true)
			for color in [Color("de3052"), Color("26bddd"), GOLD]:
				_shower(winner, color, 24, false)
		var age := elapsed - LAND
		crown.position.y = 0.32 * absf(sin(age * 11)) * exp(-3.1 * age)
		crown.rotation.z = 0.32 * sin(age * 15) * exp(-3.6 * age)

	# Follow the flight, then frame the winner even when the local player lost.
	var focus := crown.global_position.lerp(winner.global_position + Vector3.UP * 0.95, smoothstep(4.3, 5.9, elapsed))
	focus.y -= 0.28 * (1.0 - smoothstep(3.9, 5.9, elapsed))
	var arc_framing := sin(PI * clampf((elapsed - 2.2) / (LAND - 2.2), 0, 1))
	focus.y -= arc_framing * 0.7
	var angle := 0.55 * cos(elapsed * 0.65)
	camera.global_position = focus + Vector3(0, 1.1, 4.15 + arc_framing * 2.0).rotated(Vector3.UP, angle)
	camera.look_at(focus)
	if elapsed >= 7.0 and camera.current:
		var own_camera := winner.get_node_or_null("CameraPivot/SpringArm3D/Camera3D") as Camera3D
		if own_camera and winner.is_multiplayer_authority():
			own_camera.make_current()


func _banner(display_name: String) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_add_next_button(layer)
	var stack := VBoxContainer.new()
	layer.add_child(stack)
	stack.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	stack.grow_horizontal = Control.GROW_DIRECTION_BOTH
	stack.position.y = 36
	stack.add_theme_constant_override("separation", -8)
	for title in [true, false]:
		var label := Label.new()
		label.text = "WINNER!" if title else display_name
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 68 if title else 42)
		label.add_theme_color_override("font_color", GOLD if title else Color.WHITE)
		label.add_theme_color_override("font_outline_color", INK)
		label.add_theme_constant_override("outline_size", 14 if title else 10)
		stack.add_child(label)
	var tween := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(stack, "position:y", 36.0, 0.65).from(-180.0)


func finish_ceremony() -> void:
	if not started or finished:
		return
	finished = true
	set_process(false)
	next_button.disabled = true
	ceremony_finished.emit()


func _add_next_button(layer: CanvasLayer) -> void:
	next_button = Button.new()
	layer.add_child(next_button)
	next_button.hide()
	next_button.text = "NEXT GAME"
	next_button.focus_mode = Control.FOCUS_NONE
	next_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	next_button.add_theme_font_size_override("font_size", 36)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = {"normal": GOLD, "hover": Color("ffdb67"), "pressed": Color("f6a31c"), "disabled": Color("dfd6ed")}[state]
		style.set_corner_radius_all(24)
		style.set_border_width_all(5)
		style.border_width_bottom = 10
		style.border_color = INK
		next_button.add_theme_stylebox_override(state, style)
		var font_key: String = "font_color" if state == "normal" else "font_" + state + "_color"
		next_button.add_theme_color_override(font_key, INK)
	next_button.size = Vector2(330, 90)
	next_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	next_button.offset_left = -165
	next_button.offset_right = 165
	next_button.offset_top = -158
	next_button.offset_bottom = -68
	next_button.pivot_offset = next_button.size / 2
	if not multiplayer.is_server():
		next_button.disabled = true
		next_button.tooltip_text = "Only the host can start the next game."
		next_button.mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	next_button.mouse_entered.connect(_scale_button.bind(1.06, 0.15))
	next_button.mouse_exited.connect(_scale_button.bind(1.0, 0.15))
	next_button.button_down.connect(_scale_button.bind(0.94, 0.08))
	next_button.button_up.connect(_scale_button.bind(1.0, 0.1))
	next_button.pressed.connect(get_node("/root/Global").next_game)


func _scale_button(amount: float, duration: float) -> void:
	if button_tween:
		button_tween.kill()
	button_tween = next_button.create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	button_tween.tween_property(next_button, "scale", Vector2.ONE * amount, duration)


func _shower(parent: Node3D, color: Color, count: int, sparks: bool) -> void:
	var particles := CPUParticles3D.new()
	var piece := BoxMesh.new()
	piece.size = Vector3.ONE * 0.034 if sparks else Vector3(0.045, 0.085, 0.012)
	piece.material = _paint(color)
	particles.mesh = piece
	particles.amount = count
	particles.lifetime = 1.1 if sparks else 3.2
	particles.one_shot = sparks
	particles.explosiveness = 1.0 if sparks else 0.35
	particles.direction = Vector3.UP
	particles.spread = 65
	particles.initial_velocity_min = 1.4
	particles.initial_velocity_max = 3.4
	particles.gravity = Vector3.DOWN * (6.0 if sparks else 2.6)
	particles.angular_velocity_min = -360
	particles.angular_velocity_max = 360
	particles.position.y = 1.6 if sparks else 2.3
	parent.add_child(particles)
	particles.emitting = true


func _paint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.33
	material.metallic = 0.35
	return material


func _ring(parent: Node3D, radius: float, height: float, y: float, color: Color) -> void:
	var shape := CylinderMesh.new()
	shape.radial_segments = 12
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = height
	shape.material = _paint(color)
	var part := MeshInstance3D.new()
	part.mesh = shape
	part.position.y = y
	parent.add_child(part)


func _podium() -> Node3D:
	var base := Node3D.new()
	_ring(base, 0.68, 0.14, 0.07, INK)
	_ring(base, 0.6, 0.09, 0.18, GOLD)
	_ring(base, 0.49, 0.62, 0.53, Color("633690"))
	_ring(base, 0.61, 0.11, 0.89, GOLD)
	_ring(base, 0.56, 0.09, 0.99, Color("b52549"))
	return base


func _diadem() -> Node3D:
	var base := Node3D.new()
	_ring(base, 0.215, 0.105, 0.054, GOLD)
	_ring(base, 0.228, 0.035, 0.016, Color("e68818"))
	for i in 8:
		var point := Node3D.new()
		base.add_child(point)
		point.rotation.y = i * TAU / 8
		var peak := PrismMesh.new()
		peak.size = Vector3(0.17, 0.175 if i % 2 == 0 else 0.12, 0.036)
		peak.material = _paint(GOLD)
		var tooth := MeshInstance3D.new()
		tooth.mesh = peak
		tooth.position = Vector3(0, 0.095 + peak.size.y / 2, 0.195)
		point.add_child(tooth)
		var gem := MeshInstance3D.new()
		var stone := BoxMesh.new()
		stone.size = Vector3(0.061, 0.061, 0.035)
		stone.material = _paint(Color("d40d41") if i % 2 == 0 else Color("009ebe"))
		gem.mesh = stone
		gem.rotation.z = PI / 4
		gem.position = Vector3(0, 0.084, 0.214)
		point.add_child(gem)
	return base
