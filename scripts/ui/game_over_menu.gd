# SPDX-License-Identifier: MIT
class_name GameOverMenu
extends Control
## Overlay akhir permainan: hasil menang/kalah, skor akhir, dan tombol aksi.

signal restart_requested
signal menu_requested

const BUTTON_SIZE := Vector2(230.0, 58.0)
const BUTTON_GAP := 24.0

var _won := true
var _player_score := 0
var _ai_score := 0
var _time := 0.0


func show_result(won: bool, player_score: int, ai_score: int) -> void:
	_won = won
	_player_score = player_score
	_ai_score = ai_score
	_time = 0.0
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_handle_click(event.position)
	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_handle_key(event.keycode)


func _handle_click(pos: Vector2) -> void:
	if _over_rect(0).has_point(pos):
		Sfx.play("click", 1.2, -4.0)
		restart_requested.emit()
	elif _over_rect(1).has_point(pos):
		Sfx.play("click", 0.9, -4.0)
		menu_requested.emit()


func _handle_key(keycode: int) -> void:
	if keycode == KEY_ENTER or keycode == KEY_KP_ENTER or keycode == KEY_SPACE or keycode == KEY_R:
		Sfx.play("click", 1.2, -4.0)
		restart_requested.emit()
	elif keycode == KEY_ESCAPE or keycode == KEY_Q:
		Sfx.play("click", 0.9, -4.0)
		menu_requested.emit()


func _over_rect(i: int) -> Rect2:
	var total := BUTTON_SIZE.x * 2.0 + BUTTON_GAP
	var x0 := GameConfig.VIEW_SIZE.x * 0.5 - total * 0.5
	return Rect2(x0 + i * (BUTTON_SIZE.x + BUTTON_GAP), 420.0, BUTTON_SIZE.x, BUTTON_SIZE.y)


func _draw() -> void:
	UiKit.dim(self, 0.7)
	var cx := GameConfig.VIEW_SIZE.x * 0.5
	var mouse := get_local_mouse_position()
	var accent: Color = GameConfig.COL_PLAYER if _won else GameConfig.COL_AI
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)

	UiKit.text(self, "KAMU MENANG!" if _won else "KAMU KALAH!", cx, 236.0, 88,
			GameConfig.COL_TEXT, Color(accent, 0.35 + pulse * 0.25), 14)
	UiKit.text(self, "SKOR AKHIR", cx, 286.0, 15, Color(GameConfig.COL_TEXT, 0.48))
	UiKit.text(self, str(_player_score), cx - 70.0, 356.0, 64, GameConfig.COL_PLAYER,
			Color(GameConfig.COL_PLAYER, 0.3), 8)
	UiKit.text(self, "-", cx, 350.0, 48, Color(GameConfig.COL_TEXT, 0.5))
	UiKit.text(self, str(_ai_score), cx + 70.0, 356.0, 64, GameConfig.COL_AI,
			Color(GameConfig.COL_AI, 0.3), 8)

	var left := _over_rect(0)
	var right := _over_rect(1)
	UiKit.button(self, left, "MAIN LAGI", GameConfig.COL_PLAYER, left.has_point(mouse), 22, true)
	UiKit.button(self, right, "MENU", GameConfig.COL_AI, right.has_point(mouse), 22, false)
	UiKit.text(self, "Enter / R  :  main lagi     Esc  :  menu", cx, 536.0, 15,
			Color(GameConfig.COL_TEXT, 0.42))
