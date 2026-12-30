# SPDX-License-Identifier: MIT
extends Node
## Dedicated server Neon Pong (headless).
## Menjalankan signaling HTTP + WebRTC DataChannel, room manager, dan PongMatch otoritatif.
## Jalankan: godot --headless --path . -- --server [--port=8080] [--bind=0.0.0.0]

var http := NetHttpServer.new()
var sessions: Dictionary = {}  # id -> {id, link, created, seen, opened, token, name, greeted, room, role, slot}
var rooms: Dictionary = {}  # code -> NetRoom
var tokens: Dictionary = {}  # token -> {code, role, slot}
var rng := RandomNumberGenerator.new()

var _accum := 0.0
var _port := NetConfig.DEFAULT_SIGNAL_PORT
var _bind := "*"
var _ice_servers: Array = NetConfig.ICE_SERVERS.duplicate()
var _running := false
var _version := "dev"


func _ready() -> void:
	Engine.max_fps = int(NetConfig.TICK_RATE)
	rng.randomize()
	_version = str(ProjectSettings.get_setting("application/config/version", "dev"))
	_parse_args()
	if not NetConfig.webrtc_available():
		push_error("WebRTC tidak tersedia. Pasang GDExtension webrtc-native di addons/webrtc_native.")
		get_tree().quit(1)
		return
	var err := http.listen(_port, _bind, _handle_http)
	if err != OK:
		push_error("Gagal membuka port signaling %d (error %d)" % [_port, err])
		get_tree().quit(1)
		return
	_running = true
	print("[server] Neon Pong %s siap. Signaling HTTP di %s:%d, WebRTC DataChannel lewat UDP." % [_version, _bind, _port])
	print("[server] Tekan Ctrl+C untuk berhenti.")


func _parse_args() -> void:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var arg: String = args[i]
		if arg.begins_with("--port="):
			_port = int(arg.substr(7))
		elif arg == "--port" and i + 1 < args.size():
			i += 1
			_port = int(args[i])
		elif arg.begins_with("--bind="):
			_bind = arg.substr(7)
		elif arg == "--bind" and i + 1 < args.size():
			i += 1
			_bind = args[i]
		elif arg.begins_with("--stun="):
			_ice_servers = [arg.substr(7)]
		elif arg == "--no-stun":
			_ice_servers = []
		i += 1


func _process(delta: float) -> void:
	if not _running:
		return
	http.poll()
	_poll_sessions()
	_tick_rooms(delta)


# ---------------------------------------------------------------- SIGNALING ----

func _handle_http(method: String, raw_path: String, body: PackedByteArray) -> Dictionary:
	var path := raw_path
	var qi := raw_path.find("?")
	if qi >= 0:
		path = raw_path.substr(0, qi)
	if method == "GET" and path == "/health":
		return {"status": 200, "body": {
			"ok": true,
			"version": _version,
			"protocol": NetConfig.PROTOCOL_VERSION,
			"rooms": rooms.size(),
			"players": _count_players(),
			"spectators": _count_spectators(),
		}}
	if method == "POST" and path == "/api/connect":
		return _api_connect(body)
	if method == "POST" and path.begins_with("/api/session/") and path.ends_with("/poll"):
		var session_id := path.substr(13, path.length() - 13 - 5)
		return _api_poll(session_id, body)
	return {"status": 404, "body": {"error": "not_found"}}


func _api_connect(body: PackedByteArray) -> Dictionary:
	if not NetConfig.webrtc_available():
		return {"status": 503, "body": {"error": "webrtc_unavailable"}}
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		return {"status": 400, "body": {"error": "bad_json"}}
	var offer = parsed.get("offer")
	if not (offer is Dictionary) or not offer.has("sdp"):
		return {"status": 400, "body": {"error": "missing_offer"}}
	var session_id := _new_session_id()
	var link := NetPeerLink.new()
	if not link.init_server(_ice_servers):
		return {"status": 500, "body": {"error": "webrtc_init_failed"}}
	if not link.set_remote_offer(str(offer.get("type", "offer")), str(offer["sdp"])):
		link.close()
		return {"status": 400, "body": {"error": "bad_offer"}}
	var now := Time.get_ticks_msec() / 1000.0
	sessions[session_id] = {
		"id": session_id,
		"link": link,
		"created": now,
		"seen": now,
		"opened": false,
		"token": "",
		"name": "",
		"greeted": false,
		"room": "",
		"role": "",
		"slot": -1,
	}
	return {"status": 200, "body": {"session": session_id, "version": NetConfig.PROTOCOL_VERSION}}


func _api_poll(session_id: String, body: PackedByteArray) -> Dictionary:
	var session = sessions.get(session_id)
	if session == null:
		return {"status": 404, "body": {"error": "session_not_found"}}
	var now := Time.get_ticks_msec() / 1000.0
	session["seen"] = now
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		parsed = {}
	var link: NetPeerLink = session["link"]
	var candidates = parsed.get("candidates", [])
	if candidates is Array:
		for cand in candidates:
			if cand is Array and cand.size() >= 3:
				link.add_remote_candidate(str(cand[0]), int(cand[1]), str(cand[2]))
	var after := clampi(int(parsed.get("after", 0)), 0, link.out_candidates.size())
	var answer = null
	if link.answer_ready:
		answer = {"type": link.answer_type, "sdp": link.answer_sdp}
	var state := "connecting"
	if link.is_open:
		state = "open"
	elif link.closed:
		state = "failed"
	return {"status": 200, "body": {
		"version": NetConfig.PROTOCOL_VERSION,
		"answer": answer,
		"candidates": link.out_candidates.slice(after),
		"next": link.out_candidates.size(),
		"state": state,
	}}


# ---------------------------------------------------------------- SESSIONS ----

func _poll_sessions() -> void:
	for id in sessions.keys():
		var session = sessions.get(id)
		if session == null:
			continue
		var link: NetPeerLink = session["link"]
		link.poll()
		if not bool(session["opened"]) and link.is_open:
			session["opened"] = true
		while not link.inbox_control.is_empty():
			var msg: Dictionary = link.inbox_control.pop_front()
			_handle_control(session, msg)
			if not sessions.has(id):
				break
		if not sessions.has(id):
			continue
		while not link.inbox_state.is_empty():
			var bytes: PackedByteArray = link.inbox_state.pop_front()
			_handle_state(session, bytes)
		if link.closed:
			_drop_session(id)
		elif not bool(session["opened"]):
			var now := Time.get_ticks_msec() / 1000.0
			if now - float(session["created"]) > NetConfig.SESSION_TIMEOUT:
				_drop_session(id)


func _drop_session(session_id: String) -> void:
	var session = sessions.get(session_id)
	if session == null:
		return
	sessions.erase(session_id)
	var link: NetPeerLink = session["link"]
	link.close()
	_handle_session_gone(session)


func _close_session(session_id: String) -> void:
	if sessions.has(session_id):
		_drop_session(session_id)


func _handle_session_gone(session) -> void:
	if str(session["room"]) == "":
		return
	var room: NetRoom = rooms.get(str(session["room"]))
	if room == null:
		return
	var token := str(session["token"])
	if str(session["role"]) == "player":
		var slot := room.find_player(token)
		if slot >= 0 and str(room.players[slot]["peer"]) == str(session["id"]):
			room.player_disconnected(slot)
	elif str(session["role"]) == "spectator":
		var idx := room.find_spectator(token)
		if idx >= 0 and str(room.spectators[idx]["peer"]) == str(session["id"]):
			room.spectator_disconnected(token)


# ---------------------------------------------------------------- MESSAGES ----

func _handle_control(session, msg: Dictionary) -> void:
	var type := int(msg.get("type", 0))
	var data: Dictionary = msg.get("data", {})
	if type == NetProtocol.C_HELLO:
		_handle_hello(session, data)
		return
	if not bool(session["greeted"]):
		return
	match type:
		NetProtocol.C_CREATE_ROOM:
			_handle_create_room(session, data)
		NetProtocol.C_JOIN_ROOM:
			_handle_join_room(session, data)
		NetProtocol.C_WATCH_ROOM:
			_handle_watch_room(session, data)
		NetProtocol.C_LEAVE_ROOM:
			_handle_leave_room(session)
		NetProtocol.C_READY:
			_handle_ready(session, data)
		NetProtocol.C_REMATCH:
			_handle_rematch(session)
		NetProtocol.C_PING:
			_send(session, NetProtocol.S_PONG, {"t": float(data.get("t", 0.0)), "server_ms": Time.get_ticks_msec()})


func _handle_state(session, bytes: PackedByteArray) -> void:
	if not bool(session["greeted"]) or str(session["role"]) != "player":
		return
	var room: NetRoom = rooms.get(str(session["room"]))
	if room == null:
		return
	var input := NetProtocol.decode_input(bytes)
	if input.is_empty():
		return
	room.handle_input(str(session["id"]), int(input["seq"]), float(input["target_y"]))
	room.last_activity = Time.get_ticks_msec() / 1000.0


func _handle_hello(session, data: Dictionary) -> void:
	if int(data.get("version", 0)) != NetConfig.PROTOCOL_VERSION:
		_send_error(session, "Versi game tidak cocok dengan server. Perbarui game kamu.", "version")
		return
	var player_name := NetConfig.sanitize_name(str(data.get("name", "")))
	var token := str(data.get("token", "")).strip_edges().substr(0, 64)
	if token.is_empty():
		token = _new_session_id()
	# Client lama yang menyambung ulang dengan token sama dilanjutkan ke slot lamanya.
	var reservation = tokens.get(token)
	if reservation is Dictionary:
		var room: NetRoom = rooms.get(str(reservation["code"]))
		if room != null:
			if str(reservation["role"]) == "player":
				var slot := room.find_player(token)
				if slot >= 0:
					_attach_player(session, room, slot, true)
					return
			elif str(reservation["role"]) == "spectator":
				if room.find_spectator(token) >= 0:
					_attach_spectator(session, room, true)
					return
		tokens.erase(token)
	session["token"] = token
	session["name"] = player_name
	session["greeted"] = true
	_send(session, NetProtocol.S_WELCOME, {
		"peer": session["id"],
		"version": NetConfig.PROTOCOL_VERSION,
		"name": player_name,
	})


func _handle_create_room(session, data: Dictionary = {}) -> void:
	if str(session["room"]) != "":
		_send_error(session, "Kamu sudah berada di sebuah room.")
		return
	if data.has("name"):
		session["name"] = NetConfig.sanitize_name(str(data["name"]))
	var code := _new_room_code()
	var room := NetRoom.new(self, code)
	room.last_activity = Time.get_ticks_msec() / 1000.0
	rooms[code] = room
	var slot := room.add_player(str(session["token"]), str(session["name"]), str(session["id"]))
	_bind_session(session, room, "player", slot)
	print("[server] Room %s dibuat oleh %s" % [code, session["name"]])
	room.broadcast_room()


func _handle_join_room(session, data: Dictionary) -> void:
	if str(session["room"]) != "":
		_send_error(session, "Keluar dari room saat ini dulu.")
		return
	var code := NetConfig.sanitize_code(str(data.get("code", "")))
	var room: NetRoom = rooms.get(code)
	if room == null:
		_send_error(session, "Room tidak ditemukan. Periksa kembali kodenya.")
		return
	if room.status != NetRoom.STATUS_WAITING:
		_send_error(session, "Pertandingan sedang berjalan. Pilih Tonton untuk menonton.")
		return
	if data.has("name"):
		session["name"] = NetConfig.sanitize_name(str(data["name"]))
	var slot := room.add_player(str(session["token"]), str(session["name"]), str(session["id"]))
	if slot < 0:
		_send_error(session, "Room sudah penuh.")
		return
	room.last_activity = Time.get_ticks_msec() / 1000.0
	_bind_session(session, room, "player", slot)
	room.broadcast_room()


func _handle_watch_room(session, data: Dictionary) -> void:
	if str(session["room"]) != "":
		_send_error(session, "Keluar dari room saat ini dulu.")
		return
	var code := NetConfig.sanitize_code(str(data.get("code", "")))
	var room: NetRoom = rooms.get(code)
	if room == null:
		_send_error(session, "Room tidak ditemukan. Periksa kembali kodenya.")
		return
	if data.has("name"):
		session["name"] = NetConfig.sanitize_name(str(data["name"]))
	if not room.add_spectator(str(session["token"]), str(session["name"]), str(session["id"])):
		_send_error(session, "Slot penonton sudah penuh.")
		return
	room.last_activity = Time.get_ticks_msec() / 1000.0
	_bind_session(session, room, "spectator", -1)
	room.send_room_to(str(session["id"]), "spectator", -1)
	room.broadcast_room()


func _handle_leave_room(session) -> void:
	var room_code := str(session["room"])
	_detach_session(session)
	_send(session, NetProtocol.S_LEFT, {"reason": "left"})
	if rooms.has(room_code):
		var room: NetRoom = rooms[room_code]
		if room != null:
			room.last_activity = Time.get_ticks_msec() / 1000.0


func _handle_ready(session, data: Dictionary) -> void:
	if str(session["role"]) != "player":
		return
	var room: NetRoom = rooms.get(str(session["room"]))
	if room == null:
		return
	room.last_activity = Time.get_ticks_msec() / 1000.0
	room.set_ready(int(session["slot"]), bool(data.get("ready", false)))


func _handle_rematch(session) -> void:
	if str(session["role"]) != "player":
		return
	var room: NetRoom = rooms.get(str(session["room"]))
	if room == null:
		return
	room.last_activity = Time.get_ticks_msec() / 1000.0
	room.set_rematch(int(session["slot"]))


# -------------------------------------------------------------- ATTACH/DETACH ----

func _bind_session(session, room: NetRoom, role: String, slot: int) -> void:
	session["room"] = room.code
	session["role"] = role
	session["slot"] = slot
	tokens[str(session["token"])] = {"code": room.code, "role": role, "slot": slot}
	_send(session, NetProtocol.S_WELCOME, {
		"peer": session["id"],
		"version": NetConfig.PROTOCOL_VERSION,
		"name": session["name"],
	})


func _attach_player(session, room: NetRoom, slot: int, resumed: bool) -> void:
	var p: Dictionary = room.players[slot]
	var old_peer := str(p["peer"])
	p["peer"] = str(session["id"])
	p["connected"] = true
	p["grace"] = 0.0
	if str(p["name"]) == "":
		p["name"] = str(session["name"])
	session["token"] = p["token"]
	session["name"] = p["name"]
	session["greeted"] = true
	_bind_session(session, room, "player", slot)
	room.last_activity = Time.get_ticks_msec() / 1000.0
	# Tutup sesi lama setelah slot diarahkan ke sesi baru.
	if old_peer != "" and old_peer != str(session["id"]):
		_close_session(old_peer)
	room.broadcast_room()
	if resumed:
		room.broadcast_notice("%s tersambung kembali." % str(p["name"]))


func _attach_spectator(session, room: NetRoom, resumed: bool) -> void:
	var idx := room.find_spectator(str(session["token"]))
	if idx < 0:
		return
	var old_peer := str(room.spectators[idx]["peer"])
	room.spectators[idx]["peer"] = str(session["id"])
	session["greeted"] = true
	_bind_session(session, room, "spectator", -1)
	room.last_activity = Time.get_ticks_msec() / 1000.0
	if old_peer != "" and old_peer != str(session["id"]):
		_close_session(old_peer)
	room.broadcast_room()
	if resumed:
		room.broadcast_notice("%s (penonton) tersambung kembali." % str(session["name"]))


func _detach_session(session) -> void:
	var room_code := str(session["room"])
	if room_code == "":
		return
	var room: NetRoom = rooms.get(room_code)
	var token := str(session["token"])
	if room != null:
		if str(session["role"]) == "player":
			var slot := room.find_player(token)
			if slot >= 0 and str(room.players[slot]["peer"]) == str(session["id"]):
				room.leave_player(slot)
		elif str(session["role"]) == "spectator":
			var idx := room.find_spectator(token)
			if idx >= 0 and str(room.spectators[idx]["peer"]) == str(session["id"]):
				release_token(token)
				room.remove_spectator(token)
				room.broadcast_room()
				maybe_destroy_room(room)
	session["room"] = ""
	session["role"] = ""
	session["slot"] = -1


# -------------------------------------------------------------------- ROOMS ----

func _tick_rooms(delta: float) -> void:
	_accum += delta
	var step := 1.0 / NetConfig.TICK_RATE
	var steps := 0
	while _accum >= step and steps < 5:
		_accum -= step
		steps += 1
		for code in rooms.keys():
			var room: NetRoom = rooms.get(code)
			if room == null:
				continue
			room.tick(step)
	var now := Time.get_ticks_msec() / 1000.0
	for code in rooms.keys():
		var room: NetRoom = rooms.get(code)
		if room == null:
			continue
		if now - float(room.last_activity) > NetConfig.ROOM_IDLE_TIMEOUT:
			destroy_room(str(code))


func maybe_destroy_room(room: NetRoom) -> void:
	if room != null and room.is_empty():
		destroy_room(room.code)


func destroy_room(code: String) -> void:
	var room: NetRoom = rooms.get(code)
	if room == null:
		return
	for i in 2:
		if room.occupied(i):
			release_token(str(room.players[i]["token"]))
	for s in room.spectators:
		release_token(str(s["token"]))
	rooms.erase(code)
	for session in sessions.values():
		if str(session["room"]) == code:
			session["room"] = ""
			session["role"] = ""
			session["slot"] = -1
			_send(session, NetProtocol.S_LEFT, {"reason": "room_closed"})


func release_token(token: String) -> void:
	if token != "":
		tokens.erase(token)


func send_control_to(peer_id: String, type: int, data: Dictionary) -> void:
	var session = sessions.get(peer_id)
	if session != null:
		var link: NetPeerLink = session["link"]
		link.send_control(type, data)


func send_state_to(peer_id: String, bytes: PackedByteArray) -> void:
	var session = sessions.get(peer_id)
	if session != null:
		var link: NetPeerLink = session["link"]
		link.send_state(bytes)


func _send(session, type: int, data: Dictionary) -> void:
	var link: NetPeerLink = session["link"]
	link.send_control(type, data)


func _send_error(session, message: String, code: String = "error") -> void:
	_send(session, NetProtocol.S_ERROR, {"message": message, "code": code})


# ------------------------------------------------------------------ HELPERS ----

func _new_session_id() -> String:
	var id := ""
	while id == "" or sessions.has(id):
		id = "%08x%08x" % [randi(), randi()]
	return id


func _new_room_code() -> String:
	var code := ""
	while code == "" or rooms.has(code):
		code = ""
		for i in NetConfig.ROOM_CODE_LENGTH:
			code += NetConfig.ROOM_CODE_ALPHABET[randi() % NetConfig.ROOM_CODE_ALPHABET.length()]
	return code


func _count_players() -> int:
	var count := 0
	for i in 2:
		for room in rooms.values():
			if room.occupied(i) and bool(room.players[i]["connected"]):
				count += 1
	return count


func _count_spectators() -> int:
	var count := 0
	for room in rooms.values():
		count += room.spectators.size()
	return count
