# SPDX-License-Identifier: MIT
class_name Paddle
extends Node2D
## Dasar paddle: bentuk neon, kotak tabrakan, dan kilatan saat memantulkan bola.

var color := GameConfig.COL_PLAYER
var velocity_y := 0.0
var flash := 0.0


func get_rect() -> Rect2:
	return Rect2(position - GameConfig.PADDLE_SIZE * 0.5, GameConfig.PADDLE_SIZE)


func clamp_y(y: float) -> float:
	var half_h := GameConfig.PADDLE_SIZE.y * 0.5
	return clampf(y, GameConfig.FIELD_RECT.position.y + half_h, GameConfig.FIELD_RECT.end.y - half_h)


func bump() -> void:
	flash = 1.0
	queue_redraw()


func tick_flash(delta: float) -> void:
	if flash > 0.0:
		flash = maxf(0.0, flash - delta * 5.0)
		queue_redraw()


func _draw() -> void:
	var rect := Rect2(-GameConfig.PADDLE_SIZE * 0.5, GameConfig.PADDLE_SIZE)
	var f := 1.0 + flash * 0.25
	draw_rect(rect.grow(14.0 * f), Color(color, 0.045 + flash * 0.06))
	draw_rect(rect.grow(8.0 * f), Color(color, 0.1 + flash * 0.1))
	draw_rect(rect.grow(3.0), Color(color, 0.35 + flash * 0.3))
	draw_rect(rect, Color(color, 0.95).lerp(Color(1, 1, 1, 1), flash * 0.6))
	draw_rect(Rect2(rect.position.x + 5.0, rect.position.y + 6.0, 3.0, rect.size.y - 12.0),
			Color(1, 1, 1, 0.45 + flash * 0.4))
