extends Node3D

signal ceremony_finished
const BUTTON_FALLBACK := 10.0
const BUTTON_AFTER_LANDING := 2.0
enum Coronation { FIRST, DEFENSE, TRANSFER }
const POP_DURATION := 0.8
const GOLD := Color("ffbf24")
const INK := Color("251838")

var next_button: Button
var button_timer: Timer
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
var attached := false
var started := false
var launch: Vector3
var coronation := Coronation.FIRST
var takeoff_time := 2.2
var landing_time := 5.2
var departed := false
var launch_basis: Basis
var launch_scale: Vector3
var pop_top: Vector3


func _ready() -> void:
	set_process(false)
	for body in get_tree().get_nodes_in_group("players"):
		_watch(body)
	get_tree().node_added.connect(_watch)


func _watch(body: Node) -> void:
	if body.has_signal("round_won") and is_ancestor_of(body):
		body.round_won.connect(_declare.bind(body))


func _make_crown(parent: Node3D) -> void:
	crown = crown_model.instantiate() if crown_model else _diadem()
	crown.name = "ChampionCrown"
	parent.add_child(crown)


func _restore_champion(path: NodePath) -> void:
	# The host sends this together with the round layout, including for new peers.
	get_node("/root/Global").champion_path = path
	if path.is_empty():
		return
	var champion := get_node_or_null(path) as CharacterBody3D
	if champion and champion.is_in_group("players"):
		_make_crown(_head_anchor(champion))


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
	# This reliable authority RPC runs on every peer. Keep the existing crown
	# on the previous head until takeoff, even during the elimination tumble.
	get_node("/root/Global").champion_path = path
	started = true
	_prepare_next_game()
	$ground.set_physics_process(false)
	$SpectatorCamera.begin_ceremony()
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
	add_child(pedestal)
	if not is_instance_valid(crown):
		_make_crown(self)
		anchor = _head_anchor(winner)
	elif winner.is_ancestor_of(crown):
		coronation = Coronation.DEFENSE
		anchor = crown.get_parent()
		takeoff_time = 1.35
		landing_time = 2.65
	else:
		coronation = Coronation.TRANSFER
		anchor = _head_anchor(winner)
		takeoff_time = 1.6
	_banner(winner.player_name if winner.player_name else winner.name)
	launch = center + Vector3.UP * 1.65
	_process(0.0)
	set_process(true)


func _head_anchor(player: CharacterBody3D) -> Node3D:
	var skeleton := player.find_child("Skeleton3D", true, false) as Skeleton3D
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
		# Clemens tumbles by rotating the mesh independently of the capsule.
		var model := player.get_node_or_null("Charakter1Hair") as MeshInstance3D
		var head_pos: Vector3 = Vector3.UP * (player.player_collision.shape.height - 0.065)
		if model:
			model.add_child(socket)
			socket.position = model.to_local(player.to_global(head_pos))
		else:
			player.add_child(socket)
			socket.position = head_pos
		socket.scale = Vector3.ONE * 0.82
	return socket


func _transfer(t: float) -> void:
	if not departed:
		departed = true
		crown.reparent(self, true)
		launch = crown.global_position
		launch_basis = crown.global_basis.orthonormalized()
		launch_scale = crown.global_basis.get_scale()
		# The previous champion can already be several metres below the disk.
		pop_top = launch
		pop_top.y = maxf(launch.y + 2.1, center.y + 2.6)

	var pop := smoothstep(0.0, POP_DURATION, t)
	var travel := smoothstep(POP_DURATION, landing_time - takeoff_time, t)
	var end := anchor.global_position
	var side := (end - pop_top).cross(Vector3.UP).normalized()
	var arc := Vector3.UP * 3.2 + side * 1.15
	crown.global_position = launch.lerp(pop_top, pop).lerp(end, travel) + arc * sin(PI * travel)
	var spin := Basis.from_euler(Vector3(TAU * 2 * travel, TAU * (pop + 3 * travel), 0.48 * sin(TAU * 3 * travel)))
	var tilt := launch_basis.slerp(Basis.IDENTITY, pop)
	var settle := smoothstep(0.75, 1.0, travel)
	crown.global_basis = (spin * tilt).slerp(anchor.global_basis.orthonormalized(), settle)
	crown.scale = launch_scale.lerp(anchor.global_basis.get_scale(), travel)


func _process(delta: float) -> void:
	elapsed += delta

	if not is_instance_valid(winner):
		return

	var rise := clampf(elapsed / 1.15, 0, 1)
	var sink := smoothstep(3.2, 4.2, elapsed)
	pedestal.global_position = center + Vector3.UP * (pow(rise - 1, 3) + 1.9 * rise * pow(1 - rise, 2) - sink) * 1.15
	pedestal.visible = elapsed < 4.2
	if elapsed < takeoff_time:
		if coronation != Coronation.FIRST:
			return
		crown.global_position = pedestal.global_position + Vector3.UP * (1.42 + 0.23 * rise + 0.09 * sin(elapsed * TAU / 1.1))
		crown.rotation.y = TAU * elapsed / takeoff_time
	elif elapsed < landing_time:
		var t := (elapsed - takeoff_time) / (landing_time - takeoff_time)
		var u := smoothstep(0, 1, t)
		if coronation == Coronation.DEFENSE:
			# Stay relative to the moving winner throughout the little hop.
			crown.position.y = 1.15 * sin(PI * t)
			crown.rotation = Vector3(0, TAU * 2 * u, 0.4 * sin(TAU * 2 * u))
			return
		if coronation == Coronation.TRANSFER:
			_transfer(elapsed - takeoff_time)
			return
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
			if crown.get_parent() != anchor:
				crown.reparent(anchor, false)
			crown.transform = Transform3D.IDENTITY
			if crown.get_parent() == anchor and button_timer.time_left > BUTTON_AFTER_LANDING:
				button_timer.start(BUTTON_AFTER_LANDING)
			_shower(winner, GOLD, 42, true)
			for color in [Color("de3052"), Color("26bddd"), GOLD]:
				_shower(winner, color, 24, false)
		var age := elapsed - landing_time
		crown.position.y = 0.32 * absf(sin(age * 11)) * exp(-3.1 * age)
		crown.rotation.z = 0.32 * sin(age * 15) * exp(-3.6 * age)


func _banner(display_name: String) -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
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
	next_button.hide()
	ceremony_finished.emit()


func _show_next_game() -> void:
	if finished:
		return
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	next_button.show()
	next_button.scale = Vector2.ONE * 0.8
	_scale_button(1.0, 0.24)


func _prepare_next_game() -> void:
	# Keep the round controls independent of the animation and player HUDs.
	var layer := CanvasLayer.new()
	layer.name = "NextGameUI"
	layer.layer = 100
	add_child(layer)
	button_timer = Timer.new()
	button_timer.one_shot = true
	layer.add_child(button_timer)
	button_timer.timeout.connect(_show_next_game)
	button_timer.start(BUTTON_FALLBACK)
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
	next_button.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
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
