# SPDX-License-Identifier: MIT
class_name NetClient
extends Node
## Sisi klien: signaling HTTP(S), koneksi WebRTC DataChannel, lobby, dan reconnect.
## Tidak tahu apa-apa soal fisika/tampilan; Main yang mengolah snapshot & event.

signal state_changed(state: String)  # connecting | connected | reconnecting | disconnected | idle
signal welcomed(peer_id: String)
signal room_updated(room: Dictionary)
signal left_room(reason: String)
signal notice_received(message: String)
signal error_received(message: String)
signal match_event(event: Dictionary)
signal snapshot_received(snap: Dictionary)
signal rtt_updated(ms: int)

var server_url := ""
var player_name := ""
var token := ""
var state := "idle"
var in_room := false
var room_code := ""

var _link: NetPeerLink
var _http: HTTPRequest
var _http_busy := false
var _http_kind := ""
var _session_id := ""
var _offer_sent := false
var _answer_applied := false
var _sent_candidates := 0
var _server_cursor := 0
var _poll_timer := 0.0
var _greeted := false
var _ping_timer := 0.0
var _connect_started := 0.0
var _reconnect_deadline := 0.0
var _want_connection := false
var _closing := false


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 6.0
	add_child(_http)
	_http.request_completed.connect(_on_http_completed)


func _process(delta: float) -> void:
	if _link == null:
		return
	_link.poll()
	while not _link.inbox_control.is_empty():
		_handle_control(_link.inbox_control.pop_front())
	if _link == null:
		return
	while not _link.inbox_state.is_empty():
		var bytes: PackedByteArray = _link.inbox_state.pop_front()
		var snap := NetProtocol.decode_snapshot(bytes)
		if not snap.is_empty():
			snapshot_received.emit(snap)
	if _link == null:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if not _greeted:
		if _link.offer_ready and not _offer_sent and not _http_busy:
			_offer_sent = true
			_request("connect", server_url + "/api/connect", {
				"offer": {"type": _link.offer_type, "sdp": _link.offer_sdp},
				"version": NetConfig.PROTOCOL_VERSION,
			})
		elif _session_id != "" and not _http_busy:
			_poll_timer += delta
			if _poll_timer >= NetConfig.SIGNAL_POLL_INTERVAL:
				_poll_timer = 0.0
				_send_poll()
		if _link != null and _link.is_open and not _greeted:
			_link.send_control(NetProtocol.C_HELLO, {
				"name": player_name,
				"token": token,
				"version": NetConfig.PROTOCOL_VERSION,
			})
			_greeted = true
			_ping_timer = 0.0
			_set_state("connected")
		if state == "reconnecting" and now >= _reconnect_deadline:
			_final_disconnect("reconnect_timeout")
			return
		elif state != "reconnecting" and now - _connect_started > NetConfig.CONNECT_TIMEOUT:
			_on_lost("timeout")
			return
	else:
		_ping_timer += delta
		if _ping_timer >= NetConfig.PING_INTERVAL:
			_ping_timer = 0.0
			_send_control(NetProtocol.C_PING, {"t": now})
	if _link != null and _link.closed:
		_on_lost("closed")


# ------------------------------------------------------------------ PUBLIK ----

func connect_to(url: String, name: String) -> void:
	if not NetConfig.webrtc_available():
		error_received.emit("WebRTC tidak tersedia di perangkat ini.")
		_set_state("disconnected")
		return
	server_url = _normalize_url(url)
	player_name = NetConfig.sanitize_name(name)
	if token == "":
		token = _make_token()
	_want_connection = true
	_closing = false
	in_room = false
	room_code = ""
	_reconnect_deadline = 0.0
	_connect_started = Time.get_ticks_msec() / 1000.0
	_start_link()
	_set_state("connecting")


func close_connection() -> void:
	_closing = true
	_want_connection = false
	in_room = false
	room_code = ""
	_reconnect_deadline = 0.0
	_cleanup_link()
	_set_state("idle")


func is_connected_to_server() -> bool:
	return state == "connected" and _greeted


func create_room(display_name: String = "") -> void:
	_apply_name(display_name)
	_send_control(NetProtocol.C_CREATE_ROOM, {"name": player_name})


func join_room(code: String, display_name: String = "") -> void:
	_apply_name(display_name)
	_send_control(NetProtocol.C_JOIN_ROOM, {"code": NetConfig.sanitize_code(code), "name": player_name})


func watch_room(code: String, display_name: String = "") -> void:
	_apply_name(display_name)
	_send_control(NetProtocol.C_WATCH_ROOM, {"code": NetConfig.sanitize_code(code), "name": player_name})


func leave_room() -> void:
	_send_control(NetProtocol.C_LEAVE_ROOM, {})


func set_ready(value: bool) -> void:
	_send_control(NetProtocol.C_READY, {"ready": value})


func request_rematch() -> void:
	_send_control(NetProtocol.C_REMATCH, {})


func send_input(seq: int, target_y: float) -> void:
	if _link != null and _greeted:
		_link.send_state(NetProtocol.encode_input(seq, target_y))


# ---------------------------------------------------------------- INTERNAL ----

func _apply_name(display_name: String) -> void:
	var clean := NetConfig.sanitize_name(display_name)
	if not display_name.strip_edges().is_empty():
		player_name = clean


func _normalize_url(raw: String) -> String:
	var url := raw.strip_edges()
	while url.ends_with("/"):
		url = url.substr(0, url.length() - 1)
	if url.is_empty() or url == "http:" or url == "https:":
		return ""
	if not url.begins_with("http://") and not url.begins_with("https://"):
		var scheme := "http://"
		if OS.has_feature("web"):
			var origin = JavaScriptBridge.eval("window.location.protocol", true)
			if origin != null and str(origin) == "https:":
				scheme = "https://"
		url = scheme + url
	return url


func _make_token() -> String:
	var value := ""
	for i in 16:
		value += "%02x" % (randi() & 0xff)
	return value


func _start_link() -> void:
	_cleanup_link()
	_session_id = ""
	_offer_sent = false
	_answer_applied = false
	_sent_candidates = 0
	_server_cursor = 0
	_poll_timer = 0.0
	_greeted = false
	_ping_timer = 0.0
	_link = NetPeerLink.new()
	if not _link.init_client(NetConfig.ICE_SERVERS):
		_link = null
		_final_disconnect("webrtc_init_failed")


func _cleanup_link() -> void:
	if _link != null:
		_link.close()
		_link = null
	if _http_busy:
		_http.cancel_request()
	_http_busy = false
	_http_kind = ""


func _request(kind: String, url: String, payload: Dictionary) -> void:
	if _http_busy:
		return
	if url.is_empty():
		_on_lost("bad_url")
		return
	_http_busy = true
	_http_kind = kind
	var err := _http.request(url, PackedStringArray(["Content-Type: application/json"]),
			HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		_http_busy = false
		_http_kind = ""
		if kind == "connect":
			_on_lost("http_request_failed")


func _send_poll() -> void:
	if _link == null:
		return
	var candidates: Array = []
	if _sent_candidates < _link.out_candidates.size():
		candidates = _link.out_candidates.slice(_sent_candidates)
		_sent_candidates = _link.out_candidates.size()
	_request("poll", "%s/api/session/%s/poll" % [server_url, _session_id], {
		"after": _server_cursor,
		"candidates": candidates,
	})


func _on_http_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var kind := _http_kind
	_http_busy = false
	_http_kind = ""
	if kind == "" or _link == null:
		return
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		if kind == "connect":
			_on_lost("server_unreachable")
		else:
			# Poll gagal sesaat: coba lagi di poll berikutnya; 404 berarti sesi hilang.
			if response_code == 404:
				_on_lost("session_lost")
		return
	var parsed = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		return
	if kind == "connect":
		var sid := str(parsed.get("session", ""))
		if sid == "":
			_on_lost("bad_response")
			return
		_session_id = sid
		_server_cursor = 0
		_poll_timer = NetConfig.SIGNAL_POLL_INTERVAL
	elif kind == "poll":
		if str(parsed.get("state", "")) == "failed":
			_on_lost("webrtc_failed")
			return
		var answer = parsed.get("answer")
		if answer is Dictionary and not _answer_applied and _link != null:
			_answer_applied = true
			_link.set_remote_answer(str(answer.get("type", "answer")), str(answer.get("sdp", "")))
		var cands = parsed.get("candidates", [])
		if cands is Array and _link != null:
			for cand in cands:
				if cand is Array and cand.size() >= 3:
					_link.add_remote_candidate(str(cand[0]), int(cand[1]), str(cand[2]))
		_server_cursor = int(parsed.get("next", _server_cursor))


func _on_lost(reason: String) -> void:
	if not _want_connection or _closing:
		return
	if in_room and _link != null and not _link.closed:
		# Sesi masih hidup di server (mis. HTTP sempat gagal): coba lanjut dulu.
		return
	var now := Time.get_ticks_msec() / 1000.0
	if in_room:
		if _reconnect_deadline <= 0.0:
			_reconnect_deadline = now + NetConfig.RECONNECT_GRACE - 2.0
		if now < _reconnect_deadline:
			_set_state("reconnecting")
			_connect_started = now
			_start_link()
			return
	_final_disconnect(reason)


func _final_disconnect(_reason: String) -> void:
	var was_active := _want_connection
	_want_connection = false
	_reconnect_deadline = 0.0
	_cleanup_link()
	in_room = false
	room_code = ""
	if was_active or state != "disconnected":
		_set_state("disconnected")


func _set_state(new_state: String) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


func _send_control(type: int, data: Dictionary) -> void:
	if _link != null and _greeted:
		_link.send_control(type, data)


func _handle_control(msg: Dictionary) -> void:
	var type := int(msg.get("type", 0))
	var data: Dictionary = msg.get("data", {})
	match type:
		NetProtocol.S_WELCOME:
			welcomed.emit(str(data.get("peer", "")))
		NetProtocol.S_ROOM:
			in_room = true
			room_code = str(data.get("code", ""))
			_reconnect_deadline = 0.0
			room_updated.emit(data)
		NetProtocol.S_ERROR:
			error_received.emit(str(data.get("message", "Terjadi kesalahan.")))
		NetProtocol.S_LEFT:
			in_room = false
			room_code = ""
			_reconnect_deadline = 0.0
			left_room.emit(str(data.get("reason", "")))
		NetProtocol.S_EVENT:
			match_event.emit(NetProtocol.deserialize_event(data))
		NetProtocol.S_NOTICE:
			notice_received.emit(str(data.get("message", "")))
		NetProtocol.S_PONG:
			var now := Time.get_ticks_msec() / 1000.0
			var rtt_ms := int(round((now - float(data.get("t", now))) * 1000.0))
			rtt_updated.emit(maxi(0, rtt_ms))
