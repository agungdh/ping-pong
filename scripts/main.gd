extends Node2D

const PADDLE_SPEED := 520.0
const PADDLE_HALF := 50.0
const BALL_RADIUS := 10.0
const BALL_SPEED := 420.0
const MAX_BALL_SPEED := 1000.0
const SPEED_INCREASE := 18.0
const WIN_SCORE := 7

const VIEWPORT := Vector2(1152, 648)

@onready var player: Node2D = $Player
@onready var enemy: Node2D = $Enemy
@onready var ball: Node2D = $Ball
@onready var player_score_label: Label = $PlayerScore
@onready var enemy_score_label: Label = $EnemyScore
@onready var game_over_label: Label = $GameOver

var ball_speed := BALL_SPEED
var ball_direction := Vector2.RIGHT
var player_score := 0
var enemy_score := 0

func _ready() -> void:
	serve_left(true)

func _physics_process(delta: float) -> void:
	var player_dir := float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	var enemy_dir := float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))
	move_paddle(player, player_dir, delta)
	move_paddle(enemy, enemy_dir, delta)
	move_ball(delta)

func _process(_delta: float) -> void:
	if game_over_label.visible and Input.is_key_pressed(KEY_R):
		get_tree().reload_current_scene()

func move_paddle(paddle: Node2D, dir: float, delta: float) -> void:
	paddle.position.y += dir * PADDLE_SPEED * delta
	paddle.position.y = clampf(paddle.position.y, PADDLE_HALF, VIEWPORT.y - PADDLE_HALF)

func move_ball(delta: float) -> void:
	var next := ball.position + ball_direction * ball_speed * delta

	if next.y < BALL_RADIUS and ball_direction.y < 0:
		next.y = BALL_RADIUS
		ball_direction.y = -ball_direction.y
	elif next.y > VIEWPORT.y - BALL_RADIUS and ball_direction.y > 0:
		next.y = VIEWPORT.y - BALL_RADIUS
		ball_direction.y = -ball_direction.y

	if ball_direction.x < 0 and ball_in_paddle(player, next.y):
		if ball.position.x - BALL_RADIUS > player.position.x + BALL_RADIUS and next.x - BALL_RADIUS <= player.position.x + BALL_RADIUS:
			bounce_off(player)
			next.x = player.position.x + BALL_RADIUS * 2
	elif ball_direction.x > 0 and ball_in_paddle(enemy, next.y):
		if ball.position.x + BALL_RADIUS < enemy.position.x - BALL_RADIUS and next.x + BALL_RADIUS >= enemy.position.x - BALL_RADIUS:
			bounce_off(enemy)
			next.x = enemy.position.x - BALL_RADIUS * 2

	ball.position = next

	if ball.position.x - BALL_RADIUS <= 0:
		player_scored()
	elif ball.position.x + BALL_RADIUS >= VIEWPORT.x:
		enemy_scored()

func ball_in_paddle(paddle: Node2D, ball_y: float) -> bool:
	return ball_y + BALL_RADIUS > paddle.position.y - PADDLE_HALF \
		and ball_y - BALL_RADIUS < paddle.position.y + PADDLE_HALF

func bounce_off(paddle: Node2D) -> void:
	var dir_x := 1.0 if paddle == player else -1.0
	var offset := clampf((ball.position.y - paddle.position.y) / PADDLE_HALF, -1.0, 1.0)
	ball_direction = Vector2(dir_x, offset * 0.9).normalized()
	ball_speed = minf(ball_speed + SPEED_INCREASE, MAX_BALL_SPEED)

func player_scored() -> void:
	player_score += 1
	player_score_label.text = str(player_score)
	after_point(true)

func enemy_scored() -> void:
	enemy_score += 1
	enemy_score_label.text = str(enemy_score)
	after_point(false)

func after_point(player_scored_last: bool) -> void:
	if player_score >= WIN_SCORE or enemy_score >= WIN_SCORE:
		var winner := "PLAYER" if player_score > enemy_score else "ENEMY"
		game_over_label.text = "%s WINS!\nPress R to restart" % winner
		game_over_label.visible = true
		set_physics_process(false)
	else:
		serve_left(player_scored_last)

func serve_left(toward_player: bool) -> void:
	ball.position = VIEWPORT / 2
	ball_speed = BALL_SPEED
	var dir_x := -1.0 if toward_player else 1.0
	var angle := randf_range(-0.4, 0.4)
	ball_direction = Vector2(dir_x, angle).normalized()
