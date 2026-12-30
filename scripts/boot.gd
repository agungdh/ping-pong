# SPDX-License-Identifier: MIT
extends Node
## Titik masuk aplikasi: pilih dedicated server (flag --server) atau game klien.
## Contoh server: godot --headless --path . -- --server --port=8080

const SERVER_SCENE := "res://scenes/server/server.tscn"
const CLIENT_SCENE := "res://scenes/main.tscn"


func _ready() -> void:
	var is_server := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--server":
			is_server = true
			break
	var scene: PackedScene = load(SERVER_SCENE if is_server else CLIENT_SCENE)
	if scene == null:
		push_error("Gagal memuat scene: %s" % ("server" if is_server else "client"))
		get_tree().quit(1)
		return
	add_child(scene.instantiate())
