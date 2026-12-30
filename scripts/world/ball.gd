# SPDX-License-Identifier: MIT
class_name Ball
extends Node2D
## Bola: hanya visual (posisi/kecepatan datang dari PongMatch atau snapshot server).
## Mengurus jejak, ring tunggu servis, dan gambar glow.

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


## Sinkronkan tampilan dengan state simulasi/snapshot lalu gambar ulang.
func sync(pos: Vector2, vel: Vector2, is_active: bool, delta: float) -> void:
	position = pos
	velocity = vel
	active = is_active
	_time += delta
	_update_trail(delta)
	queue_redraw()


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
	else:
		_trail.clear()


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
