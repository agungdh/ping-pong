# SPDX-License-Identifier: MIT
extends Node2D
## Pengendali utama: state machine, alur permainan, skor, dan efek.
## Node dunia & UI dihubungkan lewat signal; logika mereka ada di script masing-masing.

enum State { MENU, PLAYING, PAUSED, GAME_OVER }

@onready var field: GameField = %Field
@onready var player: PlayerPaddle = %PlayerPaddle
@onready var ai: AIPaddle = %AIPaddle
@onready var ball: Ball = %Ball
@onready var particles: Particles = %Particles
@onready var camera: Camera2D = %Camera2D
@onready var hud: Hud = %HUD
@onready var menu: MainMenu = %Menu
@onready var pause_menu: PauseMenu = %PauseMenu
@onready var game_over_menu: GameOverMenu = %GameOverMenu

var state: int = State.MENU
var difficulty := 1
var scores: Array[int] = [0, 0]
var winner := 0
var last_scorer := 0
var rally := 0
var serve_timer := 0.0
var shake := 0.0


func _ready() -> void:
	ball.wall_hit.connect(_on_ball_wall_hit)
	ball.paddle_hit.connect(_on_ball_paddle_hit)
	ball.goal_scored.connect(_on_ball_goal)
	menu.start_requested.connect(_on_start_requested)
	pause_menu.resume_requested.connect(_on_resume_requested)
	pause_menu.menu_requested.connect(_on_menu_requested)
	game_over_menu.restart_requested.connect(_on_restart_requested)
	game_over_menu.menu_requested.connect(_on_menu_requested)
	hud.set_muted(Sfx.muted)
	_enter_menu()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M:
			var muted: bool = Sfx.toggle_mute()
			hud.set_muted(muted)
			if not muted:
				Sfx.play("click", 1.0, -4.0)
		elif state == State.PLAYING and (event.keycode == KEY_P or event.keycode == KEY_ESCAPE):
			_pause_game()


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	match state:
		State.PLAYING:
			_tick_playing(delta)
		State.GAME_OVER:
			particles.tick(delta)
			field.tick(delta)
			_update_shake(delta)


# ------------------------------------------------------------ STATE FLOW ----

func _enter_menu() -> void:
	state = State.MENU
	player.enabled = false
	player.visible = false
	ai.visible = false
	ball.visible = false
	camera.offset = Vector2.ZERO
	hud.visible = false
	menu.visible = true
	pause_menu.visible = false
	game_over_menu.visible = false
	particles.clear()
	shake = 0.0


func _on_start_requested(selected_difficulty: int) -> void:
	difficulty = clampi(selected_difficulty, 0, GameConfig.DIFFICULTIES.size() - 1)
	scores[0] = 0
	scores[1] = 0
	winner = 0
	rally = 0
	shake = 0.0
	serve_timer = 1.1
	last_scorer = randi() % 2
	ball.reset()
	ball.visible = true
	player.reset()
	player.visible = true
	ai.visible = true
	ai.configure(GameConfig.difficulty(difficulty))
	ai.reset()
	particles.clear()
	field.reset()
	hud.reset()
	hud.visible = true
	menu.visible = false
	pause_menu.visible = false
	game_over_menu.visible = false
	particles.spawn(ball.position, GameConfig.COL_BALL, 18, 60.0, 260.0)
	Sfx.play("click", 1.2, -4.0)
	state = State.PLAYING
	player.enabled = true
	camera.offset = Vector2.ZERO


func _on_restart_requested() -> void:
	_on_start_requested(difficulty)


func _pause_game() -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	player.enabled = false
	camera.offset = Vector2.ZERO
	pause_menu.visible = true
	Sfx.play("click", 0.9, -4.0)


func _on_resume_requested() -> void:
	if state != State.PAUSED:
		return
	state = State.PLAYING
	player.enabled = true
	pause_menu.visible = false


func _on_menu_requested() -> void:
	_enter_menu()


# --------------------------------------------------------------- GAMEPLAY ----

func _tick_playing(delta: float) -> void:
	player.tick(delta)
	ai.tick(delta, ball)
	if not ball.active:
		serve_timer -= delta
		if serve_timer <= 0.0:
			_serve()
	ball.tick(delta, player, ai)
	if state != State.PLAYING:
		return
	particles.tick(delta)
	field.tick(delta)
	_update_shake(delta)


func _serve() -> void:
	# Bola diarahkan ke pihak yang kalah pada poin sebelumnya.
	var dir_x := 1.0 if last_scorer == 0 else -1.0
	ball.launch(dir_x)
	if dir_x > 0.0:
		ai.prepare_read()
	Sfx.play("serve", 1.0, -4.0)
	particles.spawn(ball.position, GameConfig.COL_BALL, 10, 60.0, 200.0)


func _on_ball_wall_hit(hit_position: Vector2) -> void:
	shake = minf(shake + 2.5, 16.0)
	particles.spawn(hit_position, GameConfig.COL_BALL, 7, 60.0, 260.0,
			Vector2(0.0, signf(ball.velocity.y)), 140.0)
	Sfx.play("wall", 1.0 + minf(float(rally), 12.0) * 0.02, -2.0)


func _on_ball_paddle_hit(who: int, hit_position: Vector2, out_direction: Vector2,
		velocity_after: Vector2) -> void:
	rally += 1
	hud.set_rally(rally)
	shake = minf(shake + 4.0, 16.0)
	var color: Color = GameConfig.COL_PLAYER if who == 0 else GameConfig.COL_AI
	var paddle: Paddle = player if who == 0 else ai
	paddle.bump()
	particles.spawn(hit_position, color, 16, 100.0, 440.0, out_direction, 220.0, velocity_after * 0.18)
	Sfx.play("hit", 1.0 + minf(float(rally) / 34.0, 0.48))
	if who == 0:
		ai.prepare_read()


func _on_ball_goal(scorer: int, goal_position: Vector2) -> void:
	scores[scorer] += 1
	last_scorer = scorer
	rally = 0
	hud.add_score(scorer, scores[scorer])
	hud.set_rally(0)
	shake = 18.0
	var color: Color = GameConfig.COL_PLAYER if scorer == 0 else GameConfig.COL_AI
	field.flash_goal(color)
	particles.spawn(goal_position, color, 52, 120.0, 640.0)
	Sfx.play("score_good" if scorer == 0 else "score_bad")
	if scores[scorer] >= GameConfig.WIN_SCORE:
		_finish_game(scorer)
		return
	ball.reset()
	serve_timer = 1.2


func _finish_game(scorer: int) -> void:
	winner = scorer
	state = State.GAME_OVER
	player.enabled = false
	player.visible = false
	ai.visible = false
	ball.visible = false
	hud.visible = false
	Sfx.play("win" if scorer == 0 else "lose", 1.0, -3.0)
	game_over_menu.show_result(scorer == 0, scores[0], scores[1])


func _update_shake(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 42.0)
	if shake > 0.0:
		camera.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	else:
		camera.offset = Vector2.ZERO
