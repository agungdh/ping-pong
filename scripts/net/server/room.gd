# SPDX-License-Identifier: MIT
class_name NetRoom
extends RefCounted
## Satu room: 2 slot pemain + penonton, menjalankan PongMatch otoritatif di server.

const STATUS_WAITING := "waiting"
const STATUS_PLAYING := "playing"
const STATUS_GAME_OVER := "game_over"

var server
var code := ""
var status := STATUS_WAITING
var players: Array[Dictionary] = []
var spectators: Array[Dictionary] = []
var sim := PongMatch.new()
var rematch: Array[bool] = [false, false]
var tick_count := 0
var last_activity := 0.0
var _accum := 0.0


func _init(server_ref, room_code: String) -> void:
	server = server_ref
	code = room_code
	players = [_empty_slot(), _empty_slot()]


static func _empty_slot() -> Dictionary:
	return {"token": "", "name": "", "peer": "", "ready": false, "connected": false, "grace": 0.0}


# ------------------------------------------------------------- KEANGGOTAAN ----

func occupied(slot: int) -> bool:
	return players[slot]["token"] != ""


func find_player(token: String) -> int:
	for i in 2:
		if players[i]["token"] == token:
			return i
	return -1


func find_spectator(token: String) -> int:
	for i in spectators.size():
		if spectators[i]["token"] == token:
			return i
	return -1


func add_player(token: String, player_name: String, peer_id: String) -> int:
	for i in 2:
		if not occupied(i):
			players[i] = {
				"token": token,
				"name": player_name,
				"peer": peer_id,
				"ready": false,
				"connected": true,
				"grace": 0.0,
			}
			return i
	return -1


func add_spectator(token: String, player_name: String, peer_id: String) -> bool:
	if spectators.size() >= NetConfig.MAX_SPECTATORS:
		return false
	spectators.append({"token": token, "name": player_name, "peer": peer_id})
	return true


func remove_spectator(token: String) -> void:
	var idx := find_spectator(token)
	if idx >= 0:
		spectators.remove_at(idx)


func is_empty() -> bool:
	if not spectators.is_empty():
		return false
	for i in 2:
		if occupied(i):
			return false
	return true


func player_count() -> int:
	var count := 0
	for i in 2:
		if occupied(i):
			count += 1
	return count


func connected_count() -> int:
	var count := 0
	for i in 2:
		if occupied(i) and bool(players[i]["connected"]):
			count += 1
	return count


func rebind_player(slot: int, peer_id: String) -> void:
	players[slot]["peer"] = peer_id
	players[slot]["connected"] = true
	players[slot]["grace"] = 0.0


func rebind_spectator(token: String, peer_id: String) -> void:
	var idx := find_spectator(token)
	if idx >= 0:
		spectators[idx]["peer"] = peer_id


func player_disconnected(slot: int) -> void:
	var p: Dictionary = players[slot]
	if p["token"] == "":
		return
	p["connected"] = false
	p["peer"] = ""
	p["grace"] = NetConfig.RECONNECT_GRACE
	broadcast_room()
	var label: String = p["name"]
	broadcast_notice("%s terputus, menunggu koneksi ulang..." % label)


func spectator_disconnected(token: String) -> void:
	server.release_token(token)
	remove_spectator(token)
	broadcast_room()
	server.maybe_destroy_room(self)


## Pemain keluar secara eksplisit (tombol keluar / menyerah).
func leave_player(slot: int) -> void:
	if not occupied(slot):
		return
	var token: String = players[slot]["token"]
	server.release_token(token)
	if status == STATUS_PLAYING:
		var opp := 1 - slot
		var had_opp := occupied(opp) and bool(players[opp]["connected"])
		players[slot] = _empty_slot()
		if had_opp:
			_force_win(opp)
		else:
			status = STATUS_WAITING
			_reset_flags()
		broadcast_notice("Lawan meninggalkan pertandingan.")
		broadcast_room()
	else:
		players[slot] = _empty_slot()
		if status == STATUS_GAME_OVER:
			status = STATUS_WAITING
		_reset_flags()
		broadcast_room()
	server.maybe_destroy_room(self)


func _expire_slot(slot: int) -> void:
	if not occupied(slot):
		return
	var token: String = players[slot]["token"]
	var leaver_name: String = players[slot]["name"]
	server.release_token(token)
	if status == STATUS_PLAYING:
		var opp := 1 - slot
		var had_opp := occupied(opp) and bool(players[opp]["connected"])
		players[slot] = _empty_slot()
		if had_opp:
			_force_win(opp)
		else:
			status = STATUS_WAITING
			_reset_flags()
		broadcast_notice("%s terputus dan keluar dari room." % leaver_name)
		broadcast_room()
	else:
		players[slot] = _empty_slot()
		if status == STATUS_GAME_OVER:
			status = STATUS_WAITING
		_reset_flags()
		broadcast_notice("%s terputus dan keluar dari room." % leaver_name)
		broadcast_room()
	server.maybe_destroy_room(self)


func _reset_flags() -> void:
	rematch = [false, false]
	for i in 2:
		players[i]["ready"] = false


func _force_win(winner_slot: int) -> void:
	sim.phase = PongMatch.Phase.GAME_OVER
	sim.winner = winner_slot
	sim.ball_active = false
	status = STATUS_GAME_OVER
	_reset_flags()
	_send_event({"type": "game_over", "winner": winner_slot})


# ------------------------------------------------------------------- AKSI ----

func set_ready(slot: int, value: bool) -> void:
	if status != STATUS_WAITING or not occupied(slot):
		return
	players[slot]["ready"] = value
	if _both_ready():
		start_match()
	else:
		broadcast_room()


func _both_ready() -> bool:
	for i in 2:
		if not occupied(i) or not bool(players[i]["connected"]) or not bool(players[i]["ready"]):
			return false
	return true


func set_rematch(slot: int) -> void:
	if status != STATUS_GAME_OVER or not occupied(slot):
		return
	rematch[slot] = true
	if rematch[0] and rematch[1] and occupied(0) and occupied(1) \
			and bool(players[0]["connected"]) and bool(players[1]["connected"]):
		start_match()
	else:
		broadcast_room()


func start_match() -> void:
	status = STATUS_PLAYING
	_reset_flags()
	_accum = 0.0
	tick_count = 0
	sim.start_match(server.rng.randi() % 2, false, 1, -1)
	broadcast_room()
	_broadcast_snapshot()


func handle_input(peer_id: String, seq: int, target_y: float) -> void:
	if status != STATUS_PLAYING:
		return
	if not is_finite(target_y):
		return
	for slot in 2:
		if occupied(slot) and players[slot]["peer"] == peer_id and bool(players[slot]["connected"]):
			sim.set_target_y(slot, target_y)
			return


# ------------------------------------------------------------------- TICK ----

func tick(delta: float) -> void:
	for slot in 2:
		var p: Dictionary = players[slot]
		if p["token"] != "" and not bool(p["connected"]):
			p["grace"] = float(p["grace"]) - delta
			if float(p["grace"]) <= 0.0:
				_expire_slot(slot)
				if not server.rooms.has(code):
					return
	if status != STATUS_PLAYING:
		return
	_accum += delta
	var steps := 0
	while _accum >= PongMatch.DT and steps < 3:
		_accum -= PongMatch.DT
		steps += 1
		_step_once()
		if status != STATUS_PLAYING:
			break


func _step_once() -> void:
	var events: Array = []
	sim.step(PongMatch.DT, events)
	tick_count += 1
	for ev in events:
		_send_event(ev)
		if ev["type"] == "game_over":
			status = STATUS_GAME_OVER
			_reset_flags()
			broadcast_room()
			return
	if tick_count % NetConfig.SNAPSHOT_DIVISOR == 0:
		_broadcast_snapshot()


# ---------------------------------------------------------------- KIRIMAN ----

func snapshot() -> Dictionary:
	return {
		"tick": tick_count,
		"ball_active": sim.ball_active,
		"game_over": status == STATUS_GAME_OVER,
		"ball_pos": sim.ball_pos,
		"ball_vel": sim.ball_vel,
		"paddle_y": [sim.paddle_y[0], sim.paddle_y[1]],
		"scores": [sim.scores[0], sim.scores[1]],
		"rally": sim.rally,
		"winner": sim.winner,
	}


func payload_for(role: String, slot: int) -> Dictionary:
	var plist: Array = []
	for i in 2:
		var p: Dictionary = players[i]
		var present: bool = occupied(i)
		plist.append({
			"slot": i,
			"name": p["name"] if present else "",
			"ready": bool(p["ready"]),
			"connected": bool(p["connected"]),
		})
	var spec_names: Array = []
	for s in spectators:
		spec_names.append(s["name"])
	var can_rematch := status == STATUS_GAME_OVER
	for i in 2:
		if not occupied(i) or not bool(players[i]["connected"]):
			can_rematch = false
	return {
		"code": code,
		"status": status,
		"players": plist,
		"spectators": spec_names,
		"you": {"role": role, "slot": slot},
		"rematch": [rematch[0], rematch[1]],
		"can_rematch": can_rematch,
		"scores": [sim.scores[0], sim.scores[1]],
		"winner": sim.winner,
		"win_score": GameConfig.WIN_SCORE,
		"max_spectators": NetConfig.MAX_SPECTATORS,
	}


func broadcast_room() -> void:
	for slot in 2:
		if occupied(slot) and bool(players[slot]["connected"]):
			_send(str(players[slot]["peer"]), NetProtocol.S_ROOM, payload_for("player", slot))
	for s in spectators:
		_send(str(s["peer"]), NetProtocol.S_ROOM, payload_for("spectator", -1))


func broadcast_notice(message: String) -> void:
	for peer in _all_peers():
		_send(peer, NetProtocol.S_NOTICE, {"message": message})


func send_current_state(peer_id: String) -> void:
	server.send_state_to(peer_id, NetProtocol.encode_snapshot(snapshot()))


func send_room_to(peer_id: String, role: String, slot: int) -> void:
	_send(peer_id, NetProtocol.S_ROOM, payload_for(role, slot))
	send_current_state(peer_id)


func _send_event(event: Dictionary) -> void:
	var data: Dictionary = NetProtocol.serialize_event(event)
	for peer in _all_peers():
		_send(peer, NetProtocol.S_EVENT, data)


func _broadcast_snapshot() -> void:
	var bytes := NetProtocol.encode_snapshot(snapshot())
	for peer in _all_peers():
		server.send_state_to(peer, bytes)


func _all_peers() -> Array:
	var peers: Array = []
	for i in 2:
		if occupied(i) and bool(players[i]["connected"]):
			peers.append(str(players[i]["peer"]))
	for s in spectators:
		peers.append(str(s["peer"]))
	return peers


func _send(peer_id: String, type: int, data: Dictionary) -> void:
	if peer_id == "":
		return
	server.send_control_to(peer_id, type, data)
