# SPDX-License-Identifier: MIT
class_name Ball
extends Node2D
## Bola: fisika gerak, pantulan dinding & paddle, jejak, dan efek visual.
## Berkomunikasi ke luar lewat signal sehingga tidak tahu soal skor/efek.

signal wall_hit(hit_position: Vector2)
signal paddle_hit(who: int, hit_position: Vector2, out_direction: Vector2, velocity_after: Vector2)
signal goal_scored(scorer: int, goal_position: Vector2)

var velocity := Vector2.ZERO
var speed := GameConfig.BASE_BALL_SPEED
var active := false

var _trail: Array[Dictionary] = []
var _time := 0.0


func _ready() -> void:
	position = GameConfig.field_center()


func reset() -> void:
	active = false
	velocity = Vector2.ZERO
	speed = GameConfig.BASE_BALL_SPEED
	position = GameConfig.field_center()
	_trail.clear()
	queue_redraw()


func launch(direction_x: float) -> void:
	position = GameConfig.field_center()
	active = true
	speed = GameConfig.BASE_BALL_SPEED
	var angle := randf_range(-0.32, 0.32)
	velocity = Vector2(cos(angle) * direction_x, sin(angle)).normalized() * speed
	_trail.clear()
	queue_redraw()


## Dipanggil Main tiap frame selama permainan berjalan.
func tick(delta: float, player: PlayerPaddle, ai: AIPaddle) -> void:
	_time += delta
	_update_trail(delta)
	if active:
		_step_motion(delta, player, ai)
	queue_redraw()


func _step_motion(delta: float, player: PlayerPaddle, ai: AIPaddle) -> void:
	var dist := velocity.length() * delta
	var steps := maxi(1, int(ceil(dist / 6.0)))
	var step := delta / float(steps)
	for i in steps:
		position += velocity * step
		_check_walls()
		_check_paddles(player, ai)
		if not active or _check_goal():
			break


func _update_trail(delta: float) -> void:
	for i in range(_trail.size() - 1, -1, -1):
		var life: float = float(_trail[i]["life"]) - delta * 4.2
		_trail[i]["life"] = life
		if life <= 0.0:
			_trail.remove_at(i)
	if active:
		_trail.append({"pos": position, "life": 1.0})
		if _trail.size() > GameConfig.MAX_TRAIL:
			_trail.remove_at(0)


func _check_walls() -> void:
	var top := GameConfig.FIELD_RECT.position.y + GameConfig.BALL_RADIUS
	var bottom := GameConfig.FIELD_RECT.end.y - GameConfig.BALL_RADIUS
	if position.y < top and velocity.y < 0.0:
		position.y = top
		velocity.y = -velocity.y
		wall_hit.emit(position)
	elif position.y > bottom and velocity.y > 0.0:
		position.y = bottom
		velocity.y = -velocity.y
		wall_hit.emit(position)


func _check_paddles(player: PlayerPaddle, ai: AIPaddle) -> void:
	if velocity.x < 0.0:
		var rect := player.get_rect()
		if _circle_hits_rect(rect):
			_bounce_from_paddle(rect, 0, player.velocity_y)
	elif velocity.x > 0.0:
		var rect := ai.get_rect()
		if _circle_hits_rect(rect):
			_bounce_from_paddle(rect, 1, ai.velocity_y)


func _circle_hits_rect(rect: Rect2) -> bool:
	var cx := clampf(position.x, rect.position.x, rect.end.x)
	var cy := clampf(position.y, rect.position.y, rect.end.y)
	var dx := position.x - cx
	var dy := position.y - cy
	return dx * dx + dy * dy <= GameConfig.BALL_RADIUS * GameConfig.BALL_RADIUS


func _bounce_from_paddle(rect: Rect2, who: int, paddle_velocity: float) -> void:
	var rel := clampf((position.y - rect.get_center().y)
			/ (GameConfig.PADDLE_SIZE.y * 0.5 + GameConfig.BALL_RADIUS), -1.0, 1.0)
	speed = minf(speed * 1.045 + 10.0, GameConfig.MAX_BALL_SPEED)
	var angle := rel * deg_to_rad(56.0)
	var dir := Vector2(cos(angle), sin(angle))
	dir.x = absf(dir.x) if who == 0 else -absf(dir.x)
	velocity = dir * speed
	# Sedikit "spin" dari gerakan paddle.
	velocity.y = clampf(velocity.y + paddle_velocity * 0.16, -speed * 0.82, speed * 0.82)
	velocity = velocity.normalized() * speed
	if who == 0:
		position.x = rect.end.x + GameConfig.BALL_RADIUS
	else:
		position.x = rect.position.x - GameConfig.BALL_RADIUS
	var out_dir := Vector2(1.0 if who == 0 else -1.0, 0.0)
	paddle_hit.emit(who, position, out_dir, velocity)


func _check_goal() -> bool:
	var field := GameConfig.FIELD_RECT
	if position.x < field.position.x - 14.0:
		position.x = field.position.x - 14.0
		_finish_on_goal(1)
		return true
	if position.x > field.end.x + 14.0:
		position.x = field.end.x + 14.0
		_finish_on_goal(0)
		return true
	return false


func _finish_on_goal(scorer: int) -> void:
	active = false
	velocity = Vector2.ZERO
	goal_scored.emit(scorer, position)


func _draw() -> void:
	if not active:
		_draw_waiting_ball()
		return
	_draw_trail()
	draw_circle(Vector2.ZERO, GameConfig.BALL_RADIUS * 3.0, Color(GameConfig.COL_BALL, 0.07))
	draw_circle(Vector2.ZERO, GameConfig.BALL_RADIUS * 2.1, Color(GameConfig.COL_BALL, 0.14))
	draw_circle(Vector2.ZERO, GameConfig.BALL_RADIUS * 1.45, Color(GameConfig.COL_BALL, 0.28))
	draw_circle(Vector2.ZERO, GameConfig.BALL_RADIUS, GameConfig.COL_BALL)
	draw_circle(Vector2(-2.5, -3.0), GameConfig.BALL_RADIUS * 0.38, Color(1, 1, 1, 0.85))


func _draw_trail() -> void:
	var count := _trail.size()
	for i in count:
		var tr: Dictionary = _trail[i]
		var alpha := clampf(float(tr["life"]), 0.0, 1.0) * (float(i + 1) / float(count)) * 0.4
		var radius := GameConfig.BALL_RADIUS * (0.25 + 0.7 * float(i + 1) / float(count))
		draw_circle((tr["pos"] as Vector2) - position, radius, Color(GameConfig.COL_BALL, alpha))


func _draw_waiting_ball() -> void:
	var pulse := 0.5 + 0.5 * sin(_time * 9.0)
	var radius := 26.0 + pulse * 6.0
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(GameConfig.COL_BALL, 0.2 + pulse * 0.25), 2.0, true)
	draw_arc(Vector2.ZERO, radius + 8.0, 0.0, TAU, 48, Color(GameConfig.COL_BALL, 0.08 + pulse * 0.1), 4.0, true)
	draw_circle(Vector2.ZERO, GameConfig.BALL_RADIUS, Color(GameConfig.COL_BALL, 0.85 + pulse * 0.15))
