# SPDX-License-Identifier: MIT
class_name Background
extends Node2D
## Latar belakang neon: glow lembut, grid bergerak, dan ambient kiri/kanan.

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var view := GameConfig.VIEW_SIZE
	var center := GameConfig.field_center()
	draw_rect(Rect2(-80.0, -80.0, view.x + 160.0, view.y + 160.0), GameConfig.COL_BG)
	for i in 9:
		draw_circle(center, 520.0 - i * 48.0, Color(0.1, 0.35, 0.75, 0.009))
	for i in 5:
		draw_circle(Vector2(0.0, view.y * 0.5), 240.0 - i * 40.0, Color(GameConfig.COL_PLAYER, 0.006))
		draw_circle(Vector2(view.x, view.y * 0.5), 240.0 - i * 40.0, Color(GameConfig.COL_AI, 0.006))

	var grid_color := Color(0.25, 0.45, 0.8, 0.035)
	var step := 48.0
	var x := -step + fmod(_time * 6.0, step)
	while x < view.x + step:
		draw_line(Vector2(x, 0.0), Vector2(x, view.y), grid_color)
		x += step
	var y := -step + fmod(_time * 4.0, step)
	while y < view.y + step:
		draw_line(Vector2(0.0, y), Vector2(view.x, y), grid_color)
		y += step
