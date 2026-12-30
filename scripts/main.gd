# SPDX-License-Identifier: MIT
extends Node2D
## Pengendali utama: state machine, alur permainan, skor, dan efek.
## Mode lokal memakai PongMatch (scripts/sim/pong_match.gd); mode online memakai
## snapshot + event dari dedicated server lewat NetClient. Node dunia & UI dihubungkan
## lewat signal.

enum State { MENU, PLAYING, PAUSED, GAME_OVER }
enum Mode { LOCAL, ONLINE }

const SIM_DT := 1.0 / 60.0
const MAX_STEPS_PER_FRAME := 5

@onready var field: GameField = %Field
@onready var player: PlayerPaddle = %PlayerPaddle
@onready var ai: AIPaddle = %AIPaddle
@onready var ball: Ball = %Ball
@onready var particles: Particles = %Particles
@onready var camera: Camera2D = %Camera2D
@onready var hud: Hud = %HUD
@onready var menu: MainMenu = %Menu
@onready var pause_menu: PauseMenu = %PauseMenu
@onready var game_over_menu: GameOverMenu = %GameOverMenu
@onready var net: NetClient = %Net
@onready var online_menu: OnlineMenu = %OnlineMenu
@onready var online_over: OnlineOverMenu = %OnlineOver

var state: int = State.MENU
var mode: int = Mode.LOCAL
var difficulty := 1
var scores: Array[int] = [0, 0]
var winner := 0
var last_scorer := 0
var rally := 0
var serve_timer := 0.0
var shake := 0.0

var sim := PongMatch.new()
var _accum := 0.0
var _my_slot := 0

# --- State online ---
var _room: Dictionary = {}
var _known_names: Array[String] = ["Pemain 1", "Pemain 2"]
var _spectating := false
var _local_side := 0
var _online_seq := 0
var _predicted_y := 0.0
var _predicted_vy := 0.0
var _snap_prev: Dictionary = {}
var _snap_prev_time := 0.0
var _snap_latest: Dictionary = {}
var _snap_latest_time := 0.0
var _snap_interval := 1.0 / 30.0


func _ready() -> void:
	menu.start_requested.connect(_on_start_requested)
	menu.online_requested.connect(_on_online_requested)
	pause_menu.resume_requested.connect(_on_resume_requested)
	pause_menu.menu_requested.connect(_on_menu_requested)
	game_over_menu.restart_requested.connect(_on_restart_requested)
	game_over_menu.menu_requested.connect(_on_menu_requested)
	online_menu.back_requested.connect(_on_online_back)
	online_menu.connect_requested.connect(_on_online_connect_requested)
	online_menu.create_requested.connect(_on_online_create)
	online_menu.join_requested.connect(_on_online_join)
	online_menu.watch_requested.connect(_on_online_watch)
	online_menu.leave_room_requested.connect(_on_online_leave_room)
	online_menu.ready_requested.connect(_on_online_ready)
	online_over.rematch_requested.connect(_on_online_rematch)
	online_over.leave_requested.connect(_on_online_leave_room)
	net.state_changed.connect(_on_net_state_changed)
	net.room_updated.connect(_on_net_room_updated)
	net.left_room.connect(_on_net_left_room)
	net.notice_received.connect(_on_net_notice)
	net.error_received.connect(_on_net_error)
	net.match_event.connect(_on_net_match_event)
	net.snapshot_received.connect(_on_net_snapshot)
	hud.set_muted(Sfx.muted)
	_enter_menu()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if get_viewport().gui_get_focus_owner() != null:
			return
		if event.keycode == KEY_M:
			var muted: bool = Sfx.toggle_mute()
			hud.set_muted(muted)
			if not muted:
				Sfx.play("click", 1.0, -4.0)
		elif state == State.PLAYING:
			if mode == Mode.LOCAL and (event.keycode == KEY_P or event.keycode == KEY_ESCAPE):
				_pause_game()
			elif mode == Mode.ONLINE and event.keycode == KEY_ESCAPE and not _spectating:
				_on_online_surrender()


func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	match state:
		State.PLAYING:
			if mode == Mode.LOCAL:
				_tick_local(delta)
			else:
				_tick_online(delta)
		State.GAME_OVER:
			particles.tick(delta)
			field.tick(delta)
			_update_shake(delta)


# ------------------------------------------------------------ STATE FLOW ----

func _hide_world() -> void:
	player.enabled = false
	player.visible = false
	ai.visible = false
	ball.visible = false
	camera.offset = Vector2.ZERO
	hud.visible = false
	hud.set_connection_status("")
	particles.clear()
	shake = 0.0


func _enter_menu() -> void:
	mode = Mode.LOCAL
	state = State.MENU
	_my_slot = 0
	_room = {}
	_spectating = false
	_hide_world()
	menu.visible = true
	pause_menu.visible = false
	game_over_menu.visible = false
	online_menu.hide_all()
	online_over.hide_over()


func _on_start_requested(selected_difficulty: int) -> void:
	_start_local(selected_difficulty)


func _start_local(selected_difficulty: int) -> void:
	mode = Mode.LOCAL
	_my_slot = 0
	_spectating = false
	_room = {}
	difficulty = clampi(selected_difficulty, 0, GameConfig.DIFFICULTIES.size() - 1)
	scores[0] = 0
	scores[1] = 0
	winner = 0
	rally = 0
	shake = 0.0
	_accum = 0.0
	sim.start_match(randi() % 2, true, difficulty, -1)
	serve_timer = sim.serve_timer
	last_scorer = sim.last_scorer
	player.place(0)
	player.reset()
	player.visible = true
	player.enabled = true
	ai.place(1)
	ai.reset()
	ai.visible = true
	ball.reset()
	ball.visible = true
	particles.clear()
	field.reset()
	hud.configure("KAMU", "AI", false, false)
	hud.set_connection_status("")
	hud.reset()
	hud.visible = true
	menu.visible = false
	pause_menu.visible = false
	game_over_menu.visible = false
	online_menu.hide_all()
	online_over.hide_over()
	particles.spawn(ball.position, GameConfig.COL_BALL, 18, 60.0, 260.0)
	Sfx.play("click", 1.2, -4.0)
	state = State.PLAYING
	camera.offset = Vector2.ZERO
	_sync_local_visuals(0.0)


func _on_restart_requested() -> void:
	if mode == Mode.LOCAL:
		_start_local(difficulty)


func _pause_game() -> void:
	if state != State.PLAYING or mode != Mode.LOCAL:
		return
	state = State.PAUSED
	player.enabled = false
	camera.offset = Vector2.ZERO
	pause_menu.visible = true
	Sfx.play("click", 0.9, -4.0)


func _on_resume_requested() -> void:
	if state != State.PAUSED:
		return
	state = State.PLAYING
	player.enabled = true
	pause_menu.visible = false


func _on_menu_requested() -> void:
	_enter_menu()


# --------------------------------------------------------------- LOKAL ----

func _tick_local(delta: float) -> void:
	player.tick_input(delta)
	sim.set_target_y(0, player.target_y)
	_accum += delta
	var steps := 0
	while _accum >= SIM_DT and steps < MAX_STEPS_PER_FRAME:
		_accum -= SIM_DT
		var events: Array = []
		sim.step(SIM_DT, events)
		steps += 1
		_process_events(events)
		if state != State.PLAYING:
			break
	if state != State.PLAYING:
		return
	_sync_local_visuals(delta)
	particles.tick(delta)
	field.tick(delta)
	_update_shake(delta)


func _sync_local_visuals(delta: float) -> void:
	scores[0] = sim.scores[0]
	scores[1] = sim.scores[1]
	rally = sim.rally
	serve_timer = sim.serve_timer
	player.apply_y(sim.paddle_y[0], sim.paddle_vy[0], delta)
	ai.apply_y(sim.paddle_y[1], sim.paddle_vy[1], delta)
	ball.sync(sim.ball_pos, sim.ball_vel, sim.ball_active, delta)


# -------------------------------------------------------------- EFEK UMUM ----

func _process_events(events: Array) -> void:
	for ev in events:
		var kind: String = ev["type"]
		match kind:
			"serve":
				Sfx.play("serve", 1.0, -4.0)
				particles.spawn(ev["pos"], GameConfig.COL_BALL, 10, 60.0, 200.0)
			"wall_hit":
				_on_ball_wall_hit(ev["pos"])
			"paddle_hit":
				_on_ball_paddle_hit(int(ev["who"]), ev["pos"], ev["dir"], ev["vel"])
			"goal":
				_on_ball_goal(int(ev["scorer"]), ev["pos"])
			"game_over":
				if mode == Mode.LOCAL:
					_finish_game(int(ev["winner"]))
				else:
					_finish_online_game(int(ev["winner"]))


func _on_ball_wall_hit(hit_position: Vector2) -> void:
	shake = minf(shake + 2.5, 16.0)
	particles.spawn(hit_position, GameConfig.COL_BALL, 7, 60.0, 260.0,
			Vector2(0.0, signf(ball.velocity.y)), 140.0)
	Sfx.play("wall", 1.0 + minf(float(rally), 12.0) * 0.02, -2.0)


func _on_ball_paddle_hit(who: int, hit_position: Vector2, out_direction: Vector2,
		velocity_after: Vector2) -> void:
	if mode == Mode.LOCAL:
		rally = sim.rally
	else:
		var snap_rally := int(_snap_latest.get("rally", rally)) if not _snap_latest.is_empty() else 0
		rally = maxi(rally + 1, snap_rally)
	hud.set_rally(rally)
	shake = minf(shake + 4.0, 16.0)
	var color: Color = GameConfig.COL_PLAYER if who == 0 else GameConfig.COL_AI
	var paddle: Paddle = player if who == player.side else ai
	paddle.bump()
	particles.spawn(hit_position, color, 16, 100.0, 440.0, out_direction, 220.0, velocity_after * 0.18)
	Sfx.play("hit", 1.0 + minf(float(rally) / 34.0, 0.48))


func _on_ball_goal(scorer: int, goal_position: Vector2) -> void:
	if mode == Mode.LOCAL:
		scores[0] = sim.scores[0]
		scores[1] = sim.scores[1]
		hud.add_score(scorer, scores[scorer])
	else:
		var sc = _snap_latest.get("scores", []) if not _snap_latest.is_empty() else []
		if sc is Array and sc.size() == 2:
			scores[0] = int(sc[0])
			scores[1] = int(sc[1])
	last_scorer = scorer
	rally = 0
	hud.set_rally(0)
	shake = 18.0
	var color: Color = GameConfig.COL_PLAYER if scorer == 0 else GameConfig.COL_AI
	field.flash_goal(color)
	particles.spawn(goal_position, color, 52, 120.0, 640.0)
	var good := scorer == _my_slot if _my_slot >= 0 else scorer == 0
	Sfx.play("score_good" if good else "score_bad")


func _finish_game(scorer: int) -> void:
	winner = scorer
	state = State.GAME_OVER
	player.enabled = false
	player.visible = false
	ai.visible = false
	ball.visible = false
	hud.visible = false
	var good := winner == _my_slot if _my_slot >= 0 else true
	Sfx.play("win" if good else "lose", 1.0, -3.0)
	game_over_menu.show_result(winner == _my_slot, scores[0], scores[1])


func _update_shake(delta: float) -> void:
	shake = maxf(0.0, shake - delta * 42.0)
	if shake > 0.0:
		camera.offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake
	else:
		camera.offset = Vector2.ZERO


# -------------------------------------------------------------- ONLINE UI ----

func _on_online_requested() -> void:
	mode = Mode.ONLINE
	state = State.MENU
	_room = {}
	_known_names = ["Pemain 1", "Pemain 2"]
	_spectating = false
	menu.visible = false
	pause_menu.visible = false
	game_over_menu.visible = false
	_hide_world()
	online_over.hide_over()
	_start_online_connection()


func _start_online_connection() -> void:
	var url := NetConfig.default_server_url()
	var pname := online_menu.current_name()
	online_menu.open_connecting(url, pname, "Menghubungkan ke %s..." % url, false)
	net.connect_to(url, pname)


func _on_online_back() -> void:
	net.close_connection()
	online_menu.hide_all()
	online_over.hide_over()
	_enter_menu()


func _on_online_connect_requested(url: String, name: String) -> void:
	mode = Mode.ONLINE
	net.connect_to(url, name)


func _on_online_create() -> void:
	net.create_room(online_menu.current_name())


func _on_online_join(code: String) -> void:
	net.join_room(code, online_menu.current_name())


func _on_online_watch(code: String) -> void:
	net.watch_room(code, online_menu.current_name())


func _on_online_ready(value: bool) -> void:
	net.set_ready(value)


func _on_online_rematch() -> void:
	net.request_rematch()


func _on_online_leave_room() -> void:
	if net.in_room:
		net.leave_room()
	else:
		net.close_connection()
		_enter_menu()


# -------------------------------------------------------------- ONLINE NET ----

func _on_net_state_changed(new_state: String) -> void:
	match new_state:
		"connecting":
			online_menu.set_reconnecting(false)
			if online_menu.screen == OnlineMenu.Screen.CONNECT:
				online_menu.set_status("Menghubungkan ke server...", false)
		"connected":
			online_menu.set_reconnecting(false)
			hud.set_connection_status("")
			if not net.in_room and mode == Mode.ONLINE and state == State.MENU:
				online_menu.open_lobby()
				online_menu.set_identity(net.player_name, net.server_url)
				Sfx.play("click", 1.1, -4.0)
		"reconnecting":
			online_menu.set_reconnecting(true, "Koneksi terputus. Menyambung ulang...")
			if state == State.PLAYING or state == State.GAME_OVER:
				hud.set_connection_status("Menyambung ulang...")
			else:
				online_menu.set_status("Koneksi terputus. Menyambung ulang...", true)
		"disconnected":
			online_menu.set_reconnecting(false)
			hud.set_connection_status("")
			_on_net_final_disconnect()


func _on_net_final_disconnect() -> void:
	online_over.hide_over()
	_room = {}
	_spectating = false
	_hide_world()
	_clear_online_view()
	mode = Mode.ONLINE
	state = State.MENU
	menu.visible = false
	pause_menu.visible = false
	game_over_menu.visible = false
	var url := net.server_url if not net.server_url.is_empty() else NetConfig.default_server_url()
	online_menu.open_connecting(url, online_menu.current_name(),
			"Tidak dapat terhubung ke server, atau koneksi terputus.", true)


func _on_net_error(message: String) -> void:
	online_menu.set_status(message, true)


func _on_net_notice(message: String) -> void:
	if online_menu.screen == OnlineMenu.Screen.ROOM or online_menu.screen == OnlineMenu.Screen.LOBBY:
		online_menu.set_status(message, false)


func _on_net_left_room(reason: String) -> void:
	online_over.hide_over()
	_hide_world()
	_clear_online_view()
	_room = {}
	_known_names = ["Pemain 1", "Pemain 2"]
	_spectating = false
	mode = Mode.ONLINE
	state = State.MENU
	game_over_menu.visible = false
	if net.state == "connected":
		online_menu.open_lobby()
		online_menu.set_identity(net.player_name, net.server_url)
		var message := "Kamu keluar dari room."
		if reason == "room_closed":
			message = "Room ditutup."
		online_menu.set_status(message, false)
	else:
		var url := net.server_url if not net.server_url.is_empty() else NetConfig.default_server_url()
		online_menu.open_connecting(url, online_menu.current_name(),
				"Tidak dapat terhubung ke server, atau koneksi terputus.", true)


func _clear_online_view() -> void:
	_snap_prev = {}
	_snap_latest = {}
	_snap_prev_time = 0.0
	_snap_latest_time = 0.0
	_snap_interval = 1.0 / 30.0
	_predicted_y = GameConfig.field_center().y
	_predicted_vy = 0.0


func _player_names() -> Array:
	var names := [_known_names[0], _known_names[1]]
	if not _room.is_empty():
		var plist: Array = _room.get("players", [])
		for entry in plist:
			if entry is Dictionary:
				var idx := int(entry.get("slot", 0))
				var entry_name := str(entry.get("name", ""))
				if idx >= 0 and idx < 2 and entry_name != "":
					names[idx] = entry_name
					_known_names[idx] = entry_name
	return names


func _update_hud_names() -> void:
	var names := _player_names()
	hud.configure(str(names[0]), str(names[1]), true, _spectating)


func _on_net_room_updated(room: Dictionary) -> void:
	if mode != Mode.ONLINE:
		return
	_room = room
	var you = room.get("you", {})
	var role := "player"
	if you is Dictionary:
		role = str(you.get("role", "player"))
	_spectating = role == "spectator"
	_local_side = 0
	if not _spectating and you is Dictionary:
		_local_side = int(you.get("slot", 0))
	_my_slot = -1 if _spectating else _local_side
	var status := str(room.get("status", "waiting"))
	match status:
		"waiting":
			if state == State.PLAYING or state == State.GAME_OVER or online_over.visible:
				_reset_online_world()
			state = State.MENU
			online_over.hide_over()
			online_menu.open_room(room)
		"playing":
			if state != State.PLAYING or online_over.visible:
				_start_online_match()
			else:
				_update_hud_names()
				if _spectating:
					if online_menu.screen != OnlineMenu.Screen.SPECTATE:
						online_menu.open_spectate(room)
					else:
						online_menu.set_room(room)
			online_over.hide_over()
		"game_over":
			_update_hud_names()
			if state != State.GAME_OVER:
				_finish_online_game(int(room.get("winner", winner)))
			online_over.refresh(_over_data())


func _reset_online_world() -> void:
	_hide_world()
	_clear_online_view()


func _start_online_match() -> void:
	state = State.PLAYING
	mode = Mode.ONLINE
	online_over.hide_over()
	if _spectating:
		online_menu.open_spectate(_room)
	else:
		online_menu.hide_all()
	_clear_online_view()
	if _spectating:
		player.place(0)
		ai.place(1)
		player.enabled = false
	else:
		player.place(_local_side)
		player.enabled = true
		ai.place(1 - _local_side)
	player.reset()
	ai.reset()
	player.visible = true
	ai.visible = true
	ball.reset()
	ball.visible = true
	particles.clear()
	field.reset()
	scores[0] = 0
	scores[1] = 0
	winner = 0
	rally = 0
	shake = 0.0
	serve_timer = 1.1
	_online_seq = 0
	hud.set_connection_status("")
	hud.reset()
	_update_hud_names()
	hud.visible = true
	camera.offset = Vector2.ZERO
	menu.visible = false
	pause_menu.visible = false
	game_over_menu.visible = false
	Sfx.play("click", 1.2, -4.0)


func _on_net_snapshot(snap: Dictionary) -> void:
	if mode != Mode.ONLINE or state != State.PLAYING:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if _snap_latest.is_empty():
		_snap_prev = snap
		_snap_prev_time = now - 1.0 / 30.0
		_snap_latest = snap
		_snap_latest_time = now
	else:
		var gap := now - _snap_latest_time
		if gap > 0.0:
			_snap_interval = lerpf(_snap_interval, clampf(gap, 0.01, 0.2), 0.2)
		_snap_prev = _snap_latest
		_snap_prev_time = _snap_latest_time
		_snap_latest = snap
		_snap_latest_time = now
	if not _spectating:
		var server_y := float(snap["paddle_y"][_local_side])
		var err := server_y - _predicted_y
		if absf(err) > 40.0:
			_predicted_y = server_y
		elif absf(err) > 3.0:
			_predicted_y += err * 0.12
	var sc: Array = snap["scores"]
	for i in 2:
		if int(sc[i]) != scores[i]:
			scores[i] = int(sc[i])
			hud.add_score(i, scores[i])
	rally = int(snap["rally"])
	hud.set_rally(rally)
	if bool(snap["game_over"]):
		_finish_online_game(int(snap["winner"]))


func _on_net_match_event(event: Dictionary) -> void:
	if mode != Mode.ONLINE:
		return
	if state != State.PLAYING and str(event.get("type", "")) != "game_over":
		return
	_process_events([event])


func _tick_online(delta: float) -> void:
	if not _spectating:
		player.tick_input(delta)
		var target := player.clamp_y(player.target_y)
		var prev := _predicted_y
		var weight := 1.0 - exp(-26.0 * delta)
		_predicted_y = player.clamp_y(lerpf(_predicted_y, target, weight))
		_predicted_vy = (_predicted_y - prev) / maxf(delta, 0.0001)
		if net.is_connected_to_server():
			_online_seq += 1
			net.send_input(_online_seq, target)
	_update_online_view(delta)
	particles.tick(delta)
	field.tick(delta)
	_update_shake(delta)


func _update_online_view(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var center := GameConfig.field_center()
	var pos := center
	var vel := Vector2.ZERO
	var active := false
	var p0 := center.y
	var p1 := center.y
	if not _snap_latest.is_empty():
		var delay := clampf(_snap_interval * 2.2, 0.06, 0.25)
		var render_t := now - delay
		var latest: Dictionary = _snap_latest
		if render_t <= _snap_latest_time:
			var prev: Dictionary = _snap_prev if not _snap_prev.is_empty() else latest
			var span := _snap_latest_time - _snap_prev_time
			var alpha := 1.0 if span <= 0.0 else clampf((render_t - _snap_prev_time) / span, 0.0, 1.0)
			var prev_active := bool(prev["ball_active"])
			if prev_active and bool(latest["ball_active"]):
				pos = (prev["ball_pos"] as Vector2).lerp(latest["ball_pos"], alpha)
				vel = (prev["ball_vel"] as Vector2).lerp(latest["ball_vel"], alpha)
				active = true
			else:
				pos = latest["ball_pos"]
				vel = latest["ball_vel"]
				active = bool(latest["ball_active"])
			p0 = lerpf(float(prev["paddle_y"][0]), float(latest["paddle_y"][0]), alpha)
			p1 = lerpf(float(prev["paddle_y"][1]), float(latest["paddle_y"][1]), alpha)
		else:
			var ahead := clampf(render_t - _snap_latest_time, 0.0, 0.1)
			active = bool(latest["ball_active"])
			vel = latest["ball_vel"]
			pos = latest["ball_pos"]
			if active:
				pos = _advance_ball_visual(pos, vel, ahead)
			p0 = float(latest["paddle_y"][0])
			p1 = float(latest["paddle_y"][1])
	var vy0 := 0.0
	var vy1 := 0.0
	if not _spectating:
		if _local_side == 0:
			p0 = _predicted_y
			vy0 = _predicted_vy
		else:
			p1 = _predicted_y
			vy1 = _predicted_vy
	var node0: Paddle = player if player.side == 0 else ai
	var node1: Paddle = player if player.side == 1 else ai
	node0.apply_y(p0, vy0, delta)
	node1.apply_y(p1, vy1, delta)
	ball.sync(pos, vel, active, delta)


## Ekstrapolasi bola untuk jeda antar-snapshot, memantul di dinding atas/bawah.
func _advance_ball_visual(pos: Vector2, vel: Vector2, dt: float) -> Vector2:
	if dt <= 0.0:
		return pos
	var top := GameConfig.FIELD_RECT.position.y + GameConfig.BALL_RADIUS
	var bottom := GameConfig.FIELD_RECT.end.y - GameConfig.BALL_RADIUS
	var span := bottom - top
	var y := pos.y + vel.y * dt
	if span > 0.0:
		var rel := fposmod(y - top, span * 2.0)
		if rel > span:
			rel = span * 2.0 - rel
		y = top + rel
	var x := clampf(pos.x + vel.x * dt,
			GameConfig.FIELD_RECT.position.x - 14.0, GameConfig.FIELD_RECT.end.x + 14.0)
	return Vector2(x, y)


func _over_data() -> Dictionary:
	var names := _player_names()
	var connected := [true, true]
	var rematch := [false, false]
	if not _room.is_empty():
		var plist: Array = _room.get("players", [])
		for entry in plist:
			if entry is Dictionary:
				var idx := int(entry.get("slot", 0))
				if idx >= 0 and idx < 2:
					connected[idx] = bool(entry.get("connected", true))
		var rm = _room.get("rematch", [false, false])
		if rm is Array and rm.size() == 2:
			rematch = [bool(rm[0]), bool(rm[1])]
	var sc_out: Array = [scores[0], scores[1]]
	if not _snap_latest.is_empty():
		var sc = _snap_latest.get("scores", [])
		if sc is Array and sc.size() == 2:
			sc_out = [int(sc[0]), int(sc[1])]
	elif not _room.is_empty():
		var sc2 = _room.get("scores", [])
		if sc2 is Array and sc2.size() == 2:
			sc_out = [int(sc2[0]), int(sc2[1])]
	return {
		"spectating": _spectating,
		"local_slot": -1 if _spectating else _local_side,
		"scores": sc_out,
		"winner": winner,
		"names": names,
		"rematch": rematch,
		"connected": connected,
		"can_rematch": bool(_room.get("can_rematch", true)) if not _room.is_empty() else false,
	}


func _finish_online_game(winner_slot: int) -> void:
	if state == State.GAME_OVER and mode == Mode.ONLINE:
		winner = winner_slot
		online_over.refresh(_over_data())
		return
	winner = winner_slot
	state = State.GAME_OVER
	player.enabled = false
	player.visible = false
	ai.visible = false
	ball.visible = false
	hud.visible = false
	hud.set_connection_status("")
	if _spectating:
		Sfx.play("win", 1.0, -3.0)
	elif winner == _local_side:
		Sfx.play("win", 1.0, -3.0)
	else:
		Sfx.play("lose", 1.0, -3.0)
	online_menu.hide_all()
	online_over.show_result(_over_data())


func _on_online_surrender() -> void:
	if mode == Mode.ONLINE and state == State.PLAYING:
		net.leave_room()
