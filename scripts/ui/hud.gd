# SPDX-License-Identifier: MIT
class_name Hud
extends Control
## HUD dalam permainan: skor besar, label pemain/AI, reli, dan petunjuk tombol.

var _scores: Array[int] = [0, 0]
var _score_pop: Array[float] = [0.0, 0.0]
var _rally := 0
var _muted := false
var _name_left := "KAMU"
var _name_right := "AI"
var _online := false
var _spectating := false
var _connection_text := ""


func _process(delta: float) -> void:
	if not visible:
		return
	var dirty := false
	for i in 2:
		if _score_pop[i] > 0.0:
			_score_pop[i] = maxf(0.0, _score_pop[i] - delta * 3.0)
			dirty = true
	if dirty:
		queue_redraw()


func reset() -> void:
	_scores[0] = 0
	_scores[1] = 0
	_score_pop[0] = 0.0
	_score_pop[1] = 0.0
	_rally = 0
	queue_redraw()


func add_score(who: int, new_score: int) -> void:
	_scores[who] = new_score
	_score_pop[who] = 1.0
	queue_redraw()


## Perbarui skor tanpa animasi pop (sinkronisasi snapshot).
func set_score(who: int, new_score: int) -> void:
	if _scores[who] == new_score:
		return
	_scores[who] = new_score
	queue_redraw()


func set_connection_status(text: String) -> void:
	_connection_text = text
	queue_redraw()


func set_rally(value: int) -> void:
	_rally = value
	queue_redraw()


func set_muted(value: bool) -> void:
	_muted = value
	queue_redraw()


## Atur label pemain kiri/kanan serta mode online/penonton.
func configure(name_left: String, name_right: String, online: bool, spectating: bool) -> void:
	_name_left = name_left
	_name_right = name_right
	_online = online
	_spectating = spectating
	queue_redraw()


func _draw() -> void:
	var cx := GameConfig.field_center().x
	for i in 2:
		var col: Color = GameConfig.COL_PLAYER if i == 0 else GameConfig.COL_AI
		var pop := _score_pop[i]
		var x := cx - 138.0 if i == 0 else cx + 138.0
		var size := int(94.0 + pop * 14.0)
		var base_y := 164.0 - pop * 10.0
		UiKit.text(self, str(_scores[i]), x, base_y, size, Color(col, 0.92),
				Color(col, 0.28 + pop * 0.3), 10 + int(pop * 6.0))
		var label := _name_left if i == 0 else _name_right
		UiKit.text(self, label, x, 190.0, 14, Color(col, 0.5))

	var hint := "P / Esc: PAUSE"
	if _spectating:
		hint = "Esc: KELUAR"
	elif _online:
		hint = "Esc: MENYERAH"
	UiKit.text(self, hint, 100.0, 32.0, 13, Color(GameConfig.COL_TEXT, 0.32))
	var sound_label := "M: SUARA OFF" if _muted else "M: SUARA ON"
	UiKit.text(self, sound_label, GameConfig.VIEW_SIZE.x - 100.0, 32.0, 13,
			Color(GameConfig.COL_TEXT, 0.32))
	if _rally > 0:
		UiKit.text(self, "RALLY %d" % _rally, cx, 32.0, 13,
				Color(GameConfig.COL_BALL, 0.28 + minf(float(_rally), 12.0) * 0.02))
	if not _connection_text.is_empty():
		UiKit.text(self, _connection_text, cx, 62.0, 15, Color(1.0, 0.8, 0.55),
				Color(GameConfig.COL_AI, 0.5), 4)
