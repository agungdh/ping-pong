# SPDX-License-Identifier: MIT
class_name NetConfig
extends RefCounted
## Konstanta jaringan: port signaling, laju snapshot, batas room, dan waktu tunggu.

const DEFAULT_SIGNAL_PORT := 8080
const DEFAULT_SERVER_URL := "https://ping-pong.rakawik.my.id"
const PROTOCOL_VERSION := 2

const TICK_RATE := 60.0
const SNAPSHOT_DIVISOR := 2  # kirim snapshot setiap 2 tick simulasi (30 Hz)

const ROOM_CODE_LENGTH := 4
const ROOM_CODE_ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const MAX_ROOM_PLAYERS := 2
const MAX_SPECTATORS := 8
const ROOM_IDLE_TIMEOUT := 900.0
const RECONNECT_GRACE := 15.0

const MAX_NAME_LENGTH := 16
const HTTP_MAX_BODY := 65536
const HTTP_IDLE_TIMEOUT := 10.0
const HTTP_CHUNK_LIMIT := 16384
const SESSION_TIMEOUT := 20.0
const SIGNAL_POLL_INTERVAL := 0.12
const CONNECT_TIMEOUT := 15.0
const PING_INTERVAL := 1.0
const DISCONNECT_GRACE := 3.0

const ICE_SERVERS := ["stun:stun.l.google.com:19302"]

const EVENT_TYPES := ["serve", "wall_hit", "paddle_hit", "goal", "game_over"]
const VECTOR_KEYS := ["pos", "dir", "vel"]


## URL server default: server produksi ping-pong.rakawik.my.id.
## Bisa di-override lewat user arg `-- --server-url=http://localhost:8080` untuk dev.
## Build Web yang di-host di localhost memakai origin halaman agar proxy lokal ikut terpakai.
static func default_server_url() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server-url="):
			var override := arg.substr(13).strip_edges()
			if not override.is_empty():
				return override
	if OS.has_feature("web"):
		var js := "window.location.origin"
		var origin = JavaScriptBridge.eval(js, true)
		if origin != null:
			var value := str(origin)
			if value.begins_with("http://localhost") or value.begins_with("http://127.0.0.1"):
				return value
	return DEFAULT_SERVER_URL


static func ice_server_config(urls: Array = ICE_SERVERS) -> Array:
	var out: Array = []
	if not urls.is_empty():
		out.append({"urls": urls.duplicate()})
	return out


static func webrtc_available() -> bool:
	return ClassDB.class_exists("WebRTCPeerConnection") and ClassDB.can_instantiate("WebRTCPeerConnection")


static func sanitize_name(raw: String) -> String:
	var name := raw.strip_edges()
	for ch in ["\n", "\r", "\t"]:
		name = name.replace(ch, " ")
	if name.length() > MAX_NAME_LENGTH:
		name = name.substr(0, MAX_NAME_LENGTH).strip_edges()
	if name.is_empty():
		name = "Pemain"
	return name


static func sanitize_code(raw: String) -> String:
	return raw.strip_edges().to_upper().substr(0, ROOM_CODE_LENGTH)
