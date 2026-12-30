# SPDX-License-Identifier: MIT
class_name Particles
extends Node2D
## Sistem partikel ringan untuk percikan saat bola memantul atau gol.

var _particles: Array[Dictionary] = []


func clear() -> void:
	_particles.clear()
	queue_redraw()


func spawn(pos: Vector2, color: Color, count: int, vmin: float, vmax: float,
		base_dir: Vector2 = Vector2.ZERO, spread_deg: float = 360.0,
		inherit: Vector2 = Vector2.ZERO) -> void:
	if _particles.size() > GameConfig.MAX_PARTICLES:
		return
	for i in count:
		var angle: float
		if base_dir == Vector2.ZERO:
			angle = randf() * TAU
		else:
			angle = base_dir.angle() + deg_to_rad(randf_range(-spread_deg * 0.5, spread_deg * 0.5))
		var speed := randf_range(vmin, vmax)
		var life := randf_range(0.3, 0.8)
		_particles.append({
			"pos": pos + Vector2(randf_range(-4.0, 4.0), randf_range(-4.0, 4.0)),
			"vel": Vector2(cos(angle), sin(angle)) * speed + inherit,
			"life": life,
			"max": life,
			"color": color,
			"size": randf_range(1.6, 4.2),
		})
	queue_redraw()


func tick(delta: float) -> void:
	if _particles.is_empty():
		return
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		var life: float = float(p["life"]) - delta
		p["life"] = life
		if life <= 0.0:
			_particles.remove_at(i)
			continue
		p["pos"] = (p["pos"] as Vector2) + (p["vel"] as Vector2) * delta
		p["vel"] = (p["vel"] as Vector2) * exp(-2.6 * delta)
	queue_redraw()


func _draw() -> void:
	for p in _particles:
		var ratio: float = clampf(float(p["life"]) / float(p["max"]), 0.0, 1.0)
		var col: Color = p["color"]
		var pos: Vector2 = p["pos"]
		var radius := float(p["size"]) * (0.35 + 0.65 * ratio)
		draw_circle(pos, radius * 2.4, Color(col, 0.12 * ratio))
		draw_circle(pos, radius, Color(col, 0.9 * ratio))
