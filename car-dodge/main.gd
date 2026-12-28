
extends Node2D

const OBSTACLE_SCENE: PackedScene = preload("res://obstacle.tscn")
const OBSTACLE_SCRIPT := preload("res://obstacle.gd")

enum GameState {
	PLAYING,
	GAME_OVER,
	WIN,
}

# TCP server for Python communication
var tcp_server := TCPServer.new()
var tcp_peer: StreamPeerTCP
const TCP_PORT := 4242
var tcp_buffer: String = ""
var data_send_timer: float = 0.0

# Road & lane layout (600 x 800 portrait viewport)
const VIEWPORT_WIDTH: float = 600.0
const VIEWPORT_HEIGHT: float = 800.0
const ROAD_LEFT: float = 90.0
const ROAD_RIGHT: float = 510.0
const ROAD_WIDTH: float = 420.0
const LANE_WIDTH: float = 140.0
const LANE_CENTERS: Array[float] = [160.0, 300.0, 440.0]

# Gameplay & scoring constants
const WIN_SCORE: int = 500
const SCORE_PER_OBSTACLE: int = 10
const BASE_SPEED: float = 280.0
const MAX_SPEED: float = 560.0
const SPAWN_Y: float = -110.0
const MIN_VERTICAL_GAP: float = 135.0
const HIGH_SCORE_PATH: String = "user://high_score.cfg"

@onready var obstacles_container: Node2D = $Obstacles
@onready var player: CharacterBody2D = $player
@onready var hud: CanvasLayer = $HUD
@onready var spawn_timer: Timer = $SpawnTimer
@onready var fx_layer: Node2D = $EffectsLayer

var state: GameState = GameState.PLAYING
var score: int = 0
var high_score: int = 0
var is_new_best: bool = false
var current_speed: float = BASE_SPEED
var road_scroll: float = 0.0

var _shake_amount: float = 0.0
var _last_open_lane: int = -1
var _same_open_streak: int = 0
var _rng := RandomNumberGenerator.new()

# Lightweight procedural FX
var _popups: Array[Dictionary] = []
var _sparks: Array[Dictionary] = []
var _confetti: Array[Dictionary] = []
var _effects_active: bool = false


# Send live game state to Python
func _send_game_state() -> void:
	if tcp_peer == null:
		return

	if tcp_peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return

	var game_status := ""

	match state:
		GameState.PLAYING:
			game_status = "PLAYING"
		GameState.GAME_OVER:
			game_status = "GAME_OVER"
		GameState.WIN:
			game_status = "WIN"

	var obstacle_data: Array[Dictionary] = []

	for obstacle in obstacles_container.get_children():
		if not obstacle.active:
			continue

		obstacle_data.append({
			"x": obstacle.position.x,
			"y": obstacle.position.y,
			"type": obstacle.variant,
			"half_height": obstacle.half_height
		})

	var game_data := {
		"score": score,
		"game_status": game_status,
		"completed": state == GameState.WIN,
		"defeated": state == GameState.GAME_OVER,

		"player": {
			"x": player.position.x,
			"y": player.position.y,
			"velocity_x": player.velocity.x
		},

		"walls": {
			"left": ROAD_LEFT,
			"right": ROAD_RIGHT
		},

		"obstacles": obstacle_data
	}

	var json_packet := JSON.stringify(game_data) + "\n"
	var error := tcp_peer.put_data(json_packet.to_utf8_buffer())

	if error != OK:
		print("Failed to send game data: ", error)


func move_left() -> void:
	player.set_ai_action(0)


func move_right() -> void:
	player.set_ai_action(2)


func stay() -> void:
	player.set_ai_action(1)


# Start TCP server
func start_tcp_server() -> void:
	var error := tcp_server.listen(TCP_PORT)

	if error == OK:
		print("AI Server listening on port ", TCP_PORT)
	else:
		print("TCP Server failed: ", error)


func _process(delta: float) -> void:
	_handle_tcp_connection()

	data_send_timer += delta

	if data_send_timer >= 0.05:
		data_send_timer = 0.0
		_send_game_state()


func _handle_tcp_connection() -> void:
	if tcp_peer == null:
		if tcp_server.is_connection_available():
			tcp_peer = tcp_server.take_connection()
			tcp_buffer = ""
			print("Python AI connected!")

		return

	tcp_peer.poll()

	if tcp_peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		print("Python AI disconnected!")
		tcp_peer = null
		tcp_buffer = ""
		return

	var available := tcp_peer.get_available_bytes()

	if available > 0:
		var data := tcp_peer.get_data(available)

		if data[0] != OK:
			return

		tcp_buffer += data[1].get_string_from_utf8()

		while tcp_buffer.contains("\n"):
			var newline_index := tcp_buffer.find("\n")
			var message := tcp_buffer.substr(0, newline_index).strip_edges()
			tcp_buffer = tcp_buffer.substr(newline_index + 1)

			var action := message.to_int()

			if message.is_valid_int() and action >= 0 and action <= 2:
				player.set_ai_action(action)
				print("AI action received: ", action)


func _ready() -> void:
	_rng.randomize()
	high_score = _load_high_score()

	spawn_timer.one_shot = true
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	hud.restart_requested.connect(start_new_game)
	player.moved.connect(hud.fade_controls_hint)
	fx_layer.draw.connect(_draw_effects)

	# Start Python communication server
	start_tcp_server()

	start_new_game()


func start_new_game() -> void:
	state = GameState.PLAYING
	score = 0
	is_new_best = false
	current_speed = BASE_SPEED
	road_scroll = 0.0
	_shake_amount = 0.0
	_last_open_lane = -1
	_same_open_streak = 0
	_popups.clear()
	_sparks.clear()
	_confetti.clear()
	_effects_active = false
	position = Vector2.ZERO

	# Remove existing obstacles
	for child in obstacles_container.get_children():
		obstacles_container.remove_child(child)
		child.queue_free()

	player.reset_player()
	hud.reset_hud(high_score, WIN_SCORE)

	queue_redraw()
	fx_layer.queue_redraw()

	spawn_timer.start(0.55)


func _physics_process(delta: float) -> void:
	if state == GameState.PLAYING:
		var progress := clampf(float(score) / float(WIN_SCORE), 0.0, 1.0)
		var target_speed := lerpf(BASE_SPEED, MAX_SPEED, progress)
		current_speed = move_toward(current_speed, target_speed, 90.0 * delta)
		road_scroll = fposmod(road_scroll + current_speed * delta, 1600.0)

		for child in obstacles_container.get_children():
			child.speed = current_speed

		hud.update_speed(current_speed)
		queue_redraw()

	# Screen shake decay
	if _shake_amount > 0.1:
		_shake_amount = move_toward(_shake_amount, 0.0, 38.0 * delta)
		position = Vector2(
			_rng.randf_range(-_shake_amount, _shake_amount),
			_rng.randf_range(-_shake_amount, _shake_amount)
		)
	elif position != Vector2.ZERO:
		position = Vector2.ZERO

	_update_effects(delta)


func _update_effects(delta: float) -> void:
	var dirty := false

	for i in range(_popups.size() - 1, -1, -1):
		var p: Dictionary = _popups[i]
		p["life"] = float(p["life"]) - delta
		p["pos"] = Vector2(p["pos"]) + Vector2(0.0, -52.0 * delta)

		if float(p["life"]) <= 0.0:
			_popups.remove_at(i)

		dirty = true

	for i in range(_sparks.size() - 1, -1, -1):
		var s: Dictionary = _sparks[i]
		s["life"] = float(s["life"]) - delta
		s["pos"] = Vector2(s["pos"]) + Vector2(s["vel"]) * delta
		s["vel"] = Vector2(s["vel"]) * pow(0.18, delta)

		if float(s["life"]) <= 0.0:
			_sparks.remove_at(i)

		dirty = true

	for i in range(_confetti.size() - 1, -1, -1):
		var c: Dictionary = _confetti[i]
		c["phase"] = float(c["phase"]) + delta * 5.0
		var vx := float(c["vx"]) + sin(float(c["phase"])) * 24.0
		c["pos"] = Vector2(c["pos"]) + Vector2(vx, float(c["vy"])) * delta

		if Vector2(c["pos"]).y > VIEWPORT_HEIGHT + 24.0:
			_confetti.remove_at(i)

		dirty = true

	if dirty or _effects_active:
		fx_layer.queue_redraw()
		_effects_active = not (_popups.is_empty() and _sparks.is_empty() and _confetti.is_empty())


func _on_spawn_timer_timeout() -> void:
	if state != GameState.PLAYING:
		return

	_spawn_wave()

	var progress := clampf(float(score) / float(WIN_SCORE), 0.0, 1.0)
	var target_gap := lerpf(320.0, 260.0, progress)
	var wait_time := clampf(target_gap / maxf(current_speed, 1.0), 0.44, 1.15)
	wait_time += _rng.randf_range(0.0, 0.12)
	spawn_timer.start(wait_time)


func _spawn_wave() -> void:
	var double_chance := 0.30

	if score >= 300:
		double_chance = 0.70
	elif score >= 100:
		double_chance = 0.55

	var desired_count := 2 if _rng.randf() < double_chance else 1
	var lanes: Array[int] = [0, 1, 2]
	lanes.shuffle()

	if desired_count == 2:
		var open_lane := lanes[2]

		if open_lane == _last_open_lane and _same_open_streak >= 2:
			var swap_idx := _rng.randi_range(0, 1)
			var tmp := lanes[2]
			lanes[2] = lanes[swap_idx]
			lanes[swap_idx] = tmp
			open_lane = lanes[2]

		if open_lane == _last_open_lane:
			_same_open_streak += 1
		else:
			_last_open_lane = open_lane
			_same_open_streak = 1
	else:
		_last_open_lane = -1
		_same_open_streak = 0

	var player_bottom_y: float = player.position.y + player.get_half_height()
	var spawned := 0

	for i in range(desired_count):
		var lane := lanes[i]
		var variant: int = _pick_random_variant()
		var new_half_h: float = OBSTACLE_SCRIPT.get_visual_half_height_for(variant)

		if not _is_lane_clear(lane, new_half_h):
			continue

		var obs := OBSTACLE_SCENE.instantiate()
		obstacles_container.add_child(obs)
		obs.speed = current_speed
		obs.setup(variant, Vector2(LANE_CENTERS[lane], SPAWN_Y), player_bottom_y)
		obs.hit_player.connect(_on_obstacle_hit_player)
		obs.passed_player.connect(_on_obstacle_passed)
		spawned += 1

	if spawned == 0:
		for lane in lanes:
			var fallback_variant: int = _pick_random_variant()
			var fallback_hh: float = OBSTACLE_SCRIPT.get_visual_half_height_for(fallback_variant)

			if _is_lane_clear(lane, fallback_hh):
				var obs := OBSTACLE_SCENE.instantiate()
				obstacles_container.add_child(obs)
				obs.speed = current_speed
				obs.setup(fallback_variant, Vector2(LANE_CENTERS[lane], SPAWN_Y), player_bottom_y)
				obs.hit_player.connect(_on_obstacle_hit_player)
				obs.passed_player.connect(_on_obstacle_passed)
				break


func _pick_random_variant() -> int:
	if _rng.randf() < 0.72:
		return _rng.randi_range(OBSTACLE_SCRIPT.VariantType.SEDAN_BLUE, OBSTACLE_SCRIPT.VariantType.MUSCLE_PURPLE)

	return _rng.randi_range(OBSTACLE_SCRIPT.VariantType.BARRICADE, OBSTACLE_SCRIPT.VariantType.BARRELS)


func _is_lane_clear(lane: int, new_half_h: float) -> bool:
	var lane_x := LANE_CENTERS[lane]

	for child in obstacles_container.get_children():
		if absf(child.position.x - lane_x) < LANE_WIDTH * 0.45:
			var required_gap: float = new_half_h + child.half_height + MIN_VERTICAL_GAP

			if absf(child.position.y - SPAWN_Y) < required_gap:
				return false

	return true


func _on_obstacle_passed(_obstacle: Area2D) -> void:
	if state != GameState.PLAYING:
		return

	score = mini(score + SCORE_PER_OBSTACLE, WIN_SCORE)

	if score > high_score:
		high_score = score
		is_new_best = true

	hud.update_score(score, high_score, WIN_SCORE)
	_spawn_popup(player.position + Vector2(_rng.randf_range(-18.0, 18.0), -58.0), "+%d" % SCORE_PER_OBSTACLE)

	if score >= WIN_SCORE:
		_trigger_win()


func _on_obstacle_hit_player(obstacle: Area2D) -> void:
	if state != GameState.PLAYING:
		return

	var impact_pos := (player.position + obstacle.position) * 0.5
	_trigger_game_over(impact_pos)


func _trigger_game_over(impact_pos: Vector2) -> void:
	state = GameState.GAME_OVER
	_freeze_gameplay()

	if is_new_best:
		_save_high_score(high_score)

	_shake_amount = 10.0
	_spawn_crash_sparks(impact_pos)
	hud.show_game_over(score, high_score, is_new_best)


func _trigger_win() -> void:
	state = GameState.WIN
	score = WIN_SCORE
	_freeze_gameplay()

	if is_new_best:
		_save_high_score(high_score)

	_spawn_confetti()
	hud.update_score(score, high_score, WIN_SCORE)
	hud.show_win(score, high_score, is_new_best)


func _freeze_gameplay() -> void:
	spawn_timer.stop()
	player.can_move = false

	for child in obstacles_container.get_children():
		child.active = false


func _spawn_popup(pos: Vector2, text: String) -> void:
	_popups.append({
		"pos": pos,
		"text": text,
		"life": 0.65,
		"max_life": 0.65,
	})

	_effects_active = true


func _spawn_crash_sparks(pos: Vector2) -> void:
	var spark_colors := [
		Color(1.0, 0.90, 0.30),
		Color(1.0, 0.52, 0.14),
		Color(1.0, 0.25, 0.18),
		Color(1.0, 0.98, 0.88),
	]

	for i in range(28):
		var angle := _rng.randf_range(0.0, TAU)
		var spd := _rng.randf_range(90.0, 340.0)
		var life := _rng.randf_range(0.32, 0.65)

		_sparks.append({
			"pos": pos,
			"vel": Vector2.from_angle(angle) * spd,
			"color": spark_colors[_rng.randi() % spark_colors.size()],
			"size": _rng.randf_range(3.0, 6.5),
			"life": life,
			"max_life": life,
		})

	_effects_active = true


func _spawn_confetti() -> void:
	var colors := [
		Color(1.0, 0.84, 0.18),
		Color(0.24, 0.88, 0.52),
		Color(0.28, 0.78, 1.0),
		Color(1.0, 0.34, 0.38),
		Color(0.95, 0.95, 0.98),
	]

	for i in range(72):
		_confetti.append({
			"pos": Vector2(_rng.randf_range(10.0, VIEWPORT_WIDTH - 10.0), _rng.randf_range(-240.0, 60.0)),
			"vx": _rng.randf_range(-30.0, 30.0),
			"vy": _rng.randf_range(110.0, 240.0),
			"phase": _rng.randf_range(0.0, TAU),
			"size": Vector2(_rng.randf_range(6.0, 10.0), _rng.randf_range(4.0, 7.0)),
			"color": colors[_rng.randi() % colors.size()],
		})

	_effects_active = true


func _load_high_score() -> int:
	var config := ConfigFile.new()

	if config.load(HIGH_SCORE_PATH) != OK:
		return 0

	var saved := int(config.get_value("scores", "high_score", 0))
	return maxi(saved, 0)


func _save_high_score(value: int) -> void:
	var config := ConfigFile.new()
	config.set_value("scores", "high_score", value)
	config.save(HIGH_SCORE_PATH)


func _draw() -> void:
	# Green grass verges
	print("MAIN DRAW FUNCTION RUNNING")
	draw_rect(Rect2(-20, -20, VIEWPORT_WIDTH + 40, VIEWPORT_HEIGHT + 40), Color(0.16, 0.50, 0.21, 1.0))
	var grass_offset := fposmod(road_scroll, 80.0)
	var stripe_col := Color(0.19, 0.56, 0.24, 1.0)

	for i in range(-1, 12):
		var gy := i * 80.0 + grass_offset
		draw_rect(Rect2(0, gy, ROAD_LEFT - 12.0, 40.0), stripe_col)
		draw_rect(Rect2(ROAD_RIGHT + 12.0, gy, VIEWPORT_WIDTH - ROAD_RIGHT - 12.0, 40.0), stripe_col)

	# Roadside trees and bushes
	var tree_offset := fposmod(road_scroll, 200.0)

	for i in range(-1, 6):
		var base_y := i * 200.0 + tree_offset
		_draw_tree(Vector2(34.0, base_y + 20.0), 21.0)
		_draw_bush(Vector2(52.0, base_y + 115.0), 12.0)
		_draw_tree(Vector2(566.0, base_y + 90.0), 22.0)
		_draw_bush(Vector2(548.0, base_y + 175.0), 11.0)

	# Racing curbs
	var curb_offset := fposmod(road_scroll, 64.0)
	var curb_red := Color(0.84, 0.20, 0.18, 1.0)
	var curb_white := Color(0.94, 0.94, 0.95, 1.0)

	for i in range(-1, 15):
		var cy := i * 64.0 + curb_offset
		draw_rect(Rect2(ROAD_LEFT - 12.0, cy, 12.0, 32.0), curb_red)
		draw_rect(Rect2(ROAD_LEFT - 12.0, cy + 32.0, 12.0, 32.0), curb_white)
		draw_rect(Rect2(ROAD_RIGHT, cy, 12.0, 32.0), curb_red)
		draw_rect(Rect2(ROAD_RIGHT, cy + 32.0, 12.0, 32.0), curb_white)

	# Asphalt
	draw_rect(Rect2(ROAD_LEFT, -20, ROAD_WIDTH, VIEWPORT_HEIGHT + 40), Color(0.19, 0.21, 0.24, 1.0))

	var track_col := Color(0.15, 0.17, 0.20, 0.65)

	for lane_x in LANE_CENTERS:
		draw_rect(Rect2(lane_x - 28.0, -20, 14.0, VIEWPORT_HEIGHT + 40), track_col)
		draw_rect(Rect2(lane_x + 14.0, -20, 14.0, VIEWPORT_HEIGHT + 40), track_col)

	# Speed streaks
	var streak_offset := fposmod(road_scroll, 160.0)
	var streak_col := Color(0.28, 0.31, 0.36, 0.32)

	for i in range(-1, 7):
		var sy := i * 160.0 + streak_offset
		draw_rect(Rect2(138.0, sy + 20.0, 3.0, 26.0), streak_col)
		draw_rect(Rect2(318.0, sy + 95.0, 3.0, 22.0), streak_col)
		draw_rect(Rect2(462.0, sy + 50.0, 3.0, 24.0), streak_col)

	# Outer road boundary lines
	var white_line := Color(0.95, 0.96, 0.97, 0.95)
	draw_rect(Rect2(ROAD_LEFT, -20, 6.0, VIEWPORT_HEIGHT + 40), white_line)
	draw_rect(Rect2(ROAD_RIGHT - 6.0, -20, 6.0, VIEWPORT_HEIGHT + 40), white_line)

	# Lane markings
	var dash_offset := fposmod(road_scroll, 80.0)
	var div1_x := ROAD_LEFT + LANE_WIDTH - 3.0
	var div2_x := ROAD_LEFT + LANE_WIDTH * 2.0 - 3.0

	for i in range(-1, 12):
		var dy := i * 80.0 + dash_offset
		draw_rect(Rect2(div1_x, dy, 6.0, 42.0), white_line)
		draw_rect(Rect2(div2_x, dy, 6.0, 42.0), white_line)


func _draw_tree(center: Vector2, radius: float) -> void:
	draw_circle(center + Vector2(3.0, 5.0), radius, Color(0.0, 0.0, 0.0, 0.24))
	draw_circle(center, radius, Color(0.09, 0.34, 0.14, 1.0))
	draw_circle(center + Vector2(-3.0, -3.0), radius * 0.72, Color(0.14, 0.45, 0.19, 1.0))
	draw_circle(center + Vector2(-6.0, -6.0), radius * 0.36, Color(0.24, 0.58, 0.25, 0.85))


func _draw_bush(center: Vector2, radius: float) -> void:
	draw_circle(center + Vector2(2.0, 3.0), radius, Color(0.0, 0.0, 0.0, 0.20))
	draw_circle(center, radius, Color(0.12, 0.40, 0.17, 1.0))
	draw_circle(center + Vector2(-2.0, -2.0), radius * 0.60, Color(0.20, 0.54, 0.23, 0.90))


func _draw_effects() -> void:
	var font := ThemeDB.fallback_font

	# Floating score popups
	for p in _popups:
		var alpha := clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var pos: Vector2 = p["pos"]
		var text: String = p["text"]
		var draw_pos := pos - Vector2(40.0, 0.0)

		fx_layer.draw_string(font, draw_pos + Vector2(1.0, 2.0), text, HORIZONTAL_ALIGNMENT_CENTER, 80.0, 20, Color(0.0, 0.0, 0.0, alpha * 0.65))
		fx_layer.draw_string(font, draw_pos, text, HORIZONTAL_ALIGNMENT_CENTER, 80.0, 20, Color(0.45, 1.0, 0.60, alpha))

	# Crash sparks
	for s in _sparks:
		var alpha := clampf(float(s["life"]) / float(s["max_life"]), 0.0, 1.0)
		var col: Color = s["color"]
		col.a = alpha
		fx_layer.draw_circle(s["pos"], float(s["size"]) * alpha, col)

	# Win confetti
	for c in _confetti:
		var sz: Vector2 = c["size"]
		var pos: Vector2 = c["pos"]
		fx_layer.draw_rect(Rect2(pos - sz * 0.5, sz), c["color"])
