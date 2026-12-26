extends Area2D

signal hit_player(obstacle: Area2D)
signal passed_player(obstacle: Area2D)

enum VariantType {
	SEDAN_BLUE,
	TAXI_YELLOW,
	SPORTS_TEAL,
	VAN_ORANGE,
	MUSCLE_PURPLE,
	BARRICADE,
	CONES,
	BARRELS,
}

var variant: VariantType = VariantType.SEDAN_BLUE
var speed: float = 300.0
var active: bool = true
var pass_y: float = 702.0
var half_height: float = 43.0
var _scored: bool = false

@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func setup(variant_type: int, start_pos: Vector2, player_bottom_y: float) -> void:
	variant = variant_type as VariantType
	position = start_pos
	pass_y = player_bottom_y
	_scored = false
	active = true

	var hitbox_size := _get_hitbox_size(variant)
	half_height = _get_visual_half_height(variant)

	var shape := RectangleShape2D.new()
	shape.size = hitbox_size
	if collision_shape == null:
		collision_shape = get_node("CollisionShape2D") as CollisionShape2D
	collision_shape.shape = shape
	queue_redraw()


static func get_visual_half_height_for(variant_type: int) -> float:
	match variant_type:
		VariantType.VAN_ORANGE:
			return 51.0
		VariantType.MUSCLE_PURPLE:
			return 44.0
		VariantType.SPORTS_TEAL:
			return 42.0
		VariantType.BARRICADE:
			return 15.0
		VariantType.CONES:
			return 17.0
		VariantType.BARRELS:
			return 19.0
		_:
			return 43.0


func _get_visual_half_height(variant_type: VariantType) -> float:
	return get_visual_half_height_for(variant_type)


func _get_hitbox_size(variant_type: VariantType) -> Vector2:
	match variant_type:
		VariantType.VAN_ORANGE:
			return Vector2(44, 88)
		VariantType.MUSCLE_PURPLE:
			return Vector2(38, 74)
		VariantType.SPORTS_TEAL:
			return Vector2(36, 70)
		VariantType.BARRICADE:
			return Vector2(82, 22)
		VariantType.CONES:
			return Vector2(68, 24)
		VariantType.BARRELS:
			return Vector2(58, 28)
		_:
			return Vector2(38, 72)


func _physics_process(delta: float) -> void:
	if not active:
		return

	position.y += speed * delta

	if not _scored and (position.y - half_height) > pass_y:
		_scored = true
		passed_player.emit(self)

	if position.y > 920.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if active and body.is_in_group("player"):
		hit_player.emit(self)


func _draw() -> void:
	match variant:
		VariantType.SEDAN_BLUE:
			_draw_enemy_car(
				Vector2(48, 86),
				Color(0.18, 0.44, 0.78, 1.0),
				Color(0.28, 0.56, 0.89, 1.0),
				Color(0.15, 0.36, 0.64, 1.0),
				false, false, Color.TRANSPARENT
			)
		VariantType.TAXI_YELLOW:
			_draw_enemy_car(
				Vector2(48, 86),
				Color(0.92, 0.70, 0.08, 1.0),
				Color(0.98, 0.80, 0.16, 1.0),
				Color(0.80, 0.58, 0.06, 1.0),
				false, true, Color.TRANSPARENT
			)
		VariantType.SPORTS_TEAL:
			_draw_enemy_car(
				Vector2(46, 84),
				Color(0.08, 0.62, 0.58, 1.0),
				Color(0.14, 0.76, 0.70, 1.0),
				Color(0.06, 0.48, 0.46, 1.0),
				true, false, Color(0.94, 0.98, 0.98, 0.88)
			)
		VariantType.VAN_ORANGE:
			_draw_van()
		VariantType.MUSCLE_PURPLE:
			_draw_enemy_car(
				Vector2(48, 88),
				Color(0.45, 0.22, 0.68, 1.0),
				Color(0.56, 0.30, 0.80, 1.0),
				Color(0.36, 0.16, 0.56, 1.0),
				true, false, Color(0.98, 0.82, 0.28, 0.9)
			)
		VariantType.BARRICADE:
			_draw_barricade()
		VariantType.CONES:
			_draw_cones()
		VariantType.BARRELS:
			_draw_barrels()


# Enemy cars face DOWN (coming toward the player).
func _draw_enemy_car(
	size: Vector2,
	base_color: Color,
	highlight_color: Color,
	roof_color: Color,
	has_stripes: bool,
	is_taxi: bool,
	stripe_color: Color
) -> void:
	var hw := size.x * 0.5
	var hh := size.y * 0.5

	# Soft oncoming headlight glow toward player
	var beam_color := Color(1.0, 0.95, 0.72, 0.08)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-hw + 8, hh), Vector2(-hw + 16, hh), Vector2(-hw + 22, hh + 52), Vector2(-hw - 6, hh + 52)
	]), beam_color)
	draw_colored_polygon(PackedVector2Array([
		Vector2(hw - 16, hh), Vector2(hw - 8, hh), Vector2(hw + 6, hh + 52), Vector2(hw - 22, hh + 52)
	]), beam_color)

	# Drop shadow
	_draw_round_rect(Rect2(-hw + 2, -hh + 5, size.x, size.y), Color(0.0, 0.0, 0.0, 0.36), 9, 11)

	# Wheels
	var wheel_color := Color(0.09, 0.09, 0.11, 1.0)
	for wx in [-hw - 3.0, hw - 3.0]:
		for wy in [-hh + 13.0, hh - 29.0]:
			_draw_round_rect(Rect2(wx, wy, 6, 16), wheel_color, 2, 2)

	# Side mirrors
	_draw_round_rect(Rect2(-hw - 5, hh - 34, 6, 5), roof_color, 2, 2)
	_draw_round_rect(Rect2(hw - 1, hh - 34, 6, 5), roof_color, 2, 2)

	# Main chassis
	_draw_round_rect(Rect2(-hw, -hh, size.x, size.y), base_color, 9, 12)
	_draw_round_rect(Rect2(-hw + 3, -hh + 3, size.x - 6, size.y - 6), highlight_color, 7, 10)

	# Optional twin racing stripes
	if has_stripes:
		draw_rect(Rect2(-5.5, -hh + 2, 4, size.y - 4), stripe_color)
		draw_rect(Rect2(1.5, -hh + 2, 4, size.y - 4), stripe_color)

	# Optional taxi checkerboard band across hood
	if is_taxi:
		for i in range(6):
			var cx := -hw + 5.0 + i * 6.3
			var col := Color(0.10, 0.10, 0.12, 1.0) if i % 2 == 0 else Color(0.98, 0.98, 0.98, 1.0)
			draw_rect(Rect2(cx, hh - 22, 6.3, 4.5), col)

	# Rear window (top edge)
	_draw_round_rect(Rect2(-hw + 9, -hh + 14, size.x - 18, 11), Color(0.10, 0.16, 0.24, 1.0), 4, 2)

	# Front windshield (bottom edge, facing player)
	_draw_round_rect(Rect2(-hw + 7, hh - 36, size.x - 14, 15), Color(0.11, 0.19, 0.28, 1.0), 2, 5)
	draw_line(Vector2(-hw + 11, hh - 33), Vector2(-hw + 20, hh - 25), Color(0.55, 0.78, 0.95, 0.4), 2.0)

	# Roof
	_draw_round_rect(Rect2(-hw + 8, -hh + 27, size.x - 16, 22), roof_color, 3, 3)
	if has_stripes:
		draw_rect(Rect2(-5.5, -hh + 27, 4, 22), stripe_color)
		draw_rect(Rect2(1.5, -hh + 27, 4, 22), stripe_color)

	if is_taxi:
		# Roof TAXI sign light
		_draw_round_rect(Rect2(-10, -hh + 34, 20, 8), Color(1.0, 0.98, 0.85, 1.0), 2, 2)
		draw_rect(Rect2(-7, -hh + 36, 14, 4), Color(0.15, 0.15, 0.18, 0.85))

	# Taillights (top)
	draw_rect(Rect2(-hw + 6, -hh, 9, 3), Color(0.95, 0.18, 0.16, 1.0))
	draw_rect(Rect2(hw - 15, -hh, 9, 3), Color(0.95, 0.18, 0.16, 1.0))

	# Headlights (bottom, facing player)
	_draw_round_rect(Rect2(-hw + 6, hh - 5, 10, 5), Color(1.0, 0.95, 0.74, 1.0), 1, 2)
	_draw_round_rect(Rect2(hw - 16, hh - 5, 10, 5), Color(1.0, 0.95, 0.74, 1.0), 1, 2)


func _draw_van() -> void:
	# Drop shadow
	_draw_round_rect(Rect2(-25, -46, 54, 102), Color(0.0, 0.0, 0.0, 0.38), 7, 8)

	# Wheels
	var wheel_color := Color(0.09, 0.09, 0.11, 1.0)
	for wx in [-30.0, 24.0]:
		for wy in [-36.0, 20.0]:
			_draw_round_rect(Rect2(wx, wy, 6, 18), wheel_color, 2, 2)

	# Main boxy body
	_draw_round_rect(Rect2(-27, -51, 54, 102), Color(0.86, 0.42, 0.10, 1.0), 7, 9)
	_draw_round_rect(Rect2(-24, -48, 48, 96), Color(0.94, 0.52, 0.15, 1.0), 6, 8)

	# Cargo roof panel with subtle ribs
	_draw_round_rect(Rect2(-21, -44, 42, 62), Color(0.96, 0.93, 0.88, 0.95), 4, 3)
	for ry in [-34.0, -20.0, -6.0, 8.0]:
		draw_rect(Rect2(-18, ry, 36, 3), Color(0.82, 0.80, 0.76, 1.0))

	# Front windshield (facing player)
	_draw_round_rect(Rect2(-20, 24, 40, 14), Color(0.11, 0.19, 0.28, 1.0), 2, 4)
	draw_line(Vector2(-15, 27), Vector2(-4, 35), Color(0.58, 0.80, 0.96, 0.42), 2.2)

	# Headlights (bottom)
	_draw_round_rect(Rect2(-21, 46, 11, 5), Color(1.0, 0.95, 0.74, 1.0), 1, 2)
	_draw_round_rect(Rect2(10, 46, 11, 5), Color(1.0, 0.95, 0.74, 1.0), 1, 2)

	# Taillights (top)
	draw_rect(Rect2(-21, -51, 10, 3), Color(0.95, 0.18, 0.16, 1.0))
	draw_rect(Rect2(11, -51, 10, 3), Color(0.95, 0.18, 0.16, 1.0))


func _draw_barricade() -> void:
	# Shadow
	_draw_round_rect(Rect2(-44, -8, 92, 26), Color(0.0, 0.0, 0.0, 0.35), 4, 4)

	# Support legs
	draw_rect(Rect2(-36, -15, 8, 30), Color(0.28, 0.30, 0.34, 1.0))
	draw_rect(Rect2(28, -15, 8, 30), Color(0.28, 0.30, 0.34, 1.0))

	# Hazard plank with orange & white diagonal stripes
	_draw_round_rect(Rect2(-46, -10, 92, 20), Color(0.95, 0.95, 0.96, 1.0), 3, 3)
	var stripe_orange := Color(0.96, 0.40, 0.06, 1.0)
	for i in range(-3, 4):
		var bx := i * 16.0
		var tl := clampf(bx, -45.0, 45.0)
		var tr := clampf(bx + 8.0, -45.0, 45.0)
		var br := clampf(bx + 2.0, -45.0, 45.0)
		var bl := clampf(bx - 6.0, -45.0, 45.0)
		if tr - tl > 0.5 or br - bl > 0.5:
			var poly := PackedVector2Array([
				Vector2(tl, -9.0),
				Vector2(tr, -9.0),
				Vector2(br, 9.0),
				Vector2(bl, 9.0),
			])
			draw_colored_polygon(poly, stripe_orange)

	# Dark border around plank
	var border := StyleBoxFlat.new()
	border.bg_color = Color.TRANSPARENT
	border.border_color = Color(0.14, 0.14, 0.16, 1.0)
	border.set_border_width_all(2)
	border.set_corner_radius_all(3)
	draw_style_box(border, Rect2(-46, -10, 92, 20))

	# Amber warning beacons on top ends
	for lx in [-36.0, 36.0]:
		draw_circle(Vector2(lx, -12), 6.0, Color(1.0, 0.72, 0.08, 0.35))
		draw_circle(Vector2(lx, -12), 3.8, Color(1.0, 0.80, 0.15, 1.0))


func _draw_cones() -> void:
	for cx in [-26.0, 0.0, 26.0]:
		var cy := 3.0 if cx == 0.0 else -3.0
		# Shadow
		_draw_round_rect(Rect2(cx - 10, cy - 8, 22, 22), Color(0.0, 0.0, 0.0, 0.32), 4, 4)
		# Square rubber base
		_draw_round_rect(Rect2(cx - 11, cy - 11, 22, 22), Color(0.18, 0.18, 0.21, 1.0), 3, 3)
		# Orange cone body
		draw_circle(Vector2(cx, cy), 8.5, Color(0.98, 0.38, 0.06, 1.0))
		# White reflective ring
		draw_circle(Vector2(cx, cy), 5.6, Color(0.97, 0.97, 0.98, 1.0))
		# Orange inner ring & dark hole
		draw_circle(Vector2(cx, cy), 3.4, Color(0.98, 0.42, 0.08, 1.0))
		draw_circle(Vector2(cx, cy), 1.4, Color(0.28, 0.10, 0.04, 1.0))


func _draw_barrels() -> void:
	for bx in [-17.0, 17.0]:
		var by := -2.0 if bx < 0 else 2.0
		# Shadow
		draw_circle(Vector2(bx + 2, by + 4), 15.0, Color(0.0, 0.0, 0.0, 0.36))
		# Outer yellow drum rim
		draw_circle(Vector2(bx, by), 15.0, Color(0.95, 0.74, 0.08, 1.0))
		# Black hazard band
		draw_circle(Vector2(bx, by), 12.2, Color(0.15, 0.15, 0.18, 1.0))
		# Inner yellow top
		draw_circle(Vector2(bx, by), 9.4, Color(0.98, 0.80, 0.14, 1.0))
		# Center cap & warning dot
		draw_circle(Vector2(bx, by), 3.2, Color(0.20, 0.20, 0.22, 1.0))
		draw_circle(Vector2(bx + 5, by - 4), 1.8, Color(0.30, 0.24, 0.08, 1.0))


func _draw_round_rect(rect: Rect2, color: Color, top_radius: int, bottom_radius: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.corner_radius_top_left = top_radius
	style.corner_radius_top_right = top_radius
	style.corner_radius_bottom_left = bottom_radius
	style.corner_radius_bottom_right = bottom_radius
	draw_style_box(style, rect)
