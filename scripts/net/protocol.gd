# SPDX-License-Identifier: MIT
class_name NetProtocol
extends RefCounted
## Framing pesan Neon Pong: kanal reliabel (JSON + tipe) dan kanal unreliable (biner).

# --- Kanal reliabel (control) ---
const C_HELLO := 1
const C_CREATE_ROOM := 2
const C_JOIN_ROOM := 3
const C_WATCH_ROOM := 4
const C_LEAVE_ROOM := 5
const C_READY := 6
const C_REMATCH := 7
const C_PING := 8

const S_WELCOME := 20
const S_ROOM := 21
const S_ERROR := 22
const S_EVENT := 23
const S_LEFT := 24
const S_PONG := 25
const S_NOTICE := 26

# --- Kanal unreliable (state) ---
const SNAPSHOT := 40
const INPUT := 41


static func encode_control(type: int, data: Dictionary = {}) -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	buffer.put_u8(type)
	if not data.is_empty():
		buffer.put_data(JSON.stringify(data).to_utf8_buffer())
	return _written(buffer)


static func decode_control(bytes: PackedByteArray) -> Dictionary:
	if bytes.is_empty():
		return {}
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	var type := buffer.get_u8()
	var data: Dictionary = {}
	if bytes.size() > 1:
		var parsed = JSON.parse_string(bytes.slice(1).get_string_from_utf8())
		if parsed is Dictionary:
			data = parsed
	return {"type": type, "data": data}


static func encode_input(seq: int, target_y: float) -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	buffer.put_u8(INPUT)
	buffer.put_u32(seq)
	buffer.put_float(target_y)
	return _written(buffer)


static func decode_input(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 9:
		return {}
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	var type := buffer.get_u8()
	if type != INPUT:
		return {}
	return {"type": type, "seq": buffer.get_u32(), "target_y": buffer.get_float()}


static func encode_snapshot(snap: Dictionary) -> PackedByteArray:
	var buffer := StreamPeerBuffer.new()
	buffer.put_u8(SNAPSHOT)
	buffer.put_u32(int(snap["tick"]))
	var flags := 0
	if bool(snap["ball_active"]):
		flags |= 1
	if bool(snap["game_over"]):
		flags |= 2
	buffer.put_u8(flags)
	var pos: Vector2 = snap["ball_pos"]
	var vel: Vector2 = snap["ball_vel"]
	buffer.put_float(pos.x)
	buffer.put_float(pos.y)
	buffer.put_float(vel.x)
	buffer.put_float(vel.y)
	var py: Array = snap["paddle_y"]
	buffer.put_float(float(py[0]))
	buffer.put_float(float(py[1]))
	var scores: Array = snap["scores"]
	buffer.put_u8(clampi(int(scores[0]), 0, 255))
	buffer.put_u8(clampi(int(scores[1]), 0, 255))
	buffer.put_u16(clampi(int(snap["rally"]), 0, 65535))
	buffer.put_u8(clampi(int(snap["winner"]), 0, 255))
	return _written(buffer)


static func decode_snapshot(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < 35:
		return {}
	var buffer := StreamPeerBuffer.new()
	buffer.data_array = bytes
	if buffer.get_u8() != SNAPSHOT:
		return {}
	var tick := buffer.get_u32()
	var flags := buffer.get_u8()
	var bx := buffer.get_float()
	var by := buffer.get_float()
	var vx := buffer.get_float()
	var vy := buffer.get_float()
	var p0 := buffer.get_float()
	var p1 := buffer.get_float()
	var s0 := buffer.get_u8()
	var s1 := buffer.get_u8()
	var rally := buffer.get_u16()
	var winner := buffer.get_u8()
	return {
		"tick": tick,
		"ball_active": (flags & 1) != 0,
		"game_over": (flags & 2) != 0,
		"ball_pos": Vector2(bx, by),
		"ball_vel": Vector2(vx, vy),
		"paddle_y": [p0, p1],
		"scores": [s0, s1],
		"rally": rally,
		"winner": winner,
	}


## Event simulasi -> dictionary siap-JSON (Vector2 jadi array).
static func serialize_event(event: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in event.keys():
		var value = event[key]
		if (key in NetConfig.VECTOR_KEYS) and value is Vector2:
			out[key] = [value.x, value.y]
		else:
			out[key] = value
	return out


static func deserialize_event(data: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key in data.keys():
		var value = data[key]
		if (key in NetConfig.VECTOR_KEYS) and value is Array and value.size() >= 2:
			out[key] = Vector2(float(value[0]), float(value[1]))
		else:
			out[key] = value
	return out


static func _written(buffer: StreamPeerBuffer) -> PackedByteArray:
	return buffer.data_array.slice(0, buffer.get_position())
