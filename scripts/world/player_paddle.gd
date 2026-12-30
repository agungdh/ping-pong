# SPDX-License-Identifier: MIT
class_name PlayerPaddle
extends Paddle
## Paddle pemain: dikendalikan mouse atau keyboard (W/S, panah atas/bawah).

var enabled := false
var target_y := 0.0


func _ready() -> void:
	color = GameConfig.COL_PLAYER
	position = Vector2(GameConfig.PLAYER_X, GameConfig.field_center().y)
	target_y = position.y


func reset() -> void:
	position.y = GameConfig.field_center().y
	target_y = position.y
	velocity_y = 0.0
	flash = 0.0
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not enabled:
		return
	if event is InputEventMouseMotion:
		target_y = event.position.y


func tick(delta: float) -> void:
	var axis := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		axis -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		axis += 1.0
	if axis != 0.0:
		target_y += axis * GameConfig.PLAYER_KEY_SPEED * delta
	target_y = clamp_y(target_y)
	var prev := position.y
	var weight := 1.0 - exp(-26.0 * delta)
	position.y = clamp_y(lerpf(position.y, target_y, weight))
	velocity_y = (position.y - prev) / maxf(delta, 0.0001)
	tick_flash(delta)
