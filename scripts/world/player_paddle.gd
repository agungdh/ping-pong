# SPDX-License-Identifier: MIT
class_name PlayerPaddle
extends Paddle
## Paddle yang dikendalikan pemain lokal: mouse, sentuh (drag), atau keyboard (W/S, panah).
## Hanya mengurus input target_y; posisi hasil simulasi diatur oleh Main/PongMatch.

var enabled := false
var target_y := 0.0


func _ready() -> void:
	place(0)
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
	elif event is InputEventScreenTouch and event.pressed:
		target_y = event.position.y
	elif event is InputEventScreenDrag:
		target_y = event.position.y


## Baca tombol keyboard dan perbarui target_y (tanpa menggerakkan posisi).
func tick_input(delta: float) -> void:
	if not enabled:
		return
	var axis := 0.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		axis -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		axis += 1.0
	if axis != 0.0:
		target_y += axis * GameConfig.PLAYER_KEY_SPEED * delta
	target_y = clamp_y(target_y)
