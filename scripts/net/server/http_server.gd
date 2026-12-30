# SPDX-License-Identifier: MIT
class_name NetHttpServer
extends RefCounted
## Server HTTP/1.1 minimal (TCPServer) untuk signaling WebRTC dan /health.
## Sengaja tanpa dependensi eksternal; di produksi TLS cukup diterminasi reverse proxy
## (Caddy/nginx) yang meneruskan request ke port lokal ini.

var listening := false
var _server := TCPServer.new()
var _conns: Array[Dictionary] = []
var _next_id := 1
var _handler: Callable


## handler: func(method: String, path: String, body: PackedByteArray) -> Dictionary
## Return {"status": int, "body": Dictionary|String}.
func listen(port: int, bind_address: String, handler: Callable) -> Error:
	_handler = handler
	var err := _server.listen(port, bind_address)
	listening = err == OK
	return err


func stop() -> void:
	if _server:
		_server.stop()
	for c in _conns:
		var peer: StreamPeerTCP = c["peer"]
		peer.disconnect_from_host()
	_conns.clear()
	listening = false


func poll() -> void:
	if not listening:
		return
	while _server.is_connection_available():
		var peer := _server.take_connection()
		if peer == null:
			break
		peer.set_no_delay(true)
		var now := Time.get_ticks_msec() / 1000.0
		_conns.append({
			"id": _next_id,
			"peer": peer,
			"buf": PackedByteArray(),
			"headers_done": false,
			"method": "",
			"path": "",
			"content_length": 0,
			"responded": false,
			"close_at": -1.0,
			"started": now,
		})
		_next_id += 1
	for i in range(_conns.size() - 1, -1, -1):
		var c: Dictionary = _conns[i]
		var peer: StreamPeerTCP = c["peer"]
		peer.poll()
		var status := peer.get_status()
		if status == StreamPeerTCP.STATUS_ERROR or status == StreamPeerTCP.STATUS_NONE:
			peer.disconnect_from_host()
			_conns.remove_at(i)
			continue
		var now := Time.get_ticks_msec() / 1000.0
		if float(c["close_at"]) >= 0.0:
			if now >= float(c["close_at"]):
				peer.disconnect_from_host()
				_conns.remove_at(i)
			continue
		if status == StreamPeerTCP.STATUS_CONNECTED:
			var avail := peer.get_available_bytes()
			if avail > 0:
				var res := peer.get_partial_data(avail)
				if int(res[0]) == OK:
					var buf: PackedByteArray = c["buf"]
					buf.append_array(res[1])
					c["buf"] = buf
			_process_connection(c)
		if float(c["close_at"]) < 0.0 and now - float(c["started"]) > NetConfig.HTTP_IDLE_TIMEOUT:
			peer.disconnect_from_host()
			_conns.remove_at(i)


func _process_connection(c: Dictionary) -> void:
	var buf: PackedByteArray = c["buf"]
	if not bool(c["headers_done"]):
		var header_end := _find_header_end(buf)
		if header_end < 0:
			if buf.size() > NetConfig.HTTP_CHUNK_LIMIT:
				_respond(c, 400, {"error": "bad_request"})
			return
		var head_text := buf.slice(0, header_end).get_string_from_utf8()
		var lines := head_text.split("\r\n")
		if lines.is_empty():
			_respond(c, 400, {"error": "bad_request"})
			return
		var request_line := lines[0].split(" ")
		if request_line.size() < 2:
			_respond(c, 400, {"error": "bad_request"})
			return
		c["method"] = request_line[0]
		c["path"] = request_line[1]
		var content_length := 0
		for li in range(1, lines.size()):
			var line: String = lines[li]
			var colon := line.find(":")
			if colon <= 0:
				continue
			var key := line.substr(0, colon).strip_edges().to_lower()
			var value := line.substr(colon + 1).strip_edges()
			if key == "content-length":
				if not value.is_valid_int():
					_respond(c, 400, {"error": "bad_request"})
					return
				content_length = int(value)
		if content_length < 0 or content_length > NetConfig.HTTP_MAX_BODY:
			_respond(c, 413, {"error": "payload_too_large"})
			return
		c["content_length"] = content_length
		c["headers_done"] = true
		buf = buf.slice(header_end + 4)
		c["buf"] = buf
	if buf.size() < int(c["content_length"]):
		return
	var body := buf.slice(0, int(c["content_length"]))
	c["buf"] = PackedByteArray()
	var method: String = c["method"]
	if method == "OPTIONS":
		_respond(c, 204, null)
		return
	if not _handler.is_valid():
		_respond(c, 500, {"error": "no_handler"})
		return
	var result = _handler.call(method, str(c["path"]), body)
	if result is Dictionary:
		_respond(c, int(result.get("status", 200)), result.get("body"))
	else:
		_respond(c, 500, {"error": "bad_handler"})


func _respond(c: Dictionary, status: int, body) -> void:
	if bool(c["responded"]):
		return
	var reasons := {
		200: "OK", 204: "No Content", 400: "Bad Request", 404: "Not Found",
		405: "Method Not Allowed", 409: "Conflict", 413: "Payload Too Large",
		500: "Internal Server Error", 503: "Service Unavailable",
	}
	var payload := PackedByteArray()
	var content_type := ""
	if body is Dictionary or body is Array:
		payload = JSON.stringify(body).to_utf8_buffer()
		content_type = "application/json"
	elif body is String:
		payload = body.to_utf8_buffer()
		content_type = "text/plain; charset=utf-8"
	elif body is PackedByteArray:
		payload = body
		content_type = "application/octet-stream"
	var head := "HTTP/1.1 %d %s\r\n" % [status, reasons.get(status, "OK")]
	head += "Access-Control-Allow-Origin: *\r\n"
	head += "Access-Control-Allow-Methods: GET, POST, OPTIONS\r\n"
	head += "Access-Control-Allow-Headers: Content-Type\r\n"
	head += "Cache-Control: no-store\r\n"
	if not content_type.is_empty():
		head += "Content-Type: %s\r\n" % content_type
	head += "Content-Length: %d\r\n" % payload.size()
	head += "Connection: close\r\n\r\n"
	var peer: StreamPeerTCP = c["peer"]
	peer.put_data(head.to_utf8_buffer())
	if payload.size() > 0:
		peer.put_data(payload)
	c["responded"] = true
	c["close_at"] = Time.get_ticks_msec() / 1000.0 + 0.05


func _find_header_end(buf: PackedByteArray) -> int:
	var limit := mini(buf.size(), NetConfig.HTTP_CHUNK_LIMIT)
	if limit < 4:
		return -1
	var text := buf.slice(0, limit).get_string_from_ascii()
	return text.find("\r\n\r\n")
