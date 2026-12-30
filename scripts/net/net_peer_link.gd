# SPDX-License-Identifier: MIT
class_name NetPeerLink
extends RefCounted
## Pembungkus satu WebRTCPeerConnection + dua DataChannel ("control" reliabel dan
## "state" unreliable). Dipakai server (menerima offer) maupun klien (membuat offer).
## Semua akses ke kelas WebRTC dinamis lewat ClassDB supaya proyek tetap jalan
## walau GDExtension webrtc-native belum terpasang (mode lokal tetap bisa dipakai).

var pc: Object
var control: Object
var state_channel: Object
var is_open := false
var closed := false
var initialized := false

# Hasil negosiasi
var offer_ready := false
var offer_type := ""
var offer_sdp := ""
var answer_ready := false
var answer_type := ""
var answer_sdp := ""
var out_candidates: Array = []

# Antrean pesan masuk
var inbox_control: Array = []
var inbox_state: Array = []

var _disconnected_since := -1.0
var _started := false


func init_server(ice_servers: Array) -> bool:
	if not _init_common(ice_servers):
		return false
	_started = true
	return true


func init_client(ice_servers: Array) -> bool:
	if not _init_common(ice_servers):
		return false
	control = pc.create_data_channel("control", {})
	state_channel = pc.create_data_channel("state", {"ordered": false, "maxRetransmits": 0})
	if control == null or state_channel == null:
		closed = true
		return false
	_started = pc.create_offer() == OK
	return _started


func _init_common(ice_servers: Array) -> bool:
	if not NetConfig.webrtc_available():
		return false
	pc = ClassDB.instantiate("WebRTCPeerConnection")
	if pc == null:
		return false
	var config := {"iceServers": NetConfig.ice_server_config(ice_servers)}
	var err: int = pc.initialize(config)
	if err != OK:
		closed = true
		return false
	pc.session_description_created.connect(_on_session_description)
	pc.ice_candidate_created.connect(_on_ice_candidate)
	pc.data_channel_received.connect(_on_data_channel)
	initialized = true
	return true


func set_remote_offer(type: String, sdp: String) -> bool:
	if pc == null:
		return false
	return pc.set_remote_description(type, sdp) == OK


func set_remote_answer(type: String, sdp: String) -> bool:
	if pc == null:
		return false
	return pc.set_remote_description(type, sdp) == OK


func add_remote_candidate(mid_name: String, index_name: int, sdp_name: String) -> void:
	if pc == null:
		return
	pc.add_ice_candidate(mid_name, index_name, sdp_name)


func poll() -> void:
	if closed:
		return
	if pc == null:
		closed = true
		return
	pc.poll()
	_drain_channel(control, true)
	_drain_channel(state_channel, false)
	if control != null and state_channel != null \
			and control.get_ready_state() == 1 and state_channel.get_ready_state() == 1:
		is_open = true
	var conn: int = pc.get_connection_state()
	if conn >= 4:  # FAILED / CLOSED
		closed = true
	elif conn == 3:  # DISCONNECTED: beri kesempatan pulih sebentar
		var now := Time.get_ticks_msec() / 1000.0
		if _disconnected_since < 0.0:
			_disconnected_since = now
		elif now - _disconnected_since > NetConfig.DISCONNECT_GRACE:
			closed = true
	else:
		_disconnected_since = -1.0


func send_control(type: int, data: Dictionary = {}) -> bool:
	if control == null or control.get_ready_state() != 1:
		return false
	control.put_packet(NetProtocol.encode_control(type, data))
	return true


func send_state(bytes: PackedByteArray) -> bool:
	if state_channel == null or state_channel.get_ready_state() != 1:
		return false
	state_channel.put_packet(bytes)
	return true


func close() -> void:
	closed = true
	is_open = false
	if pc != null:
		pc.close()


# ---------------------------------------------------------------- SIGNALS ----

func _on_session_description(type: String, sdp: String) -> void:
	if type == "offer":
		offer_ready = true
		offer_type = type
		offer_sdp = sdp
		if pc != null:
			pc.set_local_description(type, sdp)
	elif type == "answer":
		answer_ready = true
		answer_type = type
		answer_sdp = sdp
		if pc != null:
			pc.set_local_description(type, sdp)


func _on_ice_candidate(mid_name: String, index_name: int, sdp_name: String) -> void:
	out_candidates.append([mid_name, index_name, sdp_name])


func _on_data_channel(channel: Object) -> void:
	if channel == null:
		return
	var label: String = channel.get_label()
	if label == "control" and control == null:
		control = channel
	elif label == "state" and state_channel == null:
		state_channel = channel
	else:
		channel.close()


func _drain_channel(channel: Object, is_control: bool) -> void:
	if channel == null:
		return
	channel.poll()
	var guard := 0
	while channel.get_available_packet_count() > 0 and guard < 256:
		guard += 1
		var packet: PackedByteArray = channel.get_packet()
		if is_control:
			var decoded := NetProtocol.decode_control(packet)
			if not decoded.is_empty():
				if inbox_control.size() < 256:
					inbox_control.append(decoded)
		else:
			if inbox_state.size() < 256:
				inbox_state.append(packet)
