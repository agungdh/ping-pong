# SPDX-License-Identifier: MIT
class_name GameConfig
extends RefCounted
## Pusat konstanta dan konfigurasi game.
## Semua angka ajaib (ukuran, warna, tuning AI) ada di sini agar mudah diubah.

const VIEW_SIZE := Vector2(1152.0, 648.0)
const FIELD_RECT := Rect2(72.0, 48.0, 1008.0, 552.0)
const WIN_SCORE := 7

const BALL_RADIUS := 10.0
const BASE_BALL_SPEED := 440.0
const MAX_BALL_SPEED := 1150.0
const MAX_TRAIL := 22
const MAX_PARTICLES := 420

const PADDLE_SIZE := Vector2(18.0, 118.0)
const PLAYER_X := 100.0
const AI_X := 1052.0
const PLAYER_KEY_SPEED := 760.0

const COL_BG := Color(0.02, 0.035, 0.08)
const COL_PLAYER := Color(0.12, 0.9, 1.0)
const COL_AI := Color(1.0, 0.23, 0.5)
const COL_BALL := Color(1.0, 0.96, 0.8)
const COL_TEXT := Color(0.92, 0.96, 1.0)

const DIFFICULTIES := [
	{
		"name": "MUDAH",
		"color": Color(0.22, 0.95, 0.63),
		"ai_speed": 380.0,
		"ai_error": 95.0,
		"ai_smooth": 4.0,
		"blunder_chance": 0.25,
		"blunder_amount": 70.0,
	},
	{
		"name": "SEDANG",
		"color": Color(1.0, 0.78, 0.29),
		"ai_speed": 560.0,
		"ai_error": 44.0,
		"ai_smooth": 8.0,
		"blunder_chance": 0.0,
		"blunder_amount": 0.0,
	},
	{
		"name": "SUSAH",
		"color": Color(1.0, 0.23, 0.5),
		"ai_speed": 780.0,
		"ai_error": 15.0,
		"ai_smooth": 14.0,
		"blunder_chance": 0.0,
		"blunder_amount": 0.0,
	},
]


static func difficulty(index: int) -> Dictionary:
	return DIFFICULTIES[clampi(index, 0, DIFFICULTIES.size() - 1)]


static func field_center() -> Vector2:
	return FIELD_RECT.get_center()
