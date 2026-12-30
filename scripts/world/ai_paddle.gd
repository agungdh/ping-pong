# SPDX-License-Identifier: MIT
class_name AIPaddle
extends Paddle
## Paddle non-lokal: lawan AI (mode lokal) atau paddle lawan (mode online).
## Logika geraknya ada di PongMatch/prediksi klien; node ini hanya visual.

func _ready() -> void:
	place(1)


func reset() -> void:
	position.y = GameConfig.field_center().y
	velocity_y = 0.0
	flash = 0.0
	queue_redraw()
