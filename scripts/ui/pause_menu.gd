# SPDX-License-Identifier: MIT
class_name PauseMenu
extends Control
## Overlay pause: lanjut bermain atau kembali ke menu.

signal resume_requested
signal menu_requested

const BUTTON_SIZE := Vector2(230.0, 58.0)
const BUTTON_GAP := 24.0

var _time := 0.0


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
		Sfx.play("click", 1.1, -4.0)
		resume_requested.emit()
	elif _over_rect(1).has_point(pos):
		Sfx.play("click", 0.9, -4.0)
		menu_requested.emit()


func _handle_key(keycode: int) -> void:
	if keycode == KEY_P or keycode == KEY_ESCAPE or keycode == KEY_ENTER \
			or keycode == KEY_KP_ENTER or keycode == KEY_SPACE:
		Sfx.play("click", 1.1, -4.0)
		resume_requested.emit()
	elif keycode == KEY_Q or keycode == KEY_BACKSPACE:
		Sfx.play("click", 0.9, -4.0)
		menu_requested.emit()


func _over_rect(i: int) -> Rect2:
	var total := BUTTON_SIZE.x * 2.0 + BUTTON_GAP
	var x0 := GameConfig.VIEW_SIZE.x * 0.5 - total * 0.5
	return Rect2(x0 + i * (BUTTON_SIZE.x + BUTTON_GAP), 420.0, BUTTON_SIZE.x, BUTTON_SIZE.y)


func _draw() -> void:
	UiKit.dim(self, 0.72)
	var cx := GameConfig.VIEW_SIZE.x * 0.5
	var mouse := get_local_mouse_position()
	UiKit.text(self, "PAUSED", cx, 258.0, 76, GameConfig.COL_TEXT,
			Color(GameConfig.COL_PLAYER, 0.4), 12)
	UiKit.text(self, "PERMAINAN DIJEDA", cx, 300.0, 16, Color(GameConfig.COL_TEXT, 0.5))
	var left := _over_rect(0)
	var right := _over_rect(1)
	UiKit.button(self, left, "LANJUTKAN", GameConfig.COL_PLAYER, left.has_point(mouse), 22, true)
	UiKit.button(self, right, "KE MENU", GameConfig.COL_AI, right.has_point(mouse), 22, false)
	UiKit.text(self, "P / Esc / Enter  :  lanjut     Q  :  menu", cx, 536.0, 15,
			Color(GameConfig.COL_TEXT, 0.42))
