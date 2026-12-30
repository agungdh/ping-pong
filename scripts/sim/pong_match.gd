# SPDX-License-Identifier: MIT
class_name PongMatch
extends RefCounted
## Simulasi pertandingan murni (tanpa node/scene/Sfx/partikel).
## Dipakai bersama oleh mode lokal dan dedicated server supaya fisika identik.
## Panggil step() dengan delta tetap (DT) dan baca event yang terkumpul.

enum Phase { PLAYING, GAME_OVER }

const DT := 1.0 / 60.0

var phase: int = Phase.PLAYING
var ball_pos := Vector2.ZERO
var ball_vel := Vector2.ZERO
var ball_speed := GameConfig.BASE_BALL_SPEED
var ball_active := false
var paddle_y: Array[float] = [0.0, 0.0]
var paddle_vy: Array[float] = [0.0, 0.0]
var target_y: Array[float] = [0.0, 0.0]
var scores: Array[int] = [0, 0]
var winner := 0
var last_scorer := 0
var rally := 0
var serve_timer := 0.0

var ai_enabled := true
var _ai_speed := 560.0
var _ai_error := 44.0
var _ai_smooth := 8.0
var _ai_blunder_chance := 0.0
var _ai_blunder_amount := 0.0
var _ai_target_y := 0.0
var _ai_read_error := 0.0
var _ai_time := 0.0

var _rng := RandomNumberGenerator.new()


## Mulai pertandingan baru. ai_side = -1 berarti dua-duanya manusia.
func start_match(first_scorer: int, use_ai: bool, difficulty: int = 1,
		seed_value: int = -1) -> void:
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	phase = Phase.PLAYING
	ball_pos = GameConfig.field_center()
	ball_vel = Vector2.ZERO
	ball_speed = GameConfig.BASE_BALL_SPEED
	ball_active = false
	scores = [0, 0]
	winner = 0
	last_scorer = clampi(first_scorer, 0, 1)
	rally = 0
	serve_timer = 1.1
	for i in 2:
		paddle_y[i] = GameConfig.field_center().y
		paddle_vy[i] = 0.0
		target_y[i] = GameConfig.field_center().y
	ai_enabled = use_ai
	var cfg: Dictionary = GameConfig.difficulty(difficulty)
	_ai_speed = float(cfg["ai_speed"])
	_ai_error = float(cfg["ai_error"])
	_ai_smooth = float(cfg["ai_smooth"])
	_ai_blunder_chance = float(cfg["blunder_chance"])
	_ai_blunder_amount = float(cfg["blunder_amount"])
	_ai_target_y = GameConfig.field_center().y
	_ai_read_error = 0.0
	_ai_time = 0.0


func set_target_y(who: int, y: float) -> void:
	target_y[clampi(who, 0, 1)] = clamp_y(y)


func step(delta: float, events: Array) -> void:
	if phase == Phase.GAME_OVER:
		return
	_tick_paddles(delta)
	if not ball_active:
		serve_timer -= delta
		if serve_timer <= 0.0:
			_serve(events)
	if ball_active:
		_step_ball(delta, events)


func clamp_y(y: float) -> float:
	var half_h := GameConfig.PADDLE_SIZE.y * 0.5
	return clampf(y, GameConfig.FIELD_RECT.position.y + half_h,
			GameConfig.FIELD_RECT.end.y - half_h)


# ----------------------------------------------------------------- PADDLES ----

func _tick_paddles(delta: float) -> void:
	_tick_human(0, delta)
	if ai_enabled:
		_tick_ai(delta)
	else:
		_tick_human(1, delta)


func _tick_human(who: int, delta: float) -> void:
	target_y[who] = clamp_y(target_y[who])
	var prev := paddle_y[who]
	var weight := 1.0 - exp(-26.0 * delta)
	paddle_y[who] = clamp_y(lerpf(paddle_y[who], target_y[who], weight))
	paddle_vy[who] = (paddle_y[who] - prev) / maxf(delta, 0.0001)


func _tick_ai(delta: float) -> void:
	_ai_time += delta
	var target := GameConfig.field_center().y + sin(_ai_time * 1.2) * 36.0
	if ball_active and ball_vel.x > 0.0:
		target = _predict_ball_y() + _ai_read_error
	target = clamp_y(target)
	_ai_target_y = lerpf(_ai_target_y, target, 1.0 - exp(-_ai_smooth * delta))
	var prev := paddle_y[1]
	paddle_y[1] = clamp_y(move_toward(paddle_y[1], _ai_target_y, _ai_speed * delta))
	paddle_vy[1] = (paddle_y[1] - prev) / maxf(delta, 0.0001)


func _prepare_read() -> void:
	var err := _ai_error * _rng.randf_range(-1.0, 1.0)
	if _ai_blunder_chance > 0.0 and _rng.randf() < _ai_blunder_chance:
		err += _rng.randf_range(-_ai_blunder_amount, _ai_blunder_amount)
	_ai_read_error = err


func _predict_ball_y() -> float:
	if ball_vel.x <= 0.0:
		return GameConfig.field_center().y
	var t := (GameConfig.AI_X - ball_pos.x) / ball_vel.x
	var y := ball_pos.y + ball_vel.y * t
	var top := GameConfig.FIELD_RECT.position.y + GameConfig.BALL_RADIUS
	var bottom := GameConfig.FIELD_RECT.end.y - GameConfig.BALL_RADIUS
	var span := bottom - top
	var rel := fposmod(y - top, span * 2.0)
	if rel > span:
		rel = span * 2.0 - rel
	return top + rel


# -------------------------------------------------------------------- BALL ----

func _serve(events: Array) -> void:
	# Bola diarahkan ke pihak yang kalah pada poin sebelumnya.
	var dir_x := 1.0 if last_scorer == 0 else -1.0
	ball_pos = GameConfig.field_center()
	ball_active = true
	ball_speed = GameConfig.BASE_BALL_SPEED
	var angle := _rng.randf_range(-0.32, 0.32)
	ball_vel = Vector2(cos(angle) * dir_x, sin(angle)).normalized() * ball_speed
	events.append({"type": "serve", "pos": ball_pos})
	if dir_x > 0.0 and ai_enabled:
		_prepare_read()


func _step_ball(delta: float, events: Array) -> void:
	var dist := ball_vel.length() * delta
	var steps := maxi(1, int(ceil(dist / 6.0)))
	var step_dt := delta / float(steps)
	for i in steps:
		ball_pos += ball_vel * step_dt
		_check_walls(events)
		_check_paddles(events)
		if not ball_active or _check_goal(events):
			break


func _check_walls(events: Array) -> void:
	var top := GameConfig.FIELD_RECT.position.y + GameConfig.BALL_RADIUS
	var bottom := GameConfig.FIELD_RECT.end.y - GameConfig.BALL_RADIUS
	if ball_pos.y < top and ball_vel.y < 0.0:
		ball_pos.y = top
		ball_vel.y = -ball_vel.y
		events.append({"type": "wall_hit", "pos": ball_pos})
	elif ball_pos.y > bottom and ball_vel.y > 0.0:
		ball_pos.y = bottom
		ball_vel.y = -ball_vel.y
		events.append({"type": "wall_hit", "pos": ball_pos})


func _paddle_rect(who: int) -> Rect2:
	var x := GameConfig.PLAYER_X if who == 0 else GameConfig.AI_X
	var size := GameConfig.PADDLE_SIZE
	return Rect2(Vector2(x - size.x * 0.5, paddle_y[who] - size.y * 0.5), size)


func _check_paddles(events: Array) -> void:
	if ball_vel.x < 0.0:
		var rect := _paddle_rect(0)
		if _circle_hits_rect(rect):
			_bounce_from_paddle(rect, 0, events)
	elif ball_vel.x > 0.0:
		var rect := _paddle_rect(1)
		if _circle_hits_rect(rect):
			_bounce_from_paddle(rect, 1, events)


func _circle_hits_rect(rect: Rect2) -> bool:
	var cx := clampf(ball_pos.x, rect.position.x, rect.end.x)
	var cy := clampf(ball_pos.y, rect.position.y, rect.end.y)
	var dx := ball_pos.x - cx
	var dy := ball_pos.y - cy
	return dx * dx + dy * dy <= GameConfig.BALL_RADIUS * GameConfig.BALL_RADIUS


func _bounce_from_paddle(rect: Rect2, who: int, events: Array) -> void:
	var rel := clampf((ball_pos.y - rect.get_center().y)
			/ (GameConfig.PADDLE_SIZE.y * 0.5 + GameConfig.BALL_RADIUS), -1.0, 1.0)
	ball_speed = minf(ball_speed * 1.045 + 10.0, GameConfig.MAX_BALL_SPEED)
	var angle := rel * deg_to_rad(56.0)
	var dir := Vector2(cos(angle), sin(angle))
	dir.x = absf(dir.x) if who == 0 else -absf(dir.x)
	ball_vel = dir * ball_speed
	# Sedikit "spin" dari gerakan paddle.
	ball_vel.y = clampf(ball_vel.y + paddle_vy[who] * 0.16,
			-ball_speed * 0.82, ball_speed * 0.82)
	ball_vel = ball_vel.normalized() * ball_speed
	if who == 0:
		ball_pos.x = rect.end.x + GameConfig.BALL_RADIUS
	else:
		ball_pos.x = rect.position.x - GameConfig.BALL_RADIUS
	var out_dir := Vector2(1.0 if who == 0 else -1.0, 0.0)
	rally += 1
	events.append({
		"type": "paddle_hit",
		"who": who,
		"pos": ball_pos,
		"dir": out_dir,
		"vel": ball_vel,
	})


func _check_goal(events: Array) -> bool:
	var field := GameConfig.FIELD_RECT
	if ball_pos.x < field.position.x - 14.0:
		ball_pos.x = field.position.x - 14.0
		_finish_on_goal(1, events)
		return true
	if ball_pos.x > field.end.x + 14.0:
		ball_pos.x = field.end.x + 14.0
		_finish_on_goal(0, events)
		return true
	return false


func _finish_on_goal(scorer: int, events: Array) -> void:
	ball_active = false
	ball_vel = Vector2.ZERO
	scores[scorer] += 1
	last_scorer = scorer
	rally = 0
	events.append({"type": "goal", "scorer": scorer, "pos": ball_pos})
	if scores[scorer] >= GameConfig.WIN_SCORE:
		winner = scorer
		phase = Phase.GAME_OVER
		events.append({"type": "game_over", "winner": winner})
		return
	ball_speed = GameConfig.BASE_BALL_SPEED
	ball_pos = GameConfig.field_center()
	serve_timer = 1.2
