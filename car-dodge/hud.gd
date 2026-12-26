extends CanvasLayer

signal restart_requested

@onready var top_bar: PanelContainer = $TopBar
@onready var score_value: Label = $TopBar/Margin/Row/ScoreBox/ScoreValue
@onready var best_value: Label = $TopBar/Margin/Row/BestBox/BestValue
@onready var speed_value: Label = $TopBar/Margin/Row/ProgressBox/MetaRow/SpeedValue
@onready var goal_bar: ProgressBar = $TopBar/Margin/Row/ProgressBox/GoalBar
@onready var controls_hint: PanelContainer = $ControlsHint

@onready var game_over_overlay: ColorRect = $GameOverOverlay
@onready var game_over_card: PanelContainer = $GameOverOverlay/Center/Card
@onready var game_over_score: Label = $GameOverOverlay/Center/Card/Margin/VBox/StatsPanel/StatsVBox/ScoreRow/Value
@onready var game_over_best: Label = $GameOverOverlay/Center/Card/Margin/VBox/StatsPanel/StatsVBox/BestRow/Value
@onready var game_over_new_best: Label = $GameOverOverlay/Center/Card/Margin/VBox/NewBestBadge
@onready var restart_button: Button = $GameOverOverlay/Center/Card/Margin/VBox/RestartButton

@onready var win_overlay: ColorRect = $WinOverlay
@onready var win_card: PanelContainer = $WinOverlay/Center/Card
@onready var win_score: Label = $WinOverlay/Center/Card/Margin/VBox/StatsPanel/StatsVBox/ScoreRow/Value
@onready var win_best: Label = $WinOverlay/Center/Card/Margin/VBox/StatsPanel/StatsVBox/BestRow/Value
@onready var win_new_best: Label = $WinOverlay/Center/Card/Margin/VBox/NewBestBadge
@onready var play_again_button: Button = $WinOverlay/Center/Card/Margin/VBox/PlayAgainButton

@onready var game_over_stats: PanelContainer = $GameOverOverlay/Center/Card/Margin/VBox/StatsPanel
@onready var win_stats: PanelContainer = $WinOverlay/Center/Card/Margin/VBox/StatsPanel

var _hint_tween: Tween
var _hint_hidden: bool = false
var _goal_fill_style: StyleBoxFlat
var _overlay_active: bool = false


func _ready() -> void:
	_apply_styles()
	restart_button.pressed.connect(_on_restart_pressed)
	play_again_button.pressed.connect(_on_restart_pressed)
	game_over_overlay.visible = false
	win_overlay.visible = false
	_overlay_active = false


func _unhandled_input(event: InputEvent) -> void:
	if not _overlay_active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R or event.keycode == KEY_SPACE or event.keycode == KEY_ENTER:
			get_viewport().set_input_as_handled()
			_on_restart_pressed()


func reset_hud(high_score: int, win_score: int) -> void:
	_overlay_active = false
	game_over_overlay.visible = false
	win_overlay.visible = false

	goal_bar.min_value = 0
	goal_bar.max_value = win_score
	update_score(0, high_score, win_score)
	update_speed(280.0)

	# Show subtle controls hint briefly at the start of a new run
	_hint_hidden = false
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	controls_hint.visible = true
	controls_hint.modulate.a = 1.0
	_hint_tween = create_tween()
	_hint_tween.tween_interval(3.8)
	_hint_tween.tween_property(controls_hint, "modulate:a", 0.0, 0.7)
	_hint_tween.tween_callback(func() -> void: controls_hint.visible = false)


func fade_controls_hint() -> void:
	if _hint_hidden or not controls_hint.visible:
		return
	_hint_hidden = true
	if _hint_tween != null and _hint_tween.is_valid():
		_hint_tween.kill()
	_hint_tween = create_tween()
	_hint_tween.tween_property(controls_hint, "modulate:a", 0.0, 0.45)
	_hint_tween.tween_callback(func() -> void: controls_hint.visible = false)


func update_score(score: int, high_score: int, win_score: int) -> void:
	score_value.text = "%03d" % score
	best_value.text = "%03d" % high_score
	goal_bar.max_value = win_score
	goal_bar.value = score

	# Smoothly transition progress bar color from emerald -> cyan -> gold near 500
	var t := clampf(float(score) / float(max(win_score, 1)), 0.0, 1.0)
	if t < 0.65:
		_goal_fill_style.bg_color = Color(0.18, 0.78, 0.45).lerp(Color(0.22, 0.78, 0.95), t / 0.65)
	else:
		_goal_fill_style.bg_color = Color(0.22, 0.78, 0.95).lerp(Color(1.0, 0.80, 0.18), (t - 0.65) / 0.35)


func update_speed(px_per_sec: float) -> void:
	var kmh := int(round(lerpf(60.0, 150.0, clampf((px_per_sec - 280.0) / 280.0, 0.0, 1.0))))
	speed_value.text = "%d KM/H" % kmh


func show_game_over(final_score: int, high_score: int, is_new_best: bool) -> void:
	_overlay_active = true
	controls_hint.visible = false
	game_over_score.text = str(final_score)
	game_over_best.text = str(high_score)
	game_over_new_best.visible = is_new_best
	game_over_overlay.visible = true
	restart_button.grab_focus()
	_animate_card_pop(game_over_card)


func show_win(final_score: int, high_score: int, is_new_best: bool) -> void:
	_overlay_active = true
	controls_hint.visible = false
	win_score.text = str(final_score)
	win_best.text = str(high_score)
	win_new_best.visible = is_new_best
	win_overlay.visible = true
	play_again_button.grab_focus()
	_animate_card_pop(win_card)


func _animate_card_pop(card: Control) -> void:
	card.modulate.a = 0.0
	card.scale = Vector2(0.86, 0.86)
	await get_tree().process_frame
	if not is_instance_valid(card) or not _overlay_active:
		return
	card.pivot_offset = card.size * 0.5
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(card, "modulate:a", 1.0, 0.18)


func _on_restart_pressed() -> void:
	restart_requested.emit()


func _apply_styles() -> void:
	# Top scoreboard bar
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = Color(0.06, 0.08, 0.12, 0.92)
	bar_style.border_color = Color(0.95, 0.97, 1.0, 0.16)
	bar_style.border_width_bottom = 2
	top_bar.add_theme_stylebox_override("panel", bar_style)

	# Progress bar track & fill
	var bg_style := StyleBoxFlat.new()
	bg_style.bg_color = Color(0.16, 0.20, 0.27, 1.0)
	bg_style.set_corner_radius_all(6)
	goal_bar.add_theme_stylebox_override("background", bg_style)

	_goal_fill_style = StyleBoxFlat.new()
	_goal_fill_style.bg_color = Color(0.18, 0.78, 0.45, 1.0)
	_goal_fill_style.set_corner_radius_all(6)
	goal_bar.add_theme_stylebox_override("fill", _goal_fill_style)

	# Controls hint pill
	var hint_style := StyleBoxFlat.new()
	hint_style.bg_color = Color(0.06, 0.08, 0.12, 0.78)
	hint_style.border_color = Color(1.0, 1.0, 1.0, 0.22)
	hint_style.set_border_width_all(1)
	hint_style.set_corner_radius_all(14)
	controls_hint.add_theme_stylebox_override("panel", hint_style)

	# Game Over card
	game_over_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.92, 0.24, 0.26, 0.95)))
	game_over_stats.add_theme_stylebox_override("panel", _make_stats_style())
	_style_button(restart_button, Color(0.86, 0.20, 0.22), Color(0.96, 0.28, 0.28), Color(0.68, 0.14, 0.16))

	# Win card
	win_card.add_theme_stylebox_override("panel", _make_card_style(Color(0.98, 0.80, 0.18, 0.98)))
	win_stats.add_theme_stylebox_override("panel", _make_stats_style())
	_style_button(play_again_button, Color(0.15, 0.72, 0.40), Color(0.20, 0.82, 0.48), Color(0.10, 0.54, 0.30))


func _make_card_style(border_col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.08, 0.11, 0.16, 0.96)
	s.border_color = border_col
	s.set_border_width_all(3)
	s.set_corner_radius_all(18)
	s.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	s.shadow_size = 18
	s.shadow_offset = Vector2(0, 6)
	return s


func _make_stats_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.13, 0.17, 0.24, 0.95)
	s.border_color = Color(1.0, 1.0, 1.0, 0.09)
	s.set_border_width_all(1)
	s.set_corner_radius_all(12)
	return s


func _style_button(btn: Button, normal_col: Color, hover_col: Color, pressed_col: Color) -> void:
	for pair in [["normal", normal_col], ["hover", hover_col], ["pressed", pressed_col], ["focus", hover_col]]:
		var s := StyleBoxFlat.new()
		s.bg_color = pair[1]
		s.set_corner_radius_all(12)
		s.shadow_color = Color(0.0, 0.0, 0.0, 0.32)
		s.shadow_size = 6 if pair[0] != "pressed" else 2
		s.shadow_offset = Vector2(0, 3 if pair[0] != "pressed" else 1)
		btn.add_theme_stylebox_override(pair[0], s)
