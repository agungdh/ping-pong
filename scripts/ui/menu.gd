# SPDX-License-Identifier: MIT
class_name MainMenu
extends Control
## Layar menu utama: judul neon, pilih kesulitan, tombol mulai.
## Menangani input sendiri dan memberi tahu Main lewat signal.

signal start_requested(difficulty: int)
signal online_requested

const PILL_SIZE := Vector2(184.0, 54.0)
const PILL_GAP := 20.0
const START_SIZE := Vector2(220.0, 60.0)
const START_GAP := 20.0

var _difficulty := 1
var _time := 0.0
var _version: String = str(ProjectSettings.get_setting("application/config/version", "dev"))


func _ready() -> void:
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
	for i in GameConfig.DIFFICULTIES.size():
		if _diff_rect(i).has_point(pos):
			_select_difficulty(i)
			return
	if _start_rect().has_point(pos):
		_start()
	elif _online_rect().has_point(pos):
		_online()


func _handle_key(keycode: int) -> void:
	if keycode == KEY_ENTER or keycode == KEY_KP_ENTER or keycode == KEY_SPACE:
		_start()
	elif keycode == KEY_O:
		_online()
	elif keycode == KEY_LEFT or keycode == KEY_A:
		_select_difficulty(_difficulty - 1)
	elif keycode == KEY_RIGHT or keycode == KEY_D:
		_select_difficulty(_difficulty + 1)
	elif keycode == KEY_1 or keycode == KEY_2 or keycode == KEY_3:
		_select_difficulty([KEY_1, KEY_2, KEY_3].find(keycode))


func _select_difficulty(index: int) -> void:
	var clamped := clampi(index, 0, GameConfig.DIFFICULTIES.size() - 1)
	if clamped == _difficulty:
		return
	_difficulty = clamped
	Sfx.play("click", 0.9 + _difficulty * 0.1, -4.0)
	queue_redraw()


func _start() -> void:
	Sfx.play("click", 1.2, -4.0)
	start_requested.emit(_difficulty)


func _online() -> void:
	Sfx.play("click", 1.2, -4.0)
	online_requested.emit()


func _diff_rect(i: int) -> Rect2:
	var count := float(GameConfig.DIFFICULTIES.size())
	var total := PILL_SIZE.x * count + PILL_GAP * (count - 1.0)
	var x0 := (GameConfig.VIEW_SIZE.x - total) * 0.5
	return Rect2(x0 + i * (PILL_SIZE.x + PILL_GAP), 316.0, PILL_SIZE.x, PILL_SIZE.y)


func _start_rect() -> Rect2:
	var total := START_SIZE.x * 2.0 + START_GAP
	return Rect2(GameConfig.VIEW_SIZE.x * 0.5 - total * 0.5, 420.0, START_SIZE.x, START_SIZE.y)


func _online_rect() -> Rect2:
	var start := _start_rect()
	return Rect2(start.position.x + START_SIZE.x + START_GAP, 420.0, START_SIZE.x, START_SIZE.y)


func _draw() -> void:
	UiKit.dim(self, 0.55)
	var cx := GameConfig.VIEW_SIZE.x * 0.5
	var mouse := get_local_mouse_position()
	var pulse := 0.5 + 0.5 * sin(_time * 2.2)

	UiKit.text(self, "NEON PONG", cx, 186.0, 112, GameConfig.COL_TEXT,
			Color(GameConfig.COL_PLAYER, 0.4 + pulse * 0.25), 16)
	draw_line(Vector2(cx - 150.0, 206.0), Vector2(cx + 150.0, 206.0), Color(GameConfig.COL_PLAYER, 0.55), 2.0)
	draw_line(Vector2(cx - 70.0, 206.0), Vector2(cx + 70.0, 206.0), Color(GameConfig.COL_AI, 0.7), 3.0)
	UiKit.text(self, "KALAHKAN AI ATAU TANTANG PEMAIN LAIN  |  CAPAI %d POIN" % GameConfig.WIN_SCORE,
			cx, 250.0, 18, Color(GameConfig.COL_TEXT, 0.62))
	UiKit.text(self, "PILIH TINGKAT KESULITAN", cx, 300.0, 14, Color(GameConfig.COL_TEXT, 0.42))

	for i in GameConfig.DIFFICULTIES.size():
		var data: Dictionary = GameConfig.DIFFICULTIES[i]
		var rect := _diff_rect(i)
		var accent: Color = data["color"]
		var selected := i == _difficulty
		var hovered := rect.has_point(mouse)
		UiKit.pill(self, rect, accent, selected, hovered)
		UiKit.text(self, str(data["name"]), rect.get_center().x, rect.get_center().y + 7.0, 20,
				Color(GameConfig.COL_TEXT, 1.0 if selected else (0.8 if hovered else 0.5)))

	var start_rect := _start_rect()
	UiKit.button(self, start_rect, "MULAI", GameConfig.COL_PLAYER, start_rect.has_point(mouse), 24, true)
	var online_rect := _online_rect()
	UiKit.button(self, online_rect, "MULTIPLAYER", GameConfig.COL_AI, online_rect.has_point(mouse), 21, false)
	UiKit.text(self, "Mouse / W-S / Sentuh  :  gerakkan paddle", cx, 548.0, 16,
			Color(GameConfig.COL_TEXT, 0.5))
	UiKit.text(self, "Enter  :  main lokal    O / klik MULTIPLAYER  :  online    A-D / 1-3  :  kesulitan    M  :  suara",
			cx, 580.0, 14, Color(GameConfig.COL_TEXT, 0.34))
	UiKit.text(self, "v%s" % _version, cx, 616.0, 13, Color(GameConfig.COL_TEXT, 0.3))
