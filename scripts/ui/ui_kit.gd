# SPDX-License-Identifier: MIT
class_name UiKit
extends RefCounted
## Helper gambar UI bersama: teks neon, tombol, pill, dan lapisan redup.
## Dipanggil dari dalam _draw() milik Control pemanggil.

static var _font: Font


static func font() -> Font:
	if _font == null:
		_font = ThemeDB.fallback_font
	return _font


static func text(canvas: CanvasItem, txt: String, x_center: float, baseline: float,
		size: int, color: Color, glow_color: Color = Color(0, 0, 0, 0), glow: int = 0) -> void:
	var f := font()
	var pos := Vector2(x_center - 700.0, baseline)
	if glow > 0 and glow_color.a > 0.0:
		canvas.draw_string_outline(f, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 1400.0,
				size, int(glow * 1.8), Color(glow_color, glow_color.a * 0.4))
		canvas.draw_string_outline(f, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 1400.0,
				size, glow, glow_color)
	canvas.draw_string(f, pos, txt, HORIZONTAL_ALIGNMENT_CENTER, 1400.0, size, color)


static func style_box(bg: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.corner_detail = 8
	sb.anti_aliasing = true
	return sb


static func dim(canvas: CanvasItem, alpha: float) -> void:
	canvas.draw_rect(Rect2(Vector2.ZERO, GameConfig.VIEW_SIZE), Color(0.01, 0.02, 0.05, alpha))


static func pill(canvas: CanvasItem, rect: Rect2, accent: Color, selected: bool, hovered: bool) -> void:
	if selected:
		canvas.draw_style_box(style_box(Color(accent, 0.07), Color(accent, 0.22), 7, 34), rect.grow(5.0))
		canvas.draw_style_box(style_box(Color(accent, 0.2), accent, 2, 28), rect)
	elif hovered:
		canvas.draw_style_box(style_box(Color(accent, 0.1), Color(accent, 0.85), 2, 28), rect)
	else:
		canvas.draw_style_box(style_box(Color(accent, 0.05), Color(accent, 0.3), 2, 28), rect)


static func button(canvas: CanvasItem, rect: Rect2, label: String, accent: Color,
		hovered: bool, font_size: int = 22, primary: bool = false) -> void:
	if hovered or primary:
		canvas.draw_style_box(style_box(Color(accent, 0.07), Color(accent, 0.2), 7, 24), rect.grow(5.0))
	var bg := Color(accent, 0.22 if hovered else (0.14 if primary else 0.07))
	var border := Color(accent, 1.0 if (hovered or primary) else 0.5)
	canvas.draw_style_box(style_box(bg, border, 2, 18), rect)
	text(canvas, label, rect.get_center().x, rect.get_center().y + font_size * 0.35,
			font_size, Color(GameConfig.COL_TEXT, 1.0 if (hovered or primary) else 0.7))
