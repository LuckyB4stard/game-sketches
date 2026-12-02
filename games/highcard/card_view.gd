class_name CardView
extends Control

## A playing card drawn with shapes (the default font has no ♠♥♦♣ glyphs).
## card = {"rank": 2..14, "suit": "S"|"H"|"D"|"C"} or null.

const RANK_NAMES := {11: "J", 12: "Q", 13: "K", 14: "A"}
const RED := Color("c62828")
const BLACK := Color("1b1b1b")

var card = null:
	set(value):
		card = value
		queue_redraw()
var face_up := true:
	set(value):
		face_up = value
		queue_redraw()
var highlight := false:
	set(value):
		highlight = value
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var s := minf(size.x, size.y / 1.4)
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(int(s * 0.08))
	box.border_color = Color("f2c14e") if highlight else Color(0, 0, 0, 0.35)
	box.set_border_width_all(int(s * (0.05 if highlight else 0.015)) + 1)

	if card == null or not face_up:
		box.bg_color = Color("2f4fa3")
		draw_style_box(box, r)
		var inner := r.grow(-s * 0.1)
		draw_rect(inner, Color(1, 1, 1, 0.25), false, maxf(2.0, s * 0.02))
		return

	box.bg_color = Color("fbfaf5")
	draw_style_box(box, r)
	var suit := str(card.get("suit", "S"))
	var rank := int(card.get("rank", 0))
	var color := RED if suit in ["H", "D"] else BLACK
	var font := get_theme_default_font()
	var font_size := int(s * 0.3)
	var label: String = RANK_NAMES.get(rank, str(rank))
	draw_string(font, Vector2(s * 0.08, s * 0.08 + font_size * 0.8), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	draw_suit(suit, Vector2(s * 0.08 + font_size * 0.3, s * 0.2 + font_size * 0.95), s * 0.1, color)
	draw_suit(suit, size / 2 + Vector2(0, s * 0.1), s * 0.28, color)


## Draws a suit symbol centered at c, roughly 2*h tall.
func draw_suit(suit: String, c: Vector2, h: float, color: Color) -> void:
	match suit:
		"D":
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -h), c + Vector2(h * 0.72, 0), c + Vector2(0, h), c + Vector2(-h * 0.72, 0)]), color)
		"H":
			var r := h * 0.5
			draw_circle(c + Vector2(-h * 0.47, -h * 0.2), r, color)
			draw_circle(c + Vector2(h * 0.47, -h * 0.2), r, color)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-h * 0.93, -h * 0.05), c + Vector2(h * 0.93, -h * 0.05), c + Vector2(0, h)]), color)
		"S":
			var r := h * 0.45
			draw_circle(c + Vector2(-h * 0.42, h * 0.15), r, color)
			draw_circle(c + Vector2(h * 0.42, h * 0.15), r, color)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(-h * 0.84, h * 0.02), c + Vector2(h * 0.84, h * 0.02), c + Vector2(0, -h)]), color)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, h * 0.2), c + Vector2(h * 0.3, h), c + Vector2(-h * 0.3, h)]), color)
		"C":
			var r := h * 0.32
			draw_circle(c + Vector2(0, -h * 0.5), r, color)
			draw_circle(c + Vector2(-h * 0.42, h * 0.08), r, color)
			draw_circle(c + Vector2(h * 0.42, h * 0.08), r, color)
			draw_circle(c + Vector2(0, -h * 0.05), r * 0.6, color)
			draw_colored_polygon(PackedVector2Array([
				c + Vector2(0, -h * 0.05), c + Vector2(h * 0.28, h), c + Vector2(-h * 0.28, h)]), color)
