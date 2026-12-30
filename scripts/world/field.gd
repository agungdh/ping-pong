# SPDX-License-Identifier: MIT
class_name GameField
extends Node2D
## Garis lapangan (border + garis tengah putus-putus) dan kilatan saat gol.

const BORDER_BASE := Color(0.48, 0.74, 1.0)

var _goal_flash := 0.0
var _goal_color := GameConfig.COL_PLAYER


func reset() -> void:
	_goal_flash = 0.0
	queue_redraw()


func flash_goal(color: Color) -> void:
	_goal_flash = 1.0
	_goal_color = color
	queue_redraw()


func tick(delta: float) -> void:
	if _goal_flash <= 0.0:
		return
	_goal_flash = maxf(0.0, _goal_flash - delta * 2.2)
	queue_redraw()


func _draw() -> void:
	_draw_goal_flash()
	_draw_border()
	_draw_center_line()


func _draw_goal_flash() -> void:
	if _goal_flash <= 0.0:
		return
	var field := GameConfig.FIELD_RECT
	var a := _goal_flash * _goal_flash * 0.35
	if _goal_color == GameConfig.COL_PLAYER:
		draw_rect(Rect2(field.end.x - 70.0, field.position.y, 70.0, field.size.y), Color(_goal_color, a * 0.5))
		draw_rect(Rect2(field.end.x - 5.0, field.position.y, 5.0, field.size.y), Color(_goal_color, a))
	else:
		draw_rect(Rect2(field.position.x, field.position.y, 70.0, field.size.y), Color(_goal_color, a * 0.5))
		draw_rect(Rect2(field.position.x, field.position.y, 5.0, field.size.y), Color(_goal_color, a))


func _draw_border() -> void:
	for layer in [[16.0, 0.045], [10.0, 0.08], [4.0, 0.35], [1.5, 0.85]]:
		draw_rect(GameConfig.FIELD_RECT, Color(BORDER_BASE, float(layer[1])), false, float(layer[0]))


func _draw_center_line() -> void:
	var field := GameConfig.FIELD_RECT
	var cx := field.get_center().x
	var y := field.position.y + 22.0
	while y < field.end.y - 26.0:
		draw_rect(Rect2(cx - 1.5, y, 3.0, 18.0), Color(0.55, 0.75, 1.0, 0.22))
		y += 36.0
