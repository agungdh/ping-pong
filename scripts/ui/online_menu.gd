# SPDX-License-Identifier: MIT
class_name OnlineMenu
extends Control
## Layar multiplayer online: connect ke server, lobi (buat/gabung/tonton), ruang tunggu room,
## dan bar penonton. Semua aksi dikirim ke Main lewat signal.

signal back_requested
signal connect_requested(url: String, name: String)
signal create_requested
signal join_requested(code: String)
signal watch_requested(code: String)
signal leave_room_requested
signal ready_requested(ready: bool)

enum Screen { NONE, CONNECT, LOBBY, ROOM, SPECTATE }

const EDIT_H := 48.0

var screen: int = Screen.NONE
var _room: Dictionary = {}
var _status_text := ""
var _status_error := false
var _identity_text := ""
var _reconnecting := false
var _reconnect_text := ""
var _time := 0.0
var _server_url := ""
var _name_edit: LineEdit
var _code_edit: LineEdit
var _cfg := ConfigFile.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_edit = _make_edit("Nama kamu", NetConfig.MAX_NAME_LENGTH, true)
	_code_edit = _make_edit("KODE", NetConfig.ROOM_CODE_LENGTH, true)
	for edit in [_name_edit, _code_edit]:
		add_child(edit)
		edit.visible = false
		edit.text_submitted.connect(_on_edit_submitted.bind(edit))
	_code_edit.text_changed.connect(_on_code_changed)
	_cfg.load("user://net.cfg")
	var saved_name := str(_cfg.get_value("net", "player_name", ""))
	if saved_name.strip_edges().is_empty():
		saved_name = "Pemain%d" % randi_range(10, 99)
	_name_edit.text = saved_name
	visible = false
	queue_redraw()


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	queue_redraw()


# ------------------------------------------------------------------ PUBLIK ----

func open_connecting(url: String, name_text: String, message: String = "", is_error: bool = false) -> void:
	screen = Screen.CONNECT
	_room = {}
	_server_url = url
	_name_edit.text = name_text
	_status_text = message
	_status_error = is_error
	_reconnecting = false
	_identity_text = ""
	visible = true
	_layout_edits()
	queue_redraw()


func open_lobby() -> void:
	screen = Screen.LOBBY
	_room = {}
	_code_edit.text = ""
	_status_text = ""
	_status_error = false
	_reconnecting = false
	visible = true
	_layout_edits()
	queue_redraw()


func open_room(room: Dictionary) -> void:
	screen = Screen.ROOM
	_room = room
	visible = true
	_layout_edits()
	queue_redraw()


func open_spectate(room: Dictionary) -> void:
	screen = Screen.SPECTATE
	_room = room
	visible = true
	_layout_edits()
	queue_redraw()


func hide_all() -> void:
	screen = Screen.NONE
	visible = false
	for edit in [_name_edit, _code_edit]:
		edit.release_focus()
		edit.visible = false


## Nama pemain yang akan dikirim ke server; juga menyimpannya ke user://net.cfg.
func current_name() -> String:
	var pname := NetConfig.sanitize_name(_name_edit.text)
	_name_edit.text = pname
	_cfg.set_value("net", "player_name", pname)
	_cfg.save("user://net.cfg")
	return pname


func set_identity(name_text: String, url: String) -> void:
	_identity_text = "%s  ·  %s" % [name_text, url]
	queue_redraw()


func set_status(text: String, is_error: bool = false) -> void:
	_status_text = text
	_status_error = is_error
	queue_redraw()


func set_room(room: Dictionary) -> void:
	_room = room
	queue_redraw()


func set_reconnecting(flag: bool, text: String = "") -> void:
	_reconnecting = flag
	_reconnect_text = text
	if not flag:
		_reconnect_text = ""
	queue_redraw()


# ------------------------------------------------------------------- INPUT ----

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			_handle_click(event.position)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if screen == Screen.CONNECT or screen == Screen.LOBBY:
				Sfx.play("click", 0.9, -4.0)
				back_requested.emit()
			elif screen == Screen.ROOM or screen == Screen.SPECTATE:
				Sfx.play("click", 0.9, -4.0)
				leave_room_requested.emit()


func _handle_click(pos: Vector2) -> void:
	match screen:
		Screen.CONNECT:
			if _connect_rect().has_point(pos) and _status_error:
				_submit_connect()
			elif _back_connect_rect().has_point(pos):
				Sfx.play("click", 0.9, -4.0)
				back_requested.emit()
		Screen.LOBBY:
			if _create_rect().has_point(pos):
				_stop_editing()
				current_name()
				Sfx.play("click", 1.2, -4.0)
				_status_text = ""
				create_requested.emit()
			elif _join_rect().has_point(pos):
				_submit_join()
			elif _watch_rect().has_point(pos):
				_submit_watch()
			elif _lobby_back_rect().has_point(pos):
				Sfx.play("click", 0.9, -4.0)
				back_requested.emit()
		Screen.ROOM:
			if _ready_rect().has_point(pos) and not _is_spectator():
				_stop_editing()
				Sfx.play("click", 1.1, -4.0)
				ready_requested.emit(not _my_ready())
			elif _room_leave_rect().has_point(pos):
				Sfx.play("click", 0.9, -4.0)
				leave_room_requested.emit()
		Screen.SPECTATE:
			if _spectate_leave_rect().has_point(pos):
				Sfx.play("click", 0.9, -4.0)
				leave_room_requested.emit()


func _on_edit_submitted(_text: String, edit: LineEdit) -> void:
	if screen == Screen.CONNECT:
		if _status_error:
			_submit_connect()
	elif screen == Screen.LOBBY:
		if edit == _code_edit:
			_submit_join()
		elif edit == _name_edit:
			_code_edit.grab_focus()


func _on_code_changed(new_text: String) -> void:
	var clean := NetConfig.sanitize_code(new_text)
	if clean != new_text:
		_code_edit.text = clean
		_code_edit.caret_column = clean.length()


func _submit_connect() -> void:
	if not NetConfig.webrtc_available():
		set_status("Perangkat/build ini belum mendukung WebRTC.", true)
		return
	var url := _server_url
	if url.is_empty():
		url = NetConfig.default_server_url()
	var pname := current_name()
	_stop_editing()
	Sfx.play("click", 1.2, -4.0)
	set_status("Menghubungkan ke server...", false)
	connect_requested.emit(url, pname)


func _submit_join() -> void:
	var code := NetConfig.sanitize_code(_code_edit.text)
	if code.length() != NetConfig.ROOM_CODE_LENGTH:
		set_status("Kode room harus %d karakter." % NetConfig.ROOM_CODE_LENGTH, true)
		return
	_stop_editing()
	current_name()
	Sfx.play("click", 1.1, -4.0)
	set_status("Bergabung ke room %s..." % code, false)
	join_requested.emit(code)


func _submit_watch() -> void:
	var code := NetConfig.sanitize_code(_code_edit.text)
	if code.length() != NetConfig.ROOM_CODE_LENGTH:
		set_status("Kode room harus %d karakter." % NetConfig.ROOM_CODE_LENGTH, true)
		return
	_stop_editing()
	current_name()
	Sfx.play("click", 1.1, -4.0)
	set_status("Menonton room %s..." % code, false)
	watch_requested.emit(code)


func _stop_editing() -> void:
	for edit in [_name_edit, _code_edit]:
		edit.release_focus()


# ------------------------------------------------------------------ LAYOUT ----

func _cx() -> float:
	return GameConfig.VIEW_SIZE.x * 0.5


func _connect_rect() -> Rect2:
	return Rect2(_cx() - 140.0, 386.0, 280.0, 56.0)


func _back_connect_rect() -> Rect2:
	return Rect2(_cx() - 110.0, 462.0, 220.0, 46.0)


func _create_rect() -> Rect2:
	return Rect2(_cx() - 220.0, 244.0, 440.0, 58.0)


func _join_rect() -> Rect2:
	return Rect2(_cx() - 232.0, 426.0, 214.0, 50.0)


func _watch_rect() -> Rect2:
	return Rect2(_cx() + 18.0, 426.0, 214.0, 50.0)


func _lobby_back_rect() -> Rect2:
	return Rect2(_cx() - 110.0, 506.0, 220.0, 42.0)


func _ready_rect() -> Rect2:
	return Rect2(_cx() - 130.0, 420.0, 260.0, 56.0)


func _leave_rect() -> Rect2:
	return Rect2(_cx() - 110.0, 492.0, 220.0, 44.0)


func _room_leave_rect() -> Rect2:
	if _is_spectator():
		return Rect2(_cx() - 110.0, 420.0, 220.0, 44.0)
	return _leave_rect()


func _spectate_leave_rect() -> Rect2:
	return Rect2(GameConfig.VIEW_SIZE.x - 160.0, GameConfig.VIEW_SIZE.y - 60.0, 130.0, 40.0)


func _layout_edits() -> void:
	for edit in [_name_edit, _code_edit]:
		edit.visible = false
	if screen == Screen.LOBBY:
		_name_edit.visible = true
		_name_edit.position = Vector2(_cx() - 210.0, 176.0)
		_name_edit.size = Vector2(420.0, 44.0)
		_code_edit.visible = true
		_code_edit.position = Vector2(_cx() - 150.0, 350.0)
		_code_edit.size = Vector2(300.0, 52.0)


func _my_slot() -> int:
	var you = _room.get("you", {})
	if you is Dictionary:
		return int(you.get("slot", -1))
	return -1


func _my_ready() -> bool:
	var slot := _my_slot()
	var plist: Array = _room.get("players", [])
	for entry in plist:
		if entry is Dictionary and int(entry.get("slot", -1)) == slot:
			return bool(entry.get("ready", false))
	return false


func _is_spectator() -> bool:
	var you = _room.get("you", {})
	return you is Dictionary and str(you.get("role", "")) == "spectator"


func _player_entry(slot: int) -> Dictionary:
	var plist: Array = _room.get("players", [])
	for entry in plist:
		if entry is Dictionary and int(entry.get("slot", -1)) == slot:
			return entry
	return {"slot": slot, "name": "", "ready": false, "connected": false}


# -------------------------------------------------------------------- DRAW ----

func _draw() -> void:
	if screen == Screen.NONE:
		return
	match screen:
		Screen.CONNECT:
			_draw_connect()
		Screen.LOBBY:
			_draw_lobby()
		Screen.ROOM:
			_draw_room()
		Screen.SPECTATE:
			_draw_spectate()
	if _reconnecting:
		_draw_reconnect_banner()


func _draw_connect() -> void:
	UiKit.dim(self, 0.72)
	var cx := _cx()
	var mouse := get_local_mouse_position()
	var pulse := 0.5 + 0.5 * sin(_time * 2.4)
	UiKit.text(self, "MULTIPLAYER ONLINE", cx, 128.0, 54, GameConfig.COL_TEXT,
			Color(GameConfig.COL_PLAYER, 0.35 + pulse * 0.22), 12)
	UiKit.text(self, "Dedicated server  ·  WebRTC DataChannel (UDP)", cx, 164.0, 16,
			Color(GameConfig.COL_TEXT, 0.55))
	UiKit.text(self, "SERVER", cx, 238.0, 13, Color(GameConfig.COL_TEXT, 0.42))
	UiKit.text(self, _server_url, cx, 270.0, 22, Color(GameConfig.COL_TEXT, 0.9))
	UiKit.text(self, "Sebagai %s" % NetConfig.sanitize_name(_name_edit.text), cx, 312.0, 15,
			Color(GameConfig.COL_TEXT, 0.5))
	var connect_rect := _connect_rect()
	UiKit.button(self, connect_rect, "COBA LAGI" if _status_error else "MENGHUBUNGKAN...",
			GameConfig.COL_PLAYER, connect_rect.has_point(mouse) and _status_error, 22, _status_error)
	var back_rect := _back_connect_rect()
	UiKit.button(self, back_rect, "KEMBALI", GameConfig.COL_AI, back_rect.has_point(mouse), 20, false)
	if not _status_text.is_empty():
		var col: Color = Color(1.0, 0.45, 0.5) if _status_error else Color(GameConfig.COL_TEXT, 0.6)
		_draw_wrapped(_status_text, 550.0, 760.0, 16, col)
	UiKit.text(self, "Signaling HTTPS hanya sekali di awal  ·  gameplay penuh lewat UDP", cx, 618.0, 13,
			Color(GameConfig.COL_TEXT, 0.32))


func _draw_lobby() -> void:
	UiKit.dim(self, 0.72)
	var cx := _cx()
	var mouse := get_local_mouse_position()
	var pulse := 0.5 + 0.5 * sin(_time * 2.4)
	UiKit.text(self, "LOBI ONLINE", cx, 92.0, 44, GameConfig.COL_TEXT,
			Color(GameConfig.COL_AI, 0.3 + pulse * 0.2), 10)
	if not _identity_text.is_empty():
		UiKit.text(self, _identity_text, cx, 126.0, 14, Color(GameConfig.COL_TEXT, 0.48))
	UiKit.text(self, "NAMA PEMAIN", cx, 160.0, 12, Color(GameConfig.COL_TEXT, 0.42))
	var create_rect := _create_rect()
	UiKit.button(self, create_rect, "JADI HOST (BUAT ROOM)", GameConfig.COL_PLAYER,
			create_rect.has_point(mouse), 22, true)
	UiKit.text(self, "ATAU MASUK SEBAGAI GUEST / PENONTON DENGAN KODE ROOM", cx, 330.0, 12,
			Color(GameConfig.COL_TEXT, 0.42))
	var join_rect := _join_rect()
	UiKit.button(self, join_rect, "GABUNG", GameConfig.COL_PLAYER, join_rect.has_point(mouse), 20, false)
	var watch_rect := _watch_rect()
	UiKit.button(self, watch_rect, "TONTON", GameConfig.COL_AI, watch_rect.has_point(mouse), 20, false)
	var back_rect := _lobby_back_rect()
	UiKit.button(self, back_rect, "PUTUSKAN", GameConfig.COL_AI, back_rect.has_point(mouse), 17, false)
	if not _status_text.is_empty():
		var col: Color = Color(1.0, 0.45, 0.5) if _status_error else Color(GameConfig.COL_TEXT, 0.62)
		_draw_wrapped(_status_text, 566.0, 760.0, 15, col)
	UiKit.text(self, "Host mendapat kode room unik %d karakter untuk dibagikan ke guest." % NetConfig.ROOM_CODE_LENGTH,
			cx, 614.0, 13, Color(GameConfig.COL_TEXT, 0.32))


func _draw_room() -> void:
	UiKit.dim(self, 0.72)
	var cx := _cx()
	var mouse := get_local_mouse_position()
	var pulse := 0.5 + 0.5 * sin(_time * 2.4)
	var code := str(_room.get("code", "----"))
	UiKit.text(self, "KODE ROOM", cx, 84.0, 14, Color(GameConfig.COL_TEXT, 0.45))
	UiKit.text(self, code, cx, 162.0, 76, GameConfig.COL_TEXT,
			Color(GameConfig.COL_PLAYER, 0.32 + pulse * 0.22), 12)
	_draw_player_card(_player_entry(0), 0, Rect2(cx - 330.0, 196.0, 300.0, 150.0))
	_draw_player_card(_player_entry(1), 1, Rect2(cx + 30.0, 196.0, 300.0, 150.0))
	var spec_names: Array = _room.get("spectators", [])
	var max_spec := int(_room.get("max_spectators", NetConfig.MAX_SPECTATORS))
	var spec_text := "PENONTON (%d/%d)" % [spec_names.size(), max_spec]
	if not spec_names.is_empty():
		spec_text += "  ·  " + ", ".join(spec_names)
	UiKit.text(self, spec_text, cx, 384.0, 14, Color(GameConfig.COL_TEXT, 0.48))
	var is_spectator := _is_spectator()
	if not is_spectator:
		var ready_rect := _ready_rect()
		var is_ready := _my_ready()
		UiKit.button(self, ready_rect, "BATAL SIAP" if is_ready else "SIAP",
				GameConfig.COL_PLAYER, ready_rect.has_point(mouse), 23, not is_ready)
	var leave_rect := _room_leave_rect()
	UiKit.button(self, leave_rect, "KELUAR ROOM", GameConfig.COL_AI, leave_rect.has_point(mouse), 17, false)
	var status := _status_text
	if status.is_empty():
		var p0 := _player_entry(0)
		var p1 := _player_entry(1)
		if is_spectator:
			status = "Kamu menonton room ini. Pertandingan dimulai saat kedua pemain siap."
		elif str(p0.get("name", "")).is_empty() or str(p1.get("name", "")).is_empty():
			status = "Bagikan kode room ke temanmu, atau tunggu pemain bergabung."
		else:
			status = "Kedua pemain harus menekan SIAP untuk memulai."
	if not status.is_empty():
		var col: Color = Color(1.0, 0.45, 0.5) if _status_error else Color(GameConfig.COL_TEXT, 0.58)
		_draw_wrapped(status, 578.0, 760.0, 15, col)


func _draw_player_card(entry: Dictionary, slot: int, rect: Rect2) -> void:
	var accent: Color = GameConfig.COL_PLAYER if slot == 0 else GameConfig.COL_AI
	var name_text := str(entry.get("name", ""))
	var is_empty := name_text.is_empty()
	var connected := bool(entry.get("connected", false))
	var ready := bool(entry.get("ready", false))
	var is_me := not is_empty and slot == _my_slot()
	draw_style_box(UiKit.style_box(Color(accent, 0.06), Color(accent, 0.45 if not is_empty else 0.2), 2, 18), rect)
	UiKit.text(self, "PEMAIN %d" % (slot + 1), rect.position.x + rect.size.x * 0.5, rect.position.y + 32.0,
			13, Color(accent, 0.7))
	var shown_name := "Menunggu pemain..." if is_empty else name_text
	UiKit.text(self, shown_name, rect.position.x + rect.size.x * 0.5, rect.position.y + 82.0, 23,
			Color(GameConfig.COL_TEXT, 0.35 if is_empty else 0.95))
	var status := ""
	var status_color := Color(GameConfig.COL_TEXT, 0.4)
	if is_empty:
		status = "KOSONG"
	elif not connected:
		status = "TERPUTUS..."
		status_color = Color(1.0, 0.45, 0.5)
	elif ready:
		status = "SIAP"
		status_color = Color(0.3, 0.95, 0.65)
	else:
		status = "BELUM SIAP"
	var tag := "  (KAMU)" if is_me else ""
	UiKit.text(self, status + tag, rect.position.x + rect.size.x * 0.5, rect.position.y + 122.0,
			14, status_color)


func _draw_spectate() -> void:
	var cx := _cx()
	var mouse := get_local_mouse_position()
	var p0 := _player_entry(0)
	var p1 := _player_entry(1)
	var left := str(p0.get("name", ""))
	var right := str(p1.get("name", ""))
	if left.is_empty():
		left = "Pemain 1"
	if right.is_empty():
		right = "Pemain 2"
	var bar := Rect2(cx - 230.0, 8.0, 460.0, 34.0)
	draw_style_box(UiKit.style_box(Color(0.02, 0.04, 0.08, 0.78), Color(GameConfig.COL_AI, 0.55), 2, 16), bar)
	UiKit.text(self, "MENONTON  ·  %s vs %s" % [left, right], cx, 30.0, 14,
			Color(GameConfig.COL_TEXT, 0.82))
	var leave_rect := _spectate_leave_rect()
	UiKit.button(self, leave_rect, "KELUAR", GameConfig.COL_AI, leave_rect.has_point(mouse), 17, false)


func _draw_reconnect_banner() -> void:
	var cx := _cx()
	var text := _reconnect_text if not _reconnect_text.is_empty() else "Menyambung ulang..."
	var bar := Rect2(cx - 200.0, 54.0, 400.0, 34.0)
	draw_style_box(UiKit.style_box(Color(0.05, 0.03, 0.02, 0.85), Color(GameConfig.COL_AI, 0.7), 2, 16), bar)
	UiKit.text(self, text, cx, 76.0, 14, Color(1.0, 0.8, 0.55))


func _draw_wrapped(text: String, y: float, max_width: float, size: int, color: Color) -> void:
	var font := UiKit.font()
	var words := text.split(" ")
	var lines: Array[String] = []
	var current := ""
	for word in words:
		var candidate := word if current.is_empty() else current + " " + word
		if font.get_string_size(candidate, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width and not current.is_empty():
			lines.append(current)
			current = word
		else:
			current = candidate
	if not current.is_empty():
		lines.append(current)
	var cx := _cx()
	var line_y := y
	for line in lines:
		UiKit.text(self, line, cx, line_y, size, color)
		line_y += size + 6.0


func _make_edit(placeholder: String, max_len: int, centered: bool) -> LineEdit:
	var edit := LineEdit.new()
	edit.placeholder_text = placeholder
	edit.max_length = max_len
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER if centered else HORIZONTAL_ALIGNMENT_LEFT
	var normal := UiKit.style_box(Color(0.03, 0.05, 0.1, 0.88), Color(GameConfig.COL_PLAYER, 0.35), 2, 12)
	var focus := UiKit.style_box(Color(0.04, 0.07, 0.14, 0.94), Color(GameConfig.COL_PLAYER, 0.95), 2, 12)
	for sb in [normal, focus]:
		sb.content_margin_left = 16.0
		sb.content_margin_right = 16.0
		sb.content_margin_top = 10.0
		sb.content_margin_bottom = 10.0
	edit.add_theme_stylebox_override("normal", normal)
	edit.add_theme_stylebox_override("focus", focus)
	edit.add_theme_color_override("font_color", GameConfig.COL_TEXT)
	edit.add_theme_color_override("font_placeholder_color", Color(GameConfig.COL_TEXT, 0.3))
	edit.add_theme_color_override("caret_color", GameConfig.COL_PLAYER)
	edit.add_theme_color_override("selection_color", Color(GameConfig.COL_PLAYER, 0.35))
	edit.add_theme_font_size_override("font_size", 22)
	edit.add_theme_font_override("font", UiKit.font())
	edit.mouse_filter = Control.MOUSE_FILTER_STOP
	return edit
