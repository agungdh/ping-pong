# SPDX-License-Identifier: MIT
class_name OnlineOverMenu
extends Control
## Overlay akhir pertandingan online: hasil, vote rematch, dan tombol keluar.
## Dipakai juga oleh penonton (hanya tombol keluar).

signal rematch_requested
signal leave_requested

const BUTTON_SIZE := Vector2(230.0, 58.0)
const BUTTON_GAP := 24.0

var _data: Dictionary = {}
var _voted := false
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


func show_result(data: Dictionary) -> void:
	_data = data.duplicate(true)
	_voted = _my_vote()
	_time = 0.0
	visible = true
	queue_redraw()


func refresh(data: Dictionary) -> void:
	if not visible:
		return
	_data = data.duplicate(true)
	if _my_vote():
		_voted = true
	queue_redraw()


func hide_over() -> void:
	visible = false


func _my_vote() -> bool:
	if bool(_data.get("spectating", false)):
		return false
	var slot := int(_data.get("local_slot", 0))
	var rm: Array = _data.get("rematch", [false, false])
	return slot >= 0 and slot < rm.size() and bool(rm[slot])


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
	elif event is InputEventKey and event.pressed and not event.echo:
		_handle_key(event.keycode)


func _handle_click(pos: Vector2) -> void:
	if bool(_data.get("spectating", false)):
		if _spec_leave_rect().has_point(pos):
			Sfx.play("click", 0.9, -4.0)
			leave_requested.emit()
		return
	if _over_rect(0).has_point(pos):
		_request_rematch()
	elif _over_rect(1).has_point(pos):
		Sfx.play("click", 0.9, -4.0)
		leave_requested.emit()


func _handle_key(keycode: int) -> void:
	var spectating := bool(_data.get("spectating", false))
	if spectating:
		if keycode == KEY_ESCAPE or keycode == KEY_ENTER or keycode == KEY_KP_ENTER or keycode == KEY_SPACE:
			Sfx.play("click", 0.9, -4.0)
			leave_requested.emit()
		return
	if keycode == KEY_ENTER or keycode == KEY_KP_ENTER or keycode == KEY_SPACE or keycode == KEY_R:
		_request_rematch()
	elif keycode == KEY_ESCAPE or keycode == KEY_Q:
		Sfx.play("click", 0.9, -4.0)
		leave_requested.emit()


func _request_rematch() -> void:
	if _voted or not bool(_data.get("can_rematch", true)):
		return
	_voted = true
	Sfx.play("click", 1.2, -4.0)
	rematch_requested.emit()
	queue_redraw()


func _over_rect(i: int) -> Rect2:
	var total := BUTTON_SIZE.x * 2.0 + BUTTON_GAP
	var x0 := GameConfig.VIEW_SIZE.x * 0.5 - total * 0.5
	return Rect2(x0 + i * (BUTTON_SIZE.x + BUTTON_GAP), 420.0, BUTTON_SIZE.x, BUTTON_SIZE.y)


func _spec_leave_rect() -> Rect2:
	return Rect2(GameConfig.VIEW_SIZE.x * 0.5 - BUTTON_SIZE.x * 0.5, 420.0, BUTTON_SIZE.x, BUTTON_SIZE.y)


func _draw() -> void:
	if _data.is_empty():
		return
	var cx := GameConfig.VIEW_SIZE.x * 0.5
	var mouse := get_local_mouse_position()
	var pulse := 0.5 + 0.5 * sin(_time * 3.0)
	var spectating := bool(_data.get("spectating", false))
	var winner := clampi(int(_data.get("winner", 0)), 0, 1)
	var scores: Array = _data.get("scores", [0, 0])
	var names: Array = _data.get("names", ["Pemain 1", "Pemain 2"])
	var local_slot := int(_data.get("local_slot", 0))
	var rematch: Array = _data.get("rematch", [false, false])
	var connected: Array = _data.get("connected", [true, true])
	var can_rematch := bool(_data.get("can_rematch", true))
	var left_name := str(names[0]) if str(names[0]) != "" else "Pemain 1"
	var right_name := str(names[1]) if str(names[1]) != "" else "Pemain 2"
	var won := winner == local_slot
	var title := "KAMU MENANG!" if won else "KAMU KALAH!"
	var accent: Color = GameConfig.COL_PLAYER if won else GameConfig.COL_AI
	if spectating:
		title = "%s MENANG!" % (left_name if winner == 0 else right_name).to_upper()
		accent = GameConfig.COL_PLAYER if winner == 0 else GameConfig.COL_AI
	UiKit.dim(self, 0.72)
	UiKit.text(self, title, cx, 220.0, 78, GameConfig.COL_TEXT,
			Color(accent, 0.35 + pulse * 0.25), 14)
	UiKit.text(self, "SKOR AKHIR", cx, 270.0, 15, Color(GameConfig.COL_TEXT, 0.48))
	UiKit.text(self, left_name, cx - 140.0, 308.0, 15, Color(GameConfig.COL_PLAYER, 0.7))
	UiKit.text(self, right_name, cx + 140.0, 308.0, 15, Color(GameConfig.COL_AI, 0.7))
	UiKit.text(self, str(int(scores[0])), cx - 70.0, 372.0, 62, GameConfig.COL_PLAYER,
			Color(GameConfig.COL_PLAYER, 0.3), 8)
	UiKit.text(self, "-", cx, 364.0, 46, Color(GameConfig.COL_TEXT, 0.5))
	UiKit.text(self, str(int(scores[1])), cx + 70.0, 372.0, 62, GameConfig.COL_AI,
			Color(GameConfig.COL_AI, 0.3), 8)

	var status := ""
	if spectating:
		var btn := _spec_leave_rect()
		UiKit.button(self, btn, "KELUAR", GameConfig.COL_AI, btn.has_point(mouse), 22, false)
		if bool(rematch[0]) and bool(rematch[1]):
			status = "Kedua pemain siap rematch. Memulai ulang..."
		else:
			status = "Menunggu pemain memulai rematch."
	else:
		var left := _over_rect(0)
		var right := _over_rect(1)
		var rematch_label := "REMATCH"
		if not can_rematch:
			rematch_label = "TIDAK TERSEDIA"
		elif _voted:
			rematch_label = "MENUNGGU..."
		var rematch_enabled := can_rematch and not _voted
		UiKit.button(self, left, rematch_label, GameConfig.COL_PLAYER,
				left.has_point(mouse) and rematch_enabled, 22, rematch_enabled)
		UiKit.button(self, right, "KELUAR", GameConfig.COL_AI, right.has_point(mouse), 22, false)
		var opp := 1 - local_slot
		if not can_rematch:
			status = "Lawan sudah keluar. Tekan KELUAR."
		elif opp < connected.size() and not bool(connected[opp]):
			status = "Lawan terputus. Menunggu koneksi ulang..."
		elif _voted:
			status = "Menunggu lawan menekan REMATCH..."
		elif bool(rematch[opp]):
			status = "Lawan ingin rematch! Tekan REMATCH."
		else:
			status = "Tekan REMATCH untuk main lagi, atau KELUAR."
	UiKit.text(self, status, cx, 540.0, 15, Color(GameConfig.COL_TEXT, 0.55))
	var hint := "Esc  :  keluar"
	if not spectating:
		hint = "Enter / R  :  rematch     Esc  :  keluar"
	UiKit.text(self, hint, cx, 580.0, 14, Color(GameConfig.COL_TEXT, 0.4))
