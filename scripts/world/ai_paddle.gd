# SPDX-License-Identifier: MIT
class_name AIPaddle
extends Paddle
## Paddle AI: memprediksi posisi bola (termasuk pantulan dinding) lalu bergerak
## dengan kecepatan, kehalusan, dan tingkat kesalahan sesuai kesulitan.

var target_y := 0.0

var _speed := 560.0
var _error_range := 44.0
var _smooth := 8.0
var _blunder_chance := 0.0
var _blunder_amount := 0.0
var _read_error := 0.0
var _time := 0.0


func _ready() -> void:
	color = GameConfig.COL_AI
	position = Vector2(GameConfig.AI_X, GameConfig.field_center().y)
	target_y = position.y


func configure(difficulty: Dictionary) -> void:
	_speed = float(difficulty["ai_speed"])
	_error_range = float(difficulty["ai_error"])
	_smooth = float(difficulty["ai_smooth"])
	_blunder_chance = float(difficulty["blunder_chance"])
	_blunder_amount = float(difficulty["blunder_amount"])


func reset() -> void:
	position.y = GameConfig.field_center().y
	target_y = position.y
	velocity_y = 0.0
	flash = 0.0
	_read_error = 0.0
	queue_redraw()


## Dipanggil setiap bola mulai bergerak ke arah AI; mengacak "kesalahan baca".
func prepare_read() -> void:
	var err := _error_range * randf_range(-1.0, 1.0)
	if _blunder_chance > 0.0 and randf() < _blunder_chance:
		err += randf_range(-_blunder_amount, _blunder_amount)
	_read_error = err


func tick(delta: float, ball: Ball) -> void:
	_time += delta
	var target := GameConfig.field_center().y + sin(_time * 1.2) * 36.0
	if ball.active and ball.velocity.x > 0.0:
		target = _predict_ball_y(ball) + _read_error
	target = clamp_y(target)
	target_y = lerpf(target_y, target, 1.0 - exp(-_smooth * delta))
	var prev := position.y
	position.y = clamp_y(move_toward(position.y, target_y, _speed * delta))
	velocity_y = (position.y - prev) / maxf(delta, 0.0001)
	tick_flash(delta)


func _predict_ball_y(ball: Ball) -> float:
	if ball.velocity.x <= 0.0:
		return GameConfig.field_center().y
	var t := (GameConfig.AI_X - ball.position.x) / ball.velocity.x
	var y := ball.position.y + ball.velocity.y * t
	var top := GameConfig.FIELD_RECT.position.y + GameConfig.BALL_RADIUS
	var bottom := GameConfig.FIELD_RECT.end.y - GameConfig.BALL_RADIUS
	var span := bottom - top
	var rel := fposmod(y - top, span * 2.0)
	if rel > span:
		rel = span * 2.0 - rel
	return top + rel
