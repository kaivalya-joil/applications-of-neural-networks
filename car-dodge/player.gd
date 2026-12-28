
extends CharacterBody2D

signal moved

# AI control
var ai_control_enabled: bool = false
var ai_action: int = 1

@export var speed: float = 400.0
@export var acceleration: float = 3600.0
@export var friction: float = 4200.0

const START_POSITION := Vector2(300.0, 660.0)
const HALF_WIDTH: float = 24.0
const HALF_HEIGHT: float = 42.0
const LANES := [160.0, 300.0, 440.0]
const LANE_CHANGE_SPEED: float = 700.0

var current_lane: int = 1
var target_x: float = 300.0
const MAX_TILT: float = 0.11

var can_move: bool = true
var _has_moved: bool = false
func change_lane(direction: int) -> void:
	if not can_move:
		return

	current_lane = clampi(current_lane + direction, 0, 2)
	target_x = LANES[current_lane]
	
	

func set_ai_action(action: int) -> void:
	action = clampi(action, 0, 2)

	# Only react when the action changes.
	# Prevents repeated TCP messages from switching multiple lanes.
	if action != ai_action:
		if action == 0:
			change_lane(-1)
		elif action == 2:
			change_lane(1)

	ai_control_enabled = true
	ai_action = action


func disable_ai_control() -> void:
	ai_control_enabled = false
	ai_action = 1


func _ready() -> void:
	add_to_group("player")
	position = START_POSITION
	current_lane = 1
	target_x = LANES[current_lane]
	queue_redraw()


func reset_player() -> void:
	position = START_POSITION
	velocity = Vector2.ZERO
	rotation = 0.0
	current_lane = 1
	target_x = LANES[current_lane]
	can_move = true
	_has_moved = false
	ai_action = 1
	queue_redraw()


func get_half_height() -> float:
	return HALF_HEIGHT


func _physics_process(delta: float) -> void:
	if not can_move:
		velocity = Vector2.ZERO
		rotation = lerpf(rotation, 0.0, clampf(12.0 * delta, 0.0, 1.0))
		return

	# Keyboard controls
	if not ai_control_enabled:
		if Input.is_action_just_pressed("move_left"):
			change_lane(-1)
		elif Input.is_action_just_pressed("move_right"):
			change_lane(1)

	# Smooth movement towards the target lane
	var distance := target_x - position.x

	if absf(distance) < 1.0:
		position.x = target_x
		velocity.x = 0.0
	else:
		velocity.x = signf(distance) * minf(
			LANE_CHANGE_SPEED,
			absf(distance) / delta
		)

	velocity.y = 0.0
	move_and_slide()

	# Lock vertical position
	position.y = START_POSITION.y

	# Steering lean
	var target_rot := (velocity.x / LANE_CHANGE_SPEED) * MAX_TILT
	rotation = lerpf(
		rotation,
		target_rot,
		clampf(14.0 * delta, 0.0, 1.0)
	)

func _draw() -> void:
	# Soft headlight cones
	var left_beam := PackedVector2Array([
		Vector2(-15, -40), Vector2(-6, -40), Vector2(-2, -135), Vector2(-34, -135)
	])
	var right_beam := PackedVector2Array([
		Vector2(6, -40), Vector2(15, -40), Vector2(34, -135), Vector2(2, -135)
	])
	var beam_color := Color(1.0, 0.96, 0.72, 0.13)
	draw_colored_polygon(left_beam, beam_color)
	draw_colored_polygon(right_beam, beam_color)

	# Drop shadow
	_draw_round_rect(Rect2(-22, -37, 50, 84), Color(0.0, 0.0, 0.0, 0.38), 11, 10)

	# Four rubber wheels
	var wheel_color := Color(0.09, 0.09, 0.11, 1.0)
	var rim_color := Color(0.45, 0.48, 0.52, 1.0)
	for wx in [-26.0, 20.0]:
		for wy in [-28.0, 14.0]:
			_draw_round_rect(Rect2(wx, wy, 6, 16), wheel_color, 2, 2)
			draw_rect(Rect2(wx + (1.0 if wx < 0 else 3.0), wy + 5, 2, 6), rim_color)

	# Side mirrors
	_draw_round_rect(Rect2(-28, -14, 7, 5), Color(0.75, 0.12, 0.14, 1.0), 2, 2)
	_draw_round_rect(Rect2(21, -14, 7, 5), Color(0.75, 0.12, 0.14, 1.0), 2, 2)

	# Main chassis
	_draw_round_rect(Rect2(-23, -42, 46, 84), Color(0.86, 0.15, 0.17, 1.0), 12, 9)

	# Body highlight
	var body_style := StyleBoxFlat.new()
	body_style.bg_color = Color(0.95, 0.24, 0.24, 1.0)
	body_style.corner_radius_top_left = 10
	body_style.corner_radius_top_right = 10
	body_style.corner_radius_bottom_left = 8
	body_style.corner_radius_bottom_right = 8
	draw_style_box(body_style, Rect2(-20, -39, 40, 78))

	# Hood
	_draw_round_rect(Rect2(-16, -34, 32, 22), Color(0.88, 0.18, 0.2, 0.65), 6, 3)

	# Racing stripes
	var stripe_color := Color(0.97, 0.97, 0.98, 0.94)
	draw_rect(Rect2(-5.5, -40, 4, 80), stripe_color)
	draw_rect(Rect2(1.5, -40, 4, 80), stripe_color)

	# Windshield
	_draw_round_rect(Rect2(-16, -18, 32, 16), Color(0.11, 0.19, 0.28, 1.0), 5, 2)
	draw_line(Vector2(-12, -14), Vector2(-3, -6), Color(0.55, 0.78, 0.95, 0.45), 2.5)
	draw_line(Vector2(-7, -15), Vector2(0, -8), Color(0.55, 0.78, 0.95, 0.28), 1.5)

	# Rear window
	_draw_round_rect(Rect2(-14, 14, 28, 11), Color(0.10, 0.16, 0.24, 1.0), 2, 4)

	# Roof panel
	_draw_round_rect(Rect2(-15, -3, 30, 18), Color(0.76, 0.12, 0.14, 1.0), 3, 3)
	draw_rect(Rect2(-5.5, -3, 4, 18), Color(0.92, 0.92, 0.95, 0.85))
	draw_rect(Rect2(1.5, -3, 4, 18), Color(0.92, 0.92, 0.95, 0.85))

	# Rear spoiler
	_draw_round_rect(Rect2(-20, 33, 40, 6), Color(0.16, 0.16, 0.20, 1.0), 2, 2)
	draw_rect(Rect2(-17, 34, 34, 2), Color(0.86, 0.15, 0.17, 1.0))

	# Headlights
	_draw_round_rect(Rect2(-17, -42, 10, 5), Color(1.0, 0.96, 0.78, 1.0), 2, 1)
	_draw_round_rect(Rect2(7, -42, 10, 5), Color(1.0, 0.96, 0.78, 1.0), 2, 1)

	# Taillights
	draw_rect(Rect2(-17, 39, 9, 3), Color(1.0, 0.25, 0.18, 1.0))
	draw_rect(Rect2(8, 39, 9, 3), Color(1.0, 0.25, 0.18, 1.0))


func _draw_round_rect(rect: Rect2, color: Color, top_radius: int, bottom_radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = top_radius
	style.corner_radius_top_right = top_radius
	style.corner_radius_bottom_left = bottom_radius
	style.corner_radius_bottom_right = bottom_radius
	draw_style_box(style, rect)
