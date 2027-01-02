extends Control

const BLUE := Color("44caff")
const DIM := Color("808ca4")
const INK := Color("121a31ef")
const GOLD := Color("ffd25d")
const BOLT := [Vector2(3,-21), Vector2(-14,3), Vector2(-3,3), Vector2(-7,21),
	Vector2(14,-5), Vector2(3,-5), Vector2(10,-21)]

var player: CharacterBody3D
var capacity := 0
var rounds := -1
var charges := -1


func _init(owner_body: CharacterBody3D) -> void:
	player = owner_body
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	visible = not player.round_over and not player.is_eliminated and player.spring_arm.get_node("Camera3D").current
	if not visible:
		return
	var ammo: int = player.carry.held_object.ammo if player.carry.has_gun() else -1
	var slots: int = player.carry.held_object.capacity if ammo >= 0 else 0
	if slots != capacity or ammo != rounds or charges != player.dash_charges or charges < player.DASH_CHARGES:
		capacity = slots
		rounds = ammo
		charges = player.dash_charges
		queue_redraw()


func _draw() -> void:
	if charges < 0:
		return
	var center := Vector2(size.x * 0.5, size.y - 72)
	for i in player.DASH_CHARGES:
		var pos := center + Vector2((i - 1) * 70, 0)
		var ready_charge: bool = i < charges
		if ready_charge:
			draw_circle(pos, 34, Color("29baff38"), true, -1, true)
		draw_circle(pos, 29, INK, true, -1, true)
		draw_arc(pos, 28, 0, TAU, 48, BLUE if ready_charge else DIM, 2, true)
		if i == charges:
			var progress: float = player.recharge_time / player.RECHARGE_TIME
			draw_arc(pos, 28, -PI/2, -PI/2 + TAU * progress, 48, BLUE, 4, true)
		var points := PackedVector2Array()
		for point in BOLT:
			points.append(pos + point)
		draw_colored_polygon(points, BLUE if ready_charge else DIM)

	if rounds >= 0:
		var base := center - Vector2(0, 68)
		var half := (capacity - 1) * 14.5 + 5.0
		draw_line(base - Vector2(half, 0), base + Vector2(half, 0), INK, 42, true)
		for side in [-1, 1]:
			draw_circle(base + Vector2(side * half, 0), 21, INK, true, -1, true)
		for i in capacity:
			var pos := base + Vector2((i - (capacity - 1) * 0.5) * 29, 0)
			var color := GOLD if i < rounds else DIM
			draw_circle(pos - Vector2(0, 7), 6, color, true, -1, true)
			draw_rect(Rect2(pos - Vector2(6, 7), Vector2(12, 14)), color)
			draw_rect(Rect2(pos + Vector2(-7, 9), Vector2(14, 4)), color)
